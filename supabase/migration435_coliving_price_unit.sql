-- Migration 435: rooms priced by the night or week (23 Dec 2026). Shown
-- as the home writes it, never worked out by the month.
alter table public.coliving_rooms add column if not exists per text not null default 'month'
  check (per in ('month', 'week', 'night'));

do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.coliving_page(text)'::regprocedure);
  if position('r.per' in d) = 0 then
    n := replace(d, $a$'currency', r.currency,$a$, $a$'currency', r.currency, 'per', r.per,$a$);
    if n = d then raise exception 'coliving_page is not as expected'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.coliving_list(boolean)'::regprocedure);
  if position('x.per' in d) = 0 then
    -- 'p' stays the lowest price a month; 'q' and 'u2' are the lowest
    -- other price and its unit, for a home with none by the month.
    n := replace(d, $a$'p', r.price,$a$, $a$'p', r.price,
           'q', case when r.price is null then r.other end,
           'u2', case when r.price is null then r.unit end,$a$);
    n := replace(n, $a$min(x.price) as price, min(x.currency) as currency,$a$,
      $a$min(x.price) filter (where x.per = 'month') as price,
             (array_agg(x.price order by x.per desc, x.price) filter (where x.per <> 'month' and x.price is not null))[1] as other,
             (array_agg(x.per order by x.per desc, x.price) filter (where x.per <> 'month' and x.price is not null))[1] as unit,
             min(x.currency) as currency,$a$);
    if position('x.per' in n) = 0 or position('r.other' in n) = 0 then raise exception 'coliving_list is not as expected'; end if;
    execute n;
  end if;
end $do$;
