-- Migration 381: a founder can fill in the photos of a page whose owner
-- has added their own (Jonathan, 2 Dec 2026: "this cafe owner, uploaded
-- 2 photos, where it overwrote the previous 5 photos I added for them
-- ... I want to be able to edit and add 3 more, by doing copy image
-- address ... the same as when I'm creating / reviewing a new
-- listing").
--
-- Until now Page upgrades left these pages alone ("they are changed in
-- the Owner account"). Now:
--   * Photo gaps lists them too, counting the owner's photos, marked
--     'owner': true.
--   * Saving photos for such a page writes the owner's own photo list
--     (owner_content.photos, which the page is built from, and
--     website_photos) and asks for the page to be written again, as an
--     owner's own save does. The owner sees the same list in their
--     Owner account. No page_upgrades row: the listing sync writes it.

create or replace function public.admin_owner_photos_set(
  p_venue uuid, p_urls text[], p_seen text[] default null)
returns int language plpgsql security definer set search_path = public as $$
declare
  v    public.venues;
  urls text[];
  cur  text[];
  prob text;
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
  urls := urls[1:5];
  prob := public.upgrade_text_problem('photos', to_jsonb(urls)::text);
  if prob <> '' then
    raise exception '%', prob;
  end if;
  cur := array(select jsonb_array_elements_text(
                 case when jsonb_typeof(v.owner_content -> 'photos') = 'array'
                      then v.owner_content -> 'photos' else '[]'::jsonb end));
  if p_seen is not null and p_seen is distinct from cur then
    raise exception 'The photos for this page have changed since this list was loaded. Refresh and try again.';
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
revoke all on function public.admin_owner_photos_set(uuid, text[], text[]) from public, anon;
grant execute on function public.admin_owner_photos_set(uuid, text[], text[]) to authenticated;

-- Saving photos from Page upgrades: an owner's page goes the owner way.
do $$
declare def text;
begin
  def := pg_get_functiondef('public.admin_upgrade_photos(uuid, text[], text[])'::regprocedure);
  if def not like '%admin_owner_photos_set%' then
    def := replace(def,
      $o$  if public.upgrade_owner_photos(v) then
    raise exception 'This page shows its owner''s own photos; they are changed in the Owner account.';
  end if;$o$,
      $n$  if public.upgrade_owner_photos(v) then
    -- The owner's own list (migration 381).
    perform public.admin_owner_photos_set(p_venue, p_urls, p_seen);
    return null;
  end if;$n$);
    execute def;
  end if;
end $$;

-- Photo gaps: owner pages too, counted by the owner's photos.
create or replace function public.admin_upgrades_photo_gaps(p_q text default null, p_limit integer default 60)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  q   text := nullif(trim(coalesce(p_q, '')), '');
  out jsonb;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select coalesce(jsonb_agg(x.row), '[]'::jsonb) into out
    from (
      select jsonb_build_object(
               'venue_id', v.id, 'name', v.name, 'type', v.type,
               'area', coalesce(f.facts ->> 'area', v.neighbourhood),
               'region', f.facts ->> 'region',
               'country', v.country, 'slug', v.webflow_slug,
               'place_id', v.google_place_id,
               'photos', o.n,
               'urls', o.urls,
               'owner', o.owner,
               'impact', public.upgrade_impact(v, 'photos'),
               'reason', case when o.owner then 'Its owner added ' || o.n || ' photo'
                                    || case when o.n = 1 then '' else 's' end
                                    || '; saving here changes their list too.'
                              else public.upgrade_reason(v, 'photos') end,
               'pending', case when o.owner then null else
                            (select u.status from public.page_upgrades u
                              where u.venue_id = v.id and u.kind = 'photos'
                                and u.status in ('proposed', 'approved', 'failed', 'undo_requested')
                              limit 1) end,
               -- What a change still on its way holds, so "Change"
               -- starts from that and not from the page's older list.
               'pending_urls', case when o.owner then null else
                                (select to_jsonb(public.upgrade_photo_list(
                                          coalesce(u.final_text, u.proposed_text)))
                                   from public.page_upgrades u
                                  where u.venue_id = v.id and u.kind = 'photos'
                                    and u.status in ('proposed', 'approved', 'failed')
                                  limit 1) end) as row
        from public.venues v
        join public.venue_page_facts f on f.venue_id = v.id
        cross join lateral (
          select public.upgrade_owner_photos(v) as owner,
                 case when public.upgrade_owner_photos(v)
                      then jsonb_array_length(v.owner_content -> 'photos')
                      else (f.facts ->> 'photos')::int end as n,
                 case when public.upgrade_owner_photos(v)
                      then v.owner_content -> 'photos'
                      else coalesce(f.facts -> 'photo_urls', '[]'::jsonb) end as urls) o
       where public.upgrade_page_is_live(v)
         and o.n is not null
         and o.n < 5
         and (q is null
              or v.name ilike '%' || q || '%'
              or coalesce(f.facts ->> 'area', v.neighbourhood, '') ilike '%' || q || '%'
              or coalesce(f.facts ->> 'region', '') ilike '%' || q || '%'
              or coalesce(v.country, '') ilike '%' || q || '%')
       order by public.upgrade_impact(v, 'photos') desc, o.n, v.name
       limit greatest(1, least(coalesce(p_limit, 60), 300))
    ) x;
  return out;
end $$;
