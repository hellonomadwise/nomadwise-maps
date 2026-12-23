-- Migration 426: the Coliving section of Nomad Maps (Jonathan, 23 Dec
-- 2026: "build out a master database ... of all coliving spaces, that
-- meet our criteria"; "this can also be setup within nomadmaps, in
-- terms of the control panel"; "build out 100 coliving listings to
-- begin with"; yes to building it and testing it on the first 10).
--
-- Each home moves Found, Checked, Ready to approve, Approved, Live, or
-- Turned down. Claude reads the home's OWN website and answers each of
-- our criteria with a tick, a cross or "to confirm", and lists its
-- rooms. Nothing here touches the website: Approve only marks the home
-- as one to set up.
--
--   * coliving_criteria: what a home must have, and what makes a pick.
--   * coliving_candidates: one row per home.
--   * coliving_checks: one row per check, with what it used.
--   * admin_coliving_board(): what the screen shows.
--   * admin_coliving_check(ids[]): asks Claude, 15 homes a day at most.
--   * admin_coliving_set(id, change): move a home, correct a tick.

create table if not exists public.coliving_criteria (
  key text primary key, kind text not null check (kind in ('must','pick')),
  label text not null, hint text not null, sort int not null);
alter table public.coliving_criteria enable row level security;
insert into public.coliving_criteria (key, kind, label, hint, sort) values
 ('own_room','must','Own private room that locks','At least some rooms are private, for one person or a couple, not only dorm beds.',1),
 ('monthly','must','Stays of a month or more, booked direct','You can stay a month or longer and book or ask on its own website.',2),
 ('open','must','Open now and professionally run','Taking guests now, all year or in stated months. Not a pop-up, a one-off retreat or still to open.',3),
 ('bills','must','Bills and Wi-Fi included, or extras stated clearly','Wi-Fi is included. Anything charged on top, such as electricity or cleaning, is stated.',4),
 ('shared','must','Shared kitchen and living area','Guests share a kitchen and somewhere to sit together.',5),
 ('work','must','Somewhere to work','A desk in the room, or a workspace on site.',6),
 ('prices','must','Real photos and a price','Its own website shows real photos of the rooms and at least one room price.',7),
 ('reviews','must','Reviews of 4.0 or more','4.0 or more from at least 10 reviews on Google or a booking site.',8),
 ('bathrooms','must','No more than 4 bedrooms to a bathroom','Or private bathrooms. To confirm when the site does not give both numbers.',9),
 ('size','must','Rooms of 7 square metres or more','To confirm when no sizes are given. That alone does not hold a home back.',10),
 ('coliving','must','A real coliving, not something else','Not mainly a hostel, hotel, student hall or ordinary flat share, and no serious safety or deposit complaints found.',11),
 ('coworking','pick','Coworking on site','A proper workspace in the building, not only a kitchen table.',21),
 ('wifi','pick','Wi-Fi speed stated','A measured or stated speed.',22),
 ('community','pick','A host or regular events','A community manager who lives in or visits, or weekly events.',23),
 ('reviews_top','pick','Reviews of 4.6 or more','4.6 or more from at least 25 reviews.',24),
 ('bathrooms_top','pick','No more than 2 bedrooms to a bathroom','Or a private bathroom in every room.',25)
on conflict (key) do update set kind=excluded.kind, label=excluded.label, hint=excluded.hint, sort=excluded.sort;

create table if not exists public.coliving_candidates (
  id uuid primary key default gen_random_uuid(),
  sort int not null, name text not null, town text, country text, website text,
  seen_in text[] not null default '{}', seen_rating numeric,
  batch int, note text,
  stage text not null default 'found'
    check (stage in ('found','checked','ready','approved','turned_down')),
  ticks jsonb not null default '{}'::jsonb,
  facts jsonb not null default '{}'::jsonb,
  rooms jsonb not null default '[]'::jsonb,
  reason text, venue_id uuid references public.venues(id) on delete set null,
  checked_at timestamptz, decided_at timestamptz,
  created_at timestamptz not null default now(),
  unique (name, country));
alter table public.coliving_candidates enable row level security;

create table if not exists public.coliving_checks (
  id bigserial primary key,
  candidate_id uuid not null references public.coliving_candidates(id) on delete cascade,
  asked_at timestamptz not null default now(), request_id bigint,
  answer jsonb, error text, usage jsonb, said text, done_at timestamptz);
create index if not exists coliving_checks_open on public.coliving_checks (asked_at) where done_at is null;
create index if not exists coliving_checks_home on public.coliving_checks (candidate_id, asked_at desc);
alter table public.coliving_checks enable row level security;

create or replace function public.coliving_check_ask(p_id uuid)
returns bigint language plpgsql security definer set search_path = public as $$
declare k text; model text; c record; prompt text; req bigint; cid bigint; crit text;
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'anthropic_api_key' limit 1;
  if nullif(btrim(coalesce(k, '')), '') is null then
    raise exception 'No Claude key in the Supabase Vault yet (anthropic_api_key).';
  end if;
  select nullif(btrim(decrypted_secret), '') into model from vault.decrypted_secrets where name = 'anthropic_model' limit 1;
  model := coalesce(model, 'claude-sonnet-4-5');
  if (select count(*) from coliving_checks where asked_at > now() - interval '1 day') >= 15 then
    raise exception '15 coliving checks today already. More tomorrow.';
  end if;
  select * into c from coliving_candidates where id = p_id;
  if c.id is null then raise exception 'No such home.'; end if;
  select string_agg('- ' || key || ': ' || label || '. ' || hint, E'\n' order by sort) into crit from coliving_criteria;

  prompt := concat_ws(E'\n',
    'You check coliving homes for nomadwise.io, which lists places for remote workers and digital nomads to live and work. A founder decides from your answer, so say yes only where a page you read shows it.',
    '',
    'The home: ' || c.name || ', ' || coalesce(c.town || ', ', '') || coalesce(c.country, ''),
    case when c.website is not null then 'Its website may be ' || c.website end,
    '',
    'How: find the home''s OWN website (search once, twice at most), then read up to four of its pages: the home page, the rooms or prices page, and the questions or terms page. Directories and booking sites may only be used for the reviews line. Never take a price, size or room from anywhere but its own website. Check it is this home and not another with a similar name.',
    '',
    'Answer each of these with yes, no or unsure. Use unsure when its website does not say. Use no only when a page shows it is not so.',
    crit,
    '',
    'End with exactly one JSON block in ```json fences:',
    '{"website": "its own website address, or null",',
    ' "summary": "one or two short sentences on what it is",',
    ' "ticks": {"own_room": {"is": "yes|no|unsure", "why": "at most 14 words, with the number or fact seen", "url": "page it was seen on, or null"}, ... one entry for every key above},',
    ' "rooms": [{"name": "as its site calls it", "price": number or null, "currency": "EUR", "per": "month|week|night", "price_words": "the price exactly as written, or null", "size_m2": number or null, "bathroom": "Private bathroom|Shared bathroom|null", "people": number or null}],',
    ' "min_stay_days": number or null, "bedrooms": number or null, "bathrooms": number or null,',
    ' "included": ["short items"], "extras": ["what costs more, with the amount if given"], "shared": ["shared spaces"],',
    ' "address": "street address if shown, or null", "email": "or null", "phone": "or null",',
    ' "rating": number or null, "review_count": number or null, "rating_from": "Google, Booking.com or other, or null",',
    ' "to_confirm": ["at most 4 short questions for the owner"]}',
    'Never work a price out: do not multiply a night into a month. Leave null what you did not see. Plain British English, without dashes as punctuation.');

  insert into coliving_checks (candidate_id) values (p_id) returning id into cid;
  select net.http_post(
    url := 'https://api.anthropic.com/v1/messages',
    body := jsonb_build_object('model', model, 'max_tokens', 4000,
      'tools', jsonb_build_array(
        jsonb_build_object('type', 'web_search_20250305', 'name', 'web_search', 'max_uses', 2),
        jsonb_build_object('type', 'web_fetch_20250910', 'name', 'web_fetch', 'max_uses', 4, 'max_content_tokens', 4000)),
      'messages', jsonb_build_array(jsonb_build_object('role', 'user', 'content', prompt))),
    headers := jsonb_build_object('x-api-key', k, 'anthropic-version', '2023-06-01',
      'anthropic-beta', 'web-fetch-2025-09-10', 'content-type', 'application/json'),
    timeout_milliseconds := 280000) into req;
  update coliving_checks set request_id = req where id = cid;
  return cid;
end $$;
revoke all on function public.coliving_check_ask(uuid) from public, anon, authenticated;

-- Where a home stands, from its ticks: any "no" on a must stays on
-- Checked for Jonathan to decide; so does anything still to confirm,
-- except room size, which many good homes never publish.
create or replace function public.coliving_stage(p_ticks jsonb)
returns text language sql stable set search_path = public as $$
  select case when count(*) filter (where coalesce(p_ticks #>> array[key,'is'], 'unsure') <> 'yes'
                and not (key = 'size' and coalesce(p_ticks #>> array[key,'is'], 'unsure') = 'unsure')) = 0
              then 'ready' else 'checked' end
    from coliving_criteria where kind = 'must'
$$;
-- Read by the board only.
revoke all on function public.coliving_stage(jsonb) from public, anon, authenticated;

create or replace function public.coliving_check_collect(p_check bigint)
returns text language plpgsql security definer set search_path = public as $$
declare c record; resp record; body jsonb; txt text; part text; parts text[]; parsed jsonb; msg text;
begin
  select * into c from coliving_checks where id = p_check for update;
  if c.id is null or c.done_at is not null then return 'done'; end if;
  select r.status_code, r.content, r.timed_out into resp from net._http_response r where r.id = c.request_id;
  if not found then
    if c.asked_at > now() - interval '7 minutes' then return 'waiting'; end if;
    msg := 'No answer came back.';
  elsif coalesce(resp.timed_out, false) then msg := 'Claude took too long.';
  else
    begin body := resp.content::jsonb; exception when others then body := null; end;
    if resp.status_code is distinct from 200 then
      msg := 'Claude could not answer (' || coalesce(resp.status_code::text, 'no status') || '): '
             || left(coalesce(body #>> '{error,message}', resp.content, ''), 200);
    else
      select string_agg(b ->> 'text', '' order by n) into txt
        from jsonb_array_elements(coalesce(body -> 'content', '[]'::jsonb)) with ordinality e(b, n)
       where b ->> 'type' = 'text';
      parts := string_to_array(coalesce(txt, ''), '```json');
      if array_length(parts, 1) > 1 then part := split_part(parts[array_length(parts, 1)], '```', 1); end if;
      begin parsed := btrim(coalesce(part, ''))::jsonb; exception when others then parsed := null; end;
      if parsed is null or jsonb_typeof(parsed -> 'ticks') is distinct from 'object' then
        parsed := null; msg := 'No clear answer (' || coalesce(body ->> 'stop_reason', 'empty') || ').';
      end if;
    end if;
  end if;
  update coliving_checks set done_at = now(), answer = parsed, error = msg, said = left(nullif(txt, ''), 9000),
         usage = jsonb_strip_nulls(jsonb_build_object('model', body -> 'model',
           'in', body #> '{usage,input_tokens}', 'out', body #> '{usage,output_tokens}',
           'searches', body #> '{usage,server_tool_use,web_search_requests}',
           'fetches', body #> '{usage,server_tool_use,web_fetch_requests}'))
   where id = p_check;
  if parsed is not null then
    update coliving_candidates set
      ticks = parsed -> 'ticks',
      rooms = case when jsonb_typeof(parsed -> 'rooms') = 'array' then parsed -> 'rooms' else '[]'::jsonb end,
      facts = parsed - 'ticks' - 'rooms',
      website = coalesce(nullif(parsed ->> 'website', ''), website),
      checked_at = now(),
      stage = case when stage in ('found','checked','ready') then coliving_stage(parsed -> 'ticks') else stage end
     where id = c.candidate_id;
  end if;
  return case when msg is null then 'answered' else 'error' end;
end $$;
revoke all on function public.coliving_check_collect(bigint) from public, anon, authenticated;

create or replace function public.coliving_check_collect_all()
returns int language plpgsql security definer set search_path = public as $$
declare q record; n int := 0;
begin
  for q in select id from coliving_checks where done_at is null order by asked_at limit 20 loop
    perform coliving_check_collect(q.id); n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.coliving_check_collect_all() from public, anon, authenticated;

create or replace function public.admin_coliving_board()
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  perform coliving_check_collect_all();
  return jsonb_build_object(
    'criteria', (select jsonb_agg(to_jsonb(k) order by k.sort) from coliving_criteria k),
    'left_today', greatest(0, 15 - (select count(*) from coliving_checks where asked_at > now() - interval '1 day')),
    'homes', (select coalesce(jsonb_agg(h order by (h ->> 'sort')::int), '[]'::jsonb) from (
        select jsonb_strip_nulls(to_jsonb(c) || jsonb_build_object(
                 'stage', case when v.website_status = 'released' then 'live' else c.stage end,
                 'slug', case when v.website_status = 'released' then v.webflow_slug end,
                 'checking', x.id is not null and x.done_at is null,
                 'check_error', case when x.done_at is not null then x.error end)) as h
          from coliving_candidates c
          left join venues v on v.id = c.venue_id
          left join lateral (select * from coliving_checks y where y.candidate_id = c.id order by y.asked_at desc limit 1) x on true) t));
end $$;
revoke all on function public.admin_coliving_board() from public, anon;
grant execute on function public.admin_coliving_board() to authenticated;

create or replace function public.admin_coliving_check(p_ids uuid[])
returns int language plpgsql security definer set search_path = public as $$
declare i uuid; n int := 0;
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  perform pg_advisory_xact_lock(hashtext('coliving_checks'));
  foreach i in array coalesce(p_ids, '{}') loop
    if exists (select 1 from coliving_checks where candidate_id = i and done_at is null) then continue; end if;
    perform coliving_check_ask(i); n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.admin_coliving_check(uuid[]) from public, anon;
grant execute on function public.admin_coliving_check(uuid[]) to authenticated;

-- p: {stage, reason} moves a home; {tick, is} corrects one answer;
-- {website} or {note} corrects those.
create or replace function public.admin_coliving_set(p_id uuid, p jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare c record; t jsonb;
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  select * into c from coliving_candidates where id = p_id for update;
  if c.id is null then raise exception 'No such home.'; end if;
  if p ? 'tick' then
    if not exists (select 1 from coliving_criteria where key = p ->> 'tick')
       or coalesce(p ->> 'is', '') not in ('yes','no','unsure') then raise exception 'Not one of the criteria.'; end if;
    t := c.ticks || jsonb_build_object(p ->> 'tick', coalesce(c.ticks -> (p ->> 'tick'), '{}'::jsonb)
           || jsonb_build_object('is', p ->> 'is', 'by', 'you'));
    update coliving_candidates set ticks = t,
           stage = case when stage in ('checked','ready') then coliving_stage(t) else stage end where id = p_id;
  end if;
  if p ? 'website' then update coliving_candidates set website = nullif(btrim(p ->> 'website'), '') where id = p_id; end if;
  if p ? 'note' then update coliving_candidates set note = nullif(btrim(p ->> 'note'), '') where id = p_id; end if;
  if p ? 'stage' then
    if p ->> 'stage' = 'back' then
      update coliving_candidates set reason = null, decided_at = null,
             stage = case when checked_at is null then 'found' else coliving_stage(ticks) end where id = p_id;
    elsif p ->> 'stage' in ('approved','turned_down') then
      update coliving_candidates set stage = p ->> 'stage', reason = nullif(btrim(p ->> 'reason'), ''), decided_at = now() where id = p_id;
    else raise exception 'No such step.'; end if;
  end if;
end $$;
revoke all on function public.admin_coliving_set(uuid, jsonb) from public, anon;
grant execute on function public.admin_coliving_set(uuid, jsonb) to authenticated;

select cron.unschedule('coliving-check-collect') where exists (select 1 from cron.job where jobname = 'coliving-check-collect');
select cron.schedule('coliving-check-collect', '*/5 * * * *', $c$select public.coliving_check_collect_all()$c$);

-- The first 100 (in at least two directories, private rooms, 4.5+ on
-- colivingDB; the test batch of 10 first), and the spaces of ours with
-- coliving in the name that are not among them.
insert into public.coliving_candidates (sort, name, town, country, website, seen_in, seen_rating, batch, note) values
(1,'Circles House','Barcelona','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],4.7,1,null),
(2,'VIU Sagrada Familia','Barcelona','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,1,null),
(3,'Vivarium Coliving & Coworking','Valencia','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,1,null),
(4,'Folks Coliving','Valencia','Spain',null,array['colivingDB','Mapmelon','Coliving Community'],4.9,1,null),
(5,'samesame co-living','Lisbon','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.8,1,null),
(6,'Wild Souls Ericeira','Ericeira','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,1,null),
(7,'Barefoot Guesthouse & Coliving','Ericeira','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,1,null),
(8,'The Luzia House','Funchal, Madeira','Portugal',null,array['colivingDB','Mapmelon'],4.9,1,null),
(9,'Pranik Living','Medellin','Colombia',null,array['colivingDB','Mapmelon','Coliving Compass'],4.9,1,null),
(10,'Cape Coliving','Cape Town','South Africa',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],5.0,1,null),
(11,'Bencomo Coliving','Santa Ursula, Tenerife','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass','Coliving Community'],4.9,null,null),
(12,'Cactus Coliving','Valle San Lorenzo, Tenerife','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],4.9,null,null),
(13,'Cactus Coliving La Gomera','San Sebastian de La Gomera','Spain',null,array['colivingDB','Mapmelon','Coliving Community'],4.8,null,null),
(14,'Casa Capitan Coliving','Guargacho, Tenerife','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],5.0,null,null),
(15,'Nine Coliving','La Orotava, Tenerife','Spain',null,array['colivingDB','Mapmelon','Coliving Compass'],4.9,null,null),
(16,'Maraya Coliving & Coworking','Candelaria, Tenerife','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,null,null),
(17,'Ecoisleta Coliving','Las Palmas de Gran Canaria','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(18,'Casa Alsatia','Las Palmas de Gran Canaria','Spain',null,array['colivingDB','FindYourColiving','Coliving Community'],5.0,null,null),
(19,'Coliving 1907','Las Palmas de Gran Canaria','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.8,null,null),
(20,'Wonder House Coliving','Sant Feliu de Buixalleu, near Barcelona','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass','Coliving Community'],5.0,null,null),
(21,'Green Living Coliving','Castelldefels, near Barcelona','Spain',null,array['colivingDB','Mapmelon'],5.0,null,null),
(22,'Edom Coliving','Paterna, Valencia','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(23,'Savi Coliving','Naquera, Valencia','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,null,null),
(24,'Ruralco Coliving','Culla, Castellon','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.9,null,null),
(25,'CO-CO Coliving & Coworking','Denia','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.9,null,null),
(26,'Laberint Coliving','Palma','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass','Coliving Community'],5.0,null,null),
(27,'SOMOS Coliving','Palma','Spain',null,array['colivingDB','FindYourColiving','Coliving Community'],5.0,null,null),
(28,'iSlow Coliving','Laxe, Galicia','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],5.0,null,null),
(29,'Anceu Coliving','Ponte Caldelas, Galicia','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.9,null,null),
(30,'Sende Coliving','Senderiz, Galicia','Spain',null,array['colivingDB','Mapmelon','Coliving Compass'],5.0,null,null),
(31,'Coliving Compostela','Santiago de Compostela','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],4.8,null,null),
(32,'Rooral Coliving','Benarraba, Andalusia','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(33,'Hamlet''s Friends','Nuno Gomez, Toledo','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(34,'Picassa Pueblo Coliving & Coworking','Purchena, Almeria','Spain',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],5.0,null,null),
(35,'PAS Rural Coliving','Villegar, Cantabria','Spain',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(36,'Pitaya Coliving','Arrecife, Lanzarote','Spain',null,array['colivingDB','Mapmelon'],5.0,null,null),
(37,'Homeoffice Madeira','Santo da Serra, Madeira','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],5.0,null,null),
(38,'Banana House','Ponta do Sol, Madeira','Portugal',null,array['colivingDB','FindYourColiving','Coliving Community'],4.6,null,null),
(39,'Quinta do Cabeco Alto','Ponta do Sol, Madeira','Portugal',null,array['colivingDB','FindYourColiving'],5.0,null,null),
(40,'BOND Coliving','Funchal, Madeira','Portugal',null,array['colivingDB','Mapmelon'],5.0,null,null),
(41,'Nomadico Ericeira','Ericeira','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.9,null,null),
(42,'Sea Urchin SurfHouse','Ericeira','Portugal',null,array['colivingDB','Mapmelon'],4.8,null,null),
(43,'Bela Vista Coliving and Retreat','Olhao, Algarve','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],4.7,null,null),
(44,'Pomar Coliving','Moncarapacho, Algarve','Portugal',null,array['colivingDB','Mapmelon'],5.0,null,null),
(45,'Onda Co-Living','Ferrel, Peniche','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],5.0,null,null),
(46,'Coliving The VALLEY','Roge, Vale de Cambra','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(47,'Freedom Ville','Malhadil, Serta','Portugal',null,array['colivingDB','FindYourColiving','Coliving Community'],4.9,null,null),
(48,'Lava Coliving & Coworking','Ribeira Grande, Azores','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,null,null),
(49,'Novovento','Ginetes, Azores','Portugal',null,array['colivingDB','FindYourColiving','Mapmelon'],4.8,null,null),
(50,'Dwell Azores','Fenais da Luz, Azores','Portugal',null,array['colivingDB','FindYourColiving'],5.0,null,null),
(51,'Casa Netural','Matera','Italy',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,null,null),
(52,'Tertulia Coliving','Vicchio, near Florence','Italy',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.8,null,null),
(53,'La Vita Sukha','Roseto Valfortore, Puglia','Italy',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],4.9,null,null),
(54,'Nesting Away','Rome (confirm the town)','Italy',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],4.8,null,null),
(55,'franz&mathilde Coliving','Tisens, South Tyrol','Italy',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],5.0,null,null),
(56,'Masseria Olga Rural Coliving','Puglia','Italy',null,array['colivingDB','FindYourColiving','Mapmelon'],4.8,null,null),
(57,'Dolce Vita Coliving & Coworking','Vallo di Nera, Umbria','Italy',null,array['colivingDB','FindYourColiving','Mapmelon'],4.8,null,null),
(58,'Treballu Rural Community Hub','Laconi, Sardinia','Italy',null,array['colivingDB','Mapmelon'],4.6,null,null),
(59,'Cloud Citadel','Briancon','France',null,array['colivingDB','Mapmelon','Coliving Compass'],5.0,null,null),
(60,'NomadUnion Coliving Nice','Nice','France',null,array['colivingDB','Mapmelon','Coliving Community'],5.0,null,null),
(61,'Aulus Coliving','Aulus-les-Bains','France',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Community'],5.0,null,null),
(62,'Les Briques','Lion-sur-Mer','France',null,array['colivingDB','Mapmelon'],4.9,null,null),
(63,'Pyren''Escape','Guchen, Pyrenees','France',null,array['colivingDB','Mapmelon'],4.9,null,null),
(64,'Alpiness Coliving','Evolene','Switzerland',null,array['colivingDB','Mapmelon'],5.0,null,null),
(65,'Swiss Escape','Grimentz','Switzerland',null,array['colivingDB','Mapmelon'],5.0,null,null),
(66,'Coliving Frilingue','Liddes','Switzerland',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(67,'Four Leaf Clover','Bansko','Bulgaria',null,array['colivingDB','FindYourColiving'],5.0,null,null),
(68,'Coliving Valentina','Bansko','Bulgaria',null,array['colivingDB','FindYourColiving','Mapmelon'],4.6,null,null),
(69,'Avalon Bansko','Bansko','Bulgaria',null,array['colivingDB','FindYourColiving','Mapmelon'],4.7,null,null),
(70,'Burgas Coliving','Burgas','Bulgaria',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.9,null,null),
(71,'Nomio','Tivat','Montenegro',null,array['colivingDB','FindYourColiving','Coliving Community'],5.0,null,null),
(72,'Kotor Nest','Kotor','Montenegro',null,array['colivingDB','Mapmelon'],4.7,null,null),
(73,'Pachamama Farm Retreat','Kotor Bay','Montenegro',null,array['colivingDB','Mapmelon','Coliving Compass'],4.8,null,null),
(74,'SunDesk Coliving','Taghazout','Morocco',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.9,null,null),
(75,'Kasbari House','Tamraght','Morocco',null,array['colivingDB','FindYourColiving','Mapmelon'],4.7,null,null),
(76,'Green Room JBay','Jeffreys Bay','South Africa',null,array['colivingDB','FindYourColiving','Mapmelon'],5.0,null,null),
(77,'Alt_ChiangMai','Chiang Mai','Thailand',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,null,null),
(78,'Alt_PingRiver','Chiang Mai','Thailand',null,array['colivingDB','FindYourColiving','Mapmelon'],4.8,null,null),
(79,'The Social Club','Chiang Mai','Thailand',null,array['colivingDB','FindYourColiving','Mapmelon'],4.9,null,null),
(80,'Hub53','Chiang Mai','Thailand',null,array['colivingDB','FindYourColiving','Mapmelon','Coliving Compass'],4.6,null,null),
(81,'4Seas Nimman','Chiang Mai','Thailand',null,array['colivingDB','FindYourColiving'],4.9,null,null),
(82,'KoHub','Koh Lanta','Thailand',null,array['colivingDB','Mapmelon'],4.8,null,null),
(83,'Bali Bustle','Legian, Bali','Indonesia',null,array['colivingDB','Mapmelon','Coliving Compass'],4.7,null,null),
(84,'SOKKOOL','Canggu, Bali','Indonesia',null,array['colivingDB','Mapmelon'],4.9,null,null),
(85,'Hub Hoi An','Hoi An','Vietnam',null,array['colivingDB','FindYourColiving','Mapmelon'],4.8,null,null),
(86,'B''HoiAn Retreat','Hoi An','Vietnam',null,array['colivingDB','Mapmelon'],5.0,null,null),
(87,'Enosta Space','Da Nang','Vietnam',null,array['colivingDB','FindYourColiving'],4.7,null,null),
(88,'Ohana Hiriketiya','Hiriketiya','Sri Lanka',null,array['colivingDB','FindYourColiving','Coliving Community'],5.0,null,null),
(89,'Colive Me','Ahangama','Sri Lanka',null,array['colivingDB','FindYourColiving','Coliving Compass'],4.9,null,null),
(90,'The Pier','Goto, Nagasaki','Japan',null,array['colivingDB','Mapmelon'],5.0,null,null),
(91,'THE-IF','Kyoto','Japan',null,array['colivingDB','Mapmelon'],5.0,null,null),
(92,'Balu Coliving','Medellin','Colombia',null,array['colivingDB','Mapmelon','Coliving Compass'],4.8,null,null),
(93,'Mimos Coliving','Bogota','Colombia',null,array['colivingDB','Mapmelon'],5.0,null,null),
(94,'Casa Kandamy','Tobia','Colombia',null,array['colivingDB','FindYourColiving'],5.0,null,null),
(95,'Mi Casa Coliving','Puerto Escondido','Mexico',null,array['colivingDB','Coliving Community'],5.0,null,null),
(96,'Amplitude Coliving','Puerto Escondido','Mexico',null,array['colivingDB','Mapmelon','Coliving Community'],5.0,null,null),
(97,'co.404 Oaxaca','Oaxaca','Mexico',null,array['colivingDB','FindYourColiving','Coliving Compass'],4.5,null,null),
(98,'co.404 San Cristobal','San Cristobal de las Casas','Mexico',null,array['colivingDB','Mapmelon','Coliving Compass'],4.7,null,null),
(99,'Protopia Community','San Jose','Costa Rica',null,array['colivingDB','FindYourColiving','Coliving Community'],5.0,null,null),
(100,'Horizonte Coliving Mangabeiras','Belo Horizonte','Brazil',null,array['colivingDB','FindYourColiving'],5.0,null,null),
(101,'redNERD Coliving','Hurghada','Egypt','https://rednerd-coliving.com',array['Already on Nomadwise'],null,null,'Passed on 23 December: private rooms with coworking, a shared kitchen and events.'),
(102,'Living On Air','Kertasari, Sumbawa','Indonesia','https://www.colivingonair.com',array['Already on Nomadwise'],null,null,'Bungalows with a workspace and pool. Prices still to confirm.'),
(103,'NODE Bali','Kuta, Bali','Indonesia','https://www.nodebali.com',array['Already on Nomadwise'],null,null,'Private suites with their own kitchen. Decide if private apartments count.'),
(104,'Bali Bustle Pararaton','Bali','Indonesia','https://balibustle.com/pararaton/',array['Already on Nomadwise'],null,null,'Not clear that this location rents rooms.'),
(105,'Sembari','Ubud, Bali','Indonesia',null,array['Already on Nomadwise'],null,null,'Sold as coliving on Expedia. No website of its own on file.'),
(106,'Atelier 36','Chiang Mai','Thailand',null,array['Already on Nomadwise'],null,null,'Its website is empty.'),
(107,'Socialer','Chiang Mai','Thailand',null,array['Already on Nomadwise'],null,null,'Looks like a hostel: 10 dorm beds and 3 private rooms.')
on conflict (name, country) do nothing;

-- The homes already live.
insert into public.coliving_candidates (sort, name, town, country, website, seen_in, venue_id, stage)
select -10 + row_number() over (order by v.name), v.name, v.city, v.country, v.website, '{}', v.id, 'approved'
  from public.coliving_homes h join public.venues v on v.id = h.venue_id
on conflict (name, country) do nothing;
