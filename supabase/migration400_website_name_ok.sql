-- Migration 400: "Keep as it is" on the name suggestion.
--
-- Jonathan, 10 Dec 2026, on Bogotá WeWorks named after their street
-- address ("WeWork Cra 11B #99-25"): "can this be considered for next
-- time". The Pages card now suggests a name (brand plus area, or brand
-- plus street when that area already has one) when a name looks like an
-- address. This column remembers "Keep as it is" for a space, so the
-- suggestion does not come back.

alter table public.venues
  add column if not exists website_name_ok boolean not null default false;
