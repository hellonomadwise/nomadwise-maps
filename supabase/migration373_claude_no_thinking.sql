-- Migration 373: Claude answers straight away again, with no thinking
-- first.
--
-- Jonathan, 1 Dec 2026, Ask Claude on YourOffice Denver: "says your
-- answer could not be read." claude-sonnet-5-5 (set in migration 372,
-- after claude-sonnet-4-5 was retired) thinks before it answers unless
-- told not to. The thinking used up the whole answer length (700 for a
-- Location), so no answer was written and nothing could be read. The
-- old model never thought unless asked.
--
-- Each request now says "thinking": {"type": "between_tools"}, which is
-- this model's way of turning thinking off ({"type": "disabled"} is
-- refused with a 400 that says so). The answers are read from the text
-- blocks only, so a thinking block between web fetches (the website
-- check) is skipped as before.
--
-- Rewritten from the live definitions, so other changes are kept; a
-- function that already sends it is left alone.
do $$
declare
  f record;
  def text;
begin
  for f in
    select p.oid
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and pg_get_functiondef(p.oid) like '%api.anthropic.com/v1/messages%'
       and pg_get_functiondef(p.oid) not like '%between_tools%'
  loop
    def := regexp_replace(pg_get_functiondef(f.oid),
             '''max_tokens'',\s*([0-9]+),',
             '''max_tokens'', \1, ''thinking'', jsonb_build_object(''type'', ''between_tools''),',
             'g');
    execute def;
  end loop;
end $$;
