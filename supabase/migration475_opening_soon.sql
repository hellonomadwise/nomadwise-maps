-- Migration 475 (30 Dec 2026): "Opening soon" for a space that has a
-- page but is not open yet (Nomads Padel Village, Canggu, claimed by its
-- owner before opening; mock-up approved by Jonathan).
--
-- One of us marks it (Pages, search, "Closed?"), with or without the
-- opening day. Its page then says so in place of the request box, its
-- card says "Opening soon", and no other page suggests it. It ends:
--  * by itself on the opening day, when there is one;
--  * when the owner (or one of us) says it is open;
--  * when Google goes from closed to open and no day was given (every
--    page's Google status is read about every three weeks, free).

alter table public.venues
  add column if not exists opening_soon boolean not null default false,
  add column if not exists opens_on date,
  add column if not exists opening_set_at timestamptz,
  add column if not exists opening_set_by text;

comment on column public.venues.opening_soon is
  'Not open yet: the page says "Opening soon" and takes no requests (migration 475). Read it through opening_now().';

create or replace function public.opening_now(p_on boolean, p_day date)
returns boolean language sql stable set search_path = public as $$
  select coalesce(p_on, false) and (p_day is null or p_day > current_date)
$$;

-- On, off, or a new day. The owner can only change what one of us
-- has switched on.
create or replace function public.owner_set_opening(p_venue uuid, p_on boolean, p_day date default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  em    text := public.owner_email();
  admin boolean := coalesce(public.is_admin(), false);
  v     public.venues%rowtype;
begin
  if em is null and not admin then
    raise exception 'Please sign in again.';
  end if;
  select * into v from public.venues
   where id = p_venue
     and (admin or lower(coalesce(listing_owner_email, '')) = em)
   for update;
  if not found then
    raise exception 'This is not one of your spaces.';
  end if;
  if not admin and not v.opening_soon then
    raise exception 'Your page already shows you as open.';
  end if;
  if p_on and p_day is not null then
    if p_day <= current_date then
      raise exception 'Please pick a day after today.';
    end if;
    if p_day > current_date + 732 then
      raise exception 'Please pick a day within the next two years.';
    end if;
  end if;
  update public.venues
     set opening_soon = coalesce(p_on, false),
         opens_on = case when p_on then p_day end,
         opening_set_at = now(),
         opening_set_by = coalesce(em, 'team')
   where id = v.id;
  return jsonb_build_object('opening_soon', coalesce(p_on, false),
                            'opens_on', case when p_on then p_day end);
end $$;
revoke all on function public.owner_set_opening(uuid, boolean, date) from public, anon;
grant execute on function public.owner_set_opening(uuid, boolean, date) to authenticated, service_role;

create or replace function public.opening_ends_on_google()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.opening_soon and new.opens_on is null
     and new.business_status = 'OPERATIONAL'
     and old.business_status in ('CLOSED_TEMPORARILY', 'FUTURE_OPENING') then
    new.opening_soon := false;
    new.opening_set_at := now();
    new.opening_set_by := 'google';
  end if;
  return new;
end $$;
create or replace trigger opening_ends_on_google before update of business_status on public.venues
  for each row execute function public.opening_ends_on_google();

-- What the pages read. Each function is changed in place; a line that
-- is not where it is expected stops the whole migration.
do $do$
declare d text; n text; f text;
begin
  -- page_prices: the listing page
  d := pg_get_functiondef('public.page_prices(text)'::regprocedure);
  n := replace(d, E'  closed jsonb;\n', E'  closed jsonb;\n  opening jsonb;\n');
  n := replace(n, E'  select value into cfg from public.sync_settings where key = ''price_cards'';\n',
    E'  select case when public.opening_now(x.opening_soon, x.opens_on)\n'
    || E'              then jsonb_build_object(''space'', x.name, ''on'', x.opens_on) end\n'
    || E'    into opening from public.venues x where x.id = v.id;\n\n'
    || E'  select value into cfg from public.sync_settings where key = ''price_cards'';\n');
  n := replace(n, '''show'', false, ''closed'', closed)', '''show'', false, ''closed'', closed, ''opening'', opening)');
  n := replace(n, E'    ''closed'', closed,\n', E'    ''closed'', closed,\n    ''opening'', opening,\n');
  if position('opening jsonb;' in n) = 0 or position('into opening' in n) = 0
     or position('''opening'', opening)' in n) = 0 or position('''opening'', opening,' in n) = 0 then raise exception 'page_prices not as expected'; end if;
  execute n;

  -- location_spaces: the cards on area, region and country pages
  d := pg_get_functiondef('public.location_spaces()'::regprocedure);
  n := replace(d, '''h'', case when jsonb_typeof(v.opening_hours) = ''object'' then v.opening_hours end',
    '''h'', case when public.opening_now(v.opening_soon, v.opens_on) then (select jsonb_object_agg(k, ''Opening soon'') from unnest(array[''mon'',''tue'',''wed'',''thu'',''fri'',''sat'',''sun'']) k) when jsonb_typeof(v.opening_hours) = ''object'' then v.opening_hours end');
  if n = d then raise exception 'location_spaces not as expected'; end if;
  execute n;

  -- never suggested on another page
  foreach f in array array['public.page_nearby(text)', 'public.page_nearby_plus(text)'] loop
    d := pg_get_functiondef(f::regprocedure);
    n := replace(d, 'and x.website_retired_at is null', 'and x.website_retired_at is null and not public.opening_now(x.opening_soon, x.opens_on)');
    if n = d then raise exception '% not as expected', f; end if;
    execute n;
  end loop;

  -- the owner account
  d := pg_get_functiondef('public.owner_page_extras(public.venues)'::regprocedure);
  n := replace(d, E'    ''reopens_on'', case when', E'    ''opening_soon'', public.opening_now(v.opening_soon, v.opens_on),\n    ''opens_on'', v.opens_on,\n    ''reopens_on'', case when');
  if n = d then raise exception 'owner_page_extras not as expected'; end if;
  execute n;
end $do$;
