-- Migration 414: the candidate check gets room to answer.
--
-- 4 of the first 38 checks (16 to 18 Dec) came back "No clear answer":
-- each stopped at the 1,000-word-piece limit (output 1,073 to 1,082)
-- before writing any text. The limit is now 2,000. Cost is by what is
-- written, so a check that finishes early costs the same as before;
-- the 4 are asked once more when their card comes round again.

do $$
declare
  d text := pg_get_functiondef('public.candidate_check_ask(text)'::regprocedure);
begin
  if strpos(d, '''max_tokens'', 2000') > 0 then
    return;
  end if;
  if strpos(d, '''max_tokens'', 1000') = 0 then
    raise exception 'candidate_check_ask: max_tokens line not found';
  end if;
  execute replace(d, '''max_tokens'', 1000', '''max_tokens'', 2000');
end $$;
