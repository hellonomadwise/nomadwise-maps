#!/usr/bin/env python3
"""One-off enrichment: fill venue coordinates (and missing Place IDs)
from the Google Places API, writing them back to Supabase.

Runs in GitHub Actions (workflow: enrich.yml). Needs env vars:
  SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, GOOGLE_PLACES_KEY
"""
import json
import os
import urllib.request
import google_meter; google_meter.install('nightly refresh')  # noqa: E401,E702
from datetime import datetime, timedelta, timezone

SUPABASE_URL = os.environ['SUPABASE_URL'].rstrip('/')
SERVICE_KEY = os.environ['SUPABASE_SERVICE_ROLE_KEY']
PLACES_KEY = os.environ['GOOGLE_PLACES_KEY']

# GitHub also starts this job whenever one of its files changes (an
# upload). That run is a test that the new code works, not another
# night's work: on 5 Oct 2026 two uploads in one afternoon each read
# 250 places' reviews again and the day's Google limit was reached.
# So a run started by a file change asks Google for a handful of each
# thing and leaves the rest to the night. The nightly schedule and the
# "Run workflow" button do the full work.
ON_PUSH = os.environ.get('GITHUB_EVENT_NAME') == 'push'
TEST_SIZE = 3
if ON_PUSH:
    print('Started by a file change: a test run. Each part asks Google '
          f'for at most {TEST_SIZE}; the full work is done at night.')


def _a_night(n):
    """How many to do in this run: the night's number, or a handful
    when the run is a test."""
    return TEST_SIZE if ON_PUSH else n


def req(url, method='GET', headers=None, body=None):
    r = urllib.request.Request(url, method=method, headers=headers or {})
    data = json.dumps(body).encode() if body is not None else None
    with urllib.request.urlopen(
            urllib.request.Request(url, data=data, method=method,
                                   headers=headers or {})) as resp:
        txt = resp.read().decode()
        return json.loads(txt) if txt else None


def sb_headers(extra=None):
    h = {
        'apikey': SERVICE_KEY,
        'Authorization': f'Bearer {SERVICE_KEY}',
        'Content-Type': 'application/json',
    }
    if extra:
        h.update(extra)
    return h


def place_details(place_id):
    # English names, so cities match the site's regions (Copenhagen,
    # not Kobenhavn; Munich, not Muenchen).
    return req(
        f'https://places.googleapis.com/v1/places/{place_id}?languageCode=en',
        headers={
            'X-Goog-Api-Key': PLACES_KEY,
            'X-Goog-FieldMask': 'location,displayName,addressComponents',
        })


def city_from(details):
    comps = (details or {}).get('addressComponents') or []
    for wanted in ('locality', 'postal_town', 'administrative_area_level_2'):
        for c in comps:
            if wanted in (c.get('types') or []):
                return c.get('longText') or c.get('shortText')
    return None


def country_from(details):
    """The country's English name from Google's address parts, which
    prices Verified by country (migration 115)."""
    for c in (details or {}).get('addressComponents') or []:
        if 'country' in (c.get('types') or []):
            return c.get('longText') or c.get('shortText')
    return None


def text_search(query):
    return req(
        'https://places.googleapis.com/v1/places:searchText',
        method='POST',
        headers={
            'X-Goog-Api-Key': PLACES_KEY,
            'X-Goog-FieldMask':
                'places.id,places.location,places.displayName',
            'Content-Type': 'application/json',
        },
        body={'textQuery': query})


venues = req(
    f'{SUPABASE_URL}/rest/v1/venues'
    '?select=id,name,type,city,country,google_place_id,lat,lng',
    headers=sb_headers())

# Bound Google spend per run: after a bulk import hundreds of venues
# can need coordinates at once; fill them over a few builds instead.
FILL_PER_RUN = _a_night(250)

updated, failed = 0, []
for v in venues:
    # A coliving home in a building another home already holds the Place ID
    # of has none on purpose (Haaus, 23 Dec 2026): never look one up by name.
    needs_coords = v['lat'] is None or (
        not v['google_place_id'] and v.get('type') != 'coliving')
    needs_city = not v.get('city')
    # The country prices Verified (migration 115); most older rows
    # never had one. One Essentials call each, inside the free tier.
    needs_country = not v.get('country') and bool(v.get('google_place_id'))
    if not needs_coords and not needs_city and not needs_country:
        continue
    if updated >= FILL_PER_RUN:
        print(f"Fill cap {FILL_PER_RUN} reached — the rest next build.")
        break
    patch = {}
    try:
        pid = v['google_place_id']
        if not pid:
            found = text_search(f"{v['name']}, {v.get('city') or 'Lisbon'}")
            places = found.get('places') or []
            if not places:
                failed.append(v['name'])
                continue
            pid = places[0]['id']
            patch['google_place_id'] = pid
            loc = places[0].get('location') or {}
            details = None
        else:
            details = place_details(pid)
            loc = (details or {}).get('location') or {}
        if needs_coords and loc:
            patch['lat'] = loc.get('latitude')
            patch['lng'] = loc.get('longitude')
        if needs_city:
            if details is None:
                details = place_details(pid)
            c = city_from(details)
            if c:
                patch['city'] = c
        if needs_country:
            if details is None:
                details = place_details(pid)
            c = country_from(details)
            if c:
                patch['country'] = c
        if patch:
            req(f"{SUPABASE_URL}/rest/v1/venues?id=eq.{v['id']}",
                method='PATCH',
                headers=sb_headers({'Prefer': 'return=minimal'}),
                body=patch)
            updated += 1
            print(f"updated: {v['name']}")
    except Exception as e:  # noqa: BLE001
        failed.append(f"{v['name']} ({e})")

print(f"\nDone. {updated} venues updated.")
if failed:
    print("Needs a human look:", *failed, sep='\n  - ')


# ============================================================
# Phase 2: weekly Google snapshot per venue (rating, hours,
# photo list). The app reads this cached copy instead of calling
# Google itself, keeping Places API usage inside the free tier.
# ============================================================

SNAPSHOT_FIELDS = ','.join([
    'displayName', 'rating', 'userRatingCount',
    'currentOpeningHours', 'regularOpeningHours',
    'location', 'shortFormattedAddress', 'addressComponents',
    'photos',
    # Place types power the "Food" filter (restaurant vs plain cafe).
    # These are cheap-tier fields; the mask already bills at the
    # opening-hours tier, so adding them costs nothing extra.
    'primaryType', 'types',
    # Open, temporarily closed or closed for good: same billing tier as
    # the hours above, so it rides along free. Feeds the control
    # centre's Closed section.
    'businessStatus',
])


def status_patch(v, bs):
    """Columns for a fresh Google business status. closed_seen_at is
    the first time a place was seen not operating and stays put until
    it operates again (so the founder's 'still open' answer, kept in
    closed_dismissed_at, is not asked twice for the same closure)."""
    now_ = datetime.now(timezone.utc).isoformat()
    patch = {'business_status': bs, 'business_status_at': now_}
    if bs == 'OPERATIONAL':
        patch['closed_seen_at'] = None
        patch['closed_dismissed_at'] = None
    elif not v.get('closed_seen_at'):
        patch['closed_seen_at'] = now_
    return patch
MAX_AGE_DAYS = 21     # Google photo names (and the plain links made
                      # from them) stop working roughly four weeks after
                      # they were issued, so a monthly refresh left the
                      # oldest venues with dead photos (seen 22 Sep 2026:
                      # every venue synced ~30 days earlier showed a
                      # blank photo box). Three weeks keeps a margin.
RESOLVE_AT_REFRESH = 0  # plain links made at each refresh. Was 6: about
                        # 6,000 billed photo calls every three weeks for
                        # ~1,000 spaces, most of which nobody opened in
                        # between (the bulk of the Sep 2026 Google bill).
                        # Since 28 Sep 2026 the app makes a photo's link
                        # the first time anyone looks at it and saves it
                        # on the venue for everyone (cache_google_photos),
                        # so only photos people see are paid for.
MAX_PER_RUN = _a_night(300)   # hard cap per run, bounds worst-case API spend
FULL_MAX_AGE_DAYS = 84  # Every twelve weeks since 4 Dec 2026 (Jonathan:
                        # "Do both"; closures are still checked every
                        # three weeks). Was six weeks:
                        # Hours and rating are asked for every six weeks
                        # (Jonathan, 25 Oct 2026). Asking for them puts the
                        # call on Google's "Place Details Enterprise" line,
                        # which has only 1,000 free a month; at three weeks
                        # the refresh alone used most of it and every call
                        # after about the 13th of the month was charged.
                        # In between, the three-weekly visit asks only for
                        # the photo list ("Essentials (IDs Only)", free),
                        # which is all the photos need. Map only: the
                        # nomadwise.io pages keep their hand-picked photos.


def photos_only(place_id):
    return req(
        f'https://places.googleapis.com/v1/places/{place_id}',
        headers={
            'X-Goog-Api-Key': PLACES_KEY,
            'X-Goog-FieldMask': 'photos',
        })


def _full_at(v):
    """When hours and rating were last asked for: kept in the snapshot
    as full_at; a snapshot from before 25 Oct 2026 has none, and its
    g_synced_at was a full refresh, so that stands in."""
    return v.get('full_at') or v.get('g_synced_at')


def snapshot_details(place_id):
    return req(
        f'https://places.googleapis.com/v1/places/{place_id}',
        headers={
            'X-Goog-Api-Key': PLACES_KEY,
            'X-Goog-FieldMask': SNAPSHOT_FIELDS,
        })


def resolve_photo_links(details, previous):
    """Plain image links for the snapshot's photos: one media call per
    photo (billed once), reusing any link already held for the same
    photo name. Links for names Google no longer lists are dropped,
    because they die with the name and would only mislead the app."""
    names = [p.get('name') for p in (details.get('photos') or [])
             if p.get('name')][:RESOLVE_AT_REFRESH]
    known = dict(previous or {})
    out = {n: known[n] for n in names if n in known}
    for n in names:
        if n in out:
            continue
        try:
            m = req(f'https://places.googleapis.com/v1/{n}/media'
                    '?maxWidthPx=1600&maxHeightPx=1600&skipHttpRedirect=true',
                    headers={'X-Goog-Api-Key': PLACES_KEY}) or {}
        except Exception:  # noqa: BLE001
            continue
        uri = m.get('photoUri')
        if uri:
            out[n] = uri
    return out


def slim(details):
    """Keep only the fields the app actually reads. The raw response
    carries heavy extras (address breakdowns, photo author credits)
    that would otherwise be downloaded on every single app open."""
    if not details:
        return details
    out = {}
    for k in ('displayName', 'rating', 'userRatingCount',
              'currentOpeningHours', 'regularOpeningHours',
              'location', 'shortFormattedAddress', 'types'):
        if details.get(k) is not None:
            out[k] = details[k]
    # Always present after a refresh, so the "does this snapshot
    # predate the types field?" staleness check terminates.
    out['primaryType'] = details.get('primaryType') or 'unknown'
    photos = details.get('photos') or []
    if photos:
        out['photos'] = [{'name': p['name']}
                         for p in photos[:6] if p.get('name')]
    return out


try:
    rows = req(
        f'{SUPABASE_URL}/rest/v1/venues'
        '?select=id,name,google_place_id,g_synced_at,closed_seen_at,'
        'google_photo_urls,country,ptype:g_details->>primaryType,'
        'full_at:g_details->>full_at'
        '&google_place_id=not.is.null'
        # Retired and removed spaces have no page and are not on the
        # map: no need to keep asking Google about them (27 Nov 2026).
        '&or=(website_status.is.null,website_status.not.in.(retired,removed))',
        headers=sb_headers())
except Exception as e:  # noqa: BLE001
    rows = []
    print(f'Snapshot phase skipped (migration 24 not run yet?): {e}')

cutoff = datetime.now(timezone.utc) - timedelta(days=MAX_AGE_DAYS)
stale = []
for v in rows:
    ts = v.get('g_synced_at')
    if ts is None:
        stale.append(v)
        continue
    try:
        synced = datetime.fromisoformat(ts.replace('Z', '+00:00'))
    except ValueError:
        stale.append(v)
        continue
    if synced < cutoff:
        stale.append(v)
        continue
    # Snapshot predates the place-types upgrade: refresh early so the
    # Food filter has data. One-time migration, bounded by MAX_PER_RUN.
    if v.get('ptype') is None:
        stale.append(v)

def _full_due(v):
    if v.get('ptype') is None or not v.get('g_synced_at'):
        return True
    ts = _full_at(v)
    if not ts:
        return True
    try:
        at = datetime.fromisoformat(str(ts).replace('Z', '+00:00'))
    except ValueError:
        return True
    return at < datetime.now(timezone.utc) - timedelta(
        days=FULL_MAX_AGE_DAYS)


snapped, snap_failed, photo_only = 0, [], 0
for v in stale[:MAX_PER_RUN]:
    if not _full_due(v):
        # Photos only, free: keep everything else in the snapshot.
        # The snapshot itself is read only for the places being
        # visited, not for every venue (the project is near its
        # monthly data allowance). No snapshot to keep: full refresh.
        try:
            cur = req(f"{SUPABASE_URL}/rest/v1/venues?id=eq.{v['id']}"
                      '&select=g_details', headers=sb_headers()) or []
            g = dict((cur[0].get('g_details') if cur else None) or {})
        except Exception:  # noqa: BLE001
            g = {}
        if g.get('primaryType'):
            try:
                d = photos_only(v['google_place_id']) or {}
                photos = d.get('photos') or []
                g['photos'] = [{'name': p['name']}
                               for p in photos[:6] if p.get('name')]
                g['full_at'] = _full_at(v)
                req(f"{SUPABASE_URL}/rest/v1/venues?id=eq.{v['id']}",
                    method='PATCH',
                    headers=sb_headers({'Prefer': 'return=minimal'}),
                    body={'g_details': g,
                          'g_synced_at':
                              datetime.now(timezone.utc).isoformat(),
                          'google_photo_urls': resolve_photo_links(
                              d, v.get('google_photo_urls'))})
                snapped += 1
                photo_only += 1
            except Exception as e:  # noqa: BLE001
                snap_failed.append(f"{v['name']} ({e})")
            continue
    try:
        details = snapshot_details(v['google_place_id'])
        if not details:
            snap_failed.append(v['name'])
            continue
        patch = {
            'g_details': {**slim(details),
                          'full_at': datetime.now(timezone.utc).isoformat()},
            'g_synced_at': datetime.now(timezone.utc).isoformat(),
            # The country, for Verified's price by country; written
            # only when the row has none, so a founder's edit stays.
            **({'country': country_from(details)}
               if country_from(details) and not v.get('country') else {}),
            'google_photo_urls': resolve_photo_links(
                details, v.get('google_photo_urls')),
        }
        if details.get('rating') is not None:
            patch['google_rating_snapshot'] = details['rating']
        if details.get('userRatingCount') is not None:
            patch['google_reviews_snapshot'] = details['userRatingCount']
        if details.get('businessStatus'):
            patch.update(status_patch(v, details['businessStatus']))
        req(f"{SUPABASE_URL}/rest/v1/venues?id=eq.{v['id']}",
            method='PATCH',
            headers=sb_headers({'Prefer': 'return=minimal'}),
            body=patch)
        snapped += 1
    except Exception as e:  # noqa: BLE001
        snap_failed.append(f"{v['name']} ({e})")

skipped = max(0, len(stale) - MAX_PER_RUN)
print(f'Snapshots: {snapped} refreshed ({photo_only} photos only, free), '
      f'{len(rows) - len(stale)} fresh, {skipped} deferred to next run.')
if snap_failed:
    print('Snapshot failures:', *snap_failed, sep='\n  - ')


# ------------------------------------------------------------
# Closed check for the spaces with a page on nomadwise.io: a
# status-only lookup (one cheap field, inside Google's free monthly
# allowance at this volume) for any page not checked in the last
# month, so a closure is noticed within about a month of Google
# knowing. The monthly snapshot above records the same thing for
# every venue when it comes round.
# ------------------------------------------------------------
STATUS_MAX_PER_RUN = _a_night(100)  # 3,000 a month; 5,000 are free
try:
    # Written with a Z: in a web address the + of "+00:00" arrives as a
    # space, the database refused the date and this check was skipped
    # every night (found 30 Dec 2026).
    old_cut = (datetime.now(timezone.utc) - timedelta(days=MAX_AGE_DAYS)).strftime('%Y-%m-%dT%H:%M:%SZ')
    pages = req(
        f'{SUPABASE_URL}/rest/v1/venues'
        '?select=id,name,google_place_id,closed_seen_at'
        '&google_place_id=not.is.null'
        '&website_status=in.(published_hidden,released)'
        f'&or=(business_status_at.is.null,business_status_at.lt.{old_cut})'
        f'&order=business_status_at.asc.nullsfirst&limit={STATUS_MAX_PER_RUN}',
        headers=sb_headers()) or []
except Exception as e:  # noqa: BLE001
    pages = []
    print(f'Closed check skipped (migration 64 not run yet?): {e}')

checked, closed_now, status_failed = 0, [], []
for v in pages:
    try:
        d = req(f"https://places.googleapis.com/v1/places/{v['google_place_id']}",
                headers={'X-Goog-Api-Key': PLACES_KEY,
                         'X-Goog-FieldMask': 'businessStatus'}) or {}
        bs = d.get('businessStatus') or 'OPERATIONAL'
        req(f"{SUPABASE_URL}/rest/v1/venues?id=eq.{v['id']}",
            method='PATCH',
            headers=sb_headers({'Prefer': 'return=minimal'}),
            body=status_patch(v, bs))
        checked += 1
        if bs != 'OPERATIONAL':
            closed_now.append(f"{v['name']} ({bs})")
    except Exception as e:  # noqa: BLE001
        status_failed.append(f"{v['name']} ({e})")
print(f'Closed check: {checked} pages checked, {len(closed_now)} not operating.')
if closed_now:
    print('Not operating:', *closed_now, sep='\n  - ')
if status_failed:
    print('Closed check failures:', *status_failed, sep='\n  - ')


# ------------------------------------------------------------
# Cleanup: slim any already-stored snapshots that still carry
# the heavy extras. Pure JSON rework — zero Google calls.
# ------------------------------------------------------------
try:
    full = req(
        f'{SUPABASE_URL}/rest/v1/venues'
        '?select=id,g_details&g_details=not.is.null',
        headers=sb_headers())
except Exception:  # noqa: BLE001
    full = []

slimmed = 0
for v in full:
    d = v.get('g_details') or {}
    bloated = ('addressComponents' in d
               or any(set(p.keys()) - {'name'}
                      for p in (d.get('photos') or [])))
    if not bloated:
        continue
    try:
        req(f"{SUPABASE_URL}/rest/v1/venues?id=eq.{v['id']}",
            method='PATCH',
            headers=sb_headers({'Prefer': 'return=minimal'}),
            body={'g_details': slim(d)})
        slimmed += 1
    except Exception:  # noqa: BLE001
        pass
if slimmed:
    print(f'Slimmed {slimmed} stored snapshots.')


# ============================================================
# Phase 3: nomad signals for discovered (unscreened) places.
# Reads each place's Google reviews ONCE and stores how often
# they mention wifi / plugs / laptops, so the map can highlight
# promising pins without any per-user Google calls.
# ============================================================

SIGNAL_WORDS = {
    'wifi': ['wifi', 'wi-fi', 'wlan', 'internet'],
    'power': ['plug', 'socket', 'outlet', 'steckdose', 'tomada',
              'enchufe'],
    'laptop': ['laptop', 'notebook', 'digital nomad', 'remote work',
               'work from', 'working from', 'arbeiten', 'trabalhar',
               'trabajar', 'study', 'studying'],
    # Real food, not just coffee and pastries.
    'food': ['lunch', 'brunch', 'breakfast', 'sandwich', 'salad',
             'burger', 'pasta', 'avocado toast', 'eggs', 'frokost',
             'mittagessen', 'almoço', 'almoco', 'almuerzo',
             'déjeuner', 'dejeuner'],
}
# Reviews that argue AGAINST working there. One of these disqualifies
# a place from "promising", whatever else its reviews mention.
NEGATIVE_PHRASES = [
    'no laptop', 'laptops not allowed', 'laptop not allowed',
    'laptops are not allowed', 'laptop free', 'laptop-free',
    'no computers', 'computers not allowed', 'no wifi', 'no wi-fi',
    'wifi doesn’t work', "wifi doesn't work", 'wifi does not work',
    'no working on laptop', 'not laptop friendly',
    'not a place to work', 'keine laptops', 'kein laptop',
    'kein wlan', 'sin wifi', 'sem wifi', 'pas de wifi',
    # "they don't have wifi (yet)" phrasings, e.g. "only thing
    # missing was wifi so I can work on my laptop"
    'missing was wifi', 'missing was the wifi', 'wifi is missing',
    'wifi was missing', 'missing wifi', 'no wifi yet',
    'without wifi', "doesn't have wifi",
    'does not have wifi', "don't have wifi", "didn't have wifi",
    'lacking wifi', 'lack of wifi', 'wish they had wifi',
    'hope they add wifi', 'hopefully they will add wifi',
    'there is no internet', 'no internet',
]
# Ten places a night (Jonathan, 5 Oct 2026; it was 250). Reading
# reviews is Google's dearest kind of lookup, with 1,000 free a month:
# 250 a night was about 7,500 a month. Ten is about 300, inside the
# free amount with room for the app.
SIGNALS_PER_RUN = _a_night(10)

try:
    # With so few, which ten matters: the database gives the order
    # (migration 144): places another site names or Google's search
    # returns first, then coworking spaces, then the rest.
    unchecked = req(
        f'{SUPABASE_URL}/rest/v1/rpc/review_scan_due',
        method='POST', headers=sb_headers(),
        body={'p_limit': SIGNALS_PER_RUN}) or []
except Exception as e:  # noqa: BLE001
    print(f'Signals: the ordered list is not there yet (migration 144?), '
          f'the plain one is used: {e}')
    try:
        cutoff_30d = (datetime.now(timezone.utc)
                      - timedelta(days=30)).isoformat()
        unchecked = req(
            f'{SUPABASE_URL}/rest/v1/discovered_places'
            '?select=google_place_id,name'
            f'&or=(signals_checked_at.is.null,signals_checked_at.lt.{cutoff_30d})'
            '&order=signals_checked_at.asc.nullsfirst'
            f'&limit={SIGNALS_PER_RUN}',
            headers=sb_headers())
    except Exception as e2:  # noqa: BLE001
        unchecked = []
        print(f'Signals phase skipped (migration 29 not run yet?): {e2}')

import urllib.error  # noqa: E402

# Does the database have the food column yet (migration 38)?
try:
    req(f'{SUPABASE_URL}/rest/v1/discovered_places'
        '?select=signal_food&limit=1', headers=sb_headers())
    has_food_col = True
except Exception:  # noqa: BLE001
    has_food_col = False
    print('signal_food column missing (migration 38 not run yet) — '
          'food signals skipped this run.')

# Does it have the address column yet (migration 139)?
try:
    req(f'{SUPABASE_URL}/rest/v1/discovered_places'
        '?select=address&limit=1', headers=sb_headers())
    has_address_col = True
except Exception:  # noqa: BLE001
    has_address_col = False
    print('address column missing (migration 139 not run yet): '
          'addresses skipped this run.')

checked, promising = 0, 0
for p in unchecked:
    counts = {'wifi': 0, 'power': 0, 'laptop': 0, 'food': 0}
    negatives = 0
    hours = None
    address = None
    rating = None          # never the place before's
    rating_count = None
    try:
        # Opening hours ride along on the same call the review scan
        # already pays for; stored, they make "open now?" free forever.
        # So does the short address (Candidates shows it, to tell one
        # branch of a brand from another): a cheaper field than the
        # reviews, so the call costs what it did.
        details = req(
            f"https://places.googleapis.com/v1/places/{p['google_place_id']}",
            headers={
                'X-Goog-Api-Key': PLACES_KEY,
                'X-Goog-FieldMask':
                    'reviews,businessStatus,regularOpeningHours'
                    # the rating too: places found by the evidence
                    # searches come without one (migration 140)
                    ',rating,userRatingCount'
                    + (',shortFormattedAddress' if has_address_col else ''),
            })
        rating = (details or {}).get('rating')
        rating_count = (details or {}).get('userRatingCount')
        hours = ((details or {}).get('regularOpeningHours')
                 or {}).get('periods')
        address = ((details or {}).get('shortFormattedAddress')
                   or '').strip() or None
        if (details or {}).get('businessStatus') not in (None, 'OPERATIONAL'):
            # Permanently/temporarily closed: off the map entirely.
            req(f"{SUPABASE_URL}/rest/v1/discovered_places"
                f"?google_place_id=eq.{p['google_place_id']}",
                method='DELETE',
                headers=sb_headers({'Prefer': 'return=minimal'}))
            print(f"Signals: removed closed place {p['name']}.")
            continue
        for rv in (details or {}).get('reviews') or []:
            text = ((rv.get('text') or {}).get('text') or '').lower()
            text = text.replace('’', "'")
            if any(ph in text for ph in NEGATIVE_PHRASES):
                negatives += 1
                continue  # a warning review is not a positive signal
            for signal, words in SIGNAL_WORDS.items():
                if any(w in text for w in words):
                    counts[signal] += 1
    except urllib.error.HTTPError as e:
        # Only a place Google no longer has is marked read with zeros.
        # Google refusing (a quota, a key) says nothing about the
        # place: with ten a night these are the ten that matter, so
        # they stay unread for the next run.
        if e.code == 429:
            break
        if e.code not in (400, 404):
            continue
    except Exception:  # noqa: BLE001
        continue  # transient problem: leave unchecked for next run
    try:
        req(f"{SUPABASE_URL}/rest/v1/discovered_places"
            f"?google_place_id=eq.{p['google_place_id']}",
            method='PATCH',
            headers=sb_headers({'Prefer': 'return=minimal'}),
            body={
                'signal_wifi': counts['wifi'],
                'signal_power': counts['power'],
                'signal_laptop': counts['laptop'],
                'signal_negative': negatives,
                'signals_checked_at':
                    datetime.now(timezone.utc).isoformat(),
                **({'signal_food': counts['food']}
                   if has_food_col else {}),
                **({'hours': hours} if hours else {}),
                **({'address': address[:200]}
                   if address and has_address_col else {}),
                **({'rating': rating}
                   if isinstance(rating, (int, float)) else {}),
                **({'user_rating_count': rating_count}
                   if isinstance(rating_count, int) else {}),
            })
        checked += 1
        if any(counts.values()) and negatives == 0:
            promising += 1
    except Exception:  # noqa: BLE001
        pass

print(f'Signals: {checked} places checked, {promising} promising.')


# ------------------------------------------------------------
# Addresses for the places already read (migration 139). The scan
# above stores an address with every place it reads from now on; the
# ones read before have none, and Candidates cannot tell four WeWorks
# apart without it. A small call of its own (the address only, the
# cheapest kind of lookup), for the places that can be candidates
# (read or not: a coworking space is one before its reviews are),
# until all of them have one. A place Google no longer has gets an
# empty address, so it is not asked for again.
# ------------------------------------------------------------
ADDRESSES_PER_RUN = _a_night(300)

addressed = 0
if has_address_col:
    try:
        no_address = req(
            f'{SUPABASE_URL}/rest/v1/discovered_places'
            '?select=google_place_id'
            '&address=is.null'
            '&or=(signal_laptop.gt.0,signal_power.gt.0,signal_wifi.gt.0,'
            'primary_type.eq.coworking_space,name.ilike.*cowork*,'
            'name.ilike.*workspace*,name.ilike.*wework*)'
            '&order=signals_checked_at.desc.nullslast'
            f'&limit={ADDRESSES_PER_RUN}',
            headers=sb_headers()) or []
    except Exception as e:  # noqa: BLE001
        no_address = []
        print(f'Addresses phase skipped: {e}')
    for p in no_address:
        address = None
        try:
            details = req(
                'https://places.googleapis.com/v1/places/'
                f"{p['google_place_id']}",
                headers={
                    'X-Goog-Api-Key': PLACES_KEY,
                    'X-Goog-FieldMask': 'shortFormattedAddress',
                })
            address = ((details or {}).get('shortFormattedAddress')
                       or '').strip()
        except urllib.error.HTTPError as e:
            # Gone from Google (or an id Google no longer knows): do
            # not ask again. Anything else is Google refusing the
            # call (a key, a quota): stop for this run.
            gone = e.code == 404
            if e.code == 400:
                try:
                    gone = b'Place ID' in e.read()
                except Exception:  # noqa: BLE001
                    gone = False
            if not gone:
                break
            address = ''
        except google_meter.DailyLimitReached:
            break              # the day's spending limit: stop
        except Exception:  # noqa: BLE001
            continue           # transient: try again next run
        try:
            req(f"{SUPABASE_URL}/rest/v1/discovered_places"
                f"?google_place_id=eq.{p['google_place_id']}",
                method='PATCH',
                headers=sb_headers({'Prefer': 'return=minimal'}),
                body={'address': (address or '')[:200]})
            if address:
                addressed += 1
        except Exception:  # noqa: BLE001
            pass
    print(f'Addresses: {addressed} of {len(no_address)} places filled in.')


# ============================================================
# Phase 4: city sweeps. Proactively discovers every cafe and
# coworking space in queued cities (scripts/sweep_queue.txt),
# one city per run, so a city's map is alive before its first
# user ever searches. The signal scan classifies the finds on
# the following nights.
# ============================================================

import math  # noqa: E402

SWEEP_RADIUS_M = 6000     # covers a city centre + inner neighbourhoods
CAFE_CELL_M = 1100        # cafe search every ~1.1 km (800 m circles)
COWORK_CELL_M = 2600      # coworking is sparser, coarser grid is fine
MAX_SWEEP_CALLS = 260     # hard cap per run, bounds API spend
# A coworking-only sweep (sweep_queue.kind = 'coworking', migration
# 361) skips the cafe grid: about 22 searches a city instead of about
# 115, so several cities fit in one night.
COWORK_SWEEPS_PER_RUN = 5

SEARCH_MASK = ('places.id,places.displayName,places.location,'
               'places.primaryType,places.rating,'
               'places.userRatingCount,places.businessStatus,'
               'places.regularOpeningHours'
               # the short address rides along (a cheaper field than
               # the ones above), for Candidates (migration 139)
               + (',places.shortFormattedAddress' if has_address_col else ''))

import re  # noqa: E402
COWORK_NAME = re.compile(
    r'cowork|co-work|co work|workspace|work ?space|work ?hub|wework',
    re.I)


def _open_for_business(pl):
    return pl.get('businessStatus') in (None, 'OPERATIONAL')


def _looks_like_coworking(pl):
    if pl.get('primaryType') == 'coworking_space':
        return True
    name = (pl.get('displayName') or {}).get('text') or ''
    return bool(COWORK_NAME.search(name))


def _search_nearby_cafes(lat, lng, radius):
    return req(
        'https://places.googleapis.com/v1/places:searchNearby',
        method='POST',
        headers={
            'X-Goog-Api-Key': PLACES_KEY,
            'X-Goog-FieldMask': SEARCH_MASK,
            'Content-Type': 'application/json',
        },
        body={
            'includedTypes': ['cafe', 'coffee_shop'],
            'maxResultCount': 20,
            'locationRestriction': {'circle': {
                'center': {'latitude': lat, 'longitude': lng},
                'radius': radius,
            }},
        })


def _search_coworking(lat, lng, radius):
    return req(
        'https://places.googleapis.com/v1/places:searchText',
        method='POST',
        headers={
            'X-Goog-Api-Key': PLACES_KEY,
            'X-Goog-FieldMask': SEARCH_MASK,
            'Content-Type': 'application/json',
        },
        body={
            'textQuery': 'coworking space',
            'maxResultCount': 20,
            'locationBias': {'circle': {
                'center': {'latitude': lat, 'longitude': lng},
                'radius': radius,
            }},
        })


def _grid(center_lat, center_lng, cell_m):
    """Points covering a SWEEP_RADIUS_M circle, cell_m apart."""
    pts = []
    lat_step = cell_m / 111320.0
    lng_step = cell_m / (111320.0 * math.cos(math.radians(center_lat)))
    steps = int(SWEEP_RADIUS_M / cell_m) + 1
    for iy in range(-steps, steps + 1):
        for ix in range(-steps, steps + 1):
            if math.hypot(ix * cell_m, iy * cell_m) > SWEEP_RADIUS_M:
                continue
            pts.append((center_lat + iy * lat_step,
                        center_lng + ix * lng_step))
    return pts


# Petrol stations and convenience chains are never work spots, even
# when Google types them as cafes (Circle K sells coffee, it is still
# a petrol station). Mirrors the app-side DiscoveredPlace.excluded.
EXCLUDED_NAME = re.compile(r'circle\s*k\b', re.IGNORECASE)
EXCLUDED_TYPES = {'gas_station', 'convenience_store'}


def _excluded_place(pl):
    name = (pl.get('displayName') or {}).get('text') or ''
    return (EXCLUDED_NAME.search(name)
            or pl.get('primaryType') in EXCLUDED_TYPES)


def _row_from_place(pl, cowork=False):
    loc = pl.get('location') or {}
    if not pl.get('id') or loc.get('latitude') is None:
        return None
    if _excluded_place(pl):
        return None
    hours = (pl.get('regularOpeningHours') or {}).get('periods')
    address = (pl.get('shortFormattedAddress') or '').strip()
    return {
        # always sent once the column exists, so every row of a batch
        # carries the same keys
        **({'address': address[:200] or None} if has_address_col else {}),
        'google_place_id': pl['id'],
        'name': (pl.get('displayName') or {}).get('text') or 'Unnamed',
        'lat': loc['latitude'],
        'lng': loc['longitude'],
        'primary_type':
            pl.get('primaryType') or ('coworking_space' if cowork else None),
        'rating': pl.get('rating'),
        'user_rating_count': pl.get('userRatingCount'),
        # Always present (None when Google gives none): a batch whose rows
        # carry different keys is refused whole by the database, which
        # lost every place found by the Manchester (26 Nov 2026) and
        # Bangkok (25 Nov) coworking sweeps.
        'hours': hours or None,
    }


def _sweep_city(city, cowork_only=False):
    center = None
    hit = text_search(city)
    for pl in (hit or {}).get('places') or []:
        loc = pl.get('location') or {}
        if loc.get('latitude') is not None:
            center = (loc['latitude'], loc['longitude'])
            break
    if center is None:
        print(f'Sweep: could not locate "{city}", skipping.')
        return
    calls = 0
    places = {}
    cafe_points = ([] if cowork_only
                   else _grid(center[0], center[1], CAFE_CELL_M))
    for (la, ln) in cafe_points:
        if calls >= MAX_SWEEP_CALLS:
            break
        calls += 1
        try:
            res = _search_nearby_cafes(la, ln, 800)
            for pl in (res or {}).get('places') or []:
                if not _open_for_business(pl):
                    continue
                row = _row_from_place(pl)
                if row:
                    places[row['google_place_id']] = row
        except Exception:  # noqa: BLE001
            pass
    blocked = 0  # searches the daily Google limit stopped
    for (la, ln) in _grid(center[0], center[1], COWORK_CELL_M):
        if calls >= MAX_SWEEP_CALLS:
            break
        calls += 1
        try:
            res = _search_coworking(la, ln, 1800)
        except google_meter.DailyLimitReached:
            blocked += 1
            continue
        except Exception:  # noqa: BLE001
            continue
        try:
            for pl in (res or {}).get('places') or []:
                if not _open_for_business(pl):
                    continue
                if not _looks_like_coworking(pl):
                    continue  # Google pads with restaurants etc.
                row = _row_from_place(pl, cowork=True)
                if row:
                    places.setdefault(row['google_place_id'], row)
        except Exception:  # noqa: BLE001
            pass
    rows = list(places.values())
    for i in range(0, len(rows), 100):
        try:
            req(f'{SUPABASE_URL}/rest/v1/discovered_places'
                '?on_conflict=google_place_id',
                method='POST',
                headers=sb_headers({
                    'Prefer': 'resolution=ignore-duplicates,return=minimal'}),
                body=rows[i:i + 100])
        except Exception as e:  # noqa: BLE001
            print(f'Sweep upsert issue: {e}')
    if blocked:
        # 25 Nov 2026: Bangkok was marked swept after the day's Google
        # limit stopped 14 of its 21 searches. A city cut short keeps
        # what it found and is tried again the next night.
        print(f'Sweep: {city} cut short, {blocked} searches stopped by '
              'the daily Google limit; tried again next run.')
        return
    req(f'{SUPABASE_URL}/rest/v1/city_sweeps',
        method='POST',
        headers=sb_headers({'Prefer': 'return=minimal'}),
        body={
            'city': city,
            'center_lat': center[0],
            'center_lng': center[1],
            'places_found': len(rows),
            **({'kind': 'coworking'} if cowork_only else {}),
        })
    print(f'Sweep: {city} done ({"coworking only" if cowork_only else "full"}). '
          f'{len(rows)} places from {calls} searches.')


try:
    # Its calls are a job of their own on the Google calls page.
    google_meter.switch('city sweep')
    try:
        queued_rows = req(
            f'{SUPABASE_URL}/rest/v1/sweep_queue'
            '?select=city,kind&order=requested_at.asc',
            headers=sb_headers())
    except Exception:  # noqa: BLE001  (before migration 361)
        queued_rows = req(
            f'{SUPABASE_URL}/rest/v1/sweep_queue'
            '?select=city&order=requested_at.asc',
            headers=sb_headers())
    done_rows = req(
        f'{SUPABASE_URL}/rest/v1/city_sweeps?select=city',
        headers=sb_headers())
    done = {r['city'].lower() for r in done_rows}
    waiting = [r for r in queued_rows if r['city'].lower() not in done]
    # A full sweep finds the coworking spaces too, so a swept city is
    # done whichever kind was asked for.
    pending = [r['city'] for r in waiting
               if (r.get('kind') or 'full') != 'coworking']
    pending_cowork = [r['city'] for r in waiting
                      if (r.get('kind') or 'full') == 'coworking']
    if (pending or pending_cowork) and ON_PUSH:
        # a city is swept whole or not at all: left for the night
        print(f'Sweep: {(pending + pending_cowork)[0]} waits for the '
              'nightly run.')
    elif pending or pending_cowork:
        if pending:
            _sweep_city(pending[0])  # one city per run, bounds cost
        for c in pending_cowork[:COWORK_SWEEPS_PER_RUN]:
            _sweep_city(c, cowork_only=True)
    else:
        print('Sweep: queue fully swept.')
except Exception as e:  # noqa: BLE001
    print(f'Sweep phase skipped (migration 34 not run yet?): {e}')
finally:
    try:
        google_meter.switch('nightly refresh')
    except Exception:  # noqa: BLE001
        pass


# ============================================================
# Phase 5: evidence for Candidates (migration 140). Google's own
# search for places to work in each city, and the places other sites
# name, matched and checked as still open. Its own module
# (scripts/place_evidence.py); a problem there is a line in this log
# and nothing else.
# ============================================================
try:
    import place_evidence  # noqa: E402
    # Its calls are counted as a job of their own ("candidate
    # evidence" on the Google calls page, with its own pause switch).
    google_meter.switch('candidate evidence')
    place_evidence.run(req, SUPABASE_URL, sb_headers, PLACES_KEY,
                       max_calls=TEST_SIZE if ON_PUSH else None)
except Exception as e:  # noqa: BLE001
    print(f'Evidence phase skipped: {e}')
finally:
    try:
        google_meter.switch('nightly refresh')
    except Exception:  # noqa: BLE001
        pass
