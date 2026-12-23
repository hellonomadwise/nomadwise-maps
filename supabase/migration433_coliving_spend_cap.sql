-- Migration 433: coliving checks are held by money, not by days
-- (Jonathan, 23 Dec 2026: "if the max is $18, go ahead and
-- systematically do them all"). The 15 a day is gone; a check is refused
-- when it could take the total past the cap in sync_settings
-- 'coliving_checks' (spend_cap_usd): $18 for the first 100, on top of the
-- $2.79 the first test cost. Checks go out ten at a time by themselves.

insert into sync_settings (key, value) values ('coliving_checks', '{"spend_cap_usd": 20.79}')
on conflict (key) do nothing;

-- What the checks have cost so far, in US dollars (Claude Sonnet 5.5:
-- $2 a million tokens read, $10 written, 1 cent a search). One still out,
-- or one that never told us what it used, counts as 22 cents.
create or replace function public.coliving_checks_spent()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(case when usage ? 'in' then
           (usage->>'in')::numeric * 2 / 1e6 + coalesce((usage->>'out')::numeric, 0) * 10 / 1e6
           + coalesce((usage->>'searches')::numeric, 0) * 0.01
         else 0.22 end), 0) from coliving_checks
$$;
revoke all on function public.coliving_checks_spent() from public, anon, authenticated;

create or replace function public.coliving_checks_left()
returns integer language sql stable security definer set search_path = public as $$
  select greatest(0, floor((coalesce((select (value->>'spend_cap_usd')::numeric from sync_settings
                                       where key = 'coliving_checks'), 0) - coliving_checks_spent()) / 0.22))::int
$$;
revoke all on function public.coliving_checks_left() from public, anon, authenticated;

do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.coliving_check_ask(uuid)'::regprocedure);
  if position('coliving_checks_left' in d) = 0 then
    n := replace(d, $a$if (select count(*) from coliving_checks where asked_at > now() - interval '1 day') >= 15 then$a$,
                    $a$if coliving_checks_left() < 1 then$a$);
    n := replace(n, $a$'15 coliving checks today already. More tomorrow.'$a$,
                    $a$'The money set aside for coliving checks is used up. Ask Claude to raise it.'$a$);
    n := replace(n, 'Use no only when a page shows it is not so.',
                    'Use no only when a page shows it is not so. If its questions page says bedrooms do not lock, own_room is no.');
    if n = d or position('15 coliving' in n) > 0 then raise exception 'coliving_check_ask is not as expected'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.admin_coliving_board()'::regprocedure);
  if position('coliving_checks_left' in d) = 0 then
    n := replace(d, $a$greatest(0, 15 - (select count(*) from coliving_checks where asked_at > now() - interval '1 day'))$a$,
                    $a$coliving_checks_left()$a$);
    if n = d then raise exception 'admin_coliving_board is not as expected'; end if;
    execute n;
  end if;
end $do$;

-- The runner (it was hourly, migration 430): every three minutes, up to
-- ten out at once, each home twice at most. Stops itself when all are
-- answered or the money is used.
create or replace function public.coliving_check_hourly()
returns integer language plpgsql security definer set search_path to 'public' as $f$
declare room int; ids uuid[];
begin
  perform coliving_check_collect_all();
  if coliving_checks_left() > 0 and exists (select 1 from coliving_candidates c where c.stage = 'found'
       and (select count(*) from coliving_checks k where k.candidate_id = c.id) < 2) then
    room := least(10 - (select count(*) from coliving_checks where done_at is null)::int, coliving_checks_left());
    if room <= 0 then return 0; end if;
    select array_agg(id) into ids from (
      select c.id from coliving_candidates c
       where c.stage = 'found'
         and (select count(*) from coliving_checks k where k.candidate_id = c.id) < 2
         and not exists (select 1 from coliving_checks k where k.candidate_id = c.id
                          and (k.done_at is null or k.asked_at > now() - interval '10 minutes'))
       order by (select count(*) from coliving_checks k where k.candidate_id = c.id), c.sort, c.name
       limit room) x;
    if ids is null then return 0; end if;
    -- The check asks for a founder: Jonathan, who said yes to these.
    perform set_config('request.jwt.claim.sub', '22617163-b4ff-4a28-a35c-81e48be9db40', true);
    return admin_coliving_check(ids);
  end if;
  if not exists (select 1 from coliving_checks where done_at is null) then
    perform cron.unschedule('coliving-check-hourly');
  end if;
  return 0;
end $f$;
revoke all on function public.coliving_check_hourly() from public, anon, authenticated;
select cron.unschedule(jobname) from cron.job where jobname = 'coliving-check-hourly';
select cron.schedule('coliving-check-hourly', '*/3 * * * *', 'select public.coliving_check_hourly()');

-- KoHub's founder asked on 21 Nov 2026 not to be listed.
update coliving_candidates set stage = 'turned_down', decided_at = now(),
       reason = 'Its founder asked us in November 2026 not to list it. Do not contact.'
 where name = 'KoHub' and stage = 'found';
