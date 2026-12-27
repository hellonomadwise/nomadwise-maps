-- Migration 463: one question on the pages people use to choose a space,
-- "Did you find what you needed?" (Jonathan, 27 Dec 2026: "3A"). The box is
-- app/web/ask.js; read by the Monday page. No names, no addresses. Safe to
-- run twice.
create table if not exists public.page_asks (
  id         uuid primary key,
  created_at timestamptz not null default now(),
  page       text not null,
  answer     text not null check (answer in ('yes', 'no')),
  missing    text[] not null default '{}',
  words      text,
  phone      boolean
);
alter table public.page_asks enable row level security;
revoke all on public.page_asks from anon, authenticated;

create or replace function public.page_ask(p_id uuid, p_page text, p_answer text, p_missing text[] default '{}', p_words text default null, p_phone boolean default null)
returns void language plpgsql security definer set search_path to 'public' as $$
declare
  hdr json;
  ua  text := '';
  ip  inet;
  mis text[];
begin
  if p_id is null or p_answer not in ('yes', 'no') or length(coalesce(p_page, '')) > 200
     or coalesce(p_page, '') !~ '^/(coworking|coliving|locations|region|country)(/[a-z0-9-]+)?$' then return; end if;
  begin
    hdr := current_setting('request.headers', true)::json;
    ua := coalesce(hdr ->> 'user-agent', '');
    ip := nullif(btrim(split_part(coalesce(nullif(hdr ->> 'cf-connecting-ip', ''), hdr ->> 'x-forwarded-for', ''), ',', 1)), '')::inet;
  exception when others then ip := null; end;
  if ua = '' or ua ~* '(headless|phantom|curl|python|bot|spider|crawler|lighthouse)' then return; end if;
  if ip is not null and exists (select 1 from public.page_hit_skip_networks s where ip <<= s.net) then return; end if;
  if (select count(*) from public.page_asks where created_at > now() - interval '1 day') > 300 then return; end if;
  select coalesce(array_agg(x), '{}') into mis from unnest(coalesce(p_missing, '{}')) x
   where x in ('Prices', 'WiFi speed', 'Opening hours', 'A space that suits me', 'Something else');
  insert into public.page_asks as a (id, page, answer, missing, words, phone)
  values (p_id, p_page, p_answer, mis, nullif(left(btrim(coalesce(p_words, '')), 600), ''), p_phone)
  on conflict (id) do update set missing = excluded.missing, words = coalesce(excluded.words, a.words)
   where a.created_at > now() - interval '1 day' and a.page = excluded.page;
end $$;
grant execute on function public.page_ask(uuid, text, text, text[], text, boolean) to anon, authenticated;
