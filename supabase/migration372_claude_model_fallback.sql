-- Migration 372: the fallback Claude model, after claude-sonnet-4-5 was
-- retired on 30 Nov 2026.
--
-- Jonathan, 1 Dec 2026, a screenshot of Ask Claude on a card: "Claude
-- could not answer (404): model: claude-sonnet-4-5 was not found. It
-- was retired on 2026-11-30."
--
-- Every Claude call made from the database reads its model from the
-- Vault secret anthropic_model first, and only falls back to the name
-- written in the function. The secret was set to claude-sonnet-5-5 on
-- 1 Dec 2026 (the fix that took effect at once). This changes the
-- fallback in each live function too, so a missing secret does not
-- bring the old name back. The functions are rewritten from their live
-- definitions, so later changes made to them by other migrations are
-- kept.
do $$
declare
  f record;
  def text;
begin
  for f in
    select p.oid
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and pg_get_functiondef(p.oid) like '%''claude-sonnet-4-5''%'
  loop
    def := replace(pg_get_functiondef(f.oid), '''claude-sonnet-4-5''', '''claude-sonnet-5-5''');
    execute def;
  end loop;
end $$;
