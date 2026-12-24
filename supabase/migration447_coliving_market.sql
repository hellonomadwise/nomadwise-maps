-- Migration 447: the coliving market, in the control centre, and
-- decisions put to Jonathan as options (24 Dec 2026: "I can see the
-- whole of market competition, within different metrics"; "you come to
-- me when there are business critical or important decisions to be
-- made, in terms of options like 1. 2 or 3"). Safe to run twice.
create table if not exists public.market_sites (
  key text primary key, vertical text not null default 'coliving',
  name text not null, url text, kind text not null default 'directory',
  ours boolean not null default false, note text, sort int not null default 100);
create table if not exists public.market_facts (
  site text not null references public.market_sites(key) on delete cascade,
  on_date date not null, listings int, visits int, page_one int, strength numeric,
  linking int, note text, primary key (site, on_date));
create table if not exists public.market_history (
  site text not null references public.market_sites(key) on delete cascade,
  month date not null, visits int not null, primary key (site, month));
create table if not exists public.market_ranks (
  vertical text not null, on_date date not null, tracked int not null,
  top3 int not null, page_one int not null, top20 int not null,
  primary key (vertical, on_date));
create table if not exists public.direction_asks (
  id bigint generated always as identity primary key,
  vertical text not null default 'coliving', question text not null unique, why text,
  options jsonb not null, pick int, chosen int, chosen_note text,
  asked_at timestamptz not null default now(), chosen_at timestamptz, acted_at timestamptz);
create table if not exists public.direction_log (
  id bigint generated always as identity primary key,
  vertical text not null default 'coliving', at timestamptz not null default now(),
  did text not null);
do $$ declare t text; begin
  foreach t in array array['market_sites','market_facts','market_history','market_ranks','direction_asks','direction_log'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop; end $$;

insert into public.market_sites (key, name, url, kind, ours, note, sort) values
 ('nomadwise','Nomadwise','nomadwise.io/coliving','directory',true,null,1),
 ('colivingcom','Coliving.com','coliving.com','marketplace',false,'Mostly people renting in their own city, in seven languages. Takes bookings itself.',10),
 ('findyourcoliving','FindYourColiving','findyourcoliving.com','directory',false,null,20),
 ('colivingdb','colivingDB','colivingdb.com','directory',false,'About a fifth are pop-ups and festivals.',30),
 ('colivingcommunity_map','coliving.community','coliving.community','directory',false,null,40),
 ('freakingnomads','Freaking Nomads','freakingnomads.com/workspaces/coliving','directory',false,'Its coliving pages only.',50),
 ('mapmelon','Mapmelon','mapmelon.com','directory',false,null,60),
 ('colivingcompass','Coliving Compass','colivingcompass.com','directory',false,null,70),
 ('colivingcommunity','Coliving Community','colivingcommunity.com','directory',false,null,80),
 ('outsite','Outsite','outsite.co','operator',false,'Runs its own houses. Most of its visits are people searching its name.',90)
on conflict (key) do nothing;
insert into public.market_facts (site, on_date, listings, visits, page_one, strength, linking) values
 ('nomadwise','2026-12-24',124,0,0,22,141),
 ('colivingcom','2026-12-24',2118,28252,2546,59,3067),
 ('findyourcoliving','2026-12-24',905,119,37,6,340),
 ('colivingdb','2026-12-24',708,22,8,1.1,30),
 ('colivingcommunity_map','2026-12-24',398,259,117,19,101),
 ('freakingnomads','2026-12-24',177,190,3,59,null),
 ('mapmelon','2026-12-24',83,68,30,29,462),
 ('colivingcompass','2026-12-24',59,160,46,17,370),
 ('colivingcommunity','2026-12-24',50,144,9,6,350),
 ('outsite','2026-12-24',52,4702,456,60,1833)
on conflict (site, on_date) do nothing;
insert into public.market_ranks values ('coliving','2026-12-24',80,0,0,2) on conflict do nothing;
insert into public.market_history (site, month, visits)
select s, (date '2025-12-01' + make_interval(months => (o - 1)::int))::date, v
  from (values
   ('colivingcom', array[32716,38555,39089,36530,35376,35763,31445,29714,33471,32922,29676,28264,28695]),
   ('outsite', array[7692,8860,9017,9551,8570,7360,6991,6450,6865,7049,6325,5479,4794]),
   ('colivingcommunity_map', array[111,226,252,177,155,247,303,326,328,308,275,333,257]),
   ('findyourcoliving', array[16,21,15,17,23,23,43,68,91,175,436,386,186]),
   ('colivingdb', array[0,0,0,0,0,0,0,1,2,3,3,6,12]),
   ('colivingcompass', array[334,444,291,230,192,194,209,188,162,101,82,104,157]),
   ('colivingcommunity', array[0,15,15,0,0,38,57,0,35,36,66,139,144]),
   ('mapmelon', array[98,81,57,48,61,61,87,133,212,109,74,71,76]),
   ('freakingnomads', array[1,3,1,0,0,0,0,0,0,1,2,2,96])) x(s, a),
   lateral unnest(a) with ordinality u(v, o)
on conflict do nothing;

insert into public.direction_asks (question, why, options, pick) values
 ('What should "leading" mean for coliving in 2027?',
  'It decides where every week of work goes. The nomad directories are small: the busiest gets about 260 visits a month from Google. Coliving.com gets about 28,000, mostly people renting in their own city in the US, Spain and France.',
  '[{"n":1,"label":"First for nomads","what":"The nomad directory with the most visits and the best pages. Quality first, homes added where nomads search."},
    {"n":2,"label":"Biggest list","what":"Pass 905 homes, the largest nomad directory. Faster growth, with a lower bar for what gets in."},
    {"n":3,"label":"Take on Coliving.com","what":"Local renters in big cities as well as nomads. Much bigger, and much slower without other languages."}]'::jsonb, 1),
 ('Can a good home go live without a price?',
  'About 24 homes wait only because their website shows no price for a private room. Each would still have to pass everything else.',
  '[{"n":1,"label":"Yes, as Price on request","what":"As coworking pages do. They sit below homes that show a price."},
    {"n":2,"label":"No, keep the rule","what":"Every home shows a price. These wait until their website does, or until you are happy for us to ask them."}]'::jsonb, 1)
on conflict (question) do nothing;
insert into public.direction_log (at, did)
select '2026-12-24 12:30+00', 'First market reading: ten sites, 80 searches tracked.'
 where not exists (select 1 from public.direction_log);

create or replace function public.admin_market(p_vertical text default 'coliving')
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare live int; rooms int; places int; countries int; q jsonb; v60 int;
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  select count(*), count(distinct h.place_id), count(distinct v.country),
         jsonb_build_object(
           'price', count(*) filter (where exists (select 1 from coliving_rooms r where r.venue_id = v.id and r.price is not null)),
           'room_photos', count(*) filter (where exists (select 1 from coliving_rooms r where r.venue_id = v.id and jsonb_array_length(coalesce(to_jsonb(r.photos), '[]')) > 0)),
           'five_photos', count(*) filter (where jsonb_array_length(coalesce(to_jsonb(v.website_photos), '[]')) >= 5),
           'fresh', count(*) filter (where h.checked_on > current_date - 60))
    into live, places, countries, q
    from venues v join coliving_homes h on h.venue_id = v.id
   where v.type = 'coliving' and v.website_status = 'released';
  select count(*) into rooms from coliving_rooms r join venues v on v.id = r.venue_id
   where v.type = 'coliving' and v.website_status = 'released';
  select coalesce(sum(n), 0) into v60 from page_counts p join venues v on v.id = p.venue_id
   where v.type = 'coliving' and p.kind = 'view' and p.day > current_date - 60;
  return jsonb_build_object(
    'ours', jsonb_build_object('homes', live, 'rooms', rooms, 'places', places, 'countries', countries,
                               'views_60', v60, 'quality', q),
    'as_of', (select max(f.on_date) from market_facts f join market_sites s on s.key = f.site where s.vertical = p_vertical),
    'sites', (select coalesce(jsonb_agg(jsonb_build_object(
                'key', s.key, 'name', s.name, 'url', s.url, 'kind', s.kind, 'ours', s.ours, 'note', s.note,
                'listings', case when s.ours then live else f.listings end,
                'visits', f.visits, 'page_one', f.page_one, 'strength', f.strength,
                'history', (select coalesce(jsonb_agg(h.visits order by h.month), '[]'::jsonb) from market_history h
                             where h.site = s.key and h.month > current_date - interval '14 months')) order by s.sort), '[]'::jsonb)
                from market_sites s
                left join lateral (select * from market_facts x where x.site = s.key order by x.on_date desc limit 1) f on true
               where s.vertical = p_vertical),
    'ranks', (select coalesce(jsonb_agg(to_jsonb(r) order by r.on_date), '[]'::jsonb) from market_ranks r where r.vertical = p_vertical),
    'asks', (select coalesce(jsonb_agg(to_jsonb(a) order by (a.chosen is not null), a.asked_at, a.id), '[]'::jsonb)
               from direction_asks a where a.vertical = p_vertical
                and (a.chosen is null or a.chosen_at > now() - interval '14 days')),
    'log', (select coalesce(jsonb_agg(to_jsonb(l) order by l.at desc), '[]'::jsonb)
              from (select * from direction_log where vertical = p_vertical order by at desc limit 12) l));
end $$;
create or replace function public.admin_direction_choose(p_id bigint, p_n int)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  update direction_asks set chosen = p_n, chosen_at = case when p_n is null then null else now() end
   where id = p_id and acted_at is null
     and (p_n is null or exists (select 1 from jsonb_array_elements(options) o where (o ->> 'n')::int = p_n));
  if not found then raise exception 'This one has already been acted on.'; end if;
end $$;
revoke all on function public.admin_market(text) from public, anon;
revoke all on function public.admin_direction_choose(bigint, int) from public, anon;
grant execute on function public.admin_market(text) to authenticated;
grant execute on function public.admin_direction_choose(bigint, int) to authenticated;
