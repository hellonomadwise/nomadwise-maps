"""Read only: the picture addresses on a home's own public pages, in page
order with the nearest heading. PAGES holds the addresses."""
import html, os, re, urllib.parse, urllib.request
for p in os.environ['PAGES'].split()[:12]:
    try:
        q = urllib.request.Request(p, headers={'User-Agent': 'Mozilla/5.0 (Nomadwise photo check)'})
        h = urllib.request.urlopen(q, timeout=60).read().decode('utf-8', 'replace')
    except Exception as e:
        print('RES', p, str(e)[:90]); continue
    head, seen = '', set()
    host = urllib.parse.urlparse(p).netloc.replace('www.', '')
    print('RES LINKS', ' '.join(sorted({urllib.parse.urljoin(p, x).split('#')[0].split('?')[0] for x in re.findall(r'<a[^>]+href=["\']([^"\']+)', h) if host in urllib.parse.urljoin(p, x)}))[:1800])
    print('RES PAGE', p, len(h))
    if len(h) < 1500 or re.search(r'sgcaptcha|cf-chl|captcha-delivery', h[:3000]):
        print('RES STOP: this looks like a human check or a block. Do not ask this site again.', h[:300]); break
    t = re.sub(r'<(script|style|svg|noscript)\b.*?</\1>', ' ', h, flags=re.S | re.I)
    t = html.unescape(re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', ' | ', t)))
    t = re.sub(r'(\| )+', '| ', t)
    for i in range(0, min(len(t), 14000), 1500):
        print('RES TEXT', t[i:i + 1500])
    for m in re.finditer(r'<h[1-5][^>]*>(.*?)</h[1-5]>|((?:https?:)?//[^\s"\'()<>\\]+?\.(?:jpe?g|png|webp)|(?<=["\', (])/?[\w%.-]+(?:/[\w%.-]+)+\.(?:jpe?g|png|webp|avif))', h, re.S | re.I):
        if m[1] is not None:
            head = re.sub(r'<[^>]+>|\s+', ' ', m[1]).strip()[:60]; continue
        u = urllib.parse.urljoin(p, m[2])
        k = re.sub(r'-\d+x\d+(?=\.\w+$)', '', u)
        if k in seen: continue
        seen.add(k); print('RES', f'[{head}]', k)
