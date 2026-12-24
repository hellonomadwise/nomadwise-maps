-- Migration 441: no contact with coliving homes for now (Jonathan,
-- 24 Dec 2026: "i do not want to make contact with any coliving spaces
-- right now"). Safe to run twice.
--   * The switch: sync_settings coliving_outreach {"paused": true}.
--   * Every coliving line never written to goes to Put aside, with
--     Bring back. Conversations already under way stay as they are.
--   * A home that goes live later goes straight to Put aside.
-- To start: coliving_outreach_pause(false) brings them all back.

insert into public.sync_settings (key, value)
values ('coliving_outreach', '{"paused": true}')
on conflict (key) do nothing;

create or replace function public.coliving_outreach_paused()
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce((select (value ->> 'paused')::boolean
                     from public.sync_settings where key = 'coliving_outreach'), false)
$$;

-- a line the switch covers: a home, the coworking page of the same
-- business, or another page of a group whose homes we list (Outsite)
create or replace function public.coliving_outreach_covers(p_venue uuid, p_kind text, p_email text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(p_kind = 'coliving', false)
      or exists (select 1 from public.venues v where v.id = p_venue and v.type = 'coliving')
      or exists (select 1 from public.coliving_homes h where h.work_venue_id = p_venue)
      or (split_part(coalesce(p_email, ''), '@', 2) <> ''
          and public.outreach_own_domain(split_part(p_email, '@', 2)) is not null
          and exists (select 1 from public.venues v
                       where v.type = 'coliving'
                         and public.outreach_own_domain(v.website)
                             = lower(split_part(p_email, '@', 2))))
$$;

create or replace function public.coliving_outreach_on_insert()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  begin
    if new.stage = 'new' and new.source in ('listing', 'prospect')
       and public.coliving_outreach_paused()
       and public.coliving_outreach_covers(new.venue_id, new.kind, new.email) then
      new.stage := 'not_now';
      new.aside_reason := 'coliving_wait';
      new.aside_at := now();
      new.aside_topic := new.topic;
    end if;
  exception when others then
    null;
  end;
  return new;
end $$;
drop trigger if exists coliving_outreach_on_insert on public.space_contacts;
create trigger coliving_outreach_on_insert before insert on public.space_contacts
  for each row execute function public.coliving_outreach_on_insert();

-- the switch, both ways: how many lines moved
create or replace function public.coliving_outreach_pause(p_on boolean)
returns integer language plpgsql security definer set search_path to 'public' as $$
declare n integer;
begin
  insert into public.sync_settings (key, value)
  values ('coliving_outreach', jsonb_build_object('paused', p_on))
  on conflict (key) do update set value = excluded.value;
  if p_on then
    update public.space_contacts c
       set stage = 'not_now', aside_reason = 'coliving_wait', aside_at = now(),
           aside_topic = c.topic
     where c.stage = 'new' and not c.is_test
       and c.last_out_at is null and c.last_in_at is null
       and public.coliving_outreach_covers(c.venue_id, c.kind, c.email);
  else
    update public.space_contacts c
       set stage = 'new', topic = c.aside_topic, aside_reason = null,
           aside_at = null, aside_topic = null
     where c.aside_reason = 'coliving_wait' and c.stage = 'not_now';
  end if;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.coliving_outreach_pause(boolean) from public, anon, authenticated;
revoke all on function public.coliving_outreach_covers(uuid, text, text) from public, anon, authenticated;
revoke all on function public.coliving_outreach_paused() from public, anon, authenticated;

do $$
begin
  if public.coliving_outreach_paused() then
    perform public.coliving_outreach_pause(true);
  end if;
end $$;
