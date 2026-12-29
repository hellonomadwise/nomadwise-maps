-- Migration 472 (29 Dec 2026): more homes at the foot of a coliving home's
-- page (Jonathan chose option A). Up to four: the same place and up to 60 km
-- round it first, then the same country, then well rated homes elsewhere.
-- One home per company first, the page's own company last. Rated 4.0 or more
-- by 10 people or more, with a photo. A Premium home's page has none.
-- Off switch: sync_settings coliving_more_off = true. Read only.
create or replace function public.coliving_more(p_slug text)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  with h as (
    select v.id, v.name, lower(v.webflow_slug) as slug, v.lat, v.lng, v.website_photos ->> 0 as ph, c.bedrooms, c.place_id,
           p.name as place, a.name as area, p.country, p.slug as place_slug, coalesce(p.parent_id, p.id) as country_id,
           v.google_rating_snapshot as rating, v.google_reviews_snapshot as reviews, v.listing_tier = 'verified' as premium,
           coalesce(nullif(regexp_replace(lower(v.website), '^https?://(www\.)?([^/?#]+).*$', '\2'), ''), v.id::text) as firm
      from public.venues v join public.coliving_homes c on c.venue_id = v.id
      join public.coliving_places_shown p on p.id = c.place_id
      left join public.coliving_places_shown a on a.id = c.area_place_id
     where v.type = 'coliving' and v.website_status = 'released' and v.website_retired_at is null
       and v.webflow_slug is not null and v.lat is not null and v.lng is not null),
  me as (
    select * from h where slug = lower(btrim(coalesce(p_slug, ''))) and premium is distinct from true
       and not coalesce((select value = 'true'::jsonb from public.sync_settings where key = 'coliving_more_off'), false) limit 1),
  o as (
    select h.*, h.place_id = me.place_id as same, h.firm = me.firm as own, x.km, lo.price, lo.currency, lo.per,
           case when h.place_id = me.place_id or (h.country = me.country and x.km <= 60) then 0 when h.country = me.country then 1 else 2 end as ring
      from me join h on h.id <> me.id
      cross join lateral (select 111.2 * sqrt((h.lat - me.lat) ^ 2 + ((h.lng - me.lng) * cos(radians(me.lat))) ^ 2) as km) x
      left join lateral (select r.price, r.currency, r.per from public.coliving_rooms r
        where r.venue_id = h.id and r.status = 'live' and not r.shared and r.price is not null and r.full_at is null
        order by (r.per = 'month') desc, (r.per = '4 weeks') desc, r.price limit 1) lo on true
     where h.ph is not null and h.rating >= 4 and h.reviews >= 10),
  k as (
    select o.*, row_number() over (partition by ring, firm order by premium desc nulls last, same desc, (price is null), km) + case when own then 1 else 0 end as turn
      from o where ring < 2 or (rating >= 4.5 and reviews >= 20 and price is not null)),
  t as (
    select k.*, row_number() over (order by ring, turn, premium desc nulls last, same desc, (price is null), km) as n
      from k order by ring, turn, premium desc nulls last, same desc, (price is null), km limit 4),
  s as (select count(*) as n, max(ring) as ring, bool_and(same) as same from t),
  w as (
    -- "See all": the place's own page, else the country's, else every home
    select z.slug, z.name, (select count(*) from h where case when z.id = me.place_id then h.place_id = z.id else h.country = me.country end) as homes
      from me cross join s join public.coliving_places z on z.webflow_live_at is not null
       and ((z.id = me.place_id and s.ring = 0) or (z.id = me.country_id and s.ring < 2))
     order by (z.id = me.place_id) desc limit 1)
  select case when s.n < 2 then null else jsonb_strip_nulls(jsonb_build_object(
      'kind', case when s.ring = 0 and s.same then 'in' when s.ring = 0 then 'near' when s.ring = 1 then 'country' else 'any' end,
      'place', me.place, 'country', me.country,
      'all', (select jsonb_build_object('s', w.slug, 'n', w.name, 'x', w.homes) from w),
      'homes', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('s', t.slug, 'n', t.name, 'ph', t.ph, 'r', t.rating, 'v', t.reviews, 'b', t.bedrooms,
          'w', case when t.same then coalesce(t.area, t.place)
                    when t.ring = 0 then t.place || ', ' || greatest(round(t.km), 1) || ' km away'
                    when t.ring = 1 then concat_ws(', ', nullif(t.area, t.place), t.place)
                    else concat_ws(', ', t.place, nullif(t.country, t.place)) end,
          'p', t.price, 'c', t.currency, 'u', case when t.price is not null then t.per end)) order by t.n) from t))) end
    from me cross join s
$$;
revoke all on function public.coliving_more(text) from public;
grant execute on function public.coliving_more(text) to anon, authenticated;
