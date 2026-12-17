-- Migration 412: "Popular with people working on laptops" under a
-- cafe's name (Jonathan, 17 Dec 2026, after Attendant Coffee Roasters
-- read their page as calling them a coworking space; option A, soft
-- grey, wording 2, mock-ups approved).
--
-- Only on cafes where we have shown people work there: a WiFi speed
-- on the page (Jonathan: "if there are wifi speeds, then assume that I
-- have marked them as good to work from"), an owner on the page, a
-- Google review we read that mentions working there, or a visitor who
-- confirmed laptops are allowed. Never where laptops_allowed is false.
-- About 440 of the 646 cafe pages on 17 Dec.
--
-- page_wifi(slug), which every listing page already asks, now also
-- says 'work': true for those cafes; prices.js draws the line.

create or replace function public.page_wifi(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
           'mbps', case when v.wifi_speed_mbps > 0
                        then round(v.wifi_speed_mbps)::int end,
           'at', v.wifi_tested_at::date,
           'by', case when v.wifi_test_source = 'visitor' then v.wifi_tested_by end,
           'src', v.wifi_test_source,
           'space', v.name,
           'work', v.type = 'cafe'
                   and coalesce(v.laptops_allowed, true)
                   and (coalesce(v.wifi_speed_mbps, 0) > 0
                        or coalesce(v.listing_owner_email, '') <> ''
                        or exists (select 1 from public.discovered_places d
                                    where d.google_place_id = v.google_place_id
                                      and coalesce(d.signal_laptop, 0) > 0)
                        or exists (select 1 from public.submissions s
                                    where s.venue_id = v.id and s.kind = 'confirm'
                                      and s.status = 'verified'
                                      and (s.payload->>'laptops_allowed')::boolean)))
    from public.venues v
   where v.webflow_slug = lower(p_slug)
   order by v.wifi_tested_at desc nulls last
   limit 1
$$;
