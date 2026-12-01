-- Migration 376: the pages that went live on one day, for a tap on a
-- bar of "New pages live each day" on Home (Jonathan, 1 Dec 2026:
-- "can these charts be clickable. with hover over with split").
-- Days are London days, as in admin_listings_goal().
create or replace function public.admin_pages_live_on(p_day date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', v.id,
             'name', v.name,
             'city', v.city,
             'country', v.country,
             'type', v.type,
             'slug', v.webflow_slug,
             'at', v.new_page_live_at) order by v.new_page_live_at)
      from public.venues v
     where v.new_page_live_at is not null
       and (v.new_page_live_at at time zone 'Europe/London')::date = p_day), '[]'::jsonb);
end $$;
revoke all on function public.admin_pages_live_on(date) from public, anon;
grant execute on function public.admin_pages_live_on(date) to authenticated;
