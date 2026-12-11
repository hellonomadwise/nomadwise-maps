-- Migration 402: the owner-change card compares "Requests go to" with
-- the address in use.
--
-- Jonathan, 11 Dec 2026, on NODE Bali's card: "i cant see what change
-- they made to their profile". The owner had pressed Save again with
-- nothing changed, and the card listed the requests address as a
-- change every time because it had nothing to compare it with.
-- owner_drafts_to_review now also gives venues.listing_enquiry_email.

do $$
declare d text;
begin
  d := pg_get_functiondef('public.owner_drafts_to_review()'::regprocedure);
  if position('listing_enquiry_email' in d) = 0 then
    d := replace(d,
      $q$'instagram', v.instagram, 'opening_hours', v.opening_hours,$q$,
      $q$'instagram', v.instagram, 'opening_hours', v.opening_hours,
        'listing_enquiry_email', v.listing_enquiry_email,$q$);
    if position('listing_enquiry_email' in d) = 0 then
      raise exception 'owner_drafts_to_review: the line to change was not found';
    end if;
    execute d;
  end if;
end $$;
