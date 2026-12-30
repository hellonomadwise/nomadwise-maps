#!/usr/bin/env python3
"""Write the map's spaces to a file served with the site.

Jonathan, 12 Oct 2026: the project went over Supabase's free data
allowance a second month running (7.63 GB of 5 GB). Most of what it
sends is the map's list of spaces, asked for every time someone opens
the map (about 0.85 MB each time). This script asks once, at build
time, and writes the answer to app/build/web/data/map.json, so the
site's own hosting (GitHub Pages) serves it to every visitor at no
cost to the database. The build runs on every upload and once a night.

It asks as a visitor who is not signed in (the anon key), so the file
holds exactly what a signed-out visitor is allowed to see: the same
map_venues() answer, through the same rules. Signed-in people (the
founders, owners, anyone who added a space) still ask the database,
so they see their own pending spaces as before.

If the answer looks wrong (an error, or far fewer spaces than the map
has), no file is written and the app falls back to asking the
database, as it did before. Nothing breaks either way.

Usage: export_map.py <output file>
Report: ci-debug/map_export_report.json
"""
import datetime
import json
import os
import re
import shutil
import sys
import urllib.error
import urllib.request

# Fewer spaces than this means something went wrong (the map has
# about a thousand).
MIN_SPACES = 300


def fill_chat_box(web_dir, url, key):
    """The chat box on nomadwise.io (web/chat.js, migration 190) needs
    the database's public address and public key, the same two the app
    is built with. They are written into the built file here, so they
    live in GitHub's secrets only. Without them the box stays hidden."""
    # The price cards on the listing pages (web/prices.js, migration
    # 243) need the same two.
    # The "Stop monthly updates" page (web/stop/stop.js, migration 253)
    # too.
    # And the short claim links (web/c.js, migration 287).
    # And the breadcrumb on nomadwise.io (web/crumb.js), which looks up a
    # listing's area.
    # And the Coworking Global page (web/global.js), whose search finds areas.
    # And the area pages (web/locations.js): where an area with no space
    # yet is, and the searches typed there (migration 417).
    # And the coliving directory (web/coliving-dir.js, migration 437).
    for name in ('chat.js', 'prices.js', 'c.js', 'crumb.js', 'global.js', 'locations.js', 'coliving-dir.js', 'coliving-save.js', 'ask.js', 'cardpics.js', os.path.join('stop', 'stop.js'), os.path.join('heard', 'heard.js'), os.path.join('found', 'found.js'), os.path.join('visit', 'visit.js')):
        path = os.path.join(web_dir, name)
        try:
            if not url or not key or not os.path.exists(path):
                continue
            with open(path, encoding='utf-8') as f:
                text = f.read()
            text = (text.replace('__NW_SUPABASE_URL__', url)
                        .replace('__NW_SUPABASE_KEY__', key))
            with open(path, 'w', encoding='utf-8') as f:
                f.write(text)
            print(f'{name}: filled in')
        except OSError as e:
            print(f'{name} not filled in: {e}')


def site_was_built(web_dir, url, key):
    """True when the build before this step made the site.

    14 Nov 2026: nomadmaps.io answered "404 File not found" for hours.
    The step that builds the site sends its output through "tee", so
    when the build itself fails the step still counts as passed; this
    script then made app/build/web/data/ for the map file, and that
    nearly empty folder went live as the whole site.

    So before anything is written: the folder must hold the app's page
    and its program. If not, the folder is taken away, which makes the
    upload step fail and stops the run before it goes live. The site
    that was live stays live, the run is reported as failed, and the
    end of the build's own log is printed here and sent to app_events
    (name ci_site_not_built) so the reason can be read without opening
    GitHub."""
    has_page = os.path.exists(os.path.join(web_dir, 'index.html'))
    has_app = any(os.path.exists(os.path.join(web_dir, n))
                  for n in ('main.dart.js', 'main.dart.mjs', 'main.dart.wasm'))
    if has_page and has_app:
        return True
    print(f'THE SITE WAS NOT BUILT: {web_dir} has '
          f'{"no index.html" if not has_page else "no main.dart.js"}. '
          'Nothing goes live from this run; the site that is live stays.')
    tail = ''
    try:
        with open('ci_debug.log', encoding='utf-8', errors='replace') as f:
            tail = f.read()[-6000:]
    except OSError as e:
        tail = f'(no ci_debug.log: {e})'
    # nothing of ours in what leaves the runner
    for secret in (key, os.environ.get('GOOGLE_PLACES_KEY', '')):
        if secret:
            tail = tail.replace(secret, '***')
    print('---- the end of the build log ----')
    print(tail)
    print('---- end ----')
    try:
        if url and key:
            req = urllib.request.Request(
                f'{url}/rest/v1/app_events',
                data=json.dumps({
                    'anon_id': 'ci-build',
                    'name': 'ci_site_not_built',
                    'props': {
                        'run': os.environ.get('GITHUB_RUN_NUMBER', ''),
                        'sha': os.environ.get('GITHUB_SHA', '')[:7],
                        'event': os.environ.get('GITHUB_EVENT_NAME', ''),
                        'has_page': has_page,
                        'has_app': has_app,
                        'tail': tail[-4000:],
                    },
                }).encode('utf-8'),
                method='POST',
                headers={
                    'apikey': key,
                    'Authorization': f'Bearer {key}',
                    'Content-Type': 'application/json',
                    'Prefer': 'return=minimal',
                })
            urllib.request.urlopen(req, timeout=30).close()
    except (urllib.error.URLError, ValueError, OSError) as e:
        print(f'(the note to app_events did not go: {e})')
    shutil.rmtree(web_dir, ignore_errors=True)
    return False


_DAYS = ('mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun')
_RANGE = re.compile(
    r'(\d{1,2})(?::(\d{2}))?\s*([ap])?\.?m?\.?\s*(?:[-\u2013\u2014]|to)\s*'
    r'(\d{1,2})(?::(\d{2}))?\s*([ap])\.?m\.?', re.I)


def _minutes(hour, minute, half):
    hour = int(hour) % 12
    if half.lower() == 'p':
        hour += 12
    return hour * 60 + int(minute or 0)


def pack_day(text):
    """One day's opening hours as the location page reads them:
    'a' open all day, 'c' closed, 't' temporarily closed, 'n' not open
    yet ("Opening soon", migration 475), or the times
    in minutes after midnight ('420-1320', two ranges joined by a
    comma; a closing time after midnight runs past 1440). '' when the
    text cannot be read, so the page shows nothing rather than a guess."""
    t = (text or '').strip()
    low = t.lower()
    if not t:
        return ''
    if 'temporarily' in low:
        return 't'
    if low == 'opening soon':
        return 'n'
    if '24 hours' in low or '24 hrs' in low or low == '24/7':
        return 'a'
    if low == 'closed':
        return 'c'
    out = []
    for m in _RANGE.finditer(t):
        h1, m1, a1, h2, m2, a2 = m.groups()
        start = _minutes(h1, m1, a1 or a2)
        end = _minutes(h2, m2, a2)
        if not a1 and start > end:      # "10:00 - 2:00 PM": the start is a.m.
            start = _minutes(h1, m1, 'a')
        if end <= start:
            end += 1440
        out.append(f'{start}-{end}')
    return ','.join(out)


def pack_hours(hours):
    """A week of hours, monday first, days joined by '|'; one entry
    when every day is the same. None when no day can be read."""
    if not isinstance(hours, dict):
        return None
    days = [pack_day(hours.get(d)) for d in _DAYS]
    if not any(days):
        return None
    return days[0] if len(set(days)) == 1 else '|'.join(days)


def coliving_homes(url, key):
    """The coliving homes on the site (migration 422), for their own box
    and pins on the region and area pages. An error means none."""
    try:
        req = urllib.request.Request(
            f'{url}/rest/v1/rpc/coliving_list', data=b'{}', method='POST',
            headers={'apikey': key, 'Authorization': f'Bearer {key}',
                     'Content-Type': 'application/json'})
        with urllib.request.urlopen(req, timeout=60) as r:
            homes = json.loads(r.read().decode('utf-8'))
        return homes if isinstance(homes, list) else []
    except (urllib.error.URLError, ValueError, OSError) as e:
        print(f'coliving homes left out: {e}')
        return []


def export_places(folder, rows):
    """The same rows once more, one small file per area, region and
    country page (data/places/region-bali.json), so a page can be drawn
    without waiting for the file that holds every space (28 Dec 2026).
    A page without its file reads spaces.json instead."""
    places = {}
    for row in rows:
        for kind, field in (('locations', 'l'), ('region', 'g'), ('country', 'y')):
            slug = str(row.get(field) or '').lower() if isinstance(row, dict) else ''
            if re.fullmatch(r'[a-z0-9-]{1,120}', slug):
                places.setdefault(f'{kind}-{slug}', []).append(row)
    os.makedirs(folder, exist_ok=True)
    for name, mine in places.items():
        with open(os.path.join(folder, name + '.json'), 'w', encoding='utf-8') as f:
            json.dump({'spaces': mine}, f, separators=(',', ':'), ensure_ascii=False)
    print(f'place files: {len(places)}')


def export_spaces(web_dir, url, key):
    """The spaces behind the location pages on nomadwise.io
    (web/locations.js, migration 377): where each one is, its rating,
    WiFi speed, day pass price and features, as one file served with
    the site (data/spaces.json). If anything looks wrong no file is
    written and the page draws its cards without prices or a map."""
    out = os.path.join(web_dir, 'data', 'spaces.json')
    try:
        if not url or not key:
            raise RuntimeError('SUPABASE_URL or SUPABASE_ANON_KEY missing')
        req = urllib.request.Request(
            f'{url}/rest/v1/rpc/location_spaces',
            data=b'{}', method='POST',
            headers={
                'apikey': key,
                'Authorization': f'Bearer {key}',
                'Content-Type': 'application/json',
            })
        with urllib.request.urlopen(req, timeout=120) as r:
            rows = json.loads(r.read().decode('utf-8'))
        if not isinstance(rows, list):
            raise RuntimeError('answer is not a list')
        if len(rows) < MIN_SPACES:
            raise RuntimeError(f'only {len(rows)} spaces, expected at least {MIN_SPACES}')
        for row in rows:
            packed = pack_hours(row.pop('h', None)) if isinstance(row, dict) else None
            if packed:
                row['h'] = packed
        os.makedirs(os.path.dirname(out), exist_ok=True)
        text = json.dumps({'spaces': rows, 'homes': coliving_homes(url, key)},
                          separators=(',', ':'), ensure_ascii=False)
        with open(out, 'w', encoding='utf-8') as f:
            f.write(text)
        print(f'spaces file: {len(rows)} spaces, {len(text.encode("utf-8"))} bytes -> {out}')
        export_places(os.path.join(web_dir, 'data', 'places'), rows)
    except (urllib.error.URLError, RuntimeError, ValueError, OSError) as e:
        print(f'spaces file not written: {e} (location pages show no prices or map)')


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else 'app/build/web/data/map.json'
    url = os.environ.get('SUPABASE_URL', '').rstrip('/')
    key = os.environ.get('SUPABASE_ANON_KEY', '')
    web_dir = os.path.dirname(os.path.dirname(out))
    if not site_was_built(web_dir, url, key):
        sys.exit(1)
    fill_chat_box(web_dir, url, key)
    export_spaces(web_dir, url, key)
    report = {'at': datetime.datetime.now(datetime.timezone.utc).isoformat(),
              'written': False}
    try:
        if not url or not key:
            raise RuntimeError('SUPABASE_URL or SUPABASE_ANON_KEY missing')
        req = urllib.request.Request(
            f'{url}/rest/v1/rpc/map_venues',
            data=b'{}', method='POST',
            headers={
                'apikey': key,
                'Authorization': f'Bearer {key}',
                'Content-Type': 'application/json',
            })
        with urllib.request.urlopen(req, timeout=120) as r:
            rows = json.loads(r.read().decode('utf-8'))
        if not isinstance(rows, list):
            raise RuntimeError('answer is not a list')
        report['spaces'] = len(rows)
        if len(rows) < MIN_SPACES:
            raise RuntimeError(f'only {len(rows)} spaces, expected at least {MIN_SPACES}')
        body = {
            'generated_at': report['at'],
            'venues': rows,
        }
        os.makedirs(os.path.dirname(out) or '.', exist_ok=True)
        text = json.dumps(body, separators=(',', ':'), ensure_ascii=False)
        with open(out, 'w', encoding='utf-8') as f:
            f.write(text)
        report['written'] = True
        report['bytes'] = len(text.encode('utf-8'))
        print(f'map file: {len(rows)} spaces, {report["bytes"]} bytes -> {out}')
    except (urllib.error.URLError, RuntimeError, ValueError, OSError) as e:
        report['error'] = str(e)
        print(f'map file not written: {e} (the app will ask the database instead)')
    os.makedirs('ci-debug', exist_ok=True)
    with open('ci-debug/map_export_report.json', 'w') as f:
        json.dump(report, f, indent=2)


if __name__ == '__main__':
    main()
