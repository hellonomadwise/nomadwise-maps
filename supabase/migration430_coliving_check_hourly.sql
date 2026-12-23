-- The rest of the first 100 coliving homes, checked by themselves
-- (Jonathan, 23 Dec 2026: yes to about $18 for the other 97). Every hour
-- it asks for as many as the 15-a-day limit still allows, oldest place on
-- the list first, each home twice at most, and never more than 125 checks
-- in all. When none are left it switches itself off.
create or replace function public.coliving_check_hourly()
returns integer language plpgsql security definer set search_path to 'public' as $f$
declare room int; ids uuid[]; total int;
begin
  select count(*) into total from coliving_checks;
  room := least(15 - (select count(*) from coliving_checks where asked_at > now() - interval '1 day')::int, 125 - total);
  if total < 125 and exists (select 1 from coliving_candidates c where c.stage = 'found'
       and (select count(*) from coliving_checks k where k.candidate_id = c.id) < 2) then
    if room <= 0 then return 0; end if;
    select array_agg(id) into ids from (
      select c.id from coliving_candidates c
       where c.stage = 'found'
         and (select count(*) from coliving_checks k where k.candidate_id = c.id) < 2
         and not exists (select 1 from coliving_checks k where k.candidate_id = c.id
                          and (k.done_at is null or k.asked_at > now() - interval '3 hours'))
       order by (select count(*) from coliving_checks k where k.candidate_id = c.id), c.sort, c.name
       limit room) x;
    if ids is null then return 0; end if;
    -- The check asks for a founder: Jonathan, who said yes to these.
    perform set_config('request.jwt.claim.sub', '22617163-b4ff-4a28-a35c-81e48be9db40', true);
    return admin_coliving_check(ids);
  end if;
  perform cron.unschedule('coliving-check-hourly');
  return 0;
end $f$;
revoke all on function public.coliving_check_hourly() from public, anon, authenticated;
select cron.unschedule(jobname) from cron.job where jobname = 'coliving-check-hourly';
select cron.schedule('coliving-check-hourly', '7 * * * *', 'select public.coliving_check_hourly()');
