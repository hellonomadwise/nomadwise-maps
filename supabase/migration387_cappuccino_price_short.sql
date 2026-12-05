-- Migration 387: big prices written short, as on the site (Jonathan,
-- 5 Dec 2026: "But idr for example would be 35k instead of 35000").
--
-- A cappuccino price a founder saves in the app is tidied the way the
-- pages already write it: 10,000 or more becomes thousands with a k
-- ("35000 IDR", "35.000 IDR", "IDR 35,000" all become "35k IDR";
-- 32500 becomes 32.5k), and a three-letter currency in front moves
-- behind the number. Smaller prices stay as typed ("€3.50", "1300 Ft").

create or replace function public.coffee_price_tidy(p_price text)
returns text language plpgsql immutable set search_path = public as $$
declare
  p text := nullif(btrim(regexp_replace(coalesce(p_price, ''), '\s+', ' ', 'g')), '');
  m text[];
  whole text;
  n numeric;
begin
  if p is null then return null; end if;
  m := regexp_match(p, '(\d{1,3}(?:[., ]\d{3})+|\d{5,})((?:[.,]\d{1,2})?)(?![\d.,]*\d)');
  if m is not null then
    whole := m[1] || m[2];
    n := regexp_replace(m[1], '\D', '', 'g')::numeric;
    if n >= 10000
       and substring(p from position(whole in p) + length(whole) for 1) !~* 'k' then
      p := replace(p, whole, trim_scale(round(n / 1000, 1))::text || 'k');
    end if;
  end if;
  if p ~ '^[A-Z]{3} \d' then
    p := regexp_replace(p, '^([A-Z]{3}) (.*)$', '\2 \1');
  end if;
  return p;
end $$;

-- Save it (empty takes it off the page) and ask for a push.
create or replace function public.admin_set_coffee_price(p_venue uuid, p_price text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v public.venues;
  p text := public.coffee_price_tidy(p_price);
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

