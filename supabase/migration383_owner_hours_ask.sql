-- Migration 383: a page with no opening hours asks its owner for them
-- straight away (Jonathan, 3 Dec 2026, on Ellipsis in Chiang Mai: "If
-- there is a situation where there are no opening [hours], this is one
-- of the most important things, so we should build into the flow to ask
-- the owner straight away").
--
-- 1. page_parts: opening hours come first in the owner's "next thing to
--    add" (it was last), in their Owner account and the monthly email.
-- 2. When a page goes live with an owner, or an owner is added to a live
--    page, and the page has no hours (none of the owner's, none from
--    Google), a message from the team goes into the owner's chat asking
--    for them. The chat emails it to them a minute or two later unless
--    they read it first. Once per space (owner_hours_asks). Switched by
--    sync_settings 'owner_hours_ask' {"on": true}; it starts off until
--    Jonathan has read the wording.

create or replace function public.page_has_hours(v public.venues)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare x jsonb;
begin
  if exists (select 1 from jsonb_each_text(
               case when jsonb_typeof(v.opening_hours) = 'object'
                    then v.opening_hours else '{}'::jsonb end) h
              where btrim(h.value) <> '') then
    return true;
  end if;
  x := public.owner_page_extras(v);
  return exists (select 1 from jsonb_each_text(
                   case when jsonb_typeof(x -> 'google_hours') = 'object'
                        then x -> 'google_hours' else '{}'::jsonb end) h
                  where btrim(h.value) <> '');
end $$;

-- 1. Hours first in the next step.
do $$
declare def text;
begin
  def := pg_get_functiondef('public.page_parts(uuid)'::regprocedure);
  if def like '%array[''prices'', ''photos'', ''description'', ''wifi'', ''hours'']%' then
    def := replace(def,
      'array[''prices'', ''photos'', ''description'', ''wifi'', ''hours'']',
      'array[''hours'', ''prices'', ''photos'', ''description'', ''wifi'']');
    execute def;
  end if;
end $$;

-- 2. Ask the owner.
create table if not exists public.owner_hours_asks (
  venue_id uuid primary key references public.venues(id),
  asked_at timestamptz not null default now(),
  owner_email text
);
alter table public.owner_hours_asks enable row level security;

insert into public.sync_settings (key, value, updated_at)
values ('owner_hours_ask', '{"on": false}'::jsonb, now())
on conflict (key) do nothing;

create or replace function public.owner_hours_ask_text(v public.venues)
returns text language sql stable as $$
  select 'Hi ' || coalesce(nullif(split_part(btrim(coalesce(v.listing_owner_name, '')), ' ', 1), ''), 'there')
      || ', welcome to Nomadwise. Your page is live, but we could not find your opening '
      || 'hours anywhere, so the page does not show any yet. People check when a space '
      || 'is open before they come, so could you add them? Open Opening hours here in '
      || 'your Owner account, pick the times for each day and save. They go on your '
      || 'page within a few minutes.'
$$;

create or replace function public.owner_hours_ask()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce((select (value ->> 'on')::boolean from public.sync_settings
                where key = 'owner_hours_ask'), false) is not true then
    return new;
  end if;
  if new.website_status is distinct from 'released'
     or nullif(btrim(coalesce(new.listing_owner_email, '')), '') is null then
    return new;
  end if;
  -- Only at the moment it becomes true: the page goes live, or the
  -- owner arrives on a live page.
  if old.website_status is not distinct from 'released'
     and lower(btrim(coalesce(old.listing_owner_email, ''))) =
         lower(btrim(coalesce(new.listing_owner_email, ''))) then
    return new;
  end if;
  if public.page_has_hours(new) then return new; end if;
  if exists (select 1 from public.owner_hours_asks a where a.venue_id = new.id) then
    return new;
  end if;
  insert into public.owner_hours_asks (venue_id, owner_email)
  values (new.id, lower(btrim(new.listing_owner_email)));
  insert into public.space_chat_messages (venue_id, from_team, author, owner_email, body)
  values (new.id, true, 'Jonathan', lower(btrim(new.listing_owner_email)),
          public.owner_hours_ask_text(new));
  return new;
exception when others then
  return new;
end $$;

drop trigger if exists trg_owner_hours_ask on public.venues;
create trigger trg_owner_hours_ask
  after update of website_status, listing_owner_email on public.venues
  for each row execute function public.owner_hours_ask();
