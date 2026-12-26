-- Page counts leave out crawler networks (Jonathan, 26 Dec 2026: "Yes
-- please", to stopping automated visits being counted in Nomad Maps
-- view numbers). From 19 to 24 Dec a crawler on a Singapore cloud
-- network (ACEVILLE PTE. LTD., addresses 43.172.x and 43.173.x) opened
-- about 150 listing pages a day, each from a different address and with
-- an ordinary Windows Chrome user agent, and stayed long enough to pass
-- the 5 second rule of migration 374. Views read 110 to 200 a day
-- against a normal 40 to 90.
--
-- page_hit now also refuses a hit that comes from a network listed in
-- page_hit_skip_networks. These are data-centre ranges, not the
-- networks people browse from. To leave out another one, add a row;
-- no code change is needed.
create table if not exists public.page_hit_skip_networks (
  net      cidr primary key,
  note     text,
  added_at timestamptz not null default now()
);
alter table public.page_hit_skip_networks enable row level security;

insert into public.page_hit_skip_networks (net, note) values
  ('43.128.0.0/10',    'Tencent Cloud / ACEVILLE PTE. LTD. (Singapore): crawler on listing pages, 19 to 24 Dec 2026'),
  ('198.105.176.0/24', 'US data centre: Linux Chrome/145 visits of about 2 seconds on listing pages, from 16 Dec 2026'),
  ('192.3.149.0/24',   'US data centre: same Linux Chrome/145 visitor as 198.105.176.0/24')
on conflict (net) do nothing;

create or replace function public.page_hit(p_slug text, p_kind text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  slug_ text := lower(btrim(coalesce(p_slug, '')));
  vid   uuid;
  ua_   text := '';
  hdr_  json;
  ip_   inet;
begin
  if p_kind not in ('view', 'directions', 'request') or slug_ = '' or length(slug_) > 200 then
    return;
  end if;
  begin
    hdr_ := current_setting('request.headers', true)::json;
    ua_ := coalesce(hdr_ ->> 'user-agent', '');
  exception when others then
    hdr_ := null;
    ua_ := '';
  end;
  if ua_ = '' or ua_ ~* '(headless|phantom|curl|python|bot|spider|crawler|lighthouse|(Chrome|Firefox|Edg)/1(0[0-9]|1[0-9]|2[0-5])\.)' then
    return;
  end if;
  -- The visitor's address, when the request carries one. An address
  -- that cannot be read is treated as a person, as before.
  begin
    ip_ := nullif(btrim(split_part(coalesce(nullif(hdr_ ->> 'cf-connecting-ip', ''),
                                            hdr_ ->> 'x-forwarded-for', ''), ',', 1)), '')::inet;
  exception when others then
    ip_ := null;
  end;
  if ip_ is not null and exists (select 1 from public.page_hit_skip_networks s where ip_ <<= s.net) then
    return;
  end if;
  select id into vid from public.venues where webflow_slug = slug_ limit 1;
  if vid is null then
    select id into vid from public.venues where lower(webflow_slug) = slug_ limit 1;
  end if;
  if vid is null then
    return;
  end if;
  insert into public.page_counts as c (venue_id, kind, day, n)
  values (vid, p_kind, (now() at time zone 'utc')::date, 1)
  on conflict (venue_id, kind, day)
  do update set n = c.n + 1 where c.n < 5000;
end $function$;

grant execute on function public.page_hit(text, text) to anon, authenticated, service_role;
