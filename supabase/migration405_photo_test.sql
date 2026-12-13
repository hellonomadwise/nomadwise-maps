-- Migration 405 (applied 13 Dec 2026): photo test. See project doc
-- listings/2026-12-13-photo-test.md. Fixed list of listing pages whose
-- photos were raised on 11 to 13 Dec ('changed') and similar pages
-- left as they are ('control').
create table if not exists public.photo_test (
  venue_id   uuid primary key references public.venues(id),
  grp        text not null check (grp in ('changed', 'control')),
  slug       text,
  kind       text,
  before_n   int,
  after_n    int,
  changed_at timestamptz,
  added_at   timestamptz not null default now()
);
alter table public.photo_test enable row level security;
-- Rows were filled once from page_upgrades (changed) and
-- photo_gap_rows() (control: under four photos, not an owner's page,
-- at least five views a month).
