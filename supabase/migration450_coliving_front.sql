-- The home page's "Coliving homes" row and its Coliving box (Jonathan,
-- 25 Dec 2026: "Build and put live option 1"). app/web/global.js reads it.
-- The homes picked by hand come first (sync_settings 'coliving_front',
-- a list of slugs); a home that has left the site, or shows no price,
-- drops out and the best rated home of another place takes the seat.
-- Never two homes of the same place. Prices are the ones on each home's
-- page: by the month where there is one, else as the home writes it.
-- To take the row and the box off the home page at once:
--   insert into sync_settings (key, value) values ('coliving_front_off', 'true')
--   on conflict (key) do update set value = excluded.value;
insert into sync_settings (key, value)
values ('coliving_front', '["vietnam-hoi-an-hub-hoi-an","portugal-lisbon-outsite-lisbon-cais-do-sodre","colombia-medellin-nomadico","thailand-chiang-mai-hub53","spain-gran-canaria-nomadico","bulgaria-bansko-avalon-coliving","spain-barcelona-haaus-born"]'::jsonb)
on conflict (key) do nothing;

create or replace function public.coliving_front()
returns jsonb language sql stable security definer set search_path = public as $$
  with h as (
    select v.id, v.name, lower(v.webflow_slug) slug, v.website_photos ->> 0 ph, c.place_id pid,
           p.name place, a.name area, p.country,
           coalesce(v.google_rating_snapshot, 0) rating, coalesce(v.google_reviews_snapshot, 0) reviews
      from venues v join coliving_homes c on c.venue_id = v.id
      join coliving_places_shown p on p.id = c.place_id
      left join coliving_places_shown a on a.id = c.area_place_id
     where v.type = 'coliving' and v.website_status = 'released' and v.webflow_slug is not null and v.website_retired_at is null),
  low as (
    select distinct on (r.venue_id) r.venue_id, r.price, r.currency, r.per
      from coliving_rooms r where r.status = 'live' and r.price is not null
     order by r.venue_id, case r.per when 'month' then 0 when '4 weeks' then 1 when 'week' then 2 else 3 end, r.price),
  pick as (
    select x.slug, x.n from sync_settings s, jsonb_array_elements_text(s.value) with ordinality x(slug, n)
     where s.key = 'coliving_front'),
  one as (
    select distinct on (h.pid) h.*, low.price, low.currency, low.per, pick.n
      from h join low on low.venue_id = h.id left join pick on pick.slug = h.slug
     where h.ph is not null and (pick.n is not null or (h.rating >= 4.5 and h.reviews >= 20 and low.per in ('month', '4 weeks')))
       and not coalesce((select value = 'true'::jsonb from sync_settings where key = 'coliving_front_off'), false)
     order by h.pid, pick.n nulls last, h.reviews desc),
  seven as (select * from one order by n nulls last, reviews desc, name limit 7)
  select jsonb_build_object(
    'total', (select count(*) from h),
    'countries', (select count(distinct country) from h),
    'homes', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        's', slug, 'n', name, 'ph', ph, 'g', place, 'l', area, 'p', price, 'c', currency,
        'u', case when per <> 'month' then per end)) order by n nulls last, reviews desc, name) from seven), '[]'::jsonb))
$$;
revoke all on function public.coliving_front() from public;
grant execute on function public.coliving_front() to anon, authenticated, service_role;
