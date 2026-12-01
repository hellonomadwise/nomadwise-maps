-- Page views count people only (Jonathan, 1 Dec 2026: "yes please make
-- those changes"). From 6 Nov our own counter ran about 3 times PostHog's
-- people-only figure, mostly crawlers loading many listing pages once.
-- prices.js now skips automated browsers and waits 5 seconds in view;
-- this also refuses a hit whose user agent looks automated, so a cached
-- old prices.js or a script calling the function directly is filtered too.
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
begin
  if p_kind not in ('view', 'directions', 'request') or slug_ = '' or length(slug_) > 200 then
    return;
  end if;
  begin
    ua_ := coalesce(current_setting('request.headers', true)::json ->> 'user-agent', '');
  exception when others then
    ua_ := '';
  end;
  if ua_ = '' or ua_ ~* '(headless|phantom|curl|python|bot|spider|crawler|lighthouse|(Chrome|Firefox|Edg)/1(0[0-9]|1[0-9]|2[0-5])\.)' then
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
