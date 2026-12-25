-- Migration 448: only one run at a time writes the coliving pages
-- (25 Dec 2026). scripts/webflow_homes.py takes this row for its turn.
-- Already in the database; kept here so it is not lost.
insert into public.sync_settings (key, value)
values ('coliving_homes_lock', '{"until": "2026-01-01T00:00:00Z"}')
on conflict (key) do nothing;
