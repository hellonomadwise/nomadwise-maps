-- Migration 404: suggested photos for live pages short of photos
-- (Jonathan, 12 Dec 2026: "is it possible to iterate through existing
-- listings that dont have enough, starting with those that have only 1
-- photo or have less than 4 photos and have the highest number of
-- views"; he chose the top 100 and to check them first).
--
-- The photo suggester (scripts/photo_suggest.py) now also takes live
-- pages from photo_gap_rows(): fewer than four photos, not an owner's
-- page, at least five views a month, the most viewed first, a few per
-- run, and stops for good once 100 pages have had suggestions (Google
-- charges for each photo link it has not resolved before). The scored
-- shortlist is kept on the venue; Pages short of photos shows it large
-- and "Use these 5" sends it through admin_upgrade_photos as before.

alter table public.venues
  add column if not exists live_photo_suggestions jsonb,
  add column if not exists live_photo_suggested_at timestamptz;

-- The next live pages to find photos for, for the suggester.
create or replace function public.live_photo_todo(p_limit integer default 3)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  done int;
  out  jsonb;
begin
  select count(*) into done from public.venues where live_photo_suggested_at is not null;
  if done >= 100 then
    return '[]'::jsonb;
  end if;
  select coalesce(jsonb_agg(x.row), '[]'::jsonb) into out
    from (
      select jsonb_build_object(
               'id', v.id, 'name', v.name,
               'google_place_id', v.google_place_id,
               'google_photo_urls', v.google_photo_urls,
               'photos', v.g_details -> 'photos',
               'page_photos', g.n,
               'views_month', g.views_month) as row
        from public.photo_gap_rows() g
        join public.venues v on v.id = g.venue_id
       where not g.owner
         and g.n < 4
         and g.views_month >= 5
         and v.live_photo_suggested_at is null
         and v.google_place_id is not null
       order by g.views_month desc, g.n, v.name
       limit greatest(1, least(coalesce(p_limit, 3), least(10, 100 - done)))
    ) x;
  return out;
end $$;
revoke all on function public.live_photo_todo(integer) from public, anon, authenticated;
grant execute on function public.live_photo_todo(integer) to service_role;

-- "Not these": the card stops showing the suggestions.
create or replace function public.admin_live_photos_dismiss(p_venue uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  update public.venues
     set live_photo_suggestions = '[]'::jsonb
   where id = p_venue;
end $$;
revoke all on function public.admin_live_photos_dismiss(uuid) from public, anon;
grant execute on function public.admin_live_photos_dismiss(uuid) to authenticated;

-- Pages short of photos: each row carries its suggested photos (the
-- five picked, in the order chosen) when there are any.
do $$
declare def text;
begin
  def := pg_get_functiondef('public.admin_upgrades_photo_gaps(text, integer, integer)'::regprocedure);
  if def not like '%live_photo_suggestions%' then
    if def not like '%''views_month'', g.views_month,%' then
      raise exception 'admin_upgrades_photo_gaps: marker not found';
    end if;
    def := replace(def, $o$'views_month', g.views_month,$o$,
      $n$'views_month', g.views_month,
               'suggested', (select coalesce(jsonb_agg(c -> 'uri' order by (c ->> 'pick')::int), '[]'::jsonb)
                               from jsonb_array_elements(coalesce(v.live_photo_suggestions, '[]'::jsonb)) c
                              where c ? 'pick'),$n$);
    execute def;
  end if;
end $$;
