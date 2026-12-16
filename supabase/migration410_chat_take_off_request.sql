-- Migration 410: the site chat says yes when a business asks to come off.
--
-- 16 Dec 2026: Attendant Coffee Roasters asked in the chat to be taken
-- off Nomadwise. The assistant had no rule for it and answered "I can't
-- remove listings from here" and asked for three things at once, which
-- read as a brush-off; the owner threatened to report us. Jonathan
-- approved this rule: say yes straight away, ask only for the business
-- and the city if missing, contact details optional, Jonathan does it.

do $$
declare
  def    text := pg_get_functiondef('public.site_chat_instructions()'::regprocedure);
  anchor text := '''- If their space is not on Nomadwise yet,';
  rule   text := '''- If someone who runs or looks after a place asks for it to be taken off Nomadwise, or is unhappy with how it is shown, this comes before the claim link: say yes straight away, kindly and briefly. Do not explain, argue or try to keep them, and never say you cannot do it. If you do not have the name of the business and the city yet, ask for those and nothing else. Once you have them, say Jonathan will take it off Nomadwise as soon as possible, and that they can leave an email address here if they would like a note when it is done. A way to reach them is optional here; do not ask for it before the name and city. Do not give the claim link. This needs a person.'',' || E'\n';
begin
  if strpos(def, 'taken off Nomadwise') > 0 then
    return;  -- already in
  end if;
  if strpos(def, anchor) = 0 then
    raise exception 'site_chat_instructions: anchor not found';
  end if;
  execute replace(def, anchor, rule || anchor);
end $$;
