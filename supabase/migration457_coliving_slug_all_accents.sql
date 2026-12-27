-- Migration 457: every accented letter becomes its plain letter in a coliving
-- address. Zărnești came out as "z-rne-ti" and San Ġwann as "san-wann",
-- because the old list of letters did not know them. No live page changes.
-- Already applied to the database on 27 Dec 2026.
create or replace function public.coliving_slug(s text)
 returns text
 language sql
 immutable
 set search_path to 'public'
as $function$
  select btrim(regexp_replace(translate(regexp_replace(
      normalize(lower(regexp_replace(coalesce(s, ''), '[''’‘`]', '', 'g')), NFD),
      '[\u0300-\u036f]', '', 'g'),
    'łđøıħ', 'ldoih'),
    '[^a-z0-9]+', '-', 'g'), '-')
$function$;

update public.coliving_places set slug = 'zarnesti'
 where slug = 'z-rne-ti' and webflow_live_at is null;
update public.coliving_places set slug = 'malta-san-gwann'
 where slug = 'malta-san-wann' and webflow_live_at is null;
