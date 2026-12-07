-- Migration 394: a page with five photos keeps five (Jonathan, 7 Dec
-- 2026: "a space once they have 5 images, can replace or update, but
-- they should maintain at least 5 images. so they can add more, and
-- then select the best 5 they want").
--
-- The Owner account now lets an owner hold up to ten photos while
-- editing and sends the first five. Here, as a backstop: the photos
-- saved are at most five, and a change sent for review with fewer than
-- five photos is refused when the page shows five today (its owner's
-- own photos, or the photos the page carries). An empty list still
-- means "leave the page's photos as they are".

create or replace function public.owner_page_photo_count(p_venue uuid)
returns int language sql stable security definer set search_path = public as $$
  select greatest(
           coalesce(jsonb_array_length(case when jsonb_typeof(v.owner_content -> 'photos') = 'array'
                                            then v.owner_content -> 'photos' end), 0),
           coalesce((select case when f.facts ->> 'photos' ~ '^\d+$'
                                 then (f.facts ->> 'photos')::int end
                       from public.venue_page_facts f where f.venue_id = v.id), 0))
    from public.venues v where v.id = p_venue
$$;
revoke all on function public.owner_page_photo_count(uuid) from public, anon, authenticated;

create or replace function public.owner_first_photos(p jsonb)
returns jsonb language sql immutable as $$
  select case when jsonb_typeof(p) = 'array'
              then coalesce((select jsonb_agg(x.e order by x.n)
                               from jsonb_array_elements(p) with ordinality x(e, n)
                              where x.n <= 5), '[]'::jsonb)
              else '[]'::jsonb end
$$;

do $$
declare def text;
begin
  def := pg_get_functiondef('public.owner_save_draft(uuid,jsonb,boolean)'::regprocedure);
  if position('owner_first_photos' in def) = 0 then
    if position($q$'photos', coalesce(p_draft->'photos', '[]'::jsonb),$q$ in def) = 0
       or position($q$  select * into d from public.owner_drafts
   where venue_id = p_venue and status in ('draft', 'submitted')$q$ in def) = 0 then
      raise exception 'owner_save_draft has changed; migration 394 needs a look';
    end if;
    def := replace(def,
      $q$'photos', coalesce(p_draft->'photos', '[]'::jsonb),$q$,
      $q$'photos', public.owner_first_photos(p_draft->'photos'),$q$);
    def := replace(def,
      $q$  select * into d from public.owner_drafts
   where venue_id = p_venue and status in ('draft', 'submitted')$q$,
      $q$  -- A page with five photos keeps five (migration 394).
  if p_submit
     and jsonb_array_length(coalesce(clean -> 'photos', '[]'::jsonb)) between 1 and 4
     and public.owner_page_photo_count(p_venue) >= 5 then
    raise exception 'Your page shows five photos, so it keeps five. Add a new photo, or replace one, rather than removing it.';
  end if;

  select * into d from public.owner_drafts
   where venue_id = p_venue and status in ('draft', 'submitted')$q$);
    execute def;
  end if;
end $$;
