-- A place somebody searched for on /coliving that has no home yet: its proper name and
-- its position, so the page can show the nearest homes (daily email, 2 Jan 2027).
-- Towns and areas come from our own live spaces, then regions; k = true for a whole country.
create or replace function public.coliving_near_place(q text)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  with s as (select replace(coliving_slug(left(btrim(q), 60)), '-', '') k),
  v as (select city, neighbourhood, country, lat, lng from venues
         where website_status = 'released' and website_retired_at is null and lat is not null and lng is not null),
  p as (
    select city n, country c, avg(lat) a, avg(lng) o, false k, 1 src from v where city is not null group by 1, 2
    union all select neighbourhood, country, avg(lat), avg(lng), false, 4 from v where neighbourhood is not null group by neighbourhood, city, country
    union all select name, country, lat, lng, false, 2 from webflow_regions where lat is not null and lng is not null
    union all select country, country, avg(lat), avg(lng), true, 3 from v where country is not null group by 1),
  m as (select p.*, replace(coliving_slug(p.n), '-', '') w from p)
  select jsonb_build_object('n', m.n, 'c', m.c, 'a', round(m.a::numeric, 4), 'o', round(m.o::numeric, 4), 'k', m.k)
    from m, s where length(s.k) >= 3 and (m.w = s.k or (length(s.k) >= 4 and m.w like s.k || '%'))
   order by (m.w = s.k) desc, length(m.w), m.src limit 1
$$;
revoke all on function public.coliving_near_place(text) from public;
grant execute on function public.coliving_near_place(text) to anon, authenticated;
