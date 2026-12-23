#!/usr/bin/env python3
"""Weekly re-read of coliving rooms (Jonathan, 23 Dec 2026).

Every room on a coliving page came from the home's own website, and prices
and free dates move. Each Monday this reads every room's own page again,
puts right what changed and emails Jonathan a short note.

Rules: a change counts only when two readings agree. A room whose page is
gone is hidden, never deleted, and shows again if the page returns. Rooms
under 7 square metres stay hidden. If the site cannot be read well, or so
much changed that it looks like a new layout, nothing is touched and the
note says so. New rooms are named in the note, not added.

Reads haaus.eu only for now: another operator needs its own reader.
DRY_RUN=1 changes nothing and sends nothing.
"""
import concurrent.futures as cf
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

SITE = 'https://www.haaus.eu'
MIN_SIZE = 7
MONTHS = {m: i + 1 for i, m in enumerate(
    'jan feb mar apr may jun jul aug sep oct nov dec'.split())}


WHY = {}      # what went wrong, counted, for the log


def get(url, tries=4):
    """(status, text). 404 is an answer; anything else is tried again,
    waiting longer each time or as long as the site asks."""
    for n in range(tries):
        wait = 5 * (n + 1)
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
            WHY[f'http {e.code}'] = WHY.get(f'http {e.code}', 0) + 1
            if WHY[f'http {e.code}'] == 1:
                print('refused:', e.code, dict(e.headers), e.read(300))
            asked = e.headers.get('Retry-After') or ''
            wait = min(120, int(asked)) if asked.isdigit() else wait
        except Exception as e:  # noqa: BLE001
            k = type(e).__name__
            WHY[k] = WHY.get(k, 0) + 1
        time.sleep(wait)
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
    size = re.search(r'Ref\.[^·]{0,40}·\s*([\d.,]+)\s*m²', t)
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
    if code != 200:
        return None
    got = parse(page)
    if got is None:
        k = f'read but not understood ({len(page)} long)'
        WHY[k] = WHY.get(k, 0) + 1
        if len(WHY) < 6:
            t = words(page)
            print('not understood:', url, t[:200], '...', t[-1500:-1100])
    time.sleep(1)       # an easy pace: this is a guest on their site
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
    """A reason to change nothing at all, or ''."""
    bad = sum(1 for r in rooms if seen.get(r['id']) is None)
    if bad > len(rooms) * 0.1:
        return f'{bad} of {len(rooms)} room pages could not be read'
    gone = sum(1 for r in rooms if r['status'] == 'live' and seen.get(r['id']) == 'gone')
    if gone > len(rooms) * 0.15:
        return f'{gone} of {len(rooms)} room pages are missing at once'
    moved = [r for r in rooms if 'price' in patches.get(r['id'], {})]
    wild = [r for r in moved if r['price'] and not
            0.6 <= patches[r['id']]['price'] / float(r['price']) <= 1.6]
    if len(moved) > len(rooms) * 0.4 or len(wild) > 3:
        return f'{len(moved)} prices moved at once, which may be a change to their site'
    return ''


def main():
    base, key = os.environ['SUPABASE_URL'], os.environ['SUPABASE_SERVICE_ROLE_KEY']
    dry = os.environ.get('DRY_RUN', '') in ('1', 'true')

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

    homes = sb('coliving_homes?source_name=eq.haaus.eu&select=venue_id,venues(name,webflow_slug)')
    name = {h['venue_id']: (h.get('venues') or {}).get('name') or 'Home' for h in homes}
    rooms = [r for r in sb('coliving_rooms?select=id,venue_id,ref,name,price,size_m2,'
                           'free_from,status,source_url&order=ref&limit=1000')
             if r['venue_id'] in name and r['source_url']]
    if os.environ.get('LIMIT') and dry:          # a quick look at how the site answers
        rooms = rooms[::max(1, len(rooms) // int(os.environ['LIMIT']))]
    if not rooms:
        sys.exit('no rooms found')

    with cf.ThreadPoolExecutor(2) as ex:
        first = dict(zip([r['id'] for r in rooms], ex.map(lambda r: read(r['source_url']), rooms)))
    seen, patches, says, unsure = {}, {}, {}, []
    for r in rooms:
        s = first[r['id']]
        if s is not None and compare(r, s)[0]:
            time.sleep(1)
            if read(r['source_url']) != s:     # the two readings disagree
                unsure.append(r)
                s = None
        seen[r['id']] = s
        if s is not None:
            patches[r['id']], says[r['id']] = compare(r, s)

    hold = why_hold(rooms, seen, patches)

    # Rooms on their site map that we do not have.
    known = {plain(r['source_url']) for r in rooms}
    fresh = set()
    _, index = get(SITE + '/sitemap.xml')
    for sm in re.findall(r'<loc>([^<]*room-details[^<]*)</loc>', index):
        _, xml = get(sm.replace('http:', 'https:'))
        for u in re.findall(r'<loc>([^<]*/room-details/[^<]+)</loc>', xml):
            ref = plain(u)
            if ref not in known:
                fresh.add(ref)

    todo = [r for r in rooms if patches.get(r['id'])]
    if not dry and not hold:
        now = datetime.datetime.now(datetime.timezone.utc).isoformat()
        for r in rooms:
            if seen[r['id']] is not None:
                sb(f"coliving_rooms?id=eq.{r['id']}", 'PATCH',
                   dict(patches[r['id']], checked_at=now))
        unread = {r['venue_id'] for r in rooms if seen[r['id']] is None}
        for v in name:
            if v not in unread:
                sb(f'coliving_homes?venue_id=eq.{v}', 'PATCH',
                   {'checked_on': datetime.date.today().isoformat(), 'updated_at': now})

    live_left = {}
    for r in rooms:
        st = patches.get(r['id'], {}).get('status', r['status'])
        live_left[r['venue_id']] = live_left.get(r['venue_id'], 0) + (st == 'live')

    rows = [[f"{name[r['venue_id']]}: {r['name']}", says[r['id']]]
            for r in todo if says.get(r['id'])]
    rows.sort(key=lambda x: ('hidden' not in x[1], 'a month' not in x[1], x[0]))
    look = [f'{name[v]} has no rooms showing' for v, n in live_left.items() if n == 0]
    look += [f"{name[r['venue_id']]}: {r['name']} could not be read this time"
             for r in rooms if seen[r['id']] is None and r['status'] == 'live']
    if fresh:
        look.append('New on their site, not on ours: ' + ', '.join(sorted(fresh)))

    out = {'rooms': len(rooms), 'homes': len(name), 'changed': 0 if hold else len(rows),
           'hold': hold, 'rows': rows, 'look': look, 'dry': dry}
    print(json.dumps(out, ensure_ascii=False, indent=1))
    print('trouble:', WHY or 'none')
    if not dry:
        print(sb('rpc/coliving_refresh_note', 'POST', {'p': out}))
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a') as f:
            f.write(f"changed={'yes' if todo and not hold and not dry else 'no'}\n")


if __name__ == '__main__':
    main()
