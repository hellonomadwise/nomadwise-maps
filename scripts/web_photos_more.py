#!/usr/bin/env python3
"""Photos 6 to 10 of a page (migration 439).

Webflow's entry holds five photos. A page can have ten (Jonathan, 24 Dec
2026), so the rest are copied here as WebP under 90 KB, like the first
five, and kept on the space (venues.website_photos_more). The page's
photo viewer reads them with page_more_photos. Exits at once when there
is nothing to copy. A photo that cannot be copied keeps its own link."""
import json
import os
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import web_photos  # noqa: E402

URL = os.environ.get('SUPABASE_URL', '').rstrip('/')
KEY = os.environ.get('SUPABASE_SERVICE_ROLE_KEY', '')


def sb(path, method, body):
    req = urllib.request.Request(
        f'{URL}/rest/v1/{path}', data=json.dumps(body).encode(), method=method,
        headers={'apikey': KEY, 'Authorization': f'Bearer {KEY}',
                 'Content-Type': 'application/json',
                 'Prefer': 'return=minimal' if method == 'PATCH' else 'return=representation'})
    with urllib.request.urlopen(req, timeout=60) as r:
        raw = r.read()
    return json.loads(raw) if raw else None


def main():
    if not URL or not KEY:
        print('Supabase is not set up here; nothing done.')
        return 0
    todo = sb('rpc/photos_more_todo', 'POST', {'p_limit': 20}) or []
    shots, done = web_photos.WebPhotos(URL, KEY), []
    for v in todo:
        links = [shots.convert(u, v['slug']) for u in v['urls']]
        sb(f"venues?id=eq.{v['id']}", 'PATCH',
           {'website_photos_more': links, 'website_photos_more_for': v['for']})
        done.append(f"{v['name']}: {len(links)} more")
    print(json.dumps({'done': done, 'errors': [x for x in shots.log if x.get('error')]},
                     indent=1, ensure_ascii=False))
    return 0


if __name__ == '__main__':
    sys.exit(main())
