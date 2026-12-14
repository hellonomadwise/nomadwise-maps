-- Migration 406: a free claim sent twice is one claim
-- (Jonathan, 14 Dec 2026, on Herb Library: "why are there 2", then
-- "yes please add that").
--
-- Herb Library's claim came in twice, ten minutes apart, from the same
-- address for the same place, and made two cards in Pages > Owners.
-- Rejecting the spare one would have emailed "we could not confirm the
-- claim", so it had to be closed by hand.
--
-- Now start_claim looks first for a free claim still waiting from the
-- same email for the same space (the same listing, or for a new space
-- the same Google place, or failing that the same name). If there is
-- one, it hands that claim back as if it had just been made: the claim
-- form shows the usual thank-you page, and no second card, "claim
-- received" email or phone notice is made. It also says
-- 'already': true, for anything that wants to tell them.

do $$
declare def text;
begin
  def := pg_get_functiondef('public.start_claim(jsonb)'::regprocedure);
  if def not like '%migration 406%' then
    if def not like '%  -- from the space''s own email address: no check needed (migration 312)%' then
      raise exception 'start_claim: marker not found';
    end if;
    def := replace(def,
      $o$  -- from the space's own email address: no check needed (migration 312)$o$,
      $n$  -- The same free claim sent again while the first is still waiting
  -- (migration 406): hand back the first, make nothing new.
  if free then
    select id into c_id
      from public.listing_claims lc
     where lc.status = 'free_pending'
       and lower(lc.owner_email) = em
       and (case
              when v_id is not null then lc.venue_id = v_id
              when nullif(trim(coalesce(p->>'space_place_id', '')), '') is not null
                then lc.space_place_id = trim(p->>'space_place_id')
              else lc.venue_id is null
                   and lower(trim(coalesce(lc.space_name, ''))) =
                       lower(trim(coalesce(p->>'space_name', '')))
            end)
     order by lc.created_at
     limit 1;
    if c_id is not null then
      return jsonb_build_object('claim_id', c_id, 'venue_id', v_id,
                                'plan', 'free', 'approved', false,
                                'already', true);
    end if;
  end if;

  -- from the space's own email address: no check needed (migration 312)$n$);
    execute def;
  end if;
end $$;
