-- Migration 437: the coliving directory (Jonathan, 23 Dec 2026: "yes build
-- it"). nomadwise.io/coliving shows every home, and a place gets a page of
-- its own (nomadwise.io/coliving/barcelona) once five of its homes are on
-- the site ("3. yes"). Both read coliving_dir(); scripts/webflow_homes.py
-- makes the places' pages in the Coliving collection.
--
-- The switch 'coliving_directory' {"live": false}: until the site is
-- published with the new pages, nothing links to them.

insert into public.sync_settings (key, value) values ('coliving_directory', '{"live": false}')
on conflict (key) do nothing;

alter table public.coliving_places
  add column if not exists webflow_item_id text,
  add column if not exists webflow_hash text,
  add column if not exists webflow_live_at timestamptz;

-- Every home on the site with what the filters need, and the places.
create or replace function public.coliving_dir()
returns jsonb language sql stable security definer set search_path = public as $$
  with h as (
    select v.id, v.name, lower(v.webflow_slug) slug, v.lat, v.lng, v.website_photos ->> 0 ph, v.webflow_slug,
           p.slug pslug, p.name pname, p.country, p.region_slug,
           coalesce(l.name, nullif(btrim(c.area), '')) area, c.min_stay_days, c.bedrooms, c.shared, c.included
      from venues v join coliving_homes c on c.venue_id = v.id
      join coliving_places_shown p on p.id = c.place_id
      left join webflow_locations l on l.id = v.webflow_location_id
     where v.type = 'coliving' and v.website_status = 'released' and v.webflow_slug is not null and v.website_retired_at is null)
  select jsonb_build_object(
    'homes', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        's', h.slug, 'n', h.name, 'a', round(h.lat::numeric, 5), 'o', round(h.lng::numeric, 5), 'ph', h.ph,
        'g', h.pslug, 'l', case when lower(h.area) <> lower(h.pname) then h.area end,
        'md', h.min_stay_days, 'b', h.bedrooms,
        'x', case when h.shared::text ~* 'balcon|terrace|patio|rooftop|garden' then 1 end,
        'w', case when h.shared::text ~* 'cowork' or h.included::text ~* 'cowork' then 1 end,
        'r', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('p', r.price, 'c', r.currency,
                'u', case when r.per <> 'month' then r.per end, 'f', r.free_from, 'm', r.size_m2,
                'b', case when r.bathroom is null then null when r.bathroom ~* '^private bath' then 1 else 0 end)) order by r.price)
                from coliving_rooms r where r.venue_id = h.id and r.status = 'live'))) order by h.name) from h), '[]'::jsonb),
    'places', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        's', q.pslug, 'n', q.pname, 'c', q.country, 'r', q.region_slug,
        'pg', case when exists (select 1 from coliving_places z where z.slug = q.pslug and z.webflow_live_at is not null)
                    and coalesce((select (value ->> 'live')::boolean from sync_settings where key = 'coliving_directory'), false) then 1 end,
        -- The nearest cafe or coworking page, whose partner banner the page shows.
        'near', (select o.webflow_slug from venues o
                  where o.type in ('cafe', 'coworking') and o.website_status = 'released' and o.webflow_slug is not null
                    and o.lat is not null and o.lng is not null
                    and split_part(o.webflow_slug, '-', 1) = split_part(q.one, '-', 1)
                  order by (o.lat - q.lat) ^ 2 + ((o.lng - q.lng) * cos(radians(q.lat))) ^ 2 limit 1))) order by q.pname)
      from (select pslug, pname, country, region_slug, avg(lat) lat, avg(lng) lng, min(slug) one from h group by 1, 2, 3, 4) q), '[]'::jsonb))
$$;
revoke all on function public.coliving_dir() from public;
grant execute on function public.coliving_dir() to anon, authenticated, service_role;

-- What scripts/webflow_homes.py writes a place's page from.
create or replace function public.coliving_place_pages()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x), '[]'::jsonb) from (
    select jsonb_build_object('id', p.id, 'slug', p.slug, 'name', p.name, 'country', p.country, 'region_id', p.region_id,
             'item', z.webflow_item_id, 'hash', z.webflow_hash, 'live_at', z.webflow_live_at, 'homes', count(*),
             'photo', (array_agg(v.website_photos ->> 0 order by v.name))[1],
             'list', jsonb_agg(jsonb_build_object('n', v.name, 's', lower(v.webflow_slug), 'a', coalesce(l.name, c.area), 'b', c.bedrooms) order by coalesce(l.name, c.area), v.name)) x
      from venues v join coliving_homes c on c.venue_id = v.id
      join coliving_places_shown p on p.id = c.place_id join coliving_places z on z.id = p.id
      left join webflow_locations l on l.id = v.webflow_location_id
     where v.type = 'coliving' and v.website_status = 'released' and v.webflow_slug is not null and v.website_retired_at is null
     group by p.id, p.slug, p.name, p.country, p.region_id, z.webflow_item_id, z.webflow_hash, z.webflow_live_at
    -- A page that is already there stays, even if a home leaves.
    having count(*) >= 5 or z.webflow_item_id is not null) t
$$;
revoke all on function public.coliving_place_pages() from public, anon, authenticated;
grant execute on function public.coliving_place_pages() to service_role;

-- The boxes on the coworking city pages: 'pg', the place's own page.
do $$
declare d text; o text;
begin
  d := pg_get_functiondef('public.coliving_list(boolean)'::regprocedure); o := d;
  if position('''pg'',' in d) = 0 then
    d := replace(d, '''g'', rg.slug)', '''g'', rg.slug,
           ''pg'', (select ''/coliving/'' || z.slug from public.coliving_places z where z.id = h.place_id and z.webflow_live_at is not null
                     and coalesce((select (value->>''live'')::boolean from public.sync_settings where key = ''coliving_directory''), false)))');
    if d = o then raise exception 'coliving_list anchor'; end if;
    execute d;
  end if;
end $$;
