"""Read only: how a directory's list page is built. PAGES."""
import os, re, urllib.request
for u in os.environ['PAGES'].split():
    try: h = urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Nomadwise listing check)'}), timeout=40).read(6000000).decode('utf-8', 'replace')
    except Exception as e: print('RES', u, 'FAILED', str(e)[:90]); continue
    print('RES', u, len(h))
    for x in re.findall(r'<script[^>]+ld\+json[^>]*>(.*?)</script>', h, re.S)[:3]: print('RES LD', re.sub(r'\s+', ' ', x)[:900])
    L = re.findall(r'<loc>([^<]+)</loc>', h)
    if L: print('RES locs', len(L), L[:3], L[len(L)//2:len(L)//2+3])
    t = re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', '|', re.sub(r'<(script|style|svg)\b.*?</\1>', ' ', h, flags=re.S))); t = re.sub(r'(\| ?)+', '| ', t)
    if not L: print('RES TEXT', t[600:2600]); print('RES HREF', [x for x in dict.fromkeys(re.findall(r'href="([^"]+)"', h)) if 'coliving' in x][:25])
