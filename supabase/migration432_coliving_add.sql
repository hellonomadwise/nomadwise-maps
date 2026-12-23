-- Migration 432: add a coliving home by hand (Control centre > Pages >
-- Coliving > + Add a home). Jonathan approved the mock-up on 23 Dec
-- 2026: a Coworking & cafes / Coliving switch, and a way to add a home
-- he comes across. It lands in Found, after the others, for Claude to
-- check like any other. Refused when the same home is already on the
-- list (its name in that town, or its own web page), saying where it is.

create or replace function public.coliving_stage_name(s text)
returns text language sql immutable set search_path = public as $$
  select case s when 'found' then 'Found' when 'checked' then 'Checked'
                when 'ready' then 'Ready to approve' when 'approved' then 'Approved'
                when 'live' then 'Live' when 'turned_down' then 'Turned down' else s end
$$;
revoke all on function public.coliving_stage_name(text) from public, anon, authenticated;

create or replace function public.admin_coliving_add(p_name text, p_town text default null,
                                                     p_country text default null,
                                                     p_website text default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  nm   text := nullif(btrim(coalesce(p_name, '')), '');
  tw   text := nullif(btrim(coalesce(p_town, '')), '');
  ct   text := nullif(btrim(coalesce(p_country, '')), '');
  web  text := nullif(btrim(coalesce(p_website, '')), '');
  page text;
  hit  record;
  id_  uuid;
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  if nm is null then raise exception 'Add the name of the home.'; end if;
  if length(nm) > 120 then raise exception 'That name is too long.'; end if;
  if web is not null and web !~* '^https?://' then web := 'https://' || web; end if;
  page := lower(regexp_replace(regexp_replace(coalesce(web, ''), '^https?://(www\.)?', '', 'i'), '[/?#]+$', ''));

  select c.name, case when v.website_status = 'released' then 'live' else c.stage end as stage into hit
    from coliving_candidates c left join venues v on v.id = c.venue_id
   where lower(c.name) = lower(nm) and (tw is null or c.town is null or lower(c.town) = lower(tw))
   limit 1;
  if found then
    raise exception '% is already on the list (%).', hit.name, coliving_stage_name(hit.stage);
  end if;

  -- The same web page, in the same town. An operator with many homes
  -- can give them all one page (Haaus: 30 in Barcelona), so a page that
  -- several listed homes share says nothing.
  if page <> '' then
    select min(c.name) as name, count(*) as n,
           min(case when v.website_status = 'released' then 'live' else c.stage end) as stage,
           min(c.town) as town into hit
      from coliving_candidates c left join venues v on v.id = c.venue_id
     where lower(regexp_replace(regexp_replace(coalesce(c.website, ''),
             '^https?://(www\.)?', '', 'i'), '[/?#]+$', '')) = page;
    if hit.n = 1 and (tw is null or hit.town is null or lower(hit.town) = lower(tw)) then
      raise exception '% is already on the list (%) with that website. If this is another of their homes, use its own page.',
        hit.name, coliving_stage_name(hit.stage);
    end if;
  end if;

  insert into coliving_candidates (sort, name, town, country, website, note)
  values ((select coalesce(max(sort), 0) + 1 from coliving_candidates), nm, tw, ct, web, 'Added by hand')
  returning id into id_;
  return id_;
end $$;
revoke all on function public.admin_coliving_add(text, text, text, text) from public, anon;
grant execute on function public.admin_coliving_add(text, text, text, text) to authenticated;
