-- Migration 388: an enquiry passed on by a Facebook or Instagram
-- message (Jonathan, 6 Dec 2026, after sending Naplab Chula's enquiry
-- on Facebook by hand: "Yes do it" to a "Sent it by Facebook or
-- Instagram" choice in the pass-on window).
--
-- Like WhatsApp (migration 316): he copies the message, sends it in
-- Facebook or Instagram himself, then presses "I sent it". The enquiry
-- leaves the list as passed on, the message is kept on the space in
-- Outreach when the space has a contact there, and, when ticked, the
-- customer is emailed that it has gone (the WhatsApp email, saying
-- Facebook or Instagram instead).

create or replace function public.enquiry_channel_word(p_channel text)
returns text language sql immutable as $$
  select case lower(coalesce(p_channel, ''))
           when 'facebook' then 'Facebook'
           when 'instagram' then 'Instagram'
         end
$$;

create or replace function public.admin_enquiry_message_draft(p_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  nd jsonb;
  w  text := public.enquiry_channel_word(p_channel);
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'admin only';
  end if;
  if w is null then raise exception 'Unknown channel.'; end if;
  nd := public.enquiry_nomad_whatsapp_email(p_id);
  return jsonb_build_object(
    'text', public.enquiry_whatsapp_text(p_id),
    'nomad_to', nd ->> 'to',
    'nomad_subject', nd ->> 'subject',
    'nomad_body', replace(coalesce(nd ->> 'body', ''), ' by WhatsApp', ' on ' || w));
end $$;
revoke all on function public.admin_enquiry_message_draft(uuid, text) from public, anon;
grant execute on function public.admin_enquiry_message_draft(uuid, text) to authenticated;

create or replace function public.admin_enquiry_passed_message(
  p_id uuid, p_channel text, p_body text default null,
  p_tell_nomad boolean default true,
  p_nomad_subject text default null, p_nomad_body text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  e    public.enquiries%rowtype;
  v    public.venues%rowtype;
  w    text := public.enquiry_channel_word(p_channel);
  sent text;
  cid  uuid;
  who  text;
  d    jsonb;
  told boolean := false;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'admin only';
  end if;
  if w is null then raise exception 'Unknown channel.'; end if;
  select * into e from public.enquiries where id = p_id for update;
  if not found then raise exception 'Enquiry not found.'; end if;
  if e.status <> 'waiting' then
    raise exception 'This enquiry has already been dealt with.';
  end if;
  if e.venue_id is null then
    raise exception 'Choose the space first.';
  end if;
  select * into v from public.venues where id = e.venue_id;
  d := public.admin_enquiry_message_draft(p_id, p_channel);
  sent := case when w = 'Facebook' then 'Facebook Messenger' else w end;

  update public.enquiries
     set status = 'passed', passed_to = sent, passed_at = now(),
         free_slot = coalesce(free_slot, false) or public.enquiry_pass_counts_free(e.venue_id),
         send_error = null
   where id = p_id;

  -- The message, on the space in Outreach when it has a contact there.
  begin
    cid := public.reopen_contact_id(v.id);
    if cid is not null then
      who := coalesce((select email from auth.users where id = auth.uid()), 'founder');
      insert into public.outreach_messages (contact_id, direction, template_key, subject, body, sent_by, at)
      values (cid, 'out', 'enquiry_passed_msg', w,
              left(coalesce(nullif(btrim(p_body), ''), d ->> 'text', ''), 4000),
              who || ' (' || w || ')', now());
      update public.space_contacts
         set last_out_at = now(),
             stage = case when stage in ('new', 'not_now') then 'contacted' else stage end
       where id = cid;
    end if;
  exception when others then
    null;
  end;

  if p_tell_nomad then
    perform public.send_enquiry_mail(
      e.email, 'spaces@nomadwise.io',
      coalesce(nullif(btrim(p_nomad_subject), ''), d ->> 'nomad_subject'),
      coalesce(nullif(btrim(p_nomad_body), ''), d ->> 'nomad_body'),
      'enquiry_passed_nomad', e.id::text, v.id, null);
    update public.enquiries set nomad_emailed_at = now() where id = p_id;
    told := true;
  end if;

  return jsonb_build_object('status', 'passed', 'to', sent, 'told', told);
end $$;
revoke all on function public.admin_enquiry_passed_message(uuid, text, text, boolean, text, text) from public, anon;
grant execute on function public.admin_enquiry_passed_message(uuid, text, text, boolean, text, text) to authenticated;
