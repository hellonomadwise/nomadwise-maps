-- Migration 443: a request for a room, looked after from start to end
-- (Jonathan, 24 Dec 2026: "we will pass it onto a coliving space, it
-- doesn't wait"; "a professional and premium 5 star service to the
-- coliving space, and communication along the way to both"). Safe to
-- run twice. For coliving homes only; cafes and coworking are as before.
--   1. The home gets every request at once, claimed or not, at the
--      address on its own website (coliving_homes.requests_to). A home
--      with no address waits for a founder, as before.
--   2. The email to the home names the room, the date and the stay, and
--      has no Premium in it. The guest's email says what happens next.
--   3. Three days later we ask the guest whether the home replied
--      (nomadmaps.io/heard). "Not yet" reminds the home, once, and
--      shows the guest other homes in the same place.
--   4. Two weeks after a reply we ask whether they booked.
-- Off switch: sync_settings coliving_requests {"on": false} (then a
-- request to an unclaimed home waits, and nobody is asked anything).

insert into public.sync_settings (key, value) values ('coliving_requests', '{"on": true}')
on conflict (key) do nothing;

create or replace function public.coliving_requests_on()
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce((select (value ->> 'on')::boolean from public.sync_settings where key = 'coliving_requests'), false)
$$;

alter table public.coliving_homes
  add column if not exists requests_to text,          -- from the home's own website, read on
  add column if not exists requests_checked_on date,
  add column if not exists partner jsonb;             -- {"since": date, "words": the agreement}

create table if not exists public.coliving_requests (
  enquiry_id       uuid primary key references public.enquiries(id),
  token            uuid not null unique default gen_random_uuid(),
  created_at       timestamptz not null default now(),
  checkin_sent_at  timestamptz,
  guest_answer     text check (guest_answer in ('replied', 'waiting', 'booked', 'elsewhere')),
  guest_answer_at  timestamptz,
  home_reminded_at timestamptz,
  second_sent_at   timestamptz,
  home_answer      text check (home_answer in ('booked', 'no', 'not_yet')),
  home_answer_at   timestamptz
);
alter table public.coliving_requests enable row level security;
revoke all on public.coliving_requests from anon, authenticated;

-- What was asked, out of the lines the page's form writes
create or replace function public.coliving_request_parts(p_message text)
returns jsonb language sql immutable set search_path to 'public' as $$
  with m as (select replace(coalesce(p_message, ''), E'\r', '') as t)
  select jsonb_build_object(
    'room',  nullif(btrim(substring(t from '(?:^|\n)Asking about: ([^\n]*)')), ''),
    'start', nullif(btrim(substring(t from '(?:^|\n)Starting: ([^\n]*)')), ''),
    'stay',  nullif(btrim(substring(t from '(?:^|\n)Staying: ([^\n]*)')), ''),
    'words', nullif(btrim(regexp_replace(regexp_replace(t,
               '(^|\n)(Asking about|Starting|Staying): [^\n]*', '', 'g'),
               '\s*\(Sent from the (room|price) list on the page\.\)\s*$', ''), E' \n'), ''))
  from m
$$;

create or replace function public.coliving_request_row()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if new.venue_id is not null and coalesce(new.is_test, false) is not true
     and exists (select 1 from public.venues v where v.id = new.venue_id and v.type = 'coliving') then
    insert into public.coliving_requests (enquiry_id) values (new.id) on conflict do nothing;
  end if;
  return new;
exception when others then
  return new;   -- never in the way of a request
end $$;
-- (fires before enquiry_after_insert, which sends the emails: by name)
create or replace trigger coliving_request_row
  after insert or update of venue_id on public.enquiries
  for each row execute function public.coliving_request_row();

-- ---- where a request goes ----
create or replace function public.enquiry_address(p_venue uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select case
           when lower(btrim(coalesce(v.listing_enquiry_email, ''))) ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'
             then lower(btrim(v.listing_enquiry_email))
           when lower(btrim(coalesce(v.listing_owner_email, ''))) ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'
             then lower(btrim(v.listing_owner_email))
           -- a coliving home: the address on its own website (migration 443)
           when v.type = 'coliving' and public.coliving_requests_on()
             then (select lower(btrim(h.requests_to)) from public.coliving_homes h
                    where h.venue_id = v.id and h.requests_to ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')
         end
    from public.venues v where v.id = p_venue
$$;

do $do$
declare d text; a text;
begin
  d := pg_get_functiondef('public.enquiry_route'::regproc);
  a := '  if not coalesce(public.listing_has_owner(p_venue), false)';
  if position('coliving_requests_on' in d) = 0 then
    if position(a in d) = 0 then raise exception 'enquiry_route has changed'; end if;
    execute replace(d, a,
      '  -- a coliving home gets every request at once (migration 443)' || E'\n'
      || '  if v.type = ''coliving'' and public.coliving_requests_on()' || E'\n'
      || '     and public.enquiry_address(p_venue) is not null then' || E'\n'
      || '    return ''free'';' || E'\n'
      || '  end if;' || E'\n' || a);
  end if;

  d := pg_get_functiondef('public.enquiry_after_insert'::regproc);
  a := '        ''Free enquiry '' || n || '' of '' || lim || '' sent to '' || coalesce(vname, ''a space''),';
  if position('Room request sent to' in d) = 0 then
    if position(a in d) = 0 then raise exception 'enquiry_after_insert has changed'; end if;
    execute replace(d, a,
      '        case when exists (select 1 from public.coliving_homes h where h.venue_id = new.venue_id)' || E'\n'
      || '             then ''Room request sent to '' || coalesce(vname, ''a home'')' || E'\n'
      || '             else ''Free enquiry '' || n || '' of '' || lim || '' sent to '' || coalesce(vname, ''a space'') end,');
  end if;

  -- asked about "a place to work": not for a room
  d := pg_get_functiondef('public.enquiry_followup_send'::regproc);
  a := '     where e.status = ''passed''' || E'\n';
  if position('''coliving''' in d) = 0 then
    if position(a in d) = 0 then raise exception 'enquiry_followup_send has changed'; end if;
    execute replace(d, a, a || '       and v.type is distinct from ''coliving''  -- (migration 443: coliving_checkins_run)' || E'\n');
  end if;
end $do$;

-- ---- the words ----
create or replace function public.coliving_first(p_name text)
returns text language sql immutable set search_path to 'public' as $$
  select nullif(nullif(split_part(btrim(coalesce(p_name, '')), ' ', 1), ''), 'Someone')
$$;

-- "North room, from 1 Mar 2027, for 1 to 3 months"
create or replace function public.coliving_request_lines(p_id uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select concat_ws(E'\n',
           'Room: ' || coalesce(nullif(x ->> 'room', 'Any room'), 'Any room'),
           'Move in: ' || (x ->> 'start'),
           'Length of stay: ' || (x ->> 'stay'),
           'Message: ' || (x ->> 'words'))
    from (select public.coliving_request_parts(e.message) as x from public.enquiries e where e.id = p_id) y
$$;

-- other homes in the same place, when there are some
create or replace function public.coliving_more(p_venue uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('name', p.name, 'url', 'https://www.nomadwise.io/coliving/' || p.slug, 'n', x.n)
    from public.coliving_homes h
    join public.coliving_places p on p.id = h.place_id and p.webflow_live_at is not null
    join lateral (select count(*) as n from public.coliving_homes o join public.venues v on v.id = o.venue_id
                   where o.place_id = h.place_id and o.venue_id <> h.venue_id
                     and v.website_status = 'released' and v.website_retired_at is null) x on x.n > 0
   where h.venue_id = p_venue
$$;

create or replace function public.coliving_home_email(p_id uuid, p_reminder boolean default false)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  e     public.enquiries%rowtype;
  v     public.venues%rowtype;
  x     jsonb;
  who   text;
  owned boolean;
  about text;
begin
  select * into e from public.enquiries where id = p_id;
  if e.id is null or e.venue_id is null then return null; end if;
  select * into v from public.venues where id = e.venue_id;
  x := public.coliving_request_parts(e.message);
  who := coalesce(public.coliving_first(e.name), 'A guest');
  owned := coalesce(btrim(v.listing_owner_email), '') <> '';

  about := case when owned then
      'About your requests' || E'\n'
      || 'All your requests are together in your Owner account, where you can also tell us if '
      || case when who = 'A guest' then 'they' else who end || ' booked.' || E'\n'
      || 'https://nomadmaps.io/?owner'
    else
      'About your page' || E'\n'
      || v.name || ' has a free page on Nomadwise. If you would like to, you can look after it yourself and keep '
      || 'your rooms, prices and photos up to date.' || E'\n'
      || 'https://nomadmaps.io/?claim=' || coalesce(v.webflow_slug, replace(v.name, ' ', '%20'))
    end;

  return jsonb_build_object(
    'subject', case when p_reminder
                    then 'Nomadwise: ' || who || ' is still hoping to hear from ' || v.name
                    else 'Nomadwise: ' || who || ' would like a room at ' || v.name
                         || coalesce(', from ' || (x ->> 'start'), '') end,
    'body',
      'Hi ' || v.name || ' team,' || E'\n\n'
      || case when p_reminder then
           who || ' asked about a room at ' || v.name || ' on ' || to_char(e.created_at at time zone 'utc', 'FMDD Mon')
           || ' and has not heard back yet. Could you send a short reply, even if the room is taken?'
         else
           'You have a new request for a room from a remote worker who found ' || v.name || ' on Nomadwise'
           || coalesce(': ' || public.owner_page_url(v.id), '.')
         end || E'\n\n'
      || public.coliving_request_lines(p_id) || E'\n\n'
      || 'Name: ' || e.name || E'\n' || 'Email: ' || e.email
      || coalesce(E'\n' || 'Phone: ' || nullif(btrim(coalesce(e.phone, '')), ''), '') || E'\n\n'
      || 'To reply, simply answer this email. Your reply goes directly to '
      || case when who = 'A guest' then 'them' else who end || '.' || E'\n\n'
      || case when p_reminder then '' else
           'If you can, please reply within a day or two, even if the room is taken. We check with every guest that they have heard back.' || E'\n\n' end
      || about || E'\n\n'
      || 'If you have a question for us, write to spaces@nomadwise.io.' || E'\n\n'
      || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise');
end $$;

create or replace function public.coliving_guest_email(p_id uuid, p_sent boolean)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  e    public.enquiries%rowtype;
  v    public.venues%rowtype;
  more jsonb;
begin
  select * into e from public.enquiries where id = p_id;
  if e.id is null or e.venue_id is null then return null; end if;
  select * into v from public.venues where id = e.venue_id;
  more := public.coliving_more(v.id);
  return jsonb_build_object(
    'to', lower(e.email),
    'subject', case when p_sent then 'Your request is with ' || v.name
                    else 'We have your request for ' || v.name end,
    'body',
      'Hi ' || coalesce(public.coliving_first(e.name), 'there') || ',' || E'\n\n'
      || case when p_sent then
           'Thank you for your request. We have sent it to ' || v.name || ', and their reply will come straight to your email address.'
         else
           'Thank you for your request. We are passing it on to ' || v.name || ', and we will email you as soon as it is with them. Their reply will come straight to your email address.'
         end || E'\n\n'
      || '**What you asked for**' || E'\n' || public.coliving_request_lines(p_id) || E'\n\n'
      || '**What happens next**' || E'\n'
      || '1. ' || v.name || ' tells you whether the room is free and answers your questions.' || E'\n'
      || '2. In a few days we ask you whether they replied. If not, we remind them for you.' || E'\n'
      || '3. If you like the room, you book it directly with ' || v.name || '. Please read their terms before you pay a deposit.' || E'\n\n'
      || case when more is not null then
           'If you would like to compare, here are other coliving homes in the same place: ' || (more ->> 'url') || E'\n\n' else '' end
      || 'Has something changed, or do you have a question? Simply reply to this email and I will help.' || E'\n\n'
      || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise');
end $$;

-- the shared emails hand over to these for a coliving home
do $do$
declare d text; a text;
begin
  d := pg_get_functiondef('public.enquiry_space_email'::regproc);
  a := '  select * into v from public.venues where id = e.venue_id;' || E'\n';
  if position('coliving_home_email' in d) = 0 then
    if position(a in d) = 0 then raise exception 'enquiry_space_email has changed'; end if;
    execute replace(d, a, a || '  if v.type = ''coliving'' then return public.coliving_home_email(p_id); end if;  -- (migration 443)' || E'\n');
  end if;

  d := pg_get_functiondef('public.enquiry_nomad_email'::regproc);
  a := '  if n = 1 then' || E'\n';
  if position('coliving_guest_email' in d) = 0 then
    if position(a in d) = 0 then raise exception 'enquiry_nomad_email has changed'; end if;
    execute replace(d, a,
      '  if n = 1 and exists (select 1 from public.enquiries x join public.venues v on v.id = x.venue_id' || E'\n'
      || '                        where x.id = any(p_ids) and v.type = ''coliving'') then' || E'\n'
      || '    return public.coliving_guest_email(p_ids[1], true);  -- (migration 443)' || E'\n'
      || '  end if;' || E'\n\n' || a);
  end if;

  d := pg_get_functiondef('public.enquiry_received_email'::regproc);
  a := '  select name into vname from public.venues where id = e.venue_id;' || E'\n';
  if position('coliving_guest_email' in d) = 0 then
    if position(a in d) = 0 then raise exception 'enquiry_received_email has changed'; end if;
    execute replace(d, a,
      '  if exists (select 1 from public.venues where id = e.venue_id and type = ''coliving'') then' || E'\n'
      || '    return public.coliving_guest_email(p_id, false);  -- (migration 443)' || E'\n'
      || '  end if;' || E'\n' || a);
  end if;

  -- bold words without their stars in the plain text
  d := pg_get_functiondef('public.send_enquiry_mail'::regproc);
  a := '    ''TextBody'', p_text,';
  if position('''TextBody'', regexp_replace(p_text' in d) = 0 then
    if position(a in d) = 0 then raise exception 'send_enquiry_mail has changed'; end if;
    execute replace(d, a, '    ''TextBody'', regexp_replace(p_text, ''\*\*([^*\n]{1,120})\*\*'', ''\1'', ''g''),');
  end if;

  -- "FOR SPACES" stays off an email to a guest
  d := pg_get_functiondef('public.owner_email_html'::regproc);
  a := '  select public.email_html(p_text, p_cta_label, p_cta_url,' || E'\n'
       || '                           coalesce(p_cta_url, '''') not like ''https://nomadmaps.io/?found=%'');';
  if position('/heard/' in d) = 0 then
    if position(a in d) = 0 then raise exception 'owner_email_html has changed'; end if;
    execute replace(d, a,
      '  select public.email_html(p_text, p_cta_label, p_cta_url,' || E'\n'
      || '                           coalesce(p_cta_url, '''') not like ''https://nomadmaps.io/?found=%''' || E'\n'
      || '                           and coalesce(p_cta_url, '''') not like ''https://nomadmaps.io/heard/%'');');
  end if;
end $do$;

-- ---- asking the guest ----
create or replace function public.coliving_checkins_run(p_dry boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  r    record;
  n1   int := 0;
  n2   int := 0;
  what text;
begin
  if not public.coliving_requests_on() then return jsonb_build_object('off', true); end if;
  -- 1. three days on: one email per guest, however many homes they asked
  for r in
    select lower(e.email) as em, min(e.name) as nm, array_agg(e.id order by e.created_at) as ids,
           array_agg(v.name order by e.created_at) as names,
           (array_agg(q.token order by e.created_at))[1] as tok
      from public.coliving_requests q
      join public.enquiries e on e.id = q.enquiry_id
      join public.venues v on v.id = e.venue_id and v.type = 'coliving'
     where e.status in ('sent', 'passed') and coalesce(e.is_test, false) is not true
       and coalesce(e.sent_at, e.passed_at) between now() - interval '14 days' and now() - interval '3 days'
       and q.checkin_sent_at is null and q.guest_answer is null
       and lower(e.email) not like '%@nomadwise.io'
     group by lower(e.email)
     limit 25
  loop
    what := case when array_length(r.names, 1) = 1 then r.names[1]
                 else 'the ' || array_length(r.names, 1) || ' homes you asked' end;
    n1 := n1 + 1;
    if p_dry then continue; end if;
    perform public.send_owner_email(
      r.em, 'Have you heard back from ' || what || '?',
      'Hi ' || coalesce(public.coliving_first(r.nm), 'there') || ',' || E'\n\n'
      || 'A few days ago you asked ' || case when array_length(r.names, 1) = 1 then r.names[1]
                                             else array_to_string(r.names[1:array_length(r.names, 1) - 1], ', ')
                                                  || ' and ' || r.names[array_length(r.names, 1)] end
      || ' about a room. Have they replied?' || E'\n\n'
      || 'If they have not, tell us and we will remind them for you.' || E'\n\n'
      || '[[button]]' || E'\n\n'
      || 'If your plans have changed, or you would like help finding a home, simply reply to this email.' || E'\n\n'
      || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise',
      'stay_checkin_nomad', r.tok::text, 'Tell us in one tap', 'https://nomadmaps.io/heard/?k=' || r.tok::text);
    update public.coliving_requests set checkin_sent_at = now() where enquiry_id = any(r.ids);
  end loop;

  -- 2. two weeks after "they replied": did you book?
  for r in
    select e.id, lower(e.email) as em, e.name as nm, v.name as home, q.token as tok
      from public.coliving_requests q
      join public.enquiries e on e.id = q.enquiry_id
      join public.venues v on v.id = e.venue_id
     where q.guest_answer = 'replied' and q.second_sent_at is null
       and q.guest_answer_at between now() - interval '40 days' and now() - interval '14 days'
       and q.home_answer is distinct from 'booked'
     order by e.created_at limit 25
  loop
    n2 := n2 + 1;
    if p_dry then continue; end if;
    perform public.send_owner_email(
      r.em, 'Did you find your room?',
      'Hi ' || coalesce(public.coliving_first(r.nm), 'there') || ',' || E'\n\n'
      || 'You told us that ' || r.home || ' replied to your request. Did you book a room with them?' || E'\n\n'
      || 'One tap is enough. It helps us show other remote workers the homes that look after their guests.' || E'\n\n'
      || '[[button]]' || E'\n\n'
      || 'Still looking? Reply to this email with what you need and I will help.' || E'\n\n'
      || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise',
      'stay_booked_nomad', r.tok::text, 'Tell us how it went', 'https://nomadmaps.io/heard/?k=' || r.tok::text);
    update public.coliving_requests set second_sent_at = now() where enquiry_id = r.id;
  end loop;
  return jsonb_build_object('checkins', n1, 'booked', n2);
end $$;
revoke all on function public.coliving_checkins_run(boolean) from public, anon, authenticated;

-- ---- the page behind the button: nomadmaps.io/heard ----
create or replace function public.coliving_heard(p_token uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  with me as (
    select lower(e.email) as em, e.name, e.venue_id
      from public.coliving_requests q join public.enquiries e on e.id = q.enquiry_id
     where q.token = p_token and q.created_at > now() - interval '120 days')
  select case when exists (select 1 from me) then jsonb_build_object(
    'first', (select public.coliving_first(name) from me),
    'homes', (select jsonb_agg(jsonb_build_object(
                 'id', e.id, 'name', v.name, 'url', public.owner_page_url(v.id), 'website', v.website,
                 'room', coalesce(public.coliving_request_parts(e.message) ->> 'room', 'Any room'),
                 'answer', q.guest_answer, 'reminded', q.home_reminded_at is not null)
                 order by e.created_at)
                from public.enquiries e
                join public.coliving_requests q on q.enquiry_id = e.id
                join public.venues v on v.id = e.venue_id
               where lower(e.email) = (select em from me) and e.status in ('sent', 'passed')
                 and e.created_at > now() - interval '60 days'),
    'more', (select public.coliving_more(venue_id) from me)) end
$$;

create or replace function public.coliving_heard_answer(p_token uuid, p_enquiry uuid, p_answer text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  e    public.enquiries%rowtype;
  q    public.coliving_requests%rowtype;
  home text;
  mail jsonb;
  done text := '';
begin
  if coalesce(p_answer, '') not in ('replied', 'waiting', 'booked', 'elsewhere') then raise exception 'Unknown answer.'; end if;
  -- the request must be this same guest's
  select x.* into e from public.enquiries x
   where x.id = p_enquiry and x.status in ('sent', 'passed')
     and lower(x.email) = (select lower(y.email) from public.coliving_requests t
                             join public.enquiries y on y.id = t.enquiry_id
                            where t.token = p_token and t.created_at > now() - interval '120 days');
  if e.id is null then raise exception 'This link is not valid any more.'; end if;
  select * into q from public.coliving_requests where enquiry_id = e.id for update;
  if q.guest_answer is not distinct from p_answer then return public.coliving_heard(p_token); end if;
  select name into home from public.venues where id = e.venue_id;

  update public.coliving_requests set guest_answer = p_answer, guest_answer_at = now() where enquiry_id = e.id;
  if p_answer in ('booked', 'elsewhere') then
    update public.enquiries set outcome = p_answer, outcome_at = now() where id = e.id;
  end if;

  if p_answer = 'waiting' and q.home_reminded_at is null then
    if coalesce(e.to_email, '') like '%@%' then
      begin
        mail := public.coliving_home_email(e.id, true);
        perform public.send_enquiry_mail(e.to_email, e.email, mail ->> 'subject', mail ->> 'body',
                                         'stay_reminder', e.id::text, e.venue_id);
        update public.coliving_requests set home_reminded_at = now() where enquiry_id = e.id;
        done := ' We have just reminded them by email.';
      exception when others then done := ' The reminder could not be sent: please write to them.';
      end;
    else
      done := ' It was passed on by message, so please remind them yourself.';
    end if;
  end if;

  perform public.notify_phone(
    case p_answer when 'booked' then 'A guest booked: ' when 'replied' then 'They replied: '
                  when 'waiting' then 'No reply yet: ' else 'Guest went elsewhere: ' end || coalesce(home, 'a home'),
    coalesce(public.coliving_first(e.name), 'The guest')
      || case p_answer when 'booked' then ' booked a room with ' || coalesce(home, 'them') || '.'
                       when 'replied' then ' has heard back from ' || coalesce(home, 'them') || '.'
                       when 'waiting' then ' has not heard from ' || coalesce(home, 'them') || '.' || done
                       else ' found another place or changed plans.' end,
    case when p_answer = 'booked' then 'tada' else 'bell' end);
  return public.coliving_heard(p_token);
end $$;
revoke all on function public.coliving_heard(uuid), public.coliving_heard_answer(uuid, uuid, text) from public;
grant execute on function public.coliving_heard(uuid), public.coliving_heard_answer(uuid, uuid, text) to anon, authenticated;

select cron.schedule('coliving-checkins', '21 9 * * *', 'select public.coliving_checkins_run()');
