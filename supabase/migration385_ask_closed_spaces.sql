-- Migration 385: ask a temporarily closed space whether and when it is
-- opening again (Jonathan, 4 Dec 2026: "For these temp closed spaces
-- I'd like to be able to send an email or WhatsApp message to them if
-- we have those details, to ask them if or when they will be opening up
-- again").
--
-- The space's outreach contact (space_contacts) carries the email, the
-- WhatsApp number and Instagram; the venue's own contact fields fill a
-- gap. Emails go through admin_outreach_send (from Jonathan, answers to
-- spaces@, the daily cap and the 30-day rule apply). WhatsApp and
-- Instagram are sent by hand and recorded with "I sent it", as in
-- Outreach. The card remembers when and how they were asked.

alter table public.venues
  add column if not exists closed_asked_at timestamptz,
  add column if not exists closed_asked_via text;

-- The contact to write to, and what we have for it.
create or replace function public.reopen_contact_id(p_venue uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select c.id from public.space_contacts c
   where c.venue_id = p_venue and not coalesce(c.is_test, false)
   order by (c.email is not null) desc, (c.phone is not null) desc, c.created_at
   limit 1
$$;
revoke all on function public.reopen_contact_id(uuid) from public, anon, authenticated;

create or replace function public.admin_reopen_contact(p_venue uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v public.venues;
  c public.space_contacts;
  em text;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into v from public.venues where id = p_venue;
  if v.id is null then raise exception 'Space not found.'; end if;
  select * into c from public.space_contacts where id = public.reopen_contact_id(p_venue);
  em := coalesce(nullif(btrim(c.email), ''),
                 (select nullif(btrim(e), '') from unnest(coalesce(v.contact_emails, '{}'::text[])) e
                   where btrim(e) like '%@%' limit 1));
  return jsonb_build_object(
    'contact_id', c.id,
    'name', v.name,
    'url', case when coalesce(v.webflow_slug, '') <> ''
                then 'https://www.nomadwise.io/coworking/' || v.webflow_slug end,
    'email', case when c.unsubscribed_at is null then em end,
    'unsubscribed', c.unsubscribed_at is not null,
    'whatsapp', coalesce(nullif(btrim(v.contact_whatsapp), ''), nullif(btrim(c.phone), '')),
    'instagram', coalesce(nullif(btrim(v.contact_instagram), ''), nullif(btrim(c.instagram), ''),
                          nullif(btrim(v.instagram), '')),
    'last_out_at', c.last_out_at,
    'asked_at', v.closed_asked_at,
    'asked_via', v.closed_asked_via);
end $$;
revoke all on function public.admin_reopen_contact(uuid) from public, anon;
grant execute on function public.admin_reopen_contact(uuid) to authenticated;

-- Send the email (through the outreach sender) and note it on the card.
create or replace function public.admin_reopen_email(
  p_venue uuid, p_subject text, p_body text, p_force boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v   public.venues;
  cid uuid;
  em  text;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into v from public.venues where id = p_venue;
  cid := public.reopen_contact_id(p_venue);
  if cid is null then raise exception 'There is no contact for this space yet.'; end if;
  -- An address held on the space only: put it on the contact, so the
  -- outreach sender (which writes to the contact) can use it.
  if (select email from public.space_contacts where id = cid) is null then
    em := (select nullif(btrim(e), '') from unnest(coalesce(v.contact_emails, '{}'::text[])) e
            where btrim(e) like '%@%' limit 1);
    if em is null then raise exception 'There is no email address for this space.'; end if;
    update public.space_contacts set email = lower(em), updated_at = now() where id = cid;
  end if;
  perform public.admin_outreach_send(cid, p_subject, p_body, null, coalesce(p_force, false));
  update public.venues set closed_asked_at = now(), closed_asked_via = 'email' where id = p_venue;
  return public.admin_reopen_contact(p_venue);
end $$;
revoke all on function public.admin_reopen_email(uuid, text, text, boolean) from public, anon;
grant execute on function public.admin_reopen_email(uuid, text, text, boolean) to authenticated;

-- A WhatsApp or Instagram message sent by hand: recorded on the contact
-- (as Outreach does) and on the card.
create or replace function public.admin_reopen_sent(
  p_venue uuid, p_channel text, p_body text, p_at timestamptz default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  cid uuid;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  if p_channel not in ('whatsapp', 'instagram') then
    raise exception 'Unknown channel.';
  end if;
  cid := public.reopen_contact_id(p_venue);
  -- Written to the contact's history as its own kind of message, without
  -- moving the contact along the outreach steps (it is not a claim
  -- invitation).
  if cid is not null then
    insert into public.outreach_messages (contact_id, direction, template_key, subject, body, sent_by, at)
    values (cid, 'out', 'reopen_ask',
            case when p_channel = 'whatsapp' then 'WhatsApp' else 'Instagram' end,
            left(coalesce(p_body, ''), 4000),
            coalesce((select email from auth.users where id = auth.uid()), 'founder')
              || case when p_channel = 'whatsapp' then ' (WhatsApp)' else ' (Instagram)' end,
            greatest(now() - interval '6 hours', least(now(), coalesce(p_at, now()))));
    update public.space_contacts set last_out_at = now() where id = cid;
  end if;
  update public.venues set closed_asked_at = now(), closed_asked_via = p_channel where id = p_venue;
  return public.admin_reopen_contact(p_venue);
end $$;
revoke all on function public.admin_reopen_sent(uuid, text, text, timestamptz) from public, anon;
grant execute on function public.admin_reopen_sent(uuid, text, text, timestamptz) to authenticated;
