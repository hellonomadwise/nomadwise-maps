-- Migration 465: "Want to also send your request to these homes?" on a
-- coliving home's Request sent screen (Jonathan, 28 Dec 2026,
-- listings/2026-12-28-coliving-premium-plan.md, item 6). Read only.
-- Up to eight homes in the same place with a room that is free on the
-- guest's date (or whose dates are not known) and a minimum stay the guest
-- meets; the page shows three. A second home of one operator comes after the
-- first of every other. Prices are compared only in the same currency and
-- for the same length of time, never converted. A Premium home offers none.
create or replace function public.coliving_similar(p_slug text, p_start date, p_max_days int, p_price numeric, p_currency text, p_per text, p_dorm boolean)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  with me as (
    select v.id, v.lat, v.lng, h.place_id, coalesce(public.enquiry_address(v.id), v.id::text) as op
      from public.venues v join public.coliving_homes h on h.venue_id = v.id
     where v.type = 'coliving' and lower(v.webflow_slug) = lower(btrim(coalesce(p_slug, '')))
       and v.listing_tier is distinct from 'verified' and h.place_id is not null
     limit 1),
  homes as (
    select v.id, v.name, lower(v.webflow_slug) as slug, h.area, v.website_photos ->> 0 as ph, h.bedrooms,
           v.google_rating_snapshot as rating, v.google_reviews_snapshot as reviews,
           v.listing_tier = 'verified' as premium, public.enquiry_address(v.id) as addr, me.op as my_op,
           (v.lat - me.lat) ^ 2 + ((v.lng - me.lng) * cos(radians(me.lat))) ^ 2 as far, r.*
      from me join public.coliving_homes h on h.place_id = me.place_id and h.venue_id <> me.id
      join public.venues v on v.id = h.venue_id and v.type = 'coliving' and v.website_status = 'released'
                          and v.website_retired_at is null and v.webflow_slug is not null
      cross join lateral (
        -- the room nearest in price to the one asked about
        select x.price, x.currency, x.per, x.free_from,
               case when p_price is null or p_price <= 0 then 0
                    when x.price > 0 and x.currency = p_currency and x.per = p_per then abs(ln(x.price / p_price)) end as gap
          from public.coliving_rooms x
         where x.venue_id = v.id and x.status = 'live' and x.full_at is null and x.shared = coalesce(p_dorm, false)
           and (x.free_from is null or p_start is null or x.free_from <= p_start)
         order by gap nulls last, x.price nulls last limit 1) r
     where p_max_days is null or h.min_stay_days is null or h.min_stay_days <= p_max_days),
  ranked as (
    select *, case when gap <= 0.35 then 0 when gap is null then 1 else 2 end as fit,
           row_number() over (partition by coalesce(addr, id::text) order by case when gap <= 0.35 then 0 when gap is null then 1 else 2 end, premium desc nulls last, gap nulls last, far)
             + case when addr = my_op then 1 else 0 end as turn
      from homes where gap is null or gap <= 0.41)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           's', slug, 'n', name, 'l', area, 'ph', ph, 'b', bedrooms, 'r', rating, 'v', reviews,
           'p', price, 'c', currency, 'u', per, 'f', free_from)) order by turn, fit, (addr is null), premium desc nulls last, gap nulls last, far), '[]'::jsonb)
    from (select * from ranked order by turn, fit, (addr is null), premium desc nulls last, gap nulls last, far limit 8) z
$$;
revoke all on function public.coliving_similar(text, date, int, numeric, text, text, boolean) from public;
grant execute on function public.coliving_similar(text, date, int, numeric, text, text, boolean) to anon, authenticated;
