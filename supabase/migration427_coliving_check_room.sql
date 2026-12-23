-- Migration 427: five of the first ten coliving checks stopped at 4,000
-- words of answer before the end. Room for the whole answer, and shorter
-- reasons.
do $do$
declare d text; o text;
begin
  d := pg_get_functiondef('public.coliving_check_ask(uuid)'::regprocedure);
  if position('''max_tokens'', 9000' in d) = 0 then
    o := d;
    d := replace(d, '''max_tokens'', 4000', '''max_tokens'', 9000');
    if d = o then raise exception 'max_tokens anchor'; end if;
    o := d;
    d := replace(d, 'at most 14 words, with the number or fact seen', 'at most 10 words, with the number or fact seen');
    d := replace(d, 'End with exactly one JSON block in ```json fences:', 'Write nothing before the answer: no notes, no plan. Give exactly one JSON block in ```json fences:');
    if d = o then raise exception 'wording anchor'; end if;
    execute d;
  end if;
end $do$;
