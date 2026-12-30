#!/usr/bin/env python3
"""Nightly sync: the live nomadwise.io Webflow collection -> Nomadmaps venues.

Replaces webflow_import.py (which read a static export and only ever
inserted). This reads the Coworking collection straight from Webflow,
matches every listing to a venue by Google Place ID (the shared key,
stored in Webflow's "Google Place ID" field), and keeps the venue's
website link and editorial facts current. It never writes to Webflow.

What it writes, per matched venue:
  * webflow_cms_id, webflow_slug, website_status, website_synced_at
  * fields Webflow owns (words): name, type, website, instagram,
    neighbourhood, Google rating/review snapshots, fallback opening
    hours, the yes/no work-friendliness facts
  * wifi_speed_mbps only while no nomad has run a WiFi test there
    (measurements belong to the community, words belong to Webflow)

website_status (migration 49):
  released          live page that is in the sitemap
  published_hidden  live page kept out of the sitemap
  removed           archived, draft, or no live page
Venues previously imported from Webflow whose item has vanished are
marked removed but kept.

Listings whose place is unknown to Nomadmaps are inserted (source
'nomadwise-webflow', status 'verified'), exactly as the old import did.

The reverse direction (the Website control centre in the app):
venues the founders set to website_status 'queued' are PREPARED each
night: the sync works out the slug, Region, Location, Country, hours
and facts and stores the proposal on the venue (website_prepared) for
the app's inbox. Nothing is created until a founder taps Approve
(website_approved_at); the next run then creates the Webflow item as
a DRAFT with the slug they saw, plus its Images entry. Nothing goes
live by itself: the founders add the photo and words in Webflow and
publish; the next night's pull sees the live page and marks the venue
'released'. A venue whose city matches no Webflow Region is prepared
with an error the app shows, with a dropdown to pick the Region
(website_region_override). The Regions collection is copied nightly
into webflow_regions for that dropdown.

Needs: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, WEBFLOW_API_TOKEN
(site token, CMS read + Sites read). Exits politely if any is missing
or migration 49 has not been applied yet.

Output: ci-debug/webflow_sync_report.json
"""
import datetime
import io
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import google_meter  # noqa: E402
google_meter.install('website push' if '--push-only' in sys.argv else 'website sync')

# --push-only: skip the nightly pull and only prepare / create the
# queued spaces. Run every few minutes by webflow_push.yml so the
# control centre feels immediate; exits in a second when nothing is
# queued.
PUSH_ONLY = '--push-only' in sys.argv
# --publish-only: only the drafts whose Publish was pressed (and the
# quick release check), then stop. Run by webflow_publish.yml, which
# the database starts the moment Publish is pressed, in its own queue
# so it never waits behind a long push or the hourly Stripe run
# (Jonathan, 10 Nov 2026: Hotel AMANO sat on "Publishing within a
# minute or two"; speed matters so he can tell the owner it is live).
PUBLISH_ONLY = '--publish-only' in sys.argv
if PUBLISH_ONLY:
    PUSH_ONLY = True

SUPABASE_URL = os.environ.get('SUPABASE_URL', '').rstrip('/')
SERVICE_KEY = os.environ.get('SUPABASE_SERVICE_ROLE_KEY', '')
WEBFLOW_TOKEN = os.environ.get('WEBFLOW_API_TOKEN', '')
PLACES_KEY = os.environ.get('GOOGLE_PLACES_KEY', '')

WEBFLOW_API = 'https://api.webflow.com'
COLLECTION_ID = '65fa86d0e0379bf78d52448d'
OPTION_CAFE = '7fabb5c16a682af1c6095714a143d04d'
OPTION_COWORKING = '6b3ea2850aad41efc9f6171025e9a810'
SOURCE_TAG = 'nomadwise-webflow'
PAGE = 100

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
# Every photo handed to Webflow goes through this first: a WebP copy,
# at most 90 KB, sized so it stays sharp (scripts/web_photos.py).
import web_photos  # noqa: E402
WEB_PHOTOS = (web_photos.WebPhotos(SUPABASE_URL, SERVICE_KEY)
              if SUPABASE_URL and SERVICE_KEY else None)


def web_photo(url, hint=''):
    """The link to give Webflow for this photo: its WebP copy, or the
    original if the copy could not be made (listed in the report)."""
    return WEB_PHOTOS.convert(url, hint) if WEB_PHOTOS else url


SNAPSHOT = os.path.join(here, 'webflow_sitemap_snapshot.json')

report = {
    'started': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'items_read': 0,
    'live_items': 0,
    'sitemap_source': None,
    'matched_by_place_id': 0,
    'matched_by_cms_id': 0,
    'inserted': 0,
    'updated': 0,
    'marked_removed': 0,
    'status_counts': {},
    'no_place_id': [],
    'inserted_names': [],
    'skipped_not_live_new': 0,
    'queued_for_site': 0,
    'created_on_site': [],
    'needs_location': [],
    'errors': [],
}


def finish(code=0):
    if WEB_PHOTOS is not None and WEB_PHOTOS.log:
        report['web_photos'] = WEB_PHOTOS.log
    report['finished'] = datetime.datetime.now(
        datetime.timezone.utc).isoformat()
    os.makedirs('ci-debug', exist_ok=True)
    with open('ci-debug/webflow_sync_report.json', 'w') as fh:
        json.dump(report, fh, indent=2)
    print(json.dumps(report, indent=2))
    sys.exit(code)


if not (SUPABASE_URL and SERVICE_KEY and WEBFLOW_TOKEN):
    report['errors'].append(
        'missing SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY or '
        'WEBFLOW_API_TOKEN; nothing changed')
    finish(0)


# ---------------------------------------------------------------- http
def _call(url, headers, method='GET', body=None, retries=3):
    data = json.dumps(body).encode() if body is not None else None
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(urllib.request.Request(
                    url, data=data, method=method, headers=headers)) as r:
                txt = r.read().decode()
                return json.loads(txt) if txt else None
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < retries - 1:
                time.sleep(int(e.headers.get('Retry-After', '15')) + 1)
                continue
            # Say why: Webflow names the field it refused.
            try:
                detail = e.read().decode()[:400]
            except Exception:  # noqa: BLE001
                detail = ''
            # The body can be read only once, so hand the callers a
            # fresh copy: several of them report e.read(), and without
            # this they printed a bare "400" with no reason (seen
            # 5 Oct 2026, Place Coworking Phuket).
            raise urllib.error.HTTPError(
                e.url, e.code, f'{e.reason}: {detail}' if detail else e.reason,
                e.headers, io.BytesIO(detail.encode())) from None


def wf(path, params=None):
    url = WEBFLOW_API + path
    if params:
        url += '?' + urllib.parse.urlencode(params)
    return _call(url, {
        'Authorization': f'Bearer {WEBFLOW_TOKEN}',
        'accept': 'application/json',
    })


def wf_all(path, params=None):
    """Page through a Webflow list endpoint (items + pagination)."""
    out, offset = [], 0
    while True:
        p = dict(params or {})
        p.update({'limit': PAGE, 'offset': offset})
        page = wf(path, p) or {}
        items = page.get('items') or []
        out.extend(items)
        total = (page.get('pagination') or {}).get('total')
        offset += len(items)
        if not items or (total is not None and offset >= total):
            break
        time.sleep(0.3)  # 60 requests/minute is the ceiling
    return out


def sb(path, method='GET', body=None, prefer=None):
    headers = {
        'apikey': SERVICE_KEY,
        'Authorization': f'Bearer {SERVICE_KEY}',
        'Content-Type': 'application/json',
    }
    if prefer:
        headers['Prefer'] = prefer
    return _call(f'{SUPABASE_URL}/rest/v1/{path}', headers, method, body)


def sb_all(path):
    out, offset = [], 0
    while True:
        sep = '&' if '?' in path else '?'
        page = sb(f'{path}{sep}limit=1000&offset={offset}') or []
        out.extend(page)
        if len(page) < 1000:
            return out
        offset += 1000


def _has_location_columns():
    """Migration 155 adds each listed place's Region and Location (as
    Webflow ids) and Google's names for its area to the venue. A run
    that starts before that migration is applied (an upload starts the
    build and this script side by side) carries on without them."""
    for attempt in range(2):
        try:
            sb('venues?select=webflow_region_id,webflow_location_id,g_area'
               '&limit=1')
            return True
        except Exception as e:  # noqa: BLE001
            # "column does not exist" is the answer; anything else
            # (a hiccup) gets one more try.
            if 'does not exist' in str(e) or '42703' in str(e):
                return False
            time.sleep(2)
    return False


HAS_LOCATION_COLUMNS = _has_location_columns()


def _one_ref(x):
    """A Webflow reference field as one id: it comes as a string, or
    as a list for a multi-reference."""
    if isinstance(x, list):
        x = x[0] if x else None
    return x if isinstance(x, str) and x else None


# ---------------------------------------------------------- field maps
def yes(v):
    """Webflow stores facts as words: 'Aircon' / 'Yes' mean true,
    'no' / 'No' / empty mean false, missing means unknown."""
    if v is None:
        return None
    s = str(v).strip().lower()
    if s in ('', 'no', 'false', 'n/a', 'none', '-'):
        return False
    return True


def hours_of(f):
    days = [('mon', 'weekday-hours'), ('tue', 'weekend-hours'),
            ('wed', 'wednesday'), ('thu', 'thursday'),
            ('fri', 'friday'), ('sat', 'saturday'), ('sun', 'sunday')]
    h = {k: (f.get(slug) or '').strip() for k, slug in days}
    h = {k: v for k, v in h.items() if v}
    return h or None


_COLIVING = {}


def option_coliving():
    """The "Coliving" choice of the page's kind, added by hand in
    Webflow (22 Dec 2026), so its id is read rather than written here.
    None until the choice exists."""
    if 'id' not in _COLIVING:
        _COLIVING['id'] = None
        try:
            for fl in (wf(f'/v2/collections/{COLLECTION_ID}') or {}).get('fields') or []:
                if fl.get('slug') == 'cafe-or-coworking':
                    for o in (fl.get('validations') or {}).get('options') or []:
                        if str(o.get('name') or '').strip().lower() == 'coliving':
                            _COLIVING['id'] = o.get('id')
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(f'coliving choice: {e}')
    return _COLIVING['id']


def venue_type(f, fallback=None):
    opt = f.get('cafe-or-coworking')
    if opt == OPTION_CAFE:
        return 'cafe'
    if opt == OPTION_COWORKING:
        return 'coworking'
    if fallback == 'coliving' or (opt and opt == option_coliving()):
        return 'coliving'
    return fallback


def num(v):
    try:
        return float(v) if v is not None else None
    except (TypeError, ValueError):
        return None


EDITORIAL_KEYS = [
    'name', 'type', 'website', 'instagram', 'neighbourhood',
    'google_rating_snapshot', 'google_reviews_snapshot', 'opening_hours',
    'power_outlets', 'aircon', 'comfortable_seating', 'cozy', 'quiet_space',
    'good_for_calls', 'call_room', 'monitor', 'office_chairs', 'access_24h',
    'wifi_speed_mbps',
    # The page's other six tags (migration 218).
    'swimming_pool', 'no_traffic_noise', 'low_background_music',
    'instagramable', 'vegan_friendly', 'pass_required',
]

# The six tags migration 218 added: (venues column, Webflow field,
# the word the page shows). Read from the pages like the others, and
# written back when an owner's change is approved.
MORE_TAGS = (
    ('swimming_pool', 'swimming-pool', 'Swimming Pool'),
    ('no_traffic_noise', 'no-traffic-noise', 'No Traffic Noise'),
    ('low_background_music', 'low-background-music', 'Low Background Music'),
    ('instagramable', 'instagramable', 'Instagramable'),
    ('vegan_friendly', 'vegan-friendly', 'Vegan Friendly'),
    ('pass_required', 'membership-plans-available', 'Pass Required'),
)


# Every tag a listing page can show: (venues column, Webflow field, the
# word the page shows).
TAG_FIELDS = (
    ('power_outlets', 'enough-plug-sockets', 'Enough Plug Sockets'),
    ('aircon', 'sea-view', 'Aircon'),
    ('comfortable_seating', 'comfortable-seating', 'Comfortable Seating'),
    ('cozy', 'cozy', 'Cozy'),
    ('quiet_space', 'gluten-friendly-option-gf', 'Quiet Space'),
    ('good_for_calls', 'good-for-calls', 'Good for Calls'),
    ('call_room', 'isolated-quiet-room', 'Call Room'),
    ('monitor', 'monitor-available', 'Monitor Available'),
    ('office_chairs', 'office-chairs', 'Office Chairs'),
    ('access_24h', '24hr-member-access', '24 Hour Access'),
)
MORE_TAG_COLS = {col for col, _, _ in MORE_TAGS}


def editorial_fields(f, existing_type=None):
    """The columns Webflow owns. Only keys with a value are returned,
    so an empty Webflow field never blanks a venue."""
    out = {
        'name': (f.get('name') or '').strip() or None,
        'type': venue_type(f, existing_type),
        'website': (f.get('website-url') or '').strip() or None,
        'instagram': (f.get('instagram') or '').strip() or None,
        'neighbourhood': (f.get('locations-label') or '').strip() or None,
        'google_rating_snapshot': num(f.get('rating')),
        'google_reviews_snapshot': (int(f['reviews'])
                                    if f.get('reviews') is not None
                                    else None),
        'opening_hours': hours_of(f),
        'power_outlets': yes(f.get('enough-plug-sockets')),
        'aircon': yes(f.get('sea-view')),
        'comfortable_seating': yes(f.get('comfortable-seating')),
        'cozy': yes(f.get('cozy')),
        'quiet_space': yes(f.get('gluten-friendly-option-gf')),
        'good_for_calls': yes(f.get('good-for-calls')),
        'call_room': yes(f.get('isolated-quiet-room')),
        'monitor': yes(f.get('monitor-available')),
        'office_chairs': yes(f.get('office-chairs')),
        'access_24h': yes(f.get('24hr-member-access')),
    }
    for col, field, _ in MORE_TAGS:
        out[col] = yes(f.get(field))
    return {k: v for k, v in out.items() if v is not None}


def _unexpected(exc_type, exc, tb):
    import traceback
    report['errors'].append('unexpected: ' + ''.join(
        traceback.format_exception(exc_type, exc, tb))[-800:])
    finish(1)


sys.excepthook = _unexpected


if not PUSH_ONLY:
    # ------------------------------------------------------------ webflow
    try:
        items = wf_all(f'/v2/collections/{COLLECTION_ID}/items')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'webflow items: {e}')
        finish(1)
    report['items_read'] = len(items)

    # Which items have a live page? The live endpoint lists only those.
    try:
        live_items = wf_all(f'/v2/collections/{COLLECTION_ID}/items/live')
        live_ids = {i['id'] for i in live_items}
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'webflow live items: {e}')
        live_ids = {i['id'] for i in items
                    if i.get('lastPublished') and not i.get('isArchived')
                    and not i.get('isDraft')}
    report['live_items'] = len(live_ids)

    # Sitemap flag (the release switch). The beta endpoint path has moved
    # before, so try the known spellings, then fall back to the snapshot
    # committed with the repo, then to "every live page is released".
    sitemap = None
    for path in (f'/v2/beta/collections/{COLLECTION_ID}/items/sitemap',
                 f'/beta/collections/{COLLECTION_ID}/items/sitemap'):
        try:
            rows = wf_all(path, {'type': 'live'})
            sitemap = {r['id']: bool(r.get('includeInSitemap'))
                       for r in rows if r.get('id')}
            report['sitemap_source'] = path
            break
        except Exception:  # noqa: BLE001
            continue
    if sitemap is None and os.path.exists(SNAPSHOT):
        snap = json.load(open(SNAPSHOT))
        sitemap = {k: bool(v.get('includeInSitemap'))
                   for k, v in (snap.get('items') or {}).items()}
        report['sitemap_source'] = 'snapshot ' + str(snap.get('generated'))
    if sitemap is None:
        sitemap = {}
        report['sitemap_source'] = 'none (all live pages treated as released)'


    def status_of(item):
        if item.get('isArchived'):
            return 'removed'
        if item.get('isDraft'):
            # A draft that has never been live is a page in the making;
            # a draft that used to be live has been taken down.
            return 'removed' if item.get('lastPublished') else 'published_hidden'
        if item['id'] not in live_ids:
            return 'removed'
        return 'released' if sitemap.get(item['id'], True) else 'published_hidden'


    # ----------------------------------------------------------- supabase
    try:
        venues = sb_all('venues?select=id,google_place_id,webflow_cms_id,'
                        'webflow_slug,website_status,source,'
                        + ','.join(EDITORIAL_KEYS))
    except urllib.error.HTTPError as e:
        detail = e.read().decode()[:300]
        report['errors'].append(
            'venues read failed (migration 49 not applied yet?): ' + detail)
        finish(0)

    by_pid = {v['google_place_id']: v for v in venues if v.get('google_place_id')}
    by_cms = {v['webflow_cms_id']: v for v in venues if v.get('webflow_cms_id')}

    # Tags one of us added from a visitor's suggestion (migration 332)
    # that have not reached the page yet: the page's empty field must
    # not take them off again before they are written.
    pending_tags = {}
    try:
        for s_ in sb_all('venues?select=id,tags_pending'
                         '&tags_pending=not.is.null'):
            if isinstance(s_.get('tags_pending'), dict):
                pending_tags[s_['id']] = s_['tags_pending']
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(f'pending tags read: {e}')

    tested = set()
    try:
        for s in sb_all('submissions?select=venue_id&kind=eq.wifi_test'
                        '&status=eq.verified'):
            if s.get('venue_id'):
                tested.add(s['venue_id'])
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'wifi tests read: {e}')
    # An owner's on-site test (migration 262) is a measurement too:
    # the page gets it from us, so the pull leaves it alone.
    try:
        for s in sb_all('venues?select=id&wifi_owner_tested_at=not.is.null'):
            tested.add(s['id'])
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(f'owner wifi tests read: {e}')
    # A visitor's test on the page, or any tested speed (migration 396):
    # the page gets it from us too.
    try:
        for s in sb_all('venues?select=id&wifi_tested_at=not.is.null'):
            tested.add(s['id'])
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(f'tested wifi read: {e}')

    discovered = set()
    try:
        for d in sb_all('discovered_places?select=google_place_id'):
            discovered.add(d['google_place_id'])
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'discovered read: {e}')

    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    updates, inserts = [], []
    seen_cms = set()
    claimed = set()   # a venue is written once even if two items point at it

    for item in items:
        f = item.get('fieldData') or {}
        cms_id = item['id']
        seen_cms.add(cms_id)
        pid = (f.get('google-place-id') or '').strip() or None
        slug = (f.get('slug') or '').strip() or None
        status = status_of(item)

        venue, how = None, None
        if pid and pid in by_pid:
            venue, how = by_pid[pid], 'matched_by_place_id'
        elif cms_id in by_cms:
            venue, how = by_cms[cms_id], 'matched_by_cms_id'

        if (f.get('cafe-or-coworking') and f.get('cafe-or-coworking') == option_coliving()
                or venue and venue.get('type') == 'coliving'):
            # A coliving home has its own collection since 23 Dec 2026
            # (scripts/webflow_homes.py); its old copy here says nothing.
            continue
        if venue and (venue.get('id') is None or venue['id'] in claimed):
            # Already handled this run (a second Webflow item pointing at
            # the same place, or a place queued for insertion just above).
            continue
        if venue:
            claimed.add(venue['id'])
            report[how] += 1
            if venue.get('website_status') == 'retired' and status == 'removed':
                status = 'retired'   # retired from the app: stays so
            # Same key set for every row (the API insists), starting from
            # what the venue holds now so an empty Webflow field never
            # blanks anything.
            row = {k: venue.get(k) for k in EDITORIAL_KEYS}
            row.update({'id': venue['id'],
                        'webflow_cms_id': cms_id,
                        'webflow_slug': slug,
                        'website_status': status,
                        'website_synced_at': now,
                        'webflow_verified': bool(f.get('premium-member'))})
            row.update(editorial_fields(f, venue['type']))
            for k_, on_ in (pending_tags.get(venue['id']) or {}).items():
                if k_ in EDITORIAL_KEYS and on_ is True:
                    row[k_] = True
            if HAS_LOCATION_COLUMNS:
                # Where the site files it (migration 155): the map of
                # nearby spaces and the Location verdict read these.
                row['webflow_region_id'] = _one_ref(f.get('region-2'))
                row['webflow_location_id'] = _one_ref(f.get('locations'))
            wifi = num(f.get('average-internet-speed'))
            if venue['id'] not in tested and wifi and wifi > 0:
                row['wifi_speed_mbps'] = wifi
            updates.append(row)
            report['status_counts'][status] = \
                report['status_counts'].get(status, 0) + 1
            continue

        # No venue yet.
        if not pid:
            report['no_place_id'].append(f.get('name'))
            continue
        if status == 'removed':
            report['skipped_not_live_new'] += 1
            continue
        if pid in discovered:
            # Known as a candidate; the screening flow promotes it. Leave.
            continue
        row = {k: None for k in EDITORIAL_KEYS}
        row.update({
            'name': f.get('name'),
            'type': venue_type(f, 'cafe'),
            'city': '',
            'google_place_id': pid,
            'laptops_allowed': True,
            'webflow_cms_id': cms_id,
            'webflow_slug': slug,
            'website_status': status,
            'website_synced_at': now,
            'webflow_verified': bool(f.get('premium-member')),
            'status': 'verified',
            'source': SOURCE_TAG,
        })
        row.update(editorial_fields(f))
        if HAS_LOCATION_COLUMNS:
            row['webflow_region_id'] = _one_ref(f.get('region-2'))
            row['webflow_location_id'] = _one_ref(f.get('locations'))
        wifi = num(f.get('average-internet-speed'))
        if wifi and wifi > 0:
            row['wifi_speed_mbps'] = wifi
        inserts.append(row)
        report['inserted_names'].append(row['name'])
        by_pid[pid] = row
        report['status_counts'][status] = \
            report['status_counts'].get(status, 0) + 1

    # Previously imported venues whose Webflow item is gone entirely.
    gone = [v for v in venues
            if v.get('webflow_cms_id') and v['webflow_cms_id'] not in seen_cms
            and v.get('type') != 'coliving'
            and v.get('website_status') not in ('removed', 'retired')]

    # ------------------------------------------------------------- writes
    try:
        for i in range(0, len(updates), 200):
            sb('venues?on_conflict=id', method='POST', body=updates[i:i + 200],
               prefer='resolution=merge-duplicates,return=minimal')
            report['updated'] += len(updates[i:i + 200])
        for i in range(0, len(inserts), 200):
            got = sb('venues?on_conflict=google_place_id&select=id',
                     method='POST', body=inserts[i:i + 200],
                     prefer='resolution=ignore-duplicates,'
                            'return=representation')
            report['inserted'] += len(got or [])
        for v in gone:
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'website_status': 'removed', 'website_synced_at': now},
               prefer='return=minimal')
            report['marked_removed'] += 1
    except urllib.error.HTTPError as e:
        report['errors'].append('write failed: ' + e.read().decode()[:400])
        finish(1)


else:
    # Push-only run (every few minutes): no pull, no writes to venues.
    items = []
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()

# ------------------------------------------------------------- sitemap
# The custom sitemap is the truth about which released pages are in it.
# Read it nightly and keep venues.sitemap_added_at in step, so the
# control centre's Sitemap tab lists only pages that really are
# missing (and shows a page again if it ever drops out).
SITEMAP_URL = 'https://www.nomadwise.io/sitemap.xml'
import re  # noqa: E402


def sitemap_waiting():
    """Whether any live page is still listed as missing from the sitemap."""
    try:
        return any(sb(q + '&sitemap_added_at=is.null&select=id&limit=1') for q in (
            'venues?website_status=eq.released&webflow_slug=not.is.null',
            'coliving_places?webflow_live_at=not.is.null',
            'webflow_regions?slug=not.is.null&sitemap_tracked=is.true',
            'webflow_locations?slug=not.is.null&sitemap_tracked=is.true',
            'webflow_countries?slug=not.is.null&sitemap_tracked=is.true'))
    except Exception as e:  # noqa: BLE001
        print(f'sitemap waiting: {e}')
        return False


# The nightly run checks both ways. The ten-minute run only clears pages
# that are now in the sitemap (Jonathan, 29 Dec 2026): putting one back
# waits for the night, so a page marked as added before the site is
# published does not return to the list at once.
if not PUSH_ONLY or (not PUBLISH_ONLY and sitemap_waiting()):
    try:
        with urllib.request.urlopen(urllib.request.Request(
                SITEMAP_URL, headers={'User-Agent': 'nomadmaps-sync'}),
                timeout=60) as r:
            xml = r.read().decode('utf-8', 'replace')
        def slugs_under(path):
            return set(re.findall(
                r'<loc>\s*https?://(?:www\.)?nomadwise\.io/'
                + path + r'/([^<\s]+?)\s*</loc>', xml))

        in_map = slugs_under('coworking') | slugs_under('coliving')
        report['sitemap_entries'] = len(in_map)
        if in_map:
            released = sb_all('venues?website_status=eq.released'
                              '&webflow_slug=not.is.null'
                              '&select=id,webflow_slug,sitemap_added_at')
            mark = [v['id'] for v in released
                    if v['webflow_slug'] in in_map
                    and not v.get('sitemap_added_at')]
            unmark = [v['id'] for v in released
                      if v['webflow_slug'] not in in_map
                      and v.get('sitemap_added_at') and not PUSH_ONLY]
            for i in range(0, len(mark), 100):
                ids = ','.join(mark[i:i + 100])
                sb(f'venues?id=in.({ids})', method='PATCH',
                   body={'sitemap_added_at': now}, prefer='return=minimal')
            for i in range(0, len(unmark), 100):
                ids = ','.join(unmark[i:i + 100])
                sb(f'venues?id=in.({ids})', method='PATCH',
                   body={'sitemap_added_at': None}, prefer='return=minimal')
            # The coliving places' own pages (migration 438), the same way.
            for want, value in ((True, now),) if PUSH_ONLY else ((True, now), (False, None)):
                rows = sb_all('coliving_places?webflow_live_at=not.is.null&select=id,slug,sitemap_added_at')
                ids = [p['id'] for p in rows if (p['slug'] in in_map) is want
                       and bool(p.get('sitemap_added_at')) is not want]
                if ids:
                    sb(f"coliving_places?id=in.({','.join(ids)})", method='PATCH',
                       body={'sitemap_added_at': value}, prefer='return=minimal')
            report['sitemap_marked'] = len(mark)
            report['sitemap_unmarked'] = len(unmark)

        # The directory pages. A region or location made in Webflow and
        # never added to the custom sitemap earns nothing, and these are
        # the pages that rank for "coworking in <city>", so they are
        # worth more than any single listing. Same rule as above: the
        # live sitemap is the truth, both ways.
        for table, path in (('webflow_regions', 'region'),
                            ('webflow_locations', 'locations'),
                            ('webflow_countries', 'country')):
            found = slugs_under(path)
            report[f'sitemap_{path}_entries'] = len(found)
            if not found:
                continue
            # Only pages the log is tracking: everything that existed
            # before the log started is left alone (migration 70).
            rows = sb_all(f'{table}?slug=not.is.null&sitemap_tracked=is.true'
                          '&select=id,slug,sitemap_added_at')
            mark = [r['id'] for r in rows
                    if r['slug'] in found and not r.get('sitemap_added_at')]
            unmark = [r['id'] for r in rows
                      if r['slug'] not in found and r.get('sitemap_added_at')
                      and not PUSH_ONLY]
            # These ids are Webflow strings, so they are quoted.
            for i in range(0, len(mark), 100):
                ids = ','.join(f'"{x}"' for x in mark[i:i + 100])
                sb(f'{table}?id=in.({ids})', method='PATCH',
                   body={'sitemap_added_at': now}, prefer='return=minimal')
            for i in range(0, len(unmark), 100):
                ids = ','.join(f'"{x}"' for x in unmark[i:i + 100])
                sb(f'{table}?id=in.({ids})', method='PATCH',
                   body={'sitemap_added_at': None}, prefer='return=minimal')
            report[f'sitemap_{path}_marked'] = len(mark)
            report[f'sitemap_{path}_unmarked'] = len(unmark)
    except Exception as e:  # noqa: BLE001
        # A sitemap that does not open must not stop the ten-minute push.
        if PUSH_ONLY:
            print(f'sitemap check: {e}')
        else:
            report['errors'].append(f'sitemap check: {e}')


# ---------------------------------------------------------------- push
# Venues the founders queued for the site become Webflow DRAFTS.

IMAGES_ID = '65fa86d0e0379bf78d52451b'
IMAGES_TYPE_COWORKING = 'ca9c2f49fd6b2b993833e8563871ff2a'
LOCATIONS_ID = '65fa86d0e0379bf78d52451c'
REGIONS_ID = '660a67b0318bdc118b67a3e5'
COUNTRIES_ID = '660a654b9f17e25bfb2500bd'
ADDED_BY_NOMADWISE = '65fa86d0e0379bf78d524789'
DESCRIPTION = ('Find cafes & coworking spaces for digital nomads with '
               'fast WiFi, affordable coffee, aircon, comfy seating, '
               'plugs, and quiet spots. | ')


import math  # noqa: E402
import unicodedata  # noqa: E402

# Local spellings Google may return even in English.
CITY_ALIASES = {
    'kobenhavn': 'copenhagen', 'wien': 'vienna', 'munchen': 'munich',
    'lisboa': 'lisbon', 'firenze': 'florence', 'roma': 'rome',
    'milano': 'milan', 'napoli': 'naples', 'torino': 'turin',
    'venezia': 'venice', 'praha': 'prague', 'warszawa': 'warsaw',
    'krakow': 'krakow', 'athina': 'athens', 'sevilla': 'seville',
    'koln': 'cologne', 'bruxelles': 'brussels', 'brussel': 'brussels',
    'antwerpen': 'antwerp', 'den haag': 'the hague', 'geneve': 'geneva',
    'zurich': 'zurich', 'goteborg': 'gothenburg', 'bucuresti': 'bucharest',
    'beograd': 'belgrade', 'kyiv': 'kyiv', 'ho chi minh city': 'saigon',
}


def _norm(x):
    x = unicodedata.normalize('NFKD', x or '')
    x = ''.join(c for c in x if not unicodedata.combining(c))
    x = x.replace('ø', 'o').replace('Ø', 'o').replace('ß', 'ss')
    x = re.sub(r'[^a-z0-9]+', ' ', x.lower()).strip()
    return CITY_ALIASES.get(x, x)


def _km(lat1, lng1, lat2, lng2):
    rad = math.pi / 180
    dlat, dlng = (lat2 - lat1) * rad, (lng2 - lng1) * rad
    a = (math.sin(dlat / 2) ** 2 + math.cos(lat1 * rad) *
         math.cos(lat2 * rad) * math.sin(dlng / 2) ** 2)
    return 6371 * 2 * math.asin(math.sqrt(a))


NEAREST_REGION_KM = 30


def slugify(x):
    """URL slug with accents folded (pa, not p, for 'på') and
    apostrophes dropped, as the site does (d'Arno -> darno)."""
    x = re.sub(r"['\u2019\u2018`]", '', x or '')
    x = unicodedata.normalize('NFKD', x)
    x = ''.join(c for c in x if not unicodedata.combining(c))
    x = (x.replace('ø', 'o').replace('Ø', 'o').replace('ß', 'ss')
          .replace('æ', 'ae').replace('Æ', 'ae').replace('œ', 'oe')
          # letters with no accent to fold away: Turkish dotless i
          # (Yapı -> yapi, not yap-), Polish l, Croatian d
          .replace('ı', 'i').replace('ł', 'l').replace('Ł', 'l')
          .replace('đ', 'd').replace('Đ', 'd'))
    x = re.sub(r'[^a-z0-9]+', '-', x.lower()).strip('-')
    return re.sub(r'-{2,}', '-', x)


SLUG_MAX = 60
# Google names often carry a tagline after a dash, bar, dot or colon
# ("Arvian Workspaces - Virtual Office & Coworking Space in Mansarovar,
# Jaipur"). The slug keeps the name before it (Jonathan, 27 Oct 2026:
# "this slug was too long"). Same rule as the app's preview.
NAME_CUTS = (' - ', ' \u2013 ', ' \u2014 ', ' | ', ' \u00b7 ', ': ')


def slug_name(name, region_slug=''):
    """The name part of a page slug: the name before any tagline, the
    Region left off the end when the name repeats it."""
    n = (name or '').strip()
    for cut in NAME_CUTS:
        head = n.split(cut, 1)[0].strip()
        if head and slugify(head):
            n = head
    s = slugify(n)
    if region_slug and s.endswith('-' + region_slug):
        s = s[:-(len(region_slug) + 1)]
    return s


def page_slug(country, region, name):
    """country-region-name, the name trimmed word by word (never below
    its first word) until the whole slug is SLUG_MAX characters or less."""
    prefix = '-'.join(x for x in (slugify(country), slugify(region)) if x)
    words = slug_name(name, slugify(region)).split('-')
    while len(words) > 1 and len(prefix) + 1 + len('-'.join(words)) > SLUG_MAX:
        words.pop()
    return '-'.join(x for x in (prefix, '-'.join(words)) if x)


def word(flag, label):
    """App booleans back into Webflow's words. Unknown stays empty."""
    if flag is None:
        return None
    return label if flag else 'No'


# One is enough (Jonathan, 30 Nov 2026: some spaces do not have five;
# the page lays out one, two or three photos by itself, app/web/prices.js).
MIN_PHOTOS = 1


def page_photos(v, limit=5):
    """The pictures for the page: the links the founder pasted, then
    approved community photos, five at most."""
    pasted = [str(u).strip() for u in (v.get('website_photos') or [])
              if str(u).strip().startswith('http')]
    out = list(dict.fromkeys(pasted))[:limit]
    if len(out) < limit:
        for u in approved_photos(v['id'], limit=limit):
            if u not in out:
                out.append(u)
            if len(out) >= limit:
                break
    return out


def approved_photos(venue_id, limit=5):
    """Public URLs of the community photos an admin has approved,
    oldest first (Google's photos may not be copied to the site)."""
    try:
        rows = sb(f'venue_photos?venue_id=eq.{venue_id}'
                  f'&select=photo_path&order=verified_at.asc&limit={limit}')
    except Exception:  # noqa: BLE001
        return []
    return [f'{SUPABASE_URL}/storage/v1/object/public/submission-photos/'
            f"{r['photo_path']}" for r in (rows or []) if r.get('photo_path')]


def wf_write(path, method, body):
    return _call(WEBFLOW_API + path,
                 {'Authorization': f'Bearer {WEBFLOW_TOKEN}',
                  'accept': 'application/json',
                  'Content-Type': 'application/json'},
                 method=method, body=body)


def plain_hours(text):
    """House style for opening hours: a plain hyphen with a space either
    side ('8:00 AM - 6:00 PM'). Google sends en dashes wrapped in narrow
    no-break spaces; those never reach Webflow."""
    t = str(text or '')
    t = re.sub('[\u2010\u2011\u2012\u2013\u2014\u2015\u2212]', '-', t)
    t = re.sub('[\u00a0\u2009\u202f\u2007]', ' ', t)
    t = re.sub(r'\s*-\s*', ' - ', t)
    return re.sub(r'\s{2,}', ' ', t).strip()


def day_fields(v):
    """Monday..Sunday text from the venue's own hours, else from the
    cached Google details ('Monday: 9:00 AM - 5:00 PM')."""
    slugs = ['weekday-hours', 'weekend-hours', 'wednesday', 'thursday',
             'friday', 'saturday', 'sunday']
    keys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun']
    out = {}
    h = v.get('opening_hours') or {}
    if h:
        for k, slug_ in zip(keys, slugs):
            if h.get(k):
                out[slug_] = plain_hours(h[k])
        return out
    g = v.get('g_details') or {}
    desc = ((g.get('regularOpeningHours') or {})
            .get('weekdayDescriptions') or [])
    for line, slug_ in zip(desc, slugs):
        if ':' in line:
            out[slug_] = plain_hours(line.split(':', 1)[1])
    return out


FRESH_AGAIN_DAYS = 30   # a place Google gave no hours or rating is not
                        # asked again for a month (see fresh_google)

FRESH_FIELDS = ','.join([
    'displayName', 'rating', 'userRatingCount',
    'currentOpeningHours', 'regularOpeningHours',
    'location', 'shortFormattedAddress', 'primaryType', 'types',
    'businessStatus',
])


_DAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday',
         'Saturday', 'Sunday']


def _clock(t):
    h, m = int((t or {}).get('hour') or 0), int((t or {}).get('minute') or 0)
    return f"{(h % 12) or 12}:{m:02d} {'AM' if h < 12 else 'PM'}"


def hours_from_periods(periods):
    """Google's weekday lines ('Monday: 9:00 AM - 5:00 PM') from the
    opening periods the city sweep stored. None when there are none."""
    periods = [p for p in (periods or []) if isinstance(p, dict) and p.get('open')]
    if not periods:
        return None
    if len(periods) == 1 and not periods[0].get('close') and \
            int(periods[0]['open'].get('hour') or 0) == 0 and \
            int(periods[0]['open'].get('minute') or 0) == 0:
        return [f'{d}: Open 24 hours' for d in _DAYS]
    lines = []
    for i, d in enumerate(_DAYS):
        gday = (i + 1) % 7   # Google: 0 Sunday, 1 Monday ... 6 Saturday
        spans = [f"{_clock(p['open'])} - {_clock(p.get('close'))}"
                 for p in sorted(periods, key=lambda p: (
                     int(p['open'].get('hour') or 0),
                     int(p['open'].get('minute') or 0)))
                 if int(p['open'].get('day', -1)) == gday and p.get('close')]
        lines.append(f"{d}: {', '.join(spans) if spans else 'Closed'}")
    return lines


def from_sweep(pid):
    """Rating, review count and opening hours the city sweep already
    paid for (discovered_places, last 30 days), so a space queued from
    the sweep needs no second Google call before its page is built
    (Jonathan, 4 Dec 2026: "Do both")."""
    try:
        rows = sb('discovered_places?google_place_id=eq.' + pid +
                  '&select=rating,user_rating_count,hours,fetched_at,'
                  'address,primary_type,lat,lng,name&limit=1') or []
    except Exception:  # noqa: BLE001
        return None
    r = rows[0] if rows else None
    if not r or r.get('rating') is None or not r.get('hours'):
        return None
    try:
        at = datetime.datetime.fromisoformat(
            str(r.get('fetched_at')).replace('Z', '+00:00'))
    except ValueError:
        return None
    if at < datetime.datetime.now(datetime.timezone.utc) - \
            datetime.timedelta(days=30):
        return None
    lines = hours_from_periods(r.get('hours'))
    if not lines:
        return None
    d = {'rating': float(r['rating']),
         'userRatingCount': r.get('user_rating_count'),
         'regularOpeningHours': {'periods': r['hours'],
                                 'weekdayDescriptions': lines}}
    if r.get('address'):
        d['shortFormattedAddress'] = r['address']
    if r.get('primary_type'):
        d['primaryType'] = r['primary_type']
    if r.get('name'):
        d['displayName'] = {'text': r['name']}
    if r.get('lat') is not None and r.get('lng') is not None:
        d['location'] = {'latitude': r['lat'], 'longitude': r['lng']}
    return d


def fresh_google(v):
    """Make sure a space about to get a page carries Google's opening
    hours and rating. A space added in the app and approved the same
    day has no nightly snapshot yet (seen 23 Sep 2026: most new pages
    went out with no hours), so the push run fetches one itself: one
    details call per new listing, and it is kept in g_details so the
    nightly refresh, the app and the preview all see it too. Photos are
    left to the nightly run (g_synced_at stays as it was)."""
    g = v.get('g_details') or {}
    have_hours = bool((g.get('regularOpeningHours') or {})
                      .get('weekdayDescriptions'))
    have_rating = v.get('google_rating_snapshot') is not None
    pid = v.get('google_place_id')
    if (have_hours and have_rating) or not (PLACES_KEY and pid):
        return v
    # Asked recently (here, or by the nightly refresh's full read): Google
    # has no hours or rating for this place, so asking again changes
    # nothing. Until 27 Nov 2026 such spaces were asked on every push
    # run, every ten minutes while queued, and every night once live:
    # about 90 "Place Details Enterprise" calls a day, the line with
    # only 1,000 free a month (Jonathan: "trim it").
    last = max(str(g.get('fresh_at') or ''), str(g.get('full_at') or ''))
    if last:
        try:
            at = datetime.datetime.fromisoformat(last.replace('Z', '+00:00'))
            if at > datetime.datetime.now(datetime.timezone.utc) - \
                    datetime.timedelta(days=FRESH_AGAIN_DAYS):
                return v
        except ValueError:
            pass
    d = from_sweep(pid)
    if d:
        report.setdefault('google_fresh_from_sweep', []).append(v.get('name'))
    try:
        d = d or _call(f'https://places.googleapis.com/v1/places/{pid}',
                       {'X-Goog-Api-Key': PLACES_KEY,
                        'X-Goog-FieldMask': FRESH_FIELDS}) or {}
    except Exception as e:  # noqa: BLE001
        report.setdefault('google_fresh_errors', []).append(
            f"{v.get('name')}: {str(e)[:120]}")
        return v
    merged = dict(g)
    for k in ('displayName', 'rating', 'userRatingCount',
              'currentOpeningHours', 'regularOpeningHours', 'location',
              'shortFormattedAddress', 'types'):
        if d.get(k) is not None:
            merged[k] = d[k]
    merged['primaryType'] = d.get('primaryType') or merged.get(
        'primaryType') or 'unknown'
    merged['fresh_at'] = datetime.datetime.now(
        datetime.timezone.utc).isoformat()
    patch = {'g_details': merged}
    if d.get('rating') is not None:
        patch['google_rating_snapshot'] = d['rating']
    if d.get('userRatingCount') is not None:
        patch['google_reviews_snapshot'] = d['userRatingCount']
    if d.get('businessStatus'):
        patch['business_status'] = d['businessStatus']
    try:
        sb(f"venues?id=eq.{v['id']}", method='PATCH', body=patch,
           prefer='return=minimal')
    except Exception as e:  # noqa: BLE001
        report.setdefault('google_fresh_errors', []).append(
            f"{v.get('name')}: save {str(e)[:120]}")
    v.update(patch)
    report.setdefault('google_fresh', []).append(v.get('name'))
    return v


def region_rows(regions, country_by_id):
    """The Regions collection, flattened for the app's dropdown."""
    out = []
    for r in regions:
        if r.get('isArchived') or r.get('isDraft'):
            continue
        rf = r.get('fieldData') or {}
        c = country_by_id.get(rf.get('country')) or {}
        out.append({'id': r['id'],
                    'name': rf.get('name-label') or rf.get('name') or '',
                    'slug': rf.get('slug'),
                    'country': (c.get('fieldData') or {}).get('name'),
                    # So the database can price a space by the nearest
                    # Region when nothing else names its country
                    # (migration 119).
                    'lat': rf.get('latitude'),
                    'lng': rf.get('longitude'),
                    'updated_at': now})
    return out


def short_name(name, area=None, region=None):
    """The space's name without its place on the end, for titles that
    already say where it is: "Westerwelle Startup Haus Arusha" in
    Arusha reads "Westerwelle Startup Haus in Arusha", not "... Arusha
    in Arusha". Only a trailing place is dropped, and never the whole
    name."""
    n = (name or '').strip()
    for place in (area, region):
        p = (place or '').strip()
        if not p:
            continue
        m = re.match(r'^(.*?)[\s,\-–(|;]+' + re.escape(p) + r'\)?\s*$', n, re.I)
        if m and len(m.group(1).strip()) >= 3:
            return m.group(1).strip()
    return n


def _names_place(name, place):
    return bool(place) and re.search(r'\b' + re.escape(place) + r'\b',
                                     name or '', re.I) is not None


def h1_label(name, area, region, keep=False):
    """"<name> in <area> - <region>" (or "<name> in <region>"), without
    saying a place twice when the name already carries it. [keep]: the
    name exactly as the owner gave it (an owner's new name, migration
    411), not shortened."""
    n = (name or '').strip() if keep else short_name(name, area, region)
    if area:
        if _names_place(n, area):
            return n if _names_place(n, region) else f"{n} - {region}"
        # An area whose name already carries the city ("Nijmegen
        # Centrum", "City of London", "Kuta (Bali)") is not followed by
        # the city again (Jonathan, 27 Nov 2026: "shouldn't say Nijmegen
        # twice").
        if _names_place(area, region):
            return f"{n} in {area}"
        # A kept name that carries the city ("The Spot Lombok" in
        # Kuta, Lombok) says only the area after it.
        if keep and _names_place(n, region):
            return f"{n} in {area}"
        return f"{n} in {area} - {region}"
    if _names_place(n, region):
        return n
    return f"{n} in {region}"


def build_fields(v, region, loc, country, slug_, embed_key):
    """Every Webflow field a new listing gets from what the app knows."""
    rf, lf, cf = region['fieldData'], (loc['fieldData'] if loc else {}), \
        country['fieldData']
    is_cow = v.get('type') == 'coworking'
    is_col = v.get('type') == 'coliving'
    kind = ('Coliving' if is_col else 'Coworking Space' if is_cow
            else 'Cafe')
    pid = v.get('google_place_id')
    # Two coliving homes can be flats in one building, and Google has one
    # Place ID for the building (Haaus, 23 Dec 2026): the second one goes
    # without and is placed by its position instead.
    spot = f"{v.get('lat')},{v.get('lng')}"
    fields = {
        'name': v['name'],
        'slug': slug_,
        'google-place-id': pid,
        'cafe-or-coworking': (option_coliving() if is_col else
                              OPTION_COWORKING if is_cow else OPTION_CAFE),
        'country': country['id'],
        'region-2': region['id'],
        'locations': loc['id'] if loc else None,
        'locations-label': lf.get('name-label'),
        'region-label': rf.get('name-label'),
        'place-added-by': ADDED_BY_NOMADWISE,
        'map-embed': ('https://www.google.com/maps/embed/v1/place'
                      f'?key={embed_key}&q='
                      + (f'place_id:{pid}' if pid else spot)),
        'map-directions': ('https://www.google.com/maps/search/?api=1'
                           + (f"&query={urllib.parse.quote(v['name'])}"
                              f'&query_place_id={pid}' if pid
                              else f'&query={spot}')),
        # Link fields take a full address only. An owner who typed
        # "@handle" for Instagram got the whole page refused with a
        # 400 (5 Oct 2026), so both are made into links here.
        'website-url': as_link(v.get('website')),
        'instagram': as_link(v.get('instagram'), 'instagram'),
        'rating': v.get('google_rating_snapshot'),
        'reviews': v.get('google_reviews_snapshot'),
        'average-internet-speed': v.get('wifi_speed_mbps'),
        'enough-plug-sockets': word(v.get('power_outlets'),
                                    'Enough Plug Sockets'),
        'sea-view': word(v.get('aircon'), 'Aircon'),
        'comfortable-seating': word(v.get('comfortable_seating'),
                                    'Comfortable Seating'),
        'cozy': word(v.get('cozy'), 'Cozy'),
        'gluten-friendly-option-gf': word(v.get('quiet_space'),
                                          'Quiet Space'),
        'good-for-calls': word(v.get('good_for_calls'), 'Good for Calls'),
        'isolated-quiet-room': word(v.get('call_room'), 'Call Room'),
        'monitor-available': word(v.get('monitor'), 'Monitor Available'),
        'office-chairs': word(v.get('office_chairs'), 'Office Chairs'),
        '24hr-member-access': word(v.get('access_24h'), '24 Hour Access'),
        'membership-plans-available': 'Pass Required' if is_cow else 'No',
        'h1-label': h1_label(v['name'], lf.get('name-label') if loc else None,
                             rf.get('name-label')),
        'title-tag': f"{short_name(v['name'], lf.get('name-label') if loc else None, rf.get('name-label'))}"
                     f": {kind} with WiFi in {rf.get('name-label')}",
        'meta-description': DESCRIPTION + v['name'],
        'back-button-url': ('https://www.nomadwise.io/region/'
                            f"{rf.get('slug')}"),
        'nofollow': 'nofollow',
    }
    fields.update(day_fields(v))
    if is_col:
        city, area = rf.get('name-label'), lf.get('name-label')
        # "Luzia Coliving in Funchal", not "Luzia Coliving: Coliving in ...".
        says = (v['name'] if v['name'].strip().lower().endswith('coliving')
                else f"{v['name']}: Coliving")
        fields['title-tag'] = f"{says} in {city}"
        fields['h1-label'] = (f"{says} in "
                              f"{area + ', ' if area else ''}{city}")
        fields['meta-description'] = (
            f"{v['name']} is a coliving home in "
            f"{area + ', ' if area else ''}{city}. See its rooms, monthly "
            'prices, minimum stay and what is included in the rent.')
    fields = {k: val for k, val in fields.items() if val is not None}
    where = lf.get('name-label') or rf.get('name-label')
    return fields, where, kind, cf.get('name')


def preview_of(v, fields, region, loc, country_name, kind, photos):
    """What the founder sees in the inbox before approving: plain
    words, no Webflow ids."""
    days = [('Monday', 'weekday-hours'), ('Tuesday', 'weekend-hours'),
            ('Wednesday', 'wednesday'), ('Thursday', 'thursday'),
            ('Friday', 'friday'), ('Saturday', 'saturday'),
            ('Sunday', 'sunday')]
    facts = [('Plug sockets', 'enough-plug-sockets'), ('Aircon', 'sea-view'),
             ('Comfortable seating', 'comfortable-seating'), ('Cozy', 'cozy'),
             ('Quiet space', 'gluten-friendly-option-gf'),
             ('Good for calls', 'good-for-calls'),
             ('Call room', 'isolated-quiet-room'),
             ('Monitor', 'monitor-available'),
             ('Office chairs', 'office-chairs'),
             ('24h access', '24hr-member-access')]
    return {
        'slug': fields['slug'],
        'url': 'https://www.nomadwise.io/' + ('coliving' if v.get('type') == 'coliving'
                                              else 'coworking') + f"/{fields['slug']}",
        'region': region['fieldData'].get('name-label'),
        'region_id': region['id'],
        'location': (loc['fieldData'].get('name-label') if loc else None),
        'location_id': loc['id'] if loc else None,
        'location_chosen': bool(v.get('website_location_override')),
        'country': country_name,
        'kind': kind,
        'title_tag': fields.get('title-tag'),
        'h1': fields.get('h1-label'),
        'hours': {d: fields[k] for d, k in days if fields.get(k)},
        'facts': {lbl: ('No' if fields.get(k) == 'No' else 'Yes')
                  for lbl, k in facts if fields.get(k) is not None},
        'wifi_mbps': fields.get('average-internet-speed'),
        'rating': fields.get('rating'),
        'reviews': fields.get('reviews'),
        'website': fields.get('website-url'),
        'instagram': fields.get('instagram'),
        'photos': photos,
        'prepared_at': now,
    }


def save_prepared(v, prepared):
    try:
        sb(f"venues?id=eq.{v['id']}", method='PATCH',
           body={'website_prepared': prepared, 'website_prepared_at': now},
           prefer='return=minimal')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f"prepare save {v['name']}: {e}")


try:
    queued = sb_all(
        'venues?website_status=eq.queued&webflow_cms_id=is.null'
        '&select=id,name,type,city,neighbourhood,google_place_id,lat,lng,'
        'website,instagram,wifi_speed_mbps,google_rating_snapshot,'
        'google_reviews_snapshot,opening_hours,g_details,power_outlets,'
        'aircon,comfortable_seating,cozy,quiet_space,good_for_calls,'
        'call_room,monitor,office_chairs,access_24h,'
        'website_approved_at,website_region_override,website_slug_override,'
        'website_location_override,website_prepared,country,website_photos,'
        'website_new_region,website_new_location'
        + (',g_area' if HAS_LOCATION_COLUMNS else ''))
except Exception as e:  # noqa: BLE001
    report['errors'].append(f'queued read: {e}')
    queued = []
report['queued_for_site'] = len(queued)
report['prepared'] = []
report['awaiting_approval'] = []

# ------------------------------------------------ quick release check
# Every ten minutes, the drafts the founders may just have published:
# one live-item read each (a handful at most). Live means released, so
# the page moves on to the Sitemap list within minutes instead of
# waiting for the nightly pull. The nightly pull still has the last
# word (sitemap flag, archived, taken down).
if PUSH_ONLY:
    try:
        hidden = sb_all('venues?website_status=eq.published_hidden'
                        '&webflow_cms_id=not.is.null&type=neq.coliving'
                        '&select=id,name,webflow_cms_id')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'hidden read: {e}')
        hidden = []
    released_now = []
    for v in hidden:
        try:
            live = wf(f"/v2/collections/{COLLECTION_ID}/items/"
                      f"{v['webflow_cms_id']}/live")
        except urllib.error.HTTPError as e:
            if e.code == 404:
                continue        # still a draft, no live page yet
            report['errors'].append(f"live check {v.get('name')}: {e.code}")
            continue
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"live check {v.get('name')}: {e}")
            continue
        if live and not live.get('isDraft') and not live.get('isArchived'):
            released_now.append(v['id'])
        time.sleep(0.3)
    if released_now:
        try:
            sb('venues?id=in.(' + ','.join(released_now) + ')',
               method='PATCH',
               body={'website_status': 'released',
                     'website_synced_at': datetime.datetime.now(
                         datetime.timezone.utc).isoformat()},
               prefer='return=minimal')
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f'release mark: {e}')
    report['released_now'] = len(released_now)

# ------------------------------------------- draft check and publish
# The formality the founder used to do by eye in Webflow: for every
# draft, read the listing and its Images entry back and confirm they
# point at each other, the slug is the approved one, Region and
# Country are set and at least one photo took. The verdict sits on
# the card. "Publish" in the app sets website_publish_requested_at;
# a run re-checks, stages both items and publishes them live through
# the API, so the founder never has to open Webflow for a clean draft.
def image_count(ifd):
    n = 0
    for k in ('image', 'image-2', 'image-3', 'image-4', 'image-5'):
        val = ifd.get(k)
        if isinstance(val, dict) and val.get('url'):
            n += 1
    return n


def verify_draft(v):
    """Reads the draft and its Images entry; returns the check dict."""
    cms = v.get('webflow_cms_id')
    issues = []
    item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
    fd = item.get('fieldData') or {}
    if item.get('isArchived'):
        issues.append('listing is archived in Webflow')
    if v.get('webflow_slug') and fd.get('slug') != v.get('webflow_slug'):
        issues.append(f"slug in Webflow is '{fd.get('slug')}', "
                      f"approved was '{v.get('webflow_slug')}'")
    if not fd.get('region-2'):
        issues.append('no Region on the listing')
    if not fd.get('country'):
        issues.append('no Country on the listing')
    if v.get('google_place_id') and fd.get('google-place-id') != v['google_place_id']:
        issues.append('Google Place ID differs from the app')
    img_id = fd.get('image-reference')
    photos, img = 0, {}
    if not img_id:
        issues.append('no Images entry linked to the listing')
    else:
        time.sleep(0.3)
        img = wf(f'/v2/collections/{IMAGES_ID}/items/{img_id}') or {}
        ifd = img.get('fieldData') or {}
        photos = image_count(ifd)
        back = ifd.get('coworking-space')
        if back and back != cms:
            issues.append('Images entry points at a different listing')
        if img.get('isArchived'):
            issues.append('Images entry is archived')
        if photos < MIN_PHOTOS:
            issues.append(f'only {photos} photo{"s" if photos != 1 else ""} '
                          'in the Images entry')
    return {'ok': not issues, 'issues': issues, 'photos': photos,
            'images_id': img_id,
            'listing_name': fd.get('name'),
            'images_name': (img.get('fieldData') or {}).get('name'),
            'staged': not item.get('isDraft') and (not img_id or not img.get('isDraft')),
            'checked_at': datetime.datetime.now(
                datetime.timezone.utc).isoformat()}


def save_check(v, check, extra=None):
    prepared = dict(v.get('website_prepared') or {})
    prepared['webflow_check'] = check
    body = {'website_prepared': prepared}
    if extra:
        body.update(extra)
    sb(f"venues?id=eq.{v['id']}", method='PATCH', body=body,
       prefer='return=minimal')


def publish_draft(v, check):
    """Stage both items, then publish them live. Images first, so the
    listing never goes live pointing at a draft."""
    now_ = datetime.datetime.now(datetime.timezone.utc).isoformat()
    cms, img_id = v['webflow_cms_id'], check.get('images_id')
    for coll, item_id in ((IMAGES_ID, img_id), (COLLECTION_ID, cms)):
        if not item_id:
            continue
        wf_write(f'/v2/collections/{coll}/items/{item_id}', 'PATCH',
                 {'isDraft': False})
        time.sleep(0.6)
        wf_write(f'/v2/collections/{coll}/items/publish', 'POST',
                 {'itemIds': [item_id]})
        time.sleep(0.6)
    check = dict(check, published=True, published_at=now_)
    save_check(v, check, {'website_status': 'released',
                          'website_synced_at': now_,
                          'website_publish_requested_at': None})


if PUSH_ONLY:
    try:
        drafts = sb_all('venues?website_status=eq.published_hidden'
                        '&webflow_cms_id=not.is.null&type=neq.coliving'
                        '&select=id,name,webflow_cms_id,webflow_slug,'
                        'google_place_id,website_prepared,'
                        'website_publish_requested_at')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'drafts read: {e}')
        drafts = []
    checked, published = 0, 0
    for v in drafts:
        prev = (v.get('website_prepared') or {}).get('webflow_check') or {}
        wanted = v.get('website_publish_requested_at')
        if prev.get('ok') and not wanted:
            continue        # already known good; nothing asked for
        try:
            check = verify_draft(v)
            checked += 1
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"check {v.get('name')}: {e}")
            continue
        if wanted and check['ok']:
            try:
                publish_draft(v, check)
                published += 1
                continue
            except Exception as e:  # noqa: BLE001
                check['publish_error'] = str(e)[:200]
                report['errors'].append(f"publish {v.get('name')}: {e}")
        try:
            save_check(v, check)
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"check save {v.get('name')}: {e}")
        time.sleep(0.3)
    report['drafts_checked'] = checked
    report['drafts_published'] = published

# A publish-only run has done its job.
if PUBLISH_ONLY:
    finish(1 if report['errors'] else 0)

# Region and Location requests from the app (handled further down,
# after the places are read); they count as work too.
try:
    requests_ = sb('taxonomy_requests?status=eq.pending&order=created_at.asc'
                   '&limit=20') or []
except Exception as e:  # noqa: BLE001
    report['errors'].append(f'taxonomy requests read: {e}')
    requests_ = []
report['taxonomy_requests'] = len(requests_)

# Pages the founder asked to retire (the space closed for good):
# handled after the places are read, since the redirect points at the
# city page.
try:
    retire_ = sb('venues?website_retire_requested_at=not.is.null'
                 '&website_retired_at=is.null&webflow_cms_id=not.is.null'
                 '&select=id,name,webflow_cms_id,webflow_slug,google_place_id,'
                 'website_retire_note,webflow_region_id,webflow_location_id'
                 '&order=website_retire_requested_at.asc&limit=20') or []
except Exception as e:  # noqa: BLE001
    # A warning, not an error: the first run after the upload can land
    # before the build has applied migration 64.
    report.setdefault('warnings', []).append(f'retire requests read: {e}')
    retire_ = []
report['retire_requests'] = len(retire_)

# Listing plans saved in the app (free or Verified, enquiry address):
# the Webflow fields follow within minutes.
try:
    # The app clears listing_synced_at when it saves a plan.
    listing_ = sb('venues?listing_sync_requested_at=not.is.null'
                  '&webflow_cms_id=not.is.null&listing_synced_at=is.null'
                  '&select=id,name,webflow_cms_id,listing_tier,'
                  'listing_enquiry_email,listing_sync_requested_at,'
                  'owner_content,owner_content_at,website,instagram,'
                  'opening_hours,website_photos,power_outlets,aircon,'
                  'comfortable_seating,cozy,quiet_space,good_for_calls,'
                  'call_room,monitor,office_chairs,access_24h,'
                  'swimming_pool,no_traffic_noise,low_background_music,'
                  'instagramable,vegan_friendly,pass_required,tags_pending,'
                  'page_description,wifi_speed_mbps,wifi_owner_tested_at,'
                  'type,name_page_from'
                  '&limit=30') or []
except Exception as e:  # noqa: BLE001
    report.setdefault('warnings', []).append(f'listing plans read: {e}')
    listing_ = []
report['listing_requests'] = len(listing_)

# Pages with an owner whose words we have not copied yet: the Owner
# account opens with the page's own description in the box, so the
# owner edits it instead of starting blank (Leonie's review, 28 Sep).
try:
    snap_ = sb('venues?listing_owner_email=not.is.null'
               '&webflow_cms_id=not.is.null&page_text_at=is.null'
               '&select=id,name,webflow_cms_id&limit=10') or []
except Exception as e:  # noqa: BLE001
    report.setdefault('warnings', []).append(f'page text read: {e}')
    snap_ = []

# Page upgrades a founder approved, or asked to undo, in the control
# centre (migration 125): written to the page within minutes.
try:
    upgrades_ = sb('rpc/upgrades_to_apply', method='POST',
                   body={'p_limit': 40}) or []
except Exception as e:  # noqa: BLE001
    # A warning, not an error: the first run after the upload can land
    # before the build has applied migration 125.
    report.setdefault('warnings', []).append(
        f'page upgrades read: {str(e)[:160]}')
    upgrades_ = []
report['upgrade_writes'] = len(upgrades_)

# Pages whose "has an owner" mark is not what it should be (migration
# 157): a space was claimed, or a claim turned out to be a test.
try:
    marks_ = sb('rpc/listing_owner_marks', method='POST', body={}) or []
except Exception as e:  # noqa: BLE001
    # A warning, not an error: the first run after the upload can land
    # before the build has applied migration 157.
    report.setdefault('warnings', []).append(
        f'owner marks read: {str(e)[:160]}')
    marks_ = []

# Live pages given a Location in the control centre (migration 173):
# an existing Location to put on, or a new one to wait for.
try:
    liveloc_ = sb('venues?webflow_cms_id=not.is.null'
                  '&or=(website_location_apply.not.is.null,'
                  'website_new_location.not.is.null)'
                  '&website_status=in.(released,published_hidden)'
                  '&select=id,name,webflow_cms_id,webflow_region_id,'
                  'website_location_apply,website_new_location'
                  '&limit=40') or []
except Exception as e:  # noqa: BLE001
    # A warning, not an error: the first run after the upload can land
    # before the build has applied migration 173.
    report.setdefault('warnings', []).append(
        f'live Locations read: {str(e)[:160]}')
    liveloc_ = []

# Cappuccino prices a founder added in the app (migration 386).
try:
    coffee_ = sb('rpc/coffee_prices_to_send', method='POST',
                 body={'p_limit': 20}) or []
except Exception as e:  # noqa: BLE001
    # A warning: the first run after the upload can land before the
    # build has applied migration 386.
    report.setdefault('warnings', []).append(
        f'cappuccino prices read: {str(e)[:160]}')
    coffee_ = []

# WiFi speeds tested at the space: by a visitor on the page, in the
# Nomad Maps app, or by the owner (migration 396).
try:
    wifi_ = sb('rpc/wifi_speeds_to_send', method='POST',
               body={'p_limit': 20}) or []
except Exception as e:  # noqa: BLE001
    report.setdefault('warnings', []).append(
        f'tested wifi speeds read: {str(e)[:160]}')
    wifi_ = []

# Area pages with no live space (migration 417): the page shows the
# nearest spaces, so it needs to know where the area is. Looked up once
# on Google: the Geocoding API (Essentials, $5 per 1,000 list price),
# or Text Search with only the place's position if Geocoding is refused
# for this key. An answer more than 40 km from the middle of the
# region's spaces is a wrong match ("Spinningfields" is listed under
# London): kept as 'far' and not used. Nothing is asked twice.
AREA_FAR_KM = 40


def _area_lookup(q, use_geocode):
    """(lat, lng, source) for a place name, or None. Raises
    PermissionError when the Geocoding API is refused for this key."""
    if use_geocode:
        url = ('https://maps.googleapis.com/maps/api/geocode/json?' +
               urllib.parse.urlencode({'address': q, 'key': PLACES_KEY}))
        with urllib.request.urlopen(url, timeout=20) as r:
            j = json.loads(r.read().decode())
        st = j.get('status')
        if st == 'REQUEST_DENIED':
            raise PermissionError(j.get('error_message') or st)
        res = j.get('results') or []
        if st != 'OK' or not res:
            return None
        loc = (res[0].get('geometry') or {}).get('location') or {}
        if loc.get('lat') is None:
            return None
        return loc['lat'], loc['lng'], 'geocode'
    j = _call('https://places.googleapis.com/v1/places:searchText',
              {'X-Goog-Api-Key': PLACES_KEY,
               'X-Goog-FieldMask': 'places.location',
               'Content-Type': 'application/json'},
              method='POST', body={'textQuery': q, 'maxResultCount': 1}) or {}
    pl = (j.get('places') or [{}])[0].get('location') or {}
    if pl.get('latitude') is None:
        return None
    return pl['latitude'], pl['longitude'], 'textsearch'


def fill_area_centres(rows):
    use_geocode, done = True, []
    for a in rows:
        q = ', '.join(x for x in (a.get('name'), a.get('region'),
                                  a.get('country')) if x)
        try:
            try:
                hit = _area_lookup(q, use_geocode)
            except PermissionError as e:
                report.setdefault('area_centres', []).append(
                    f'geocoding refused ({str(e)[:100]}), using Text Search')
                use_geocode = False
                hit = _area_lookup(q, False)
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(
                f"area centre {a.get('slug')}: {str(e)[:160]}")
            if 'daily Google limit' in str(e) or 'paused' in str(e):
                break
            continue
        now = datetime.datetime.now(datetime.timezone.utc).isoformat()
        patch = {'centre_source': 'none', 'centre_at': now}
        if hit:
            lat, lng, src = hit
            far = (a.get('rlat') is not None and a.get('rlng') is not None and
                   _km(lat, lng, a['rlat'], a['rlng']) > AREA_FAR_KM)
            patch['centre_source'] = 'far' if far else src
            if not far:
                patch['lat'], patch['lng'] = lat, lng
        try:
            sb(f"webflow_locations?id=eq.{urllib.parse.quote(str(a['id']))}",
               method='PATCH', body=patch, prefer='return=minimal')
            done.append(f"{a.get('slug')}: {patch['centre_source']}")
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(
                f"area centre save {a.get('slug')}: {str(e)[:160]}")
    if done:
        report.setdefault('area_centres', []).extend(done)


try:
    centres_ = sb('rpc/area_centres_needed', method='POST',
                  body={'p_limit': 80}) or []
except Exception as e:  # noqa: BLE001
    report.setdefault('warnings', []).append(
        f'area centres read: {str(e)[:160]}')
    centres_ = []
if centres_ and PLACES_KEY:
    fill_area_centres(centres_)


def find_homes():
    """The Google place of each checked coliving home (23 Dec 2026): its
    pin and Place ID, once per home, kept in facts.google with Google's own
    name and address so a wrong match is seen before a page is made. One
    Text Search each with name, address and position only (Pro, inside the
    free monthly allowance); ratings come later with the space itself."""
    rows = sb('coliving_candidates?stage=in.(checked,ready)&facts->google=is.null'
              '&website=not.is.null&select=id,name,town,country,facts&order=sort&limit=40') or []
    done = []
    for c in rows:
        facts = c.get('facts') or {}
        where = facts.get('address') or f"{c.get('town') or ''}, {c.get('country') or ''}"
        try:
            req = urllib.request.Request(
                'https://places.googleapis.com/v1/places:searchText',
                data=json.dumps({'textQuery': f"{c['name']}, {where}",
                                 'pageSize': 1}).encode(), method='POST',
                headers={'Content-Type': 'application/json',
                         'X-Goog-Api-Key': PLACES_KEY,
                         'X-Goog-FieldMask': 'places.id,places.displayName,'
                         'places.formattedAddress,places.location,places.businessStatus'})
            with urllib.request.urlopen(req, timeout=30) as r:
                hit = ((json.loads(r.read().decode()) or {}).get('places') or [None])[0]
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(f"home {c['name']}: {str(e)[:160]}")
            break
        facts['google'] = {
            'id': hit['id'], 'name': (hit.get('displayName') or {}).get('text'),
            'address': hit.get('formattedAddress'),
            'lat': (hit.get('location') or {}).get('latitude'),
            'lng': (hit.get('location') or {}).get('longitude'),
            'status': hit.get('businessStatus')} if hit else {'none': True}
        sb(f"coliving_candidates?id=eq.{c['id']}", method='PATCH',
           body={'facts': facts}, prefer='return=minimal')
        done.append(c['name'])
    if done:
        report['homes_found'] = done


if PLACES_KEY:
    try:
        find_homes()
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(f'homes: {str(e)[:160]}')

# ------------------------------------------------- word fixes
# Quinn's find-and-replace corrections (migration 420): any collection,
# one Webflow read and one write per item, then the item is published
# again if it was live. Nothing is written when the old text is gone.
def text_fixes():
    try:
        rows = sb('webflow_text_fixes?status=eq.pending&order=id.asc&limit=60') or []
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(f'word fixes read: {str(e)[:160]}')
        return
    groups = {}
    for r in rows:
        groups.setdefault((r['collection_id'], r['item_id']), []).append(r)
    tally = {'done': 0, 'not_found': 0, 'failed': 0}
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    for (coll, item_id), fixes in groups.items():
        results, err = [], None
        try:
            item = wf(f'/v2/collections/{coll}/items/{item_id}') or {}
            fd = item.get('fieldData') or {}
            if not item.get('id'):
                raise ValueError('item not found')
            new_fd, before = {}, {}
            for r in fixes:
                cur = new_fd.get(r['field'], fd.get(r['field']))
                cur = '' if cur is None else str(cur)
                n = cur.count(r['old_text']) if r['old_text'] else 0
                if n == 0:
                    results.append((r, 'not_found', 0, None))
                    continue
                before.setdefault(r['field'], cur)
                new_fd[r['field']] = cur.replace(r['old_text'], r['new_text'])
                results.append((r, 'done', n, before[r['field']]))
            if new_fd:
                wf_write(f'/v2/collections/{coll}/items/{item_id}', 'PATCH',
                         {'fieldData': new_fd})
                time.sleep(1.1)
                if not item.get('isDraft') and not item.get('isArchived') \
                        and item.get('lastPublished'):
                    wf_write(f'/v2/collections/{coll}/items/publish', 'POST',
                             {'itemIds': [item_id]})
                    time.sleep(1.1)
        except Exception as e:  # noqa: BLE001
            results = [(r, 'failed', None, None) for r in fixes]
            err = str(e)[:300]
        seen = set()
        for r, st, n, prev in results:
            body = {'status': st, 'replaced': n, 'done_at': now, 'error': err}
            if prev is not None and r['field'] not in seen:
                body['previous_value'] = prev
                seen.add(r['field'])
            try:
                sb(f"webflow_text_fixes?id=eq.{r['id']}", method='PATCH', body=body)
            except Exception:  # noqa: BLE001
                pass
            tally[st] += 1
        time.sleep(1.1)
    if rows:
        report['word_fixes'] = tally


if PUSH_ONLY:
    text_fixes()

if PUSH_ONLY and not queued and not requests_ and not retire_ and not listing_ \
        and not snap_ and not upgrades_ and not marks_ and not liveloc_ \
        and not coffee_ and not wifi_:
    finish(0)   # nothing to do: the common case, a second of runtime

if PUSH_ONLY:
    # Existing slugs (uniqueness) and the Maps embed key come from the
    # collection itself; read it only when there is work to do.
    try:
        items = wf_all(f'/v2/collections/{COLLECTION_ID}/items')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'webflow items: {e}')
        finish(1)

# The Webflow places are read every night, even with nothing queued,
# because the app's Region dropdown is a copy of them.
try:
    regions = wf_all(f'/v2/collections/{REGIONS_ID}/items')
    countries = wf_all(f'/v2/collections/{COUNTRIES_ID}/items')
    locations = wf_all(f'/v2/collections/{LOCATIONS_ID}/items')
except Exception as e:  # noqa: BLE001
    report['errors'].append(f'webflow places read: {e}')
    locations, regions, countries = [], [], []
country_by_id = {c['id']: c for c in countries}

# Copied on every run that gets this far (nightly, or a push run with
# work to do), so an item made by hand in Webflow, or by anything other
# than this script, reaches the app's pickers too. A "refresh" request
# from the app is exactly that: a run whose only job is this copy.
rows = region_rows(regions, country_by_id)
if rows:
    try:
        sb('webflow_regions?on_conflict=id', method='POST', body=rows,
           prefer='resolution=merge-duplicates,return=minimal')
        report['regions_copied'] = len(rows)
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'regions copy: {e}')
    # Spaces still without a country get one from the site's places or
    # the nearest Region (migration 119), so Verified is priced right.
    try:
        n = sb('rpc/fill_venue_countries', method='POST', body={})
        if n:
            report['countries_filled'] = n
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'country fill: {e}')

# Countries for the app's Region creator (66 rows; cheap, every run).
if countries:
    try:
        sb('webflow_countries?on_conflict=id', method='POST',
           body=[{'id': c['id'],
                  'name': (c.get('fieldData') or {}).get('name') or '',
                  'slug': (c.get('fieldData') or {}).get('slug'),
                  'updated_at': now} for c in countries
                 if not (c.get('isArchived') or c.get('isDraft'))],
           prefer='resolution=merge-duplicates,return=minimal')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'countries copy: {e}')


# ----------------------------------------------- Region and Location creators
# Requests the founder filled in the app. Each becomes a Webflow item
# built the way the existing ones are, published, wired both ways and
# copied into the app's pickers within the same run, so the spaces
# waiting for it are linked a few lines further down.
OG_LOGO = ('https://cdn.prod.website-files.com/64b6780f84d27e4bfd91f2d6/'
           '66f99bc56b6fd608f70a3bc8_66f99b3d1eebf91c37f1be01_nomadwise%2520logo.webp')


def taken_in(items):
    return {(i.get('fieldData') or {}).get('slug') for i in items}


def unique_slug(base, taken):
    slug_, n = base, 2
    while slug_ in taken:
        slug_ = f'{base}-{n}'
        n += 1
    return slug_


def rich(text):
    """An owner's description as page HTML. "## " is a heading; "### "
    a bold line; **words** bold (NODE Bali, 11 Dec 2026: these showed
    on the page as typed, stars and hashes included). A paragraph or a
    heading that only repeats the one before it is left out."""
    paras = [p.strip() for p in (text or '').split('\n') if p.strip()]
    out, last_p, last_kind = [], None, None
    for p in paras:
        if p.startswith('### '):
            kind, body = 'p', f"<strong>{p[4:].strip().strip('*').strip()}</strong>"
        elif p.startswith('## '):
            kind, body = 'h2', p[3:].strip().strip('*').strip()
        else:
            kind, body = 'p', re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', p)
        if kind == 'p':
            if body == last_p:
                continue
            last_p = body
        elif out and out[-1] == ('h2', body):
            continue
        out.append((kind, body))
    return ''.join(f'<{k}>{b}</{k}>' for k, b in out) if out else None


def create_and_publish(coll, fields):
    made = wf_write(f'/v2/collections/{coll}/items', 'POST',
                    {'isDraft': False, 'isArchived': False,
                     'fieldData': fields})
    item_id = (made or {}).get('id')
    if not item_id:
        raise RuntimeError(f'no id in response: {made}')
    time.sleep(0.6)
    wf_write(f'/v2/collections/{coll}/items/publish', 'POST',
             {'itemIds': [item_id]})
    time.sleep(0.6)
    return made


def create_region(req):
    country = country_by_id.get(req.get('country_id'))
    if not country:
        raise RuntimeError('country not found in Webflow')
    cname = country['fieldData'].get('name')
    name = req['name'].strip()
    fields = {
        'name': f'{name}, {cname}',
        # The slug the founder saw and approved in the form, else the
        # site's convention country-city.
        'slug': unique_slug(slugify(req.get('slug') or '')
                            or f'{slugify(cname)}-{slugify(name)}',
                            taken_in(regions)),
        'name-label': name,
        'country': country['id'],
        'category-label': f'Cafes & Coworking Spaces in {name}, {cname}',
        'h2-header': f'A little bit about {name}',
        'h2-description': rich(req.get('description')),
        'latitude': req.get('lat'),
        'longitude': req.get('lng'),
        'zoom-level': req.get('zoom') or 12,
        'zoom-level-full-page-map': (req.get('zoom') or 12) + 2,
        'turned-on': True,
        'has-more-than-one-place-in-region': True,
        'needs-scroll-on-number-of-locations': False,
        'opengraph-image': {'url': OG_LOGO},
        'locations': [],
    }
    fields = {k: v for k, v in fields.items() if v is not None}
    made = create_and_publish(REGIONS_ID, fields)
    regions.append(made)
    row = region_rows([made], country_by_id)
    for r in row:
        r['source'] = 'app'
    sb('webflow_regions?on_conflict=id', method='POST', body=row,
       prefer='resolution=merge-duplicates,return=minimal')
    return made


def create_country(req):
    """A Country page, made like the Regions: the same kind of fields,
    filtered to the ones the Countries collection actually has (read
    from its schema), so a field the collection lacks is never sent."""
    name = req['name'].strip()
    try:
        col = wf(f'/v2/collections/{COUNTRIES_ID}') or {}
        have = {f.get('slug') for f in (col.get('fields') or [])}
    except Exception:  # noqa: BLE001
        have = set()
    zoom = req.get('zoom') or 6
    wanted = {
        'name': name,
        'slug': unique_slug(slugify(req.get('slug') or '') or slugify(name),
                            taken_in(countries)),
        'name-label': name,
        'category-label': f'Cafes & Coworking Spaces in {name}',
        'h2-header': f'A little bit about {name}',
        'h2-description': rich(req.get('description')),
        'latitude': req.get('lat'),
        'longitude': req.get('lng'),
        'zoom-level': zoom,
        'zoom-level-full-page-map': zoom + 2,
        'turned-on': True,
        'opengraph-image': {'url': OG_LOGO},
        'regions': [],
    }
    fields = {k: v for k, v in wanted.items()
              if v is not None and (not have or k in have)}
    made = create_and_publish(COUNTRIES_ID, fields)
    countries.append(made)
    country_by_id[made['id']] = made
    cf = made['fieldData']
    sb('webflow_countries?on_conflict=id', method='POST',
       body=[{'id': made['id'], 'name': name, 'slug': cf.get('slug'),
              'updated_at': now}],
       prefer='resolution=merge-duplicates,return=minimal')
    return made


def create_location(req):
    region = next((r for r in regions if r['id'] == req.get('region_id')), None)
    if not region:
        raise RuntimeError('region not found in Webflow')
    rf = region['fieldData']
    country = country_by_id.get(rf.get('country'))
    cname = (country or {}).get('fieldData', {}).get('name') or ''
    rlabel = rf.get('name-label') or rf.get('name')
    name = req['name'].strip()
    # Asked for twice (two spaces in the same new area, 1 and 2 Dec
    # 2026: Wynwood and Udyog Vihar were each made twice): a Location of
    # this name in this Region already on the site is used, not copied.
    for loc in locations:
        lf0 = loc.get('fieldData') or {}
        if (not loc.get('isArchived') and lf0.get('region-3') == region['id']
                and _norm(lf0.get('name-label') or '') == _norm(name)):
            return loc
    # Written on the New Location page, or the usual pattern
    # (migration 374, 1 Dec 2026).
    site_name = (req.get('site_name') or '').strip() or f'{name}, {rlabel}'
    label = ((req.get('label') or '').strip()
             or f'Cafes & Coworking Spaces in {name}, {rlabel}')
    fields = {
        'name': site_name,
        'slug': unique_slug(
            slugify(req.get('slug') or '')
            or f'{slugify(cname)}-{slugify(rlabel)}-{slugify(name)}'.strip('-'),
            taken_in(locations)),
        'name-label': name,
        'country': country['id'] if country else None,
        'region-3': region['id'],
        'region-2': [region['id']],
        'location-id': f'filter-{slugify(name)}',
        'category-label': label,
        'h2-header': f'A little bit about {name}',
        'h2-description': rich(req.get('description')),
        'turned-on': True,
        'has-more-than-one-place-in-location': False,
    }
    fields = {k: v for k, v in fields.items() if v is not None}
    made = create_and_publish(LOCATIONS_ID, fields)
    locations.append(made)
    # The other direction: the Region lists its Locations.
    have = list(rf.get('locations') or [])
    if made['id'] not in have:
        have.append(made['id'])
        wf_write(f'/v2/collections/{REGIONS_ID}/items/{region["id"]}',
                 'PATCH', {'fieldData': {'locations': have}})
        rf['locations'] = have
        time.sleep(0.6)
        wf_write(f'/v2/collections/{REGIONS_ID}/items/publish', 'POST',
                 {'itemIds': [region['id']]})
        time.sleep(0.6)
    lf = made['fieldData']
    sb('webflow_locations?on_conflict=id', method='POST',
       body=[{'id': made['id'], 'name': name, 'slug': lf.get('slug'),
              'region_id': region['id'], 'country': cname or None,
              'source': 'app', 'updated_at': now}],
       prefer='resolution=merge-duplicates,return=minimal')
    return made


for req in requests_:
    try:
        if req['kind'] == 'refresh':
            # The copy above already happened; just close the request.
            sb(f"taxonomy_requests?id=eq.{req['id']}", method='PATCH',
               body={'status': 'created', 'done_at': now},
               prefer='return=minimal')
            report['refreshed'] = True
            continue
        made = (create_region(req) if req['kind'] == 'region'
                else create_country(req) if req['kind'] == 'country'
                else create_location(req))
        sb(f"taxonomy_requests?id=eq.{req['id']}", method='PATCH',
           body={'status': 'created', 'webflow_id': made['id'],
                 'slug': made['fieldData'].get('slug'), 'done_at': now},
           prefer='return=minimal')
        report.setdefault('taxonomy_created', []).append(
            {'kind': req['kind'], 'name': req['name'],
             'slug': made['fieldData'].get('slug')})
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f"create {req.get('kind')} {req.get('name')}: {e}")
        try:
            sb(f"taxonomy_requests?id=eq.{req['id']}", method='PATCH',
               body={'status': 'failed', 'error': str(e)[:300], 'done_at': now},
               prefer='return=minimal')
        except Exception:  # noqa: BLE001
            pass

# ------------------------------------------------ Locations on live pages
# A live page with no Location, given one in the control centre
# (migration 173): its Location is set on the Webflow item and the
# item published again. A new Location asked for by name is linked as
# soon as it exists in the page's Region (made above, in this run or an
# earlier one).
def _loc_key(x):
    return _norm(x or '')


for v in liveloc_:
    try:
        loc = None
        if v.get('website_location_apply'):
            loc = next((l for l in locations
                        if l['id'] == v['website_location_apply']), None)
            if not loc:
                raise RuntimeError('that Location is not in Webflow')
        else:
            want = _loc_key(v.get('website_new_location'))
            loc = next((l for l in locations
                        if not l.get('isArchived')
                        and v.get('webflow_region_id') in (
                            [(l.get('fieldData') or {}).get('region-3')]
                            + list((l.get('fieldData') or {}).get('region-2')
                                   or []))
                        and _loc_key((l.get('fieldData') or {}).get('name-label')
                                     or (l.get('fieldData') or {}).get('name'))
                        == want), None)
            if not loc:
                continue   # not made yet: next run
        lf = loc.get('fieldData') or {}
        cms = v['webflow_cms_id']
        patch_ = {'locations': loc['id'],
                  'locations-label': lf.get('name-label')}
        # The heading names the area too ("<name> in <area> - <region>").
        # A heading this sync made itself follows the page to its new
        # Location; one written by hand is left as it is (SwissOffices
        # Astoria, 12 Nov 2026: filed under Levent, it is in Şişli).
        try:
            item_ = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
            time.sleep(0.6)
            ifd_ = item_.get('fieldData') or {}
            region_ = next((r for r in regions
                            if r['id'] == v.get('webflow_region_id')), None)
            rlabel_ = ((region_ or {}).get('fieldData') or {}).get('name-label')
            if rlabel_ and ifd_.get('h1-label'):
                ours_ = {h1_label(v['name'], a, rlabel_)
                         for a in (ifd_.get('locations-label') or None, None)}
                if ifd_.get('h1-label') in ours_:
                    patch_['h1-label'] = h1_label(
                        v['name'], lf.get('name-label'), rlabel_)
        except Exception:  # noqa: BLE001
            pass
        wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}', 'PATCH',
                 {'fieldData': patch_})
        time.sleep(1.1)
        wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish', 'POST',
                 {'itemIds': [cms]})
        time.sleep(1.1)
        sb(f"venues?id=eq.{v['id']}", method='PATCH',
           body={'webflow_location_id': loc['id'],
                 'website_location_override': loc['id'],
                 'website_location_apply': None,
                 'website_new_location': None,
                 'website_location_applied_at': now,
                 'website_location_error': None},
           prefer='return=minimal')
        report.setdefault('locations_set_on_live_pages', []).append(
            {'name': v['name'], 'location': lf.get('name-label')})
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f"live Location {v.get('name')}: {e}")
        try:
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'website_location_error': str(e)[:300]},
               prefer='return=minimal')
        except Exception:  # noqa: BLE001
            pass


# ------------------------------------------------------------ retiring pages
# A listing whose place has closed for good: both CMS items come off the
# live site and are archived, the old address gets a redirect to the
# city page (a redirect goes live with the next site publish, which
# stays in the founder's hands), and the slug is released by renaming
# the archived item, so the address is free and plainly not in use.
SITE_ID = '64b6780f84d27e4bfd91f236'


def retire_target(v, fd):
    """Where a retired page's address sends people: the page of its
    region (Jonathan, 24 Nov 2026: "the new redirect should be the
    region page ideally ... for all instances where it simply results in
    /coworking"). The region comes from the listing itself, then from
    our own record of it, then from its location; with none, the
    country page; only with nothing at all, the coworking page."""
    def slug_of(items, item_id):
        it = next((x for x in items if item_id and x['id'] == item_id), None)
        return ((it or {}).get('fieldData') or {}).get('slug')
    region_id = _one_ref(fd.get('region-2')) or v.get('webflow_region_id')
    if not slug_of(regions, region_id):
        loc = next((x for x in locations
                    if x['id'] == v.get('webflow_location_id')), None)
        lf = (loc or {}).get('fieldData') or {}
        region_id = lf.get('region-3') or _one_ref(lf.get('region-2'))
    slug_ = slug_of(regions, region_id)
    if slug_:
        return f'/region/{slug_}'
    slug_ = slug_of(countries, _one_ref(fd.get('country')))
    if slug_:
        return f'/country/{slug_}'
    return '/coworking'


def retire_page(v):
    cms = v['webflow_cms_id']
    item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
    fd = item.get('fieldData') or {}
    slug_ = fd.get('slug') or v.get('webflow_slug') or ''
    note = {'from': f'/coworking/{slug_}' if slug_ else None,
            'to': None, 'redirect': None, 'images': None,
            'retired_at': datetime.datetime.now(datetime.timezone.utc).isoformat()}
    note['to'] = retire_target(v, fd)
    # Off the live site, then archived, then the slug released. Images
    # entry first so nothing live ever points at an archived one.
    img_id = fd.get('image-reference')
    for coll, item_id in ((IMAGES_ID, img_id), (COLLECTION_ID, cms)):
        if not item_id:
            continue
        # A listing someone already unpublished by hand has nothing live
        # to take off, and Webflow answers that with a 500 (KoHub, 22 Nov
        # 2026): go straight to archiving it.
        if coll == COLLECTION_ID and item and not item.get('lastPublished'):
            pass
        else:
            try:
                wf_write(f'/v2/collections/{coll}/items/{item_id}/live', 'DELETE', None)
            except urllib.error.HTTPError as e:
                if e.code not in (404, 409):
                    raise
        time.sleep(0.6)
        body = {'isArchived': True, 'isDraft': True}
        if coll == COLLECTION_ID and slug_:
            body['fieldData'] = {'slug': f'closed-{slug_}'[:120]}
        wf_write(f'/v2/collections/{coll}/items/{item_id}', 'PATCH', body)
        time.sleep(0.6)
        if coll == IMAGES_ID:
            note['images'] = 'archived'
    if slug_:
        try:
            wf_write(f'/v2/sites/{SITE_ID}/redirects', 'POST',
                     {'fromUrl': note['from'], 'toUrl': note['to']})
            note['redirect'] = 'added (live on the next site publish)'
        except urllib.error.HTTPError as e:
            # Most likely the token lacks the sites:write scope; the app
            # shows from and to so it can be added by hand.
            note['redirect'] = f'not added ({e.code}); add it in Webflow by hand'
    return note


def retire_ticks(v):
    # The founder's own two steps (redirect, sitemap) can be ticked in
    # the app as soon as Retire is pressed (Jonathan, 9 Nov 2026: "i
    # want to instantly get what I need to do"): kept when the note is
    # written here.
    old = v.get('website_retire_note')
    old = old if isinstance(old, dict) else {}
    return {k: old[k] for k in ('redirect_done', 'sitemap_done') if k in old}


for v in retire_:
    try:
        note = retire_page(v)
        note.update(retire_ticks(v))
        sb(f"venues?id=eq.{v['id']}", method='PATCH',
           body={'website_retired_at': note['retired_at'],
                 'website_retire_note': note,
                 'website_status': 'retired',
                 'website_synced_at': now},
           prefer='return=minimal')
        report.setdefault('retired', []).append(
            {'name': v.get('name'), 'from': note['from'], 'to': note['to'],
             'redirect': note['redirect']})
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f"retire {v.get('name')}: {e}")
        try:
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'website_retire_note': {'error': str(e)[:300],
                                             **retire_ticks(v)}},
               prefer='return=minimal')
        except Exception:  # noqa: BLE001
            pass

# ------------------------------------------------------------ listing plans
# The app's plan becomes the page's fields: Verified switch (the old
# premium-member slug), Enquiries On (booking-engine), Listing Rank
# (booking-model: "0" for free; "1" for a Verified page until the
# nightly rotation gives it a "9xx" rank; sorted Z to A) and the
# Enquiry Email (coworking-space-email-3). A live page is republished
# so the badge shows within minutes; a draft just gets the fields.
DEFAULT_ENQUIRY_EMAIL = 'spaces@nomadwise.io'  # migration 237: coworking mail lives in spaces@
# The Request a booking button links to a form on Nomad Maps that the
# booking-requests build adds; until then the switch stays off for
# everyone so no page shows a button that leads nowhere.
ENQUIRIES_LIVE = True   # the form shipped with migration 66


# Price lines the sync writes into More Info. Anything else in More
# Info (older pages carry notes there, "Can get busy on weekends")
# is left as it is.
PRICE_LINE = re.compile(
    r'<p>\s*<strong>\s*(?:Day pass|Week pass|Month pass|Cappuccino)\s*:?\s*</strong>.*?</p>'
    # The written price list at the end (lean prices, 2 Dec 2026,
    # webflow_products.py): kept apart from the description like the
    # lines above, and kept when the description is rewritten.
    r'|<h3>\s*Prices at\b.*\Z',
    re.I | re.S)


def owner_fields(v, item=None):
    """What an owner wrote in their Owner account, once a founder put
    it on the page (venues.owner_content), as Webflow fields:
    description into Best Text, prices into More Info, the facts and
    hours into their columns, links, and for a Verified page the
    message that replaces the advert slot (one JSON field the site's
    snippet renders; see docs/OWNER_ACCOUNT.md)."""
    oc = v.get('owner_content') or {}
    # The owner's Wi-Fi test done at the space (migration 262) goes in
    # Average Internet Speed, owner content or not.
    wifi_out = {}
    if v.get('wifi_owner_tested_at') and v.get('wifi_speed_mbps'):
        wifi_out['average-internet-speed'] = v['wifi_speed_mbps']
    # The space's own hours (venues.opening_hours, set in the control
    # centre or from an owner's change) go on the page, owner content
    # or not (Jonathan, 9 Nov 2026: The Capsule's new hours were saved
    # but the page kept the old ones; migration 300 asks for this sync
    # whenever the hours change on a page that is live).
    if v.get('opening_hours'):
        wifi_out.update(day_fields(v))
    # Tags one of us added from a visitor's suggestion (migration 332,
    # "Add these tags" in Quality > Suggestions): written on any page,
    # owner content or not, and only those tags.
    pending = v.get('tags_pending') if isinstance(
        v.get('tags_pending'), dict) else {}
    on_page = (item or {}).get('fieldData') or {}
    for col, slug_, label in (*TAG_FIELDS, *MORE_TAGS):
        # (a field that already says yes keeps its own word)
        if pending.get(col) is True and v.get(col) is True \
                and yes(on_page.get(slug_)) is not True:
            wifi_out[slug_] = label
    if not oc and not v.get('owner_content_at'):
        return wifi_out
    out = dict(wifi_out)
    desc = no_dashes((oc.get('description') or '').strip())
    # Unchanged from the page's own text (the box starts filled with
    # it): leave the page's formatting alone.
    if desc and desc == (v.get('page_description') or '').strip():
        desc = ''
    # More Info is the description visitors see on the page; Best Text
    # is used elsewhere on the site. The owner's description goes into
    # both (Jonathan, 29 Sep 2026).
    if desc:
        out['best-text'] = rich(html_escape(desc))
    prices = oc.get('prices') or {}
    # Day, week and month passes follow the description in More Info,
    # one line each. The cappuccino goes only into its own field
    # (Cappuccino Price), never as a line in More Info.
    lines = []
    # A page with its own prices box (live products) shows the passes
    # there already, so the lines would say the same thing twice
    # (Jonathan, 12 Dec 2026, NODE Bali: "the prices are already
    # set"). They are left out, and any written before are removed.
    boxed = bool(sb(f"venue_products?venue_id=eq.{v['id']}&status=eq.live"
                    f"&select=id&limit=1"))
    for key, label in (('day', 'Day pass'), ('week', 'Week pass'),
                       ('month', 'Month pass')):
        val = (prices.get(key) or '').strip()
        if val and not boxed:
            lines.append(f'<p><strong>{label}:</strong> {html_escape(val)}</p>')
    existing = ((item or {}).get('fieldData') or {}).get('more-info-rich-text') or ''
    if desc:
        kept = rich(html_escape(desc))
    else:
        # Description unchanged: keep the page's own text as it is,
        # without any price lines written before.
        kept = PRICE_LINE.sub('', str(existing)).strip()
        if re.sub(r'<[^>]+>|\s|&nbsp;', '', kept) == '':
            kept = ''
    block = ''.join(m.group(0) for m in PRICE_LINE.finditer(str(existing))
                    if m.group(0).lower().startswith('<h3'))
    more = kept + ''.join(lines) + block
    if more != str(existing):
        out['more-info-rich-text'] = more
    coffee = (prices.get('coffee') or '').strip()
    if coffee:
        out['price-of-coffee'] = coffee
    if v.get('website'):
        out['website-url'] = v['website']
    if v.get('instagram'):
        out['instagram'] = v['instagram']
    wa = (oc.get('whatsapp') or '').strip()
    if wa:
        digits = re.sub(r'[^0-9]', '', wa)
        if digits:
            out['whatsapp'] = f'https://wa.me/{digits}'
    out.update(day_fields(v))
    for col, slug_, label in (*TAG_FIELDS, *MORE_TAGS):
        # The six tags of migration 218 were never read here, so an
        # owner's tick for one of them did not reach the page. A tick
        # goes on now where the page's field is empty or says no; a
        # field that already says yes keeps its own word, and "No" is
        # still left to the page for those six (not known how the
        # template shows the word).
        if col in MORE_TAG_COLS:
            if v.get(col) is True and yes(on_page.get(slug_)) is not True:
                out[slug_] = label
        elif v.get(col) is not None:
            out[slug_] = word(v.get(col), label)
    m = oc.get('mention') or {}
    if v.get('listing_tier') == 'verified' and (m.get('title') or '').strip():
        out['discount-available-2'] = json.dumps({
            'kind': (m.get('kind') or 'Event')[:20],
            'title': no_dashes(m.get('title') or '')[:90],
            'body': no_dashes(m.get('body') or '')[:300],
            'cta': (m.get('cta') or 'Find out more')[:40],
            'url': (m.get('url') or '')[:300],
        }, ensure_ascii=False)
    else:
        out['discount-available-2'] = ''
    return out


def owner_mark_of(raw):
    """Does the page's "Nomadwise Offers" field say the space has an
    owner? (See owner_marks below.)"""
    try:
        d = json.loads(raw) if str(raw or '').strip().startswith('{') else {}
    except ValueError:
        return False
    return isinstance(d, dict) and bool(d.get('claimed'))


def with_owner_mark(raw, marked):
    """The field's text with the owner mark set or taken away, and the
    owner's message (if there is one) kept as it is. Empty when there
    is neither, so the Designer's "is set" test stays true to it."""
    try:
        d = json.loads(raw) if str(raw or '').strip().startswith('{') else {}
    except ValueError:
        d = {}
    if not isinstance(d, dict):
        d = {}
    if marked:
        d['claimed'] = True
    else:
        d.pop('claimed', None)
    return json.dumps(d, ensure_ascii=False) if d else ''


def plain_text(html):
    """A page's rich text as plain paragraphs, for the Owner account's
    description box (the same shape rich() turns back into HTML)."""
    import html as _html
    if not html:
        return ''
    t = str(html)
    # Headings keep their shape as "## " lines; rich() turns them back.
    t = re.sub(r'(?is)<h[1-6][^>]*>(.*?)</h[1-6]>',
               lambda m: '\n## ' + re.sub(r'<[^>]+>', '', m.group(1)).strip() + '\n', t)
    t = re.sub(r'(?i)<br\s*/?>', '\n', t)
    t = re.sub(r'(?i)</(p|h[1-6]|li|div|blockquote)>', '\n', t)
    t = re.sub(r'<[^>]+>', '', t)
    t = _html.unescape(t).replace('\u00a0', ' ')
    lines = [ln.strip() for ln in t.split('\n')]
    return '\n\n'.join(ln for ln in lines if ln).strip()


def no_dashes(t):
    """Owners' words go on the page without long dashes (they read as
    machine-written): "tables—and" and "tables - and" become
    "tables, and". Hyphens inside words (high-speed) stay."""
    # A range of numbers keeps its meaning: "2–10 people" is "2 to 10
    # people", not "2, 10 people" (NODE Bali, 11 Dec 2026).
    t = re.sub(r'(?<=\d)\s*[\u2014\u2013]\s*(?=\d)', ' to ', str(t or ''))
    t = re.sub(r'\s*[\u2014\u2013]\s*', ', ', t)
    t = re.sub(r'\s+-\s+', ', ', t)
    t = re.sub(r',\s*,', ',', t)
    return re.sub(r'[ \t]{2,}', ' ', t)


def html_escape(t):
    return (str(t).replace('&', '&amp;').replace('<', '&lt;')
            .replace('>', '&gt;'))


_field_types = None


def field_types():
    """slug -> Webflow field type for the Coworking collection, read
    once. Lets owner-typed values be shaped to what the field takes
    (a Link needs https://, a Number needs a number), instead of a
    400 from Webflow that stops the whole listing update."""
    global _field_types
    if _field_types is None:
        try:
            col = wf(f'/v2/collections/{COLLECTION_ID}') or {}
            _field_types = {f.get('slug'): f.get('type')
                            for f in (col.get('fields') or [])}
        except Exception:  # noqa: BLE001
            _field_types = {}
    return _field_types


def as_link(val, kind=None):
    t = str(val or '').strip()
    if not t:
        return None
    if kind == 'instagram' and not re.match(r'https?://', t):
        if re.match(r'(www\.)?instagram\.com/', t, re.I):
            return 'https://' + t
        return 'https://www.instagram.com/' + t.lstrip('@').strip('/')
    if not re.match(r'https?://', t):
        t = 'https://' + t
    return t


def shape_fields(fields):
    """Make each value fit its Webflow field type; drop what cannot."""
    types = field_types()
    out = {}
    for slug_, val in fields.items():
        ftype = types.get(slug_)
        if val is None or ftype is None:
            out[slug_] = val
            continue
        if ftype == 'Link':
            link = as_link(val, 'instagram' if slug_ == 'instagram' else None)
            if link:
                out[slug_] = link
        elif ftype == 'Number':
            m = re.search(r'[0-9]+(?:[.,][0-9]+)?', str(val))
            if m:
                out[slug_] = float(m.group(0).replace(',', '.'))
        elif ftype == 'Switch':
            out[slug_] = bool(val)
        elif ftype in ('PlainText', 'RichText', 'Email', 'Phone'):
            out[slug_] = str(val)
        else:
            out[slug_] = val
    return out


def rename_fields(v, fd, fields):
    """An owner's new name, approved in the control centre (migration
    411): the page's name, heading, title, description line and prices
    heading. The slug stays, so links and Google keep the page. Only
    run while venues.name_page_from is set, so names that differ from
    the page for other reasons are left alone."""
    new = (v.get('name') or '').strip()
    old = (fd.get('name') or '').strip()
    if not new or new == old:
        return {}
    area, region = fd.get('locations-label'), fd.get('region-label')
    out = {'name': new, 'h1-label': h1_label(new, area, region, keep=True)}
    t = str(fd.get('title-tag') or '')
    if ':' in t:
        out['title-tag'] = new + t[t.index(':'):]
    else:
        kind = ('Coliving' if v.get('type') == 'coliving' else
                'Coworking Space' if v.get('type') == 'coworking' else 'Cafe')
        out['title-tag'] = (f"{new}: {kind} with WiFi in {region}"
                            if region else new)
    meta = str(fd.get('meta-description') or '')
    out['meta-description'] = (meta.replace(old, new) if old and old in meta
                               else DESCRIPTION + new)
    for f in ('more-info-rich-text', 'best-text'):
        txt = fields.get(f, fd.get(f))
        if isinstance(txt, str) and old and old in txt:
            out[f] = txt.replace(old, new)
    return out


def sync_listing(v):
    cms = v['webflow_cms_id']
    verified = v.get('listing_tier') == 'verified'
    email = (v.get('listing_enquiry_email') or '').strip() or DEFAULT_ENQUIRY_EMAIL
    item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
    fd = item.get('fieldData') or {}
    # The old booking engine (payment through Stripe) still runs on a
    # few pages and reads the same three fields under their old
    # meaning: there "booking-model" holds how the customer pays
    # ("Deposit", or anything else for the full price), not a rank, and
    # the email is where its bookings go. Seen 7 Oct 2026 with
    # Workspace 6, the day its owner was sent the claim link: a free
    # claim would have switched the engine off on the page and sent
    # its bookings back to hello@. So a page that is not Verified
    # keeps those three fields when the old engine is on. The sign of
    # it: bookings on while the page's Verified switch is off, which
    # this sync never writes (it sets the two together). What the
    # model says does not count: Workspace 6 was set to "1" by hand
    # that day, for full payment. (Verified takes the fields over, as
    # before; a page leaving Verified still has its switch on when
    # this runs, so it is reset as before.)
    old_engine = (not verified and bool(fd.get('booking-engine'))
                  and not bool(fd.get('premium-member')))
    fields = {'premium-member': verified}
    if old_engine:
        report.setdefault('old_booking_engine_kept', []).append(
            v.get('name'))
    else:
        fields.update({
            'booking-engine': verified and ENQUIRIES_LIVE,
            'booking-model': '1' if verified else '0',
            'coworking-space-email-3': (email if verified
                                        else DEFAULT_ENQUIRY_EMAIL),
        })
    fields.update(owner_fields(v, item))
    if v.get('name_page_from'):
        fields.update(rename_fields(v, fd, fields))
    # The owner's message and the owner mark share one field: a listing
    # sync rewrites the message and leaves the mark as the page has it
    # (owner_marks, below, is the only thing that sets or clears it).
    if 'discount-available-2' in fields:
        fields['discount-available-2'] = with_owner_mark(
            fields['discount-available-2'],
            owner_mark_of(fd.get('discount-available-2')))
    fields = shape_fields(fields)
    wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}', 'PATCH',
             {'fieldData': fields})
    time.sleep(0.6)
    live = not item.get('isDraft') and not item.get('isArchived') \
        and item.get('lastPublished')
    # The owner's own photos replace the page's photos (its Images
    # entry), with the big layout when there are four or more.
    photos = [str(u) for u in ((v.get('owner_content') or {}).get('photos') or [])
              if str(u).startswith('http')][:5]
    img_id = (item.get('fieldData') or {}).get('image-reference')
    if photos and img_id:
        caption = (item.get('fieldData') or {}).get('h1-label') or v.get('name') or ''
        fd_slug = (item.get('fieldData') or {}).get('slug') or ''
        ifd = {'has-enough-images': len(photos) > 3}
        for n in range(1, 6):
            suffix = '' if n == 1 else f'-{n}'
            if n <= len(photos):
                alt = caption if n == 1 else f'{caption} {n}'
                ifd[f'image{suffix}'] = {
                    'url': web_photo(photos[n - 1],
                                     fd_slug or caption), 'alt': alt}
                ifd[f'alt-text{suffix}'] = alt
                ifd[f'image-title{suffix}'] = caption
            else:
                ifd[f'image{suffix}'] = None
        wf_write(f'/v2/collections/{IMAGES_ID}/items/{img_id}', 'PATCH',
                 {'fieldData': ifd})
        time.sleep(0.6)
        if live:
            wf_write(f'/v2/collections/{IMAGES_ID}/items/publish', 'POST',
                     {'itemIds': [img_id]})
            time.sleep(0.6)
    if live:
        wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish', 'POST',
                 {'itemIds': [cms]})
        time.sleep(0.6)
    return {'verified': verified,
            'email': (fields.get('coworking-space-email-3')
                      or fd.get('coworking-space-email-3')),
            'republished': bool(live)}


for v in listing_:
    try:
        done = sync_listing(v)
        body_ = {'listing_synced_at': now, 'listing_sync_error': None,
                 'webflow_verified': done['verified']}
        if v.get('tags_pending') is not None:
            body_['tags_pending'] = None   # on the page now
        if v.get('name_page_from'):
            body_['name_page_from'] = None  # the new name is on the page
        sb(f"venues?id=eq.{v['id']}", method='PATCH', body=body_,
           prefer='return=minimal')
        report.setdefault('listings_synced', []).append(
            {'name': v.get('name'), **done})
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f"listing plan {v.get('name')}: {e}")
        try:
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'listing_sync_error': str(e)[:300]},
               prefer='return=minimal')
        except Exception:  # noqa: BLE001
            pass

# -------------------------------------------------------- owner mark
# A page whose space has an owner should not go on saying "Own or
# manage this space? Claim this listing for free" (a friend of
# Jonathan's saw it on Lisbon-Cowork an hour after it was claimed,
# 7 Oct 2026). The collection has no field to spare, so the mark rides
# in "Nomadwise Offers" beside the owner's message, as {"claimed":
# true}: the field is then set, and the template shows "Managed by its
# owner" where it is set and the claim line where it is not
# (conditional visibility, docs/OWNER_ACCOUNT.md). Only that one field
# is touched here. Which pages: listing_owner_marks() in the database
# (an owner's address on the space, test claims left out), and only
# those whose mark is not yet what it should be.
def owner_marks():
    if not marks_:
        return
    done = []
    for r in marks_[:60]:
        cms, want = r.get('cms_id'), bool(r.get('has_owner'))
        try:
            # Read fresh: a listing sync earlier in this run may have
            # just rewritten the same field (the owner's message).
            try:
                item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}')
            except urllib.error.HTTPError as e:
                if e.code != 404:
                    raise
                item = None
            if item:
                fd = item.get('fieldData') or {}
                cur = fd.get('discount-available-2') or ''
                # Something that looks like a message but cannot be
                # read is left for a person: never written over.
                if str(cur).strip().startswith('{'):
                    try:
                        json.loads(cur)
                    except ValueError:
                        raise RuntimeError(
                            'Nomadwise Offers holds text that cannot be '
                            'read; left as it is') from None
                new = with_owner_mark(cur, want)
                if new != cur:
                    wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}',
                             'PATCH',
                             {'fieldData': {'discount-available-2': new}})
                    time.sleep(0.6)
                # Published also when the text was already there: an
                # earlier run may have stopped between the two calls.
                if not item.get('isDraft') and not item.get('isArchived') \
                        and item.get('lastPublished'):
                    wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish',
                             'POST', {'itemIds': [cms]})
                    time.sleep(0.6)
            # A page that is no longer in the collection has nothing to
            # mark: note it as done so it is not asked for again.
            sb(f"venues?id=eq.{r['venue_id']}", method='PATCH',
               body={'page_owner_mark': want}, prefer='return=minimal')
            done.append({'name': r.get('name'), 'has_owner': want,
                         'page': bool(item)})
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(
                f"owner mark {r.get('name')}: {str(e)[:160]}")
            # Asked for again in six hours, not every ten minutes: a
            # waiting mark makes the small run read the whole site.
            try:
                sb(f"venues?id=eq.{r['venue_id']}", method='PATCH',
                   body={'page_owner_mark_tried_at': now},
                   prefer='return=minimal')
            except Exception:  # noqa: BLE001
                pass
    if done:
        report['owner_marks'] = done


owner_marks()

# ----------------------------------------------------- page upgrades
# One approved change (migration 125) is one field on one page: the
# search description goes into Meta Description, a page description
# into More Info. Just before writing, the row is claimed in the
# database (upgrade_begin), which also keeps the text being replaced
# for Undo; a row the founder took back or reworded since this run
# read it is left alone. A page that is live is republished, also
# when the text is already there (an earlier run may have stopped
# between the write and the publish).
UPGRADE_FIELD = {'search_description': 'meta-description',
                 'description': 'more-info-rich-text',
                 # The page title Google shows (the template's SEO
                 # title is this field), migration 129.
                 'title': 'title-tag'}


def words_in(html):
    return len(re.sub(r'<[^>]+>|&nbsp;', ' ', str(html or '')).split())


def apply_upgrade(u):
    cms = u['webflow_cms_id']
    field = UPGRADE_FIELD[u['kind']]
    item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
    if not item.get('id'):
        raise ValueError('The page could not be found on the website.')
    current = str((item.get('fieldData') or {}).get(field) or '')
    if u['status'] == 'undo_requested':
        new = str(u.get('previous_value') or '')
    elif u['kind'] == 'description':
        # Price lines the sync wrote stay under the new text. Lines
        # starting "## " become headings, the rest paragraphs.
        prices = ''.join(m.group(0) for m in PRICE_LINE.finditer(current))
        new = (rich(html_escape((u.get('final_text') or '').strip())) or '') \
            + prices
    else:
        new = ' '.join((u.get('final_text') or '').split())
    if not sb('rpc/upgrade_begin', method='POST',
              body={'p_id': u['id'], 'p_text': u.get('final_text'),
                    'p_previous': current}):
        return None
    # Three Webflow calls a page; the pauses keep a full run under
    # Webflow's per-minute limit.
    if new != current:
        wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}', 'PATCH',
                 {'fieldData': {field: new or None}})
        time.sleep(1.1)
    live = not item.get('isDraft') and not item.get('isArchived') \
        and item.get('lastPublished')
    if live:
        wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish', 'POST',
                 {'itemIds': [cms]})
        time.sleep(1.1)
    words = (words_in(PRICE_LINE.sub('', new))
             if u['kind'] == 'description' else None)
    return current, words


IMAGE_SLOTS = ('image', 'image-2', 'image-3', 'image-4', 'image-5')
# The links Webflow gave the photos after copying them in (page id ->
# links), so the database holds the site's own addresses and a second
# top-up does not send the pasted links again.
hosted_photos = {}


def slot_urls(ifd):
    """The link in each of the five photo slots (None when empty)."""
    out = []
    for k in IMAGE_SLOTS:
        val = (ifd or {}).get(k)
        out.append(val.get('url') if isinstance(val, dict) and val.get('url')
                   else None)
    return out


def apply_photos(u):
    """A founder's photo list for a live page (migration 127), written
    into the page's Images entry: a slot whose link is unchanged is
    left alone, a new link is handed to Webflow (which copies the
    picture in), a slot beyond the list is emptied. Returns the links
    that were there before, as the JSON the database keeps for Undo."""
    cms = u['webflow_cms_id']
    # Up to six Webflow calls a page; the pauses keep a full run under
    # Webflow's per-minute limit.
    item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
    time.sleep(1.1)
    if not item.get('id'):
        raise ValueError('The page could not be found on the website.')
    fd = item.get('fieldData') or {}
    img_id = fd.get('image-reference')
    if not img_id:
        raise ValueError('This page has no Images entry on the website.')
    img = wf(f'/v2/collections/{IMAGES_ID}/items/{img_id}') or {}
    time.sleep(1.1)
    if not img.get('id'):
        raise ValueError('The Images entry could not be found on the website.')
    now_ = slot_urls(img.get('fieldData') or {})
    before = json.dumps([x for x in now_ if x])
    raw = u.get('previous_value') if u['status'] == 'undo_requested' \
        else u.get('final_text')
    try:
        wanted = [str(x).strip() for x in json.loads(raw or '[]')
                  if str(x).strip().startswith('http')][:5]
    except (TypeError, ValueError):
        raise ValueError('The photo list could not be read.') from None
    if not wanted and u['status'] != 'undo_requested':
        raise ValueError('There are no photo links to put on the page.')
    # The write replaces the whole set. If the page now holds a photo
    # the founder's list neither keeps nor started from (the page was
    # edited in Webflow, or an owner's photos arrived), stop: writing
    # would remove a picture nobody chose to remove. Compared by file
    # name. Skipped on a retry (the first attempt already claimed it).
    if u['status'] != 'undo_requested' and not u.get('previous_value'):
        def tail(x):
            return str(x).strip().rsplit('/', 1)[-1]
        try:
            seen = {tail(x) for x in json.loads(u.get('before_text') or '[]')}
        except (TypeError, ValueError):
            seen = set()
        keep = {tail(x) for x in wanted}
        if any(x and tail(x) not in keep and tail(x) not in seen
               for x in now_):
            raise ValueError('The photos on the page changed after this '
                             'list was made. Open Add photos again and '
                             'save.')
    if not sb('rpc/upgrade_begin', method='POST',
              body={'p_id': u['id'], 'p_text': u.get('final_text'),
                    'p_previous': before}):
        return None
    caption = fd.get('h1-label') or u.get('name') or ''
    patch = {}
    for n, key in enumerate(IMAGE_SLOTS, start=1):
        suffix = '' if n == 1 else f'-{n}'
        if n <= len(wanted):
            alt = caption if n == 1 else f'{caption} {n}'
            if wanted[n - 1] != now_[n - 1]:
                patch[key] = {'url': web_photo(wanted[n - 1],
                                               fd.get('slug') or caption),
                              'alt': alt}
                patch[f'alt-text{suffix}'] = alt
                patch[f'image-title{suffix}'] = caption
        elif now_[n - 1]:
            patch[key] = None
    if patch:
        # The big photo grid needs four or more.
        patch['has-enough-images'] = len(wanted) > 3
        wf_write(f'/v2/collections/{IMAGES_ID}/items/{img_id}', 'PATCH',
                 {'fieldData': patch})
        time.sleep(1.1)
    if not img.get('isDraft') and not img.get('isArchived') \
            and img.get('lastPublished'):
        wf_write(f'/v2/collections/{IMAGES_ID}/items/publish', 'POST',
                 {'itemIds': [img_id]})
        time.sleep(1.1)
    if not item.get('isDraft') and not item.get('isArchived') \
            and item.get('lastPublished'):
        wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish', 'POST',
                 {'itemIds': [cms]})
        time.sleep(1.1)
    if patch:
        try:
            fresh = wf(f'/v2/collections/{IMAGES_ID}/items/{img_id}') or {}
            hosted_photos[cms] = [x for x in slot_urls(fresh.get('fieldData'))
                                  if x]
        except Exception:  # noqa: BLE001
            pass
    return before, None


upgraded_cms = set()
upgrade_tally = {'written': 0, 'undone': 0, 'failed': 0}
for u in upgrades_:
    undo = u.get('status') == 'undo_requested'
    try:
        if u.get('kind') not in UPGRADE_FIELD and u.get('kind') != 'photos':
            raise ValueError('This kind of upgrade cannot be written yet.')
        # An owner's description is theirs: neither a new text nor an
        # undo is written over it.
        if u['kind'] == 'description' and u.get('owned'):
            raise ValueError('This page now has an owner, who writes its '
                             'description.')
        # The same goes for photos an owner has added in the Owner
        # account: the page shows those, so a founder's list is not
        # written over them.
        if u['kind'] == 'photos' and u.get('owner_photos'):
            raise ValueError('This page now shows its owner\'s own photos; '
                             'they are changed in the Owner account.')
        upgraded_cms.add(u.get('webflow_cms_id'))
        done = apply_photos(u) if u['kind'] == 'photos' else apply_upgrade(u)
        if done is None:
            continue    # taken back or reworded since this run read it
        before, words = done
        sb('rpc/upgrade_done', method='POST',
           body={'p_id': u['id'], 'p_ok': True, 'p_previous': before,
                 'p_words': words})
        upgrade_tally['undone' if undo else 'written'] += 1
        if u['kind'] == 'photos' and u.get('webflow_cms_id') in hosted_photos:
            try:
                sb('rpc/set_page_photos', method='POST',
                   body={'p': [{'cms_id': u['webflow_cms_id'],
                                'photos': hosted_photos[u['webflow_cms_id']]}]})
            except Exception:  # noqa: BLE001
                pass
    except Exception as e:  # noqa: BLE001
        upgrade_tally['failed'] += 1
        why = str(e)[:300]
        # Shown on the card in the control centre, so a warning here.
        report.setdefault('warnings', []).append(
            f"page upgrade {u.get('name')}: {why}")
        try:
            sb('rpc/upgrade_done', method='POST',
               body={'p_id': u['id'], 'p_ok': False, 'p_error': why})
        except Exception:  # noqa: BLE001
            pass
if upgrades_:
    report['upgrades_applied'] = upgrade_tally
if len(upgrades_) >= 40:
    # A full run: more may be waiting, so ask for another straight away.
    try:
        sb('rpc/upgrades_nudge', method='POST', body={})
    except Exception:  # noqa: BLE001
        pass


# ------------------------------------------------- cappuccino prices
# A cappuccino price a founder added on the space's screen in the app
# (migration 386) goes into the page's Cappuccino Price field, as typed.
# An empty save takes it off. Pages with the owner's own price are left
# out by the database. Three Webflow calls a page at most.
def send_coffee_prices(rows):
    sent = 0
    for r in rows:
        try:
            cms = r['webflow_cms_id']
            item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
            if not item.get('id'):
                continue
            want = ' '.join(str(r.get('price') or '').split()) or None
            now_ = (item.get('fieldData') or {}).get('price-of-coffee') or None
            if want != now_:
                wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}',
                         'PATCH', {'fieldData': {'price-of-coffee': want}})
                time.sleep(1.1)
                if not item.get('isDraft') and not item.get('isArchived') \
                        and item.get('lastPublished'):
                    wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish',
                             'POST', {'itemIds': [cms]})
                    time.sleep(1.1)
            sb('rpc/coffee_price_sent', method='POST',
               body={'p_venue': r['venue_id'], 'p_saved_at': r['saved_at']})
            sent += 1
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(
                f"cappuccino price {r.get('name')}: {str(e)[:200]}")
    if rows:
        report['coffee_prices_sent'] = sent


send_coffee_prices(coffee_)


def send_wifi_speeds(rows):
    sent = 0
    for r in rows:
        try:
            cms = r['webflow_cms_id']
            item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
            if not item.get('id'):
                continue
            want = r.get('mbps')
            now_ = num((item.get('fieldData') or {}).get('average-internet-speed'))
            if want and (not now_ or round(now_) != want):
                wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}',
                         'PATCH', {'fieldData': {'average-internet-speed': want}})
                time.sleep(1.1)
                if not item.get('isDraft') and not item.get('isArchived') \
                        and item.get('lastPublished'):
                    wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish',
                             'POST', {'itemIds': [cms]})
                    time.sleep(1.1)
            sb('rpc/wifi_speed_sent', method='POST',
               body={'p_venue': r['venue_id'], 'p_tested_at': r['tested_at']})
            sent += 1
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(
                f"wifi speed {r.get('name')}: {str(e)[:200]}")
    if rows:
        report['wifi_speeds_sent'] = sent


send_wifi_speeds(wifi_)

# ------------------------------------------------------- page text
# Copy the description on the page (Best Text) into venues, for the
# Owner account. New owners every push (a few calls); every owned page
# again at night, from the items already read.
def snapshot_page_text():
    try:
        by_id = {i['id']: i for i in (items or [])}
    except NameError:
        by_id = {}
    rows = snap_
    if not PUSH_ONLY:
        try:
            rows = sb_all('venues?listing_owner_email=not.is.null'
                          '&webflow_cms_id=not.is.null'
                          '&select=id,name,webflow_cms_id') or []
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(f'page text read: {e}')
            rows = snap_
    done = 0
    for v in rows:
        try:
            item = by_id.get(v['webflow_cms_id']) or \
                wf(f"/v2/collections/{COLLECTION_ID}/items/{v['webflow_cms_id']}") or {}
            fd = item.get('fieldData') or {}
            # The description visitors see is More Info (without the
            # price lines the sync adds); Best Text when More Info is empty.
            more = PRICE_LINE.sub('', str(fd.get('more-info-rich-text') or ''))
            text = plain_text(more) or plain_text(fd.get('best-text'))
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'page_description': text or None, 'page_text_at': now},
               prefer='return=minimal')
            done += 1
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(
                f"page text {v.get('name')}: {str(e)[:160]}")
    report['page_text_copied'] = done


snapshot_page_text()

# --------------------------------------------------------- page facts
# What each page holds tonight, for the Page upgrades screen: is the
# search description still the generic line, how many words of
# description, WiFi, prices, and the area and region labels. Pages an
# upgrade was written to in this run are left out, because the items
# were read before the write. The requests founders filed go into the
# report, which the nightly run publishes on the sync-reports branch.
def page_facts_of(f):
    more = str(f.get('more-info-rich-text') or '')
    body = PRICE_LINE.sub('', more)
    meta = str(f.get('meta-description') or '').strip()
    # The title and the page text are always kept, even when empty:
    # that is how the control centre tells "nothing on the page" from
    # "not read yet" (migration 129).
    out = {'title': str(f.get('title-tag') or '').strip(),
           'desc': plain_text(body)[:6000]}
    if meta.startswith(DESCRIPTION[:48]):
        out['meta_generic'] = True
    elif meta:
        out['meta'] = meta
    words = words_in(body)
    if words:
        out['desc_words'] = words
    if re.search(r'<h[1-6]', body):
        out['headings'] = True
    wifi = num(f.get('average-internet-speed'))
    if wifi and wifi > 0:
        out['wifi'] = wifi
    # The cappuccino price as typed on the page ("35k IDR"): the
    # location pages show it and filter by it (migration 380).
    coffee = str(f.get('price-of-coffee') or '').strip()
    if coffee:
        out['coffee'] = coffee[:60]
    if PRICE_LINE.search(more) or f.get('product-category-2') \
            or str(f.get('price-of-coffee') or '').strip():
        out['prices'] = True
    area = str(f.get('locations-label') or '').strip()
    region = str(f.get('region-label') or '').strip()
    if area:
        out['area'] = area
    if region:
        out['region'] = region
    return out


if not PUSH_ONLY and items:
    try:
        facts = [{'cms_id': i['id'],
                  'facts': page_facts_of(i.get('fieldData') or {})}
                 for i in items
                 if not i.get('isArchived')
                 and i.get('id') not in upgraded_cms]
        saved = 0
        for k in range(0, len(facts), 300):
            saved += sb('rpc/set_page_facts', method='POST',
                        body={'p': facts[k:k + 300]}) or 0
        report['page_facts'] = saved
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(
            f'page facts: {str(e)[:160]}')
    try:
        report['upgrades'] = sb('rpc/upgrades_report', method='POST',
                                body={})
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(
            f'page upgrades report: {str(e)[:160]}')

# ------------------------------------------------------- hours backfill
# Pages the control centre created before it fetched Google's hours at
# creation (23 Sep 2026) went out with empty opening hours. Nightly:
# every control-centre page whose Webflow item has no hours gets them
# from the venue's Google snapshot (fetched now if missing), and the
# rating and review count when those are empty too. A page that is
# live is republished so the change shows.
if not PUSH_ONLY and items:
    def backfill_hours():
        try:
            rows = sb_all(
                # Every page we know, not only those the control
                # centre created: older pages had empty hours too
                # (Jiboia Studio, 29 Sep 2026).
                'venues?webflow_cms_id=not.is.null'
                '&google_place_id=not.is.null'
                '&select=id,name,webflow_cms_id,google_place_id,'
                'opening_hours,g_details,google_rating_snapshot,'
                'google_reviews_snapshot') or []
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(f'hours read: {e}')
            return
        by_id = {i['id']: i for i in items}
        done, checked = [], 0
        for v in rows:
            item = by_id.get(v['webflow_cms_id'])
            if not item or item.get('isArchived'):
                continue
            f = item.get('fieldData') or {}
            has_hours = any(f.get(k) for k in (
                'weekday-hours', 'weekend-hours', 'wednesday', 'thursday',
                'friday', 'saturday', 'sunday'))
            has_rating = f.get('rating') not in (None, '', 0)
            if has_hours and has_rating:
                continue
            if checked >= 40:   # bounds Google and Webflow calls per night
                break
            checked += 1
            v = fresh_google(v)
            patch = {}
            if not has_hours:
                patch.update(day_fields(v))
            if not has_rating and v.get('google_rating_snapshot') is not None:
                patch['rating'] = v['google_rating_snapshot']
                if v.get('google_reviews_snapshot') is not None:
                    patch['reviews'] = v['google_reviews_snapshot']
            if not patch:
                continue
            cms = v['webflow_cms_id']
            try:
                wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}',
                         'PATCH', {'fieldData': patch})
                time.sleep(0.6)
                if cms in live_ids and not item.get('isDraft'):
                    wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish',
                             'POST', {'itemIds': [cms]})
                    time.sleep(0.6)
                done.append({'name': v.get('name'),
                             'fields': sorted(patch)})
            except Exception as e:  # noqa: BLE001
                report.setdefault('warnings', []).append(
                    f"hours backfill {v.get('name')}: {str(e)[:160]}")
        report['hours_backfilled'] = done

    backfill_hours()

    images_seen = []

    def fix_image_layout():
        """'Has Enough Images' picks the big photo grid (four or more
        photos) or the simple slider. Older pages had it set by hand,
        so some with five photos still showed the slider (Jiboia
        Studio). Every night it follows the photo count."""
        try:
            imgs = wf_all(f'/v2/collections/{IMAGES_ID}/items')
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(f'images read: {e}')
            return
        images_seen.extend(imgs)
        fixes = []
        for it in imgs:
            if it.get('isArchived'):
                continue
            ifd = it.get('fieldData') or {}
            want = image_count(ifd) > 3
            if bool(ifd.get('has-enough-images')) != want:
                fixes.append((it, want))
        done = []
        for i in range(0, len(fixes), 100):
            chunk = fixes[i:i + 100]
            try:
                wf_write(f'/v2/collections/{IMAGES_ID}/items', 'PATCH',
                         {'items': [{'id': it['id'],
                                     'fieldData': {'has-enough-images': want}}
                                    for it, want in chunk]})
                time.sleep(0.8)
                live = [it['id'] for it, _ in chunk
                        if not it.get('isDraft') and it.get('lastPublished')]
                if live:
                    wf_write(f'/v2/collections/{IMAGES_ID}/items/publish',
                             'POST', {'itemIds': live})
                    time.sleep(0.8)
                done += [(it.get('fieldData') or {}).get('name') for it, _ in chunk]
            except Exception as e:  # noqa: BLE001
                report.setdefault('warnings', []).append(
                    f'image layout: {str(e)[:160]}')
        report['image_layout_fixed'] = done

    fix_image_layout()

    def photo_facts():
        """How many photos each page has, and their links, for the
        Photos row of Page upgrades (migration 127). Read from the
        Images entries the layout fix just loaded. Pages an upgrade
        was written to in this run are left out: they were read
        before the write."""
        if not images_seen:
            return
        by_img = {it['id']: it for it in images_seen}
        rows = []
        for i in items:
            if i.get('isArchived') or i.get('id') in upgraded_cms:
                continue
            it = by_img.get((i.get('fieldData') or {}).get('image-reference'))
            if not it:
                continue
            rows.append({'cms_id': i['id'],
                         'photos': [x for x in slot_urls(it.get('fieldData'))
                                    if x]})
        try:
            saved = 0
            for k in range(0, len(rows), 300):
                saved += sb('rpc/set_page_photos', method='POST',
                            body={'p': rows[k:k + 300]}) or 0
            report['page_photos'] = saved
        except Exception as e:  # noqa: BLE001
            report.setdefault('warnings', []).append(
                f'page photos: {str(e)[:160]}')

    photo_facts()

# ------------------------------------------------------- verified rotation
# Inside the Verified group nobody buys position and nothing an owner
# types decides it (Leonie, 21 Sep): the Verified spaces take turns.
# Every night each Verified page gets a fresh Listing Rank between
# "999" and "900", shuffled with the day as the seed, so the order on
# every city and area page changes daily while every Verified space
# still sorts above every free one ("0"). The Designer sorts the lists
# by Listing Rank Z to A, then WiFi rating, then Google reviews, which
# is what orders the free listings.
import random  # noqa: E402


def rotate_verified():
    if PUSH_ONLY:
        return
    try:
        rows = sb('venues?listing_tier=eq.verified&webflow_cms_id=not.is.null'
                  '&select=id,name,webflow_cms_id&order=name.asc&limit=200') or []
    except Exception as e:  # noqa: BLE001
        report.setdefault('warnings', []).append(f'rotation read: {e}')
        return
    if len(rows) < 2:
        report['rotation'] = f'{len(rows)} verified, nothing to rotate'
        return
    today = datetime.date.today().isoformat()
    random.Random(today).shuffle(rows)
    live_ids = []
    done = 0
    for i, v in enumerate(rows[:99]):
        rank = str(999 - i)
        cms = v['webflow_cms_id']
        try:
            item = wf(f'/v2/collections/{COLLECTION_ID}/items/{cms}') or {}
            wf_write(f'/v2/collections/{COLLECTION_ID}/items/{cms}', 'PATCH',
                     {'fieldData': {'booking-model': rank}})
            if not item.get('isDraft') and not item.get('isArchived') \
                    and item.get('lastPublished'):
                live_ids.append(cms)
            done += 1
            time.sleep(0.6)
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"rotation {v.get('name')}: {e}")
    # One publish call for the lot, so the new order is live at once.
    for start in range(0, len(live_ids), 100):
        try:
            wf_write(f'/v2/collections/{COLLECTION_ID}/items/publish', 'POST',
                     {'itemIds': live_ids[start:start + 100]})
            time.sleep(0.6)
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f'rotation publish: {e}')
    report['rotation'] = {'day': today, 'ranked': done,
                          'republished': len(live_ids),
                          'order': [v.get('name') for v in rows[:99]]}


rotate_verified()

loc_rows = []
for loc in locations:
    if loc.get('isArchived') or loc.get('isDraft'):
        continue
    lf = loc.get('fieldData') or {}
    c = country_by_id.get(lf.get('country')) or {}
    loc_rows.append({
        'id': loc['id'],
        'name': lf.get('name-label') or lf.get('name') or '',
        'slug': lf.get('slug'),
        'region_id': lf.get('region-3') or (lf.get('region-2') or [None])[0],
        'country': (c.get('fieldData') or {}).get('name'),
        'updated_at': now})
if loc_rows:
    try:
        sb('webflow_locations?on_conflict=id', method='POST', body=loc_rows,
           prefer='resolution=merge-duplicates,return=minimal')
        report['locations_copied'] = len(loc_rows)
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'locations copy: {e}')

if queued:
    # Every Location of a name (Kuta is on Bali, and one day on Lombok
    # too): which of them a space can be in is decided by its Region.
    locs_by_label = {}
    for loc in locations:
        if loc.get('isArchived') or loc.get('isDraft'):
            continue
        locs_by_label.setdefault(
            _norm(loc['fieldData'].get('name-label')), []).append(loc)
    region_by_id = {r['id']: r for r in regions}
    region_by_label = {}
    for r in regions:
        if not (r.get('isArchived') or r.get('isDraft')):
            region_by_label.setdefault(
                _norm(r['fieldData'].get('name-label')), r)
    taken_slugs = {(i.get('fieldData') or {}).get('slug') for i in items}
    # Coliving homes and their places sit in a collection of their own
    # (23 Dec 2026), so their addresses are added here.
    col_places = {}
    if any(x.get('type') == 'coliving' for x in queued):
        try:
            sb('rpc/coliving_places_fill', method='POST', body={})
            shown = {p['id']: p for p in sb(
                'coliving_places_shown?select=*&limit=2000') or []}
            col_places = {h['venue_id']: shown.get(h.get('place_id'))
                          for h in sb('coliving_homes?select=venue_id,'
                                      'place_id&limit=5000') or []}
            taken_slugs |= {p['slug'] for p in shown.values()}
            # A home still waiting for approval has no page yet: its own
            # saved address is not a clash with itself (24 Dec 2026,
            # Outsite San Diego Golden Hill got '-coliving' for it).
            taken_slugs |= {x['webflow_slug'] for x in sb(
                'venues?type=eq.coliving&webflow_slug=not.is.null'
                '&website_status=neq.queued'
                '&select=webflow_slug&limit=5000') or []}
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f'coliving places: {str(e)[:200]}')

    # The public Maps embed key the existing pages already use.
    embed_key = ''
    for i in items:
        m = re.search(r'[?&]key=([^&]+)', (i.get('fieldData') or {})
                      .get('map-embed') or '')
        if m:
            embed_key = m.group(1)
            break

    AREA_TYPES = ['neighborhood', 'sublocality_level_1', 'sublocality',
                  'locality', 'postal_town',
                  'administrative_area_level_4',
                  'administrative_area_level_3',
                  'administrative_area_level_2',
                  'administrative_area_level_1']
    area_seen = {}

    def google_area(v):
        """Google's English names for where a venue is, most exact
        first: [{'t': kind of area, 'n': name}]. Asked once per space
        and kept on the venue (g_area, migration 155): until then this
        was asked again on every run, every ten minutes, for as long as
        a space sat in the queue."""
        pid = v.get('google_place_id')
        if not pid:
            return []
        if pid in area_seen:
            return area_seen[pid]
        held = v.get('g_area')
        if isinstance(held, list) and held:
            area_seen[pid] = held
            return held
        if not PLACES_KEY:
            return []
        try:
            d = _call(f'https://places.googleapis.com/v1/places/{pid}'
                      '?languageCode=en',
                      {'X-Goog-Api-Key': PLACES_KEY,
                       'X-Goog-FieldMask': 'addressComponents'})
        except Exception:  # noqa: BLE001
            area_seen[pid] = []   # not again this run; next run asks anew
            return []
        comps = (d or {}).get('addressComponents') or []
        out = []
        for wanted in AREA_TYPES:
            for c in comps:
                if wanted in (c.get('types') or []):
                    for name in (c.get('longText'), c.get('shortText')):
                        if name and not any(x['n'] == name for x in out):
                            out.append({'t': wanted, 'n': name})
        area_seen[pid] = out
        if out and HAS_LOCATION_COLUMNS:
            try:
                sb(f"venues?id=eq.{v['id']}", method='PATCH',
                   body={'g_area': out}, prefer='return=minimal')
            except Exception as e:  # noqa: BLE001
                report.setdefault('area_save_errors', []).append(
                    f"{v.get('name')}: {str(e)[:120]}")
        return out

    def google_names(v):
        """The same as plain names, most exact first: neighbourhood,
        district, town, county. Empty if no key."""
        return [x['n'] for x in google_area(v)
                if isinstance(x, dict) and x.get('n')]

    LOCATION_REGION_KM = 80
    loc_notes = {}   # venue id -> the verdict on its Location, for the card

    def region_of_loc(loc):
        lf = loc.get('fieldData') or {}
        return (region_by_id.get(lf.get('region-3')) or
                region_by_id.get((lf.get('region-2') or [None])[0]))

    def region_fits(v, region, names):
        """Can the venue be in this Region? Its centre is within reach,
        or one of the venue's own area names is the Region's name (a
        long island, or a Region or venue with no coordinates). This is
        what stops Kuta on Lombok being filed under Kuta on Bali."""
        rf = region.get('fieldData') or {}
        lat, lng = v.get('lat'), v.get('lng')
        if (lat is not None and lng is not None and
                rf.get('latitude') is not None and
                rf.get('longitude') is not None and
                _km(lat, lng, rf['latitude'],
                    rf['longitude']) <= LOCATION_REGION_KM):
            return True
        return _norm(rf.get('name-label')) in {_norm(n) for n in names}

    def decide_location(v, region, names, founder_region=False):
        """The Location, only when it is almost certain (migration
        155): one of the area's names is a Location of this Region AND
        the nearest listed places agree. One sign alone is a suggestion
        for the founder, kept for the card. The database decides, so
        the app's map shows the same reasoning."""
        # Only Locations the site still has (not archived, not a draft).
        live = {loc['id']: loc for loc in locations
                if not loc.get('isArchived') and not loc.get('isDraft')}
        old = v.get('website_prepared') or {}
        shown = (old.get('region_id') == region['id'] and
                 old.get('error') in (None, '', 'needs_photos',
                                      'create_failed'))
        kept = live.get(old.get('location_id')) if shown else None
        if kept is not None and region_of_loc(kept) is not region:
            kept = None
        # What an approved space was shown is what is made: the same
        # Location, or none.
        if v.get('website_approved_at') and shown:
            return kept
        if not HAS_LOCATION_COLUMNS:
            # The database is from before migration 155 (this run began
            # before the build applied it). As before: none under a
            # Region the founder picked; otherwise the first name that
            # is a Location, now only a Location of this Region.
            if founder_region:
                return None
            for cand in names:
                for loc in locs_by_label.get(_norm(cand), []):
                    if region_of_loc(loc) is region:
                        return loc
            return None
        # Most exact first: the venue's own neighbourhood, Google's
        # names, then the town.
        ordered = [n for n in ([v.get('neighbourhood')] + google_names(v) +
                               [v.get('city')]) if n]
        got = None
        try:
            got = sb('rpc/location_verdict', method='POST',
                     body={'p_venue': v['id'], 'p_region': region['id'],
                           'p_names': ordered})
        except Exception as e:  # noqa: BLE001
            report.setdefault('location_verdict_errors', []).append(
                f"{v.get('name')}: {str(e)[:120]}")
        if not isinstance(got, dict) or not got.get('verdict'):
            # The database did not answer this time: never a guess.
            # The card keeps the Location it showed, if it showed one.
            return kept
        if got.get('location_id') and got['location_id'] not in live:
            # It names a Location the site no longer has: say nothing.
            return None
        loc_notes[v['id']] = got
        if got.get('verdict') == 'assign' and got.get('location_id') in live:
            report.setdefault('location_assigned', []).append(
                f"{v.get('name')}: {got.get('location')}")
            return live[got['location_id']]
        if got.get('verdict') == 'suggest':
            report.setdefault('location_suggested', []).append(
                f"{v.get('name')}: {got.get('location')}")
        return None

    def resolve_place(v):
        """(region, location or None) for a venue. A Location is a
        neighbourhood inside a Region and is optional (many listings
        only have a Region); the Region is what a page needs. A Region
        the founder picked in the app wins over every guess."""
        loc_by_id = {loc['id']: loc for loc in locations}
        chosen_loc = v.get('website_location_override')
        chosen = v.get('website_region_override')
        # A Region or Location the founder asked for by name: use it the
        # moment it exists on the site (exact name), else wait.
        want_r = (v.get('website_new_region') or '').strip()
        if want_r and not chosen:
            hit = region_by_label.get(_norm(want_r))
            if hit:
                chosen = hit['id']
                sb(f"venues?id=eq.{v['id']}", method='PATCH',
                   body={'website_region_override': hit['id'],
                         'website_new_region': None},
                   prefer='return=minimal')
                report.setdefault('taxonomy_linked', []).append(
                    f"{v['name']}: Region {want_r}")
            else:
                return None, None
        want_l = (v.get('website_new_location') or '').strip()
        if want_l and not chosen_loc:
            hit = None
            # 1 Dec 2026: with no Region picked, a typed Location name
            # matched the first Location of that name anywhere ("Old
            # Town" filed an Edinburgh space under Dubrovnik, "West End"
            # a Glasgow one under Vancouver). Now only a Location whose
            # Region the space can be in counts.
            fit_names = [n for n in [v.get('neighbourhood'), v.get('city')]
                         + google_names(v) if n]
            for loc in locations:
                lf = loc.get('fieldData') or {}
                if chosen:
                    same_region = chosen in (
                        lf.get('region-3'), *(lf.get('region-2') or []))
                else:
                    reg_ = region_of_loc(loc)
                    same_region = bool(reg_) and region_fits(v, reg_, fit_names)
                if (not loc.get('isArchived') and not loc.get('isDraft')
                        and same_region
                        and _norm(lf.get('name-label')) == _norm(want_l)):
                    hit = loc
                    break
            if hit:
                chosen_loc = hit['id']
                sb(f"venues?id=eq.{v['id']}", method='PATCH',
                   body={'website_location_override': hit['id'],
                         'website_new_location': None},
                   prefer='return=minimal')
                report.setdefault('taxonomy_linked', []).append(
                    f"{v['name']}: Location {want_l}")
            else:
                return None, None
        # A Location the founder picked fixes both the Location and
        # (unless they also picked a Region) the Region it sits in.
        if chosen_loc and chosen_loc != 'none' and chosen_loc in loc_by_id:
            loc = loc_by_id[chosen_loc]
            lf = loc['fieldData']
            region = (region_by_id.get(chosen) if chosen else None) or \
                region_by_id.get(lf.get('region-3')) or \
                region_by_id.get((lf.get('region-2') or [None])[0])
            fit_names = [n for n in [v.get('neighbourhood'), v.get('city')]
                         + google_names(v) if n]
            if region and (chosen or region_fits(v, region, fit_names)):
                return region, loc
            if region:
                # A Location in a Region the space cannot be in (Kuala
                # Lumpur's City Centre on a Manchester space): ignored.
                report.setdefault('warnings', []).append(
                    f"{v.get('name')}: Location {lf.get('name-label')} is "
                    f"in another city; ignored")
        no_location = chosen_loc == 'none'
        # The app's own names first, then Google's English names
        # (the app may hold a local-language city like Kobenhavn).
        names = [v.get('neighbourhood'), v.get('city')]
        names += google_names(v)
        names = [n for n in names if n]
        if chosen:
            region = (region_by_id.get(chosen) or
                      region_by_label.get(_norm(chosen)))
            if region:
                # The founder's Region. A Location inside it is still
                # added when it is almost certain (never a guess).
                return region, (None if no_location
                                else decide_location(v, region, names,
                                                     founder_region=True))
        # A Location's name points to its Region, as before, but only
        # when the venue can be in that Region; of several Locations
        # of one name, the first that fits. The Location itself is
        # decided afterwards, and only when it is almost certain.
        for cand in ([] if no_location else names):
            for loc in locs_by_label.get(_norm(cand), []):
                region = region_of_loc(loc)
                if region and region_fits(v, region, names):
                    return region, decide_location(v, region, names)
        for cand in names:
            region = region_by_label.get(_norm(cand))
            if region:
                return region, (None if no_location
                                else decide_location(v, region, names))
        # Names failed (a local spelling, say): the nearest Region on
        # the map wins, if it is close enough to be the same city.
        lat, lng = v.get('lat'), v.get('lng')
        if lat is not None and lng is not None:
            best, best_km = None, None
            for r in regions:
                rf = r['fieldData']
                if (r.get('isArchived') or r.get('isDraft') or
                        rf.get('latitude') is None or
                        rf.get('longitude') is None):
                    continue
                d = _km(lat, lng, rf['latitude'], rf['longitude'])
                if best is None or d < best_km:
                    best, best_km = r, d
            if best is not None and best_km <= NEAREST_REGION_KM:
                return best, (None if no_location
                              else decide_location(v, best, names))
        return None, None

    def country_of(v, country):
        """The country word for the slug: the Region's Country on the
        site when the region is there, else the word on the venue (a
        region that is new to the site), else Google's address. The
        site comes first because Google's names are not ours (Türkiye
        / Turkey, Czechia / Czech Republic, Cabo Verde / Cape Verde,
        United Kingdom / England) and a venue made from a claim or
        from Google carries Google's word: three SwissOffices claims
        on 11 Nov 2026 were about to get turkiye-istanbul-... beside
        the live turkey-istanbul-... page."""
        site = (country.get('fieldData') or {}).get('name') if country else ''
        if site:
            return site
        if v.get('country'):
            return v['country']
        for c in ((v.get('g_details') or {}).get('addressComponents') or []):
            if 'country' in (c.get('types') or []):
                return c.get('longText') or c.get('shortText')
        return ''

    def rooms_slug(base):
        """A home whose address its own coworking page already has gets
        '-coliving' on the end, and is never blocked for it (Jonathan,
        24 Dec 2026, 4Seas Nimman; migration 440)."""
        root = base if base.endswith('-coliving') else f'{base}-coliving'
        out, n = root, 2
        while out in taken_slugs:
            out, n = f'{root}-{n}', n + 1
        return out

    def names_other_city(slug_, prefix, region):
        """Does this slug start with another Region of the same country,
        and not with the Region the space is in?"""
        def start(r):
            rf = r.get('fieldData') or {}
            return prefix + slugify(rf.get('name-label') or rf.get('name')) + '-'
        if not slug_ or slug_.startswith(start(region)):
            return False
        here = (region.get('fieldData') or {}).get('country')
        return any(slug_.startswith(start(r)) for r in regions
                   if r['id'] != region['id'] and not r.get('isArchived')
                   and (r.get('fieldData') or {}).get('country') == here
                   and start(r) != prefix + '-')

    def pick_slug(v, region, country, prepared):
        """Always country-region-name (portugal-lisbon-lacs-anjos). The
        slug the founder saw or typed is used exactly, or not at all:
        if it turns out to be taken, None comes back and the space is
        flagged rather than quietly renamed. Only a fresh proposal
        (nothing seen yet) gets a -2 added to be unique."""
        prefix = f"{slugify(country_of(v, country))}-"
        typed = slugify(v.get('website_slug_override') or '')
        seen = (prepared or {}).get('slug')
        # A slug kept from before the city was changed names the old city:
        # it is worked out again (DevPlant Cowork, Timisoara, went live as
        # romania-bucharest-..., 30 Dec 2026).
        if names_other_city(typed, prefix, region):
            report.setdefault('warnings', []).append(
                f"{v.get('name')}: slug {typed} names another city; redone")
            typed = ''
        if names_other_city(seen, prefix, region):
            seen = None
        # A proposal made under an old rule (no country, or the whole
        # Google name and tagline) is redone.
        fixed = typed or (seen if seen and seen.startswith(prefix)
                          and len(seen) <= SLUG_MAX else None)
        if fixed:
            if fixed in taken_slugs:
                if v.get('type') != 'coliving':
                    return None
                fixed = rooms_slug(fixed)
            taken_slugs.add(fixed)
            return fixed
        base = page_slug(country_of(v, country),
                         region['fieldData'].get('name-label'), v['name'])
        slug_ = base
        n = 2
        if v.get('type') == 'coliving' and slug_ in taken_slugs:
            slug_ = rooms_slug(base)
        while slug_ in taken_slugs:
            slug_ = f'{base}-{n}'
            n += 1
        taken_slugs.add(slug_)
        return slug_

    def create_listing(v, fields, slug_, where):
        """The Webflow draft plus its Images entry; marks the venue."""
        made = wf_write(f'/v2/collections/{COLLECTION_ID}/items', 'POST',
                        {'isDraft': True, 'isArchived': False,
                         'fieldData': fields})
        new_id = (made or {}).get('id')
        if not new_id:
            raise RuntimeError(f'no id in response: {made}')

        # Its Images entry: the approved community photos, plus
        # the alt and title text the other entries use. Created
        # even when there are no photos yet, so the founders only
        # have to drop pictures in, not build the entry.
        photos = page_photos(v)
        caption = f"{v['name']} in {where}"
        img = {'name': f"{v['name']} 1", 'slug': f'{slug_}-1',
               'coworking-space': new_id,
               'coworking-spaces-multi-ref': [new_id],
               'type': IMAGES_TYPE_COWORKING,
               'has-enough-images': len(photos) > 3}
        for n, url in enumerate(photos, start=1):
            suffix = '' if n == 1 else f'-{n}'
            alt = caption if n == 1 else f'{caption} {n}'
            img[f'image{suffix}'] = {'url': web_photo(url, slug_),
                                     'alt': alt}
            img[f'alt-text{suffix}'] = alt
            img[f'image-title{suffix}'] = caption
        time.sleep(1.1)
        made_img = wf_write(f'/v2/collections/{IMAGES_ID}/items', 'POST',
                            {'isDraft': True, 'isArchived': False,
                             'fieldData': img})
        img_id = (made_img or {}).get('id')
        if img_id:
            time.sleep(1.1)
            wf_write(f'/v2/collections/{COLLECTION_ID}/items/{new_id}',
                     'PATCH', {'fieldData': {'image-reference': img_id}})

        made_row = {'webflow_cms_id': new_id, 'webflow_slug': slug_,
                    'website_status': 'published_hidden',
                    'website_synced_at': now}
        if HAS_LOCATION_COLUMNS:
            made_row['webflow_region_id'] = _one_ref(fields.get('region-2'))
            made_row['webflow_location_id'] = _one_ref(fields.get('locations'))
        sb(f"venues?id=eq.{v['id']}", method='PATCH', body=made_row,
           prefer='return=minimal')
        report['created_on_site'].append(
            {'name': v['name'], 'slug': slug_, 'photos': len(photos),
             'images_entry': bool(img_id)})

        # Check the new draft straight away, so Publish is ready as soon
        # as the draft exists (Jonathan, 25 Oct 2026: "this takes too
        # long to make it so I can publish a new space"). Before, the
        # check waited for the next run, and with nothing else queued
        # that could be hours. Webflow can take a moment to take the
        # photos in, so a failed first look is tried once more before
        # it is shown; anything still wrong then is real.
        made_v = dict(v, webflow_cms_id=new_id, webflow_slug=slug_)
        try:
            check = None
            for wait in (2, 20):
                time.sleep(wait)
                check = verify_draft(made_v)
                if check['ok']:
                    break
            # Publish pressed while this run was making the draft: the
            # app's nudge may have been held back (one per two minutes),
            # so do it here rather than wait for the next run.
            asked = None
            if check['ok']:
                row = sb(f"venues?id=eq.{v['id']}"
                         '&select=website_publish_requested_at') or []
                asked = (row[0] if row else {}).get(
                    'website_publish_requested_at')
            if asked:
                publish_draft(made_v, check)
                report['drafts_published'] = (
                    report.get('drafts_published') or 0) + 1
            else:
                save_check(made_v, check)
            report['created_on_site'][-1]['checked'] = check['ok']
        except Exception as e:  # noqa: BLE001
            # Not an error: the next run checks it as before.
            report.setdefault('warnings', []).append(
                f"first check {v['name']}: {str(e)[:160]}")

    def coliving_without_region(v, place):
        """A home somewhere coworking has no Region for. Its page is made
        from its own place (migration 433); no Region is asked for."""
        old = v.get('website_prepared') or {}
        typed = slugify(v.get('website_slug_override') or '')
        seen = None if old.get('error') else old.get('slug')
        slug_ = typed or seen
        if slug_ and slug_ in taken_slugs:
            slug_ = rooms_slug(slug_)
        if slug_ and slug_ in taken_slugs:
            save_prepared(v, {'error': 'slug_taken', 'slug': slug_,
                              'region': place['name'],
                              'why': f'The slug "{slug_}" is already used '
                                     'by another page. Choose a different '
                                     'one.'})
            return
        if not slug_:
            base = page_slug(place['country'], place['name'], v['name'])
            slug_, n = rooms_slug(base) if base in taken_slugs else base, 2
            while slug_ in taken_slugs:
                slug_, n = f'{base}-{n}', n + 1
        taken_slugs.add(slug_)
        photos = page_photos(v)
        says = (v['name'] if v['name'].strip().lower().endswith('coliving')
                else f"{v['name']}: Coliving")
        prepared = {
            'slug': slug_, 'url': f'https://www.nomadwise.io/coliving/{slug_}',
            'region': place['name'], 'region_id': None, 'location': None,
            'location_id': None, 'location_chosen': True,
            'country': place['country'], 'kind': 'Coliving',
            'title_tag': f"{says} in {place['name']}",
            'h1': f"{says} in {place['name']}", 'hours': {}, 'facts': {},
            'rating': v.get('google_rating_snapshot'),
            'reviews': v.get('google_reviews_snapshot'),
            'website': as_link(v.get('website')), 'photos': len(photos),
            'photo_urls': photos, 'prepared_at': now}
        if len(photos) < MIN_PHOTOS:
            save_prepared(v, dict(prepared, error='needs_photos',
                                  why=f'Only {len(photos)} picture(s). At '
                                      f'least {MIN_PHOTOS} are needed.'))
        elif v.get('website_approved_at'):
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'webflow_slug': slug_, 'website_prepared': prepared,
                     'website_status': 'published_hidden',
                     'website_synced_at': now}, prefer='return=minimal')
            report['created_on_site'].append(
                {'name': v['name'], 'slug': slug_, 'photos': len(photos)})
        else:
            save_prepared(v, prepared)
            report['prepared'].append({'name': v['name'], 'slug': slug_,
                                       'region': place['name']})

    for v in queued:
        old = v.get('website_prepared') or {}
        place = col_places.get(v['id']) if v.get('type') == 'coliving' else None
        if place and not place.get('region_id'):
            if v.get('google_place_id'):
                v = fresh_google(v)  # its rating, as every other home
            coliving_without_region(v, place)
            continue
        if not v.get('google_place_id') and not (
                v.get('type') == 'coliving' and v.get('lat') and v.get('lng')):
            save_prepared(v, {'error': 'no_place_id',
                              'why': 'Needs a Google match first'})
            report['needs_location'].append(
                {'name': v['name'], 'why': 'no Google Place ID'})
            continue
        v = fresh_google(v)  # hours and rating before the page is built
        region, loc = resolve_place(v)
        if place and not region:  # Palma: coworking has it as Mallorca
            region = region_by_id.get(place['region_id'])
        if not region and (v.get('website_new_region')
                           or v.get('website_new_location')):
            what = ('Region ' + v['website_new_region']
                    if v.get('website_new_region')
                    else 'Location ' + v['website_new_location'])
            save_prepared(v, {'error': 'awaiting_taxonomy',
                              'why': f'Waiting for {what} to be created in '
                                     'Webflow. Once it exists with that '
                                     'exact name, the space is linked to '
                                     'it automatically.'})
            report['needs_location'].append(
                {'name': v['name'], 'why': f'awaiting {what}'})
            continue
        if not region:
            names = google_names(v)
            save_prepared(v, {'error': 'needs_region',
                              'city': v.get('city'),
                              'neighbourhood': v.get('neighbourhood'),
                              'google_names': names,
                              'why': 'No Region on nomadwise.io matches '
                                     'this city. Pick one in the app.'})
            report['needs_location'].append(
                {'name': v['name'], 'city': v.get('city'),
                 'neighbourhood': v.get('neighbourhood'),
                 'google_names': names,
                 'why': 'no Webflow Region or Location matches its '
                        'city or neighbourhood'})
            continue
        rf = region['fieldData']
        lf = loc['fieldData'] if loc else {}
        country = country_by_id.get(rf.get('country') or lf.get('country'))
        if not country:
            save_prepared(v, {'error': 'no_country',
                              'why': f"Region {rf.get('name')} has no "
                                     'Country in Webflow'})
            report['needs_location'].append(
                {'name': v['name'], 'region': rf.get('name'),
                 'why': 'Region has no Country'})
            continue

        slug_ = pick_slug(v, region, country,
                          old if not old.get('error') else None)
        if slug_ is None:
            wanted = (slugify(v.get('website_slug_override') or '')
                      or old.get('slug'))
            save_prepared(v, {'error': 'slug_taken', 'slug': wanted,
                              'region': rf.get('name-label'),
                              'region_id': region['id'],
                              'why': f'The slug "{wanted}" is already used '
                                     'by another listing. Choose a '
                                     'different one.'})
            report['needs_location'].append(
                {'name': v['name'], 'why': f'slug taken: {wanted}'})
            continue
        fields, where, kind, country_name = build_fields(
            v, region, loc, country, slug_, embed_key)
        photos = page_photos(v)
        prepared = preview_of(v, fields, region, loc, country_name, kind,
                              len(photos))
        prepared['photo_urls'] = photos
        # Why this Location, or which one is suggested (migration 155).
        note = loc_notes.get(v['id'])
        if note and not v.get('website_location_override'):
            prepared['location_note'] = {
                k: note.get(k) for k in ('verdict', 'location_id',
                                         'location', 'why', 'alt')
                if note.get(k) is not None}

        if v.get('website_approved_at'):
            # Approved in the app: what the founder saw is what is
            # made (fresh facts, the same slug and place). Never
            # without a Country and Region: the slug is built from the
            # Region and cannot be changed afterwards.
            if not (region and country and fields.get('region-2')
                    and fields.get('country')):
                report['errors'].append(
                    f"refused {v['name']}: no Region or Country")
                continue
            if len(photos) < MIN_PHOTOS:
                save_prepared(v, dict(prepared, error='needs_photos',
                                      why=f'Only {len(photos)} picture(s). '
                                          f'At least {MIN_PHOTOS} are '
                                          'needed before the page is '
                                          'created.'))
                report['needs_location'].append(
                    {'name': v['name'], 'why': 'no photos'})
                continue
            # A space that already has an owner (it was claimed before
            # it had a page) is made with the owner's mark on it, so the
            # page never says "Is this your business? Claim your
            # listing", not even for the minute until owner_marks()
            # reaches it (Jonathan, 11 Nov 2026, on the SwissOffices
            # pages a moment after they went live). If the question
            # cannot be asked, the page is made as before and
            # owner_marks() marks it on a later run.
            try:
                if sb('rpc/listing_has_owner', method='POST',
                      body={'p_venue': v['id']}) is True:
                    fields['discount-available-2'] = with_owner_mark(
                        fields.get('discount-available-2'), True)
            except Exception:  # noqa: BLE001
                pass
            if v.get('type') == 'coliving':
                # The page itself is made in the Coliving collection by
                # scripts/webflow_homes.py, which runs straight after this.
                sb(f"venues?id=eq.{v['id']}", method='PATCH',
                   body={'webflow_slug': slug_, 'website_prepared': prepared,
                         'webflow_region_id': region['id'],
                         'webflow_location_id': loc['id'] if loc else None,
                         'website_status': 'published_hidden',
                         'website_synced_at': now},
                   prefer='return=minimal')
                report['created_on_site'].append(
                    {'name': v['name'], 'slug': slug_, 'photos': len(photos)})
                continue
            try:
                create_listing(v, fields, slug_, where)
            except urllib.error.HTTPError as e:
                detail = e.read().decode()[:300] or str(e.reason)[:300]
                report['errors'].append(
                    f"create {v['name']}: {e.code} {detail}")
                save_prepared(v, dict(prepared, error='create_failed',
                                      why=f'Webflow said {e.code}: '
                                          f'{detail[:200]}'.rstrip(': ')))
            except Exception as e:  # noqa: BLE001
                report['errors'].append(f"create {v['name']}: {e}")
                save_prepared(v, dict(prepared, error='create_failed',
                                      why=str(e)[:200]))
            time.sleep(1.1)  # stay well under Webflow's per-minute limit
        else:
            save_prepared(v, prepared)
            report['prepared'].append({'name': v['name'], 'slug': slug_,
                                       'region': prepared['region']})
            report['awaiting_approval'].append(v['name'])

report['no_place_id'] = report['no_place_id'][:20]
report['inserted_names'] = report['inserted_names'][:40]
finish(1 if report['errors'] else 0)
