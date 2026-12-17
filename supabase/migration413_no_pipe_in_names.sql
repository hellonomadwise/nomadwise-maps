-- Migration 413: no "|" in a space's name.
--
-- Jonathan, 18 Dec 2026, on "FutureWard - Central | 共享辦公室出租
-- Coworking Space": "whenever there is a | in the name, this should be
-- removed". What follows a "|" on Google is nearly always keywords the
-- business added ("| Coworking Space", "| Coffee | Kaffee | Smoothie"),
-- not its name. The name is what comes before the first "|", without
-- a dash or comma left hanging at its end. If that leaves fewer than
-- three characters, the "|" is only taken out.
--
--   strip_name_pipe(name): the name without its "|" part.
--   tidy_space_name(name) (Candidates' "Queue for the site") uses it.
--   venues_no_pipe: every new space, from any route, is saved without.
--   The two spaces not yet on the site that have one are tidied now.
--   Pages already live are renamed separately, with Jonathan's OK on
--   each new name.

create or replace function public.strip_name_pipe(p_name text)
returns text
language plpgsql
immutable
as $$
declare
  first text;
begin
  if p_name is null or position('|' in p_name) = 0 then
    return p_name;
  end if;
  first := btrim(regexp_replace(split_part(p_name, '|', 1), '[\s\-\u2013\u2014,:;]+$', ''));
  if char_length(first) >= 3 then
    return first;
  end if;
  return btrim(regexp_replace(p_name, '\s*\|\s*', ' ', 'g'));
end $$;

do $$
declare
  d text := pg_get_functiondef('public.tidy_space_name(text)'::regprocedure);
  anchor text := E'  if o is null then\n    return null;\n  end if;\n';
begin
  if strpos(d, 'strip_name_pipe') > 0 then
    return;
  end if;
  if strpos(d, anchor) = 0 then
    raise exception 'tidy_space_name: the line to change was not found';
  end if;
  execute replace(d, anchor, anchor
    || E'  -- no "|" part (migration 413)\n  o := public.strip_name_pipe(o);\n');
end $$;

create or replace function public.venues_no_pipe()
returns trigger
language plpgsql
as $$
begin
  new.name := public.strip_name_pipe(new.name);
  return new;
end $$;

drop trigger if exists venues_no_pipe on public.venues;
create trigger venues_no_pipe
  before insert on public.venues
  for each row execute function public.venues_no_pipe();

-- Not on the site yet: tidied now (the page is prepared again from the
-- new name on the next run).
update public.venues
   set name = public.strip_name_pipe(name)
 where name like '%|%' and webflow_cms_id is null;

-- FutureWard had its "|" taken out by hand on 18 Dec, which left the
-- keywords after it in the name.
update public.venues
   set name = 'FutureWard - Central'
 where id = 'edc3bb7b-f10f-4bfb-be00-6c2592f9cee3'
   and webflow_cms_id is null
   and name = 'FutureWard - Central 共享辦公室出租 Coworking Space';
