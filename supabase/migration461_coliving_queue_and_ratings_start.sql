-- Migration 461: the names on one directory (Jonathan, 27 Dec 2026: yes to
-- looking them all up from 1 January, nearly full places first).
create or replace function public.coliving_queue_load(t text, tag text, p_note text) returns int
language plpgsql security definer set search_path to 'public' as $b$
declare k int;
begin
 insert into coliving_candidates(sort,name,town,country,seen_in,stage,note)
 select tier*1000+row_number() over (partition by tier order by ctry, ord), nm, nullif(tn,''), ctry,
   array[tag] || array(select v from (values ('D','colivingDB'),('C','coliving.community'),('M','Mapmelon'),('Y','Coliving Community'),('F','FindYourColiving'),('S','Deskscanner')) s(c,v) where position(s.c in srcs)>0),
   'found', p_note
 from (select split_part(l,'>',1) ctry, left(split_part(e,';',1),1)::int tier, substr(split_part(e,';',1),2) srcs, split_part(e,';',2) nm, split_part(e,';',3) tn, ord
   from regexp_split_to_table(t, E'\n') l, unnest(string_to_array(substr(l,position('>' in l)+1),'|')) with ordinality u(e,ord)) q
 on conflict (name,country) do nothing;
 get diagnostics k = row_count; return k;
end $b$;
revoke all on function public.coliving_queue_load(text,text,text) from public, anon, authenticated;

-- "The next ten" gives only names whose Google answer is already there.
create or replace function public.coliving_take(p_by text, p_names text[] default null, p_n int default 10)
returns table (name text, town text, country text, website text)
language plpgsql security definer set search_path to 'public' as $$
begin
  if nullif(btrim(p_by), '') is null then raise exception 'say who is taking them'; end if;
  return query
  with pick as (
    select c.id from coliving_candidates c
     where (c.taken_by is null or c.taken_by = p_by or c.taken_at < now() - interval '3 hours')
       and case when p_names is null then c.stage = 'found' and c.facts ? 'google_look' else c.name = any(p_names) end
     order by c.sort limit case when p_names is null then p_n else 1000 end
     for update skip locked)
  update coliving_candidates c set taken_by = p_by, taken_at = now() from pick
   where c.id = pick.id returning c.name, c.town, c.country, c.website;
end $$;

-- Starts the GitHub job "Coliving ratings", 1 to 6 January 2027 at 06:20 UTC.
-- The job itself holds the limits (scripts/homes_ratings.py).
create or replace function public.coliving_ratings_start() returns text
language plpgsql security definer set search_path to 'public' as $$
declare tok text;
begin
  if current_date < date '2027-01-01' or current_date > date '2027-01-31' then return 'not the time'; end if;
  if not exists (select 1 from coliving_candidates where stage = 'found' and not coalesce(facts,'{}') ? 'google_look') then return 'nothing waiting'; end if;
  select decrypted_secret into tok from vault.decrypted_secrets where name = 'github_actions_token' limit 1;
  if coalesce(tok,'') = '' then return 'no token'; end if;
  perform net.http_post(
    url := 'https://api.github.com/repos/hellonomadwise/nomadwise-maps/actions/workflows/homes_ratings.yml/dispatches',
    body := '{"ref":"main"}'::jsonb,
    headers := jsonb_build_object('Authorization', 'Bearer ' || tok, 'Accept', 'application/vnd.github+json',
      'Content-Type', 'application/json', 'User-Agent', 'nomadmaps-db', 'X-GitHub-Api-Version', '2022-11-28'));
  return 'started';
end $$;
revoke all on function public.coliving_ratings_start() from public, anon, authenticated;
select cron.schedule('coliving-ratings-january', '20 6 1-6 1 *', 'select public.coliving_ratings_start()');
