-- Migration 386: a founder adds a space's cappuccino price from its
-- screen in the app (Jonathan, 5 Dec 2026, sitting in Gecko Coffeehouse:
-- "With this [space] I want to be able to add cappuccino price").
--
-- The price is kept as typed, with its currency ("£3.80", "35k IDR"),
-- on the space (venues.coffee_price). The website push writes it to the
-- page's "Cappuccino Price" field: straight away for a page that exists,
-- or as soon as a queued space has its page. A price the owner set in
-- their Owner account stays theirs: the founder sees it but does not
-- change it here.
--
-- coffee_price_at is when a founder saved it; coffee_price_sent_at is
-- when the push wrote it to the page. A save newer than the last write
-- is waiting to go. An empty save takes the price off the page.

alter table public.venues
  add column if not exists coffee_price text,
  add column if not exists coffee_price_at timestamptz,
  add column if not exists coffee_price_sent_at timestamptz;

-- What the founder sees on the space's screen.
create or replace function public.admin_coffee_price(p_venue uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v public.venues;
  page text;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into v from public.venues where id = p_venue;
  if v.id is null then raise exception 'Space not found.'; end if;
  select nullif(btrim(f.facts ->> 'coffee'), '') into page
    from public.venue_page_facts f where f.venue_id = p_venue;
  return jsonb_build_object(
    'mine', case when v.coffee_price_at is not null then v.coffee_price end,
    'set_at', v.coffee_price_at,
    'owner', nullif(btrim(coalesce(v.owner_content -> 'prices' ->> 'coffee', '')), ''),
    'page', page,
    'has_page', v.webflow_cms_id is not null,
    'waiting', v.coffee_price_at is not null and v.webflow_cms_id is not null
               and (v.coffee_price_sent_at is null or v.coffee_price_sent_at < v.coffee_price_at));
end $$;
revoke all on function public.admin_coffee_price(uuid) from public, anon;
grant execute on function public.admin_coffee_price(uuid) to authenticated;

-- Save it (empty takes it off the page) and ask for a push.
create or replace function public.admin_set_coffee_price(p_venue uuid, p_price text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v public.venues;
  p text := nullif(btrim(regexp_replace(coalesce(p_price, ''), '\s+', ' ', 'g')), '');
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into v from public.venues where id = p_venue;
  if v.id is null then raise exception 'Space not found.'; end if;
  if nullif(btrim(coalesce(v.owner_content -> 'prices' ->> 'coffee', '')), '') is not null then
    raise exception 'The owner set this price in their Owner account, so it is changed there.';
  end if;
  if char_length(coalesce(p, '')) > 40 then
    raise exception 'That is too long for the price. Keep it short, like £3.80.';
  end if;
  update public.venues
     set coffee_price = p, coffee_price_at = now()
   where id = p_venue;
  if v.webflow_cms_id is not null then
    perform public.upgrades_nudge();
  end if;
  return public.admin_coffee_price(p_venue);
end $$;
revoke all on function public.admin_set_coffee_price(uuid, text) from public, anon;
grant execute on function public.admin_set_coffee_price(uuid, text) to authenticated;

-- For the website push: prices saved since they were last written.
create or replace function public.coffee_prices_to_send(p_limit integer default 20)
returns table (venue_id uuid, name text, webflow_cms_id text, price text, saved_at timestamptz)
language sql stable security definer set search_path = public as $$
  select v.id, v.name, v.webflow_cms_id::text, v.coffee_price, v.coffee_price_at
    from public.venues v
   where v.coffee_price_at is not null
     and v.webflow_cms_id is not null
     and (v.coffee_price_sent_at is null or v.coffee_price_sent_at < v.coffee_price_at)
     and nullif(btrim(coalesce(v.owner_content -> 'prices' ->> 'coffee', '')), '') is null
   order by v.coffee_price_at
   limit greatest(1, least(coalesce(p_limit, 20), 50))
$$;
revoke all on function public.coffee_prices_to_send(integer) from public, anon, authenticated;
grant execute on function public.coffee_prices_to_send(integer) to service_role;

-- The push wrote it: note when, and give the location pages the new
-- price now rather than after the nightly page read.
create or replace function public.coffee_price_sent(p_venue uuid, p_saved_at timestamptz)
returns void language plpgsql security definer set search_path = public as $$
declare
  p text;
begin
  update public.venues
     set coffee_price_sent_at = greatest(coalesce(p_saved_at, now()), coffee_price_at)
   where id = p_venue
     and coffee_price_at <= coalesce(p_saved_at, coffee_price_at)
  returning coffee_price into p;
  if not found then return; end if;
  update public.venue_page_facts
     set facts = case when p is null then facts - 'coffee'
                      else facts || jsonb_build_object('coffee', p) end,
         updated_at = now()
   where venue_id = p_venue;
end $$;
revoke all on function public.coffee_price_sent(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.coffee_price_sent(uuid, timestamptz) to service_role;
