-- Migration 418: stop area mistakes like "Liverpool Streeet" and
-- "Spinningfields, London" (Jonathan, 21 Dec 2026: "can you always make
-- sure that these slug mistakes dont happen").
--
-- 1. When a new area (Location) is asked for in the control centre, it
--    is refused with a plain reason when:
--    - its name is one letter away from an area already in that city
--      ("Liverpool Streeet" next to "Liverpool Street"), or the same
--      once accents and spellings are set aside ("Schoeneberg" next to
--      "Schoneberg"). Names that differ only in a number ("District 5",
--      "District 6") are fine.
--    - the space it is for sits far from the city's other spaces and
--      much nearer another city of ours ("Spinningfields" put under
--      London when it is in Manchester).
-- 2. Every morning the same checks run over every area and every live
--    space, also catching areas made by hand in Webflow and spaces
--    matched to the wrong Google place. Anything new pings Jonathan's
--    phone once; admin_area_problems() lists what is open.

create extension if not exists fuzzystrmatch with schema extensions;

-- A name reduced for comparing: lower case, accents and German
-- spellings set aside, letters and digits only.
create or replace function public.area_name_key(p text)
returns text
language sql
immutable
as $$
  select regexp_replace(
           replace(replace(replace(replace(
             translate(lower(coalesce(p, '')),
                       'áàâäãåéèêëíìîïóòôöõøúùûüñçýÿ', 'aaaaaaeeeeiiiiooooooouuuuncyy'),
             'ß', 'ss'), 'oe', 'o'), 'ue', 'u'), 'ae', 'a'),
           '[^a-z0-9]', '', 'g')
$$;

-- True when two area names look like the same place written twice.
create or replace function public.area_names_clash(a text, b text)
returns boolean
language sql
immutable
set search_path = public, extensions
as $$
  select case
    when public.area_name_key(a) = '' or public.area_name_key(b) = '' then false
    when public.area_name_key(a) = public.area_name_key(b) then true
    -- "District 5" and "District 6", "Colombo 3" and "Colombo 4"
    when regexp_replace(public.area_name_key(a), '[0-9]', '', 'g')
       = regexp_replace(public.area_name_key(b), '[0-9]', '', 'g') then false
    when least(length(public.area_name_key(a)), length(public.area_name_key(b))) >= 6
     and extensions.levenshtein(public.area_name_key(a), public.area_name_key(b)) = 1 then true
    else false
  end
$$;

create or replace function public.geo_km(a1 double precision, o1 double precision,
                                         a2 double precision, o2 double precision)
returns double precision
language sql
immutable
as $$
  select 6371 * 2 * asin(least(1, sqrt(
           power(sin(radians(a2 - a1) / 2), 2) +
           cos(radians(a1)) * cos(radians(a2)) * power(sin(radians(o2 - o1) / 2), 2))))
$$;

-- The middle of each city's live spaces (median, so one wrong space
-- does not move it), for cities with three or more.
create or replace function public.region_middles()
returns table (region_id text, lat double precision, lng double precision, n int)
language sql
stable
security definer
set search_path = public
as $$
  select v.webflow_region_id,
         percentile_cont(0.5) within group (order by v.lat),
         percentile_cont(0.5) within group (order by v.lng),
         count(*)::int
    from public.venues v
   where v.website_status = 'released' and v.website_retired_at is null
     and v.webflow_slug is not null and v.lat is not null and v.webflow_region_id is not null
   group by 1
  having count(*) >= 3
$$;
revoke all on function public.region_middles() from public, anon, authenticated;

-- Null when a spot fits its city; otherwise why not, in plain words.
-- Wrong: more than 25 km from the city's spaces and another of our
-- cities at least three times nearer, or more than 150 km away at all.
create or replace function public.area_place_problem(p_region text, p_lat double precision,
                                                     p_lng double precision)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  own record; other record; own_km double precision; other_km double precision;
  rname text;
begin
  if p_region is null or p_lat is null or p_lng is null then return null; end if;
  select * into own from public.region_middles() m where m.region_id = p_region;
  if not found then return null; end if;
  own_km := public.geo_km(p_lat, p_lng, own.lat, own.lng);
  if own_km <= 25 then return null; end if;
  select m.*, r.name into other
    from public.region_middles() m join public.webflow_regions r on r.id = m.region_id
   where m.region_id <> p_region
   order by public.geo_km(p_lat, p_lng, m.lat, m.lng) limit 1;
  other_km := case when other.region_id is null then null
                   else public.geo_km(p_lat, p_lng, other.lat, other.lng) end;
  select name into rname from public.webflow_regions where id = p_region;
  if other_km is not null and other_km * 3 < own_km then
    return format('It is %s km from the other %s spaces and %s km from %s. Is the city right?',
                  round(own_km::numeric), rname, round(other_km::numeric), other.name);
  end if;
  if own_km > 150 then
    return format('It is %s km from the other %s spaces. Is the city right, and is it the right place on Google?',
                  round(own_km::numeric), rname);
  end if;
  return null;
end $$;
revoke all on function public.area_place_problem(text, double precision, double precision) from public, anon, authenticated;

-- 1. The check when a new area is asked for.
create or replace function public.taxonomy_request_check()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  hit record; lat double precision := new.lat; lng double precision := new.lng; why text;
begin
  if new.kind is distinct from 'location' or new.region_id is null then return new; end if;
  select l.name, r.name as region into hit
    from public.webflow_locations l join public.webflow_regions r on r.id = l.region_id
   where l.region_id = new.region_id
     and public.area_name_key(l.name) <> public.area_name_key(new.name)
     and public.area_names_clash(l.name, new.name)
   limit 1;
  if found then
    raise exception 'Did you mean "%"? It is already an area in %. Pick it instead, or check the spelling.',
      hit.name, hit.region using errcode = 'P0001';
  end if;
  if lat is null and new.venue_id is not null then
    select v.lat, v.lng into lat, lng from public.venues v where v.id = new.venue_id;
  end if;
  why := public.area_place_problem(new.region_id, lat, lng);
  if why is not null then
    raise exception '%: %',
      coalesce((select v.name from public.venues v where v.id = new.venue_id), new.name), why
      using errcode = 'P0001';
  end if;
  return new;
end $$;

create or replace trigger taxonomy_request_check
  before insert on public.taxonomy_requests
  for each row execute function public.taxonomy_request_check();

-- 2. The morning check over everything.
create table if not exists public.area_problems_seen (
  key          text primary key,
  text         text not null,
  first_at     timestamptz not null default now(),
  dismissed_at timestamptz
);
alter table public.area_problems_seen enable row level security;

create or replace function public.area_problems_now()
returns table (key text, text text)
language sql
stable
security definer
set search_path = public
as $$
  -- Two areas in one city that look like the same place.
  select 'name:' || a.id || ':' || b.id,
         format('%s has two areas that look the same: "%s" (/locations/%s) and "%s" (/locations/%s).',
                r.name, a.name, a.slug, b.name, b.slug)
    from public.webflow_locations a
    join public.webflow_locations b on b.region_id = a.region_id and a.id < b.id
    join public.webflow_regions r on r.id = a.region_id
   where public.area_names_clash(a.name, b.name)
  union all
  -- A live space far from its city.
  select 'space:' || v.id,
         format('%s (%s, /coworking/%s): %s', v.name, coalesce(l.name, '?'), v.webflow_slug, p.why)
    from public.venues v
    left join public.webflow_locations l on l.id = v.webflow_location_id
    cross join lateral (select public.area_place_problem(v.webflow_region_id, v.lat, v.lng) as why) p
   where v.website_status = 'released' and v.website_retired_at is null
     and v.webflow_slug is not null and p.why is not null
  union all
  -- An area with no space whose Google position is far from its city.
  select 'area:' || l.id,
         format('The area %s (/locations/%s): %s', l.name, l.slug,
                coalesce(public.area_place_problem(l.region_id, l.lat, l.lng),
                         'Google places it far from the city''s other spaces. Is the city right?'))
    from public.webflow_locations l
   where (l.centre_source = 'far' or public.area_place_problem(l.region_id, l.lat, l.lng) is not null)
     and not exists (select 1 from public.venues v
                      where v.webflow_location_id = l.id and v.website_status = 'released'
                        and v.website_retired_at is null)
$$;
revoke all on function public.area_problems_now() from public, anon, authenticated;

-- Pings the phone once for each new problem (one ping listing them).
create or replace function public.area_problems_ping()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  fresh text[] := '{}'; p record;
begin
  for p in select * from public.area_problems_now() loop
    insert into public.area_problems_seen (key, text) values (p.key, p.text)
    on conflict (key) do nothing;
    if found then fresh := fresh || p.text; end if;
  end loop;
  if array_length(fresh, 1) > 0 then
    perform public.notify_phone(
      'Area check: ' || array_length(fresh, 1) || ' to look at',
      left(array_to_string(fresh, E'\n'), 1500), 'world_map');
  end if;
  return coalesce(array_length(fresh, 1), 0);
end $$;
revoke all on function public.area_problems_ping() from public, anon, authenticated;

-- For the founders: what is open now (not dismissed).
create or replace function public.admin_area_problems()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('key', n.key, 'text', n.text,
                                                       'since', s.first_at) order by n.key), '[]'::jsonb)
            from public.area_problems_now() n
            left join public.area_problems_seen s on s.key = n.key
           where s.dismissed_at is null);
end $$;
grant execute on function public.admin_area_problems() to authenticated;

create or replace function public.admin_area_problem_dismiss(p_key text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  insert into public.area_problems_seen (key, text, dismissed_at)
  values (p_key, 'dismissed', now())
  on conflict (key) do update set dismissed_at = now();
end $$;
grant execute on function public.admin_area_problem_dismiss(text) to authenticated;

-- What is known today is reported to Jonathan in the chat (21 Dec), so
-- it is recorded as seen and the first morning ping is only for new
-- problems. The duplicate pages sent on to the right one with a
-- redirect (21 Dec) are closed.
insert into public.area_problems_seen (key, text)
select key, text from public.area_problems_now()
on conflict (key) do nothing;
update public.area_problems_seen s set dismissed_at = now()
  from public.webflow_locations l
 where l.slug in ('england-london-spinningfields', 'england-london-liverpool-streeet',
                  'germany-berlin-schoeneberg', 'united-states-miami-fl-wynwood-2',
                  'india-gurugram-udyog-vihar-2')
   and s.key like '%' || l.id || '%'
   and s.dismissed_at is null;

select cron.unschedule('area-problems-ping')
 where exists (select 1 from cron.job where jobname = 'area-problems-ping');
select cron.schedule('area-problems-ping', '17 7 * * *',
                     $c$select public.area_problems_ping()$c$);
