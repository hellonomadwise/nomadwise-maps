-- Applied 1 Jan 2027 as coliving_costs_sitemap. The full text is in the
-- database's migration history. /coliving/costs waits in Nomad Maps with the
-- other coliving pages until it is in the sitemap (sync_settings
-- coliving_costs, "sitemap_at"), and clears itself like the rest:
-- admin_coliving_sitemap(), admin_coliving_sitemap_added(), sitemap_clear_added().
select 1;
