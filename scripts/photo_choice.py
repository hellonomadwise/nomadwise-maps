#!/usr/bin/env python3
"""Put chosen photos on live listing pages, in the order given.

CHOICE is {"<page address>": [3, 2, 5]}: the numbers of the space's own photo
choices (venues.website_photo_candidates, counted from 1, as shown by
scripts/checks/photo_sheet.py). Only those pages' Images entries are changed
and published, never the site. The old links are printed first, so a page can
be put back. DRY=1 only prints.
"""
import json, os, sys, time, urllib.parse, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import web_photos  # noqa: E402

SB, KEY = os.environ['SUPABASE_URL'].rstrip('/'), os.environ['SUPABASE_SERVICE_ROLE_KEY']
TOKEN = os.environ['WEBFLOW_API_TOKEN']
COLLECTION_ID, IMAGES_ID = '65fa86d0e0379bf78d52448d', '65fa86d0e0379bf78d52451b'
DRY = os.environ.get('DRY') == '1'


def call(url, headers, method='GET', body=None):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method,
                               headers=dict(headers, **{'Content-Type': 'application/json', 'accept': 'application/json'}))
    t = urllib.request.urlopen(r, timeout=60).read()
    time.sleep(1.1)
    return json.loads(t) if t.strip() else None


def sb(p, method='GET', body=None):
    return call(f'{SB}/rest/v1/{p}', {'apikey': KEY, 'Authorization': 'Bearer ' + KEY, 'Prefer': 'return=minimal'}, method, body)


def wf(p, method='GET', body=None):
    return call('https://api.webflow.com' + p, {'Authorization': 'Bearer ' + TOKEN}, method, body)


conv, bad = web_photos.WebPhotos(SB, KEY), 0
for slug, nums in json.loads(os.environ['CHOICE']).items():
    try:
        v = sb('venues?webflow_slug=eq.' + urllib.parse.quote(slug) + '&website_status=eq.released&select=id,name,webflow_cms_id,website_photo_candidates,owner_content')[0]
        if (v.get('owner_content') or {}).get('photos'):
            print('RES', slug, 'left alone: the owner chose the photos'); continue
        urls = [v['website_photo_candidates'][n - 1]['uri'] for n in nums][:5]
        item = wf(f"/v2/collections/{COLLECTION_ID}/items/{v['webflow_cms_id']}")
        fd = item['fieldData']
        assert fd['slug'] == slug, 'another page: ' + fd['slug']
        img = wf(f"/v2/collections/{IMAGES_ID}/items/{fd['image-reference']}")
        old = img['fieldData']
        print('OLD', slug, json.dumps({k: (old.get(k) or {}).get('url') for k in ('image', 'image-2', 'image-3', 'image-4', 'image-5')}))
        caption = old.get('image-title') or v['name']
        new = {'has-enough-images': len(urls) > 3}
        for n in range(1, 6):
            s = '' if n == 1 else f'-{n}'
            if n > len(urls):
                new['image' + s] = None
                continue
            alt = caption if n == 1 else f'{caption} {n}'
            u = urls[n - 1] if DRY else conv.convert(urls[n - 1], slug)
            if not DRY and u == urls[n - 1]:
                raise RuntimeError(f'photo {n} could not be made ready')
            new.update({'image' + s: {'url': u, 'alt': alt}, 'alt-text' + s: alt, 'image-title' + s: caption})
        if DRY:
            print('RES', slug, 'would set', len(urls), caption); continue
        wf(f"/v2/collections/{IMAGES_ID}/items/{img['id']}", 'PATCH', {'fieldData': new})
        if img.get('lastPublished') and not img.get('isDraft'):
            wf(f'/v2/collections/{IMAGES_ID}/items/publish', 'POST', {'itemIds': [img['id']]})
            # The page itself redraws only when the listing is published too.
            if item.get('lastPublished') and not item.get('isDraft'):
                wf(f'/v2/collections/{COLLECTION_ID}/items/publish', 'POST', {'itemIds': [item['id']]})
        sb('venues?id=eq.' + v['id'], 'PATCH', {'website_photos': urls})
        print('RES', slug, 'done', len(urls), '|', caption)
    except Exception as e:  # noqa: BLE001
        bad += 1
        print('RES', slug, 'FAILED', str(e)[:200])
sys.exit(1 if bad else 0)
