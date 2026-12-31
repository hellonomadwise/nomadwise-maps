-- Applied 30 Dec 2026. "Saved homes" (app/web/coliving-save.js): the facts shown side by side.
-- Also applied by replace() on the live functions: coliving_visit_step and coliving_visit_story
-- know the events coliving_save and coliving_saved_open.
create or replace function public.coliving_saved(p_slugs text[]) returns jsonb language sql stable security definer set search_path to 'public' as $f$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    's', lower(v.webflow_slug), 'n', v.name, 'l', h.area, 'c', v.city, 'ph', v.website_photos ->> 0,
    'p', m.price, 'cu', m.currency, 'u', m.per, 'm1', z.m1, 'm2', z.m2, 'f', z.f, 'md', h.min_stay_days,
    'b', h.bedrooms, 'ba', h.bathrooms, 'r', v.google_rating_snapshot, 'v', v.google_reviews_snapshot)) order by x.o), '[]'::jsonb)
  from (select lower(t.s) as s, min(t.o) as o from unnest(p_slugs[1:12]) with ordinality t(s, o) group by 1) x
  join public.venues v on lower(v.webflow_slug) = x.s and v.type = 'coliving' and v.website_status = 'released' and v.website_retired_at is null
  join public.coliving_homes h on h.venue_id = v.id
  left join lateral (
    select r.price, r.currency, r.per from public.coliving_rooms r where r.venue_id = v.id and r.status = 'live' and r.price is not null
     order by coalesce(r.shared, false), case r.per when 'month' then 0 when '4 weeks' then 1 when 'week' then 2 else 3 end, r.price limit 1) m on true
  left join lateral (
    select min(r.size_m2) as m1, max(r.size_m2) as m2, min(r.free_from) filter (where r.full_at is null) as f
      from public.coliving_rooms r where r.venue_id = v.id and r.status = 'live') z on true
$f$;
revoke all on function public.coliving_saved(text[]) from public;
grant execute on function public.coliving_saved(text[]) to anon, authenticated, service_role;
