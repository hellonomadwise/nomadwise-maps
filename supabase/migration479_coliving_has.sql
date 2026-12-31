-- Applied 31 Dec 2026. What a home has (Jonathan, 31 Dec 2026, option B now, option A once the facts are in).
-- coliving_homes.has: kitchen shared|own|none, and later coworking, bathroom, laundry, cleaning, outdoor yes|no|none, read_on.
alter table public.coliving_homes add column if not exists has jsonb not null default '{}'::jsonb;
create or replace function public.coliving_kitchen(p_has jsonb, p_shared jsonb) returns text language sql immutable set search_path to 'public' as $f$
  select coalesce(p_has ->> 'kitchen', case when p_shared::text ~* 'kitchen' then 'shared' end) $f$;
-- Also applied by replace() on the live functions: coliving_page gives 'kitchen'; coliving_dir and coliving_saved give 'ki'.
