-- Migration 416: "Edit page" for founders, and cafes to check for laptops.
-- Both from mock-ups Jonathan approved on 18 Dec 2026.
--
-- 1. Edit page (Pages, search result, on a page with an owner): the
--    description, contact details and, on Premium pages, the message
--    on the page, edited by a founder. Written where the owner's own
--    edits go (owner_content, website, instagram, listing_enquiry_email),
--    so the owner sees them in their Owner account; also into an open
--    draft of theirs, so their next save does not put the old text
--    back. No email to the owner (Jonathan's choice). Prices stay in
--    Price check.
--
-- 2. Cafes to check (Quality): live cafe pages without
--    "Popular with people working on laptops" (migration 412), one at
--    a time, the 86 with a WiFi speed of 0 first. People work here:
--    the line shows. Not for laptops: laptops_allowed is false, so it
--    never shows; the page stays. Skip: back in 30 days.

alter table public.venues
  add column if not exists laptops_checked    text check (laptops_checked in ('work', 'no')),
  add column if not exists laptops_checked_at timestamptz,
  add column if not exists laptops_skipped_at timestamptz;

-- What makes a cafe "popular with people working on laptops".
create or replace function public.cafe_work_proof(v public.venues)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(v.type = 'cafe'
     and coalesce(v.laptops_allowed, true)
     and (coalesce(v.laptops_checked = 'work', false)
          or coalesce(v.wifi_speed_mbps, 0) > 0
          or coalesce(v.listing_owner_email, '') <> ''
          or exists (select 1 from public.discovered_places d
                      where d.google_place_id = v.google_place_id
                        and coalesce(d.signal_laptop, 0) > 0)
          or exists (select 1 from public.submissions s
                      where s.venue_id = v.id and s.kind = 'confirm'
                        and s.status = 'verified'
                        and (s.payload->>'laptops_allowed')::boolean)), false)
$$;

create or replace function public.page_wifi(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
           'mbps', case when v.wifi_speed_mbps > 0
                        then round(v.wifi_speed_mbps)::int end,
           'at', v.wifi_tested_at::date,
           'by', case when v.wifi_test_source = 'visitor' then v.wifi_tested_by end,
           'src', v.wifi_test_source,
           'space', v.name,
           'work', public.cafe_work_proof(v))
    from public.venues v
   where v.webflow_slug = lower(p_slug)
   order by v.wifi_tested_at desc nulls last
   limit 1
$$;

create or replace function public.admin_cafes_to_check(p_limit int default 3)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  res jsonb;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  with c as (
    select v.*
      from public.venues v
     where v.type = 'cafe' and v.website_status = 'released'
       and v.webflow_slug is not null
       and coalesce(v.laptops_allowed, true)
       and v.laptops_checked is null
       and (v.laptops_skipped_at is null or v.laptops_skipped_at < now() - interval '30 days')
       and not public.cafe_work_proof(v))
  select jsonb_build_object(
           'total', (select count(*) from c),
           'zero', (select count(*) from c where c.wifi_speed_mbps = 0),
           'rows', coalesce((
             select jsonb_agg(r) from (
               select jsonb_build_object(
                        'id', c.id, 'name', c.name, 'slug', c.webflow_slug,
                        'place', concat_ws(', ',
                          (select lo.name from public.webflow_locations lo where lo.id = c.webflow_location_id),
                          (select rg.name from public.webflow_regions rg where rg.id = c.webflow_region_id)),
                        'rating', c.google_rating_snapshot,
                        'reviews', c.google_reviews_snapshot,
                        'place_id', c.google_place_id,
                        'photo', coalesce(
                          case when jsonb_typeof(c.owner_content -> 'photos') = 'array'
                               then c.owner_content -> 'photos' ->> 0 end,
                          case when jsonb_typeof(c.website_photos) = 'array'
                               then c.website_photos ->> 0 end)) r
                 from c
                order by (c.wifi_speed_mbps = 0) desc nulls last,
                         c.google_reviews_snapshot desc nulls last, c.name
                limit greatest(1, least(coalesce(p_limit, 3), 20))) x), '[]'::jsonb))
    into res;
  return res;
end $$;
revoke all on function public.admin_cafes_to_check(int) from public, anon;
grant execute on function public.admin_cafes_to_check(int) to authenticated;

create or replace function public.admin_cafe_check(p_venue uuid, p_answer text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  if p_answer = 'work' then
    update public.venues
       set laptops_checked = 'work', laptops_checked_at = now(), laptops_skipped_at = null
     where id = p_venue;
  elsif p_answer = 'no' then
    update public.venues
       set laptops_checked = 'no', laptops_checked_at = now(),
           laptops_allowed = false, laptops_skipped_at = null
     where id = p_venue;
  elsif p_answer = 'skip' then
    update public.venues set laptops_skipped_at = now() where id = p_venue;
  else
    raise exception 'Unknown answer.';
  end if;
end $$;
revoke all on function public.admin_cafe_check(uuid, text) from public, anon;
grant execute on function public.admin_cafe_check(uuid, text) to authenticated;

create or replace function public.admin_owner_page_set(p_venue uuid, p jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v     public.venues%rowtype;
  oc    jsonb;
  ment  jsonb;
  patch jsonb;
  em    text := lower(btrim(coalesce(p->>'enquiry_email', '')));
  n     int;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into v from public.venues where id = p_venue for update;
  if v.id is null then
    raise exception 'No such space.';
  end if;
  if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Please check the email address.';
  end if;
  if coalesce(p->>'description', '') ~ '[—–]' then
    raise exception 'Please take out the long dash; the site does not use them.';
  end if;
  ment := case when v.listing_tier = 'verified' and p ? 'mention' then
            jsonb_strip_nulls(jsonb_build_object(
              'kind',  nullif(left(btrim(coalesce(p#>>'{mention,kind}', '')), 20), ''),
              'title', nullif(left(btrim(coalesce(p#>>'{mention,title}', '')), 90), ''),
              'body',  nullif(left(btrim(coalesce(p#>>'{mention,body}', '')), 300), ''),
              'cta',   nullif(left(btrim(coalesce(p#>>'{mention,cta}', '')), 40), ''),
              'url',   nullif(left(btrim(coalesce(p#>>'{mention,url}', '')), 300), '')))
          end;
  oc := coalesce(v.owner_content, '{}'::jsonb) - 'description' - 'whatsapp';
  oc := oc || jsonb_strip_nulls(jsonb_build_object(
          'description', nullif(left(btrim(coalesce(p->>'description', '')), 8000), ''),
          'whatsapp', nullif(left(btrim(coalesce(p->>'whatsapp', '')), 60), '')));
  if ment is not null then
    oc := (oc - 'mention') || case when ment = '{}'::jsonb or ment->>'title' is null
                                   then '{}'::jsonb else jsonb_build_object('mention', ment) end;
  end if;

  update public.venues
     set owner_content = oc,
         owner_content_at = now(),
         website = nullif(left(btrim(coalesce(p->>'website', '')), 300), ''),
         instagram = nullif(left(btrim(coalesce(p->>'instagram', '')), 300), ''),
         listing_enquiry_email = nullif(left(em, 200), ''),
         listing_sync_requested_at = now(),
         listing_synced_at = null,
         listing_sync_error = null
   where id = p_venue;

  -- An open draft of the owner's takes the same text, so they see it
  -- and their next save does not put the old words back.
  patch := jsonb_build_object(
             'description', coalesce(oc->>'description', ''),
             'whatsapp', coalesce(oc->>'whatsapp', ''),
             'website', coalesce(p->>'website', ''),
             'instagram', coalesce(p->>'instagram', ''),
             'enquiry_email', em)
           || case when ment is not null then jsonb_build_object('mention', coalesce(oc->'mention', '{}'::jsonb)) else '{}'::jsonb end;
  update public.owner_drafts
     set draft = draft || patch, updated_at = now()
   where venue_id = p_venue and status in ('draft', 'submitted') and discarded_at is null;
  get diagnostics n = row_count;

  begin
    perform public.nudge_github();
  exception when others then null;
  end;
  return jsonb_build_object('venue_id', p_venue, 'drafts', n);
end $$;
revoke all on function public.admin_owner_page_set(uuid, jsonb) from public, anon;
grant execute on function public.admin_owner_page_set(uuid, jsonb) to authenticated;
