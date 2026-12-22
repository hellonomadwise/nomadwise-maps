-- Coliving homes (22 Dec 2026): a third kind of listing. Rooms live in
-- their own table, so nothing that reads venue_products (coworking and
-- cafe prices, the Webflow price sync, price checks) ever sees them.
-- Safe to run twice.
alter table public.venues drop constraint if exists venues_type_check;
alter table public.venues add constraint venues_type_check
  check (type in ('cafe', 'coworking', 'coliving'));

create table if not exists public.coliving_homes (
  venue_id uuid primary key references public.venues(id) on delete cascade,
  preview_key text not null unique,
  address text not null,
  area text,
  min_stay_days int,
  stay_note text,
  bedrooms int,
  bathrooms int,
  about text,
  included jsonb not null default '[]'::jsonb,
  shared jsonb not null default '[]'::jsonb,
  source_name text,
  checked_on date,
  updated_at timestamptz not null default now()
);
create table if not exists public.coliving_rooms (
  id uuid primary key default gen_random_uuid(),
  venue_id uuid not null references public.venues(id) on delete cascade,
  ref text not null,
  name text not null,
  size_m2 numeric,
  price numeric,
  currency text not null default 'EUR',
  bathroom text,
  free_from date,
  source_url text,
  status text not null default 'live' check (status in ('live', 'removed')),
  checked_at timestamptz not null default now(),
  unique (venue_id, ref)
);
alter table public.coliving_homes enable row level security;
alter table public.coliving_rooms enable row level security;

-- What a coliving page shows. p_key: its page address, or its preview key.
create or replace function public.coliving_page(p_key text)
returns jsonb language sql stable security definer set search_path to 'public' as $f$
  select jsonb_build_object(
    'show', false, 'space', v.name, 'address', h.address,
    'lat', v.lat, 'lng', v.lng, 'place', v.google_place_id,
    'coliving', jsonb_build_object(
      'area', h.area, 'city', v.city, 'min_stay', h.min_stay_days, 'stay_note', h.stay_note,
      'bedrooms', h.bedrooms, 'bathrooms', h.bathrooms, 'about', h.about,
      'included', h.included, 'shared', h.shared,
      'source', h.source_name, 'checked_on', h.checked_on,
      'photos', coalesce(v.website_photos, '[]'::jsonb),
      'rooms', coalesce((select jsonb_agg(jsonb_build_object(
          'name', r.name, 'size', r.size_m2, 'price', r.price, 'currency', r.currency,
          'bathroom', r.bathroom, 'free_from', r.free_from)
          order by r.free_from nulls last, r.price, r.ref)
        from public.coliving_rooms r where r.venue_id = v.id and r.status = 'live'), '[]'::jsonb)))
    from public.venues v join public.coliving_homes h on h.venue_id = v.id
   where v.type = 'coliving'
     and lower(btrim(coalesce(p_key, ''))) in (lower(v.webflow_slug), 'preview:' || h.preview_key)
   limit 1
$f$;
revoke all on function public.coliving_page(text) from public, anon, authenticated;

do $do$
declare d text; o text;
begin
  -- page_prices: a coliving page gets its rooms; every other page is
  -- answered exactly as before.
  d := pg_get_functiondef('public.page_prices(text)'::regprocedure);
  if position('coliving_page' in d) = 0 then
    o := d;
    d := replace(d, E'    return jsonb_build_object(''show'', false);\n  end if;\n\n  select x.id, x.name',
      E'    return jsonb_build_object(''show'', false);\n  end if;\n  hrs := public.coliving_page(slug_);\n  if hrs is not null then return hrs; end if;\n\n  select x.id, x.name');
    if d = o then raise exception 'page_prices anchor'; end if;
    execute d;
  end if;
  -- The map and the area pages know cafes and coworking only, for now.
  d := pg_get_functiondef('public.map_venues()'::regprocedure);
  if position('coliving' in d) = 0 then
    o := d;
    d := replace(d, E'where v.business_status is null\n', E'where v.type <> ''coliving'' and (v.business_status is null\n');
    d := replace(d, 'or v.closed_dismissed_at is not null);', 'or v.closed_dismissed_at is not null));');
    if d = o or position('is not null));' in d) = 0 then raise exception 'map_venues anchor'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('public.location_spaces()'::regprocedure);
  if position('coliving' in d) = 0 then
    o := d;
    d := replace(d, E'where x.website_status = ''released''\n', E'where x.website_status = ''released''\n       and x.type <> ''coliving''\n');
    if d = o then raise exception 'location_spaces anchor'; end if;
    execute d;
  end if;
  -- "Places to work nearby" on a coliving page: coworking spaces.
  d := pg_get_functiondef('public.page_nearby(text)'::regprocedure);
  if position('coliving' in d) = 0 then
    o := d;
    d := replace(d, '= coalesce(v.type, '''')', '= case when v.type = ''coliving'' then ''coworking'' else coalesce(v.type, '''') end');
    if d = o then raise exception 'page_nearby anchor'; end if;
    execute d;
  end if;
  -- Coliving pays by commission, so no request is ever held back
  -- (Jonathan, 22 Dec 2026).
  d := pg_get_functiondef('public.enquiry_route(uuid)'::regprocedure);
  if position('coliving' in d) = 0 then
    o := d;
    d := replace(d, 'if public.free_enquiries_used(p_venue) <', 'if v.type = ''coliving'' or public.free_enquiries_used(p_venue) <');
    if d = o then raise exception 'enquiry_route anchor'; end if;
    execute d;
  end if;
  select pg_get_functiondef(oid) into d from pg_proc where proname = 'enquiry_space_email' and pronamespace = 'public'::regnamespace;
  if position('coliving' in d) = 0 then
    o := d;
    d := replace(d, '  elsif e.free_slot then', E'  elsif v.type = ''coliving'' and e.free_slot then\n    pitch := ''About your listing'' || E''\\n'' || ''Your listing is free, and every request comes straight to you.'';\n  elsif e.free_slot then');
    if d = o then raise exception 'enquiry_space_email anchor'; end if;
    execute d;
  end if;
end $do$;
