-- The coliving email covers a week of small daily reads, so the script
-- writes its opening line (how many rooms were read). 23 Dec 2026.
do $do$
declare d text := pg_get_functiondef('public.coliving_refresh_note(jsonb)'::regprocedure); o text := d;
begin
  if position($a$lead := coalesce(nullif(p ->> 'lead'$a$ in d) = 0 then
    d := replace(d, $a$  for r in select * from jsonb_array_elements(coalesce(p -> 'rows'$a$,
      $a$  lead := coalesce(nullif(p ->> 'lead', ''), lead);
  for r in select * from jsonb_array_elements(coalesce(p -> 'rows'$a$);
    if d = o then raise exception 'coliving_refresh_note anchor'; end if;
    execute d;
  end if;
end $do$;
