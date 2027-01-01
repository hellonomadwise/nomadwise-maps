-- The pages that show prices are listed by address (sync_settings
-- 'price_cards'). When a page's address changes the list follows it:
-- DevPlant Cowork lost its prices when it moved from a Bucharest to a
-- Timisoara address (1 Jan 2027).
create or replace function public.price_cards_follow_slug()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  update public.sync_settings s
     set value = jsonb_set(s.value, '{slugs}',
           (select jsonb_agg(case when t.x = old.webflow_slug then new.webflow_slug else t.x end order by t.o)
              from jsonb_array_elements_text(s.value -> 'slugs') with ordinality t(x, o)))
   where s.key = 'price_cards'
     and s.value -> 'slugs' ? old.webflow_slug
     and not s.value -> 'slugs' ? new.webflow_slug;
  return new;
exception when others then
  return new;  -- never in the way of the address change itself
end $$;
revoke all on function public.price_cards_follow_slug() from public, anon, authenticated;

drop trigger if exists price_cards_follow_slug on public.venues;
create trigger price_cards_follow_slug after update of webflow_slug on public.venues
  for each row when (old.webflow_slug is not null and new.webflow_slug is not null
                     and old.webflow_slug is distinct from new.webflow_slug)
  execute function public.price_cards_follow_slug();
