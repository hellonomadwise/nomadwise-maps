-- Migration 433: coliving gets its own list of places (Jonathan, 23 Dec
-- 2026: Countries, Regions and Locations in Webflow stay for cafes and
-- coworking spaces). 57 of the 137 homes on the list are somewhere with no
-- coworking Region (Galicia, the Azores, Tenerife, the Alps); each would
-- have needed an empty coworking page.
--
-- Nobody keeps this list by hand:
--  * a home's place is worked out from the Region it already has, or from
--    the town and country on the list of homes ("Laxe, Galicia" is Galicia);
--  * a place that coworking also has is linked to that Region and shows the
--    Region's own name and country, so the two can never be spelt apart;
--  * a Region made later with the same name is linked by itself;
--  * a Region removed in Webflow only takes the link away. The place, its
--    address and its homes stay.
-- Nothing here writes to the coworking collections.

create table if not exists public.coliving_places (
  id         uuid primary key default gen_random_uuid(),
  slug       text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name       text not null,
  country    text not null,
  region_id  text unique references public.webflow_regions(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.coliving_places enable row level security;
revoke all on public.coliving_places from anon, authenticated;

alter table public.coliving_homes
  add column if not exists place_id uuid references public.coliving_places(id) on delete set null;

create or replace function public.coliving_slug(s text)
returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(translate(lower(regexp_replace(coalesce(s, ''), '[''’‘`]', '', 'g')),
    'áàâäãåāéèêëēíìîïīıóòôöõøōúùûüūçñćčšśžźżłđýÿğş', 'aaaaaaaeeeeeiiiiiiooooooouuuuucnccsszzzldyygs'),
    '[^a-z0-9]+', '-', 'g'), '-')
$$;

-- One country, several names (the site says England, a home's page says
-- United Kingdom): compared as one, so London is never listed twice.
create or replace function public.coliving_country_key(s text)
returns text language sql immutable set search_path = public as $$
  select case coliving_slug(s)
    when 'england' then 'uk' when 'scotland' then 'uk' when 'wales' then 'uk' when 'northern-ireland' then 'uk'
    when 'united-kingdom' then 'uk' when 'great-britain' then 'uk'
    when 'usa' then 'united-states' when 'us' then 'united-states' when 'united-states-of-america' then 'united-states'
    when 'turkiye' then 'turkey' when 'czechia' then 'czech-republic' when 'cabo-verde' then 'cape-verde'
    when 'uae' then 'united-arab-emirates' when 'the-netherlands' then 'netherlands' when 'viet-nam' then 'vietnam'
    else coliving_slug(s) end
$$;

-- The wider place in a town as we write it: "Laxe, Galicia" is Galicia,
-- "Castelldefels, near Barcelona" is Barcelona. A few towns sit inside a
-- Region that goes by another name.
create or replace function public.coliving_place_name(p_town text)
returns text language sql immutable set search_path = public as $$
  with t as (select btrim(regexp_replace(regexp_replace(regexp_replace(coalesce(p_town, ''),
               '\s*\([^)]*\)\s*$', ''), '^.*,\s*', ''), '^near\s+', '', 'i')) n)
  select nullif(case coliving_slug(n) when 'palma' then 'Mallorca'
                  when 'las-palmas-de-gran-canaria' then 'Gran Canaria'
                  when 'kotor-bay' then 'Kotor' else n end, '') from t
$$;

-- Finds the place, or adds it. Null when the town or country is not known.
create or replace function public.coliving_place_pick(p_town text, p_country text, p_region text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare id_ uuid; r public.webflow_regions%rowtype; nm text; ct text; s text;
begin
  if p_region is not null then
    select * into r from webflow_regions where id = p_region;
  end if;
  if r.id is null then
    nm := coliving_place_name(p_town);
    ct := nullif(btrim(coalesce(p_country, '')), '');
    if nm is null or ct is null then return null; end if;
    select * into r from webflow_regions
     where coliving_slug(name) = coliving_slug(nm) and coliving_country_key(country) = coliving_country_key(ct) limit 1;
  end if;
  if r.id is not null then
    select id into id_ from coliving_places where region_id = r.id;
    if id_ is not null then return id_; end if;
    nm := r.name; ct := coalesce(r.country, nullif(btrim(coalesce(p_country, '')), ''));
    if ct is null then return null; end if;
  end if;
  select id into id_ from coliving_places
   where coliving_slug(name) = coliving_slug(nm) and coliving_country_key(country) = coliving_country_key(ct) limit 1;
  if id_ is null then
    s := coliving_slug(nm);
    if s = '' then return null; end if;
    -- Two places with one name (Santiago): the second says its country.
    if exists (select 1 from coliving_places where slug = s) then s := s || '-' || coliving_slug(ct); end if;
    insert into coliving_places (slug, name, country, region_id) values (s, nm, ct, r.id)
    on conflict (slug) do nothing returning id into id_;
  elsif r.id is not null then
    update coliving_places set region_id = r.id where id = id_ and region_id is null;
  end if;
  return id_;
end $$;

-- Run before every website push: homes without a place get one, places
-- are linked to a coworking Region that has turned up since.
create or replace function public.coliving_places_fill()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update coliving_places p set region_id = r.id
    from webflow_regions r
   where p.region_id is null
     and coliving_slug(r.name) = coliving_slug(p.name) and coliving_country_key(r.country) = coliving_country_key(p.country)
     and not exists (select 1 from coliving_places o where o.region_id = r.id)
     and r.id = (select min(x.id) from webflow_regions x
                  where coliving_slug(x.name) = coliving_slug(p.name) and coliving_country_key(x.country) = coliving_country_key(p.country));
  with todo as (
    select h.venue_id, coliving_place_pick(coalesce(c.town, v.city), coalesce(c.country, v.country), v.webflow_region_id) pid
      from coliving_homes h join venues v on v.id = h.venue_id
      left join lateral (select town, country from coliving_candidates k where k.venue_id = v.id limit 1) c on true
     where h.place_id is null)
  update coliving_homes h set place_id = t.pid from todo t where t.venue_id = h.venue_id and t.pid is not null;
  get diagnostics n = row_count;
  return n;
end $$;

-- A place as the pages show it.
create or replace view public.coliving_places_shown with (security_invoker = true) as
  select p.id, p.slug, coalesce(r.name, p.name) as name, coalesce(r.country, p.country) as country,
         p.region_id, r.slug as region_slug
    from public.coliving_places p left join public.webflow_regions r on r.id = p.region_id;
revoke all on public.coliving_places_shown from anon, authenticated;
grant select on public.coliving_places_shown to service_role;

revoke all on function public.coliving_place_pick(text, text, text) from public, anon, authenticated;
revoke all on function public.coliving_places_fill() from public, anon, authenticated;
grant execute on function public.coliving_places_fill() to service_role;

select public.coliving_places_fill();
