-- Coliving homes get their own address, nomadwise.io/coliving/<slug>
-- (Jonathan, 23 Dec 2026), and their own Webflow collection. Every link
-- keeps the old address until sync_settings 'coliving_address' says the
-- new pages are live, so nothing points at a page that is not there yet.
alter table public.coliving_homes
  add column if not exists webflow_item_id text,
  add column if not exists webflow_hash text,
  add column if not exists webflow_photo_hash text,
  add column if not exists webflow_synced_at timestamptz,
  add column if not exists webflow_live_at timestamptz;

insert into public.sync_settings (key, value) values ('coliving_address', '{"live": false}'::jsonb)
on conflict (key) do nothing;

-- The page address of a space or home, from its slug.
create or replace function public.space_url(p_slug text)
returns text language sql stable security definer set search_path to 'public' as $f$
  select 'https://www.nomadwise.io/' ||
    case when coalesce((select (value->>'live')::boolean from sync_settings where key = 'coliving_address'), false)
          and exists (select 1 from venues where webflow_slug = p_slug and type = 'coliving')
         then 'coliving/' else 'coworking/' end || p_slug;
$f$;
grant execute on function public.space_url(text) to anon, authenticated, service_role;

-- Emails, WhatsApp texts and the control centre use it.
do $do$
declare r record; d text; n text;
begin
  for r in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where s.nspname = 'public' and p.prokind = 'f'
              and p.proname in ('admin_outreach_preview','admin_reopen_contact','enquiry_space_email','enquiry_whatsapp_text',
                                'owner_monthly_group_model','owner_monthly_model','owner_page_url','page_live_email',
                                'product_page_url','send_enquiry','site_chat_venue_line','listing_slug','site_chat_send')
  loop
    d := pg_get_functiondef(r.oid); n := d;
    if r.proname = 'listing_slug' then
      n := replace(n, 'nomadwise\.io/coworking/', 'nomadwise\.io/(?:coworking|coliving)/');
    elsif r.proname = 'site_chat_send' then
      n := replace(n, $a$split_part(lower(coalesce(p_page, '')), '/coworking/', 2)$a$,
                      $b$split_part(replace(lower(coalesce(p_page, '')), '/coliving/', '/coworking/'), '/coworking/', 2)$b$);
    elsif r.proname = 'site_chat_venue_line' then
      n := replace(n, $a$'page: https://www.nomadwise.io/coworking/' || v.webflow_slug$a$, $b$'page: ' || public.space_url(v.webflow_slug)$b$);
    else
      n := regexp_replace(n, $a$'https://www\.nomadwise\.io/coworking/' \|\| (coalesce\(v\.webflow_slug, ''\)|\w+\.webflow_slug)$a$,
                          'public.space_url(\1)', 'g');
    end if;
    if n = d and position('space_url' in d) = 0 and position('coliving' in d) = 0 then
      raise exception 'nothing changed in %', r.proname;
    end if;
    if n <> d then execute n; end if;
  end loop;
end $do$;

-- The box and pins on city pages: a live home says its own address.
do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.coliving_list'::regproc);
  if position($q$'u',$q$ in d) = 0 then
    n := replace(d, $a$           'k', h.preview_key,$a$,
$b$           'u', case when v.website_status = 'released' and coalesce((select (value->>'live')::boolean from public.sync_settings where key = 'coliving_address'), false)
                     then '/coliving/' || lower(v.webflow_slug) end,
           'k', h.preview_key,$b$);
    if n = d then raise exception 'coliving_list not changed'; end if;
    execute n;
  end if;
  -- The nearest cafe or coworking page in the same country: the home's own
  -- page shows the same partner banners as that page.
  d := pg_get_functiondef('public.coliving_page'::regproc);
  if position($q$'near',$q$ in d) = 0 then
    n := replace(d, $a$      'source', h.source_name,$a$,
$b$      'near', (select o.webflow_slug from public.venues o
                where o.type in ('cafe', 'coworking') and o.website_status = 'released' and o.webflow_slug is not null
                  and o.lat is not null and o.lng is not null
                  and split_part(o.webflow_slug, '-', 1) = split_part(coalesce(v.webflow_slug, v.website_prepared ->> 'slug', ''), '-', 1)
                order by (o.lat - v.lat) ^ 2 + ((o.lng - v.lng) * cos(radians(v.lat))) ^ 2 limit 1),
      'source', h.source_name,$b$);
    if n = d then raise exception 'coliving_page not changed'; end if;
    execute n;
  end if;
end $do$;
