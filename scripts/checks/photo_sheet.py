"""Read only: a contact sheet of the photo choices of some spaces, one row
each, printed into the log as text. SPACES is part of the page address."""
import base64, hashlib, io, json, os, urllib.parse, urllib.request
from PIL import Image, ImageDraw
U, K = os.environ['SUPABASE_URL'].rstrip('/'), os.environ['SUPABASE_SERVICE_ROLE_KEY']
q = urllib.parse.quote(os.environ.get('SPACES', ''))
r = urllib.request.Request(f'{U}/rest/v1/venues?webflow_slug=like.*{q}*&website_status=eq.released'
                           '&select=webflow_slug,website_photo_candidates,website_photos&order=webflow_slug',
                           headers={'apikey': K, 'Authorization': 'Bearer ' + K})
rows = json.load(urllib.request.urlopen(r, timeout=60))
W, H = 230, 165
S = Image.new('RGB', (W * 10, (H + 16) * len(rows)), 'white')
d, seen = ImageDraw.Draw(S), {}
for y, v in enumerate(rows):
    d.text((4, y * (H + 16) + 2), v['webflow_slug'], fill='black')
    for x, c in enumerate((v['website_photo_candidates'] or [])[:10]):
        try:
            b = urllib.request.urlopen(c['uri'], timeout=40).read()
            i = Image.open(io.BytesIO(b)).convert('RGB')
            h = hashlib.md5(i.resize((16, 16)).tobytes()).hexdigest()[:6]
            i.thumbnail((W - 6, H - 4))
            S.paste(i, (x * W, y * (H + 16) + 16))
            on = c['uri'] in (v['website_photos'] or [])
            seen.setdefault(h, []).append((y, x))
            d.text((x * W + 4, y * (H + 16) + 20), f"{y}.{x + 1}{' ON' if on else ''}", fill='red', stroke_width=2, stroke_fill='white')
        except Exception as e:
            print('RES', y, x, str(e)[:80])
print('RES same', {h: p for h, p in seen.items() if len(p) > 1})
o = io.BytesIO(); S.save(o, 'JPEG', quality=72)
t = base64.b64encode(o.getvalue()).decode()
for i in range(0, len(t), 4000):
    print('PIC sheet', t[i:i + 4000])
