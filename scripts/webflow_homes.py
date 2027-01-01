#!/usr/bin/env python3
"""Coliving homes -> the Coliving collection in Webflow (nomadwise.io/
coliving/<slug>; Jonathan, 23 Dec 2026).

Nomad Maps is the source. For every home that is on the site, or approved
and waiting, this writes one Webflow item: heading, Google title and
description, breadcrumb, five photos, website, and the page's words (about
the home, what is shared and included, its rooms and prices), so search
engines read the same facts the layout shows. An item is written only when
something changed, and photos only when the photos changed.

  * sync_settings 'coliving_address' {"live": false}: the collection is not
    on the site yet. Items are made ready and nothing is published.
  * {"live": true}: homes marked released are kept published, a home whose
    Publish was pressed goes live, and the old copy of a home under
    /coworking/ is taken down once its new page is up (kept as an archived
    item, nothing is deleted).

Runs after scripts/webflow_sync.py, which picks each home's region and
address. Ends in a second when there is nothing to do.
"""
import datetime
import hashlib
import html
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coliving_costs  # noqa: E402
import web_photos  # noqa: E402

SUPABASE_URL = os.environ.get('SUPABASE_URL', '').rstrip('/')
SERVICE_KEY = os.environ.get('SUPABASE_SERVICE_ROLE_KEY', '')
TOKEN = os.environ.get('WEBFLOW_API_TOKEN', '')
HOMES = '6b2c399696085d6c04986f73'
OLD, OLD_IMAGES = '65fa86d0e0379bf78d52448d', '65fa86d0e0379bf78d52451b'
REGIONS, LOCATIONS = '660a67b0318bdc118b67a3e5', '65fa86d0e0379bf78d52451c'
COUNTRIES = '660a654b9f17e25bfb2500bd'
MIN_PHOTOS = 3
MONTHS = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split()
report = {'places': [], 'made': [], 'changed': [], 'published': [], 'moved': [], 'same': 0, 'errors': []}
e = html.escape


def call(url, headers, method='GET', body=None):
    data = json.dumps(body).encode() if body is not None else None
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(
                    url, data=data, method=method,
                    headers=dict(headers, **{'Content-Type': 'application/json'})), timeout=60) as r:
                t = r.read().decode()
                return json.loads(t) if t else None
        except urllib.error.HTTPError as x:
            if x.code == 429 and attempt < 3:
                time.sleep(15 * (attempt + 1))
                continue
            raise RuntimeError(f'{x.code} {x.read().decode()[:300]}') from None


def sb(path, method='GET', body=None):
    return call(f'{SUPABASE_URL}/rest/v1/{path}',
                {'apikey': SERVICE_KEY, 'Authorization': f'Bearer {SERVICE_KEY}',
                 'Prefer': 'return=minimal' if method == 'PATCH' else 'return=representation'}, method, body)


def sb_all(path):
    """Every row. The database gives at most 1,000 at a time whatever limit
    is asked for: the rooms passed that on 29 Dec 2026, so 84 pages lost rooms
    from their words and 16 homes' room photos were never copied. The path
    needs an order that ends in a unique column."""
    out = []
    while True:
        page = sb(f'{path}&limit=1000&offset={len(out)}') or []
        out += page
        if len(page) < 1000:
            return out


# One at a time (25 Dec 2026). Website push and Website publish each have
# their own queue on GitHub, so both ran this at once on 24 Dec and made 31
# homes twice, the second copy at an address like ...-19f64. The lock is a
# row in sync_settings that runs out by itself if a run is stopped.
LOCK, LEASE = 'coliving_homes_lock', 360
_lock = {'mine': False, 'at': 0.0}


def stamp(plus=0):
    t = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(seconds=plus)
    return t.strftime('%Y-%m-%dT%H:%M:%SZ')


def set_lock(until, only_if=''):
    return call(f'{SUPABASE_URL}/rest/v1/sync_settings?key=eq.{LOCK}{only_if}&select=key',
                {'apikey': SERVICE_KEY, 'Authorization': f'Bearer {SERVICE_KEY}',
                 'Prefer': 'return=representation'}, 'PATCH', {'value': {'until': until}})


def take_turn():
    """True once no other run is writing coliving pages. The database lets
    only one run through: the row changes only when the last turn is over."""
    end = time.time() + float(os.environ.get('HOMES_WAIT') or 600)
    while True:
        if set_lock(stamp(LEASE), f'&value->>until=lt.{stamp()}'):
            _lock.update(mine=True, at=time.time())
            return True
        if time.time() > end:
            return False
        time.sleep(10)


def keep_turn():
    if _lock['mine'] and time.time() - _lock['at'] > 60:
        _lock['at'] = time.time()
        set_lock(stamp(LEASE))


def make(f, draft):
    """A new page, or the one already at this address: never a second."""
    data = {k: x for k, x in f.items() if x is not None}
    there = (wf(f"/collections/{HOMES}/items?slug={f['slug']}&limit=1") or {}).get('items') or []
    if there:
        wf(f"/collections/{HOMES}/items/{there[0]['id']}", 'PATCH',
           {'isDraft': draft, 'isArchived': False, 'fieldData': f})
        return there[0]['id']
    item = (wf(f'/collections/{HOMES}/items', 'POST',
               {'isDraft': draft, 'isArchived': False, 'fieldData': data}) or {}).get('id')
    if not item:
        raise RuntimeError('Webflow gave no id')
    return item


def wf(path, method='GET', body=None):
    keep_turn()
    time.sleep(0.6)     # well under Webflow's limit a minute
    return call('https://api.webflow.com/v2' + path,
                {'Authorization': f'Bearer {TOKEN}', 'accept': 'application/json'}, method, body)


_items = {}


def fields_of(coll, item):
    if not item:
        return {}
    if item not in _items:
        _items[item] = (wf(f'/collections/{coll}/items/{item}') or {}).get('fieldData') or {}
    return _items[item]


def day(d):
    y, m, dd = str(d)[:10].split('-')
    return f'{int(dd)} {MONTHS[int(m) - 1]} {y}'


def money(p, cur):
    n = float(p)
    t = f'{n:,.0f}' if n == int(n) else f'{n:,.2f}'
    return ('€' if cur == 'EUR' else '£' if cur == 'GBP' else 'US$' if cur == 'USD' else f'{cur} ') + t


def priced(rooms):
    """What the description may promise: prices only when it has them."""
    return 'monthly prices' if any(r.get('price') is not None for r in rooms) else 'free dates'


# The home's own note on stays often gives the shortest one already.
SAYS_STAY = re.compile(r'\b(minimum|shortest stay|stays (start at|run from)|at least one month)\b', re.I)


def words(v, h, rooms):
    """The page's words, the same facts the layout draws."""
    out = []

    def ul(title, items):
        if items:
            out.append(f'<h2>{e(title)}</h2><ul>' + ''.join(f'<li>{e(str(x))}</li>' for x in items) + '</ul>')
    if h.get('about'):
        out.append(f"<h2>About {e(v['name'])}</h2><p>{e(h['about'])}</p>"
                   + (f"<p>{e(h['stay_note'])}</p>" if h.get('stay_note') else ''))
    if h.get('min_stay_days') and not (h.get('about') and SAYS_STAY.search(h.get('stay_note') or '')):
        out.append(f"<p>Minimum stay {h['min_stay_days']} day{'' if h['min_stay_days'] == 1 else 's'}.</p>")
    ul('Shared spaces', h.get('shared'))
    ul('Included in the rent', h.get('included'))
    lines = []
    for r in rooms:
        bits = [r['name']]
        if r.get('shared'):
            bits += [x for x in (r.get('beds') and f"{r['beds']} beds in the room", (r.get('mix') or '').lower()) if x]
        elif r.get('sleeps'):
            bits.append(f"sleeps {'up to ' if r['sleeps'] > 2 else ''}{r['sleeps']}")
        if r.get('size_m2'):
            bits.append(f"{float(r['size_m2']):g} m²")
        if r.get('bathroom'):
            bits.append(r['bathroom'][:1].lower() + r['bathroom'][1:])
        bits.append(money(r['price'], r['currency']) + (' for 4 weeks' if r.get('per') == '4 weeks'
                                                             else f" a {r.get('per') or 'month'}") if r.get('price') is not None
                    else 'price on request')
        if r.get('price') is not None and r.get('shared'):
            bits[-1] += ' for 1 bed'
        elif r.get('price') is not None and r.get('price_for'):
            bits[-1] += ' for 1 person' if r['price_for'] == 1 else f" for {r['price_for']} people"
        lines.append(', '.join(bits))
    ul('Rooms and prices', lines)
    if lines:
        note = h.get('price_note') or ''
        out.append(f"<p>Prices from {e(h.get('source_name') or 'the home')}"
                   + (f", checked {day(h['checked_on'])}" if h.get('checked_on') else '') + '.'
                   + (f' {e(note)}' if note else '') + '</p>')
    return ''.join(out)


def build(v, h, rooms, place=None, spot=None):
    if not v.get('webflow_region_id'):
        return build_own_place(v, h, rooms, place, spot)
    rf = fields_of(REGIONS, v['webflow_region_id'])
    lf = fields_of(LOCATIONS, v.get('webflow_location_id'))
    country = rf.get('country') or lf.get('country')
    cf = fields_of(COUNTRIES, country)
    city, area = rf.get('name-label'), lf.get('name-label')
    if not (city and cf.get('name')):
        raise RuntimeError('no city or country in Webflow')
    where = (f'{area}, ' if area else '') + city
    n = v['name']
    says = n if n.strip().lower().endswith('coliving') else f'{n}: Coliving'
    flag = (cf.get('flag-icon') or {}).get('url')
    pic = f'<img src="{e(flag)}" alt="" width="20" height="15"> ' if flag else ''
    trail = [f"<a href=\"/country/{e(cf['slug'])}\">{pic}{e(cf.get('label') or cf['name'])}</a>",
             f"<a href=\"/region/{e(rf['slug'])}\">{e(city)}</a>"]
    if area:
        trail.append(f"<a href=\"/locations/{e(lf['slug'])}\">{e(area)}</a>")
    f = {'name': n, 'slug': v['webflow_slug'],
         'h1-label': f'{says} in {where}', 'title-tag': f'{says} in {city}',
         'meta-description': f'{n} is a coliving home in {where}. See its rooms, {priced(rooms)}, '
                             'minimum stay and what is included in the rent.',
         'breadcrumb': crumb(spot or place, n) or '<p>' + ' / '.join(trail + [e(n)]) + '</p>',
         'body': words(v, h, rooms),
         'google-rating': rating(v),
         'website': v.get('website') or None,
         'country': country, 'region': v['webflow_region_id'],
         'location': v.get('webflow_location_id') or None}
    return f, f'{n} in {where}'


_countries = {}
DIRECTORY = {'live': False, 'pages': set(), 'all': {}}


def step(p):
    """A link to a country, region or area. One without a page of its own
    opens the front page on it."""
    to = ('/coliving/' if p['id'] in DIRECTORY['pages'] else '/coliving#') + p['slug']
    pic = f'<img src="{e(p["flag"])}" alt="" width="20" height="15"> ' if p.get('flag') else ''
    return f'<a href="{e(to)}">{pic}{e(p["name"])}</a>'


def crumb(place, name):
    """Coliving / Spain / Barcelona / El Born / the home, once the directory
    is on the site (migrations 437 and 438): the same steps as a coworking
    page. [place]: the home's area, or its region when it has no area."""
    if not DIRECTORY['live'] or not place:
        return None
    up, p = [], place
    while p and len(up) < 3:
        up.insert(0, step(p))
        p = DIRECTORY['all'].get(p.get('parent_id'))
    return '<p><a href="/coliving">Coliving</a> / ' + ' / '.join(up) + f' / {e(name)}</p>'


def flags(places):
    """Each country's flag, from the site's own Countries (once each)."""
    ids = {c['name']: c['id'] for c in sb('webflow_countries?select=id,name&limit=500') or []}
    for p in places.values():
        if p.get('level') == 'country' and not p.get('flag') and ids.get(p['name']):
            url = (fields_of(COUNTRIES, ids[p['name']]).get('flag-icon') or {}).get('url')
            if url:
                sb(f"coliving_places?id=eq.{p['id']}", 'PATCH', {'flag': url})
                p['flag'] = url


# Places English puts 'the' before.
THE = {'Azores', 'Algarve', 'Pyrenees', 'French Alps', 'United States', 'United Kingdom', 'Philippines', 'Netherlands',
       'Canary Islands', 'Dominican Republic', 'Czech Republic', 'Maldives', 'Dolomites', 'Alps', 'Gothic Quarter'}
SIGN = {'EUR': '\u20ac', 'GBP': '\u00a3', 'USD': 'US$'}


def the(name):
    return f'the {name}' if name in THE else name


def cost(p, c):
    return f"{SIGN.get(c, c + ' ')}{float(p):,.0f}"


def from_price(homes):
    """The lowest monthly price of a private room, in the money most homes there use."""
    m = [x for x in homes if x.get('p') and x.get('u') == 'month']
    if len(m) < 3:
        return ''
    cur = [x['c'] for x in m]
    top = max(sorted(set(cur)), key=cur.count)
    return cost(min(float(x['p']) for x in m if x['c'] == top), top)


def per(u):
    return 'for 4 weeks' if u == '4 weeks' else f'a {u}'


def span(lo, hi, c, u):
    """€725 to €1,145 a month"""
    lo, hi = float(lo), float(hi or lo)
    top = cost(hi, c) if c in SIGN else f'{hi:,.0f}'
    return (cost(lo, c) if hi <= lo else f'{cost(lo, c)} to {top}') + ' ' + per(u)


def main_group(homes):
    """The homes that can be compared: same money, same length of stay. By
    the month when at least two homes do that, else what most homes use."""
    g = {}
    for x in homes:
        if x.get('p'):
            g.setdefault((x['c'], x['u']), []).append(x)
    if not g:
        return None, []
    best = sorted(g, key=lambda k: (not (k[1] == 'month' and len(g[k]) > 1), -len(g[k]), k[1] != 'month', k))[0]
    return best, g[best]


def and_(a):
    return a[0] if len(a) == 1 else ', '.join(a[:-1]) + ' and ' + a[-1]


def costs(homes, where, lv, page=lambda i, n: e(n)):
    """'What coliving in <place> costs': prices by area and four questions
    (Jonathan, 27 Dec 2026). Everything comes from the homes' own details,
    nothing is converted or worked out. coliving-dir.js takes this text off
    the page and draws it, so Google and visitors get the same words: keep
    the shape (h2, p, ul of <strong>, then h3 and p) as it is."""
    n = len(homes)
    (key, main) = main_group(homes)
    if not key or n < 3:
        return ''
    areas = {}
    for x in homes:
        areas.setdefault(x.get('a') or '', []).append(x)
    by_area = lv != 'location' and len([a for a in areas if a]) > 1 and len(areas.get('', [])) * 2 <= n
    rows = []
    if by_area:
        for a, l in sorted(areas.items(), key=lambda z: (z[0] == '', -len(z[1]), z[0])):
            k, g = main_group(l)
            says = span(min(float(x['p']) for x in g), max(float(x['hi'] or x['p']) for x in g), *k) if k else 'price on request'
            rows.append(f"<li><strong>{page(l[0].get('ai'), a) if a else 'Other areas'}</strong>: {len(l)} {'home' if len(l) == 1 else 'homes'}, {says}</li>")
    else:
        for x in sorted(homes, key=lambda z: z['n']):
            says = span(x['p'], x.get('hi'), x['c'], x['u']) if x.get('p') else 'price on request'
            rows.append(f"<li><strong><a href=\"/coliving/{e(x['s'])}\">{e(x['n'])}</a></strong>: {says}</li>")

    def at(x):
        return f"in {the(x['a'])}" if by_area and x.get('a') else f"at {x['n']}"
    qa = []
    sets = {}
    for x in homes:
        if x.get('p'):
            sets.setdefault((x['c'], x['u']), []).append(x)
    says = []
    for (c, u), g in sorted(sets.items(), key=lambda z: (z[0] != key, -len(z[1]), z[0])):
        if (c, u) != key and (len(g) < 2 or len(says) > 1):
            continue
        lo, hi = min(g, key=lambda x: float(x['p'])), max(g, key=lambda x: float(x['hi'] or x['p']))
        low, high = cost(lo['p'], c), cost(hi['hi'] or hi['p'], c)
        s = f"Private rooms on this page start at {low} {per(u)}" if len(g) == n else f"{'For 4 weeks' if u == '4 weeks' else 'By the ' + u}, private rooms start at {low}"
        if high == low:
            s += f', {at(lo)}.'
        elif at(lo) == at(hi):
            s += f' and go up to {high}, both {at(lo)}.' if len(g) > 1 and by_area else f' and go up to {high}, {at(lo)}.'
        else:
            s += f', {at(lo)}, and go up to {high}, {at(hi)}.'
        if len(g) < n:
            s = s[:-1] + f' ({len(g)} of the {n} homes).'
        says.append(s)
    a = ' '.join(says)
    s = [x for x in homes if x.get('sp')]
    if s:
        k = max(sorted({(x['sc'], x['su']) for x in s}), key=lambda k: (k == key, sum((x['sc'], x['su']) == k for x in s)))
        b = min((x for x in s if (x['sc'], x['su']) == k), key=lambda x: float(x['sp']))
        a += f" A place in a shared room starts at {cost(b['sp'], k[0])} {per(k[1])}, at {b['n']}."
    qa.append((f'How much does coliving in {where} cost?', a))
    d = [x for x in homes if x.get('d')]
    if d:
        low = min(x['d'] for x in d)
        who = [x['n'] for x in d if x['d'] == low]
        day = lambda k: '1 night' if k == 1 else f'{k} days'  # noqa: E731
        a = f"The shortest minimum stay is {day(low)}, at {and_(who) if len(who) < 4 else 'all ' + str(n) + ' homes' if len(who) == n else str(len(who)) + ' of the ' + str(n) + ' homes'}."
        ds = [x['d'] for x in d]
        top = max(sorted(set(ds)), key=ds.count)
        if top != low and ds.count(top) > 2:
            a += f' {ds.count(top)} of the {n} homes start at {day(top)}.'
        if len(d) < n:
            a += f" {n - len(d)} {'home does' if n - len(d) == 1 else 'homes do'} not give one."
        qa.append(('What is the shortest stay?', a))
    w = [x['n'] for x in homes if x.get('w')]
    if w:
        a = (f"All {n} homes have coworking on site or in the price." if len(w) == n
             else f"{and_(w)} {'has' if len(w) == 1 else 'have'} coworking on site or in the price." if len(w) < 5
             else f'{len(w)} of the {n} homes have coworking on site or in the price.')
        qa.append(('Can I work from the house?', a + " Each home's page says what it has to work from."))
    inc = {k: [x for x in homes if re.search(r, ' | '.join(x.get('i') or []), re.I)] for k, r in (
        ('Wi-Fi', r'wi-?fi|internet|fibre'), ('cleaning', r'\bclean(ing|ed)\b(?! products)|housekeeping'),
        ('bills', r'\bbills\b|utilities|electricity'))}
    got = [f"{k}{' is included' if not i else ''} at {'all ' + str(n) if len(v) == n else len(v)}{' homes' if not i and len(v) == n else ' of the ' + str(n) + ' homes' if not i else ''}"
           for i, (k, v) in enumerate((k, v) for k, v in inc.items() if v)]
    if got:
        a = and_(got) + '.'
        a = a[0].upper() + a[1:]
        if any(re.search(r'(utilities|bills|electricity)[^|]*up to', ' | '.join(x.get('i') or []), re.I) for x in inc['bills']):
            a += ' Some homes include bills up to a limit.'
        qa.append(('What is included in the price?', a + " Each home's page lists what is included and any extra fees."))
    mixed = by_area and any(len({(x['c'], x['u']) for x in l if x.get('p')}) > 1 for l in areas.values())
    return (f'<h2>What coliving in {e(where)} costs</h2><p>The prices of the homes on this page, as each home gives them.'
            + (' Where homes in one place price in different ways, the most common way is shown.' if mixed else '') + '</p>'
            f"<ul>{''.join(rows)}</ul>" + ''.join(f'<h3>{e(x)}</h3><p>{e(y)}</p>' for x, y in qa))


def place_pages(shots):
    """The places' own pages (/coliving/spain, /coliving/barcelona and
    /coliving/barcelona-sant-andreu, migration 438): one item each in the
    same collection, marked 'place'. Google reads the heading and the list
    of homes; nomadmaps.io/coliving-dir.js draws the cards, filters and map."""
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    for p in sb('rpc/coliving_place_pages', 'POST', {}) or []:
        try:
            n, lv = p['homes'], p.get('level') or 'region'
            plain, where = p['name'], the(p['name'])
            # In Spain; in Barcelona, Spain; in Sant Andreu, Barcelona.
            full = where if lv == 'country' else f"{where}, {the(p['parent']) if lv == 'location' and p.get('parent') else the(p['country'])}"
            me = DIRECTORY['all'].get(p['id']) or {}
            up, q = [], DIRECTORY['all'].get(me.get('parent_id'))
            while q and len(up) < 2:
                up.insert(0, step(q))
                q = DIRECTORY['all'].get(q.get('parent_id'))
            rows = ''.join(
                f"<li><a href=\"/coliving/{e(x['s'])}\">{e(x['n'])}</a>"
                + (f", {e(x['a'])}" if x.get('a') and x['a'].lower() != plain.lower() else '')
                + (f", {x['b']} bedrooms" if x.get('b') else '')
                + (f", from {e(cost(x['p'], x['c']))} {'for 4 weeks' if x['u'] == '4 weeks' else 'a ' + e(x['u'])}" if x.get('p') else '')
                + (f", minimum stay {x['d']} days" if (x.get('d') or 0) > 1 else '') + '</li>' for x in p['list'])
            low = from_price(p['list'])
            f = {'name': f'Coliving in {where}', 'slug': p['slug'], 'page-kind': 'place',
                 'h1-label': f'Coliving in {full}',
                 'title-tag': f'Coliving in {full}: Rooms by the Month',
                 'meta-description': f'Compare {n} coliving homes in {full}, ' + (f'from {low} a month. ' if low else '')
                                     + ('See' if low else 'with') + ' room prices, minimum stays, free dates and cafes and coworking spaces nearby.',
                 'breadcrumb': '<p><a href="/coliving">Coliving</a> / ' + ' / '.join(up + [e(plain)]) + '</p>',
                 'body': f'<h2>All {n} coliving homes in {e(where)}</h2><ul>{rows}</ul>'
                         + costs(p['list'], where, lv, lambda i, nm: step(DIRECTORY['all'][i]) if i in DIRECTORY['pages'] and i in DIRECTORY['all'] else e(nm))}
            h = hashlib.sha256(json.dumps([f, p.get('photo')], sort_keys=True).encode()).hexdigest()[:24]
            item, wrote = p.get('item'), False
            if not item or h != p.get('hash'):
                if p.get('photo'):
                    f['image-1'] = {'url': shots.convert(p['photo'], p['slug']), 'alt': f'Coliving in {where}'}
                if item:
                    wf(f'/collections/{HOMES}/items/{item}', 'PATCH', {'fieldData': f})
                else:
                    item = make(f, False)
                sb(f"coliving_places?id=eq.{p['id']}", 'PATCH', {'webflow_item_id': item, 'webflow_hash': h})
                report['places'].append(where)
                wrote = True
            if DIRECTORY['live'] and (wrote or not p.get('live_at')):
                wf(f'/collections/{HOMES}/items/publish', 'POST', {'itemIds': [item]})
                sb(f"coliving_places?id=eq.{p['id']}", 'PATCH', {'webflow_live_at': now})
            if DIRECTORY['live']:
                DIRECTORY['pages'].add(p['id'])
        except Exception as x:  # noqa: BLE001
            report['errors'].append(f"place {p.get('name')}: {str(x)[:250]}")


def costs_page():
    """/coliving/costs (scripts/coliving_costs.py), written again when a price
    or a home changes. Off: sync_settings coliving_costs "live": false takes
    the page off the site, and the links to it go with it (coliving_dir)."""
    row = sb('sync_settings?key=eq.coliving_costs&select=value') or []
    if not row or not DIRECTORY['live']:
        return
    st, all_ = dict(row[0]['value'] or {}), DIRECTORY['all']

    def keep(**k):
        st.update(k)
        sb('sync_settings?key=eq.coliving_costs', 'PATCH', {'value': st})
    try:
        if st.get('live') is not True:
            if st.get('item') and st.get('live_at'):
                wf(f"/collections/{HOMES}/items/{st['item']}/live", 'DELETE')
                keep(live_at=None, hash=None)
            return
        v = {x['id']: x for x in sb_all('venues?type=eq.coliving&website_status=eq.released&webflow_slug=not.is.null'
                                        '&website_retired_at=is.null&select=id,name&order=id')}
        rooms = {}
        for r in sb_all('coliving_rooms?status=eq.live&select=id,venue_id,price,currency,per,shared,bathroom,checked_at&order=id'):
            rooms.setdefault(r['venue_id'], []).append(dict(r, checked=r['checked_at']))
        homes = []
        for h in sb_all('coliving_homes?select=venue_id,place_id,included,min_stay_days&order=venue_id'):
            place = all_.get(h['place_id'])
            if h['venue_id'] in v and place:
                homes.append({'n': v[h['venue_id']]['name'], 'place': place, 'country': all_.get(place.get('parent_id')),
                              'included': h['included'], 'stay': h['min_stay_days'], 'rooms': rooms.get(h['venue_id'], [])})

        def link(p):
            to = ('/coliving/' if p['id'] in DIRECTORY['pages'] else '/coliving#') + p['slug']
            return f'<a href="{e(to)}">{e(p["name"])}</a>'
        f = coliving_costs.page(homes, datetime.date.today().year, cost, link)
        if not f:
            return
        h = hashlib.sha256(json.dumps(f, sort_keys=True).encode()).hexdigest()[:24]
        if h == st.get('hash') and st.get('live_at'):
            return
        item = make(f, False)
        wf(f'/collections/{HOMES}/items/publish', 'POST', {'itemIds': [item]})
        keep(item=item, hash=h, live_at=datetime.datetime.now(datetime.timezone.utc).isoformat())
        report['places'].append('the costs page')
    except Exception as x:  # noqa: BLE001
        report['errors'].append(f'costs page: {str(x)[:250]}')


def build_own_place(v, h, rooms, place, spot=None):
    """A home somewhere coworking has no Region for: the words come from
    its own place (migration 433). The country is set when the site has it."""
    if not place:
        raise RuntimeError('no place yet: its town and country are needed')
    if not _countries:
        for c in sb('webflow_countries?select=id,name&limit=500') or []:
            _countries[c['name'].strip().lower()] = c['id']
    country = _countries.get(place['country'].strip().lower())
    n, where = v['name'], place['name']
    area = (h.get('area') or '').strip()
    full = f'{area}, {where}' if area and area.lower() != where.lower() else where
    says = n if n.strip().lower().endswith('coliving') else f'{n}: Coliving'
    f = {'name': n, 'slug': v['webflow_slug'],
         'h1-label': f'{says} in {full}', 'title-tag': f'{says} in {where}',
         'meta-description': f'{n} is a coliving home in {full}. See its rooms, {priced(rooms)}, '
                             'minimum stay and what is included in the rent.',
         'breadcrumb': crumb(spot or place, n) or '<p>' + ' / '.join(e(x) for x in (place['country'], where, n)) + '</p>',
         'body': words(v, h, rooms), 'google-rating': rating(v),
         'website': v.get('website') or None,
         'country': country, 'region': None, 'location': None}
    return f, f'{n} in {full}'


def rating(v):
    r_, c_ = v.get('google_rating_snapshot'), v.get('google_reviews_snapshot')
    return f'{float(r_):.1f} / ({int(c_)})' if r_ and c_ else None


def keep_photos(shots, limit=150):
    """Our own copies of a new home's photos, and of its rooms' photos
    (Jonathan, 23 Dec 2026: "high quality in terms of images"). A page that
    loads pictures from the home's own site loses them the day that site
    is redone. WebP under 90 KB, as everywhere else; where each came from
    and how big it was is kept in photos_from. Haaus is left as it is: its
    rooms are read again every week and compared with its own links."""
    homes = sb_all('coliving_homes?source_name=neq.haaus.eu&select=venue_id,photos_from&order=venue_id')
    if not homes:
        return
    was = {h['venue_id']: h.get('photos_from') or {} for h in homes}
    venues = [v for v in sb_all('venues?type=eq.coliving&select=id,name,website_photos&order=id') if v['id'] in was]
    rooms = sb_all('coliving_rooms?select=id,venue_id,ref,photos&order=id')
    left = [limit]

    def ours(urls, hint, notes):
        out, changed = [], False
        for u in urls or []:
            if shots.is_web_ready(u) or not str(u).startswith('http') or left[0] <= 0:
                out.append(u)
                continue
            left[0] -= 1
            keep_turn()
            before = len(shots.log)
            link = shots.convert(u, hint)
            fact = shots.log[before] if len(shots.log) > before else {}
            if link != u:
                notes[link.rsplit('/', 1)[-1]] = {'from': u, 'size': fact.get('source_size')}
                changed = True
            else:
                report['errors'].append(f"photo kept as it was: {u[:100]} {fact.get('error', '')}"[:220])
            out.append(link)
        return out, changed
    for v in venues:
        notes = dict(was.get(v['id']) or {})
        new, moved = ours(v.get('website_photos'), v['name'], notes)
        if moved:
            sb(f"venues?id=eq.{v['id']}", 'PATCH', {'website_photos': new})
        for r in rooms:
            if r['venue_id'] != v['id']:
                continue
            got, ch = ours(r.get('photos'), f"{v['name']} {r.get('ref') or ''}", notes)
            if ch:
                sb(f"coliving_rooms?id=eq.{r['id']}", 'PATCH', {'photos': got})
                moved = True
        if moved:
            sb(f"coliving_homes?venue_id=eq.{v['id']}", 'PATCH', {'photos_from': notes})
            report['photos_kept'] = report.get('photos_kept', 0) + 1


def take_down(v):
    """The old copy under /coworking/: off the site and archived."""
    cms = v['webflow_cms_id']
    old = (wf(f'/collections/{OLD}/items/{cms}') or {}).get('fieldData') or {}
    for coll, item in ((OLD, cms), (OLD_IMAGES, old.get('image-reference'))):
        if not item:
            continue
        try:
            wf(f'/collections/{coll}/items/{item}/live', 'DELETE')
        except RuntimeError as x:
            if not str(x).startswith(('404', '409')):
                raise
        wf(f'/collections/{coll}/items/{item}', 'PATCH', {'isArchived': True, 'isDraft': True})
    sb(f"venues?id=eq.{v['id']}", 'PATCH', {'webflow_cms_id': None})


def main():
    if not (SUPABASE_URL and SERVICE_KEY and TOKEN):
        print('webflow homes: a key is missing, nothing done')
        return 0
    setting = sb('sync_settings?key=eq.coliving_address&select=value') or []
    if not setting:
        print('webflow homes: waiting for migration 431')
        return 0
    if not take_turn():
        print('webflow homes: another run is writing these pages, left to it')
        return 0
    try:
        return write_pages((setting[0]['value'] or {}).get('live') is True)
    finally:
        set_lock(stamp())


def write_pages(live):
    places = {}
    try:
        sb('rpc/coliving_places_fill', 'POST', {})
        places = {p['id']: p for p in sb_all('coliving_places_shown?select=*&order=id')}
    except RuntimeError as x:
        report['errors'].append(f'places: {str(x)[:200]}')
    shots = web_photos.WebPhotos(SUPABASE_URL, SERVICE_KEY)
    try:
        keep_photos(shots)
    except Exception as x:  # noqa: BLE001
        report['errors'].append(f'photo copies: {str(x)[:200]}')
    # The directory (migration 437): /coliving and the places' own pages.
    on = sb('sync_settings?key=eq.coliving_directory&select=value') or []
    if on:
        DIRECTORY['live'] = (on[0]['value'] or {}).get('live') is True
        DIRECTORY['all'] = places
        if DIRECTORY['live']:
            DIRECTORY['pages'] = {p['id'] for p in sb('coliving_places?webflow_live_at=not.is.null&select=id') or []}
        try:
            flags(places)
        except Exception as x:  # noqa: BLE001
            report['errors'].append(f'flags: {str(x)[:200]}')
        place_pages(shots)
        costs_page()
    venues = sb_all('venues?type=eq.coliving&website_status=in.(released,published_hidden)&webflow_slug=not.is.null'
                '&website_retired_at=is.null&select=id,name,website,website_photos,website_status,website_prepared,'
                'webflow_slug,webflow_cms_id,webflow_region_id,webflow_location_id,google_rating_snapshot,'
                'google_reviews_snapshot,website_publish_requested_at&order=name,id')
    homes = {h['venue_id']: h for h in sb_all('coliving_homes?select=*&order=venue_id')}
    rooms = {}
    for r in sb_all('coliving_rooms?status=eq.live&select=venue_id,name,size_m2,sleeps,price_for,shared,beds,mix,price,per,currency,bathroom,free_from,ref'
                '&order=price.asc.nullslast,ref.asc,id'):
        rooms.setdefault(r['venue_id'], []).append(r)
    now = lambda: datetime.datetime.now(datetime.timezone.utc).isoformat()  # noqa: E731
    for v in venues:
        h = homes.get(v['id'])
        place = places.get((h or {}).get('place_id'))
        if not h or not (v.get('webflow_region_id') or place):
            continue
        try:
            f, alt = build(v, h, rooms.get(v['id'], []), place, places.get(h.get('area_place_id')) or place)
            urls = [u for u in v.get('website_photos') or [] if str(u).startswith('http')][:5]
            if len(urls) < MIN_PHOTOS:
                raise RuntimeError(f'only {len(urls)} photos')
            digest = lambda x: hashlib.sha256(json.dumps(x, sort_keys=True).encode()).hexdigest()[:24]  # noqa: E731
            fh, ph = digest(f), digest(urls)
            item = h.get('webflow_item_id')
            if ph != h.get('webflow_photo_hash') or not item:
                for n in range(1, 6):
                    f[f'image-{n}'] = ({'url': shots.convert(urls[n - 1], v['webflow_slug']),
                                        'alt': alt if n == 1 else f'{alt}, photo {n}'}
                                       if n <= len(urls) else None)
            wrote = False
            if not item:
                item = make(f, v['website_status'] != 'released')
                sb(f"coliving_homes?venue_id=eq.{v['id']}", 'PATCH', {'webflow_item_id': item})
                report['made'].append(v['name'])
                wrote = True
            elif fh != h.get('webflow_hash') or ph != h.get('webflow_photo_hash'):
                wf(f'/collections/{HOMES}/items/{item}', 'PATCH', {'fieldData': f})
                report['changed'].append(v['name'])
                wrote = True
            if wrote:
                sb(f"coliving_homes?venue_id=eq.{v['id']}", 'PATCH',
                   {'webflow_hash': fh, 'webflow_photo_hash': ph, 'webflow_synced_at': now()})
            else:
                report['same'] += 1
            asked = v['website_status'] == 'published_hidden' and v.get('website_publish_requested_at')
            if v['website_status'] == 'published_hidden' and not asked:
                # Ready to go live: the app shows Publish.
                prep = dict(v.get('website_prepared') or {})
                if not (prep.get('webflow_check') or {}).get('ok'):
                    prep['webflow_check'] = {'ok': True, 'issues': [], 'photos': len(urls),
                                             'listing_name': v['name'], 'checked_at': now()}
                    sb(f"venues?id=eq.{v['id']}", 'PATCH', {'website_prepared': prep})
                continue
            if not live:
                continue
            if wrote or asked or not h.get('webflow_live_at'):
                wf(f'/collections/{HOMES}/items/publish', 'POST', {'itemIds': [item]})
                sb(f"coliving_homes?venue_id=eq.{v['id']}", 'PATCH', {'webflow_live_at': now()})
                report['published'].append(v['name'])
            if asked:
                prep = dict(v.get('website_prepared') or {})
                prep['webflow_check'] = {'ok': True, 'issues': [], 'photos': len(urls), 'published': True,
                                         'published_at': now(), 'checked_at': now()}
                sb(f"venues?id=eq.{v['id']}", 'PATCH',
                   {'website_status': 'released', 'website_synced_at': now(),
                    'website_publish_requested_at': None, 'website_prepared': prep})
            if v.get('webflow_cms_id'):
                take_down(v)
                report['moved'].append(v['name'])
        except Exception as x:  # noqa: BLE001
            report['errors'].append(f"{v['name']}: {str(x)[:250]}")
    # A home put to one side in Nomad Maps (Jonathan, 24 Dec 2026: "3. 1.",
    # hide Nomadico Buenos Aires and 4Seas Nimman): its page comes off the
    # site and stays in Webflow, so approving it again puts it back.
    for v in sb('venues?type=eq.coliving&website_status=eq.not_on_site&website_dismissed_at=not.is.null'
                '&select=id,name&order=name') or []:
        h = homes.get(v['id']) or {}
        if not (h.get('webflow_live_at') and h.get('webflow_item_id')):
            continue
        try:
            try:
                wf(f"/collections/{HOMES}/items/{h['webflow_item_id']}/live", 'DELETE')
            except RuntimeError as x:
                if not str(x).startswith(('404', '409')):
                    raise
            sb(f"coliving_homes?venue_id=eq.{v['id']}", 'PATCH', {'webflow_live_at': None})
            report.setdefault('hidden', []).append(v['name'])
        except Exception as x:  # noqa: BLE001
            report['errors'].append(f"hide {v['name']}: {str(x)[:250]}")
    print(json.dumps(report, indent=1, ensure_ascii=False))
    return 1 if report['errors'] else 0


if __name__ == '__main__':
    sys.exit(main())
