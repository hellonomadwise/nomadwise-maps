-- Migration 419: the morning area check (migration 418) also catches
-- two mistakes found when reviewing on 21 Dec 2026:
-- - a live space whose area belongs to another city (two Muenster
--   spaces sat on Berlin's "Mitte" page, a Split cafe on Bratislava's
--   "Old Town", a Ho Chi Minh City space on Budapest's "District 7");
-- - a page address that names another of our cities (Manchester
--   spaces at /coworking/england-london-..., the Ancoats page at
--   /locations/england-london-ancoats, a London space under
--   england-brighton-...).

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
  union all
  -- A live space whose area is in another city.
  select 'areacity:' || v.id,
         format('%s (/coworking/%s) is in %s, but its area "%s" is %s''s.',
                v.name, v.webflow_slug, coalesce(r1.name, '?'), l.name, coalesce(r2.name, '?'))
    from public.venues v
    join public.webflow_locations l on l.id = v.webflow_location_id
    left join public.webflow_regions r1 on r1.id = v.webflow_region_id
    left join public.webflow_regions r2 on r2.id = l.region_id
   where v.website_status = 'released' and v.website_retired_at is null
     and v.webflow_slug is not null and l.region_id is distinct from v.webflow_region_id
  union all
  -- A space page address naming another of our cities.
  select 'spaceslug:' || v.id,
         format('%s is in %s, but its page address names %s: /coworking/%s', v.name, r.name, o.name, v.webflow_slug)
    from public.venues v
    join public.webflow_regions r on r.id = v.webflow_region_id
    join lateral (select o.name from public.webflow_regions o
                   where o.id <> r.id and length(o.slug) > 6 and v.webflow_slug like o.slug || '-%'
                     and o.slug not like r.slug || '%' and r.slug not like o.slug || '%'
                   limit 1) o on true
   where v.website_status = 'released' and v.website_retired_at is null and v.webflow_slug is not null
  union all
  -- An area page address naming another of our cities.
  select 'areaslug:' || l.id,
         format('The area %s is in %s, but its page address names %s: /locations/%s', l.name, r.name, o.name, l.slug)
    from public.webflow_locations l
    join public.webflow_regions r on r.id = l.region_id
    join lateral (select o.name from public.webflow_regions o
                   where o.id <> r.id and length(o.slug) > 6 and l.slug like o.slug || '-%'
                     and o.slug not like r.slug || '%' and r.slug not like o.slug || '%'
                   limit 1) o on true
$$;
revoke all on function public.area_problems_now() from public, anon, authenticated;
