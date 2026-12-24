-- Migration 442: Outreach messages to a coliving home speak of a home
-- (Jonathan, 24 Dec 2026: "yes ok" to the two swaps). Safe to run twice.
--   * "great places to work from" becomes "great places to stay and work
--     from", and "opening hours" becomes "rooms".
--   * Coworking spaces and cafes keep their words. The templates are not
--     changed: the swap is made as a message is filled in.
-- Nothing is sent by this, and coliving lines stay in Put aside (441).

create or replace function public.outreach_coliving_words(p_text text)
returns text language sql immutable set search_path to 'public' as $$
  select replace(replace(replace(replace(p_text,
           'great places to work from', 'great places to stay and work from'),
           'great places to work in', 'great places to stay and work in'),
           'opening hours', 'rooms'),
           'keep your hours, details', 'keep your rooms, details')
$$;

do $do$
declare
  d text := pg_get_functiondef('public.admin_outreach_preview'::regproc);
  a constant text := '  subj := t.subject; body := t.body;' || E'\n';
begin
  if position('outreach_coliving_words' in d) = 0 then
    if position(a in d) = 0 then raise exception 'admin_outreach_preview has changed: add the line by hand'; end if;
    execute replace(d, a, a
      || '  -- a coliving home (migration 442)' || E'\n'
      || '  if v.type = ''coliving'' then body := public.outreach_coliving_words(body); end if;' || E'\n');
  end if;
end $do$;
