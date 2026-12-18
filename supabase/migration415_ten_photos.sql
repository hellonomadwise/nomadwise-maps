-- Migration 415: owners' pages carry up to ten photos.
--
-- Jonathan, 11 Dec 2026 (NODE Bali's posters): "should be possible to
-- have more than 5", then "maybe limit of 10"; go given 18 Dec. The
-- page still shows three in its main display; "Show all photos" opens
-- all of them. Webflow's Images entry holds five, so the first five
-- stay there and the page script reads the rest with page_more_photos.
--
--   owner_first_photos: an owner's draft keeps ten (was five).
--   admin_owner_photos_set (founder Edit photos on an owner's page):
--     up to ten; the editor holds five, so an owner's photos 6 to 10
--     are kept when a founder saves the first five.
--   page_more_photos(slug): photos 6 to 10 of the owner's list, for
--     the page's photo viewer.

create or replace function public.owner_first_photos(p jsonb)
returns jsonb
language sql
immutable
as $$
  select case when jsonb_typeof(p) = 'array'
              then coalesce((select jsonb_agg(x.e order by x.n)
                               from jsonb_array_elements(p) with ordinality x(e, n)
                              where x.n <= 10), '[]'::jsonb)
              else '[]'::jsonb end
$$;

create or replace function public.admin_owner_photos_set(p_venue uuid, p_urls text[], p_seen text[] default null)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v    public.venues;
  urls text[];
  cur  text[];
  prob text;
  u    text;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into v from public.venues where id = p_venue for update;
  if v.id is null or not public.upgrade_page_is_live(v) then
    raise exception 'That page is not live on the website.';
  end if;
  urls := array(select trim(x) from unnest(coalesce(p_urls, '{}'::text[])) x
                 where trim(x) like 'http%');
  if coalesce(array_length(urls, 1), 0) = 0 then
    raise exception 'Add at least one photo.';
  end if;
  urls := urls[1:10];
  -- (the checks are for the five the page's own entry holds)
  prob := public.upgrade_text_problem('photos', to_jsonb(urls[1:5])::text);
  if prob <> '' then
    raise exception '%', prob;
  end if;
  cur := array(select jsonb_array_elements_text(
                 case when jsonb_typeof(v.owner_content -> 'photos') = 'array'
                      then v.owner_content -> 'photos' else '[]'::jsonb end));
  if p_seen is not null and p_seen[1:5] is distinct from cur[1:5] then
    raise exception 'The photos for this page have changed since this list was loaded. Refresh and try again.';
  end if;
  -- The founder editor holds five: the owner's photos 6 to 10 stay.
  if array_length(urls, 1) <= 5 and coalesce(array_length(cur, 1), 0) > 5 then
    foreach u in array cur[6:10] loop
      if not u = any(urls) and array_length(urls, 1) < 10 then
        urls := urls || u;
      end if;
    end loop;
  end if;
  if urls = cur then
    raise exception 'These are the photos already on the page.';
  end if;
  update public.venues
     set owner_content = jsonb_set(coalesce(owner_content, '{}'::jsonb), '{photos}', to_jsonb(urls)),
         website_photos = to_jsonb(urls),
         listing_sync_requested_at = now(),
         listing_synced_at = null
   where id = v.id;
  return array_length(urls, 1);
end $$;

create or replace function public.page_more_photos(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select jsonb_agg(x.e order by x.n)
      from public.venues v,
           jsonb_array_elements(case when jsonb_typeof(v.owner_content -> 'photos') = 'array'
                                     then v.owner_content -> 'photos' else '[]'::jsonb end)
             with ordinality x(e, n)
     where v.webflow_slug = lower(p_slug)
       and x.n between 6 and 10
       and x.e #>> '{}' like 'https://%'), '[]'::jsonb)
$$;
grant execute on function public.page_more_photos(text) to anon, authenticated;
