"""Read only: names, towns and countries of colivings on public directories
that allow it, for our own market count (26 Dec 2026). Names only: no prices,
photos or words are taken. One page a second per site; a site is left at its
first refusal."""
import html, json, re, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
def get(u):
    time.sleep(1.1)
    return urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Nomadwise listing check)'}), timeout=60).read(9000000).decode('utf-8', 'replace')
def segs(h):
    t = re.sub(r'<(script|style|svg|noscript)\b.*?</\1>', ' ', h, flags=re.S)
    return [x for x in (re.sub(r'\s+', ' ', html.unescape(s)).strip() for s in re.split(r'<[^>]+>', t)) if x]
out = []
def rec(src, name, town, country, kind='', url=''):
    out.append([src, name.strip(), town.strip(), country.strip(), kind, url])
def db():
    for u in sorted(set(re.findall(r'<loc>(https://colivingdb\.com/country/[a-z-]+/)</loc>', get('https://colivingdb.com/sitemap.xml')))):
        h = get(u); c = u.split('/')[-2]
        names = {html.unescape(x['name']).strip(): x['url'] for g in re.findall(r'<script[^>]+ld\+json[^>]*>(.*?)</script>', h, re.S) for it in json.loads(g).get('@graph', []) if it.get('@type') == 'ItemList' for x in it['itemListElement']}
        s, got = segs(h), set()
        for i, x in enumerate(s):
            if x in names and x not in got:
                e = next((j for j in range(i + 1, min(i + 16, len(s))) if s[j] in ('Permanent', 'Pop-up', 'Festival')), None)
                if e is None: continue
                f = next((j for j in range(i + 1, e) if s[j] in ('from', 'On request')), None)
                rec('colivingDB', x, s[f - 1] if f and f - 1 > i else '', c, s[e], names[x]); got.add(x)
        for x in set(names) - got: rec('colivingDB', x, '', c, '?', names[x])
def fyc():
    seen = set()
    for u in re.findall(r'<loc>([^<]+)</loc>', get('https://findyourcoliving.com/sitemap-countries.xml')):
        h = get(u); c = u.split('/')[-1]
        parts = re.split(r'href="(?:https://findyourcoliving\.com)?(/coliving/[^"/]+/\d+)"', h)
        for k, body in zip(parts[1::2], parts[2::2]):
            s = [x for x in segs('<a ' + body[:9000])[:26] if x[:1] != '"' and 'class=' not in x]
            ad = next((x for x in s if x.count(',') >= 1 and not x.endswith('...') and len(x) < 160 and '|' not in x and 'rating' not in x), '')
            nm = next((x for x in s if x not in ('Featured',) and 'rating' not in x and x != ad), '')
            if k in seen and not ad: continue
            if (k, bool(ad)) in seen: continue
            seen.add(k); seen.add((k, bool(ad))); rec('FindYourColiving', nm, ad, c, '', k)
    for u in re.findall(r'<loc>[^<]*(/coliving/[^<]+)</loc>', get('https://findyourcoliving.com/sitemap-colivings.xml')):
        if u not in seen: rec('FindYourColiving', '', '', '', 'sitemap only', u)
def cc():
    for x in json.loads(get('https://coliving.community/spaces.json')):
        if not isinstance(x, dict): print('RES NOTE', str(x)[:300]); continue
        rec('coliving.community', x.get('name') or '', f"{x.get('lat')},{x.get('lon')}", x.get('country') or '', '', x.get('web') or '')
def mm():
    h = get('https://www.mapmelon.com/colivings')
    for k, b in re.findall(r'href="(/colivings/[a-z0-9-]+)"(.*?)</a>', h, re.S):
        s = segs('<a ' + b)
        rec('Mapmelon', s[0] if s else '', ' '.join(s[1:3]), '', '', k)
def cy():
    for p in range(1, 6):
        h = get('https://www.colivingcommunity.com/find-a-coliving?page=%d' % p); n = 0
        for g in re.findall(r'<script[^>]+ld\+json[^>]*>(.*?)</script>', h, re.S):
            for x in (json.loads(g).get('mainEntity') or {}).get('itemListElement', []) if '"ItemList"' in g else []:
                i = x['item']; a = i.get('address') or {}; n += 1
                rec('Coliving Community', i['name'], a.get('addressLocality') or '', a.get('addressCountry') or '', '', i.get('url') or '')
        if not n: break
def run(f):
    try: f()
    except Exception as e: print('RES STOPPED', f.__name__, repr(e)[:200])
with ThreadPoolExecutor(5) as ex: list(ex.map(run, (cc,)))
for r in out: print('RES REC ' + json.dumps(r, ensure_ascii=False))
