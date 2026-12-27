-- One home, one chat. A chat or scheduled run takes homes before it works on
-- them, so two of them never do the same one. A mark older than three hours
-- no longer counts. (Jonathan, 27 Dec 2026: "How do we resolve overlap".)
alter table public.coliving_candidates add column if not exists taken_by text, add column if not exists taken_at timestamptz;

-- p_names null: the next p_n names in the queue. Otherwise those names.
-- Gives back only the ones that are now yours.
create or replace function public.coliving_take(p_by text, p_names text[] default null, p_n int default 10)
returns table (name text, town text, country text, website text)
language plpgsql security definer set search_path to 'public' as $$
begin
  if nullif(btrim(p_by), '') is null then raise exception 'say who is taking them'; end if;
  return query
  with pick as (
    select c.id from coliving_candidates c
     where (c.taken_by is null or c.taken_by = p_by or c.taken_at < now() - interval '3 hours')
       and case when p_names is null then c.stage = 'found' else c.name = any(p_names) end
     order by c.sort limit case when p_names is null then p_n else 1000 end
     for update skip locked)
  update coliving_candidates c set taken_by = p_by, taken_at = now() from pick
   where c.id = pick.id returning c.name, c.town, c.country, c.website;
end $$;

create or replace function public.coliving_give_back(p_by text) returns int
language sql security definer set search_path to 'public' as $$
  with x as (update coliving_candidates set taken_by = null, taken_at = null where taken_by = p_by returning 1)
  select count(*)::int from x;
$$;
revoke all on function public.coliving_take(text, text[], int), public.coliving_give_back(text) from public, anon, authenticated;
grant execute on function public.coliving_take(text, text[], int), public.coliving_give_back(text) to service_role;

-- Adding a home that another chat has taken is refused.
do $do$
declare d text := pg_get_functiondef('public.coliving_home_add(jsonb)'::regprocedure);
        a text := '  if c.stage = ''turned_down'' then'; 
begin
  if position('taken_by' in d) > 0 then return; end if;
  if position(a in d) = 0 then raise exception 'coliving_home_add has changed'; end if;
  execute replace(d, a, '  if c.taken_by is not null and c.taken_at > now() - interval ''3 hours'' and c.taken_by is distinct from p->>''by'' then
    raise exception ''%: taken by %, leave it to them'', c.name, c.taken_by; end if;
' || a);
end $do$;
