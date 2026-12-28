-- Migration 466: "Try it for a week" on coliving homes (Leonie and Jonathan,
-- 28 Dec 2026, listings/2026-12-28-coliving-try-it-for-a-week.md). A home
-- counts when its shortest stay is 7 days or less, or when its own site
-- offers a week or single nights without naming a shortest stay (week_ok).
-- A shortest stay entered later always decides. Safe to run twice.
alter table public.coliving_homes add column if not exists week_ok boolean;
comment on column public.coliving_homes.week_ok is 'Its own site offers a week or single nights but names no shortest stay. Only read while min_stay_days is empty.';

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into strict d from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'coliving_dir';
  if d !~ 'week_ok' then
    if (length(d) - length(replace(d, 'c.min_stay_days, c.bedrooms, c.shared, c.included,', ''))) <> length('c.min_stay_days, c.bedrooms, c.shared, c.included,')
       or (length(d) - length(replace(d, '''pm'', h.pm,', ''))) <> length('''pm'', h.pm,') then raise exception 'coliving_dir has changed'; end if;
    d := replace(d, 'c.min_stay_days, c.bedrooms, c.shared, c.included,', 'c.min_stay_days, case when c.min_stay_days is null and c.week_ok then 1 end wk, c.bedrooms, c.shared, c.included,');
    execute replace(d, '''pm'', h.pm,', '''wk'', h.wk, ''pm'', h.pm,');
  end if;
  select pg_get_functiondef(p.oid) into strict d from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'coliving_page';
  if d !~ 'week_ok' then
    if (length(d) - length(replace(d, '''min_stay'', h.min_stay_days,', ''))) <> length('''min_stay'', h.min_stay_days,') then raise exception 'coliving_page has changed'; end if;
    execute replace(d, '''min_stay'', h.min_stay_days,', '''min_stay'', h.min_stay_days, ''week'', h.min_stay_days is null and coalesce(h.week_ok, false),');
  end if;
end $$;
