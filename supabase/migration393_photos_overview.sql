-- Photos overview (Jonathan, 7 Dec 2026): "I want to work through increasing
-- the number of pages that have fewer than 5 photos ... see what % of page
-- views see listings that have less than 5 photos compared with those that
-- have 5 photos", in a chart like Prices overview.
-- Applied by Jimmy on 7 Dec 2026 as migration photos_overview_dashboard.
-- Read by app/lib/screens/photos_overview_screen.dart.

create table if not exists public.venue_photo_daily (
  day date not null,
  venue_id uuid not null,
  n int,
  primary key (day, venue_id)
);
alter table public.venue_photo_daily enable row level security;

-- Photo count of every live listing page, as photo_gap_rows counts it.
create or replace function public.photo_count_rows()
 returns table(venue_id uuid, n integer)
 language sql stable security definer set search_path to 'public'
as $f$
  select v.id,
         case when public.upgrade_owner_photos(v)
              then jsonb_array_length(v.owner_content -> 'photos')
              else (f.facts ->> 'photos')::int end
    from public.venues v
    left join public.venue_page_facts f on f.venue_id = v.id
   where public.upgrade_page_is_live(v)
$f$;

create or replace function public.photo_daily_snapshot()
 returns int language plpgsql security definer set search_path to 'public'
as $f$
declare k int;
begin
  insert into public.venue_photo_daily (day, venue_id, n)
  select (now() at time zone 'utc')::date, r.venue_id, r.n from public.photo_count_rows() r
  on conflict (day, venue_id) do update set n = excluded.n;
  get diagnostics k = row_count;
  return k;
end $f$;

-- Rides on the daily Quality snapshot (also records coffee_missing and photo_gap).
create or replace function public.quality_snapshot()
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare
  c jsonb := public.quality_counts();
begin
  insert into public.quality_daily (day, closed_temp, closed_perm, no_location,
                                    not_for_site, suggestions, upgrades, prices,
                                    coffee_missing, photo_gap,
                                    estimated, taken_at)
  values ((now() at time zone 'utc')::date,
          (c ->> 'closed_temp')::int, (c ->> 'closed_perm')::int, (c ->> 'no_location')::int,
          (c ->> 'not_for_site')::int, (c ->> 'suggestions')::int, (c ->> 'upgrades')::int,
          (c ->> 'prices')::int, (c ->> 'coffee_missing')::int, (c ->> 'photo_gap')::int,
          false, now())
  on conflict (day) do update set
    closed_temp = excluded.closed_temp, closed_perm = excluded.closed_perm,
    no_location = excluded.no_location, not_for_site = excluded.not_for_site,
    suggestions = excluded.suggestions, upgrades = excluded.upgrades,
    prices = excluded.prices, coffee_missing = excluded.coffee_missing,
    photo_gap = excluded.photo_gap, estimated = false, taken_at = excluded.taken_at;
  begin
    perform public.photo_daily_snapshot();
  exception when others then null;  -- never block the Quality snapshot
  end;
  return c;
end $function$;

-- One read for the screen. A page's photo count on a past day is that day's
-- snapshot; before the first snapshot (7 Dec 2026) today's count is used.
create or replace function public.admin_photos_dashboard()
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $f$
declare
  first_snap date;
  res jsonb;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select min(day) into first_snap from public.venue_photo_daily;

  with cur as (select * from public.photo_count_rows()),
  vd as (
    select c.day, c.venue_id, sum(c.n) as views
      from public.page_counts c
      join cur on cur.venue_id = c.venue_id
     where c.kind = 'view' and c.day >= current_date - 59
     group by c.day, c.venue_id),
  vdn as (
    select vd.day, vd.views, coalesce(s.n, cur.n) as n
      from vd
      join cur on cur.venue_id = vd.venue_id
      left join public.venue_photo_daily s on s.venue_id = vd.venue_id and s.day = vd.day),
  days as (
    select g.day::date as d,
           coalesce(sum(vdn.views), 0)::int as views_all,
           coalesce(sum(vdn.views) filter (where vdn.n >= 5), 0)::int as views_good,
           (select count(*) from public.venue_photo_daily s where s.day = g.day::date and s.n >= 5)::int as pages_good,
           (select count(*) from public.venue_photo_daily s where s.day = g.day::date)::int as pages_all
      from generate_series(current_date - 59, current_date, interval '1 day') g(day)
      left join vdn on vdn.day = g.day::date
     group by g.day order by g.day),
  m30 as (
    select c.venue_id, sum(c.n)::int as views
      from public.page_counts c
     where c.kind = 'view' and c.day >= current_date - 29
     group by c.venue_id),
  fix as (
    select v.id, v.name, v.webflow_slug, v.type, v.city, cur.n, coalesce(m30.views, 0) as views
      from cur
      join public.venues v on v.id = cur.venue_id
      left join m30 on m30.venue_id = cur.venue_id
     where cur.n < 5
     order by coalesce(m30.views, 0) desc, cur.n asc, v.name
     limit 25)
  select jsonb_build_object(
    'now', (select jsonb_build_object(
               'pages', count(*),
               'good', count(*) filter (where n >= 5),
               'under', count(*) filter (where n < 5),
               'unknown', count(*) filter (where n is null),
               'b0', count(*) filter (where n = 0),
               'b1', count(*) filter (where n = 1),
               'b2', count(*) filter (where n = 2),
               'b3', count(*) filter (where n = 3),
               'b4', count(*) filter (where n = 4)) from cur),
    'last30', (select jsonb_build_object(
               'views_all', coalesce(sum(m30.views), 0),
               'views_good', coalesce(sum(m30.views) filter (where cur.n >= 5), 0),
               'views_under', coalesce(sum(m30.views) filter (where cur.n < 5), 0))
                 from m30 join cur on cur.venue_id = m30.venue_id),
    'days', (select coalesce(jsonb_agg(jsonb_build_object('d', d, 'views_all', views_all,
               'views_good', views_good, 'pages_good', pages_good, 'pages_all', pages_all) order by d), '[]'::jsonb) from days),
    'history_from', first_snap,
    'fix_first', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'slug', webflow_slug,
               'type', type, 'city', city, 'photos', n, 'views', views)), '[]'::jsonb) from fix))
  into res;
  return res;
end $f$;

grant execute on function public.admin_photos_dashboard() to authenticated;

select public.photo_daily_snapshot();
