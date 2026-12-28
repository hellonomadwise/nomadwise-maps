-- Migration 464: Nomadwise Premium for coliving homes (Jonathan, 28 Dec
-- 2026, listings/2026-12-28-coliving-premium-plan.md). A home is Premium the
-- way a space is: venues.listing_tier = 'verified', paid through the same
-- Stripe prices and region bands. Free and Premium both pay 5% on bookings
-- we bring; Haaus keeps its own words (coliving_homes.partner).
-- Existing functions are changed in place, each change checked. Safe to run
-- twice.

-- Every website link on a coliving page carries our tracking. A link that has
-- its own (Haaus) is left as it is.
create or replace function public.coliving_site(p_url text, p_slug text)
returns text language sql immutable set search_path to 'public' as $$
  select case when coalesce(p_url, '') !~* '^https?://' then null
    when p_url ~* '[?&]utm_source=' then p_url
    else split_part(p_url, '#', 1) || case when position('?' in split_part(p_url, '#', 1)) > 0 then '&' else '?' end
      || 'utm_source=nomadwise&utm_medium=referral&utm_campaign=coliving&utm_content=' || coalesce(p_slug, '')
      || case when position('#' in p_url) > 0 then substr(p_url, position('#' in p_url)) else '' end end
$$;

-- A second or later Premium home of the same owner is half price.
create or replace function public.coliving_extra_half(p_email text, p_venue uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(btrim(p_email), '') <> ''
     and exists (select 1 from public.venues v where v.id = p_venue and v.type = 'coliving')
     and exists (select 1 from public.venues o where o.type = 'coliving' and o.listing_tier = 'verified' and o.id <> p_venue
                    and lower(btrim(o.listing_owner_email)) = lower(btrim(p_email)))
$$;
revoke all on function public.coliving_extra_half(text, uuid) from public, anon, authenticated;

create or replace function pg_temp.swap(p_fn text, p_old text, p_new text) returns void language plpgsql as $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into strict d from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_fn;
  if position(p_new in d) > 0 then return; end if;               -- done before
  if (length(d) - length(replace(d, p_old, ''))) <> length(p_old) then raise exception '%: expected once: %', p_fn, left(p_old, 80); end if;
  execute replace(d, p_old, p_new);
end $$;

-- Requests to a Premium home go the way every home's do (reference in the
-- subject, guest check-ins), not the coworking way.
select pg_temp.swap('enquiry_route',
  E'  if public.enquiry_goes_direct(p_venue) then\n',
  E'  -- a home, Free or Premium: always its own email with the reference (migration 464)\n  if v.type = ''coliving'' and public.coliving_requests_on() and public.enquiry_address(p_venue) is not null then\n    return ''free'';\n  end if;\n\n  if public.enquiry_goes_direct(p_venue) then\n');

-- Checkout: the same Premium product and band; an extra home at half of it.
select pg_temp.swap('start_checkout',
  $a$       || '&line_items[0][price]=' || public.form_enc(price)$a$,
  $b$       || case when public.coliving_extra_half(c.owner_email, c.venue_id) then
               '&line_items[0][price_data][product]=' || (public.stripe_call('GET', 'prices/' || price) ->> 'product')
            || '&line_items[0][price_data][currency]=' || lower(cur)
            || '&line_items[0][price_data][unit_amount]=' || round(public.pricing_amount(g, p_period, cur) / 2.0)::int
            || '&line_items[0][price_data][recurring][interval]=' || case p_period when 'monthly' then 'month' else 'year' end
          else '&line_items[0][price]=' || public.form_enc(price) end$b$);

-- What the page draws.
select pg_temp.swap('coliving_page', $a$      'near', (select o.webflow_slug from public.venues o$a$,
  $b$      'premium', v.listing_tier = 'verified',
      'site', public.coliving_site(v.website, lower(v.webflow_slug)),
      'whatsapp', case when v.listing_tier = 'verified' then nullif(regexp_replace(coalesce(v.contact_whatsapp, ''), '\D', '', 'g'), '') end,
      'instagram', case when v.listing_tier = 'verified' and v.contact_instagram ~* '^https?://(www\.)?instagram\.com/' then v.contact_instagram end,
      -- (the nearest page's partner banners: none on a Premium home)
      'near', (select o.webflow_slug from public.venues o$b$);
select pg_temp.swap('coliving_page', $a$                where o.type in ('cafe', 'coworking') and o.website_status = 'released'$a$,
  $b$                where v.listing_tier is distinct from 'verified' and o.type in ('cafe', 'coworking') and o.website_status = 'released'$b$);
select pg_temp.swap('coliving_page', $a$'offer', case when h.partner is not null then h.offer end$a$,
  $b$'offer', case when v.listing_tier = 'verified' then h.offer end$b$);

-- What the lists and maps draw.
select pg_temp.swap('coliving_dir', $a$           c.min_stay_days, c.bedrooms, c.shared, c.included$a$,
  $b$           c.min_stay_days, c.bedrooms, c.shared, c.included,
           case when v.listing_tier = 'verified' then 1 end pm, case when v.listing_tier = 'verified' then c.offer ->> 'title' end offer$b$);
select pg_temp.swap('coliving_dir', $a$        'md', h.min_stay_days, 'b', h.bedrooms,$a$, $b$        'md', h.min_stay_days, 'b', h.bedrooms, 'pm', h.pm, 'of', h.offer,$b$);
select pg_temp.swap('coliving_list', $a$           'ph', v.website_photos ->> 0,$a$,
  $b$           'ph', v.website_photos ->> 0,
           'pm', case when v.listing_tier = 'verified' then 1 end,$b$);

-- The Owner account.
select pg_temp.swap('owner_home', $a$      'partner', h.partner is not null,$a$,
  $b$      'premium', v.listing_tier = 'verified', 'extra_half', public.coliving_extra_half(v.listing_owner_email, v.id),
      'whatsapp', v.contact_whatsapp, 'instagram', v.contact_instagram, 'country', v.country, 'slug', v.webflow_slug,
      'partner', h.partner is not null,$b$);
select pg_temp.swap('owner_home_save', $a$    if h.partner is null then raise exception 'Offers open once we work together. Talk to us first.'; end if;$a$,
  $b$    if v.listing_tier is distinct from 'verified' then raise exception 'Offers are part of Premium. See Plan and billing.'; end if;$b$);
select pg_temp.swap('owner_home_save', $a$  elsif p_part = 'requests_to' then$a$,
  $b$  elsif p_part in ('whatsapp', 'instagram') then
    if v.listing_tier is distinct from 'verified' then raise exception 'WhatsApp and Instagram links are part of Premium. See Plan and billing.'; end if;
    t := btrim(coalesce(p ->> 'text', ''));
    if p_part = 'whatsapp' then
      t := regexp_replace(t, '[^0-9+]', '', 'g');
      if t <> '' and t !~ '^(\+|00)[0-9]{8,15}$' then raise exception 'Please write the number with its country code, for example +34 600 123 456.'; end if;
      t := regexp_replace(t, '^00', '+');
    elsif t <> '' then
      t := regexp_replace(regexp_replace(t, '^(https?://)?(www\.)?instagram\.com/', '', 'i'), '^@|[/?].*$', '', 'g');
      if t !~ '^[A-Za-z0-9._]{1,30}$' then raise exception 'That does not look like an Instagram name.'; end if;
      t := 'https://www.instagram.com/' || t;
    end if;
    want := to_jsonb(t); was := to_jsonb(coalesce(case p_part when 'whatsapp' then v.contact_whatsapp else v.contact_instagram end, ''));
  elsif p_part = 'requests_to' then$b$);
select pg_temp.swap('admin_coliving_change', $a$      update public.venues set website = c.want #>> '{}' where id = c.venue_id;$a$,
  $b$      update public.venues set website = c.want #>> '{}' where id = c.venue_id;
    elsif c.part = 'whatsapp' then
      update public.venues set contact_whatsapp = nullif(c.want #>> '{}', '') where id = c.venue_id;
    elsif c.part = 'instagram' then
      update public.venues set contact_instagram = nullif(c.want #>> '{}', '') where id = c.venue_id;$b$);
select pg_temp.swap('admin_coliving_change', $a$when 'offer' then 'your offer'$a$,
  $b$when 'offer' then 'your offer' when 'whatsapp' then 'your WhatsApp number' when 'instagram' then 'your Instagram link'$b$);

-- The emails after paying say rooms, not opening hours.
select pg_temp.swap('send_owner_email', $a$p_kind in ('claim_received', 'approved_free',$a$, $b$p_kind in ('claim_received', 'payment_received', 'approved_verified', 'approved_free',$b$);
