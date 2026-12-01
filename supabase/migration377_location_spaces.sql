-- The spaces behind the new location pages on nomadwise.io
-- (/locations/<slug>, web/locations.js; design "D, directory with map"
-- picked by Jonathan on 1 Dec 2026).
--
-- One short row for every space whose page is live: where it is on the
-- map, cafe or coworking, rating, WiFi speed, its day pass price and
-- its features. The build asks once (scripts/export_map.py) and writes
-- the answer to nomadmaps.io/data/spaces.json, so a visitor's browser
-- never asks the database.
--
-- The day pass price follows the same switch as the price list on the
-- space's own page (sync_settings 'price_cards'), so the two never
-- disagree. A space listed twice under one address (Shortcut Coffee
-- Jimbaran) comes out once.
--
-- Keys, kept short because the file goes to every visitor:
--   s page address   n name        t c (coworking) or f (cafe)
--   a latitude       o longitude   r rating        v reviews
--   w WiFi in Mbps   p day pass price   pf 1 when that price is "from"
--   q 1 pass required, 0 not       m 1 for Nomadwise Premium
--   l its location's address       k features, one letter each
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
  v as (
    select distinct on (lower(x.webflow_slug)) x.*
      from public.venues x
     where x.website_status = 'released'
       and x.website_retired_at is null
       and x.webflow_slug is not null
     order by lower(x.webflow_slug), (x.lat is not null) desc, x.updated_at desc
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
