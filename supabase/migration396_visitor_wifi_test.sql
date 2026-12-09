-- ============================================================
-- Migration 396: visitors test the WiFi on a listing page.
-- (Applied automatically by the build; nothing to paste.)
--
-- Jonathan, 9 Dec 2026: Google reviews hardly ever give a speed, and a
-- space's own website inflates it. He wants genuine speeds, collected
-- from the people working there. Chosen (option B of the mock-ups):
-- every listing page shows the WiFi speed with who tested it and when,
-- and a "Test the WiFi" button. The visitor stands in the space on its
-- WiFi, the page measures the download speed itself (nothing typed),
-- and the browser's location shows the test was done there. A test
-- that passes the checks goes on the page straight away, credited with
-- the first name the visitor gave and the month (his choice: automatic
-- when the location checks out, first name and month shown).
--
-- The checks are the owner test's (migration 262):
--   mobile_data, no_location, rough_location (300 m+), no_pin,
--   too_far (more than 250 m from the pin), at_space (goes on the page)
-- What is kept: the speed, the distance from the pin (not the location
-- itself: the page says so), the verdict, the name, and a one-way hash
-- of the connection's address so one person cannot flood a page.
--
-- The page reads the speed from here (page_wifi), so a new test shows
-- at once. The website push also writes it to Average Internet Speed
-- (wifi_speeds_to_send / wifi_speed_sent), and the nightly pull leaves
-- a tested speed alone.
--
-- Tests from the Nomad Maps app (verified with GPS) and an owner's test
-- count as tested too: the page shows the month, without a name (app
-- users never agreed to their name on the website).
-- ============================================================

alter table public.venues
  add column if not exists wifi_tested_at  timestamptz,
  add column if not exists wifi_tested_by  text,
  add column if not exists wifi_test_source text,
  add column if not exists wifi_sent_at    timestamptz;

comment on column public.venues.wifi_tested_at is
  'When an on-site test (visitor on the page, Nomad Maps app, or owner) last set wifi_speed_mbps (migration 396).';
comment on column public.venues.wifi_tested_by is
  'First name a visitor gave with their test, shown on the page. Null for app and owner tests.';
comment on column public.venues.wifi_test_source is
  'visitor, app or owner: where the tested speed came from.';
comment on column public.venues.wifi_sent_at is
  'When the tested speed was written to the page''s Average Internet Speed.';

create table if not exists public.visitor_wifi_tests (
  id          uuid primary key default gen_random_uuid(),
  venue_id    uuid not null references public.venues(id) on delete cascade,
  created_at  timestamptz not null default now(),
  mbps        numeric not null,
  accuracy_m  double precision,
  distance_m  double precision,
  connection  text,
  first_name  text,
  verdict     text not null,
  conn_hash   text,
  applied     boolean not null default false
);

create index if not exists visitor_wifi_tests_venue
  on public.visitor_wifi_tests (venue_id, created_at desc);
create index if not exists visitor_wifi_tests_conn
  on public.visitor_wifi_tests (conn_hash, created_at desc);

alter table public.visitor_wifi_tests enable row level security;

-- A first name, tidy: letters (any language), a space, hyphen or
-- apostrophe; the first word only; at most 20 characters.
create or replace function public.wifi_first_name(p text)
returns text language sql immutable as $$
  select nullif(initcap(left(split_part(btrim(
           regexp_replace(coalesce(p, ''), '[^[:alpha:] ''-]', '', 'g')), ' ', 1), 20)), '')
$$;

-- What the page shows.
create or replace function public.page_wifi(p_slug text)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'mbps', case when v.wifi_speed_mbps > 0
                        then round(v.wifi_speed_mbps)::int end,
           'at', v.wifi_tested_at::date,
           'by', case when v.wifi_test_source = 'visitor' then v.wifi_tested_by end,
           'src', v.wifi_test_source,
           'space', v.name)
    from public.venues v
   where v.webflow_slug = lower(p_slug)
   order by v.wifi_tested_at desc nulls last
   limit 1
$$;
revoke all on function public.page_wifi(text) from public;
grant execute on function public.page_wifi(text) to anon, authenticated;

-- The visitor's test.
create or replace function public.page_wifi_test(
  p_slug text, p_mbps numeric,
  p_lat double precision, p_lng double precision,
  p_accuracy double precision, p_connection text, p_name text)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $$
declare
  v       public.venues%rowtype;
  hdr     json := nullif(current_setting('request.headers', true), '')::json;
  ip      text;
  ch      text;
  dist    double precision;
  verdict text;
  nm      text := public.wifi_first_name(p_name);
  mb      int;
begin
  select * into v from public.venues
   where webflow_slug = lower(p_slug)
   order by wifi_tested_at desc nulls last limit 1;
  if v.id is null then raise exception 'This page was not found.'; end if;
  if p_mbps is null or p_mbps < 0.3 or p_mbps > 3000 then
    raise exception 'That test did not give a speed. Please try again.';
  end if;

  ip := btrim(split_part(coalesce(hdr ->> 'x-forwarded-for', hdr ->> 'cf-connecting-ip', ''), ',', 1));
  ch := case when ip <> '' then left(md5('nw-wifi-396|' || ip), 16) end;
  if ch is not null and (select count(*) from public.visitor_wifi_tests
                          where conn_hash = ch and created_at > now() - interval '1 hour') >= 6 then
    raise exception 'That is a lot of tests. Please try again in an hour.';
  end if;
  if (select count(*) from public.visitor_wifi_tests
       where venue_id = v.id and created_at > now() - interval '1 day') >= 30 then
    raise exception 'This space has had a lot of tests today. Please try again tomorrow.';
  end if;

  if p_lat is not null and p_lng is not null and v.lat is not null and v.lng is not null then
    dist := 2 * 6371000 * asin(sqrt(
      power(sin(radians(p_lat - v.lat) / 2), 2)
      + cos(radians(v.lat)) * cos(radians(p_lat))
        * power(sin(radians(p_lng - v.lng) / 2), 2)));
  end if;

  verdict := case
    when p_connection = 'cellular'                 then 'mobile_data'
    when p_lat is null or p_lng is null            then 'no_location'
    when coalesce(p_accuracy, 0) > 300             then 'rough_location'
    when v.lat is null or v.lng is null            then 'no_pin'
    when dist > 250                                then 'too_far'
    else 'at_space' end;

  mb := greatest(round(p_mbps)::int, 1);
  insert into public.visitor_wifi_tests
    (venue_id, mbps, accuracy_m, distance_m, connection, first_name, verdict, conn_hash, applied)
  values
    (v.id, round(p_mbps, 1), round(p_accuracy::numeric, 0), round(dist::numeric, 0),
     nullif(left(coalesce(p_connection, ''), 20), ''), nm, verdict, ch, verdict = 'at_space');

  if verdict = 'at_space' then
    update public.venues
       set wifi_speed_mbps  = mb,
           wifi_tested_at   = now(),
           wifi_tested_by   = nm,
           wifi_test_source = 'visitor'
     where id = v.id;
  end if;

  return jsonb_build_object(
    'verdict', verdict,
    'mbps', mb,
    'distance_m', round(dist::numeric, 0),
    'by', nm,
    'at', current_date,
    'space', v.name);
end $$;
revoke all on function public.page_wifi_test(text, numeric, double precision, double precision, double precision, text, text) from public;
grant execute on function public.page_wifi_test(text, numeric, double precision, double precision, double precision, text, text) to anon, authenticated;

-- An app test, once verified, and an owner's test, count as tested.
create or replace function public.wifi_mark_app_test()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'wifi_test' and new.status = 'verified'
     and (tg_op = 'INSERT' or old.status is distinct from 'verified')
     and new.venue_id is not null
     and (new.payload ->> 'wifi_speed_mbps') is not null then
    update public.venues
       set wifi_tested_at = now(), wifi_tested_by = null, wifi_test_source = 'app'
     where id = new.venue_id;
  end if;
  return new;
end $$;
drop trigger if exists trg_wifi_mark_app_test on public.submissions;
create trigger trg_wifi_mark_app_test
  after insert or update of status on public.submissions
  for each row execute function public.wifi_mark_app_test();

create or replace function public.wifi_mark_owner_test()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.wifi_owner_tested_at is not null
     and new.wifi_owner_tested_at is distinct from old.wifi_owner_tested_at then
    new.wifi_tested_at := new.wifi_owner_tested_at;
    new.wifi_tested_by := null;
    new.wifi_test_source := 'owner';
  end if;
  return new;
end $$;
drop trigger if exists trg_wifi_mark_owner_test on public.venues;
create trigger trg_wifi_mark_owner_test
  before update of wifi_owner_tested_at on public.venues
  for each row execute function public.wifi_mark_owner_test();

-- Backfill what has been tested already.
update public.venues v
   set wifi_tested_at = v.wifi_owner_tested_at, wifi_test_source = 'owner'
 where v.wifi_owner_tested_at is not null and v.wifi_tested_at is null;

update public.venues v
   set wifi_tested_at = t.at, wifi_test_source = 'app'
  from (select distinct on (s.venue_id) s.venue_id,
               coalesce(s.verified_at, s.created_at) as at,
               (s.payload ->> 'wifi_speed_mbps')::numeric as mbps
          from public.submissions s
         where s.kind = 'wifi_test' and s.status = 'verified'
           and s.venue_id is not null and (s.payload ->> 'wifi_speed_mbps') is not null
         order by s.venue_id, coalesce(s.verified_at, s.created_at) desc) t
 where v.id = t.venue_id
   and v.wifi_tested_at is null
   and v.wifi_speed_mbps is not null
   and round(v.wifi_speed_mbps) = round(t.mbps);

-- The website push.
create or replace function public.wifi_speeds_to_send(p_limit integer default 20)
returns table (venue_id uuid, name text, webflow_cms_id text, mbps int, tested_at timestamptz)
language sql stable security definer set search_path = public as $$
  select v.id, v.name, v.webflow_cms_id::text, round(v.wifi_speed_mbps)::int, v.wifi_tested_at
    from public.venues v
   where v.wifi_tested_at is not null
     and v.wifi_speed_mbps > 0
     and v.webflow_cms_id is not null
     and (v.wifi_sent_at is null or v.wifi_sent_at < v.wifi_tested_at)
   order by v.wifi_tested_at
   limit greatest(1, least(coalesce(p_limit, 20), 50))
$$;
revoke all on function public.wifi_speeds_to_send(integer) from public, anon, authenticated;
grant execute on function public.wifi_speeds_to_send(integer) to service_role;

create or replace function public.wifi_speed_sent(p_venue uuid, p_tested_at timestamptz)
returns void language sql security definer set search_path = public as $$
  update public.venues
     set wifi_sent_at = greatest(coalesce(p_tested_at, now()), wifi_tested_at)
   where id = p_venue
     and wifi_tested_at <= coalesce(p_tested_at, wifi_tested_at)
$$;
revoke all on function public.wifi_speed_sent(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.wifi_speed_sent(uuid, timestamptz) to service_role;
