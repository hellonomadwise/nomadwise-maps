-- Migration 440: the tools coliving homes are added with (24 Dec 2026).
-- Already in the database; kept here so they are not lost.
--
-- coliving_home_add: one home from its own website, with its rooms.
-- coliving_outsite_add: the same for Outsite, from the page it writes for
--   readers (outsite.co/locations/<home>.md), kept in coliving_intake.
-- coliving_photo_sheet: every photo of the waiting homes, to be looked at
--   by eye before a home is approved.
-- coliving_tool_js: lays out every photo on a home's own website.
create table if not exists public.coliving_intake (
  key text primary key, data jsonb not null, at timestamptz not null default now());
alter table public.coliving_intake enable row level security;
revoke all on public.coliving_intake from anon, authenticated;

CREATE OR REPLACE FUNCTION public.coliving_home_add(p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c coliving_candidates%rowtype; g jsonb; vid uuid; r jsonb; nm text; k text; n int := 0; t jsonb;
begin
  select * into c from coliving_candidates where name = p->>'cand';
  if c.id is null then raise exception 'no such home: %', p->>'cand'; end if;
  if c.stage = 'turned_down' then raise exception '% was turned down', c.name; end if;
  g := coalesce(p->'google', c.facts->'google', '{}'::jsonb);
  if g->>'lat' is null then raise exception '%: no position yet', c.name; end if;
  if coalesce(g->>'status','') = 'CLOSED_PERMANENTLY' then raise exception '%: closed on Google', c.name; end if;
  if jsonb_array_length(p->'photos') < 4 then raise exception '%: at least four photos', c.name; end if;
  if jsonb_array_length(p->'rooms') < 1 then raise exception '%: no rooms', c.name; end if;
  nm := coalesce(p->>'name', c.name);
  vid := c.venue_id;
  if vid is null then
    insert into venues (name, type, city, neighbourhood, country, lat, lng, google_place_id, website, website_photos,
                        source, status, created_by, website_status, website_slug_override, website_location_override)
    values (nm, 'coliving', p->>'city', p->>'area', c.country, (g->>'lat')::float8, (g->>'lng')::float8,
            case when exists (select 1 from venues x where x.google_place_id = g->>'id') then null else g->>'id' end,
            coalesce(p->>'website', c.website), p->'photos', 'coliving', 'verified',
            '22617163-b4ff-4a28-a35c-81e48be9db40', 'queued', p->>'slug', null)
    returning id into vid;
  else
    update venues set name = nm, city = p->>'city', neighbourhood = p->>'area', website_photos = p->'photos',
           website = coalesce(p->>'website', website), website_prepared = null where id = vid and website_status = 'queued';
    if not found then raise exception '%: its page is past approval', c.name; end if;
  end if;
  insert into coliving_homes (venue_id, preview_key, address, area, min_stay_days, stay_note, bedrooms, bathrooms, about,
                              included, shared, source_name, checked_on, price_note)
  values (vid, coliving_slug(nm), p->>'address', p->>'area', (p->>'min_stay')::int, p->>'stay_note', (p->>'bedrooms')::int,
          (p->>'bathrooms')::int, p->>'about', coalesce(p->'included','[]'), coalesce(p->'shared','[]'), p->>'source', current_date, p->>'price_note')
  on conflict (venue_id) do update set address = excluded.address, area = excluded.area, min_stay_days = excluded.min_stay_days,
     stay_note = excluded.stay_note, bedrooms = excluded.bedrooms, bathrooms = excluded.bathrooms, about = excluded.about,
     included = excluded.included, shared = excluded.shared, source_name = excluded.source_name, checked_on = excluded.checked_on,
     price_note = excluded.price_note, updated_at = now();
  update coliving_rooms set status = 'removed' where venue_id = vid
     and ref <> all (select x->>'ref' from jsonb_array_elements(p->'rooms') x);
  for r in select * from jsonb_array_elements(p->'rooms') loop
    insert into coliving_rooms (venue_id, ref, name, size_m2, price, currency, per, bathroom, free_from, source_url, status, checked_at, photos)
    values (vid, r->>'ref', r->>'name', (r->>'size')::numeric, (r->>'price')::numeric, coalesce(r->>'cur','EUR'), coalesce(r->>'per','month'),
            r->>'bath', (r->>'free')::date, coalesce(r->>'url', p->>'rooms_url', p->>'website', c.website), 'live', now(), coalesce(r->'photos','[]'))
    on conflict (venue_id, ref) do update set name = excluded.name, size_m2 = excluded.size_m2, price = excluded.price,
      currency = excluded.currency, per = excluded.per, bathroom = excluded.bathroom, free_from = excluded.free_from,
      source_url = excluded.source_url, status = 'live', checked_at = now(), photos = excluded.photos;
    n := n + 1;
  end loop;
  t := c.ticks;
  for k in select jsonb_object_keys(coalesce(p->'yes','{}'::jsonb)) loop
    t := t || jsonb_build_object(k, jsonb_build_object('is','yes','why',p->'yes'->>k,'by','second read','url',p->>'rooms_url'));
  end loop;
  update coliving_candidates set venue_id = vid, ticks = t, stage = 'approved', decided_at = now(),
         note = coalesce(p->>'note', note) where id = c.id;
  return nm || ': ' || n || ' rooms, ' || jsonb_array_length(p->'photos') || ' photos';
end $function$
;
CREATE OR REPLACE FUNCTION public.coliving_outsite_add(p_slug text, p_out text, p_city text, p_area text, p_address text, p_photos integer[], p_about text, p_included jsonb, p_shared jsonb, p_bedrooms integer DEFAULT NULL::integer, p_page_pin boolean DEFAULT false)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare i jsonb; c coliving_candidates%rowtype; l text; f text[]; rooms jsonb := '[]'; nm text; d text; ph jsonb; pr numeric; lo numeric; cur text; pay jsonb; low text;
begin
  select data into i from coliving_intake where key = 'outsite/'||p_slug;
  select * into c from coliving_candidates where website = 'https://www.outsite.co/locations/'||p_slug;
  for l in select regexp_split_to_table(i->>'md', E'\n') loop
    if l !~ '^\| .*\| Private Room' or l ~* 'members only|dorm|studio \|' then continue; end if;
    f := array(select btrim(x) from unnest(string_to_array(btrim(l,'| '), '|')) x);
    select r->>'d', (select jsonb_agg(z) from (select z from jsonb_array_elements(r->'p') z limit 3) q) into d, ph
      from jsonb_array_elements(i->'rooms') r where btrim(r->>'name') = f[1] limit 1;
    d := coalesce(d,'');
    cur := right(f[8],3); pr := replace(split_part(f[8],' ',1),',','')::numeric;
    lo := least(lo, replace(split_part(f[6],' ',1),',','')::numeric);
    if p_slug ~ '^(austin|boulder)' then nm := f[1]||' room'; else nm := replace(upper(left(f[1],1))||lower(substr(f[1],2)),' ac ',' AC '); end if;
    if d ~* 'desk' then nm := nm || case when nm ~ ' with ' then ' and a desk' else ' with a desk' end; end if;
    rooms := rooms || jsonb_build_array(jsonb_build_object('ref', coliving_slug(f[1]), 'name', nm, 'size', nullif(regexp_replace(f[5],'[^0-9.]','','g'),''),
      'price', pr, 'per','month','cur',cur,'bath', case when f[2] ~* 'private bathroom' or f[1]||d ~* 'ensuite' then 'private' else 'shared' end, 'photos', coalesce(ph,'[]'::jsonb)));
  end loop;
  low := case cur when 'EUR' then '€' when 'USD' then '$' else cur||' ' end || lo::int;
  pay := jsonb_build_object('cand', c.name, 'city', p_city, 'area', p_area, 'slug', p_out, 'address', p_address, 'source','outsite.co','website',c.website,'rooms_url',c.website,
    'min_stay', 2, 'bedrooms', p_bedrooms, 'about', p_about, 'included', p_included, 'shared', p_shared,
    'price_note', 'These are Outsite''s standard prices for a month in one room. The price for your dates can be lower or higher. A night costs from '||low||'. You do not need a membership to book, and Outsite members pay less.',
    'photos', (select jsonb_agg(i->'photos'->x order by o) from unnest(p_photos) with ordinality t(x,o)), 'rooms', rooms,
    'yes', jsonb_build_object('monthly','Monthly prices on its own page','prices','Prices and photos of every room type','coworking','Dedicated workspace in the house','shared','Shared kitchen listed'));
  if p_page_pin then pay := pay || jsonb_build_object('google', jsonb_build_object('lat', i->>'lat','lng', i->>'lng')); end if;
  return coliving_home_add(pay);
end $function$
;
CREATE OR REPLACE FUNCTION public.coliving_photo_sheet(p_from integer DEFAULT 0, p_n integer DEFAULT 4, p_live boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(x), '[]'::jsonb) from (
    select jsonb_build_object('n', v.name, 'p', v.website_photos,
      'r', (select jsonb_agg(jsonb_build_object('n', left(r.name, 40), 'p', r.photos) order by r.price) from coliving_rooms r where r.venue_id = v.id and r.status = 'live')) x
    from venues v join coliving_homes h on h.venue_id = v.id
    where v.type = 'coliving' and v.name not like 'Haaus%' and (case when p_live then v.website_status = 'released' else v.website_status = 'queued' and v.website_approved_at is null end)
    order by v.name offset p_from limit least(p_n, 12)) t
$function$
;
CREATE OR REPLACE FUNCTION public.coliving_tool_js()
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
select $js$window.pics=async(paths,min=900,W=178)=>{const M=new Map();for(const p of paths){let t='';try{t=p?await fetch(p).then(r=>r.text()):document.documentElement.outerHTML}catch(e){continue}
t=t.replace(/\\\//g,'/').replace(/&amp;/g,'&').replace(/\\u002F/g,'/');
for(const m of t.matchAll(/(?:https?:)?\/{1,2}?[^"'()\s<>\\,]+?\.(?:jpe?g|png|webp|avif)(?:\?[^"'()\s<>\\,]*)?/gi)){let u=m[0];try{u=new URL(u,location.href).href}catch(e){continue}
if(/logo|icon|flag|favicon|map_|avatar|badge|emoji/i.test(u))continue;let k=u;
const w=/^(https:\/\/static\.wixstatic\.com\/media\/[^\/]+)/.exec(u);if(w)k=w[1];
else k=u.replace(/-\d{2,4}x\d{2,4}(?=\.\w+(\?|$))/,'').replace(/-scaled(?=\.\w+(\?|$))/,'');
if(/squarespace-cdn|cdn\.shopify/.test(k))k=k.replace(/\?.*$/,'')+'?format=1500w';
const b=k.replace(/\?.*$/,'').replace(/\.(webp|avif|png|jpe?g)$/i,'');if(!M.has(b))M.set(b,[k,u])}}
const L=[];await Promise.all([...M.values()].slice(0,170).map(async a=>{for(const u of a){const s=await new Promise(z=>{const i=new Image();i.onload=()=>z([i.naturalWidth,i.naturalHeight]);i.onerror=()=>z(null);i.src=u;setTimeout(()=>z(null),15000)});
if(s){if(s[0]>=min&&s[1]>=min*.45)L.push([u,s[0]+'x'+s[1]]);break}}}));
L.sort((a,b)=>a[0]<b[0]?-1:1);window.__P=L.map(x=>x[0]);
document.body.innerHTML='<div style="background:#fff;color:#000;font:11px Arial;position:absolute;left:0;top:0;width:100%;z-index:99999">'+L.map((x,i)=>'<div style="display:inline-block;width:'+W+'px;margin:2px;vertical-align:top"><img src="'+x[0]+'" style="width:'+W+'px;height:'+Math.round(W*.66)+'px;object-fit:cover;display:block"><b>'+i+'</b> '+x[1]+' '+decodeURIComponent(x[0].split('/').pop()).slice(-26)+'</div>').join('')+'</div>';
window.scrollTo(0,0);await new Promise(z=>setTimeout(z,1500));return L.length+' photos of '+M.size};
window.links=async()=>[...new Set([...document.querySelectorAll('a[href]')].map(a=>a.href.split('#')[0]).filter(h=>h.startsWith(location.origin)))].slice(0,60).map(h=>h.replace(location.origin,''));'ok'$js$::text
$function$
;

revoke execute on function public.coliving_home_add(jsonb) from public, anon, authenticated;
revoke execute on function public.coliving_outsite_add(text, text, text, text, text, integer[], text, jsonb, jsonb, integer, boolean) from public, anon, authenticated;
-- The two that a browser calls are open only while homes are being added:
--   grant execute on function public.coliving_photo_sheet(integer, integer, boolean) to anon;
--   grant execute on function public.coliving_tool_js() to anon;
revoke execute on function public.coliving_photo_sheet(integer, integer, boolean) from public, anon, authenticated;
revoke execute on function public.coliving_tool_js() from public, anon, authenticated;
