-- What the place pages need for 'What coliving in <place> costs' (Jonathan chose
-- option A on 27 Dec 2026): each home's highest price, shared rooms, coworking and
-- what is included, and the id of its area.
create or replace function public.coliving_place_pages()
returns jsonb language sql stable security definer set search_path = public as $$
  with h as (
    select v.name, lower(v.webflow_slug) slug, v.website_photos ->> 0 photo, c.bedrooms, c.min_stay_days, lo.price, lo.currency, lo.per, hi.price hi, sh.price sp, sh.currency sc, sh.per su,
           case when c.shared::text ~* 'cowork' or c.included::text ~* 'cowork' then 1 end cw, c.included, c.place_id, c.area_place_id,
           p.name place, a.name area, p.parent_id country_id
      from venues v join coliving_homes c on c.venue_id = v.id
      join coliving_places_shown p on p.id = c.place_id left join coliving_places_shown a on a.id = c.area_place_id
      left join lateral (select r.price, r.currency, r.per from coliving_rooms r
        where r.venue_id = v.id and r.status = 'live' and not r.shared and r.price is not null
        order by (r.per = 'month') desc, (r.per = '4 weeks') desc, r.price limit 1) lo on true
      left join lateral (select max(r.price) price from coliving_rooms r
        where r.venue_id = v.id and r.status = 'live' and not r.shared and r.per = lo.per and r.currency = lo.currency) hi on true
      left join lateral (select r.price, r.currency, r.per from coliving_rooms r
        where r.venue_id = v.id and r.status = 'live' and r.shared and r.price is not null
        order by (r.per = 'month') desc, r.price limit 1) sh on true
     where v.type = 'coliving' and v.website_status = 'released' and v.webflow_slug is not null and v.website_retired_at is null),
  m as (select h.*, w.id pid from h cross join lateral (values (h.place_id), (h.area_place_id), (h.country_id)) w(id) where w.id is not null)
  select coalesce(jsonb_agg(x order by x ->> 'slug'), '[]'::jsonb) from (
    select jsonb_build_object('id', p.id, 'slug', p.slug, 'name', p.name, 'country', p.country, 'region_id', p.region_id,
             'level', p.level, 'parent', u.name,
             'item', z.webflow_item_id, 'hash', z.webflow_hash, 'live_at', z.webflow_live_at, 'homes', count(*),
             'photo', (array_agg(m.photo order by m.name))[1],
             'list', jsonb_agg(jsonb_build_object('n', m.name, 's', m.slug, 'b', m.bedrooms, 'd', m.min_stay_days, 'p', m.price, 'c', m.currency, 'u', m.per, 'hi', m.hi, 'sp', m.sp, 'sc', m.sc, 'su', m.su, 'w', m.cw, 'i', m.included,
                       'ai', case p.level when 'country' then m.place_id when 'region' then m.area_place_id end,
                       'a', case p.level when 'country' then m.place when 'region' then m.area end)
                       order by case p.level when 'country' then m.place when 'region' then m.area end nulls last, m.name)) x
      from m join coliving_places_shown p on p.id = m.pid join coliving_places z on z.id = p.id
      left join coliving_places_shown u on u.id = p.parent_id
     group by p.id, p.slug, p.name, p.country, p.region_id, p.level, u.name, z.webflow_item_id, z.webflow_hash, z.webflow_live_at
    -- A page that is already there stays, even if a home leaves.
    having z.webflow_item_id is not null
        or (count(*) >= 5 and (p.level <> 'country' or count(distinct m.place_id) >= 2))) t
$$;
revoke all on function public.coliving_place_pages() from public, anon, authenticated;
grant execute on function public.coliving_place_pages() to service_role;
