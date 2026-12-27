-- Migration 462: "Did Hub Bali reply?" (Jonathan, 27 Dec 2026: "2 go").
-- The follow-up after a request asked for a favour and got 0 answers out
-- of 10 emails. It now offers help: the four answers are in the email,
-- the page behind them (nomadmaps.io/found) has the tapped one picked and
-- one press saves it. "No reply yet" reminds the space, once. No answer
-- in four days: one reminder to the guest. Requests sent straight to a
-- space (status sent) are asked about as well. Safe to run twice.
-- A press saves, never the opening of a link: mail programs open links.
-- Off switch as before: sync_settings enquiry_followup {"on": false}.

alter table public.enquiries
  add column if not exists followup_reminded_at timestamptz,  -- the guest, a second time
  add column if not exists space_reminded_at    timestamptz;  -- the space, after "no reply yet"

alter table public.enquiries drop constraint if exists enquiries_outcome_check;
alter table public.enquiries add constraint enquiries_outcome_check check (outcome is null or outcome in
  ('booked', 'not_chosen', 'looking', 'elsewhere', 'waiting', 'deciding'));

create or replace function public.enquiry_first_name(p_name text)
returns text language sql immutable set search_path to 'public' as $$
  select nullif(nullif(split_part(btrim(coalesce(p_name, '')), ' ', 1), ''), 'Someone')
$$;

-- the words both the template and the plain email use
create or replace function public.enquiry_followup_words(p_names text[], p_asked timestamptz, p_again boolean)
returns jsonb language sql stable set search_path to 'public' as $$
  select jsonb_build_object(
    'subject_line', case when p_again then 'Have you heard from ' || case when n = 1 then nm else 'them' end || '?'
                         when n = 1 then 'Did ' || nm || ' reply?'
                         else 'Did they reply to you?' end,
    'preview', case when n = 1 then 'If not, we will remind them for you.' else 'If not, we will remind them for you: ' || nm || '.' end,
    'lead', case when p_again then 'A few days ago I asked whether ' || nm || ' had replied to your request. One tap is enough, and if they have not, we will remind them for you.'
                 else w || ' you asked ' || nm || ' about working there. Have they replied?' end,
    'going', case when n = 1 then 'Yes, and I am going with them' else 'Yes, and I am going with one of them' end,
    'help', case when p_again then '' else 'If they have not replied, we will remind them and show you other spaces nearby.' end)
  from (select coalesce(array_length(p_names, 1), 0) as n, public.enquiry_space_names(p_names) as nm,
               case when date_trunc('week', p_asked) = date_trunc('week', now() - interval '7 days') then 'Last week'
                    else 'A few days ago' end as w) x
$$;

create or replace function public.enquiry_followup_mail(p_to text, p_first text, p_names text[], p_asked timestamptz, p_token uuid, p_again boolean)
returns void language plpgsql security definer set search_path to 'public' as $$
declare
  w jsonb := public.enquiry_followup_words(p_names, p_asked, p_again);
  u text := 'https://nomadmaps.io/found/?k=' || p_token::text;
begin
  perform public.pm_set_model('enquiry_followup', 'enquiry-followup-nomad',
    w || jsonb_build_object('greeting_name', coalesce(p_first, 'there'), 'space_names', public.enquiry_space_names(p_names),
      'cta_url', u, 'url_none', u || '&a=none', 'url_going', u || '&a=going',
      'url_deciding', u || '&a=deciding', 'url_elsewhere', u || '&a=elsewhere'));
  -- (these words are only used if the template is ever switched off)
  perform public.send_owner_email(p_to, w ->> 'subject_line',
    'Hi ' || coalesce(p_first, 'there') || ',' || E'\n\n' || (w ->> 'lead') || E'\n\n[[button]]\n\n'
      || case when w ->> 'help' = '' then '' else (w ->> 'help') || E'\n\n' end
      || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise',
    'enquiry_followup', p_token::text, 'Tell us in one tap', u);
end $$;
revoke all on function public.enquiry_followup_mail(text, text, text[], timestamptz, uuid, boolean) from public, anon, authenticated;

create or replace function public.enquiry_followup_send()
returns integer language plpgsql security definer set search_path to 'public' as $function$
declare
  r    record;
  tok  uuid;
  sent integer := 0;
begin
  if not coalesce((select (value ->> 'on')::boolean from public.sync_settings
                    where key = 'enquiry_followup'), false) then
    return 0;
  end if;
  -- 1. five days on: one email per guest, however many spaces they asked
  for r in
    select lower(e.email) as em, min(e.name) as nm, max(coalesce(e.passed_at, e.sent_at)) as asked,
           array_agg(e.id order by coalesce(e.passed_at, e.sent_at)) as ids,
           array_agg(v.name order by coalesce(e.passed_at, e.sent_at)) as names
      from public.enquiries e
      join public.venues v on v.id = e.venue_id
     where e.status in ('passed', 'sent')
       and coalesce(e.is_test, false) is not true
       and v.type is distinct from 'coliving'  -- (migration 443: coliving_checkins_run)
       and coalesce(e.passed_at, e.sent_at) between now() - interval '12 days' and now() - interval '5 days'
       and e.followup_sent_at is null
       and e.outcome is null
       and position('@' in coalesce(e.email, '')) > 1
       and lower(e.email) not like '%@nomadwise.io'
       -- asked at most once a month
       and not exists (select 1 from public.enquiries x
                        where lower(x.email) = lower(e.email)
                          and x.followup_sent_at > now() - interval '30 days')
     group by lower(e.email)
     limit 25
  loop
    tok := gen_random_uuid();
    begin
      perform public.enquiry_followup_mail(r.em, public.enquiry_first_name(r.nm), r.names, r.asked, tok, false);
      update public.enquiries set followup_token = tok, followup_sent_at = now() where id = any(r.ids);
      sent := sent + 1;
    exception when others then
      null; -- tried again tomorrow
    end;
  end loop;

  -- 2. four days later, no answer: once more, and never again. Only
  --    guests who got the new email.
  for r in
    select e.followup_token as tok, lower(min(e.email)) as em, min(e.name) as nm,
           max(coalesce(e.passed_at, e.sent_at)) as asked, array_agg(e.id) as ids,
           array_agg(v.name order by coalesce(e.passed_at, e.sent_at)) as names
      from public.enquiries e
      join public.venues v on v.id = e.venue_id
     where e.followup_token is not null
       and e.followup_sent_at >= timestamptz '2026-12-28 00:00:00+00'
       and e.followup_sent_at between now() - interval '10 days' and now() - interval '4 days'
     group by e.followup_token
    having bool_and(e.outcome is null and e.followup_reminded_at is null)
     limit 25
  loop
    begin
      perform public.enquiry_followup_mail(r.em, public.enquiry_first_name(r.nm), r.names, r.asked, r.tok, true);
      update public.enquiries set followup_reminded_at = now() where id = any(r.ids);
      sent := sent + 1;
    exception when others then null;
    end;
  end loop;
  return sent;
end $function$;

-- the reminder to the space
create or replace function public.enquiry_reminder_email(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  e   public.enquiries%rowtype;
  v   public.venues%rowtype;
  who text;
begin
  select * into e from public.enquiries where id = p_id;
  if e.id is null or e.venue_id is null then return null; end if;
  select * into v from public.venues where id = e.venue_id;
  who := coalesce(public.enquiry_first_name(e.name), 'A remote worker');
  return jsonb_build_object(
    'subject', 'Nomadwise: ' || who || ' is still hoping to hear from ' || v.name,
    'body',
      'Hi ' || v.name || ' team,' || E'\n\n'
      || who || ' asked about working at ' || v.name || ' on ' || to_char(e.created_at at time zone 'utc', 'FMDD Mon')
      || ' and has not heard back yet. Could you send a short reply, even if you have no space?' || E'\n\n'
      || 'Name: ' || e.name || E'\n' || 'Email: ' || e.email
      || coalesce(E'\n' || 'Phone: ' || nullif(btrim(coalesce(e.phone, '')), ''), '')
      || case e.want when 'day_pass' then E'\nInterested in: a day pass'
                     when 'desk_month' then E'\nInterested in: a desk for a month or longer'
                     when 'event' then E'\nInterested in: a meeting or event' else '' end
      || coalesce(E'\n' || 'Dates: ' || nullif(btrim(coalesce(e.dates, '')), ''), '')
      || coalesce(E'\n' || 'People: ' || e.people::text, '') || E'\n\n'
      || 'Their message:' || E'\n' || coalesce(nullif(btrim(e.message), ''), '(No message)') || E'\n\n'
      || 'To reply, simply answer this email. Your reply goes directly to '
      || case when who = 'A remote worker' then 'them' else who end || '.' || E'\n\n'
      || 'If you have a question for us, write to spaces@nomadwise.io.' || E'\n\n'
      || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise');
end $$;
revoke all on function public.enquiry_reminder_email(uuid) from public, anon, authenticated;

-- the page behind the buttons
create or replace function public.enquiry_reply_view(p_token uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  with me as (
    select e.*, v.name as vn, v.webflow_location_id as loc, v.type as vt
      from public.enquiries e join public.venues v on v.id = e.venue_id
     where p_token is not null and e.followup_token = p_token
       and e.followup_sent_at > now() - interval '90 days'),
  near as (
    select l.name, 'https://www.nomadwise.io/locations/' || l.slug as url
      from public.webflow_locations l
     where l.id = (select loc from me where loc is not null order by created_at desc limit 1)
       and (select count(*) from public.venues o
             where o.webflow_location_id = l.id and o.type = 'coworking' and o.website_status = 'released'
               and o.website_retired_at is null
               and o.id not in (select venue_id from me)) > 0)
  select case when exists (select 1 from me) then jsonb_build_object(
    'first', (select public.enquiry_first_name(min(name)) from me),
    'spaces', (select jsonb_agg(jsonb_build_object('id', id, 'name', vn, 'answer', outcome,
                 'reminded', space_reminded_at is not null) order by created_at) from me),
    'near', (select jsonb_build_object('name', name, 'url', url) from near)) end
$$;

create or replace function public.enquiry_reply_answer(p_token uuid, p_choice text, p_ids uuid[] default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  r    record;
  was  text;
  now_ text;
  ids  uuid[];
  dest text;
  mail jsonb;
  done text := '';
  nm   text;
  sp   text;
begin
  if coalesce(p_choice, '') not in ('none', 'going', 'deciding', 'elsewhere') then raise exception 'Unknown answer.'; end if;
  perform 1 from public.enquiries where followup_token = p_token for update;
  select array_agg(e.id), string_agg(coalesce(e.outcome, '') || ':' || e.id, ',' order by e.id), min(e.name)
    into ids, was, nm
    from public.enquiries e
   where p_token is not null and e.followup_token = p_token and e.followup_sent_at > now() - interval '90 days';
  if ids is null then raise exception 'This link is not valid any more.'; end if;
  -- the spaces the answer is about: all of them, unless some were picked
  p_ids := (select array_agg(i) from unnest(coalesce(p_ids, ids)) i where i = any(ids));
  if p_ids is null then raise exception 'Choose one of the spaces.'; end if;
  if p_choice = 'going' and array_length(p_ids, 1) <> 1 then raise exception 'Choose one of the spaces.'; end if;

  update public.enquiries e set outcome_at = now(), outcome = case p_choice
      when 'elsewhere' then 'elsewhere'
      when 'deciding'  then 'deciding'
      when 'going'     then case when e.id = any(p_ids) then 'booked' else 'not_chosen' end
      else                  case when e.id = any(p_ids) then 'waiting' else 'deciding' end end
   where e.id = any(ids);
  select string_agg(coalesce(e.outcome, '') || ':' || e.id, ',' order by e.id) into now_
    from public.enquiries e where e.id = any(ids);
  if now_ is not distinct from was then return public.enquiry_reply_view(p_token); end if;

  if p_choice = 'none' then
    for r in select e.*, v.name as vn from public.enquiries e join public.venues v on v.id = e.venue_id
              where e.id = any(p_ids) and e.space_reminded_at is null loop
      dest := lower(btrim(coalesce(nullif(btrim(coalesce(r.to_email, '')), ''), r.passed_to, '')));
      if dest ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
        begin
          mail := public.enquiry_reminder_email(r.id);
          perform public.send_enquiry_mail(dest, r.email, mail ->> 'subject', mail ->> 'body',
                                           'enquiry_reminder', r.id::text, r.venue_id);
          update public.enquiries set space_reminded_at = now() where id = r.id;
          done := done || ' We have just reminded ' || r.vn || ' by email.';
        exception when others then done := done || ' The reminder to ' || r.vn || ' could not be sent: please write to them.';
        end;
      else
        done := done || ' ' || r.vn || ' got it by message, so please remind them yourself.';
      end if;
    end loop;
  end if;

  select public.enquiry_space_names(array_agg(v.name)) into sp
    from public.enquiries e join public.venues v on v.id = e.venue_id where e.id = any(p_ids);
  perform public.notify_phone(
    case p_choice when 'going' then 'A customer booked' when 'none' then 'No reply yet: ' || sp
                  when 'deciding' then 'They replied: ' || sp else 'A customer went elsewhere' end,
    coalesce(public.enquiry_first_name(nm), 'Someone')
      || case p_choice when 'going' then ' is going with ' || sp || '.' when 'none' then ' has not heard from ' || sp || '.' || done
                       when 'deciding' then ' has heard back from ' || sp || ' and is still deciding.'
                       else ' asked ' || sp || ' and found somewhere else.' end,
    case when p_choice = 'going' then 'tada' else 'bell' end);
  return public.enquiry_reply_view(p_token);
end $$;
grant execute on function public.enquiry_reply_view(uuid) to anon, authenticated;
grant execute on function public.enquiry_reply_answer(uuid, text, uuid[]) to anon, authenticated;

-- "FOR SPACES" stays off an email to a guest
create or replace function public.owner_email_html(p_text text, p_cta_label text default null, p_cta_url text default null)
returns text language sql immutable as $$
  select public.email_html(p_text, p_cta_label, p_cta_url,
                           coalesce(p_cta_url, '') not like 'https://nomadmaps.io/?found=%'
                           and coalesce(p_cta_url, '') not like 'https://nomadmaps.io/found/%'
                           and coalesce(p_cta_url, '') not like 'https://nomadmaps.io/heard/%');
$$;

-- the email itself (Postmark template, pushed by hand after this)
update public.email_templates set
  name = 'Did they reply? (remote worker)',
  subject = '{{subject_line}}',
  html_body = public.pm_p('Hi {{greeting_name}},') || public.pm_p('{{lead}}')
    || '<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="100%" style="margin:4px 0 14px;">'
    || (select string_agg('<tr><td style="padding:0 0 10px;"><a href="{{' || u || '}}" style="display:block;padding:14px 16px;border:1px solid #C4CAD1;border-radius:8px;font-size:16px;line-height:1.3;font-weight:700;color:#142032;text-decoration:none;text-align:center;">' || t || '</a></td></tr>', '' order by n)
          from (values (1, 'url_none', 'No reply yet'), (2, 'url_going', '{{going}}'), (3, 'url_deciding', 'Yes, still deciding'), (4, 'url_elsewhere', 'I went somewhere else')) b(n, u, t))
    || '</table>'
    || '{{#help}}' || public.pm_p('{{../help}}') || '{{/help}}'
    || public.pm_sig('Jonathan Heavens'),
  text_body = E'Hi {{greeting_name}},\n\n{{lead}}\n\nNo reply yet: {{url_none}}\n\n{{going}}: {{url_going}}\n\nYes, still deciding: {{url_deciding}}\n\nI went somewhere else: {{url_elsewhere}}\n\n{{#help}}{{../help}}\n\n{{/help}}Kind regards,\nJonathan Heavens\nCo-founder, Nomadwise',
  test_model = public.enquiry_followup_words(array['Casa Lumen Coworking'], now() - interval '7 days', false)
    || jsonb_build_object('for_spaces', false, 'greeting_name', 'Sam', 'space_names', 'Casa Lumen Coworking',
         'cta_url', 'https://nomadmaps.io/found/?k=example', 'url_none', 'https://nomadmaps.io/found/?k=example&a=none',
         'url_going', 'https://nomadmaps.io/found/?k=example&a=going', 'url_deciding', 'https://nomadmaps.io/found/?k=example&a=deciding',
         'url_elsewhere', 'https://nomadmaps.io/found/?k=example&a=elsewhere'),
  updated_at = now()
where alias = 'enquiry-followup-nomad';
