-- A new home took the nearest region in Webflow, even when its own town has
-- one: Três Bandeiras (Ericeira) went live as "Coliving in Lisbon" on 26 Dec
-- 2026. A home now follows the live homes in the same town and country.
create or replace function public.coliving_region_follow() returns trigger
language plpgsql set search_path to 'public' as $f$
declare r text;
begin
  if new.type = 'coliving' and new.webflow_region_id is not null and new.city is not null then
    select v.webflow_region_id into r from venues v
     where v.type = 'coliving' and v.website_status = 'released' and v.id <> new.id
       and v.city = new.city and v.country = new.country and v.webflow_region_id is not null
     group by 1 order by count(*) desc limit 1;
    if r is not null and r <> new.webflow_region_id then
      new.webflow_region_id := r;
      new.webflow_location_id := null;
    end if;
  end if;
  return new;
end $f$;
drop trigger if exists venues_coliving_region on public.venues;
create trigger venues_coliving_region before insert or update of webflow_region_id on public.venues
  for each row execute function public.coliving_region_follow();
update public.venues set webflow_region_id = webflow_region_id, website_location_override = 'none'
 where type = 'coliving' and webflow_slug = 'portugal-ericeira-tres-bandeiras';
