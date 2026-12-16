-- Migration 409: brands that asked never to be listed.
--
-- Attendant Coffee Roasters asked in the site chat (16 Dec 2026) to be
-- taken off Nomadwise, "all locations". Their three pages came down and
-- those three Google places were dismissed, but four more branches
-- (Leather Lane, Victoria, Mayfair and another Fitzrovia entry) were
-- already among the candidates, and the nightly search could find new
-- ones. Jonathan: prevent any of this brand getting added.
--
--   * brand_blocks: one row per brand, matched on the start of a place's
--     name (lower case, punctuation as spaces): 'attendant coffee'
--     matches "Attendant Coffee Roasters - Victoria" and
--     "Attendant Coffee Roasters | Fitzrovia".
--   * brand_blocked(name): the brand a name falls under, or null.
--   * Candidates: every place of a blocked brand is dismissed with the
--     reason "owner asked to be removed", now and whenever the nightly
--     search finds one, so it never reaches the Candidates list or the
--     Claude check.
--   * Spaces: a new space of a blocked brand cannot be made, from any
--     route (Candidates, sign-ups, adding by hand), and says why.
--
-- To lift a block, delete its row.

create table if not exists public.brand_blocks (
  pattern    text primary key,
  label      text not null,
  reason     text not null default 'owner asked to be removed',
  note       text,
  created_at timestamptz not null default now()
);
alter table public.brand_blocks enable row level security;

create or replace function public.brand_key(p_name text)
returns text
language sql
immutable
as $$
  select btrim(regexp_replace(lower(coalesce(p_name, '')), '[^[:alnum:]]+', ' ', 'g'))
$$;

create or replace function public.brand_blocked(p_name text)
returns public.brand_blocks
language sql
stable
security definer
set search_path = public
as $$
  select b.* from public.brand_blocks b
   where public.brand_key(p_name) = b.pattern
      or public.brand_key(p_name) like b.pattern || ' %'
   limit 1
$$;
revoke all on function public.brand_blocked(text) from public, anon;

-- Dismisses the candidates of blocked brands that are not decided yet.
create or replace function public.brand_blocks_apply()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  n int;
begin
  insert into public.candidate_decisions (google_place_id, decision, name, reason, note)
  select d.google_place_id, 'dismissed', d.name, b.reason,
         coalesce(b.note, b.label || ' asked not to be listed.') || ' Do not re-add.'
    from public.discovered_places d
    cross join lateral public.brand_blocked(d.name) b
   where b.pattern is not null
  on conflict (google_place_id) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.brand_blocks_apply() from public, anon, authenticated;

create or replace function public.discovered_places_brand_block()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  b public.brand_blocks;
begin
  b := public.brand_blocked(new.name);
  if b.pattern is not null then
    insert into public.candidate_decisions (google_place_id, decision, name, reason, note)
    values (new.google_place_id, 'dismissed', new.name, b.reason,
            coalesce(b.note, b.label || ' asked not to be listed.') || ' Do not re-add.')
    on conflict (google_place_id) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists discovered_places_brand_block on public.discovered_places;
create trigger discovered_places_brand_block
  after insert or update of name on public.discovered_places
  for each row execute function public.discovered_places_brand_block();

create or replace function public.venues_brand_block()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  b public.brand_blocks;
begin
  b := public.brand_blocked(new.name);
  if b.pattern is not null then
    raise exception '% asked not to be listed on Nomadwise, so it cannot be added.', b.label;
  end if;
  return new;
end $$;

drop trigger if exists venues_brand_block on public.venues;
create trigger venues_brand_block
  before insert on public.venues
  for each row execute function public.venues_brand_block();

insert into public.brand_blocks (pattern, label, note)
values ('attendant coffee', 'Attendant Coffee Roasters',
        'Attendant Coffee Roasters asked via site chat on 16 Dec 2026 to be removed from all locations and not listed.')
on conflict (pattern) do nothing;

select public.brand_blocks_apply();
