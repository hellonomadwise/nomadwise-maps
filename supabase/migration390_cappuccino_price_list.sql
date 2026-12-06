-- Migration 390: a work list of cafe pages with no cappuccino price
-- (Jonathan, 6 Dec 2026: "I'm wanting to work on increasing the number
-- of cafes listed with their prices. So might be wanting to review
-- spaces we don't yet have prices for, looking at menus on Google to
-- obtain prices").
--
-- coffee_gap_rows(): live cafe pages with no price anywhere (not on the
-- page, not saved in the app, not the owner's), with average views a
-- month as in photo_gap_rows (migration 384), so the most viewed come
-- first. admin_coffee_gaps lists them with a price from another cafe in
-- the same city, as a hint for the currency and how it is written;
-- admin_coffee_gap_counts gives the totals and the cities with the most
-- missing. Saving goes through admin_set_coffee_price (migration 386).

create or replace function public.coffee_gap_rows()
returns table (venue_id uuid, region text, views_month int)
language sql stable security definer set search_path = public as $$
  with pv as (
    select c.venue_id, sum(c.n) as views, min(c.day) as first_day
      from public.page_counts c
     where c.kind = 'view' and c.day >= current_date - 365
     group by c.venue_id)
  select v.id,
         nullif(btrim(coalesce(f.facts ->> 'region', '')), ''),
         coalesce(round(pv.views * 30.0
                        / greatest(current_date - pv.first_day + 1, 30)), 0)::int
    from public.venues v
    left join public.venue_page_facts f on f.venue_id = v.id
    left join pv on pv.venue_id = v.id
   where v.type = 'cafe'
     and v.webflow_cms_id is not null
     and public.upgrade_page_is_live(v)
     and nullif(btrim(coalesce(f.facts ->> 'coffee', '')), '') is null
     and (v.coffee_price_at is null or nullif(btrim(coalesce(v.coffee_price, '')), '') is null)
     and nullif(btrim(coalesce(v.owner_content -> 'prices' ->> 'coffee', '')), '') is null
$$;
revoke all on function public.coffee_gap_rows() from public, anon, authenticated;

create or replace function public.admin_coffee_gaps(
  p_q text default null, p_limit integer default 60)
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
               'venue_id', v.id, 'name', v.name,
               'area', coalesce(f.facts ->> 'area', v.neighbourhood),
               'region', g.region,
               'country', v.country, 'slug', v.webflow_slug,
               'place_id', v.google_place_id,
               'views_month', g.views_month,
               'hint', (select nullif(btrim(f2.facts ->> 'coffee'), '')
                          from public.venue_page_facts f2
                          join public.venues v2 on v2.id = f2.venue_id
                         where v2.type = 'cafe' and v2.id <> v.id
                           and g.region is not null
                           and f2.facts ->> 'region' = g.region
                           and nullif(btrim(f2.facts ->> 'coffee'), '') is not null
                           and f2.facts ->> 'coffee' ~ '\d'
                         order by f2.updated_at desc nulls last
                         limit 1)) as row
        from public.coffee_gap_rows() g
        join public.venues v on v.id = g.venue_id
        left join public.venue_page_facts f on f.venue_id = v.id
       where q is null
          or v.name ilike '%' || q || '%'
          or coalesce(f.facts ->> 'area', v.neighbourhood, '') ilike '%' || q || '%'
          or coalesce(g.region, '') ilike '%' || q || '%'
          or coalesce(v.country, '') ilike '%' || q || '%'
       order by g.views_month desc, v.name
       limit greatest(1, least(coalesce(p_limit, 60), 2000))
    ) x;
  return out;
end $$;
revoke all on function public.admin_coffee_gaps(text, integer) from public, anon;
grant execute on function public.admin_coffee_gaps(text, integer) to authenticated;

create or replace function public.admin_coffee_gap_counts()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  missing int;
  total   int;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select count(*) into missing from public.coffee_gap_rows();
  select count(*) into total from public.venues v
   where v.type = 'cafe' and v.webflow_cms_id is not null
     and public.upgrade_page_is_live(v);
  return jsonb_build_object(
    'missing', missing,
    'total', total,
    'regions', coalesce((select jsonb_agg(jsonb_build_object('region', r.region, 'n', r.n)
                                          order by r.n desc, r.region)
                           from (select g.region, count(*) n
                                   from public.coffee_gap_rows() g
                                  where g.region is not null
                                  group by g.region
                                  order by count(*) desc, g.region
                                  limit 12) r), '[]'::jsonb));
end $$;
revoke all on function public.admin_coffee_gap_counts() from public, anon;
grant execute on function public.admin_coffee_gap_counts() to authenticated;
