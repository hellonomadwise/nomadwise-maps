-- Migration 423: a WiFi test on mobile data never goes on the page.
--
-- Jonathan, 23 Dec 2026: he walked past Paludan Bog & Cafe in
-- Copenhagen, ran "Test the WiFi" on his phone without joining the
-- cafe's WiFi, and 82 Mbps of mobile data went on the page. The
-- location check passed (he was 19 m away) and iPhones do not tell a
-- web page whether they are on WiFi or mobile data, so nothing stopped
-- it.
--
-- Now the database asks who runs the network the test came from (the
-- visitor's internet address, looked up once on ipapi.is; the address
-- itself is not kept, only the network's name). A mobile network
-- (hostname or company like "...-mobile.dk.customer.tdc.net",
-- "Mobile Broadband Service", "T-Mobile", "Telekomunikasi Selular", or
-- a mobile-only network on the list below) gives the verdict
-- 'mobile_data': the visitor sees "You seem to be on mobile data, so
-- this can't go on the page. Connect to <space>'s WiFi and try again."
-- (already in prices.js) and the page keeps its speed. If the lookup
-- does not answer within 3 seconds the test is judged as before and
-- the row says it was not checked.

alter table public.visitor_wifi_tests
  add column if not exists network        text,
  add column if not exists network_mobile boolean;

-- Networks that are mobile only, where the name alone does not say so.
create table if not exists public.mobile_networks (
  asn  int primary key,
  name text not null
);
alter table public.mobile_networks enable row level security;
insert into public.mobile_networks (asn, name) values
  (21928, 'T-Mobile USA'), (22394, 'Verizon Wireless'), (20057, 'AT&T Mobility'),
  (29180, 'O2 UK (Telefonica)'), (12576, 'EE'), (25135, 'Vodafone UK mobile'),
  (206067, 'Three UK'), (23693, 'Telkomsel'), (24203, 'XL Axiata'),
  (45430, 'AIS (Advanced Wireless Network)'), (44034, 'Hi3G Denmark (3)')
on conflict (asn) do nothing;

-- Who runs the network an address belongs to, and whether it is a
-- mobile network. {checked: false} when the lookup gives no answer.
create or replace function public.wifi_network_check(p_ip text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, extensions
as $$
declare
  r   record;
  j   jsonb;
  h   text; c text; a text; v_asn int; mob boolean;
begin
  if coalesce(p_ip, '') !~ '^[0-9a-fA-F:.]{3,45}$' then
    return jsonb_build_object('checked', false);
  end if;
  begin
    perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '3000');
    select * into r from extensions.http_get('https://api.ipapi.is/?q=' || p_ip);
    if r.status <> 200 then return jsonb_build_object('checked', false); end if;
    j := r.content::jsonb;
  exception when others then
    return jsonb_build_object('checked', false);
  end;
  h := lower(coalesce(j ->> 'hostname', ''));
  c := lower(coalesce(j ->> 'company', ''));
  a := lower(coalesce(j ->> 'asn', ''));
  v_asn := nullif(substring(a from '^as([0-9]+)'), '')::int;
  mob := h ~ '(^|[^a-z])(mobile|mobil|mob|cell|cellular|lte|[345]g|gprs|umts|wwan)([^a-z]|$)'
      or c ~ '(mobile|mobil |mobilfunk|mobiel|cellular|selular|seluler|movil|móvil|wireless|[345]g|lte)'
      or a ~ '(mobile|mobility|cellular|wireless|selular|seluler|hutchison|hi3g|[345]g )'
      or exists (select 1 from public.mobile_networks m where m.asn = v_asn);
  return jsonb_build_object('checked', true, 'mobile', mob,
    'network', left(concat_ws(' / ', nullif(j ->> 'company', ''), nullif(j ->> 'asn', '')), 160));
end $$;
revoke all on function public.wifi_network_check(text) from public, anon, authenticated;

create or replace function public.page_wifi_test(p_slug text, p_mbps numeric, p_lat double precision,
                                                 p_lng double precision, p_accuracy double precision,
                                                 p_connection text, p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v       public.venues%rowtype;
  hdr     json := nullif(current_setting('request.headers', true), '')::json;
  ip      text;
  ch      text;
  dist    double precision;
  verdict text;
  nm      text := public.wifi_first_name(p_name);
  mb      int;
  net     jsonb := '{}'::jsonb;
begin
  select * into v from public.venues
   where webflow_slug = lower(p_slug)
   order by wifi_tested_at desc nulls last limit 1;
  if v.id is null then raise exception 'This page was not found.'; end if;
  if p_mbps is null or p_mbps < 0.3 or p_mbps > 3000 then
    raise exception 'That test did not give a speed. Please try again.';
  end if;

  ip := btrim(split_part(coalesce(hdr ->> 'x-forwarded-for', hdr ->> 'cf-connecting-ip', ''), ',', 1));
  ch := case when ip <> '' then left(md5('nw-wifi-396|' || ip), 16) end;
  if ch is not null and (select count(*) from public.visitor_wifi_tests
                          where conn_hash = ch and created_at > now() - interval '1 hour') >= 6 then
    raise exception 'That is a lot of tests. Please try again in an hour.';
  end if;
  if (select count(*) from public.visitor_wifi_tests
       where venue_id = v.id and created_at > now() - interval '1 day') >= 30 then
    raise exception 'This space has had a lot of tests today. Please try again tomorrow.';
  end if;

  if p_lat is not null and p_lng is not null and v.lat is not null and v.lng is not null then
    dist := 2 * 6371000 * asin(sqrt(
      power(sin(radians(p_lat - v.lat) / 2), 2)
      + cos(radians(v.lat)) * cos(radians(p_lat))
        * power(sin(radians(p_lng - v.lng) / 2), 2)));
  end if;

  -- Who runs the network the test came from (migration 423).
  if p_connection is distinct from 'cellular' then
    net := public.wifi_network_check(ip);
  end if;

  verdict := case
    when p_connection = 'cellular'                 then 'mobile_data'
    when coalesce((net ->> 'mobile')::boolean, false) then 'mobile_data'
    when p_lat is null or p_lng is null            then 'no_location'
    when coalesce(p_accuracy, 0) > 300             then 'rough_location'
    when v.lat is null or v.lng is null            then 'no_pin'
    when dist > 250                                then 'too_far'
    else 'at_space' end;

  mb := greatest(round(p_mbps)::int, 1);
  insert into public.visitor_wifi_tests
    (venue_id, mbps, accuracy_m, distance_m, connection, first_name, verdict, conn_hash, applied, typed_name,
     network, network_mobile)
  values
    (v.id, round(p_mbps, 1), round(p_accuracy::numeric, 0), round(dist::numeric, 0),
     nullif(left(coalesce(p_connection, ''), 20), ''), nm, verdict, ch, verdict = 'at_space',
     case when nm is null and nullif(btrim(coalesce(p_name, '')), '') is not null
          then left(btrim(p_name), 40) end,
     net ->> 'network',
     case when (net ->> 'checked')::boolean then coalesce((net ->> 'mobile')::boolean, false) end);

  if verdict = 'at_space' then
    update public.venues
       set wifi_speed_mbps  = mb,
           wifi_tested_at   = now(),
           wifi_tested_by   = nm,
           wifi_test_source = 'visitor'
     where id = v.id;
  end if;

  return jsonb_build_object(
    'verdict', verdict,
    'mbps', mb,
    'distance_m', round(dist::numeric, 0),
    'by', nm,
    'at', current_date,
    'space', v.name);
end $$;

-- Jonathan's own test at Paludan Bog & Cafe on 23 Dec was mobile data
-- (he did not join the WiFi): taken off; the page had no speed before.
update public.visitor_wifi_tests t
   set verdict = 'mobile_data', applied = false
  from public.venues v
 where v.id = t.venue_id and v.webflow_slug = 'denmark-copenhagen-paludan-bog-cafe'
   and t.created_at between '2026-12-23 11:13:00+00' and '2026-12-23 11:15:00+00';
