-- Migration 384: Pages short of photos, by how many photos and by page
-- views (Jonathan, 3 Dec 2026: "within quality, i should easily be able
-- to see a full list of spaces, and filter on how many have only 1
-- photo, ranked by average monthly page views, and then to be able to
-- open up that listing in google, and to also have the ability to
-- [paste] google urls for missing ones, and also easily reorder").
--
-- admin_upgrades_photo_gaps gains p_photos (only pages with exactly
-- that many photos; null is every page with fewer than five) and
-- returns views_month: the page's average views a month from our own
-- counter (page_counts, people only), over the last 12 months or the
-- time since its first view if shorter. The list is ranked by it, most
-- viewed first. admin_upgrades_photo_gap_counts gives how many pages
-- have 0, 1, 2, 3 and 4 photos, for the filter.
--
-- Rows come from one place for both: photo_gap_rows().

drop function if exists public.admin_upgrades_photo_gaps(text, integer);

create or replace function public.photo_gap_rows()
returns table (venue_id uuid, n int, urls jsonb, owner boolean, views_month int)
language sql stable security definer set search_path = public as $$
  with pv as (
    select c.venue_id, sum(c.n) as views, min(c.day) as first_day
      from public.page_counts c
     where c.kind = 'view' and c.day >= current_date - 365
     group by c.venue_id)
  select v.id,
         o.n,
         o.urls,
         o.owner,
         coalesce(round(pv.views * 30.0
                        / greatest(current_date - pv.first_day + 1, 30)), 0)::int
    from public.venues v
    join public.venue_page_facts f on f.venue_id = v.id
    left join pv on pv.venue_id = v.id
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
$$;
revoke all on function public.photo_gap_rows() from public, anon, authenticated;

create or replace function public.admin_upgrades_photo_gaps(
  p_q text default null, p_limit integer default 60, p_photos integer default null)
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
               'photos', g.n,
               'urls', g.urls,
               'owner', g.owner,
               'views_month', g.views_month,
               'impact', public.upgrade_impact(v, 'photos'),
               'reason', case when g.owner then 'Its owner added ' || g.n || ' photo'
                                    || case when g.n = 1 then '' else 's' end
                                    || '; saving here changes their list too.'
                              else public.upgrade_reason(v, 'photos') end,
               'pending', case when g.owner then null else
                            (select u.status from public.page_upgrades u
                              where u.venue_id = v.id and u.kind = 'photos'
                                and u.status in ('proposed', 'approved', 'failed', 'undo_requested')
                              limit 1) end,
               'pending_urls', case when g.owner then null else
                                (select to_jsonb(public.upgrade_photo_list(
                                          coalesce(u.final_text, u.proposed_text)))
                                   from public.page_upgrades u
                                  where u.venue_id = v.id and u.kind = 'photos'
                                    and u.status in ('proposed', 'approved', 'failed')
                                  limit 1) end) as row
        from public.photo_gap_rows() g
        join public.venues v on v.id = g.venue_id
        join public.venue_page_facts f on f.venue_id = v.id
       where (p_photos is null or g.n = p_photos)
         and (q is null
              or v.name ilike '%' || q || '%'
              or coalesce(f.facts ->> 'area', v.neighbourhood, '') ilike '%' || q || '%'
              or coalesce(f.facts ->> 'region', '') ilike '%' || q || '%'
              or coalesce(v.country, '') ilike '%' || q || '%')
       order by g.views_month desc, g.n, v.name
       limit greatest(1, least(coalesce(p_limit, 60), 2000))
    ) x;
  return out;
end $$;
revoke all on function public.admin_upgrades_photo_gaps(text, integer, integer) from public, anon;
grant execute on function public.admin_upgrades_photo_gaps(text, integer, integer) to authenticated;

create or replace function public.admin_upgrades_photo_gap_counts()
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  return (select jsonb_build_object(
                   'all', count(*),
                   '0', count(*) filter (where n = 0),
                   '1', count(*) filter (where n = 1),
                   '2', count(*) filter (where n = 2),
                   '3', count(*) filter (where n = 3),
                   '4', count(*) filter (where n = 4))
            from public.photo_gap_rows());
end $$;
revoke all on function public.admin_upgrades_photo_gap_counts() from public, anon;
grant execute on function public.admin_upgrades_photo_gap_counts() to authenticated;
