-- Migration 467: a phone alert for each answer to "Did you find what you
-- needed?" (Jonathan, 28 Dec 2026: "Yes a phone alert please"). One alert
-- per answer. A Yes goes at the next run (every 2 minutes); a Not yet waits
-- for what was missing, 5 minutes at most. Words a visitor typed are never
-- in the alert, since anyone who knows an ntfy topic can read it: the alert
-- only says there are some. A refused alert is tried again, 6 times at most.
-- Safe to run twice.
alter table public.page_asks add column if not exists alerted_at timestamptz;
alter table public.page_asks add column if not exists alert_req bigint;
alter table public.page_asks add column if not exists alert_tried_at timestamptz;
alter table public.page_asks add column if not exists alert_tries integer not null default 0;

create or replace function public.page_ask_alert_body(p public.page_asks)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  kind_ text := split_part(p.page, '/', 2);
  slug_ text := split_part(p.page, '/', 3);
  name_ text;
begin
  if slug_ = '' then name_ := 'the coliving front page';
  elsif kind_ in ('coworking', 'coliving') then select v.name into name_ from public.venues v where v.webflow_slug = slug_ limit 1;
  elsif kind_ = 'region' then select r.name into name_ from public.webflow_regions r where r.slug = slug_ limit 1;
  elsif kind_ = 'locations' then select l.name into name_ from public.webflow_locations l where l.slug = slug_ limit 1;
  elsif kind_ = 'country' then select c.name into name_ from public.webflow_countries c where c.slug = slug_ limit 1;
  end if;
  name_ := coalesce(name_, initcap(replace(left(slug_, 60), '-', ' ')));
  if kind_ = 'coliving' and slug_ <> '' then name_ := name_ || ' (coliving)'; end if;
  return jsonb_build_object(
    'title', case p.answer when 'yes' then 'Found what they needed: ' else 'Not found yet: ' end || name_,
    'message', case when p.answer = 'yes' then 'A visitor said Yes.'
      when cardinality(p.missing) > 0 then 'Missing: ' || array_to_string(p.missing, ', ') || '.'
      else 'They did not say what was missing.' end
      || case when p.words is not null then ' They also wrote a note: it is on the Monday page.' else '' end
      || case p.phone when true then ' On a phone.' when false then ' On a computer.' else '' end,
    'tags', jsonb_build_array(case p.answer when 'yes' then 'white_check_mark' else 'mag' end),
    'click', 'https://www.nomadwise.io' || p.page);
end $$;

create or replace function public.page_ask_alerts()
returns void language plpgsql security definer set search_path to 'public' as $$
declare topic_ text; r public.page_asks%rowtype; q bigint;
begin
  update public.page_asks a set alerted_at = now()
    from net._http_response h
   where a.alerted_at is null and h.id = a.alert_req and h.status_code between 200 and 299;
  select substring(p.prosrc from '''topic'',\s*''([^'']+)''') into topic_
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'notify_phone' limit 1;
  if topic_ is null then return; end if;
  -- The box can be answered by anyone, so there is a ceiling for the day.
  if (select count(*) from public.page_asks where alert_tried_at > now() - interval '1 day') >= 60 then return; end if;
  for r in select * from public.page_asks a
            where a.alerted_at is null and a.alert_tries < 6 and a.created_at > now() - interval '1 day'
              and (a.alert_tried_at is null or a.alert_tried_at < now() - interval '3 minutes')
              and (a.answer = 'yes' or cardinality(a.missing) > 0 or a.words is not null
                   or a.created_at < now() - interval '5 minutes')
            order by a.created_at limit 5
  loop
    select net.http_post(url := 'https://ntfy.sh',
      body := public.page_ask_alert_body(r) || jsonb_build_object('topic', topic_),
      headers := '{"Content-Type": "application/json"}'::jsonb) into q;
    update public.page_asks set alert_req = q, alert_tried_at = now(), alert_tries = alert_tries + 1 where id = r.id;
  end loop;
end $$;
revoke all on function public.page_ask_alert_body(public.page_asks) from public, anon, authenticated;
revoke all on function public.page_ask_alerts() from public, anon, authenticated;
select cron.schedule('page-ask-alerts', '*/2 * * * *', 'select public.page_ask_alerts()');
