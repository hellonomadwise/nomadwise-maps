-- Migration 471, 29 Dec 2026: the coliving phone alert opens the page of
-- that one visit, with no sign-in; one of us sets off none. Applied straight
-- to the database (schema_migrations 'coliving_alert_opens_visit').
select 1;
