import json, re, time, urllib.request
def get(u):
    time.sleep(1.2)
    r = urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Nomadwise listing check)'}), timeout=60)
    return r.geturl(), r.read(3000000).decode('utf-8', 'replace')
u, h = get('https://coliving.community/data')
print('RES DATA', re.sub(r'\s+', ' ', h)[:4600])
for x in ('https://coliving.community/spaces.json',):
    u, t = get(x); d = json.loads(t)
    print('RES SHAPE', u, type(d).__name__, list(d)[:5] if isinstance(d, dict) else len(d), t[:900])
