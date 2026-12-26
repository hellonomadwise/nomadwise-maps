-- A home that shares its Google entry with its coworking page has no place id
-- of its own (one id, one venue), so its page showed no rating: Bali Bustle
-- Kuta, SOKKOOL, Hub53, The Social Club and four more, seen 26 Dec 2026.
-- It now shows the same rating as the coworking page, and follows it.
do $do$
declare d text := pg_get_functiondef('public.coliving_pairs_fill()'::regprocedure);
begin
  if d not like '%google_rating_snapshot%' then
    d := replace(d, '  return n;', $x$  -- One Google entry, two pages: the same rating on both (migration 452).
  update venues t set google_rating_snapshot = s.google_rating_snapshot, google_reviews_snapshot = s.google_reviews_snapshot
    from coliving_homes h, venues s
   where s.id = h.work_venue_id and t.id = h.venue_id and t.google_place_id is null and s.google_rating_snapshot is not null
     and (t.google_rating_snapshot, t.google_reviews_snapshot) is distinct from (s.google_rating_snapshot, s.google_reviews_snapshot);
  return n;$x$);
    execute d;
  end if;
end $do$;
select public.coliving_pairs_fill();
