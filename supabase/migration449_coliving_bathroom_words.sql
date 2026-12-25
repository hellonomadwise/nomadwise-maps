-- Migration 449: a room's bathroom is always written in full (25 Dec 2026).
-- 171 rooms said only "private" or "shared". Their pages read oddly, and the
-- Private Bathroom filter (which looks for "private bath") counted 121 rooms
-- with their own bathroom as having none.
create or replace function public.coliving_bath_words() returns trigger
language plpgsql set search_path = public as $$
begin
  new.bathroom := case lower(trim(new.bathroom))
    when 'private' then 'Private bathroom'
    when 'shared' then 'Shared bathroom'
    when '' then null
    else new.bathroom end;
  return new;
end $$;

revoke all on function public.coliving_bath_words() from public, anon, authenticated;

drop trigger if exists coliving_bath_words on public.coliving_rooms;
create trigger coliving_bath_words before insert or update of bathroom on public.coliving_rooms
  for each row execute function public.coliving_bath_words();

update public.coliving_rooms set bathroom = bathroom
 where lower(trim(bathroom)) in ('private', 'shared', '');
