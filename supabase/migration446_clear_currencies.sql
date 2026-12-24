-- Migration 446: every price says which money it is (Jonathan, 24 Dec
-- 2026: "Office from $790.000 a month" in Medellin is Colombian pesos,
-- and reads as dollars; "all currencies should be clear"). Safe to run
-- twice.
--   * The words of the space's own website stay in venue_products
--     (price_label, details): the price check compares with them.
--   * What a visitor reads is made from them by a trigger: label_clear
--     and details_clear. "790,000 COP", "1,200 AUD + GST", "US$82" for
--     dollars outside the United States. Pounds and euros keep their
--     signs. An amount is never changed or converted.

-- a number as every price on the site is written: 1390000 -> 1,390,000
create or replace function public.number_clear(n text)
returns text language plpgsql immutable set search_path to 'public' as $$
declare t text := regexp_replace(n, '[\s\u00a0\u202f]+', ' ', 'g'); w text; d text;
begin
  if t ~ '^\d{1,3}([., ]\d{3})+$' then w := regexp_replace(t, '\D', '', 'g');
  elsif t ~ '^[\d, ]+\.\d{1,2}$' then w := regexp_replace(split_part(t, '.', 1), '\D', '', 'g'); d := split_part(t, '.', 2);
  elsif t ~ '^[\d. ]+,\d{1,2}$' then w := regexp_replace(split_part(t, ',', 1), '\D', '', 'g'); d := split_part(t, ',', 2);
  elsif t ~ '^\d+$' then w := t;
  else return n; end if;
  if length(w) > 15 then return n; end if;
  return to_char(w::numeric, 'FM999,999,999,999,999') || case when d is null or d in ('0', '00') then '' else '.' || rpad(d, 2, '0') end;
end $$;

-- Every price inside a text says which money it is. "$" stays for US
-- dollars in the United States and is "US$" elsewhere; pounds and euros
-- keep their signs; every other currency is the number and its code,
-- "790,000 COP". The amount is never changed or converted.
create or replace function public.money_clear(p text, p_cur text, p_country text)
returns text language plpgsql immutable set search_path to 'public' as $$
declare
  t   text := p;
  cur text := upper(btrim(coalesce(p_cur, '')));
  sym text;
  num constant text := '(\d(?:[\d.,]|[ \u00a0\u202f](?=\d{3}(?!\d)))*\d|\d)';
  big constant text := '(\s?(?:k|mill?)\M|\+{1,2}(?=\s|$))?';
  m   text[];
begin
  if t is null or t !~ '\d' or cur = '' then return t; end if;
  t := regexp_replace(t, '(\d)/-', '\1', 'g');
  -- US dollars named as such, whatever the space's own currency
  t := regexp_replace(t, '(?<![A-Za-z])(?:US)?\$\s*' || num || '\s*USD\M', 'US$\1', 'g');
  if cur = 'GBP' then return t; end if;
  -- "2.500 €" -> "€2,500"
  if cur = 'EUR' then
    t := regexp_replace(t, '(\d+)/(\d+)\s*(?:€|EUR\M)', '€\1/€\2', 'g');
    t := regexp_replace(t, '(?<![\d.,])' || num || '\s*(?:€|EUR\M)', '€\1', 'g');
    t := regexp_replace(t, '(?:€|\mEUR)\s+(?=\d)', '€', 'g');
    for m in select distinct regexp_matches(t, '€' || num || '(?!\s?k\M)', 'g') loop
      if public.number_clear(m[1]) <> m[1] then
        t := regexp_replace(t, '€' || replace(m[1], '.', '\.') || '(?![\d]|[.,]\d)', '€' || public.number_clear(m[1]), 'g');
      end if;
    end loop;
    return t;
  end if;
  if cur = 'USD' then
    if p_country is distinct from 'United States' then t := regexp_replace(t, '(?<![A-Za-z])\$\s*(?=\d)', 'US$', 'g');
    else t := regexp_replace(t, '\$\s+(?=\d)', '$', 'g'); end if;
    return t;
  end if;
  sym := case cur
    when 'COP' then '(?:(?:COP|COL)\s?)?\$|COP' when 'MXN' then '(?:(?:MXN?|MEX)\s?)?\$|MXN' when 'TWD' then 'NT\s?\$|\$|TWD|NTD'
    when 'AUD' then 'AU?\$|\$|AUD' when 'CAD' then 'CA?\$|\$|CAD' when 'NZD' then 'NZ\$|\$|NZD' when 'SGD' then 'S\$|\$|SGD'
    when 'HKD' then 'HK\$|\$|HKD' when 'INR' then '₹|Rs\.?|INR' when 'LKR' then 'Rs\.?|LKR' when 'THB' then '฿|THB|BHT|baht'
    when 'IDR' then 'Rp\.?|IDR' when 'MYR' then 'RM|MYR' when 'VND' then 'đ|₫|VND' when 'HUF' then 'Ft|HUF' when 'ZAR' then 'R|ZAR'
    when 'DKK' then 'kr\.?|DKK' when 'SEK' then 'kr\.?|SEK' when 'NOK' then 'kr\.?|NOK' when 'TRY' then '₺|TL|TRY' when 'PHP' then '₱|PHP'
    when 'KRW' then '₩|KRW' when 'JPY' then '¥|JPY' when 'CZK' then 'Kč|CZK' when 'PLN' then 'zł|PLN' when 'BRL' then 'R\$|BRL'
    when 'ILS' then '₪|ILS' when 'AED' then 'AED|Dhs?' else null end;
  if sym is null then
    if cur !~ '^[A-Z]{3}$' then return t; end if;
    sym := case when cur in ('ARS', 'CLP', 'UYU') then '\$|' else '' end || cur;
  end if;
  -- sign first ("RM30", "$42.000", "$340 MXN"), then sign last ("1 692 kr.")
  t := regexp_replace(t, '(?<![A-Za-z\d])(?<!\d )(?:' || sym || ')\s*' || num || big || '(?:\s*' || cur || '\M)?', '\1\2 ' || cur || ' ', 'g');
  t := regexp_replace(t, '(?<![\d.,])' || num || big || '\s*(?:' || sym || ')(?![A-Za-záéíóúü])', '\1\2 ' || cur || ' ', 'g');
  for m in select distinct regexp_matches(t, '(?<![\d.,])' || num || '(?=(?:\+{1,2})? ' || cur || '\M)', 'g') loop
    if public.number_clear(m[1]) <> m[1] then
      t := regexp_replace(t, '(?<![\d.,])' || replace(m[1], '.', '\.') || '(?=(?:\+{1,2})? ' || cur || '\M)', public.number_clear(m[1]), 'g');
    end if;
  end loop;
  t := regexp_replace(t, cur || '\s+(?=[,.;:)]|$)', cur, 'g');
  t := regexp_replace(t, cur || '\s(?=/)', cur, 'g');
  return btrim(regexp_replace(t, '[ \u00a0]{2,}', ' ', 'g'));
end $$;

-- The label of a price: the same, in English, and without the "/month"
-- its details already say (the page writes that itself).
create or replace function public.price_label_clear(p text, p_cur text, p_country text, p_details jsonb)
returns text language plpgsql immutable set search_path to 'public' as $$
declare
  t   text := btrim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g'));
  cur text := upper(btrim(coalesce(p_cur, '')));
  det text := lower(coalesce(p_details ->> 0, '') || ' | ' || coalesce(p_details ->> 1, ''));
  u   record;
begin
  if t = '' or t !~ '\d' then return p; end if;
  -- the space's own language
  t := regexp_replace(t, 'áfával együtt', 'incl. VAT', 'gi');
  t := regexp_replace(t, '\máfa\M|\mIVA\M|\mmoms\M|\mMwSt\M\.?|\mbtw\M', 'VAT', 'gi');
  t := regexp_replace(t, '\mzzgl\M\.?', '+', 'gi');
  t := regexp_replace(t, '\mex\M\.? VAT', 'ex. VAT', 'gi');
  t := regexp_replace(t, ',-(?=\s|$)', '', 'g');
  if t ~* '-t[óo]l\M' then t := 'From ' || regexp_replace(t, '-t[óo]l\M', '', 'gi'); end if;
  t := regexp_replace(t, '^Ab (?=\d|€)', 'From ', 'i');
  t := regexp_replace(t, '^mdl\.?\s*(fra\s*)?', case when t ~* '^mdl\.?\s*fra' then 'From ' else '' end, 'i');
  t := regexp_replace(t, '(?:por|/)\s*(?:mes|mês|Monat)\M', '/month', 'gi');
  t := regexp_replace(t, '(?:por|/)\s*(?:hora|óra|Stunde|ώρα)\M|(?<=\d ?€ )Hora\M', '/hour', 'gi');
  t := regexp_replace(t, '(?:por|/)\s*(?:d[ií]a)\M', '/day', 'gi');
  t := regexp_replace(t, '\s*passe diário', '', 'gi');
  t := regexp_replace(t, '\s*(?:por|/)\s*minuto\M', ' a minute', 'gi');
  t := regexp_replace(t, '\s*\m(?:hour|month)\s*\*', '', 'gi');
  t := regexp_replace(t, '\s+month\s*/\s*seat\M', '/seat', 'gi');
  t := regexp_replace(t, '\s*/\s*pp\M', ' pp', 'gi');
  t := regexp_replace(t, '^(?:starting|starts) (?:at|from)\M|^from around\M|^starting(?= \D?\d)', 'From', 'i');
  t := public.money_clear(t, cur, p_country);
  -- a price that never said its money
  if cur = 'EUR' and t !~ '€|EUR' then t := regexp_replace(t, '(\d)', '€\1');
  elsif cur = 'GBP' and t !~ '£|GBP' then t := regexp_replace(t, '(\d)', '£\1');
  elsif cur ~ '^[A-Z]{3}$' and cur not in ('EUR', 'GBP', 'USD') and position(cur in t) = 0 and t !~ 'US\$' then
    t := regexp_replace(t, '(\d[\d.,]*)', '\1 ' || cur);
    t := public.money_clear(t, cur, p_country);
  end if;
  -- "/month" where the details say "per month"
  if t !~* '\d\s*/?\s*(?:hour|hr|day)\M.*\m(?:or|and)\M' then
  for u in select * from (values ('month', 'months?|mo|monthly|pcm'), ('hour', 'hours?|hr|h'), ('day', 'day'), ('week', 'week')) as x(k, w) loop
    if det ~ ('\mper ' || u.k || '\M') or (u.k = 'month' and det ~ '\mmonthly\M') then
      t := regexp_replace(t, '\s*(?:/|\mper\M|\man?\M|\mfor a\M)\s*(?:calendar )?(?:' || u.w || ')\M\.?', '', 'gi');
      if u.k = 'month' then t := regexp_replace(t, '\s+(?:pcm|monthly)$', '', 'i'); end if;
    end if;
  end loop;
  end if;
  t := regexp_replace(t, '\s*\+\s*(?=(VAT|GST|taxes)\M|\d+%)', ' + ', 'gi');
  t := regexp_replace(t, '([A-Z]{3})(?=\()', '\1 ', 'g');
  t := regexp_replace(t, '\s*/\s*(?:half day|person|seat|desk|year|minute)\M', ' per ' || coalesce(lower(substring(t from '(?i)/\s*(half day|person|seat|desk|year|minute)\M')), ''), 'i');
  return btrim(regexp_replace(t, '\s{2,}', ' ', 'g'), ' /*');
end $$;

alter table public.venue_products
  add column if not exists label_clear text,
  add column if not exists details_clear jsonb;

create or replace function public.venue_products_clear()
returns trigger language plpgsql set search_path to 'public' as $$
declare land text;
begin
  select country into land from public.venues where id = new.venue_id;
  new.label_clear := nullif(public.price_label_clear(new.price_label, new.currency, land, new.details), '');
  new.details_clear := case when jsonb_typeof(new.details) = 'array' then
    (select coalesce(jsonb_agg(public.money_clear(d, new.currency, land) order by i), '[]'::jsonb)
       from jsonb_array_elements_text(new.details) with ordinality as x(d, i)) end;
  return new;
exception when others then
  -- never in the way of a price being saved: the page falls back to its own words
  new.label_clear := null; new.details_clear := null;
  return new;
end $$;
drop trigger if exists venue_products_clear on public.venue_products;
create trigger venue_products_clear before insert or update of price_label, currency, details, venue_id
  on public.venue_products for each row execute function public.venue_products_clear();
update public.venue_products set price_label = price_label where id is not null;

-- the pages read the clear words
do $do$
declare d text; f text; n int;
begin
  foreach f in array array['page_prices', 'page_nearby', 'page_nearby_plus'] loop
    d := pg_get_functiondef(('public.' || f)::regproc);
    continue when position('label_clear' in d) > 0;
    if position('''label'', p.price_label' in d) = 0 or position('''details'', coalesce(p.details, ''[]''::jsonb)' in d) = 0 then
      raise exception '% has changed', f;
    end if;
    d := replace(d, '''label'', p.price_label', '''label'', coalesce(p.label_clear, p.price_label)');
    d := replace(d, '''details'', coalesce(p.details, ''[]''::jsonb)', '''details'', coalesce(p.details_clear, p.details, ''[]''::jsonb)');
    d := replace(d, 'then nullif(btrim(coalesce(p.extra->>''original_label'', '''')), '''') end',
                    'then public.money_clear(nullif(btrim(coalesce(p.extra->>''original_label'', '''')), ''''), p.currency, ''United States'') end');
    execute d;
  end loop;
  d := pg_get_functiondef('public.location_spaces'::regproc);
  if position('label_clear' in d) = 0 then
    if position('select p.price_label, p.starting_from' in d) = 0 then raise exception 'location_spaces has changed'; end if;
    execute replace(d, 'select p.price_label, p.starting_from', 'select coalesce(p.label_clear, p.price_label) as price_label, p.starting_from');
  end if;
end $do$;

-- the notes of the coliving homes that price in US dollars
update public.coliving_homes h
   set price_note = regexp_replace(price_note, '(?<![A-Za-z])\$(?=\d)', 'US$', 'g'),
       stay_note  = regexp_replace(stay_note, '(?<![A-Za-z])\$(?=\d)', 'US$', 'g')
 where (price_note ~ '(?<![A-Za-z])\$\d' or stay_note ~ '(?<![A-Za-z])\$\d')
   and exists (select 1 from public.coliving_rooms r where r.venue_id = h.venue_id and r.currency = 'USD')
   and not exists (select 1 from public.coliving_rooms r where r.venue_id = h.venue_id and r.currency <> 'USD');
