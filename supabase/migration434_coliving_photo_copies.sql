-- Migration 434: our own copies of coliving photos (Jonathan, 23 Dec
-- 2026: "at least 100 coliving spaces listed, fully fleshed out and
-- accurate and high quality in terms of images"). webflow_homes.py keeps
-- them; photos_from says where each came from, and its size there.
alter table public.coliving_homes add column if not exists photos_from jsonb;

-- Two empty columns tried for an hour the same evening, before
-- coliving_places (migration 433) did the job better.
alter table public.coliving_homes drop column if exists place;
alter table public.coliving_homes drop column if exists country_id;

-- Migration 433 made the checker unsure of every home that does not
-- mention locks; most do not.
do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.coliving_check_ask(uuid)'::regprocedure);
  n := replace(d, 'If its questions page says bedrooms do not lock, own_room is no.',
    'A private bedroom is enough for own_room to be yes when locks are not mentioned; it is no when a page says bedrooms do not lock.');
  if n <> d then execute n; end if;
end $do$;
