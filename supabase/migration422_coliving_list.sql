-- Coliving on the region and area pages of nomadwise.io (Jonathan, 22 Dec
-- 2026): a box of its own after the first spaces, and its own pins.
-- Released homes go into data/spaces.json at each build; p_preview true
-- also gives the homes still waiting (used by ?coliving=1 on those pages).
create or replace function public.coliving_list(p_preview boolean default false)
returns jsonb language sql stable security definer set search_path to 'public' as $fn$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           's', case when v.website_status = 'released' then lower(v.webflow_slug) end,
           'k', h.preview_key,
           'n', v.name,
           'a', round(v.lat::numeric, 5),
           'o', round(v.lng::numeric, 5),
           'ph', v.website_photos ->> 0,
           'b', h.bedrooms,
           'p', r.price,
           'c', r.currency,
           'f', r.free_from,
           'l', l.slug,
           'ln', l.name,
           'g', rg.slug)) order by r.free_from nulls last, r.price, v.name), '[]'::jsonb)
    from public.venues v
    join public.coliving_homes h on h.venue_id = v.id
    left join public.webflow_locations l
      on l.id = coalesce(v.webflow_location_id, v.website_prepared ->> 'location_id')
    left join public.webflow_regions rg
      on rg.id = coalesce(v.webflow_region_id, v.website_prepared ->> 'region_id')
    left join lateral (
      select min(x.price) as price, min(x.currency) as currency, min(x.free_from) as free_from
        from public.coliving_rooms x where x.venue_id = v.id and x.status = 'live') r on true
   where v.type = 'coliving'
     and v.website_retired_at is null
     and ((v.website_status = 'released' and v.webflow_slug is not null)
          or (coalesce(p_preview, false) and v.website_status <> 'removed'));
$fn$;
revoke all on function public.coliving_list(boolean) from public;
grant execute on function public.coliving_list(boolean) to anon, authenticated, service_role;

-- The chat lists places to work: a home is not one.
create or replace function public.site_chat_region_lines(p_region text, p_location text default null::text, p_limit integer default 30)
 returns text language sql stable security definer set search_path to 'public' as $function$
  select string_agg(public.site_chat_venue_line(t.v, t.area), E'\n' order by t.o1, t.o2 desc nulls last)
    from (select v, l.name as area,
                 case when p_location is not null and v.webflow_location_id = p_location then 0 else 1 end as o1,
                 coalesce(v.google_rating_snapshot, 0) as o2
            from public.venues v
            left join public.webflow_locations l on l.id = v.webflow_location_id
           where v.webflow_region_id = p_region
             and v.website_status = 'released'
             and v.type <> 'coliving'
             and v.webflow_slug is not null
             and coalesce(v.business_status, '') <> 'CLOSED_PERMANENTLY'
           order by 3, 4 desc nulls last
           limit greatest(1, least(coalesce(p_limit, 30), 40))) t;
$function$;
