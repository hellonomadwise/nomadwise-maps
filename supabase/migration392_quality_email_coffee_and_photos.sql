-- Quality weekly email: a "To fill in" section with cappuccino prices and
-- photos (Jonathan, 7 Dec 2026: "this email can also include Cappuccino
-- prices and photos"). Backlog, so kept out of the "waiting" total.
-- Applied by Jimmy on 7 Dec 2026 as migration quality_email_coffee_and_photos.

alter table public.quality_daily add column if not exists coffee_missing int, add column if not exists photo_gap int;

create or replace function public.quality_counts()
 returns jsonb language sql stable security definer set search_path to 'public'
as $function$
  with c as (
    select v.business_status
      from public.venues v
     where (v.closed_seen_at is not null and v.closed_dismissed_at is null
            and v.website_retired_at is null
            and v.website_status in ('published_hidden', 'released'))
        or (v.website_retired_at is not null and v.website_retire_done_at is null)
  )
  select jsonb_build_object(
    'closed_temp', (select count(*) from c where business_status = 'CLOSED_TEMPORARILY'),
    'closed_perm', (select count(*) from c where business_status is distinct from 'CLOSED_TEMPORARILY'),
    'no_location', (select count(*) from public.venues v
                     where v.webflow_cms_id is not null
                       and v.website_status in ('released', 'published_hidden')
                       and v.webflow_location_id is null
                       and coalesce(v.business_status, '') <> 'CLOSED_PERMANENTLY'
                       and coalesce(v.website_location_override, '') <> 'none'
                       and v.website_location_apply is null
                       and nullif(btrim(coalesce(v.website_new_location, '')), '') is null),
    'not_for_site', (select count(*) from public.venues v
                      where v.status = 'verified' and v.website_status = 'not_on_site'
                        and v.website_dismissed_at is not null),
    'suggestions', (select count(*) from public.listing_updates u where u.status = 'open'),
    'upgrades', (select count(*) from public.page_upgrades u
                  where u.kind <> 'photos' and u.status in ('proposed', 'failed')),
    'prices', (select count(*) from public.product_changes p
                where p.status in ('proposed', 'failed')),
    'coffee_missing', (select count(*) from public.coffee_gap_rows()),
    'coffee_cafes', (select count(*) from public.venues v
                      where v.type = 'cafe' and v.webflow_cms_id is not null
                        and public.upgrade_page_is_live(v)),
    'coffee_saved_week', (select count(*) from public.venues v
                           where v.type = 'cafe' and v.coffee_price_at >= now() - interval '7 days'
                             and nullif(btrim(coalesce(v.coffee_price, '')), '') is not null),
    'photo_gap', (select count(*) from public.photo_gap_rows()))
$function$;

-- quality_snapshot() now also records coffee_missing and photo_gap: see
-- migration393, which replaces it again.

-- quality_weekly_send(): patched in place (anchors on the existing text).
do $do$
declare
  d text := pg_get_functiondef('public.quality_weekly_send'::regproc);
  a1 text := $a$  n_hid  int := (c ->> 'not_for_site')::int;$a$;
  a2 text := $a$  html := '<!doctype html>$a$;
  a3 text := E'      || tbl\n';
  a4 text := $a$|| 'Price changes waiting for your Go: ' || n_pri || $a$;
begin
  if position('tbl2' in d) > 0 then return; end if;
  if position(a1 in d) = 0 or position(a2 in d) = 0 or position(a3 in d) = 0 or position(a4 in d) = 0 then
    raise exception 'quality_weekly_send anchors not found';
  end if;
  d := replace(d, a1, a1 || $n$
  n_cof    int := (c ->> 'coffee_missing')::int;
  n_cafes  int := (c ->> 'coffee_cafes')::int;
  n_cof_wk int := (c ->> 'coffee_saved_week')::int;
  n_pho    int := (c ->> 'photo_gap')::int;
  cof_top  text;
  w_cof    text;
  w_pho    text;
  tbl2     text;$n$);
  d := replace(d, a2, $n$  -- To fill in: cappuccino prices and photos (backlog, not in the total)
  select string_agg(r.region || ' ' || r.n, ', ' order by r.n desc, r.region) into cof_top
    from (select g.region, count(*) n from public.coffee_gap_rows() g
           where g.region is not null group by g.region
           order by count(*) desc, g.region limit 3) r;
  w_cof := public.quality_change_words(n_cof, wk.coffee_missing);
  w_pho := public.quality_change_words(n_pho, wk.photo_gap);
  tbl2 := '<p style="margin:0 0 8px;font-size:13px;line-height:1.4;font-weight:700;color:#142032;">To fill in (not in the total above)</p>'
      || '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 20px;">'
      || '<tr><td style="' || td || '">Cafes with no cappuccino price'
      || '<br><span style="font-size:13px;color:#5C6773;">' || n_cof || ' of ' || n_cafes || ' live cafe pages. '
      || n_cof_wk || ' added in the last 7 days. ' || initcap(left(w_cof, 1)) || substr(w_cof, 2) || '.'
      || coalesce(' Most missing: ' || cof_top || '.', '') || '</span></td>'
      || '<td align="right" style="' || td || 'font-weight:700;vertical-align:top;">' || n_cof || '</td></tr>'
      || '<tr><td style="' || td || '">Live pages with fewer than 5 photos'
      || '<br><span style="font-size:13px;color:#5C6773;">' || initcap(left(w_pho, 1)) || substr(w_pho, 2) || '.</span></td>'
      || '<td align="right" style="' || td || 'font-weight:700;vertical-align:top;">' || n_pho || '</td></tr>'
      || '</table>';

$n$ || a2);
  d := replace(d, a3, E'      || tbl || tbl2\n');
  d := replace(d, a4, a4 || $n$E'\n\n'
      || 'To fill in (not in the total above)' || E'\n'
      || 'Cafes with no cappuccino price: ' || n_cof || ' of ' || n_cafes || ' (' || n_cof_wk || ' added in the last 7 days'
      || coalesce('; most missing: ' || cof_top, '') || ')' || E'\n'
      || 'Live pages with fewer than 5 photos: ' || n_pho || $n$);
  execute d;
end $do$;
