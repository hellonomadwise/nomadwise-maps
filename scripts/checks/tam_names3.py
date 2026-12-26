"""Read only: the country and town of homes on Mapmelon that its country pages leave out."""
import html, json, os, re, time, urllib.request
for k in open(os.path.join(os.path.dirname(__file__), 'mm_list.txt')).read().split():
    time.sleep(1.1)
    try: h = urllib.request.urlopen(urllib.request.Request('https://www.mapmelon.com/colivings/' + k, headers={'User-Agent': 'Mozilla/5.0 (Nomadwise listing check)'}), timeout=60).read(3000000).decode('utf-8', 'replace')
    except urllib.error.HTTPError as e:
        print('RES GONE', k, e.code)
        if e.code in (403, 429): break
        continue
    c = re.search(r'/countries/([a-z-]+)"', h); a = re.search(r'"address":(\{[^}]*\})', h); n = re.search(r'<title>(.*?)</title>', h, re.S)
    print('RES MM ' + json.dumps([k, c.group(1) if c else '', a.group(1)[:300] if a else '', html.unescape(n.group(1))[:120] if n else ''], ensure_ascii=False))
