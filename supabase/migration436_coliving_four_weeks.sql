-- Migration 436: rooms priced for four weeks (iSlow, 24 Dec 2026), shown
-- as the home writes it. In coliving_list the lowest of the longest unit.
alter table public.coliving_rooms drop constraint if exists coliving_rooms_per_check;
alter table public.coliving_rooms add constraint coliving_rooms_per_check
  check (per in ('month', '4 weeks', 'week', 'night'));
do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.coliving_list(boolean)'::regprocedure);
  n := replace(d, 'order by x.per desc, x.price', $a$order by array_position(array['4 weeks','week','night'], x.per), x.price$a$);
  if n <> d then execute n; end if;
end $do$;
