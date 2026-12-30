-- Migration 476 (30 Dec 2026): a page Google has as temporarily closed
-- says so and takes no requests (Jonathan's yes, after the 20 were
-- checked by hand). Nobody switches it: it follows Google's status, read
-- every night in turns, so it comes off when Google shows the place open.
-- Not on a page with an owner (they have their own switch), nor where one
-- of us answered "still open" in Quality > Closed.
create or replace function public.shut_now(v public.venues)
returns boolean language sql stable set search_path = public as $$
  select v.business_status = 'CLOSED_TEMPORARILY'
     and v.closed_dismissed_at is null
     and coalesce(v.listing_owner_email, '') = ''
     and not public.opening_now(v.opening_soon, v.opens_on)
$$;

do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.page_prices(text)'::regprocedure);
  n := replace(d, E'  opening jsonb;\n', E'  opening jsonb;\n  shut_ boolean;\n');
  n := replace(n, E'    into opening from public.venues x where x.id = v.id;\n',
    E'    into opening from public.venues x where x.id = v.id;\n'
    || E'  select public.shut_now(x) is true into shut_ from public.venues x where x.id = v.id;\n');
  n := replace(n, '''opening'', opening)', '''opening'', opening, ''shut'', shut_, ''space'', v.name)');
  n := replace(n, '''opening'', opening,', '''opening'', opening, ''shut'', shut_,');
  n := replace(n, '''shut'', shut_, ''shut'', shut_', '''shut'', shut_');
  if position('shut_ boolean' in n) = 0 or position('into shut_' in n) = 0
     or (length(n) - length(replace(n, '''shut'', shut_', ''))) / length('''shut'', shut_') <> 2 then
    raise exception 'page_prices not as expected';
  end if;
  execute n;

  d := pg_get_functiondef('public.location_spaces()'::regprocedure);
  n := replace(d, ' when jsonb_typeof(v.opening_hours) = ''object'' then v.opening_hours end',
    ' when v.business_status = ''CLOSED_TEMPORARILY'' and v.closed_dismissed_at is null and coalesce(v.listing_owner_email, '''') = '''' then (select jsonb_object_agg(k, ''Temporarily closed'') from unnest(array[''mon'',''tue'',''wed'',''thu'',''fri'',''sat'',''sun'']) k) when jsonb_typeof(v.opening_hours) = ''object'' then v.opening_hours end');
  if n = d then raise exception 'location_spaces not as expected'; end if;
  execute n;
end $do$;
