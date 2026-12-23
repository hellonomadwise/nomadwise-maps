-- The weekly coliving re-read (scripts/coliving_refresh.py, Mondays 06:40
-- UTC): one row per run, and a short email to jonathan@nomadwise.io only
-- (Jonathan, 23 Dec 2026).
create table if not exists public.coliving_refreshes (
  id bigint generated always as identity primary key,
  ran_at timestamptz not null default now(),
  result jsonb not null,
  provider_req text
);
alter table public.coliving_refreshes enable row level security;
revoke all on public.coliving_refreshes from anon, authenticated;

create or replace function public.coliving_refresh_note(p jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare
  n int := coalesce((p ->> 'changed')::int, 0);
  held text := nullif(p ->> 'hold', '');
  font text := 'font-family:-apple-system,BlinkMacSystemFont,Segoe UI,Helvetica,Arial,sans-serif;';
  subj text; lead text; body text := ''; txt text := ''; html text; r jsonb; l text; token text; req bigint; k int := 0;
begin
  subj := case when held is not null then 'Coliving rooms this week: nothing changed, please look'
               when n = 0 then 'Coliving rooms this week: all still right'
               else 'Coliving rooms this week: ' || n || case when n = 1 then ' room' else ' rooms' end || ' updated' end;
  lead := case when held is not null then 'I left every room as it was, because ' || held || '. The changes below are what I saw, not what is on our pages.'
               when n = 0 then 'I read all ' || (p ->> 'rooms') || ' rooms again and every price and date still matches.'
               else 'I read all ' || (p ->> 'rooms') || ' rooms again. These are already updated on our pages.' end;
  for r in select * from jsonb_array_elements(coalesce(p -> 'rows', '[]'::jsonb)) loop
    k := k + 1;
    exit when k > 40;
    body := body || '<tr><td style="padding:9px 0;border-top:1px solid #E6E9ED;font-size:15px;line-height:1.4;color:#142032;">'
      || replace(replace(r ->> 0, '&', '&amp;'), '<', '&lt;') || '<br><span style="font-size:13px;color:#5C6773;">'
      || replace(replace(r ->> 1, '&', '&amp;'), '<', '&lt;') || '</span></td></tr>';
    txt := txt || (r ->> 0) || ', ' || (r ->> 1) || E'\n';
  end loop;
  if jsonb_array_length(coalesce(p -> 'rows', '[]'::jsonb)) > 40 then
    body := body || '<tr><td style="padding:9px 0;border-top:1px solid #E6E9ED;font-size:13px;color:#5C6773;">and '
      || (jsonb_array_length(p -> 'rows') - 40) || ' more</td></tr>';
  end if;
  if jsonb_array_length(coalesce(p -> 'look', '[]'::jsonb)) > 0 then
    body := body || '<tr><td style="padding:22px 0 8px;font-size:13px;font-weight:700;color:#142032;">Worth a look</td></tr>';
    txt := txt || E'\nWorth a look\n';
    for l in select * from jsonb_array_elements_text(p -> 'look') limit 20 loop
      body := body || '<tr><td style="padding:9px 0;border-top:1px solid #E6E9ED;font-size:15px;line-height:1.4;color:#142032;">'
        || replace(replace(l, '&', '&amp;'), '<', '&lt;') || '</td></tr>';
      txt := txt || l || E'\n';
    end loop;
  end if;
  html := '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>'
    || '<body style="margin:0;padding:0;background:#F7F8F9;"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F7F8F9;"><tr><td align="center" style="padding:28px 16px;">'
    || '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;"><tr><td style="padding:0 6px 14px;"><img src="https://nomadmaps.io/email/nomadwise-logo.png" width="150" height="44" alt="nomadwise.io" style="border:0;"></td></tr>'
    || '<tr><td style="background:#ffffff;border:1px solid #E6E9ED;border-radius:8px;padding:30px;' || font || '">'
    || '<p style="margin:0 0 8px;font-size:22px;line-height:1.25;font-weight:800;color:#142032;">' || replace(subj, 'Coliving rooms this week: ', 'Coliving rooms, ') || '</p>'
    || '<p style="margin:0 0 20px;font-size:15px;line-height:1.6;color:#3E4C59;">' || replace(lead, '<', '&lt;') || '</p>'
    || '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">' || body || '</table></td></tr>'
    || '<tr><td style="padding:16px 6px 0;' || font || 'font-size:12px;line-height:1.6;color:#96A0AC;">Sent every Monday morning to jonathan@nomadwise.io only, from Nomad Maps.</td></tr></table></td></tr></table></body></html>';
  txt := subj || E'\n\n' || lead || E'\n\n' || txt;

  select decrypted_secret into token from vault.decrypted_secrets where name = 'postmark_server_token' limit 1;
  if coalesce(token, '') <> '' then
    select net.http_post(url := 'https://api.postmarkapp.com/email',
      body := jsonb_build_object('From', 'Nomad Maps <spaces@nomadwise.io>', 'To', 'jonathan@nomadwise.io',
        'Subject', subj, 'TextBody', txt, 'HtmlBody', html, 'MessageStream', 'outbound', 'Tag', 'coliving_weekly'),
      headers := jsonb_build_object('X-Postmark-Server-Token', token, 'Accept', 'application/json', 'Content-Type', 'application/json'),
      timeout_milliseconds := 15000) into req;
  end if;
  insert into public.coliving_refreshes (result, provider_req) values (p, req::text);
  return jsonb_build_object('sent', req is not null, 'subject', subj);
end $f$;
revoke all on function public.coliving_refresh_note(jsonb) from public, anon, authenticated;
grant execute on function public.coliving_refresh_note(jsonb) to service_role;
