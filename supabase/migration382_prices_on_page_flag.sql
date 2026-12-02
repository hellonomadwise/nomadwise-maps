-- Migration 382: the control centre's "on the website" flag for a price
-- follows lean prices (Jonathan, 2 Dec 2026: "with the control centre,
-- sure thing, if you can relabel or adjust, that would be great").
--
-- With lean prices on (sync_settings lean_prices), a price is no longer
-- its own Webflow item: it shows on the listing from Nomad Maps and as
-- written text in the description. So 'on_site' for a product now means
-- "this price shows on the page": the page is live and on the price
-- cards list. A price that still has a Webflow item counts too, as
-- before.

create or replace function public.admin_prices_space(p_venue uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v   public.venues%rowtype;
  out jsonb;
  shown boolean;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  select * into v from public.venues where id = p_venue;
  if not found then
    raise exception 'This space could not be found.';
  end if;
  -- Prices show on the page when it is live and on the price cards list.
  shown := coalesce(public.upgrade_page_is_live(v), false)
           and exists (select 1 from public.sync_settings s,
                              jsonb_array_elements_text(coalesce(s.value->'slugs', '[]'::jsonb)) x(slug)
                        where s.key = 'price_cards' and x.slug = v.webflow_slug);
  select jsonb_build_object(
    'venue', jsonb_build_object(
      'id', v.id, 'name', v.name, 'city', v.city, 'country', v.country,
      'webflow_slug', v.webflow_slug, 'website', v.website,
      'page', public.product_page_url(v),
      'page_live', public.upgrade_page_is_live(v),
      'owned', v.listing_owner_email is not null,
      'currency', (select x.currency from public.venue_products x
                    where x.venue_id = v.id and x.status = 'live' and x.currency is not null
                    group by x.currency order by count(*) desc limit 1)),
    'request', (select jsonb_build_object('note', r.note, 'at', r.requested_at)
                  from public.price_checks r
                 where r.venue_id = v.id and r.status = 'requested' limit 1),
    'last_check', (select jsonb_build_object(
                     'done_at', r.done_at, 'checked_url', r.checked_url,
                     'checked_on', r.checked_on, 'summary', r.summary, 'result', r.result)
                     from public.price_checks r
                    where r.venue_id = v.id and r.status = 'done'
                    order by r.done_at desc limit 1),
    'products', (select coalesce(jsonb_agg(
        public.product_json(p) || jsonb_build_object(
          'id', p.id, 'position', p.position,
          'on_site', shown or p.webflow_item_id is not null,
          'site_updated_at', p.site_updated_at, 'checked_at', p.checked_at,
          'checked_url', p.checked_url, 'check_result', p.check_result,
          'check_note', p.check_note, 'check_seen_at', p.check_seen_at,
          'discount', coalesce((p.extra->>'discount_applied')::boolean, false),
          'affiliate', coalesce((p.extra->>'affiliate')::boolean, false),
          'open', (select public.product_change_json(c) from public.product_changes c
                    where c.product_id = p.id
                      and c.status in ('proposed','approved','failed','undo_requested')
                    limit 1),
          'last', (select public.product_change_json(c) from public.product_changes c
                    where c.product_id = p.id and c.status in ('applied','skipped')
                    order by coalesce(c.applied_at, c.decided_at, c.created_at) desc limit 1))
        order by p.position, p.name), '[]'::jsonb)
        from public.venue_products p
       where p.venue_id = v.id and p.status = 'live'),
    'adds', (select coalesce(jsonb_agg(public.product_change_json(c) order by c.created_at), '[]'::jsonb)
               from public.product_changes c
              where c.venue_id = v.id and c.action = 'add' and c.product_id is null
                and c.status in ('proposed','approved','failed','skipped')
                -- A skipped one stays a month, to bring back; a
                -- founder's own, once taken back, is simply made again.
                and (c.status <> 'skipped'
                     or (c.source = 'check' and c.decided_at > now() - interval '30 days'))),
    'removed', (select coalesce(jsonb_agg(
        public.product_json(p) || jsonb_build_object(
          'id', p.id,
          'open', (select public.product_change_json(c) from public.product_changes c
                    where c.product_id = p.id
                      and c.status in ('proposed','approved','failed','undo_requested')
                    limit 1),
          'last', (select public.product_change_json(c) from public.product_changes c
                    where c.product_id = p.id and c.status = 'applied'
                    order by c.applied_at desc limit 1))
        order by p.updated_at desc), '[]'::jsonb)
        from public.venue_products p
       where p.venue_id = v.id and p.status = 'removed'
         and exists (select 1 from public.product_changes c
                      where c.product_id = p.id
                        and (c.status in ('proposed','approved','undo_requested','failed')
                             or (c.status = 'applied'
                                 and c.applied_at > now() - interval '30 days'))))
  ) into out;
  return out;
end $function$;
