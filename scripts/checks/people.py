"""Read only: what homes' own public pages say about how many people a room
is for. PEOPLE holds page addresses. One page at a time per site, and a site
is left at its first refusal, human check or robots.txt no."""
import html, os, re, time, urllib.parse, urllib.request, urllib.robotparser
from concurrent.futures import ThreadPoolExecutor
UA = 'Mozilla/5.0 (Nomadwise listing check)'
W = re.compile(r"\b(persons?|people|pax|sleeps?|couples?|occupan\w+|guests?|adults?|personas?|hu[eé]spedes|pessoas?|persone|second guest|single use|per room|capacity|max)\b", re.I)
def get(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': UA}), timeout=40).read(4000000).decode('utf-8', 'replace')
def site(urls):
    out, host = [], urllib.parse.urlparse(urls[0])
    rp = urllib.robotparser.RobotFileParser()
    try: rp.parse(get(f'{host.scheme}://{host.netloc}/robots.txt').splitlines())
    except Exception: rp.parse([])
    for u in urls:
        if not rp.can_fetch('*', u): out.append(f'RES PAGE {u} NOT ALLOWED'); continue
        try: h = get(u)
        except Exception as e: out.append(f'RES PAGE {u} FAILED {str(e)[:60]}'); break
        if len(h) < 1500 or re.search(r'sgcaptcha|cf-chl|captcha-delivery', h[:3000]): out.append(f'RES PAGE {u} STOP human check'); break
        t = re.sub(r'<(script|style|svg|noscript)\b.*?</\1>', ' ', h, flags=re.S | re.I)
        t = re.sub(r'(\| )+', '| ', html.unescape(re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' | ', t))))
        out.append(f'RES PAGE {u} {len(t)}'); end, n, seen = -1, 0, set()
        for m in W.finditer(t):
            if m.start() < end: continue
            s = t[max(0, m.start() - 70):m.end() + 70]; end = m.end() + 70
            if s in seen: continue
            seen.add(s); n += 1; out.append('RES   ' + s)
            if n >= 14: break
        time.sleep(2)
    return out
by = {}
for u in os.environ['PEOPLE'].split(): by.setdefault(urllib.parse.urlparse(u).netloc, []).append(u)
with ThreadPoolExecutor(8) as ex:
    for o in ex.map(site, by.values()): print('\n'.join(o), flush=True)
