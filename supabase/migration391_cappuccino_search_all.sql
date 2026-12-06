-- Migration 391: the Cappuccino prices search finds every space, not
-- only cafe pages without a price (Jonathan, 6 Dec 2026, typing "geck"
-- for Gecko Coffeehouse: "this search bar isn't showing spaces listed,
-- i should be able to easily filter").
--
-- With no search, admin_coffee_gaps is as before: live cafe pages with
-- no price, most viewed first. With a search it looks through every
-- space on the map (cafes and coworking, with a page or not) by name,
-- area, city or country, those without a price first, and says for
-- each what price it has now and where from (the owner's, the page's,
-- or saved in the app), and whether it has a page yet. The city
-- buttons (p_region) still narrow the list of cafes without a price.

drop function if exists public.admin_coffee_gaps(text, integer);

create or replace function public.admin_coffee_gaps(
  p_q text default null, p_limit integer default 60, p_region text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  q   text := nullif(trim(coalesce(p_q, '')), '');
  out jsonb;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  with base as (
    select v.id, g.views_month, g.region
      from public.coffee_gap_rows() g
      join public.venues v on v.id = g.venue_id
     where q is null
       and (nullif(btrim(coalesce(p_region, '')), '') is null or g.region = p_region)
    union all
    select v.id,
           coalesce((select round(sum(c.n) * 30.0
                                  / greatest(current_date - min(c.day) + 1, 30))::int
                       from public.page_counts c
                      where c.venue_id = v.id and c.kind = 'view'
                        and c.day >= current_date - 365), 0),
           nullif(btrim(coalesce(f.facts ->> 'region', '')), '')
      from public.venues v
      left join public.venue_page_facts f on f.venue_id = v.id
     where q is not null
       and (v.name ilike '%' || q || '%'
            or coalesce(f.facts ->> 'area', v.neighbourhood, '') ilike '%' || q || '%'
            or coalesce(f.facts ->> 'region', v.city, '') ilike '%' || q || '%'
            or coalesce(v.country, '') ilike '%' || q || '%')
  ),
  rows as (
    select b.*, v.name, v.type, v.country, v.webflow_slug, v.google_place_id, v.neighbourhood,
           v.webflow_cms_id is not null and public.upgrade_page_is_live(v) as live,
           nullif(btrim(coalesce(v.owner_content -> 'prices' ->> 'coffee', '')), '') as owner_p,
           case when v.coffee_price_at is not null then nullif(btrim(coalesce(v.coffee_price, '')), '') end as app_p,
           nullif(btrim(coalesce(f.facts ->> 'coffee', '')), '') as page_p,
           f.facts ->> 'area' as area
      from base b
      join public.venues v on v.id = b.id
      left join public.venue_page_facts f on f.venue_id = v.id
  )
  select coalesce(jsonb_agg(x.row), '[]'::jsonb) into out
    from (
      select jsonb_build_object(
               'venue_id', r.id, 'name', r.name, 'type', r.type,
               'area', coalesce(r.area, r.neighbourhood),
               'region', r.region,
               'country', r.country, 'slug', case when r.live then r.webflow_slug end,
               'place_id', r.google_place_id,
               'views_month', r.views_month,
               'price', coalesce(r.owner_p, r.app_p, r.page_p),
               'price_from', case when r.owner_p is not null then 'owner'
                                  when r.app_p is not null then 'app'
                                  when r.page_p is not null then 'page' end,
               'has_page', r.live,
               'hint', (select nullif(btrim(f2.facts ->> 'coffee'), '')
                          from public.venue_page_facts f2
                          join public.venues v2 on v2.id = f2.venue_id
                         where v2.type = 'cafe' and v2.id <> r.id
                           and r.region is not null
                           and f2.facts ->> 'region' = r.region
                           and f2.facts ->> 'coffee' ~ '\d'
                         order by f2.updated_at desc nulls last
                         limit 1)) as row
        from rows r
       order by (coalesce(r.owner_p, r.app_p, r.page_p) is not null), r.views_month desc, r.name
       limit greatest(1, least(coalesce(p_limit, 60), 2000))
    ) x;
  return out;
end $$;
revoke all on function public.admin_coffee_gaps(text, integer, text) from public, anon;
grant execute on function public.admin_coffee_gaps(text, integer, text) to authenticated;
