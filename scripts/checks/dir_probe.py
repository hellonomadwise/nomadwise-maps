"""Read only: robots.txt, sitemaps and first words of public pages. PAGES."""
import os, re, urllib.request
UA = 'Mozilla/5.0 (Nomadwise listing check)'
def get(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': UA}), timeout=40).read(6000000).decode('utf-8', 'replace')
for u in os.environ['PAGES'].split():
    try: h = get(u)
    except Exception as e: print('RES', u, 'FAILED', str(e)[:90]); continue
    print('RES', u, len(h))
    if u.endswith('robots.txt'): print('RES ' + h[:1500].replace('\n', '\nRES ')); continue
    L = re.findall(r'<loc>([^<]+)</loc>', h)
    if L:
        pre = {}
        for x in L: k = '/'.join(x.split('/')[:5]); pre.setdefault(k, []).append(x)
        print('RES locs', len(L), sorted(((len(v), k, v[0]) for k, v in pre.items()), reverse=True)[:14])
    else:
        t = re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' ', re.sub(r'<(script|style)\b.*?</\1>', ' ', h, flags=re.S)))
        print('RES TEXT', t[:900])
