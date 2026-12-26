"""Read only: every link on a page, with its words; and page addresses in its sitemap. PAGES = addresses."""
import os, re, html, time, urllib.request
def get(u):
    time.sleep(1.5)
    return urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Nomadwise listing check)'}), timeout=60).read(6000000).decode('utf-8', 'replace')
for u in os.environ['PAGES'].split():
    try: h = get(u)
    except Exception as e: print('RES', u, repr(e)[:100]); continue
    if u.endswith('.xml'): print('RES MAP', u, ' '.join(re.findall(r'<loc>([^<]+)</loc>', h))[:9000]); continue
    s = set()
    for a, b in re.findall(r'<a[^>]+href="([^"]+)"[^>]*>(.*?)</a>', h, re.S):
        s.add((html.unescape(a), re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', b)).strip()[:50]))
    print('RES ANCHORS', u, sorted(s))
