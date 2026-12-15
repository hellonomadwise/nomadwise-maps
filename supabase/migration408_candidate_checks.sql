-- Migration 408: Claude looks at each candidate ahead of Jonathan
-- (Jonathan, 14 Dec 2026: on the Candidates card he opens the reviews
-- for a mention of laptops or working, and when there is none he
-- searches Google to see whether it is really a coworking space).
--
-- The "Strongest, one at a time" card asks for the place in front and
-- the next four. Each is checked once: Claude searches the web (one
-- search, a second only if the first finds nothing on this place) and
-- reads at most one page, then says
--   yes    a real coworking space (its own site or a booking page shows
--          desks or passes), or a cafe where people work on laptops;
--   no     closed, office only, no laptops, or not somewhere to work;
--   unsure anything else, including nothing found.
-- with a short quote and where it came from.
--
-- Cost: on the Claude account, not Google. About 5 to 10 US cents a
-- check, and at most 40 checks a day (so at most about 4 dollars).
--
--   * candidate_checks: one row per check, by Google place id.
--   * candidate_check_ask(place): sends one check (founders only).
--   * candidate_check_collect(id): reads Claude's answer when it is in.
--   * admin_candidate_checks(places[]): what the card calls. Reads in
--     the answers that came back, asks for the places not checked yet
--     (within the day's 40) and returns the latest check of each.
--   * candidate-check-collect (cron, every 5 minutes): reads in any
--     answer the card left behind.

create table if not exists public.candidate_checks (
  id              bigserial primary key,
  google_place_id text not null,
  asked_at        timestamptz not null default now(),
  request_id      bigint,
  answer          jsonb,
  error           text,
  done_at         timestamptz,
  usage           jsonb,
  said            text
);
create index if not exists candidate_checks_place
  on public.candidate_checks (google_place_id, asked_at desc);
create index if not exists candidate_checks_pending
  on public.candidate_checks (asked_at) where done_at is null;
alter table public.candidate_checks enable row level security;

create or replace function public.candidate_check_ask(p_place text)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
  k      text;
  model  text;
  d      record;
  prompt text;
  req    bigint;
  cid    bigint;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select decrypted_secret into k
    from vault.decrypted_secrets where name = 'anthropic_api_key' limit 1;
  if nullif(btrim(coalesce(k, '')), '') is null then
    raise exception 'No Claude key in the Supabase Vault yet (anthropic_api_key).';
  end if;
  select nullif(btrim(decrypted_secret), '') into model
    from vault.decrypted_secrets where name = 'anthropic_model' limit 1;
  model := coalesce(model, 'claude-sonnet-4-5');
  if (select count(*) from public.candidate_checks
       where asked_at > now() - interval '1 day') >= 40 then
    raise exception '40 candidate checks today already. More tomorrow.';
  end if;

  select x.* into d from public.discovered_places x where x.google_place_id = p_place;
  if d.google_place_id is null then
    raise exception 'No such candidate.';
  end if;

  prompt := concat_ws(E'\n',
    'You help Jonathan, the founder of Nomadwise, decide whether a place found on Google Maps belongs on nomadwise.io. The site lists coworking spaces, and cafes where digital nomads can sit and work on a laptop. He decides from your answer without looking the place up himself, so say yes only when you found real evidence.',
    '',
    'The place:',
    '- Name: ' || d.name,
    '- Address: ' || coalesce(nullif(d.address, ''), 'unknown'),
    '- Google type: ' || coalesce(nullif(d.primary_type, ''), 'unknown'),
    '- Google rating: ' || coalesce(d.rating::text, '?') || ' from ' || coalesce(d.user_rating_count::text, '?') || ' reviews',
    case when d.signals_checked_at is not null then
      '- Of the five Google reviews we read: ' || coalesce(d.signal_laptop, 0) || ' mention working or laptops, '
      || coalesce(d.signal_wifi, 0) || ' mention WiFi, ' || coalesce(d.signal_power, 0) || ' mention plugs'
    end,
    case when coalesce(array_length(d.work_phrases, 1), 0) > 0 then
      '- Google Maps returns it when people search for: ' || array_to_string(d.work_phrases, ', ')
    end,
    '',
    'What to find out:',
    '1. Is it a real coworking space, where a visitor can buy a day pass, a hot desk or a desk by the month? Its own website, or a booking site page for this exact branch, is the best proof. Office only buildings, virtual offices, and workspaces for hotel or coliving guests only do not count.',
    '2. If it is not a coworking space: is it a cafe (or similar) where people work on laptops? Look for reviews, blogs or lists saying people work there, bring laptops, or that it is a good place to work, with good WiFi or plugs. A list such as laptop friendly cafes in the city counts.',
    '',
    'How: search once, for example the name and city with coworking day pass, or with laptop wifi work. Search a second time only if the first found nothing about this exact place. Read at most one page. Check that what you found is this place and not another with a similar name.',
    '',
    'End with exactly one JSON block in ```json fences:',
    '{"verdict": "yes" or "no" or "unsure",',
    ' "kind": "coworking" or "cafe" or "other",',
    ' "headline": "at most 8 words, e.g. A real coworking space, or People work here on laptops, or Nothing found about working there",',
    ' "detail": "one short sentence on what you found",',
    ' "quote": "under 25 words copied exactly from the page that shows it, or empty",',
    ' "source": "where the quote is from, e.g. its own website, a Tripadvisor review, a blog list of laptop cafes",',
    ' "url": "the page, or null"}',
    'yes: for a coworking space, its own site or a booking page shows desks or passes a visitor can buy; for a cafe, at least one source clearly says people work there on laptops. no: closed, office only, says no laptops, or clearly not somewhere to work (a bar, a restaurant only, a shop). unsure: anything else, including finding nothing.',
    'Plain British English. Write without dashes as punctuation.');

  insert into public.candidate_checks (google_place_id) values (p_place) returning id into cid;

  select net.http_post(
    url := 'https://api.anthropic.com/v1/messages',
    body := jsonb_build_object(
      'model', model,
      'max_tokens', 1000,
      'tools', jsonb_build_array(
        jsonb_build_object('type', 'web_search_20250305', 'name', 'web_search', 'max_uses', 2),
        jsonb_build_object('type', 'web_fetch_20250910', 'name', 'web_fetch', 'max_uses', 1,
                           'max_content_tokens', 3000)),
      'messages', jsonb_build_array(
        jsonb_build_object('role', 'user', 'content', prompt))),
    headers := jsonb_build_object(
      'x-api-key', k,
      'anthropic-version', '2023-06-01',
      'anthropic-beta', 'web-fetch-2025-09-10',
      'content-type', 'application/json'),
    timeout_milliseconds := 150000)
  into req;

  update public.candidate_checks set request_id = req where id = cid;
  return cid;
end $$;
revoke all on function public.candidate_check_ask(text) from public, anon, authenticated;

create or replace function public.candidate_check_collect(p_check bigint)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  c      record;
  resp   record;
  body   jsonb;
  txt    text;
  part   text;
  parts  text[];
  parsed jsonb;
  msg    text;
begin
  select * into c from public.candidate_checks where id = p_check;
  if c.id is null or c.done_at is not null then
    return 'done';
  end if;
  select r.status_code, r.content, r.timed_out into resp
    from net._http_response r where r.id = c.request_id;
  if not found then
    if c.asked_at > now() - interval '4 minutes' then
      return 'waiting';
    end if;
    msg := 'No answer came back.';
  elsif coalesce(resp.timed_out, false) then
    msg := 'Claude took too long.';
  else
    begin
      body := resp.content::jsonb;
    exception when others then
      body := null;
    end;
    if resp.status_code is distinct from 200 then
      msg := 'Claude could not answer (' || coalesce(resp.status_code::text, 'no status') || '): '
             || left(coalesce(body #>> '{error,message}', resp.content, ''), 200);
    else
      select string_agg(b ->> 'text', '' order by n) into txt
        from jsonb_array_elements(coalesce(body -> 'content', '[]'::jsonb)) with ordinality e(b, n)
       where b ->> 'type' = 'text';
      txt := coalesce(txt, '');
      parts := string_to_array(txt, '```json');
      if array_length(parts, 1) > 1 then
        part := split_part(parts[array_length(parts, 1)], '```', 1);
      elsif strpos(txt, '{') > 0 then
        part := substring(txt from strpos(txt, '{'));
        part := left(part, length(part) - strpos(reverse(part), '}') + 1);
      end if;
      begin
        parsed := btrim(coalesce(part, ''))::jsonb;
      exception when others then
        parsed := null;
      end;
      if parsed is null or parsed ->> 'verdict' is null then
        msg := 'No clear answer' || case when body ->> 'stop_reason' = 'pause_turn'
                                         then ' (Claude ran out of steps).' else '.' end;
      end if;
    end if;
  end if;

  update public.candidate_checks
     set done_at = now(),
         answer  = case when msg is null then parsed end,
         error   = msg,
         usage   = jsonb_strip_nulls(jsonb_build_object(
                     'in', body #> '{usage,input_tokens}',
                     'out', body #> '{usage,output_tokens}',
                     'searches', body #> '{usage,server_tool_use,web_search_requests}',
                     'fetches', body #> '{usage,server_tool_use,web_fetch_requests}')),
         said    = left(nullif(txt, ''), 6000)
   where id = p_check;
  return case when msg is null then 'answered' else 'error' end;
end $$;
revoke all on function public.candidate_check_collect(bigint) from public, anon, authenticated;

-- What the card calls with the place in front and the next few, in
-- that order. Returns {place id: {state, answer, error}}, where state
-- is 'waiting', 'answered', 'error' or 'limit' (the day's 40 are used).
create or replace function public.admin_candidate_checks(p_places text[])
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  pid   text;
  q     record;
  used  int;
  res   jsonb := '{}'::jsonb;
  lim   boolean := false;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  -- One card at a time asks, so two quick calls never check a place twice.
  perform pg_advisory_xact_lock(hashtext('candidate_checks'));

  for q in select c.id from public.candidate_checks c
            where c.done_at is null and c.google_place_id = any(p_places) loop
    perform public.candidate_check_collect(q.id);
  end loop;

  select count(*) into used from public.candidate_checks
   where asked_at > now() - interval '1 day';

  foreach pid in array coalesce(p_places[1:5], '{}') loop
    -- Asked before: once more only after an error, and only once.
    if exists (select 1 from public.candidate_checks c
                where c.google_place_id = pid and (c.error is null))
       or (select count(*) from public.candidate_checks c where c.google_place_id = pid) >= 2
       or not exists (select 1 from public.discovered_places x where x.google_place_id = pid) then
      continue;
    end if;
    if used >= 40 then
      lim := true;
      continue;
    end if;
    begin
      perform public.candidate_check_ask(pid);
      used := used + 1;
    exception when others then
      -- No key, or the day's limit reached by another card: the rest
      -- of the answer still comes back.
      lim := lim or sqlerrm like '40 candidate checks%';
    end;
  end loop;

  for q in
    select distinct on (c.google_place_id) c.google_place_id, c.answer, c.error, c.done_at
      from public.candidate_checks c
     where c.google_place_id = any(p_places)
     order by c.google_place_id, c.asked_at desc
  loop
    res := res || jsonb_build_object(q.google_place_id, jsonb_strip_nulls(jsonb_build_object(
      'state', case when q.done_at is null then 'waiting'
                    when q.error is not null then 'error' else 'answered' end,
      'answer', q.answer,
      'error', q.error)));
  end loop;
  if lim then
    foreach pid in array p_places loop
      if not res ? pid then
        res := res || jsonb_build_object(pid, jsonb_build_object('state', 'limit'));
      end if;
    end loop;
  end if;
  return res;
end $$;
revoke all on function public.admin_candidate_checks(text[]) from public, anon;
grant execute on function public.admin_candidate_checks(text[]) to authenticated;

-- Answers the card did not wait for are read in by the clock, before
-- pg_net clears its responses.
create or replace function public.candidate_check_collect_all()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  q record;
  n int := 0;
begin
  for q in select id from public.candidate_checks
            where done_at is null order by asked_at limit 20 loop
    perform public.candidate_check_collect(q.id);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.candidate_check_collect_all() from public, anon, authenticated;

select cron.unschedule('candidate-check-collect')
 where exists (select 1 from cron.job where jobname = 'candidate-check-collect');
select cron.schedule('candidate-check-collect', '*/5 * * * *',
                     $c$select public.candidate_check_collect_all()$c$);
