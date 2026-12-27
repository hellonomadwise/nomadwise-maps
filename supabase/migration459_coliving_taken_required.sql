-- Two chats did the same homes on 27 Dec 2026. coliving_home_add now refuses
-- a home that has not been taken first, and says how. Applied to the function
-- as it stands in the database.
do $do$
declare f text; a text := $a$  if c.stage = 'turned_down' then raise exception '% was turned down', c.name; end if;$a$;
begin
  f := pg_get_functiondef('public.coliving_home_add(jsonb)'::regprocedure);
  if (length(f) - length(replace(f, a, ''))) / length(a) <> 1 then raise exception 'text not found once'; end if;
  execute replace(f, a, $b$  -- Two chats did the same homes on 27 Dec 2026: a home must be taken first.
  if c.taken_by is null or c.taken_at < now() - interval '3 hours' or p->>'by' is null then
    raise exception '%: take it first, so no other chat does it too: select * from coliving_take(''<who you are>'', array[''%'']), then put "by":"<who you are>" in its details. When done: select coliving_give_back(''<who you are>'')', c.name, c.name; end if;
$b$ || a);
end $do$;
