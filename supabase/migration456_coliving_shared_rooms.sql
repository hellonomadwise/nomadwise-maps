-- A bed in a shared room at a coliving home (Jonathan, 26 Dec 2026).
-- Shown in its own group on the page. It never sets the home's main price,
-- its map pin or its place in a price sort: the directory gets it apart ('sh').
alter table public.coliving_rooms
  add column if not exists shared boolean not null default false,
  add column if not exists beds text,
  add column if not exists mix text;
comment on column public.coliving_rooms.shared is 'True: the price is for one bed in a room with other residents.';
comment on column public.coliving_rooms.beds is 'Beds in the shared room, as the home''s own website says: 5, or "4 or 5".';
comment on column public.coliving_rooms.mix is 'Who the shared room is for, as the website says: Mixed room, Women only.';

do $m$
declare d text; n text;
begin
  d := pg_get_functiondef('public.coliving_page(text)'::regprocedure);
  if position('r.shared' in d) = 0 then
    n := replace(d, '''for'', r.price_for,', '''for'', r.price_for, ''dorm'', r.shared, ''beds'', r.beds, ''mix'', r.mix,');
    n := replace(n, 'order by r.full_at is not null, r.free_from', 'order by r.shared, r.full_at is not null, r.free_from');
    if n = d or position('order by r.shared' in n) = 0 or position('''dorm''' in n) = 0 then raise exception 'coliving_page: place not found'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.coliving_dir()'::regprocedure);
  if position('r.shared' in d) = 0 then
    n := replace(d, 'from coliving_rooms r where r.venue_id = h.id and r.status = ''live'')',
      'from coliving_rooms r where r.venue_id = h.id and r.status = ''live'' and not r.shared),
        ''sh'', (select jsonb_strip_nulls(jsonb_build_object(''p'', r.price, ''c'', r.currency, ''u'', case when r.per <> ''month'' then r.per end))
                from coliving_rooms r where r.venue_id = h.id and r.status = ''live'' and r.shared order by r.price nulls last limit 1)');
    if n = d then raise exception 'coliving_dir: place not found'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.coliving_home_add(jsonb)'::regprocedure);
  if position('r->>''mix''' in d) = 0 then
    n := replace(d, 'photos, sleeps, price_for)', 'photos, sleeps, price_for, shared, beds, mix)');
    n := replace(n, '(r->>''for'')::int)', '(r->>''for'')::int, coalesce((r->>''dorm'')::boolean, false), r->>''beds'', r->>''mix'')');
    n := replace(n, 'price_for = excluded.price_for;', 'price_for = excluded.price_for, shared = excluded.shared, beds = excluded.beds, mix = excluded.mix;');
    if length(n) < length(d) + 120 then raise exception 'coliving_home_add: place not found'; end if;
    execute n;
  end if;
end $m$;
