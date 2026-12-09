-- ============================================================
-- Migration 397: no obscene names with a WiFi test, and a way to take
-- a name off.
-- (Applied automatically by the build; nothing to paste.)
--
-- Jonathan, 9 Dec 2026: "what about if they use an obscene name". The
-- first name a visitor gives with a WiFi test (migration 396) shows on
-- the page. Now:
--   1. The name is checked against a list of obscene and offensive
--      words (English and the other common languages on the site),
--      also when hidden inside a longer name or written with repeated
--      letters. A match still counts the test and shows the speed, but
--      with no name. The visitor is not told, so there is nothing to
--      work around.
--   2. Quality > WiFi tests in the app lists visitors' tests with the
--      name, and "Remove name" takes a name off the page (the speed
--      stays).
-- Short words that are also parts of real names (Dickson, Cassandra,
-- Shital, Nigel, Nazia, and Thai names such as Pornchai) only count
-- when they are the whole name, or are left out.
-- ============================================================

create or replace function public.wifi_name_blocked(p text)
returns boolean
language sql immutable
as $$
  with n as (
    select lower(coalesce(p, '')) as raw,
           regexp_replace(lower(coalesce(p, '')), '(.)\1+', '\1', 'g') as squashed
  )
  select
    -- anywhere in the name
    n.raw ~ '(fuck|fck|cunt|twat|wank|nigg|bitch|biatch|whore|slut|rapist|pornhub|penis|vagina|pussy|dildo|jizz|faggot|retard|hitler|cocksuck|motherf|asshole|arsehole|bollock|scheiss|scheiß|fotze|wichser|hurensohn|mierda|cabron|pendej|gilipoll|salope|connard|putain|encule|cazzo|stronz|vaffanc|caralh|buceta|kurwa|pizda|blyat|suckmy|eatmy|lickmy|bukkake|orgasm|cumshot|blowjob|handjob|tosser|shithead|shitty|bellend|knobhead|nonce|paedo|pedo)'
    or n.squashed ~ '(fuck|fck|cunt|twat|wank|bitch|whore|slut|pusy|dildo|jiz|fagot|hitler|cocksuck|ashole|arsehole)'
    -- the whole name
    or n.raw ~ '^(ass|arse|dick|cock|cum|tit|tits|titty|anal|anus|sex|sexy|piss|pissed|hoe|prick|bastard|crap|poo|poop|butt|boob|boobs|shit|shite|fag|fags|nob|knob|wanker|puta|puto|joder|coño|merde|pute|zizi|chatte|figa|porra|cyka|nazi|nazis|porn|porno|test|testing|admin|nomadwise|anonymous|null|undefined)$'
  from n
$$;

-- The tidy first name now also leaves out a blocked one.
create or replace function public.wifi_first_name(p text)
returns text language plpgsql immutable as $$
declare
  nm text := nullif(initcap(left(split_part(btrim(
               regexp_replace(coalesce(p, ''), '[^[:alpha:] ''-]', '', 'g')), ' ', 1), 20)), '');
begin
  if nm is null then return null; end if;
  -- the whole typed text is checked too, so "Bob fuck" or "F u c k"
  -- do not pass on the first word alone
  if public.wifi_name_blocked(nm)
     or public.wifi_name_blocked(regexp_replace(coalesce(p, ''), '[^[:alpha:]]', '', 'g')) then
    return null;
  end if;
  return nm;
end $$;

alter table public.visitor_wifi_tests
  add column if not exists typed_name      text,
  add column if not exists name_removed_at timestamptz;

comment on column public.visitor_wifi_tests.typed_name is
  'What the visitor typed in the name box, kept only when the filter left the name out (migration 397), so a founder can see what was blocked.';

-- Keep what was typed when the filter left it out.
do $$
declare d text;
begin
  select pg_get_functiondef('public.page_wifi_test(text,numeric,double precision,double precision,double precision,text,text)'::regprocedure) into d;
  d := replace(d,
    $q$    (venue_id, mbps, accuracy_m, distance_m, connection, first_name, verdict, conn_hash, applied)$q$,
    $q$    (venue_id, mbps, accuracy_m, distance_m, connection, first_name, verdict, conn_hash, applied, typed_name)$q$);
  d := replace(d,
    $q$     nullif(left(coalesce(p_connection, ''), 20), ''), nm, verdict, ch, verdict = 'at_space');$q$,
    $q$     nullif(left(coalesce(p_connection, ''), 20), ''), nm, verdict, ch, verdict = 'at_space',
     case when nm is null and nullif(btrim(coalesce(p_name, '')), '') is not null
          then left(btrim(p_name), 40) end);$q$);
  if position('typed_name' in d) = 0 then
    raise exception 'migration 397: page_wifi_test did not match';
  end if;
  execute d;
end $$;

-- Quality > WiFi tests.
create or replace function public.admin_wifi_tests(p_limit integer default 100)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  return coalesce((
    select jsonb_agg(x order by x.created_at desc) from (
      select t.id, t.created_at, t.mbps, t.verdict, t.distance_m,
             t.first_name, t.typed_name, t.name_removed_at,
             v.id as venue_id, v.name as space, v.webflow_slug as slug,
             v.type,
             (t.applied and v.wifi_test_source = 'visitor'
                and v.wifi_tested_at = t.created_at) as on_page,
             (t.applied and v.wifi_test_source = 'visitor'
                and v.wifi_tested_at = t.created_at
                and v.wifi_tested_by is not null) as name_on_page
        from public.visitor_wifi_tests t
        join public.venues v on v.id = t.venue_id
       order by t.created_at desc
       limit greatest(1, least(coalesce(p_limit, 100), 500))
    ) x), '[]'::jsonb);
end $$;
revoke all on function public.admin_wifi_tests(integer) from public, anon;
grant execute on function public.admin_wifi_tests(integer) to authenticated;

create or replace function public.admin_wifi_test_counts()
returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  return jsonb_build_object(
    'week', (select count(*) from public.visitor_wifi_tests where created_at > now() - interval '7 days'),
    'week_on_page', (select count(*) from public.visitor_wifi_tests where created_at > now() - interval '7 days' and applied),
    'blocked', (select count(*) from public.visitor_wifi_tests where typed_name is not null and created_at > now() - interval '30 days'),
    'total', (select count(*) from public.visitor_wifi_tests));
end $$;
revoke all on function public.admin_wifi_test_counts() from public, anon;
grant execute on function public.admin_wifi_test_counts() to authenticated;

-- Remove name: the name leaves the test and, if it is the one on the
-- page, the page (the speed stays).
create or replace function public.admin_wifi_remove_name(p_test uuid)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  t public.visitor_wifi_tests%rowtype;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into t from public.visitor_wifi_tests where id = p_test for update;
  if not found then raise exception 'That test was not found.'; end if;
  update public.visitor_wifi_tests
     set first_name = null, name_removed_at = now()
   where id = t.id;
  update public.venues
     set wifi_tested_by = null
   where id = t.venue_id
     and wifi_test_source = 'visitor'
     and wifi_tested_at = t.created_at;
  return jsonb_build_object('removed', true, 'was_on_page', found);
end $$;
revoke all on function public.admin_wifi_remove_name(uuid) from public, anon;
grant execute on function public.admin_wifi_remove_name(uuid) to authenticated;
