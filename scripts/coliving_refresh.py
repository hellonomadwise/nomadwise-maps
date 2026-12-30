#!/usr/bin/env python3
"""Coliving rooms, read again a few at a time (Jonathan, 23 Dec 2026).

Every room on a coliving page came from the home's own website, and prices
and free dates move. Each morning this reads the 28 rooms checked longest
ago, slowly, puts right what changed, and on Mondays emails Jonathan what
changed that week. So every room is read about once a week.

Their site answers a few dozen pages and then asks a reader to slow down
(429, seen 23 Dec 2026). We are a guest there: one page at a time, a pause
between pages, and at the first 429 or 403 the run stops for the day. Never
work around it; if it bites, read fewer or ask the operator for a feed.

Rules: a change counts only when two readings agree. A room whose page is
gone is hidden, never deleted, and shows again if the page returns. Rooms
under 7 square metres stay hidden. If too much moves at once nothing is
touched and the email says so. New rooms are named, not added.

Reads haaus.eu; Outsite's homes have their own reader, coliving_outsite.py,
which runs at the end of this one. Another operator needs its own too.
DRY_RUN=1 changes nothing and sends nothing. MONDAY=1 sends the email now.
"""
import datetime
import html
import json
import os
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

import coliving_outsite

SITE = 'https://www.haaus.eu'
MIN_SIZE = 7
MONTHS = {m: i + 1 for i, m in enumerate(
    'jan feb mar apr may jun jul aug sep oct nov dec'.split())}
ROOMS_A_DAY = 28
PAUSE = 12           # seconds between pages


class SlowDown(Exception):
    """Their site asked us to stop for now."""


def get(url):
    """(status, text). 404 is an answer; one more try for a dropped line."""
    for _ in range(2):
        time.sleep(PAUSE)
        try:
            r = urllib.request.Request(url, headers={
                'User-Agent': 'Mozilla/5.0 (compatible; NomadwiseBot/1.0; '
                              '+https://www.nomadwise.io)',
                'Accept-Language': 'en'})
            with urllib.request.urlopen(r, timeout=45) as f:
                return f.status, f.read().decode('utf-8', 'replace')
        except urllib.error.HTTPError as e:
            if e.code in (404, 410):
                return 404, ''
            if e.code in (403, 429):
                raise SlowDown(str(e.code)) from e
            print('trouble:', e.code, url)
        except Exception as e:  # noqa: BLE001
            print('trouble:', type(e).__name__, url)
    return 0, ''


def words(page):
    """The page's visible words, one | between each piece."""
    t = page[max(0, page.find('<body')):]
    t = re.sub(r'<(script|style)\b[^>]*>.*?</\1>', '', t, flags=re.S | re.I)
    t = html.unescape(re.sub(r'<[^>]+>', '|', t))
    return re.sub(r'(\s*\|\s*)+', '|', t)


def parse(page):
    """{'price', 'size', 'free'} from a room page, or None if any is missing."""
    t = words(page)
    price = re.search(r'Before you book\|([\d.,]+)\|', t)
    # 'Ref. Pons1 · 15 m²' until 27 Dec 2026, 'Ref. | Pons1 | 15 m²' since.
    size = re.search(r'Ref\.\|?\s*[^|·²]{1,40}[·|]\s*([\d.,]+)\s*m²', t)
    free = re.search(r'Available from\|(\d{1,2}) ([A-Za-z]{3,9}) (\d{4})', t)
    now = re.search(r'Available now', t)
    if not (price and size and (free or now)):
        return None
    try:
        p = float(re.sub(r'[.,](?=\d{3}\b)', '', price.group(1)).replace(',', '.'))
        s = float(size.group(1).replace(',', '.'))
        if free:
            d = datetime.date(int(free.group(3)),
                              MONTHS[free.group(2)[:3].lower()],
                              int(free.group(1))).isoformat()
        else:
            d = datetime.date.today().isoformat()
    except (KeyError, ValueError):
        return None
    return {'price': p, 'size': s, 'free': d}


def plain(url):
    """The room's own name in an address, without accents: their site opens
    comerc1 and comerç1 alike."""
    ref = urllib.parse.unquote(html.unescape(url).rsplit('/', 1)[1]).lower()
    return ''.join(c for c in unicodedata.normalize('NFD', ref)
                   if not unicodedata.combining(c))


def read(url):
    """'gone', None (could not be read) or the facts."""
    code, page = get(url)
    if code == 404:
        return 'gone'
    got = parse(page) if code == 200 else None
    if code == 200 and got is None:
        print('not understood:', url, words(page)[:200])
    return got


def day(iso):
    d = datetime.date.fromisoformat(iso)
    return f"{d.day} {d:%b} {d.year}"


def euro(n):
    return f'€{float(n):,.0f}'


def compare(room, seen):
    """(what to save, what to say) for one room."""
    small = float(seen['size']) < MIN_SIZE if seen != 'gone' else False
    live = room['status'] == 'live'
    if seen == 'gone':
        return ({'status': 'removed'}, 'no longer on their site, now hidden') if live else ({}, '')
    patch, say = {}, []
    if float(room['price'] or 0) != seen['price']:
        patch['price'] = seen['price']
        say.append(f"{euro(room['price'] or 0)} to {euro(seen['price'])} a month")
    if (room['free_from'] or '') != seen['free']:
        patch['free_from'] = seen['free']
        # Their site moves a free room's date on every day: still free now.
        today = datetime.date.today().isoformat()
        if seen['free'] > today:
            say.append(f"free from {day(seen['free'])}")
        elif (room['free_from'] or '9') > today:
            say.append('free now')
    if float(room['size_m2'] or 0) != seen['size']:
        patch['size_m2'] = seen['size']
        say.append(f"{seen['size']:g} m²")
    if live and small:
        patch['status'] = 'removed'
        say.append(f'under {MIN_SIZE} m², now hidden')
    elif not live and not small:
        patch['status'] = 'live'
        say.append('back on the page')
    elif not live:
        say = []      # hidden and staying hidden: keep it right, say nothing
    return patch, ', '.join(say)


def why_hold(rooms, seen, patches):
    """A reason to change nothing today, or ''."""
    done = [r for r in rooms if seen.get(r['id']) is not None]
    gone = sum(1 for r in done if r['status'] == 'live' and seen[r['id']] == 'gone')
    if gone > 4:
        return f'{gone} of {len(done)} room pages were missing at once'
    moved = [r for r in done if 'price' in patches.get(r['id'], {})]
    wild = [r for r in moved if r['price'] and not
            0.6 <= patches[r['id']]['price'] / float(r['price']) <= 1.6]
    if len(wild) > 2 or (len(moved) > 8 and len(moved) > len(done) * 0.6):
        return (f'{len(moved)} of {len(done)} prices moved at once, '
                'which may be a change to their site')
    return ''


def week_note(days, total):
    """The Monday email's facts, from the week's daily runs."""
    rows, look, read_ids = [], [], set()
    for d in days:
        res = d['result']
        read_ids |= set(res.get('read', []))
        if res.get('hold'):
            look.append(f"{day(d['ran_at'][:10])}: I left the rooms alone, because {res['hold']}")
        else:
            rows += res.get('rows', [])
        look += res.get('look', [])
    rows.sort(key=lambda x: ('hidden' not in x[1], 'a month' not in x[1], x[0]))
    n = len(read_ids)
    lead = f"I read {'all ' + str(n) if n >= total else str(n) + ' of ' + str(total)} rooms again this week. "
    lead += 'These are already updated on our pages.' if rows else 'Every price and date I read still matches.'
    if n < total:
        lead += ' The others come first in the next few days.'
    return {'kind': 'week', 'rooms': n, 'changed': len(rows), 'hold': '', 'lead': lead,
            'rows': rows, 'look': list(dict.fromkeys(look))}


def main():
    base, key = os.environ['SUPABASE_URL'], os.environ['SUPABASE_SERVICE_ROLE_KEY']
    dry = os.environ.get('DRY_RUN', '') in ('1', 'true')
    now = datetime.datetime.now(datetime.timezone.utc)

    def sb(path, method='GET', body=None):
        r = urllib.request.Request(
            f'{base}/rest/v1/{path}', method=method,
            data=json.dumps(body).encode() if body is not None else None,
            headers={'apikey': key, 'Authorization': f'Bearer {key}',
                     'Content-Type': 'application/json',
                     'Prefer': 'return=minimal' if method == 'PATCH' else 'return=representation'})
        with urllib.request.urlopen(r, timeout=60) as f:
            raw = f.read()
        return json.loads(raw) if raw else None

    # (a home points at venues twice since migration 440, its own page and
    # its coworking page, so say which: without it the answer is error 300)
    homes = sb('coliving_homes?source_name=eq.haaus.eu&select=venue_id,venues!venue_id(name)')
    name = {h['venue_id']: (h.get('venues') or {}).get('name') or 'Home' for h in homes}
    # (only Haaus's own rooms: the database gives at most 1,000 rows, and all
    # homes together have passed that)
    every = [r for r in sb('coliving_rooms?select=id,venue_id,ref,name,price,size_m2,free_from,'
                           'status,source_url,checked_at,owner_set_at'
                           f"&venue_id=in.({','.join(name)})&order=checked_at,ref&limit=1000")
             if r['source_url']]
    if not every:
        sys.exit('no rooms found')
    # A room its owner has set in the Owner account is theirs (migration 444).
    rooms = [r for r in every if not r['owner_set_at']][:int(os.environ.get('LIMIT') or ROOMS_A_DAY)]

    seen, patches, says, stopped, fresh = {}, {}, {}, '', set()
    try:
        # Rooms on their site map that we do not have, on Mondays.
        if now.weekday() == 0:
            known = {plain(r['source_url']) for r in every}
            _, index = get(SITE + '/sitemap.xml')
            for sm in re.findall(r'<loc>([^<]*room-details[^<]*)</loc>', index):
                _, xml = get(sm.replace('http:', 'https:'))
                fresh |= {plain(u) for u in
                          re.findall(r'<loc>([^<]*/room-details/[^<]+)</loc>', xml)} - known
        for r in rooms:
            s = read(r['source_url'])
            if s is not None and compare(r, s)[0] and read(r['source_url']) != s:
                s = None                       # the two readings disagree
            seen[r['id']] = s
            if s is not None:
                patches[r['id']], says[r['id']] = compare(r, s)
    except SlowDown as e:
        stopped = str(e)
        print('asked to slow down, stopping for today:', e)

    hold = why_hold(rooms, seen, patches)
    done = [r for r in rooms if seen.get(r['id']) is not None]
    rows = [[f"{name[r['venue_id']]}: {r['name']}", says[r['id']]]
            for r in done if says.get(r['id'])]
    if not dry and not hold:
        for r in done:
            sb(f"coliving_rooms?id=eq.{r['id']}", 'PATCH',
               dict(patches[r['id']], checked_at=now.isoformat()))
        # A page says when its prices were checked: the room checked
        # longest ago speaks for the home.
        for v in {r['venue_id'] for r in done}:
            old = sb(f'coliving_rooms?venue_id=eq.{v}&status=eq.live&select=checked_at'
                     '&order=checked_at&limit=1')
            if old:
                sb(f'coliving_homes?venue_id=eq.{v}', 'PATCH',
                   {'checked_on': old[0]['checked_at'][:10], 'updated_at': now.isoformat()})

    left = {}
    for r in every:
        st = r['status'] if hold else patches.get(r['id'], {}).get('status', r['status'])
        left[r['venue_id']] = left.get(r['venue_id'], 0) + (st == 'live')
    look = [f'{name[v]} has no rooms showing' for v, n in left.items() if n == 0]
    look += [f"{name[r['venue_id']]}: {r['name']} could not be read" for r in rooms
             if r['id'] in seen and seen[r['id']] is None and r['status'] == 'live']
    if fresh:
        look.append('New on their site, not on ours: ' + ', '.join(sorted(fresh)))

    try:
        more, see = coliving_outsite.run(sb, get, now, dry)
        rows += more
        look += see
    except SlowDown as e:
        print('outsite asked to slow down:', e)
    except Exception as e:  # noqa: BLE001
        look.append(f"Outsite's homes could not be read ({type(e).__name__})")

    out = {'kind': 'day', 'asked': len(rooms), 'read': [r['id'] for r in done],
           'stopped': stopped, 'hold': hold, 'rows': rows, 'look': look}
    print(json.dumps(dict(out, read=len(done)), ensure_ascii=False, indent=1))
    if dry:
        return
    sb('coliving_refreshes', 'POST', {'result': out})
    if now.weekday() == 0 or os.environ.get('MONDAY') in ('1', 'true'):
        since = (now - datetime.timedelta(days=7)).strftime('%Y-%m-%dT%H:%M:%SZ')
        days = sb(f'coliving_refreshes?ran_at=gte.{since}&result->>kind=eq.day&order=ran_at')
        print(sb('rpc/coliving_refresh_note', 'POST', {'p': week_note(days, len(every))}))
    # Pages opened but not understood: their site has changed, so go red. A
    # green run hid this on 28 Dec 2026 (27 of 28 rooms unread).
    lost = sum(1 for r in rooms if r['id'] in seen and seen[r['id']] is None)
    if lost > 3 and lost * 2 > len(seen):
        sys.exit(f'{lost} of {len(seen)} rooms could not be read: has haaus.eu changed?')


if __name__ == '__main__':
    main()
