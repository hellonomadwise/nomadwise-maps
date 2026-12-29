-- Applied 29 Dec 2026 as sitemap_lists_clear_themselves. The full text of
-- public.sitemap_clear_added() is in the database's migration history.
-- Every ten minutes it opens nomadwise.io/sitemap.xml (only when something is
-- waiting) and marks venues, coliving_places, webflow_regions,
-- webflow_locations and webflow_countries that are now in it.
-- It never puts a page back on a list: the nightly webflow_sync.py does that.
select cron.schedule('sitemap-clear-added', '6-59/10 * * * *', 'select public.sitemap_clear_added()');
