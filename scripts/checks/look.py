"""Read only: lays out pictures from a home's own site in one sheet, printed
into the log as text, so photos can be chosen when no browser is at hand.
URLS holds the picture addresses, separated by spaces."""
import base64, io, os, urllib.request
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw
us = os.environ['URLS'].split()
# First word CORNER: only the bottom right corner of each picture, enlarged. A
# small four-point star there means an AI tool was used: fine on a real room, not on an invented one.
CORNER = us[0] == 'CORNER'
# First word BIG: up to six pictures, three times as large, to look at closely.
BIG = us[0] == 'BIG'
us = us[CORNER or BIG:][:6 if BIG else 60]
W, H, N = (900, 630, 2) if BIG else (300, 210, 6)
def get(u):
    try:
        q = urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Nomadwise photo check)'})
        return Image.open(io.BytesIO(urllib.request.urlopen(q, timeout=60).read())).convert('RGB')
    except Exception as e:
        return str(e)[:90]
S = Image.new('RGB', (W * N, H * -(-len(us) // N)), 'white')
d = ImageDraw.Draw(S)
if isinstance(get(us[0]), str):
    raise SystemExit('RES STOP: the first picture did not open. If the site shows a human check, do not ask it again.')
with ThreadPoolExecutor(8) as p:
    for k, i in enumerate(p.map(get, us)):
        x, y = k % N * W, k // N * H
        if isinstance(i, str):
            print('RES', k, i, us[k]); continue
        print('RES', k, i.size, us[k].split('/')[-1][:80])
        if CORNER:
            s = max(60, min(i.size) // 5); i = i.crop((i.width - s, i.height - s, i.width, i.height)).resize((H - 6, H - 6))
        i.thumbnail((W - 6, H - 6)); S.paste(i, (x, y))
        d.text((x + 4, y + 4), str(k), fill='red', stroke_width=3, stroke_fill='white', font_size=22)
o = io.BytesIO(); S.save(o, 'JPEG', quality=70)
t = base64.b64encode(o.getvalue()).decode()
for i in range(0, len(t), 4000):
    print('PIC look', t[i:i + 4000])
