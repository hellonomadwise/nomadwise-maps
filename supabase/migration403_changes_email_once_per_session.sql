-- Migration 403: one "your changes are on the page" email per sitting.
--
-- Jonathan, 11 Dec 2026, after NODE Bali's first evening on Premium:
-- "I agree that we should communicate when changes have been made ...
-- But in these situations when I'm active and engaging with them, to be
-- emailed after each individual change, is a bit much". The owner got
-- four of these emails in 23 minutes, one for each change approved.
--
-- Now the first approval sends the email as before, and further
-- approvals for the same space within 3 hours go on the page quietly.
-- A change sent back still always emails: it carries the note.

do $$
declare d text;
begin
  d := pg_get_functiondef('public.owner_draft_emails()'::regprocedure);
  if position('interval ''3 hours''' in d) = 0 then
    d := replace(d,
      $q$  if new.status = 'applied' then
    kind := 'changes_live';$q$,
      $q$  if new.status = 'applied' then
    -- One of these per space in 3 hours (migration 403).
    if exists (select 1 from public.owner_emails e
                 join public.owner_drafts x on x.id::text = e.ref
                where e.kind = 'changes_live'
                  and x.venue_id = new.venue_id
                  and e.status <> 'failed'
                  and e.created_at > now() - interval '3 hours') then
      return new;
    end if;
    kind := 'changes_live';$q$);
    if position('interval ''3 hours''' in d) = 0 then
      raise exception 'owner_draft_emails: the line to change was not found';
    end if;
    execute d;
  end if;
end $$;
