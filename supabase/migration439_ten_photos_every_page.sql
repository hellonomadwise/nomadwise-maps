-- Migration 439: every page can have up to ten photos.
--
-- Jonathan, 24 Dec 2026 (Co404 Oaxaca, "Five already. Remove one
-- first."): "It should be possible to initially select up to 10 images
-- if there are photos that are good enough". Owners' pages have had ten
-- since migration 415. Webflow's entry holds five, so the first five go
-- there as before, and scripts/web_photos_more.py makes our own small
-- copies of photos 6 to 10, which the page's photo viewer reads with
-- page_more_photos.
--
--   venues.website_photos_more: the copies of photos 6 to 10.
--   venues.website_photos_more_for: which links they were made from, so
--     a changed list is made again and an old one is never shown.

alter table public.venues
  add column if not exists website_photos_more jsonb,
  add column if not exists website_photos_more_for text;

-- Photos 6 to 10 of a list.
create or replace function public.photos_six_to_ten(p jsonb)
returns jsonb language sql immutable as $$
  select case when jsonb_typeof(p) = 'array'
              then coalesce((select jsonb_agg(x.e order by x.n)
                               from jsonb_array_elements(p) with ordinality x(e, n)
                              where x.n between 6 and 10), '[]'::jsonb)
              else '[]'::jsonb end
$$;

-- What the script still has to copy.
create or replace function public.photos_more_todo(p_limit integer default 20)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(t.x), '[]'::jsonb) from (
    select jsonb_build_object('id', v.id, 'slug', coalesce(v.webflow_slug, v.name), 'name', v.name,
             'urls', m.u, 'for', md5(m.u::text)) x
      from public.venues v cross join lateral (select public.photos_six_to_ten(v.website_photos) u) m
     where m.u <> '[]'::jsonb
       and (v.website_approved_at is not null or v.website_status in ('released', 'published_hidden'))
       and not public.upgrade_owner_photos(v)
       and v.website_photos_more_for is distinct from md5(m.u::text)
     order by v.website_approved_at desc nulls last
     limit greatest(1, least(coalesce(p_limit, 20), 50))) t
$$;
revoke all on function public.photos_more_todo(integer) from public, anon, authenticated;
grant execute on function public.photos_more_todo(integer) to service_role;

create or replace function public.page_more_photos(p_slug text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((
    select jsonb_agg(x.e order by x.n)
      from public.venues v
      cross join lateral jsonb_array_elements(
             case when public.upgrade_owner_photos(v) then public.photos_six_to_ten(v.owner_content -> 'photos')
                  when jsonb_typeof(v.website_photos_more) = 'array'
                   and v.website_photos_more_for = md5(public.photos_six_to_ten(v.website_photos)::text)
                  then v.website_photos_more
                  else '[]'::jsonb end) with ordinality x(e, n)
     where v.webflow_slug = lower(p_slug)
       and x.e #>> '{}' like 'https://%'), '[]'::jsonb)
$$;
grant execute on function public.page_more_photos(text) to anon, authenticated;

-- The photo editor now holds ten.
do $$
declare d text; o text;
begin
  -- An owner's page: photos 6 to 10 stay when the list was opened with
  -- five or fewer (Page upgrades shows the page's own five); a list
  -- opened in full is saved as it is.
  d := pg_get_functiondef('public.admin_owner_photos_set(uuid, text[], text[])'::regprocedure); o := d;
  if position('migration 439' in d) = 0 then
    d := replace(d, 'if array_length(urls, 1) <= 5 and coalesce(array_length(cur, 1), 0) > 5 then',
      '-- (migration 439)
  if p_seen is not null and coalesce(array_length(p_seen, 1), 0) <= 5
     and coalesce(array_length(cur, 1), 0) > 5 then');
    if d = o then raise exception 'admin_owner_photos_set anchor'; end if;
    execute d;
  end if;

  d := pg_get_functiondef('public.admin_upgrade_photos(uuid, text[], text[])'::regprocedure); o := d;
  if position('migration 439' in d) = 0 then
    d := replace(d, '  rid    uuid;
begin', '  rid    uuid;
  cur_   text[];
  all_   text[];
  more_  boolean := false;
  u_     text;
begin');
    if d = o then raise exception 'admin_upgrade_photos anchor 1'; end if; o := d;
    d := replace(d, 'x where trim(x) <> '''');
  txt :=', 'x where trim(x) <> '''');
  -- Up to ten (migration 439): the first five go through the queue to
  -- Webflow, all of them are kept on the space, and the script copies
  -- photos 6 to 10 for the page''s viewer.
  all_ := urls[1:10];
  cur_ := array(select jsonb_array_elements_text(
            case when jsonb_typeof(v.website_photos) = ''array'' then v.website_photos else ''[]''::jsonb end));
  if p_seen is not null and coalesce(array_length(p_seen, 1), 0) <= 5 and coalesce(array_length(cur_, 1), 0) > 5 then
    foreach u_ in array cur_[6:10] loop
      if not u_ = any(all_) and coalesce(array_length(all_, 1), 0) < 10 then all_ := all_ || u_; end if;
    end loop;
  end if;
  if coalesce(array_length(all_, 1), 0) > 5 then
    if (select count(distinct x) from unnest(all_) x) < array_length(all_, 1) then
      raise exception ''The same photo is in there twice.'';
    end if;
    prob := public.upgrade_text_problem(''photos'', to_jsonb(all_[6:10])::text);
    if prob <> '''' then raise exception ''%'', prob; end if;
  end if;
  if (coalesce(array_length(all_, 1), 0) > 5 or coalesce(array_length(cur_, 1), 0) > 5)
     and coalesce(array_length(all_, 1), 0) > 0 and all_ is distinct from cur_ then
    update public.venues set website_photos = to_jsonb(all_), website_photos_auto = false where id = v.id;
    more_ := true;
  end if;
  urls := all_[1:5];
  txt :=');
    if d = o then raise exception 'admin_upgrade_photos anchor 2'; end if; o := d;
    d := replace(d, '  if urls = before then
', '  if urls = before then
    if more_ then return null; end if;
');
    if d = o then raise exception 'admin_upgrade_photos anchor 3'; end if;
    execute d;
  end if;
end $$;
