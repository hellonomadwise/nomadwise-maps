-- /coliving/costs, 'What does coliving cost in 2027?' (Jonathan chose mock-up A
-- on 1 Jan 2027). scripts/webflow_homes.py costs_page() writes the page.
-- coliving_dir() says "costs": 1 once it is live, and only then do /coliving
-- and the place pages link to it.
-- Off switch: update sync_settings set value = value || '{"live": false}' where key = 'coliving_costs';
-- then Website push: the page leaves the site and the links go with it.
insert into public.sync_settings (key, value) values ('coliving_costs', '{"live": true}') on conflict (key) do nothing;
do $do$
declare d text := pg_get_functiondef('public.coliving_dir'::regproc);
        a text := E'  select jsonb_build_object(\n    ''homes'',';
begin
  if position('coliving_costs' in d) = 0 then
    if position(a in d) = 0 then raise exception 'coliving_dir has changed'; end if;
    execute replace(d, a, E'  select jsonb_build_object(\n    ''costs'', (select 1 from sync_settings where key = ''coliving_costs'' and value ->> ''live'' = ''true'' and value ->> ''live_at'' is not null),\n    ''homes'',');
  end if;
end $do$;
