-- Listing pages, "compare" preview (Jonathan, 14 Dec 2026: "yes, go for it").
--
-- page_nearby_plus(slug) feeds three things on a listing page, and is
-- read only when the browser has the preview on (?compare=1):
--   same   the "Also in <area>" row: up to 4 spaces of the same kind
--          within 5 km, as page_nearby, but Nomadwise Premium spaces
--          come first and carry "featured"; each also carries its
--          Wi-Fi speed.
--   cowork on a cafe page only: up to 3 coworking spaces within 5 km,
--          Premium first. Cafes take no requests, so this is where a
--          cafe page sends its visitors on.
--   area   the page's own Location (name, slug) and how many other
--          spaces of the same kind it holds, for the one line
--          "Compare with N more coworking spaces in <area>".
-- A space on Nomadwise Premium still has its page to itself: all three
-- come back empty. page_nearby itself is unchanged. Safe to run twice.
create or replace function public.page_nearby_plus(p_slug text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  slug_ text := lower(btrim(coalesce(p_slug, '')));
  v     record;
  cfg   jsonb;
  same_ jsonb;
  cow_  jsonb;
  area_ jsonb;
begin
  if slug_ = '' or length(slug_) > 200 then
    return '{}'::jsonb;
  end if;

  select x.id, x.name, x.type, x.lat, x.lng, x.listing_tier, x.webflow_location_id into v
    from public.venues x
   where lower(x.webflow_slug) = slug_
   limit 1;
  if v.id is null or v.listing_tier = 'verified' then
    return '{}'::jsonb;
  end if;

  select value into cfg from public.sync_settings where key = 'price_cards';

  if v.lat is not null and v.lng is not null then
    with near as (
      select x.id, x.name, x.webflow_slug, x.google_rating_snapshot, x.google_reviews_snapshot,
             x.wifi_speed_mbps, coalesce(x.type, '') as kind,
             (x.listing_tier = 'verified') is true as featured,
             round((6371000 * acos(least(1.0,
               cos(radians(v.lat)) * cos(radians(x.lat)) * cos(radians(x.lng) - radians(v.lng))
               + sin(radians(v.lat)) * sin(radians(x.lat)))))::numeric) as metres
        from public.venues x
       where x.id <> v.id
         and x.website_status = 'released'
         and x.website_retired_at is null
         and coalesce(x.business_status, 'OPERATIONAL') = 'OPERATIONAL'
         and x.webflow_slug is not null
         and x.lat is not null and x.lng is not null
         and abs(x.lat - v.lat) < 0.06
         and abs(x.lng - v.lng) < 0.1
         and lower(btrim(split_part(x.name, ' - ', 1))) <> lower(btrim(split_part(v.name, ' - ', 1)))
    ),
    picks as (
      select a.*, 'same' as grp from (
        select * from near where metres <= 5000 and kind = coalesce(v.type, '')
         order by featured desc, metres limit 4) a
      union all
      select b.*, 'cowork' as grp from (
        select * from near where metres <= 5000 and kind = 'coworking' and coalesce(v.type, '') = 'cafe'
         order by featured desc, metres limit 3) b
    ),
    cards as (
      select n.grp, n.featured, n.metres, jsonb_build_object(
               'name', n.name,
               'slug', n.webflow_slug,
               'rating', n.google_rating_snapshot,
               'reviews', n.google_reviews_snapshot,
               'metres', n.metres,
               'wifi', n.wifi_speed_mbps,
               'featured', n.featured,
               'prices', case
                 when coalesce((cfg ->> 'on')::boolean, false)
                      or coalesce(cfg -> 'slugs', '[]'::jsonb) ? lower(n.webflow_slug)
                 then (select coalesce(jsonb_agg(jsonb_build_object(
                                'name', p.name,
                                'category', coalesce(nullif(p.category, ''), 'coworking'),
                                'amount', p.amount,
                                'currency', p.currency,
                                'label', p.price_label,
                                'details', coalesce(p.details, '[]'::jsonb))
                                order by p.amount), '[]'::jsonb)
                         from (select * from public.venue_products q
                                where q.venue_id = n.id and q.status = 'live' and q.amount is not null
                                order by q.amount limit 12) p)
                 else '[]'::jsonb end) as j
        from picks n
    )
    select coalesce(jsonb_agg(c.j order by c.featured desc, c.metres) filter (where c.grp = 'same'), '[]'::jsonb),
           coalesce(jsonb_agg(c.j order by c.featured desc, c.metres) filter (where c.grp = 'cowork'), '[]'::jsonb)
      into same_, cow_
      from cards c;
  end if;

  if v.webflow_location_id is not null then
    select jsonb_build_object(
             'name', l.name,
             'slug', l.slug,
             'more', (select count(*) from public.venues x
                       where x.webflow_location_id = v.webflow_location_id
                         and x.id <> v.id
                         and x.website_status = 'released'
                         and x.website_retired_at is null
                         and coalesce(x.business_status, 'OPERATIONAL') = 'OPERATIONAL'
                         and x.webflow_slug is not null
                         and coalesce(x.type, '') = coalesce(v.type, '')))
      into area_
      from public.webflow_locations l
     where l.id = v.webflow_location_id and coalesce(l.slug, '') <> ''
     limit 1;
  end if;

  return jsonb_build_object(
    'same', coalesce(same_, '[]'::jsonb),
    'cowork', coalesce(cow_, '[]'::jsonb),
    'area', area_);
end
$function$;

revoke all on function public.page_nearby_plus(text) from public;
grant execute on function public.page_nearby_plus(text) to anon, authenticated, service_role;
