-- Migration 417: area pages with no space listed yet, and the searches
-- typed on area pages. Jonathan, 21 Dec 2026 ("go ahead, this all
-- sounds great"), after the mock-up on Tottenham Court Road.
--
-- 1. 61 of the 578 /locations pages have no live space (Tottenham Court
--    Road, Chiswick, Kitsilano...). They kept the old design, and Enter
--    in its search box sent the page's Webflow form to hello@ as an
--    "Email Form" email. Now they get the new design with the nearest
--    spaces, a walking time on each card and a short note. For that
--    each area needs a centre: looked up once on Google by the website
--    push run (scripts/webflow_sync.py), for areas with no live space
--    only. A result more than 40 km from the region's spaces is not
--    used (a wrong match), and nothing is asked twice.
--
-- 2. Every search typed on an area, region or country page is kept
--    (area_searches), to see what visitors look for and do not find.

alter table public.webflow_locations
  add column if not exists lat double precision,
  add column if not exists lng double precision,
  -- 'geocode' or 'textsearch' (found), 'far' (found, too far from the
  -- region, not used), 'none' (Google found nothing)
  add column if not exists centre_source text,
  add column if not exists centre_at timestamptz;

-- Google's Geocoding line, for the Google calls page (google_meter.py).
create or replace function public.api_list_price_usd(p_sku text)
returns numeric
language sql
immutable
as $$
  select case p_sku
    when 'Place Details Essentials (IDs Only)' then 0
    when 'Place Details Essentials' then 5
    when 'Place Details Pro' then 17
    when 'Place Details Enterprise' then 20
    when 'Place Details Enterprise + Atmosphere' then 25
    when 'Place Details Photos' then 7
    when 'Text Search Essentials (IDs Only)' then 0
    when 'Text Search Pro' then 32
    when 'Text Search Enterprise' then 35
    when 'Text Search Enterprise + Atmosphere' then 40
    when 'Nearby Search Pro' then 32
    when 'Nearby Search Enterprise' then 35
    when 'Nearby Search Enterprise + Atmosphere' then 40
    when 'Autocomplete Requests' then 2.83
    when 'Dynamic Maps' then 7
    when 'Geocoding' then 5
    else 0 end
$$;

-- Areas still to look up: no live space, never asked. With the middle
-- of the region's live spaces, to check Google's answer against.
create or replace function public.area_centres_needed(p_limit int default 80)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with live as (
    select x.webflow_location_id, x.webflow_region_id, x.lat, x.lng
      from public.venues x
     where x.website_status = 'released'
       and x.website_retired_at is null
       and x.webflow_slug is not null
  ),
  mid as (
    select webflow_region_id, avg(lat) as lat, avg(lng) as lng
      from live where lat is not null group by 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', l.id, 'slug', l.slug, 'name', l.name,
           'region', r.name, 'country', coalesce(nullif(btrim(r.country), ''), l.country),
           'rlat', m.lat, 'rlng', m.lng) order by l.slug), '[]'::jsonb)
    from (select * from public.webflow_locations
           where lat is null and centre_source is null
             and id not in (select webflow_location_id from live
                             where webflow_location_id is not null)
           order by slug limit greatest(1, least(coalesce(p_limit, 80), 200))) l
    left join public.webflow_regions r on r.id = l.region_id
    left join mid m on m.webflow_region_id = l.region_id;
$$;
revoke all on function public.area_centres_needed(int) from public, anon, authenticated;
grant execute on function public.area_centres_needed(int) to service_role;

-- The page: where an area is, for its "nearest spaces" (web/locations.js).
-- Only areas with no live space need it; null otherwise.
create or replace function public.page_area_centre(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object('lat', round(l.lat::numeric, 5), 'lng', round(l.lng::numeric, 5),
                            'name', l.name, 'region', r.name)
    from public.webflow_locations l
    left join public.webflow_regions r on r.id = l.region_id
   where lower(l.slug) = lower(btrim(p_slug))
     and l.lat is not null and l.lng is not null
   limit 1;
$$;
grant execute on function public.page_area_centre(text) to anon, authenticated;

-- Searches typed on area, region and country pages.
create table if not exists public.area_searches (
  id         bigserial primary key,
  kind       text not null check (kind in ('location', 'region', 'country')),
  slug       text not null,
  q          text not null,
  results    int,
  empty_area boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.area_searches enable row level security;
create index if not exists area_searches_at on public.area_searches (created_at desc);

create or replace function public.page_search_log(p_kind text, p_slug text, p_q text,
                                                  p_results int default null,
                                                  p_empty boolean default false)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_q text := left(regexp_replace(btrim(coalesce(p_q, '')), '\s+', ' ', 'g'), 80);
  v_s text := left(lower(btrim(coalesce(p_slug, ''))), 120);
begin
  if p_kind not in ('location', 'region', 'country') or length(v_q) < 2 or v_s !~ '^[a-z0-9-]+$' then
    return;
  end if;
  -- A runaway script cannot fill the table: 3,000 a day at most, and
  -- the same words on the same page once a minute.
  if (select count(*) from public.area_searches where created_at > now() - interval '1 day') >= 3000 then
    return;
  end if;
  if exists (select 1 from public.area_searches
              where area_searches.slug = v_s and lower(area_searches.q) = lower(v_q)
                and created_at > now() - interval '1 minute') then
    return;
  end if;
  insert into public.area_searches (kind, slug, q, results, empty_area)
  values (p_kind, v_s, v_q, case when p_results between 0 and 100000 then p_results end, coalesce(p_empty, false));
end;
$$;
grant execute on function public.page_search_log(text, text, text, int, boolean) to anon, authenticated;

-- For the founders: what was searched, most recent first.
create or replace function public.admin_area_searches(p_days int default 30)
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
  return (select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc), '[]'::jsonb)
            from (select kind, slug, q, results, empty_area, created_at
                    from public.area_searches
                   where created_at > now() - make_interval(days => greatest(1, least(coalesce(p_days, 30), 365)))
                   order by created_at desc limit 2000) t);
end;
$$;
grant execute on function public.admin_area_searches(int) to authenticated;
