-- How many people a coliving room sleeps, and how many its price is for
-- (Jonathan, 26 Dec 2026). Filled only from the home's own website; empty
-- means the site does not say, and the page then shows nothing.
alter table public.coliving_rooms
  add column if not exists sleeps smallint check (sleeps between 1 and 12),
  add column if not exists price_for smallint check (price_for between 1 and 12);
comment on column public.coliving_rooms.sleeps is 'Most people the room is for, as the home''s own website says. Null: not stated.';
comment on column public.coliving_rooms.price_for is 'How many people the price is for, as the home''s own website says. Null: not stated.';

do $m$
declare d text; n text;
begin
  d := pg_get_functiondef('public.coliving_page(text)'::regprocedure);
  if position('r.sleeps' in d) = 0 then
    n := replace(d, '''bathroom'', r.bathroom, ''free_from''', '''bathroom'', r.bathroom, ''sleeps'', r.sleeps, ''for'', r.price_for, ''free_from''');
    if n = d then raise exception 'coliving_page: place not found'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.coliving_home_add(jsonb)'::regprocedure);
  if position('price_for' in d) = 0 then
    n := replace(d, 'source_url, status, checked_at, photos)', 'source_url, status, checked_at, photos, sleeps, price_for)');
    n := replace(n, '''live'', now(), coalesce(r->''photos'',''[]''))', '''live'', now(), coalesce(r->''photos'',''[]''), (r->>''sleeps'')::int, (r->>''for'')::int)');
    n := replace(n, 'checked_at = now(), photos = excluded.photos;', 'checked_at = now(), photos = excluded.photos, sleeps = excluded.sleeps, price_for = excluded.price_for;');
    if length(n) < length(d) + 90 then raise exception 'coliving_home_add: place not found'; end if;
    execute n;
  end if;
end $m$;
