-- Migration 374: a new Location's name on the site and its label can be
-- written on the New Location page (Jonathan, 1 Dec 2026: "it should be
-- possible to update the label and name on the site, in addition to the
-- slug being editable"). Empty means the usual pattern:
-- "Area, City" and "Cafes & Coworking Spaces in Area, City".
alter table public.taxonomy_requests
  add column if not exists site_name text,
  add column if not exists label text;
