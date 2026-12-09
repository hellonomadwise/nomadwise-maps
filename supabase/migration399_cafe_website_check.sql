-- Migration 399: cafes get their own website check.
--
-- Jonathan, 9 Dec 2026, on Queen Cafe in Ready to approve: "dont know if
-- claude is focusing too much on coworking spaces here, than if cafes.
-- for cafes we just need to make sure they do not say no laptops
-- allowed".
--
-- The check from migration 363 asked every space the coworking question,
-- so cafes came back "not coworking" or "worth a look yourself" for
-- having no desks, passes or website. Now a cafe is asked only one
-- thing: does it say laptops are not welcome?
--   list        nothing says no laptops (the normal answer)
--   check       laptops limited to some hours, time limits, mixed reviews,
--               or not sure it is this exact cafe
--   no_laptops  the cafe or recent reviews say no laptops
--   closed      closed for good
-- A cafe needs no website of its own. Lessons from past decisions are
-- given only from the same kind of space (cafe lessons to cafes,
-- coworking lessons to coworking), so one does not mislead the other.
-- The coworking question is unchanged.

create or replace function public.listing_check_ask(p_venue uuid)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  k       text;
  model   text;
  v       record;
  lessons text;
  prompt  text;
  req     bigint;
  cid     bigint;
  types   text;
  site    text;
begin
  if not (coalesce(public.is_admin(), false)
          or current_setting('nomadwise.auto_check', true) = '1') then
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
  if (select count(*) from public.listing_checks
       where asked_at > now() - interval '1 day') >= 120 then
    raise exception '120 website checks today already. More tomorrow.';
  end if;

  select x.* into v from public.venues x where x.id = p_venue;
  if v.id is null then
    raise exception 'No such space.';
  end if;

  select string_agg(t, ', ') into types
    from jsonb_array_elements_text(coalesce(v.g_details -> 'types', '[]'::jsonb)) t
   where t not in ('point_of_interest', 'establishment', 'service');
  site := coalesce(nullif(v.website, ''), nullif(v.website_prepared ->> 'website', ''));

  -- His lessons: corrections first, then decisions that went against
  -- the check, then not-for-the-site reasons. Newest first, 30 at most.
  select string_agg(line, E'\n') into lessons from (
    select '- ' || coalesce(j.name, 'A space') || coalesce(' (' || j.city || ')', '') || ': ' ||
           case j.decision
             when 'correction' then 'Jonathan corrected the check'
                                  || coalesce(' (it had said ' || j.check_verdict || ')', '')
                                  || ': "' || j.note || '"'
             when 'approved' then 'Jonathan approved it although the check said '
                                  || coalesce(j.check_verdict, '?')
                                  || coalesce(' ("' || j.check_said || '")', '')
             when 'not_for_site' then 'Jonathan said not for the site: ' || coalesce(j.reason, '')
                                  || coalesce('. "' || j.note || '"', '')
                                  || coalesce(' (the check had said ' || j.check_verdict || ')', '')
             else 'Jonathan sent it back to edit' || coalesce(': "' || j.note || '"', '')
           end as line
      from public.listing_judgements j
     where (j.decision = 'correction'
        or (j.decision = 'approved' and j.check_verdict is not null and j.check_verdict <> 'list')
        or j.decision = 'not_for_site')
       and (coalesce((select x.type from public.venues x where x.id = j.venue_id), 'coworking') = 'cafe')
           = (coalesce(v.type, 'coworking') = 'cafe')
     order by (j.decision = 'correction') desc, j.decided_at desc
     limit 30) s;

  if v.type = 'cafe' then
  prompt := concat_ws(E'\n',
    'You check one cafe for Nomadwise before Jonathan, the founder, approves its page on nomadwise.io. Nomadwise lists cafes where remote workers can sit with a laptop. He does not want to look the cafe up himself, so your answer must be right.',
    '',
    'The cafe:',
    '- Name: ' || v.name,
    '- Place: ' || concat_ws(', ', nullif(v.neighbourhood, ''), nullif(v.city, ''), nullif(v.country, ''),
                             nullif(v.g_details ->> 'shortFormattedAddress', '')),
    '- Google types: ' || coalesce(types, 'unknown'),
    '- Google rating: ' || coalesce(v.google_rating_snapshot::text, '?') || ' from ' || coalesce(v.google_reviews_snapshot::text, '?') || ' reviews',
    '- Google status: ' || coalesce(v.business_status, 'unknown'),
    '- Website we hold: ' || coalesce(site, 'none'),
    '',
    'Jonathan''s rule for cafes: a cafe is in unless it says laptops are not welcome. That is the only test. A cafe does not need desks, passes, coworking or a website of its own. Many good laptop cafes have only Google, Instagram or a menu page, and that is fine.',
    '- Out ("no_laptops"): the cafe itself says no laptops, laptop free, no working, or bans laptops at all times; or recent reviews clearly say staff stop people using laptops.',
    '- Look yourself ("check"): laptops limited to some hours or days, a time limit for laptop users, or reviews disagree; or you cannot tell whether what you found is this exact cafe.',
    '- Closed ("closed"): closed for good or closing.',
    '- Everything else is "list", including when you found nothing either way about laptops.',
    '',
    'Jonathan''s past decisions on cafes. Follow them; where one conflicts with the rule above, his decision wins:',
    coalesce(lessons, '- None yet.'),
    '',
    'How to check:',
    '1. Search once for the cafe with words like laptop, work, wifi. Read its own website or Instagram if there is one, else what you find.',
    '2. Look only for laptop rules and whether it is open. Never take prices from other sites.',
    '',
    'After your research, end with exactly one JSON block in ```json fences:',
    '{"verdict": "list" or "check" or "no_laptops" or "closed",',
    ' "confidence": "high" or "medium" or "low",',
    ' "what_it_is": "one short sentence, plain British English",',
    ' "can_buy": [],',
    ' "prices": "",',
    ' "website": "https://... the page you relied on, or null",',
    ' "same_place": "yes" or "no" or "unclear",',
    ' "reason": "one or two short sentences: what it says about laptops, or that nothing says no laptops",',
    ' "watch_out": "one short sentence only if laptops are limited or banned, else empty"}',
    'Write without dashes as punctuation.');
  else
  prompt := concat_ws(E'\n',
    'You check one coworking space for Nomadwise before Jonathan, the founder, approves its page on nomadwise.io. He does not want to open the space''s website himself, so your answer must be right. When unsure, say so: a wrong "list" costs more than a "check".',
    '',
    'The space:',
    '- Name: ' || v.name,
    '- Place: ' || concat_ws(', ', nullif(v.neighbourhood, ''), nullif(v.city, ''), nullif(v.country, ''),
                             nullif(v.g_details ->> 'shortFormattedAddress', '')),
    '- Google types: ' || coalesce(types, 'unknown'),
    '- Google rating: ' || coalesce(v.google_rating_snapshot::text, '?') || ' from ' || coalesce(v.google_reviews_snapshot::text, '?') || ' reviews',
    '- Google status: ' || coalesce(v.business_status, 'unknown'),
    '- Website we hold: ' || coalesce(site, 'none, find it'),
    '',
    'Who Nomadwise lists (Jonathan''s rule): places a remote worker could walk into, and everything those places sell. Not office buildings.',
    '- In: coworking spaces with day passes, hot desks, monthly desks, private offices by the month, meeting rooms. Stays of a day up to about six months. Chains are in where the branch has real coworking.',
    '- Out: office-only buildings or serviced offices with no desks or passes a visitor can buy; conventional leases; coworking for one trade only (therapists, beauty, hair, labs, music or podcast studios) that a laptop worker cannot use; coliving or hostels whose workspace is for guests only; members'' clubs that sell no access to non-members; places that have closed.',
    '- Cafes are not judged here: this is a coworking listing.',
    '',
    'Jonathan''s past decisions. Follow them; where one conflicts with the rule above, his decision wins:',
    coalesce(lessons, '- None yet.'),
    '',
    'How to check:',
    '1. Search for the space''s own website (the operator''s site, not a directory). For a chain, find this branch''s own page.',
    '2. Read at most two pages of it: the branch or home page, and the page with passes, memberships or prices.',
    '3. Other sites (directories, reviews, news) may only help you judge whether it is open or what it is. Never take prices from them.',
    '4. Check the address on the website matches the place above.',
    '',
    'After your research, end with exactly one JSON block in ```json fences:',
    '{"verdict": "list" or "check" or "not_coworking" or "closed",',
    ' "confidence": "high" or "medium" or "low",',
    ' "what_it_is": "one short sentence, plain British English",',
    ' "can_buy": ["day pass", "hot desk by the month", "private office", "meeting room", ...] (only what its own site shows),',
    ' "prices": "short, from its own site only, e.g. Day pass EUR 25, or empty",',
    ' "website": "https://... the page you relied on, or null",',
    ' "same_place": "yes" or "no" or "unclear",',
    ' "reason": "one or two short sentences why",',
    ' "watch_out": "one short sentence if Jonathan should look himself, else empty"}',
    'verdict "list": clearly in under the rule, open, and its own site confirms it. "check": anything unclear, its own site not found or not readable, the address does not match, or only other sites say it. "not_coworking": out under the rule. "closed": closed or closing.',
    'Write without dashes as punctuation.');
  end if;

  insert into public.listing_checks (venue_id) values (p_venue) returning id into cid;

  select net.http_post(
    url := 'https://api.anthropic.com/v1/messages',
    body := jsonb_build_object(
      'model', model,
      'max_tokens', 1500,
      'tools', jsonb_build_array(
        jsonb_build_object('type', 'web_search_20250305', 'name', 'web_search', 'max_uses', 3),
        jsonb_build_object('type', 'web_fetch_20250910', 'name', 'web_fetch', 'max_uses', 2,
                           'max_content_tokens', 6000)),
      'messages', jsonb_build_array(
        jsonb_build_object('role', 'user', 'content', prompt))),
    headers := jsonb_build_object(
      'x-api-key', k,
      'anthropic-version', '2023-06-01',
      'anthropic-beta', 'web-fetch-2025-09-10',
      'content-type', 'application/json'),
    timeout_milliseconds := 150000)
  into req;

  update public.listing_checks set request_id = req where id = cid;
  return cid;
end $$;
revoke all on function public.listing_check_ask(uuid) from public, anon;
grant execute on function public.listing_check_ask(uuid) to authenticated;
