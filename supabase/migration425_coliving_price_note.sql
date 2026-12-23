-- Haaus asked on 23 Dec 2026 for this note beside the prices on its four pages.
alter table public.coliving_homes add column if not exists price_note text;
update public.coliving_homes
   set price_note = 'Utilities included up to €65 per person per month. One-off membership and departure fees and a refundable deposit apply. Haaus will confirm the current price and availability for your dates.',
       included = (select jsonb_agg(case when x = 'Utilities' then 'Utilities, up to €65 per person per month' else x end order by o)
                     from jsonb_array_elements_text(included) with ordinality t(x, o)),
       updated_at = now()
 where source_name = 'haaus.eu' and price_note is null;

create or replace function public.coliving_page(p_key text)
 returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select jsonb_build_object(
    'show', false, 'space', v.name, 'address', h.address,
    'lat', v.lat, 'lng', v.lng, 'place', v.google_place_id,
    'coliving', jsonb_build_object(
      'area', h.area, 'city', v.city, 'min_stay', h.min_stay_days, 'stay_note', h.stay_note, 'price_note', h.price_note,
      'bedrooms', h.bedrooms, 'bathrooms', h.bathrooms, 'about', h.about,
      'included', h.included, 'shared', h.shared,
      'source', h.source_name, 'checked_on', h.checked_on,
      'photos', coalesce(v.website_photos, '[]'::jsonb),
      'rooms', coalesce((select jsonb_agg(jsonb_build_object(
          'name', r.name, 'size', r.size_m2, 'price', r.price, 'currency', r.currency,
          'bathroom', r.bathroom, 'free_from', r.free_from, 'photos', r.photos)
          order by r.free_from nulls last, r.price, r.ref)
        from public.coliving_rooms r where r.venue_id = v.id and r.status = 'live'), '[]'::jsonb)))
    from public.venues v join public.coliving_homes h on h.venue_id = v.id
   where v.type = 'coliving'
     and lower(btrim(coalesce(p_key, ''))) in (lower(v.webflow_slug), 'preview:' || h.preview_key)
   limit 1
$function$;
