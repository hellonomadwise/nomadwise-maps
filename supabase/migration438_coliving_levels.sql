-- Migration 438: coliving has the same three levels as coworking (Jonathan,
-- 24 Dec 2026: "i want there to be consistency with the structures of
-- region pages and location pages within the coliving side of things,
-- compared with coworking"). Coworking: /country/spain, /region/barcelona,
-- /locations/canggu. Coliving, all under one address: /coliving/spain,
-- /coliving/barcelona, /coliving/bali-canggu.
--
-- coliving_places held the middle level only. Now each row has a level and
-- the row above it. Worked out from the homes, nobody keeps it by hand; an
-- area that coworking also has shows the Location's own name.
-- A page of its own: five homes (a country: five homes in two places).
--
-- And sitemap_added_at, so the coliving pages have their own Sitemap step
-- in the control centre and leave the coworking one.

alter table public.coliving_places
  add column if not exists level text not null default 'region',
  add column if not exists parent_id uuid references public.coliving_places(id) on delete set null,
  add column if not exists location_id text,
  add column if not exists flag text, -- the country's flag picture, written by webflow_homes.py
  add column if not exists sitemap_added_at timestamptz;
do $$ begin
  alter table public.coliving_places add constraint coliving_places_level_ok check (level in ('country', 'region', 'location'));
exception when duplicate_object then null; end $$;

alter table public.coliving_homes
  add column if not exists area_place_id uuid references public.coliving_places(id) on delete set null;

-- Finding a region never lands on a country or an area of the same name.
do $$
declare d text; o text;
begin
  d := pg_get_functiondef('public.coliving_place_pick(text,text,text)'::regprocedure); o := d;
  if position('level = ''region''' in d) = 0 then
    d := replace(d, 'select id into id_ from coliving_places
   where coliving_slug(name)', 'select id into id_ from coliving_places
   where level = ''region'' and coliving_slug(name)');
    if d = o then raise exception 'coliving_place_pick anchor'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('public.coliving_places_fill()'::regprocedure); o := d;
  if position('coliving_levels_fill' in d) = 0 then
    d := replace(d, 'where p.region_id is null
', 'where p.region_id is null and p.level = ''region''
');
    if d = o then raise exception 'coliving_places_fill anchor 1'; end if; o := d;
    d := replace(d, '  return n;
end', '  perform coliving_levels_fill();
  return n;
end');
    if d = o then raise exception 'coliving_places_fill anchor 2'; end if;
    execute d;
  end if;
end $$;

-- The level above each region (its country) and below it (its areas).
create or replace function public.coliving_levels_fill()
returns void language plpgsql security definer set search_path = public as $$
declare x record; id_ uuid; s text; nm text;
begin
  for x in select p.id, coalesce(r.country, p.country) ct from coliving_places p left join webflow_regions r on r.id = p.region_id
            where p.level = 'region' and p.parent_id is null and exists (select 1 from coliving_homes h where h.place_id = p.id) loop
    select id into id_ from coliving_places where level = 'country' and coliving_country_key(name) = coliving_country_key(x.ct) limit 1;
    if id_ is null then
      -- The country as the coworking pages call it.
      select name into nm from webflow_countries where coliving_country_key(name) = coliving_country_key(x.ct) order by name limit 1;
      nm := coalesce(nm, x.ct); s := coliving_slug(nm);
      if exists (select 1 from coliving_places where slug = s) then s := s || '-country'; end if;
      insert into coliving_places (slug, name, country, level) values (s, nm, nm, 'country') returning id into id_;
    end if;
    update coliving_places set parent_id = id_ where id = x.id;
  end loop;

  -- A home that has moved to another region or area is looked up again.
  update coliving_homes h set area_place_id = null
    from coliving_places a, venues v left join webflow_locations l on l.id = v.webflow_location_id
   where a.id = h.area_place_id and v.id = h.venue_id
     and (a.parent_id is distinct from h.place_id
          or coliving_slug(a.name) <> coliving_slug(coalesce(l.name, h.area, '')));
  for x in select h.venue_id, h.place_id, p.slug pslug, coalesce(r.country, p.country) ct, v.webflow_location_id lid,
                  btrim(coalesce(l.name, h.area)) area
             from coliving_homes h join venues v on v.id = h.venue_id
             join coliving_places p on p.id = h.place_id left join webflow_regions r on r.id = p.region_id
             left join webflow_locations l on l.id = v.webflow_location_id
            where h.area_place_id is null and coliving_slug(coalesce(l.name, h.area, '')) not in ('', coliving_slug(coalesce(r.name, p.name))) loop
    id_ := null;
    select id into id_ from coliving_places where level = 'location' and parent_id = x.place_id and coliving_slug(name) = coliving_slug(x.area) limit 1;
    if id_ is null then
      s := x.pslug || '-' || coliving_slug(x.area);
      if exists (select 1 from coliving_places where slug = s) then s := s || '-area'; end if;
      insert into coliving_places (slug, name, country, level, parent_id, location_id)
      values (s, x.area, x.ct, 'location', x.place_id, x.lid) returning id into id_;
    elsif x.lid is not null then
      update coliving_places set location_id = x.lid where id = id_ and location_id is distinct from x.lid;
    end if;
    update coliving_homes set area_place_id = id_ where venue_id = x.venue_id;
  end loop;
end $$;
revoke all on function public.coliving_levels_fill() from public, anon, authenticated;
grant execute on function public.coliving_levels_fill() to service_role;

create or replace view public.coliving_places_shown with (security_invoker = true) as
  select p.id, p.slug, coalesce(l.name, r.name, p.name) as name, coalesce(r.country, p.country) as country,
         p.region_id, r.slug as region_slug, p.level, p.parent_id, l.slug as location_slug, p.flag
    from public.coliving_places p left join public.webflow_regions r on r.id = p.region_id
    left join public.webflow_locations l on l.id = p.location_id;
revoke all on public.coliving_places_shown from anon, authenticated;
grant select on public.coliving_places_shown to service_role;

-- The directory's data: 'places' now holds all three levels ('lv': c, r or
-- l; 'u': the level above), a home its region 'g', area 'k' and 'l', and
-- country 'y'.
create or replace function public.coliving_dir()
returns jsonb language sql stable security definer set search_path = public as $$
  with h as (
    select v.id, v.name, lower(v.webflow_slug) slug, v.lat, v.lng, v.website_photos ->> 0 ph,
           p.id pid, p.slug pslug, c.area_place_id aid, a.slug aslug, a.name area, p.parent_id cid, y.slug yslug,
           c.min_stay_days, c.bedrooms, c.shared, c.included
      from venues v join coliving_homes c on c.venue_id = v.id
      join coliving_places_shown p on p.id = c.place_id
      left join coliving_places_shown a on a.id = c.area_place_id
      left join coliving_places_shown y on y.id = p.parent_id
     where v.type = 'coliving' and v.website_status = 'released' and v.webflow_slug is not null and v.website_retired_at is null),
  q as (select w.id, avg(h.lat) lat, avg(h.lng) lng, min(h.slug) one
          from h cross join lateral (values (h.pid), (h.aid), (h.cid)) w(id) where w.id is not null group by 1),
  sw as (select coalesce((select (value ->> 'live')::boolean from sync_settings where key = 'coliving_directory'), false) live)
  select jsonb_build_object(
    'homes', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        's', h.slug, 'n', h.name, 'a', round(h.lat::numeric, 5), 'o', round(h.lng::numeric, 5), 'ph', h.ph,
        'g', h.pslug, 'l', h.area, 'k', h.aslug, 'y', h.yslug,
        'md', h.min_stay_days, 'b', h.bedrooms,
        'x', case when h.shared::text ~* 'balcon|terrace|patio|rooftop|garden' then 1 end,
        'w', case when h.shared::text ~* 'cowork' or h.included::text ~* 'cowork' then 1 end,
        'r', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('p', r.price, 'c', r.currency,
                'u', case when r.per <> 'month' then r.per end, 'f', r.free_from, 'm', r.size_m2,
                'b', case when r.bathroom is null then null when r.bathroom ~* '^private bath' then 1 else 0 end)) order by r.price)
                from coliving_rooms r where r.venue_id = h.id and r.status = 'live'))) order by h.name) from h), '[]'::jsonb),
    'places', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        's', p.slug, 'n', p.name, 'c', p.country, 'r', p.region_slug, 'lv', left(p.level, 1), 'u', u.slug, 'ls', p.location_slug, 'f', p.flag,
        'cs', case when p.level = 'country' then (select w.slug from webflow_countries w where w.name = p.name limit 1) end,
        'pg', case when z.webflow_live_at is not null and (select live from sw) then 1 end,
        -- The nearest cafe or coworking page, whose partner banner the page shows.
        'near', (select o.webflow_slug from venues o
                  where o.type in ('cafe', 'coworking') and o.website_status = 'released' and o.webflow_slug is not null
                    and o.lat is not null and o.lng is not null
                    and split_part(o.webflow_slug, '-', 1) = split_part(q.one, '-', 1)
                  order by (o.lat - q.lat) ^ 2 + ((o.lng - q.lng) * cos(radians(q.lat))) ^ 2 limit 1))) order by p.name)
      from q join coliving_places_shown p on p.id = q.id join coliving_places z on z.id = p.id
      left join coliving_places u on u.id = p.parent_id), '[]'::jsonb))
$$;
revoke all on function public.coliving_dir() from public;
grant execute on function public.coliving_dir() to anon, authenticated, service_role;

-- What scripts/webflow_homes.py writes a place's page from.
create or replace function public.coliving_place_pages()
returns jsonb language sql stable security definer set search_path = public as $$
  with h as (
    select v.name, lower(v.webflow_slug) slug, v.website_photos ->> 0 photo, c.bedrooms, c.place_id, c.area_place_id,
           p.name place, a.name area, p.parent_id country_id
      from venues v join coliving_homes c on c.venue_id = v.id
      join coliving_places_shown p on p.id = c.place_id left join coliving_places_shown a on a.id = c.area_place_id
     where v.type = 'coliving' and v.website_status = 'released' and v.webflow_slug is not null and v.website_retired_at is null),
  m as (select h.*, w.id pid from h cross join lateral (values (h.place_id), (h.area_place_id), (h.country_id)) w(id) where w.id is not null)
  select coalesce(jsonb_agg(x order by x ->> 'slug'), '[]'::jsonb) from (
    select jsonb_build_object('id', p.id, 'slug', p.slug, 'name', p.name, 'country', p.country, 'region_id', p.region_id,
             'level', p.level, 'parent', u.name,
             'item', z.webflow_item_id, 'hash', z.webflow_hash, 'live_at', z.webflow_live_at, 'homes', count(*),
             'photo', (array_agg(m.photo order by m.name))[1],
             'list', jsonb_agg(jsonb_build_object('n', m.name, 's', m.slug, 'b', m.bedrooms,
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

-- The Sitemap step of the control centre's Coliving side: homes and
-- places on the site whose address is not in the sitemap.
create or replace function public.admin_coliving_sitemap()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', 'Coliving in ' || p.name, 'slug', p.slug,
             'where', case p.level when 'country' then 'Country' when 'region' then p.country
                        else (select u.name from coliving_places_shown u where u.id = p.parent_id) end) order by p.name)
            from coliving_places_shown p join coliving_places z on z.id = p.id
           where z.webflow_live_at is not null and z.sitemap_added_at is null), '[]'::jsonb);
end $$;
create or replace function public.admin_coliving_sitemap_added(p_ids uuid[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  update coliving_places set sitemap_added_at = now() where id = any(p_ids);
end $$;
revoke all on function public.admin_coliving_sitemap() from public, anon;
revoke all on function public.admin_coliving_sitemap_added(uuid[]) from public, anon;
grant execute on function public.admin_coliving_sitemap() to authenticated, service_role;
grant execute on function public.admin_coliving_sitemap_added(uuid[]) to authenticated, service_role;

select public.coliving_places_fill();
