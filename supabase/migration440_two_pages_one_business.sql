-- Migration 440: a place with desks and rooms has two pages, and Nomad
-- Maps knows they are one business.
--
-- Jonathan, 24 Dec 2026: "what do we do if theres a situation where the
-- same space has both coworking and coliving. will there need to be 2
-- entries. this sounds like a problem", then "yes go ahead" to: the
-- address sorts itself out, the owner hears from us once, one claim
-- covers both, and the pages link to each other.
--
--   coliving_homes.work_venue_id: the coworking (or cafe) entry of the
--     same business. Filled by coliving_pairs_fill() on every website
--     push: same website within 150 m, or the same first word of the
--     name within 60 m. A pair set by hand stays; work_none = true says
--     a home has none.
-- The coworking entry is the main one: outreach lines sit on it.

alter table public.coliving_homes
  add column if not exists work_venue_id uuid references public.venues(id) on delete set null,
  add column if not exists work_none boolean not null default false;
create index if not exists coliving_homes_work_idx on public.coliving_homes (work_venue_id);

create or replace function public.brand_word(p text)
returns text language sql immutable as $$
  select nullif(split_part(btrim(regexp_replace(lower(coalesce(p, '')), '[^a-z0-9]+', ' ', 'g')), ' ', 1), '')
$$;

create or replace function public.coliving_pairs_fill()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  with near as (
    select c.id, w.id wid, w.type,
           111000 * sqrt((c.lat - w.lat) ^ 2 + ((c.lng - w.lng) * cos(radians(c.lat))) ^ 2) m,
           outreach_own_domain(c.website) = outreach_own_domain(w.website) dom,
           brand_word(c.name) = brand_word(w.name) and length(brand_word(c.name)) >= 4
             and brand_word(c.name) not in ('casa', 'home', 'house', 'coliving', 'cowork', 'coworking', 'space', 'villa',
                                            'nomad', 'surf', 'hotel', 'hostel', 'cafe', 'coffee', 'work', 'beach') word
      from coliving_homes h join venues c on c.id = h.venue_id
      join venues w on w.type in ('coworking', 'cafe') and w.website_retired_at is null
                   and coalesce(w.website_status, '') <> 'retired'
                   and abs(c.lat - w.lat) < 0.002 and abs(c.lng - w.lng) < 0.005
     where h.work_venue_id is null and not h.work_none),
  best as (select distinct on (id) id, wid from near
            where (dom and m <= 150) or (word and m <= 60)
            order by id, (type = 'coworking') desc, m, wid)
  update coliving_homes h set work_venue_id = b.wid from best b where b.id = h.venue_id;
  get diagnostics n = row_count;
  -- An owner already on one of the two is the owner of both.
  update venues t set listing_owner_name = s.listing_owner_name, listing_owner_email = s.listing_owner_email,
                      listing_enquiry_email = coalesce(t.listing_enquiry_email, s.listing_enquiry_email)
    from coliving_homes h, venues s
   where h.work_venue_id is not null and s.id = h.work_venue_id and t.id = h.venue_id
     and btrim(coalesce(s.listing_owner_email, '')) <> '' and btrim(coalesce(t.listing_owner_email, '')) = '';
  return n;
end $$;
revoke all on function public.coliving_pairs_fill() from public, anon, authenticated;
grant execute on function public.coliving_pairs_fill() to service_role;

-- The entry that stands for the business.
create or replace function public.venue_main(p uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select coalesce((select h.work_venue_id from coliving_homes h where h.venue_id = p), p)
$$;
revoke all on function public.venue_main(uuid) from public, anon;

-- One claim covers both: the owner on one entry goes on the other, when
-- it has none or had the same one. The plan stays with its own page.
create or replace function public.venue_twin_owner()
returns trigger language plpgsql security definer set search_path = public as $$
declare was text := '';
begin
  if tg_op = 'UPDATE' then
    if new.listing_owner_email is not distinct from old.listing_owner_email then return new; end if;
    was := lower(btrim(coalesce(old.listing_owner_email, '')));
  elsif coalesce(new.listing_owner_email, '') = '' then return new;
  end if;
  update venues t
     set listing_owner_name = new.listing_owner_name, listing_owner_email = new.listing_owner_email,
         listing_enquiry_email = case when new.listing_owner_email is null then null
                                      else coalesce(t.listing_enquiry_email, new.listing_enquiry_email) end
   where t.id in (select h.work_venue_id from coliving_homes h where h.venue_id = new.id and h.work_venue_id is not null
                  union select h.venue_id from coliving_homes h where h.work_venue_id = new.id)
     and lower(btrim(coalesce(t.listing_owner_email, ''))) in ('', was)
     and t.listing_owner_email is distinct from new.listing_owner_email;
  return new;
exception when others then
  raise warning 'venue_twin_owner(%): %', new.id, sqlerrm;   -- never stops a claim
  return new;
end $$;
drop trigger if exists venue_twin_owner on public.venues;
create trigger venue_twin_owner after insert or update of listing_owner_email on public.venues
  for each row execute function public.venue_twin_owner();

-- What each page says about the other. Only when both are on the site.
create or replace function public.page_stay(p uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('u', '/coliving/' || lower(v.webflow_slug), 'n', v.name, 'b', h.bedrooms,
           'p', r.price, 'c', r.currency, 'per', r.per))
    from coliving_homes h join venues v on v.id = h.venue_id
    left join lateral (select x.price, x.currency, x.per from coliving_rooms x
                        where x.venue_id = v.id and x.status = 'live' and x.price is not null
                        order by array_position(array['month', '4 weeks', 'week', 'night'], x.per) nulls last, x.price limit 1) r on true
   where h.work_venue_id = p and v.website_status = 'released' and v.webflow_slug is not null and v.website_retired_at is null
   order by v.name limit 1
$$;
create or replace function public.page_work(p uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('u', '/coworking/' || w.webflow_slug, 'n', w.name, 't', w.type)
    from coliving_homes h join venues w on w.id = h.work_venue_id
   where h.venue_id = p and w.website_status = 'released' and w.webflow_slug is not null and w.website_retired_at is null
$$;
revoke all on function public.page_stay(uuid) from public, anon, authenticated;
revoke all on function public.page_work(uuid) from public, anon, authenticated;

-- For the page to approve: which homes have a coworking page too.
create or replace function public.admin_coliving_pairs()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'founders only'; end if;
  return coalesce((select jsonb_object_agg(h.venue_id, jsonb_build_object('name', w.name, 'slug', w.webflow_slug, 'type', w.type,
                     'told', exists (select 1 from space_contacts c where c.venue_id = w.id and c.last_out_at is not null)))
                     from coliving_homes h join venues w on w.id = h.work_venue_id), '{}'::jsonb);
end $$;
revoke all on function public.admin_coliving_pairs() from public, anon;
grant execute on function public.admin_coliving_pairs() to authenticated;

do $$
declare d text; o text; f text;
begin
  d := pg_get_functiondef('public.coliving_places_fill()'::regprocedure); o := d;
  if position('coliving_pairs_fill' in d) = 0 then
    d := replace(d, '  perform coliving_levels_fill();', '  perform coliving_levels_fill();
  perform coliving_pairs_fill();');
    if d = o then raise exception 'coliving_places_fill anchor'; end if;
    execute d;
  end if;

  d := pg_get_functiondef('public.page_wifi(text)'::regprocedure); o := d;
  if position('page_stay' in d) = 0 then
    d := replace(d, '''work'', public.cafe_work_proof(v))', '''work'', public.cafe_work_proof(v),
           ''stay'', public.page_stay(v.id))');
    if d = o then raise exception 'page_wifi anchor'; end if;
    execute d;
  end if;

  d := pg_get_functiondef('public.coliving_page(text)'::regprocedure); o := d;
  if position('page_work' in d) = 0 then
    d := replace(d, '''source'', h.source_name,', '''work'', public.page_work(v.id),
      ''source'', h.source_name,');
    if d = o then raise exception 'coliving_page anchor'; end if;
    execute d;
  end if;

  -- One line in Outreach for the business: on the coworking entry.
  foreach f in array array['outreach_new_page_line', 'outreach_box_for_venue', 'outreach_line_for_venue'] loop
    d := pg_get_functiondef(('public.' || f || '(uuid)')::regprocedure); o := d;
    if position('venue_main' in d) = 0 then
      d := regexp_replace(d, E'\nbegin\n', E'\nbegin\n  p_venue := public.venue_main(p_venue);  -- migration 440\n');
      if d = o then raise exception '% anchor', f; end if;
      execute d;
    end if;
  end loop;
  d := pg_get_functiondef('public.outreach_owner_sync(uuid, boolean)'::regprocedure); o := d;
  if position('venue_main' in d) = 0 then
    d := regexp_replace(d, E'\nbegin\n', E'\nbegin\n  if public.venue_main(p_venue) <> p_venue then return ''with its coworking page''; end if;  -- migration 440\n');
    if d = o then raise exception 'outreach_owner_sync anchor'; end if;
    execute d;
  end if;

  -- A home has no opening hours to ask for.
  d := pg_get_functiondef('public.owner_hours_ask()'::regprocedure); o := d;
  if position('coliving' in d) = 0 then
    d := regexp_replace(d, E'\nbegin\n', E'\nbegin\n  if new.type = ''coliving'' then return new; end if;  -- migration 440\n');
    if d = o then raise exception 'owner_hours_ask anchor'; end if;
    execute d;
  end if;

  -- A live home counts as on the site when its owner looks it up.
  d := pg_get_functiondef('public.claim_search(text)'::regprocedure); o := d;
  if position('coliving' in d) = 0 then
    d := replace(d, 'v.webflow_cms_id is not null', '(v.webflow_cms_id is not null or (v.type = ''coliving'' and v.website_status = ''released''))');
    if d = o then raise exception 'claim_search anchor'; end if;
    execute d;
  end if;

  -- The message: a home's own page link (it had the home page's), and
  -- both links when the business has two pages.
  d := pg_get_functiondef('public.admin_outreach_preview(uuid, text)'::regprocedure); o := d;
  if position('migration 440' in d) = 0 then
    d := replace(d, 'page_link := case when v.webflow_cms_id is not null and',
      'page_link := case when (v.webflow_cms_id is not null or (v.type = ''coliving'' and v.website_status = ''released'')) and');
    if d = o then raise exception 'preview anchor 1'; end if; o := d;
    d := replace(d, 'subj := t.subject; body := t.body;', 'subj := t.subject; body := t.body;
  -- (migration 440)
  if v.id is not null and p_key in (''invite_new_page'', ''invite_new_page_wa'', ''invite_listed'', ''invite_listed_wa'')
     and public.page_stay(v.id) is not null then
    body := replace(body, ''we have a page listed for you,'', ''we have two pages listed for you, one for your ''
              || case when v.type = ''cafe'' then ''cafe'' else ''coworking space'' end || '' and one for your rooms,'');
    body := replace(body, ''we have a page listed for {space},'', ''we have two pages listed for {space}, one for the ''
              || case when v.type = ''cafe'' then ''cafe'' else ''coworking space'' end || '' and one for the rooms,'');
    body := replace(body, ''{page_link}'', ''{page_link}'' || E''\n'' || ''https://www.nomadwise.io'' || (public.page_stay(v.id) ->> ''u''));
    body := replace(body, ''update your page,'', ''update your pages,'');
  end if;');
    if d = o then raise exception 'preview anchor 2'; end if;
    execute d;
  end if;
end $$;

select public.coliving_pairs_fill();
