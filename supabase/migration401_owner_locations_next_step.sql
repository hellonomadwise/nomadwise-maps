-- migration401: owner_locations also returns each page's checklist
-- (page_parts: parts, done, total, next), so My listing can show the
-- page's next step without opening Performance (Jonathan, 11 Dec 2026:
-- "do 1"; 4 owners have ever opened Performance, all land on My listing).
create or replace function public.owner_locations()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  em    text := public.owner_email();
  today date := (now() at time zone 'utc')::date;
  g_end date;
begin
  if em is null then raise exception 'Please sign in.'; end if;
  select max(day) into g_end from public.page_google_days;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', v.id,
             'views', coalesce((select sum(c.n) from public.page_counts c
                                 where c.venue_id = v.id and c.kind = 'view'
                                   and c.day > today - 30), 0),
             'google', coalesce((select sum(g.impressions) from public.page_google_days g
                                  where g.venue_id = v.id and g_end is not null
                                    and g.day > g_end - 30 and g.day <= g_end), 0),
             'requests', (select count(*) from public.enquiries e
                           where e.venue_id = v.id and e.status <> 'closed'
                             and e.created_at > now() - interval '30 days'),
             'parts', public.page_parts(v.id))
             order by v.name)
      from public.venues v
     where lower(coalesce(v.listing_owner_email, '')) = em), '[]'::jsonb);
end $function$;
