-- Page views split: pages new since Sep 2026 against older pages
-- (Jonathan, 1 Dec 2026: "split the page view numbers ... between older
-- created urls and newer ones ... since Sep26 onwards").
-- A listing page counts as new when it went live through Nomad Maps
-- (new_page_live_at) or it was added on or after 1 Sep 2026 and had no
-- view before then. venues.created_at alone is not enough: the July and
-- September imports brought in pages that already existed on the site.
create or replace view public.listing_new_pages as
select v.id as venue_id, coalesce(v.new_page_live_at::date, f.first_view) as live_since
  from public.venues v
  left join (select venue_id, min(day) as first_view
               from public.page_counts where kind = 'view' and n > 0
              group by venue_id) f on f.venue_id = v.id
 where v.webflow_slug is not null
   and (v.new_page_live_at is not null
        or (v.created_at >= date '2026-09-01'
            and coalesce(f.first_view, date '2099-01-01') >= date '2026-09-01'));
revoke all on public.listing_new_pages from anon, authenticated;

select public.pm_patch_fn('public.admin_home()',
  E'select date_trunc(''month'', c.day)::date as m, sum(c.n) as n\n          from public.page_counts c\n         where c.kind = ''view''',
  E'select date_trunc(''month'', c.day)::date as m, sum(c.n) as n,\n               sum(c.n) filter (where nv.venue_id is not null) as n_new /* views_new_pages */\n          from public.page_counts c\n          left join public.listing_new_pages nv on nv.venue_id = c.venue_id\n         where c.kind = ''view''',
  'views_new_pages');

select public.pm_patch_fn('public.admin_home()',
  E'''n'', coalesce(v.n, 0))',
  E'''n'', coalesce(v.n, 0), ''new'', coalesce(v.n_new, 0)) /* views_new_json */',
  'views_new_json');
