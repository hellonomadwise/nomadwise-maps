-- City and area pages with no space listed (Jonathan, 25 Dec 2026:
-- "Yes please go ahead", option A). app/web/locations.js reads it when a
-- /region/ page has no space, or a /locations/ page has none within 25 km.
-- Gives four good places to go instead: cities with at least three spaces
-- in the same part of the world, the biggest and the nearest first, two of
-- one country at most; and the nearest coliving home within 60 km.
-- City photos are the first photo of one of its spaces' own pages, kept in
-- sync_settings 'empty_places', {"<city slug>": "<photo address>"}: the
-- addresses in website_photos are Google's and run out. With none kept, the
-- page looks the photo up itself from the space in 'from'.
-- To bring the old pages back at once:
--   insert into sync_settings (key, value) values ('empty_places_off', 'true')
--   on conflict (key) do update set value = excluded.value;
insert into sync_settings (key, value) values ('empty_places', '{}'::jsonb) on conflict (key) do nothing;

create or replace function public.world_part(p_country text)
returns text language sql immutable set search_path = public as $$
  select case
    when lower(p_country) in ('australia','fiji','french polynesia','new zealand') then 'Oceania'
    when lower(p_country) in ('argentina','bolivia','brazil','chile','colombia','ecuador','paraguay','peru','uruguay','venezuela') then 'South America'
    when lower(p_country) in ('united states','canada','mexico') then 'North America'
    when lower(p_country) in ('bahrain','israel','jordan','kuwait','lebanon','oman','qatar','saudi arabia','united arab emirates') then 'the Middle East'
    when lower(p_country) in ('bangladesh','cambodia','china','hong kong','india','indonesia','japan','laos','macau','malaysia','maldives','mongolia','nepal','pakistan','philippines','singapore','south korea','sri lanka','taiwan','thailand','vietnam') then 'Asia'
    when lower(p_country) in ('albania','austria','belgium','bosnia and herzegovina','bulgaria','croatia','cyprus','czech republic','czechia','denmark','england','estonia','finland','france','georgia','germany','greece','hungary','iceland','ireland','italy','kosovo','latvia','lithuania','luxembourg','malta','montenegro','netherlands','north macedonia','northern ireland','norway','poland','portugal','romania','scotland','serbia','slovakia','slovenia','spain','sweden','switzerland','turkey','ukraine','united kingdom','wales') then 'Europe'
  end
$$;

create or replace function public.place_empty(p_kind text, p_slug text)
returns jsonb language sql stable security definer set search_path = public as $$
  with me as (
    select name, country, lat, lng, id rid from webflow_regions
     where p_kind = 'region' and lower(slug) = lower(btrim(p_slug))
    union all
    select l.name, coalesce(r.country, l.country), coalesce(l.lat, r.lat), coalesce(l.lng, r.lng), l.region_id
      from webflow_locations l left join webflow_regions r on r.id = l.region_id
     where p_kind = 'location' and lower(l.slug) = lower(btrim(p_slug))
     limit 1),
  s as (
    select v.webflow_region_id rid, v.type, v.webflow_slug slug,
           coalesce(v.google_reviews_snapshot, 0) reviews
      from venues v
     where v.website_status = 'released' and v.type in ('cafe', 'coworking') and v.website_retired_at is null
       and v.webflow_slug is not null),
  city as (
    select r.id, r.name, r.slug, r.country, world_part(r.country) part,
           count(*) filter (where s.type = 'coworking') cow, count(*) filter (where s.type = 'cafe') caf,
           count(*) / (1 + min(12742 * asin(least(1, sqrt(power(sin(radians(r.lat - me.lat) / 2), 2)
             + cos(radians(me.lat)) * cos(radians(r.lat)) * power(sin(radians(r.lng - me.lng) / 2), 2))))) / 1000) score
      from me join webflow_regions r on r.lat is not null and r.id is distinct from me.rid
      join s on s.rid = r.id
     where me.lat is not null
     group by r.id, r.name, r.slug, r.country
    having count(*) >= 3),
  mine as (select world_part(country) part from me),
  near as (
    select c.* from city c, mine
     -- Where that part of the world has fewer than three, its neighbour's too.
     where c.part = mine.part
        or ((select count(*) from city x where x.part = mine.part) < 3
            and c.part = case when mine.part in ('Oceania', 'the Middle East') then 'Asia' else 'Europe' end)),
  ranked as (
    select n.*, row_number() over (partition by country order by score desc) k from near n),
  four as (
    select * from ranked order by (k > 2), score desc limit 4),
  home as (
    select v.name, lower(v.webflow_slug) slug, v.website_photos ->> 0 ph, p.name place, a.name area,
           c.min_stay_days, c.bedrooms, c.place_id, low.price, low.currency, low.per,
           12742 * asin(least(1, sqrt(power(sin(radians(v.lat - me.lat) / 2), 2)
             + cos(radians(me.lat)) * cos(radians(v.lat)) * power(sin(radians(v.lng - me.lng) / 2), 2)))) km
      from me join venues v on v.type = 'coliving' and v.website_status = 'released' and v.website_retired_at is null
       and v.webflow_slug is not null and v.lat is not null
      join coliving_homes c on c.venue_id = v.id
      join coliving_places_shown p on p.id = c.place_id
      left join coliving_places_shown a on a.id = c.area_place_id
      left join lateral (
        select r.price, r.currency, r.per from coliving_rooms r
         where r.venue_id = v.id and r.status = 'live' and r.price is not null
         order by case r.per when 'month' then 0 when '4 weeks' then 1 when 'week' then 2 else 3 end, r.price limit 1) low on true
     where me.lat is not null and v.website_photos ->> 0 is not null
     order by km limit 1)
  select case when coalesce((select value = 'true'::jsonb from sync_settings where key = 'empty_places_off'), false) then null
    else jsonb_build_object(
      'name', me.name,
      'part', case when (select count(*) from city x, mine where x.part = mine.part) >= 3 then (select part from mine) end,
      'cities', coalesce((
        select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
          'n', f.name, 's', f.slug, 'c', f.country, 'w', nullif(f.cow, 0), 'f', nullif(f.caf, 0),
          'ph', (select value ->> f.slug from sync_settings where key = 'empty_places'), 'from', p.slug)) order by (f.k > 2), f.score desc)
          from four f left join lateral (
            select s.slug from s
             where s.rid = f.id
             order by (s.type = 'coworking') desc, s.reviews desc limit 1) p on true), '[]'::jsonb),
      'home', (select jsonb_strip_nulls(jsonb_build_object('n', h.name, 's', h.slug, 'ph', h.ph, 'g', h.place, 'l', h.area,
          'm', h.min_stay_days, 'b', h.bedrooms, 'p', h.price, 'u', h.currency, 'per', h.per, 'km', round(h.km::numeric)))
          from home h where h.km <= 60)) end
    from me
$$;
revoke all on function public.place_empty(text, text) from public;
grant execute on function public.place_empty(text, text) to anon, authenticated, service_role;
