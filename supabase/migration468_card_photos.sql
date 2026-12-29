-- Migration 468: photos to flick through on the cards of the lists
-- (app/web/cardpics.js; Jonathan, 29 Dec 2026, option A). Two things:
--  1. card_photos(slug): the photos on a live space's own page, asked for
--     when a visitor goes for the arrows.
--  2. np, how many there are, in the two lists the pages are drawn from
--     (location_spaces and coliving_dir). One photo or none: no np.
-- The two functions are changed where they stand, so whatever else they have
-- gained stays. Safe to run twice.
create or replace function public.card_photos(p_slug text)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce((
    select case when v.type = 'coliving' then
                  case when jsonb_typeof(v.website_photos) = 'array' then v.website_photos end
                else case when jsonb_typeof(f.facts -> 'photo_urls') = 'array' then f.facts -> 'photo_urls' end end
      from public.venues v left join public.venue_page_facts f on f.venue_id = v.id
     where lower(v.webflow_slug) = lower(p_slug) and v.website_status = 'released' and v.website_retired_at is null
     order by v.updated_at desc limit 1), '[]'::jsonb)
$$;
revoke all on function public.card_photos(text) from public;
grant execute on function public.card_photos(text) to anon, authenticated;

do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.location_spaces()'::regprocedure);
  if d !~ '''np''' then
    n := replace(d, '''pv'', nullif(pvc.n, 0),',
      '''pv'', nullif(pvc.n, 0),' || chr(10) ||
      '           ''np'', case when jsonb_typeof(pf.facts -> ''photo_urls'') = ''array'' and jsonb_array_length(pf.facts -> ''photo_urls'') > 1' || chr(10) ||
      '                      then jsonb_array_length(pf.facts -> ''photo_urls'') end,');
    if n = d then raise exception 'location_spaces: place for np not found'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.coliving_dir()'::regprocedure);
  if d !~ '''np''' then
    n := replace(d, 'v.website_photos ->> 0 ph,', 'v.website_photos ->> 0 ph,' || chr(10) ||
      '           case when jsonb_typeof(v.website_photos) = ''array'' and jsonb_array_length(v.website_photos) > 1 then jsonb_array_length(v.website_photos) end np,');
    if n = d then raise exception 'coliving_dir: place for np not found'; end if;
    d := n;
    n := replace(d, '''ph'', h.ph,', '''ph'', h.ph, ''np'', h.np,');
    if n = d then raise exception 'coliving_dir: place for np not found (2)'; end if;
    execute n;
  end if;
end $do$;
