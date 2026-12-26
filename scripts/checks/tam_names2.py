import json, time, urllib.request, collections
for acc in ('application/json', 'text/html,application/xhtml+xml', '*/*'):
    time.sleep(1.5)
    r = urllib.request.urlopen(urllib.request.Request('https://coliving.community/spaces.json', headers={'User-Agent': 'Mozilla/5.0 (Nomadwise listing check)', 'Accept': acc}), timeout=60)
    t = r.read(3000000).decode('utf-8', 'replace'); d = json.loads(t)
    print('RES SHAPE', acc, dict(r.headers).get('Content-Disposition'), type(d).__name__, len(d), t[:200])
if isinstance(d, dict):
    print('RES KEYS', collections.Counter(k for x in d['spaces'] for k in x))
    for x in d['spaces']: print('RES CC ' + json.dumps([x.get('urn'), x.get('oper'), x.get('lat'), x.get('lon'), x.get('id')]))
else:
    for x in d: print('RES CC ' + json.dumps(x))
