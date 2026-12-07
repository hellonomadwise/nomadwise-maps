-- Country pages in the location page design (Jonathan, 7 Dec 2026: "can
-- you now upgrade the /country/ pages per how the region pages are").
--
-- A country page draws every space of the country from the spaces file,
-- grouped by region, so each space now carries its region and country:
--   'g'  region slug (the /region/<slug> page), from webflow_regions
--   'gn' region name, as shown on the site ("Bali", "Koh Phangan")
--   'y'  country, as in the /country/<slug> address ("indonesia",
--        "england"): the region's country, lower case, spaces as hyphens
-- Everything else is as in migration 380.

create or replace function public.location_spaces()
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $function$
  with cfg as (
    select coalesce((select value from public.sync_settings where key = 'price_cards'), '{}'::jsonb) as value
  ),
  live as (
    select x.*,
           avg(x.lat) over (partition by x.webflow_location_id) as mid_lat,
           avg(x.lng) over (partition by x.webflow_location_id) as mid_lng
      from public.venues x
     where x.website_status = 'released'
       and x.website_retired_at is null
       and x.webflow_slug is not null
  ),
  v as (
    select distinct on (lower(x.webflow_slug)) x.*
      from live x
     order by lower(x.webflow_slug), (x.lat is not null) desc,
              (power(x.lat - x.mid_lat, 2) + power(x.lng - x.mid_lng, 2)) asc nulls last,
              x.updated_at desc
  )
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           's', lower(v.webflow_slug),
           'n', v.name,
           't', case when v.type = 'cafe' then 'f' else 'c' end,
           'a', round(v.lat::numeric, 5),
           'o', round(v.lng::numeric, 5),
           'r', v.google_rating_snapshot,
           'v', v.google_reviews_snapshot,
           'w', v.wifi_speed_mbps,
           'p', dp.price_label,
           'pf', case when dp.starting_from then 1 end,
           'q', case when v.pass_required is true then 1
                     when v.pass_required is false then 0 end,
           'm', case when v.listing_tier = 'verified' then 1 end,
           'l', l.slug,
           'h', case when jsonb_typeof(v.opening_hours) = 'object' then v.opening_hours end,
           'g', rg.slug,
           'gn', rg.name,
           'y', nullif(lower(regexp_replace(btrim(rg.country), '\s+', '-', 'g')), ''),
           'cp', case when v.type = 'cafe' and (pf.facts ->> 'coffee') ~ '[0-9]'
                      then btrim(pf.facts ->> 'coffee') end,
           'k', nullif(concat(
                  case when v.quiet_space then 'q' end,
                  case when v.aircon then 'a' end,
                  case when v.access_24h then 'h' end,
                  case when v.comfortable_seating then 's' end,
                  case when v.cozy then 'z' end,
                  case when v.no_traffic_noise then 't' end,
                  case when v.power_outlets then 'p' end,
                  case when v.low_background_music then 'm' end,
                  case when v.instagramable then 'i' end,
                  case when v.call_room then 'r' end,
                  case when v.good_for_calls then 'c' end,
                  case when v.vegan_friendly then 'v' end,
                  case when v.office_chairs then 'o' end,
                  case when v.monitor then 'n' end), '')
         )) order by lower(v.webflow_slug)), '[]'::jsonb)
    from v
    cross join cfg
    left join public.webflow_locations l on l.id = v.webflow_location_id
    left join public.webflow_regions rg on rg.id = v.webflow_region_id
    left join public.venue_page_facts pf on pf.venue_id = v.id
    left join lateral (
      select p.price_label, p.starting_from
        from public.venue_products p
       where p.venue_id = v.id
         and p.status = 'live'
         and p.amount is not null
         and nullif(btrim(p.price_label), '') is not null
         and coalesce(nullif(p.category, ''), 'coworking') = 'coworking'
         and p.name ~* '^\s*(1 x |1 |single |full |coworking |cowork |hot desk )?(day|daily) pass'
         and p.name !~* 'half|bundle|pack'
         and v.type is distinct from 'cafe'
         and (coalesce((cfg.value ->> 'on')::boolean, false)
              or coalesce(cfg.value -> 'slugs', '[]'::jsonb) ? lower(v.webflow_slug))
       order by p.amount
       limit 1
    ) dp on true;
$function$;

revoke all on function public.location_spaces() from public;
grant execute on function public.location_spaces() to anon, authenticated, service_role;
