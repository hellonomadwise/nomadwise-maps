-- Migration 444: the Owner account of a coliving home (Jonathan, 24 Dec
-- 2026: rooms and prices, dates, what is included; "lean owners towards
-- wanting to receive requests"; an agreed percentage, never a figure we
-- name: each home agrees its own). Safe to run twice.
--   * Prices, dates, sizes and the shortest stay go on the page at once.
--     Names, words, photos and new rooms wait for a founder
--     (coliving_changes, control centre > Coliving > Owners).
--   * A room its owner has set is left alone by the weekly re-reading of
--     prices (coliving_rooms.owner_set_at).
--   * Every request is shown in full, agreement or not. Greyed until
--     there is one: the partner badge and an offer on the page.

alter table public.coliving_rooms
  add column if not exists owner_set_at timestamptz,
  add column if not exists full_at timestamptz;        -- taken for now, still shown
alter table public.coliving_homes
  add column if not exists owner_set_on date,
  add column if not exists offer jsonb;                -- {"title", "text"}, partners only

create table if not exists public.coliving_changes (
  id          bigint generated always as identity primary key,
  venue_id    uuid not null references public.venues(id),
  part        text not null,
  room_id     uuid,
  was         jsonb,
  want        jsonb not null,
  status      text not null default 'waiting' check (status in ('waiting', 'live', 'returned', 'replaced')),
  note        text,
  owner_email text,
  created_at  timestamptz not null default now(),
  decided_at  timestamptz
);
create index if not exists coliving_changes_waiting on public.coliving_changes (venue_id) where status = 'waiting';
alter table public.coliving_changes enable row level security;
revoke all on public.coliving_changes from anon, authenticated;

-- The owner of this home, or a founder looking at it
create or replace function public.owner_home_who(p_venue uuid)
returns text language plpgsql stable security definer set search_path to 'public' as $$
declare em text := public.owner_email();
begin
  if exists (select 1 from public.venues v where v.id = p_venue and v.type = 'coliving'
               and em is not null and lower(btrim(v.listing_owner_email)) = em) then return em; end if;
  if coalesce(public.is_admin(), false)
     and exists (select 1 from public.venues v where v.id = p_venue and v.type = 'coliving') then return 'founder'; end if;
  raise exception 'This home is not on your account.';
end $$;

create or replace function public.owner_home(p_venue uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare who text := public.owner_home_who(p_venue);
begin
  return (select jsonb_build_object(
    'home', jsonb_build_object(
      'name', v.name, 'city', v.city, 'area', h.area, 'url', public.owner_page_url(v.id), 'website', v.website,
      'address', h.address, 'bedrooms', h.bedrooms, 'about', h.about,
      'included', coalesce(h.included, '[]'::jsonb), 'shared', coalesce(h.shared, '[]'::jsonb),
      'min_stay', h.min_stay_days, 'stay_note', h.stay_note, 'price_note', h.price_note,
      'photos', case when jsonb_typeof(to_jsonb(v.website_photos)) = 'array' then to_jsonb(v.website_photos) else '[]'::jsonb end,
      'requests_to', public.enquiry_address(v.id), 'offer', h.offer,
      'partner', h.partner is not null, 'partner_since', h.partner ->> 'since', 'partner_words', h.partner ->> 'words',
      'currency', (select r.currency from public.coliving_rooms r where r.venue_id = v.id and r.currency is not null
                    group by r.currency order by count(*) desc limit 1)),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'name', r.name, 'price', r.price, 'per', r.per, 'currency', r.currency, 'size', r.size_m2,
        'bathroom', r.bathroom, 'free_from', r.free_from, 'full', r.full_at is not null,
        'photos', coalesce(r.photos, '[]'::jsonb)) order by r.price nulls last, r.ref)
      from public.coliving_rooms r where r.venue_id = v.id and r.status = 'live'), '[]'::jsonb),
    'waiting', coalesce((select jsonb_agg(jsonb_build_object('part', c.part, 'room', c.room_id, 'want', c.want) order by c.id)
      from public.coliving_changes c where c.venue_id = v.id and c.status = 'waiting'), '[]'::jsonb),
    'returned', coalesce((select jsonb_agg(jsonb_build_object('part', c.part, 'room', c.room_id, 'note', c.note) order by c.id)
      from public.coliving_changes c where c.venue_id = v.id and c.status = 'returned' and c.decided_at > now() - interval '30 days'
       and not exists (select 1 from public.coliving_changes n where n.venue_id = c.venue_id and n.part = c.part
                         and n.room_id is not distinct from c.room_id and n.id > c.id)), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'name', e.name, 'email', e.email, 'phone', e.phone, 'sent', coalesce(e.sent_at, e.passed_at),
        'answer', q.home_answer) || public.coliving_request_parts(e.message) order by e.created_at desc)
      from public.enquiries e join public.coliving_requests q on q.enquiry_id = e.id
     where e.venue_id = v.id and e.status in ('sent', 'passed')), '[]'::jsonb))
    from public.venues v join public.coliving_homes h on h.venue_id = v.id where v.id = p_venue);
end $$;

-- words an owner writes: length, no code, no dashes that read as ours
create or replace function public.owner_home_words(p text, p_max int)
returns text language plpgsql immutable set search_path to 'public' as $$
declare t text := btrim(regexp_replace(coalesce(p, ''), '[ \t]+', ' ', 'g'), E' \n\r\t');
begin
  if char_length(t) > p_max then raise exception 'Please keep this under % characters.', p_max; end if;
  if t ~ '[<>]' then raise exception 'Please leave out the signs < and >.'; end if;
  return nullif(t, '');
end $$;

create or replace function public.owner_home_list(p jsonb)
returns jsonb language plpgsql immutable set search_path to 'public' as $$
declare out jsonb;
begin
  if jsonb_typeof(p) <> 'array' then raise exception 'That is not a list.'; end if;
  select coalesce(jsonb_agg(w), '[]'::jsonb) into out
    from (select public.owner_home_words(x, 60) as w from jsonb_array_elements_text(p) x limit 20) y where w is not null;
  return out;
end $$;

create or replace function public.owner_home_pics(p jsonb, p_have jsonb, p_max int)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare u text;
begin
  if jsonb_typeof(p) <> 'array' then raise exception 'That is not a list of photos.'; end if;
  if jsonb_array_length(p) > p_max then raise exception '% photos at most.', p_max; end if;
  -- only what is there already, or what was uploaded in the Owner account
  for u in select jsonb_array_elements_text(p) loop
    if not coalesce(p_have, '[]'::jsonb) ? u
       and u !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/owner-photos/[A-Za-z0-9/_.-]+$' then
      raise exception 'Please add photos with the Add photos button.';
    end if;
  end loop;
  return p;
end $$;

create or replace function public.owner_home_save(p_venue uuid, p_part text, p jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  who   text := public.owner_home_who(p_venue);
  v     public.venues%rowtype;
  h     public.coliving_homes%rowtype;
  r     public.coliving_rooms%rowtype;
  want  jsonb;
  was   jsonb;
  rid   uuid;
  n     numeric;
  d     date;
  live  text;
  t     text;
begin
  if who = 'founder' then raise exception 'This is a look at the owner''s account: nothing is saved here.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('owner_home:' || p_venue::text, 0));
  select * into v from public.venues where id = p_venue;
  select * into h from public.coliving_homes where venue_id = p_venue;

  if p_part = 'about' then
    want := to_jsonb(public.owner_home_words(p ->> 'text', 1200)); was := to_jsonb(h.about);
    if want is null then raise exception 'Please write a few words about your home.'; end if;
  elsif p_part = 'costs' then
    want := coalesce(to_jsonb(public.owner_home_words(p ->> 'text', 500)), to_jsonb(''::text)); was := to_jsonb(coalesce(h.price_note, ''));
  elsif p_part in ('included', 'shared') then
    want := public.owner_home_list(p -> 'list'); was := case p_part when 'included' then h.included else h.shared end;
  elsif p_part = 'photos' then
    want := public.owner_home_pics(p -> 'photos', to_jsonb(v.website_photos), 10); was := to_jsonb(v.website_photos);
    if jsonb_array_length(want) < 5 then raise exception 'Please keep at least 5 photos: your page shows five.'; end if;
  elsif p_part = 'website' then
    t := public.owner_home_words(p ->> 'text', 200);
    if t is null or t !~* '^(https?://)?[a-z0-9.-]+\.[a-z]{2,}(/\S*)?$' then raise exception 'That does not look like a website address.'; end if;
    if t !~* '^https?://' then t := 'https://' || t; end if;
    want := to_jsonb(t); was := to_jsonb(v.website);
  elsif p_part = 'offer' then
    if h.partner is null then raise exception 'Offers open once we work together. Talk to us first.'; end if;
    want := jsonb_build_object('title', public.owner_home_words(p ->> 'title', 60), 'text', public.owner_home_words(p ->> 'text', 240));
    if want ->> 'title' is null then want := 'null'::jsonb; end if;
    was := h.offer;
  elsif p_part = 'requests_to' then
    t := lower(btrim(coalesce(p ->> 'text', '')));
    if t !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'That does not look like an email address.'; end if;
    update public.venues set listing_enquiry_email = t where id = p_venue;
    live := 'where requests go';
  elsif p_part = 'stay' then
    n := nullif(p ->> 'min_stay', '')::numeric;
    if n is not null and (n < 1 or n > 365 or n <> trunc(n)) then raise exception 'Please give a number of nights from 1 to 365.'; end if;
    update public.coliving_homes set min_stay_days = n::int, owner_set_on = current_date, updated_at = now() where venue_id = p_venue;
    live := 'the shortest stay';
    t := coalesce(public.owner_home_words(p ->> 'note', 300), '');
    if t is distinct from coalesce(h.stay_note, '') then want := to_jsonb(t); was := to_jsonb(h.stay_note); end if;
  elsif p_part = 'room_off' then
    if (select count(*) from public.coliving_rooms where venue_id = p_venue and status = 'live') < 2 then
      raise exception 'This is the only room on your page. Mark it as full instead, or write to us.';
    end if;
    update public.coliving_rooms set status = 'removed', owner_set_at = now()
     where id = (p ->> 'id')::uuid and venue_id = p_venue and status = 'live' returning * into r;
    if r.id is null then raise exception 'That room is not on your page.'; end if;
    live := 'a room taken off (' || r.name || ')';
  elsif p_part = 'room' then
    rid := nullif(p ->> 'id', '')::uuid;
    if rid is not null then
      select * into r from public.coliving_rooms where id = rid and venue_id = p_venue and status = 'live';
      if r.id is null then raise exception 'That room is not on your page.'; end if;
    end if;
    n := nullif(p ->> 'price', '')::numeric;
    if n is not null and (n <= 0 or n > 1000000000) then raise exception 'Please check the price.'; end if;
    if coalesce(p ->> 'per', '') not in ('month', '4 weeks', 'week', 'night') then raise exception 'Please say what the price is for.'; end if;
    if nullif(p ->> 'size', '')::numeric not between 3 and 300 then raise exception 'Please check the size of the room.'; end if;
    d := case p ->> 'free' when 'now' then current_date when 'date' then nullif(p ->> 'free_from', '')::date end;
    if p ->> 'free' = 'date' and (d is null or d > current_date + 730) then raise exception 'Please pick the date the room is free.'; end if;
    t := public.owner_home_words(p ->> 'name', 80);
    if t is null then raise exception 'Please give the room a name.'; end if;
    want := jsonb_build_object('name', t, 'photos', public.owner_home_pics(coalesce(p -> 'photos', '[]'::jsonb), r.photos, 8));
    if rid is null then
      if (select count(*) from public.coliving_changes where venue_id = p_venue and part = 'room' and room_id is null and status = 'waiting') >= 30 then
        raise exception 'We are still reading your other new rooms. Please add more once those are on.';
      end if;
      want := want || jsonb_build_object('price', n, 'per', p ->> 'per', 'size', nullif(p ->> 'size', '')::numeric,
        'bathroom', case when p ->> 'bathroom' = 'private' then 'Private bathroom' else 'Shared bathroom' end,
        'free_from', d, 'full', p ->> 'free' = 'full');
    else
      -- a price ten times away from the old one is read first: a slip
      if n is not null and r.price is not null and (n > r.price * 10 or n < r.price / 10) and p ->> 'per' = r.per then
        raise exception 'That price is very different from the one before. Please check it, or write to us.';
      end if;
      update public.coliving_rooms
         set price = n, per = p ->> 'per', size_m2 = nullif(p ->> 'size', '')::numeric,
             bathroom = case when coalesce(p ->> 'bathroom', '') not in ('private', 'shared') then bathroom
                             when p ->> 'bathroom' = 'private' then case when bathroom ~* 'private|own|en.?suite' and bathroom !~* 'shared' then bathroom else 'Private bathroom' end
                             else case when bathroom ~* 'shared' then bathroom else 'Shared bathroom' end end,
             free_from = case when p ->> 'free' = 'now' and free_from <= current_date then free_from else d end,
             full_at = case when p ->> 'free' = 'full' then coalesce(full_at, now()) end,
             owner_set_at = now(), checked_at = now()
       where id = rid;
      update public.coliving_homes set owner_set_on = current_date, updated_at = now() where venue_id = p_venue;
      live := 'a price or date (' || r.name || ')';
      was := jsonb_build_object('name', r.name, 'photos', coalesce(r.photos, '[]'::jsonb));
    end if;
  else
    raise exception 'Unknown part.';
  end if;

  -- what a founder reads first
  if want is not null and want is distinct from was then
    update public.coliving_changes set status = 'replaced', decided_at = now()
     where venue_id = p_venue and part = p_part and status = 'waiting' and room_id is not distinct from rid
       and not (p_part = 'room' and rid is null);
    insert into public.coliving_changes (venue_id, part, room_id, was, want, owner_email)
    values (p_venue, p_part, rid, was, want, who);
  end if;
  if live is not null then perform public.enquiry_nudge(); end if;   -- the page's own copy follows within minutes
  if live is not null or (want is not null and want is distinct from was) then perform public.notify_phone(
    case when want is not null and want is distinct from was then 'Owner changes to review' else 'Went on the page by itself' end,
    v.name || ': ' || concat_ws('; ', live,
      case when want is not null and want is distinct from was then
        case p_part when 'room' then case when rid is null then 'a new room' else 'a room''s name or photos' end
                    when 'costs' then 'extra costs' when 'stay' then 'the note about stays' when 'about' then 'the description' when 'shared' then 'shared spaces'
                    when 'included' then 'what is included' else p_part end
        || ' to read (Coliving, Owners & requests)' end) || '.', 'pencil');
  end if;
  return public.owner_home(p_venue);
end $$;

create or replace function public.owner_home_answer(p_enquiry uuid, p_answer text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare e public.enquiries%rowtype; who text; v public.venues%rowtype; deal boolean;
begin
  if coalesce(p_answer, '') not in ('booked', 'no', 'not_yet') then raise exception 'Unknown answer.'; end if;
  select * into e from public.enquiries where id = p_enquiry;
  if e.id is null then raise exception 'Request not found.'; end if;
  who := public.owner_home_who(e.venue_id);
  if who = 'founder' then raise exception 'This is a look at the owner''s account: nothing is saved here.'; end if;
  select * into v from public.venues where id = e.venue_id;
  select partner is not null into deal from public.coliving_homes where venue_id = v.id;
  update public.coliving_requests set home_answer = p_answer, home_answer_at = now()
   where enquiry_id = e.id and home_answer is distinct from p_answer;
  if found and p_answer = 'booked' then
    update public.enquiries set outcome = 'booked', outcome_at = now() where id = e.id;
    perform public.notify_phone('A home says a guest booked: ' || v.name,
      coalesce(public.coliving_first(e.name), 'The guest') || ' booked'
      || case when deal then '. It counts under your agreement.' else '. There is no agreement with them yet: a good moment to talk.' end, 'tada');
  end if;
  return public.owner_home(e.venue_id);
end $$;

-- "Talk to us": lands in Inbox & support, so the answer stays with it
create or replace function public.owner_home_talk(p_venue uuid, p_how text, p_name text, p_contact text, p_message text)
returns void language plpgsql security definer set search_path to 'public' as $$
declare who text := public.owner_home_who(p_venue); v public.venues%rowtype; n int;
begin
  if who = 'founder' then raise exception 'This is a look at the owner''s account: nothing is sent.'; end if;
  if coalesce(p_how, '') not in ('Email', 'WhatsApp', 'A call') then raise exception 'Please choose how we should get in touch.'; end if;
  if public.owner_home_words(p_contact, 120) is null then
    raise exception '%', case when p_how = 'Email' then 'Please add your email address.' else 'Please add your phone number.' end;
  end if;
  select * into v from public.venues where id = p_venue;
  select count(*) into n from public.coliving_requests q join public.enquiries e on e.id = q.enquiry_id
   where e.venue_id = p_venue and e.status in ('sent', 'passed');
  perform public.owner_chat_send(p_venue,
    'I would like to talk about working together.' || E'\n\n'
    || 'Get in touch by: ' || case p_how when 'A call' then 'a call' else p_how end || E'\n' || 'Contact: ' || btrim(p_contact)
    || coalesce(E'\n' || 'Name: ' || public.owner_home_words(p_name, 80), '')
    || coalesce(E'\n\n' || public.owner_home_words(p_message, 1500), ''));
  perform public.notify_phone('Wants to work with us: ' || v.name,
    'By ' || case p_how when 'A call' then 'a call' else p_how end || ', ' || btrim(p_contact) || '. ' || n || ' request' || case when n = 1 then '' else 's' end || ' sent to them so far.', 'handshake');
end $$;

-- ---- the founders' side ----
create or replace function public.admin_coliving_owners()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'admin only'; end if;
  return jsonb_build_object(
    'changes', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'part', c.part, 'home', v.name, 'slug', v.webflow_slug,
        'room', (select r.name from public.coliving_rooms r where r.id = c.room_id), 'new_room', c.part = 'room' and c.room_id is null,
        'was', c.was, 'want', c.want, 'by', c.owner_email, 'at', c.created_at) order by c.id)
      from public.coliving_changes c join public.venues v on v.id = c.venue_id where c.status = 'waiting'), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(x.j order by x.at desc) from (
      select e.created_at as at, jsonb_build_object('id', e.id, 'home', v.name, 'slug', v.webflow_slug, 'name', e.name, 'email', e.email,
        'at', e.created_at, 'status', e.status, 'to', coalesce(e.to_email, e.passed_to), 'guest', q.guest_answer, 'home_says', q.home_answer,
        'asked', q.checkin_sent_at, 'reminded', q.home_reminded_at, 'partner', h.partner is not null)
        || public.coliving_request_parts(e.message) as j
      from public.coliving_requests q join public.enquiries e on e.id = q.enquiry_id
      join public.venues v on v.id = e.venue_id join public.coliving_homes h on h.venue_id = v.id
      order by e.created_at desc limit 100) x), '[]'::jsonb),
    'homes', (select jsonb_build_object('live', count(*), 'claimed', count(*) filter (where coalesce(btrim(v.listing_owner_email), '') <> ''),
        'partners', count(*) filter (where h.partner is not null),
        'no_address', coalesce(jsonb_agg(v.name order by v.name) filter (where public.enquiry_address(v.id) is null), '[]'::jsonb))
      from public.venues v join public.coliving_homes h on h.venue_id = v.id
      where v.website_status = 'released' and v.website_retired_at is null));
end $$;

create or replace function public.admin_coliving_change(p_id bigint, p_ok boolean, p_note text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  c    public.coliving_changes%rowtype;
  v    public.venues%rowtype;
  hi   text;
  what text;
begin
  if not coalesce(public.is_admin(), false) then raise exception 'admin only'; end if;
  select * into c from public.coliving_changes where id = p_id for update;
  if c.id is null or c.status <> 'waiting' then raise exception 'This change has already been dealt with.'; end if;
  if not p_ok and nullif(btrim(coalesce(p_note, '')), '') is null then raise exception 'Please say why, so the owner knows what to change.'; end if;
  select * into v from public.venues where id = c.venue_id;
  if p_ok then
    if c.part = 'room' and c.room_id is null then
      insert into public.coliving_rooms (venue_id, ref, name, price, per, currency, size_m2, bathroom, free_from, full_at, photos, status, source_url, checked_at, owner_set_at)
      values (c.venue_id, 'owner-' || c.id, c.want ->> 'name', (c.want ->> 'price')::numeric, c.want ->> 'per',
        coalesce((select r.currency from public.coliving_rooms r where r.venue_id = c.venue_id and r.currency is not null
                   group by r.currency order by count(*) desc limit 1), 'EUR'),
        (c.want ->> 'size')::numeric, c.want ->> 'bathroom', (c.want ->> 'free_from')::date,
        case when (c.want ->> 'full')::boolean then now() end, c.want -> 'photos', 'live', v.website, now(), now());
    elsif c.part = 'room' then
      update public.coliving_rooms set name = c.want ->> 'name', photos = c.want -> 'photos', owner_set_at = now() where id = c.room_id;
    elsif c.part = 'photos' then
      update public.venues set website_photos = c.want where id = c.venue_id;
    elsif c.part = 'website' then
      update public.venues set website = c.want #>> '{}' where id = c.venue_id;
    end if;
    update public.coliving_homes set
        about      = case when c.part = 'about' then c.want #>> '{}' else about end,
        price_note = case when c.part = 'costs' then nullif(c.want #>> '{}', '') else price_note end,
        stay_note  = case when c.part = 'stay' then nullif(c.want #>> '{}', '') else stay_note end,
        included   = case when c.part = 'included' then c.want else included end,
        shared     = case when c.part = 'shared' then c.want else shared end,
        offer      = case when c.part = 'offer' then nullif(c.want, 'null'::jsonb) else offer end,
        updated_at = now(), owner_set_on = current_date
     where venue_id = c.venue_id;
    perform public.enquiry_nudge();
  end if;
  update public.coliving_changes set status = case when p_ok then 'live' else 'returned' end,
         note = nullif(btrim(coalesce(p_note, '')), ''), decided_at = now() where id = p_id;

  hi := 'Hi ' || coalesce(nullif(split_part(btrim(coalesce(v.listing_owner_name, '')), ' ', 1), ''), 'there') || ',' || E'\n\n';
  what := case c.part when 'room' then 'your room' when 'about' then 'your description' when 'costs' then 'the extra costs'
            when 'photos' then 'your photos' when 'website' then 'your website address' when 'offer' then 'your offer'
            when 'stay' then 'your note about stays' else 'your page' end;
  -- one "it is on" email in three hours, however many changes; a change
  -- sent back always writes (as migration 403)
  if coalesce(v.listing_owner_email, '') like '%@%' then
    if not p_ok then
      perform public.send_owner_email(v.listing_owner_email, 'A small thing about ' || v.name,
        hi || 'Thank you for updating ' || what || '. Before it goes on your page, could you look at this?' || E'\n\n'
        || btrim(p_note) || E'\n\n' || 'You can change it in your Owner account, or simply reply to this email.' || E'\n\n'
        || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise',
        'changes_back', c.venue_id::text, 'Open my Owner account', 'https://nomadmaps.io/owner');
    elsif not exists (select 1 from public.owner_emails o where o.venue_id = c.venue_id and o.kind = 'changes_live'
                        and o.created_at > now() - interval '3 hours') then
      perform public.send_owner_email(v.listing_owner_email, 'Your changes are on your page',
        hi || 'Your changes to ' || v.name || ' are on your page. Thank you for keeping it up to date: guests see what is true today.' || E'\n\n'
        || 'Kind regards,' || E'\n' || 'Jonathan Heavens' || E'\n' || 'Co-founder, Nomadwise',
        'changes_live', c.venue_id::text, 'See my page', coalesce(public.owner_page_url(c.venue_id), 'https://nomadmaps.io/owner'));
    end if;
  end if;
  return public.admin_coliving_owners();
end $$;

-- An agreement, in the words both sides agreed. No words: none.
create or replace function public.admin_coliving_partner(p_venue uuid, p_words text, p_since date default current_date)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'admin only'; end if;
  update public.coliving_homes
     set partner = case when nullif(btrim(coalesce(p_words, '')), '') is not null
                        then jsonb_build_object('since', p_since, 'words', btrim(p_words)) end
   where venue_id = p_venue;
end $$;

do $do$
declare f text;
begin
  foreach f in array array['owner_home_who(uuid)', 'owner_home(uuid)', 'owner_home_save(uuid, text, jsonb)', 'owner_home_answer(uuid, text)',
      'owner_home_talk(uuid, text, text, text, text)', 'admin_coliving_owners()', 'admin_coliving_change(bigint, boolean, text)',
      'admin_coliving_partner(uuid, text, date)', 'owner_home_pics(jsonb, jsonb, int)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $do$;

-- ---- the page ----
do $do$
declare d text; a text;
begin
  d := pg_get_functiondef('public.coliving_page'::regproc);
  if position('''full''' in d) = 0 then
    a := '      ''source'', h.source_name, ''checked_on'', h.checked_on,';
    if position(a in d) = 0 then raise exception 'coliving_page has changed (source)'; end if;
    d := replace(d, a,
      '      ''source'', case when h.owner_set_on >= h.checked_on then ''the home itself'' else h.source_name end,' || E'\n'
      || '      ''checked_on'', greatest(h.checked_on, h.owner_set_on),' || E'\n'
      || '      ''partner'', h.partner is not null, ''offer'', case when h.partner is not null then h.offer end,');
    a := '''free_from'', r.free_from, ''photos'', r.photos)';
    if position(a in d) = 0 then raise exception 'coliving_page has changed (rooms)'; end if;
    d := replace(d, a, '''free_from'', r.free_from, ''full'', r.full_at is not null, ''photos'', r.photos)');
    a := 'order by r.free_from nulls last, r.price, r.ref)';
    if position(a in d) = 0 then raise exception 'coliving_page has changed (order)'; end if;
    d := replace(d, a, 'order by r.full_at is not null, r.free_from nulls last, r.price, r.ref)');
    execute d;
  end if;

  -- what is next for the page: a home has no hours and no passes
  d := pg_get_functiondef('public.page_parts'::regproc);
  a := '  x := public.owner_page_extras(v);' || E'\n';
  if position('coliving_homes' in d) = 0 then
    if position(a in d) = 0 then raise exception 'page_parts has changed'; end if;
    execute replace(d, a,
      '  if v.type = ''coliving'' then  -- (migration 444)' || E'\n'
      || '    select jsonb_build_array(' || E'\n'
      || '        jsonb_build_object(''key'', ''prices'', ''done'', exists (select 1 from public.coliving_rooms r where r.venue_id = v.id and r.status = ''live'' and r.price is not null)),' || E'\n'
      || '        jsonb_build_object(''key'', ''photos'', ''count'', coalesce(jsonb_array_length(to_jsonb(v.website_photos)), 0), ''done'', coalesce(jsonb_array_length(to_jsonb(v.website_photos)), 0) >= 5),' || E'\n'
      || '        jsonb_build_object(''key'', ''description'', ''done'', coalesce(btrim(h.about), '''') <> ''''))' || E'\n'
      || '      into parts from public.coliving_homes h where h.venue_id = v.id;' || E'\n'
      || '    return jsonb_build_object(''parts'', parts,' || E'\n'
      || '      ''done'', (select count(*) from jsonb_array_elements(parts) p where (p ->> ''done'')::boolean),' || E'\n'
      || '      ''total'', jsonb_array_length(parts),' || E'\n'
      || '      ''next'', (select p ->> ''key'' from jsonb_array_elements(parts) with ordinality as o(p, i) where not (p ->> ''done'')::boolean order by i limit 1));' || E'\n'
      || '  end if;' || E'\n' || a);
  end if;

  -- nor the monthly numbers, until they have a home's words
  d := pg_get_functiondef('public.owner_monthly_send'::regproc);
  a := '       and (p_venue is null or v.id = p_venue)' || E'\n';
  if position('''coliving''' in d) = 0 then
    if position(a in d) = 0 then raise exception 'owner_monthly_send has changed'; end if;
    execute replace(d, a, a || '       and v.type is distinct from ''coliving''  -- (migration 444)' || E'\n');
  end if;

  -- the tips speak of Wi-Fi tests and passes: not to a home
  d := pg_get_functiondef('public.owner_tips_due'::regproc);
  a := '     where coalesce(btrim(v.listing_owner_email), '''') <> ''''' || E'\n';
  if position('''coliving''' in d) = 0 then
    if position(a in d) = 0 then raise exception 'owner_tips_due has changed'; end if;
    execute replace(d, a, a || '       and v.type is distinct from ''coliving''  -- (migration 444)' || E'\n');
  end if;
end $do$;

-- ---- the emails after a claim, for a home (Jonathan's OK, 24 Dec) ----
create or replace function public.coliving_owner_words(p text)
returns text language sql immutable set search_path to 'public' as $$
  select replace(replace(replace(replace(replace(replace(replace(p,
    'update your contact details and add your own photos, description, prices and opening hours', 'keep your rooms, prices and dates up to date, and add your own photos and description'),
    'We read each change before it goes on the page.', 'Prices and dates go on your page straight away; we read new photos and words first.'),
    'update your opening hours and contact details, and add your own photos, description and prices', 'keep your rooms, prices and dates up to date, and add your own photos and description'),
    'keep your hours, prices and contact details up to date', 'keep your rooms, prices and dates up to date'),
    'Photos, your own description, prices and opening hours all go on after a quick read from us.', 'Prices and dates go on straight away; photos and your own description go on after a quick read from us.'),
    'opening hours', 'rooms'),
    'your coliving space', 'your coliving home')
$$;
do $do$
declare d text; a text;
begin
  d := pg_get_functiondef('public.send_owner_email'::regproc);
  a := '  -- A link in words, [Owner account](https://...), reads as' || E'\n';
  if position('coliving_owner_words' in d) = 0 then
    if position(a in d) = 0 then raise exception 'send_owner_email has changed'; end if;
    execute replace(d, a,
      '  -- a coliving home: rooms, not opening hours (migration 444)' || E'\n'
      || '  if exists (select 1 from public.venues x where x.id = vid and x.type = ''coliving'')' || E'\n'
      || '     and p_kind in (''claim_received'', ''approved_free'', ''approved_free_more'', ''signin_reminder_1'', ''signin_reminder_2'', ''finish_claim'', ''page_live'') then' || E'\n'
      || '    pmt.alias := null;' || E'\n'
      || '    p_text := public.coliving_owner_words(p_text);' || E'\n'
      || '    plain := p_text;' || E'\n'
      || '  end if;' || E'\n\n' || a);
  end if;
end $do$;
