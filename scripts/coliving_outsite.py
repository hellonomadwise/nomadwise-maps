"""Outsite's homes, read again a few a day (24 Dec 2026).

Outsite writes every home as a plain page for readers like this one
(outsite.co/locations/<home>.md): each room with its size and its price by
the night, week and month. Five homes each morning, so every one is read
about once a week, and what changed goes into the same Monday email as the
Haaus rooms. Called from coliving_refresh.py; works on nothing else.

The same rules: a price that moves by more than 60% is named, not changed.
A room that has gone from the page is hidden, never deleted. If a home is
now for Outsite members only, that is named too.
"""
import re
import unicodedata

HOMES_A_DAY = 5


def slug(s):
    s = unicodedata.normalize('NFD', s or '')
    s = ''.join(c for c in s if not unicodedata.combining(c)).lower()
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')


def number(s):
    m = re.search(r'[\d,.]+', s or '')
    return float(m.group(0).replace(',', '')) if m else None


def parse(md):
    """({ref: {'price', 'currency', 'size'}}, members only?) or None."""
    rooms = {}
    for line in md.split('\n'):
        f = [x.strip() for x in line.strip().strip('|').split('|')]
        if len(f) != 8 or not f[1].startswith('Private Room'):
            continue
        price, cur = number(f[7]), f[7][-3:]
        if price and re.fullmatch('[A-Z]{3}', cur):
            rooms[slug(f[0])] = {'price': price, 'currency': cur, 'size': number(f[4]),
                                 'sleeps': int(number(f[2]) or 0) or None}
    if not rooms:
        return None
    rates = re.search(r'## Member rates(.*?)(?:\n## |\Z)', md, re.S)
    only = bool(rates and re.search(r'members only|member rates only', rates.group(1), re.I))
    return rooms, only


def cash(n, cur):
    return {'EUR': '€', 'USD': '$', 'GBP': '£'}.get(cur, cur + ' ') + f'{float(n):,.0f}'


def compare(rooms, page):
    """([(room id, what to save)], [what to say], [what to look at])."""
    save, say, look = [], [], []
    for r in rooms:
        got = page.get(r['ref'])
        if got is None:
            if r['status'] == 'live':
                save.append((r['id'], {'status': 'removed'}))
                say.append([r['name'], 'no longer on their site, now hidden'])
            continue
        if r['status'] != 'live':
            continue                 # hidden on purpose, for example under 7 m²
        patch, old = {}, float(r['price'] or 0)
        if got['currency'] != r['currency']:
            look.append(f"{r['name']} is now priced in {got['currency']}")
            continue
        if old != got['price']:
            if old and not 0.6 <= got['price'] / old <= 1.6:
                look.append(f"{r['name']} went from {cash(old, got['currency'])} to "
                            f"{cash(got['price'], got['currency'])}, so I left it")
                continue
            patch['price'] = got['price']
            say.append([r['name'], f"{cash(old, got['currency'])} to {cash(got['price'], got['currency'])} a month"])
        if got['size'] and float(r['size_m2'] or 0) != got['size']:
            patch['size_m2'] = got['size']
        if got['sleeps'] and r.get('sleeps') != got['sleeps']:
            patch['sleeps'] = got['sleeps']
        save.append((r['id'], patch))
    return save, say, look


def run(sb, get, now, dry):
    """Reads today's homes. Gives back (rows, look) for the week's email."""
    homes = sb('coliving_homes?source_name=eq.outsite.co&select=venue_id,checked_on,'
               'venues!venue_id(name,website)&order=checked_on.asc.nullsfirst,venue_id&limit=%d' % HOMES_A_DAY) or []
    rows, look = [], []
    for h in homes:
        v = h.get('venues') or {}
        name, url = v.get('name') or 'Home', (v.get('website') or '').split('?')[0].rstrip('/')
        code, md = get(url + '.md')
        page = parse(md) if code == 200 else None
        if not page:
            look.append(f"{name}: " + ('its page is gone' if code == 404 else 'its page could not be read'))
            continue
        if page[1]:
            look.append(f'{name} is now for Outsite members only')
        rooms = sb(f"coliving_rooms?venue_id=eq.{h['venue_id']}"
                   '&select=id,ref,name,price,currency,size_m2,sleeps,status,owner_set_at') or []
        live = [r for r in rooms if r['status'] == 'live']
        save, say, see = compare(rooms, page[0])
        if live and sum(1 for _, p in save if p.get('status') == 'removed') == len(live):
            look.append(f'{name}: none of its rooms are on the page, so I left it')
            continue
        look += [f'{name}: {x}' for x in see]
        rows += [[f'{name}: {n}', what] for n, what in say]
        if dry:
            continue
        # (a room its owner has set is theirs: migration 444)
        own = {r['id'] for r in rooms if r['owner_set_at']}
        for rid, patch in [x for x in save if x[0] not in own]:
            sb(f'coliving_rooms?id=eq.{rid}', 'PATCH', dict(patch, checked_at=now.isoformat()))
        sb(f"coliving_homes?venue_id=eq.{h['venue_id']}", 'PATCH',
           {'checked_on': now.date().isoformat(), 'updated_at': now.isoformat()})
    return rows, look
