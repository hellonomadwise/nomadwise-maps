-- coliving_page says whether a home has an owner (yes or no only), so its
-- page does not ask to be claimed (1 Jan 2027).
do $$
declare d text; n text;
begin
  select pg_get_functiondef(oid) into d from pg_proc where pronamespace='public'::regnamespace and proname='coliving_page';
  if position('''owned''' in d) > 0 then return; end if;
  n := replace(d, '''premium'', v.listing_tier = ''verified'',', '''premium'', v.listing_tier = ''verified'', ''owned'', btrim(coalesce(v.listing_owner_email, '''')) <> '''',');
  if n = d then raise exception 'anchor not found'; end if;
  execute n;
end $$;
