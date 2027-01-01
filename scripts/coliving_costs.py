"""The words of /coliving/costs, "What does coliving cost in 2027?" (Jonathan
chose mock-up A on 1 Jan 2027).

Every figure is a price a home gives on its own website, or a count of homes.
Nothing is averaged or converted. "Half start at or below" is the real price
of the home in the middle when the homes stand in order of price.

coliving-dir.js reads this text off the page and draws the boxes, tables and
bars, so Google and visitors get the same words. Keep the shape of each list
line as it is:
  In euros: 108 homes, half start at €892 a month or less, cheapest €450, dearest €2,196
  Spain: 59 homes, lowest €475, half at or below €895
  Wi-Fi: 306 of 314 homes
"""
import collections
import html
import re

e = html.escape
NAMES = {'EUR': ('euros', 'In euros'), 'USD': ('US dollars', 'In US dollars'), 'AUD': ('Australian dollars', 'In Australian dollars'),
         'GBP': ('pounds', 'In pounds')}
GROUPS = (('EUR', 'month'), ('USD', 'month'), ('AUD', 'week'))
CHAINS = ('Haaus', 'UKO', 'Outsite', 'Nomadico', 'Plura')
INCLUDED = (('Wi-Fi', r'wi-?fi|internet|fibre|fiber'), ('Coworking space', r'cowork|workspace'), ('Cleaning', r'clean|housekeep'),
            ('Bills', r'bill|utilit|electric'), ('Linen or towels', r'linen|towel|bedding|sheets'), ('Breakfast', r'breakfast'))
MONTHS = 'January February March April May June July August September October November December'.split()


def half(v):
    return sorted(v)[(len(v) - 1) // 2]


def day(d, year=True):
    y, m, x = str(d)[:10].split('-')
    return f'{int(x)} {MONTHS[int(m) - 1]}' + (f' {y}' if year else '')


def chain(homes):
    """(company, how many) when one company runs most of these homes."""
    if len(homes) < 5:
        return None
    c, n = collections.Counter(next((k for k in CHAINS if h['n'].startswith(k)), '') for h in homes).most_common(1)[0]
    if not c:
        c, n = max(((k, sum(h['n'].startswith(k) for h in homes)) for k in CHAINS), key=lambda z: z[1])
    return (c, n) if n * 2 > len(homes) else None


def page(homes, year, cost, link):
    """homes: {n, place, country (each {id, name, slug}), included, stay,
    rooms: [{price, currency, per, shared, bathroom, checked}]}.
    cost(price, currency) and link(place) come from webflow_homes.py.
    Returns None while there is too little to say."""
    groups, checked = {}, []
    for h in homes:
        for c, u in GROUPS:
            p = [float(r['price']) for r in h['rooms'] if r['price'] and not r['shared'] and r['currency'] == c and r['per'] == u]
            if p:
                groups.setdefault((c, u), []).append(dict(h, low=min(p)))
                checked += [str(r['checked'])[:10] for r in h['rooms'] if r.get('checked')]
    groups = {k: groups[k] for k in GROUPS if len(groups.get(k, [])) >= 10}
    if ('EUR', 'month') not in groups:
        return None
    n = sum(len(g) for g in groups.values())
    mid = {k: half([h['low'] for h in g]) for k, g in groups.items()}
    eur = cost(mid[('EUR', 'month')], 'EUR')
    intro = f'Half of the homes that price in euros have a private room for {eur} a month or less.'
    if ('USD', 'month') in mid:
        intro += f" For homes that price in US dollars it is {cost(mid[('USD', 'month')], 'USD')} or less."
    intro += f' These are real prices from {n} homes, read on their own websites.'
    top = ''.join(f"<li><strong>{NAMES[c][1]}</strong>: {len(g)} homes, half start at {cost(mid[(c, u)], c)} a {u} or less, "
                  f"cheapest {cost(min(h['low'] for h in g), c)}, dearest {cost(max(h['low'] for h in g), c)}</li>"
                  for (c, u), g in groups.items())

    def rows(g, c, key):
        by = {}
        for h in g:
            if h.get(key):
                by.setdefault(h[key]['id'], []).append(h)
        l = sorted((x for x in by.values() if len(x) >= 3), key=lambda x: (-len(x), x[0][key]['name']))
        return ''.join(f"<li><strong>{link(x[0][key])}</strong>: {len(x)} homes, lowest {cost(min(h['low'] for h in x), c)}, "
                       f"half at or below {cost(half([h['low'] for h in x]), c)}</li>" for x in l), l
    b = f'<p>{e(intro)}</p><ul>{top}</ul>'
    notes = []
    for (c, u), g in groups.items():
        t = chain(g)
        if t and u == 'week':
            notes.append(f'{t[1]} of the {len(g)} homes that price in {NAMES[c][0]} are run by one company, {t[0]}.')
    b += ''.join(f'<p>{e(x)}</p>' for x in notes)
    b += '<h2>Prices by country and city</h2><p>A private room for a month. Only places where at least three homes show a monthly price.</p>'
    for c in ('EUR', 'USD', 'GBP'):
        g = groups.get((c, 'month'))
        if not g:
            continue
        for key, label in (('country', 'by country'), ('place', 'by city or island')):
            li, l = rows(g, c, key)
            if len(l) >= 3:
                b += f'<h3>{NAMES[c][1]}, {label}</h3><ul>{li}</ul>'
                if key == 'place':
                    for x in l:
                        t = chain(x)
                        if t:
                            b += f"<p>{t[1]} of the {len(x)} homes in {e(x[0][key]['name'])} are run by one company, {t[0]}.</p>"
    both, more = 0, 0
    for h in groups[('EUR', 'month')]:
        r = [x for x in h['rooms'] if x['price'] and not x['shared'] and x['currency'] == 'EUR' and x['per'] == 'month' and x['bathroom']]
        own = [float(x['price']) for x in r if re.match(r'private bath', x['bathroom'], re.I)]
        sh = [float(x['price']) for x in r if not re.match(r'private bath', x['bathroom'], re.I)]
        if own and sh:
            both += 1
            more += min(own) > min(sh)
    if both >= 8:
        b += ('<h3>Want your own bathroom?</h3>'
              f'<p>{both} homes offer both kinds of room in euros. In {more} of them the cheapest room with its own bathroom costs more than the cheapest room that shares one.</p>')
    stay = [h['stay'] for h in homes if h.get('stay')]
    if len(stay) >= 20:
        b += ('<h3>Only staying a week?</h3>'
              f'<p>Of the {len(stay)} homes that state a shortest stay, {sum(x <= 7 for x in stay)} let you stay for a week or less.</p>')
    said = [[str(i) for i in h['included']] for h in homes if h.get('included')]
    got = []
    for k, rx in INCLUDED:
        got.append((k, sum(any(re.search(rx, i, re.I) and not (k == 'Cleaning' and re.search('suppl|product', i, re.I)) for i in l) for l in said)))
    got.sort(key=lambda z: -z[1])
    b += ('<h2>What is included in the price</h2>'
          f'<p>How many of {len(said)} homes say so on their website. If a home does not mention something, ask before you book.</p>'
          '<ul>' + ''.join(f'<li><strong>{k}</strong>: {x} of {len(said)} homes</li>' for k, x in got if x) + '</ul>')
    a, z = min(checked), max(checked)
    b += ('<h2>How we counted</h2>'
          f"<p>We read the prices on each home's own website between {day(a, a[:4] != z[:4])} and {day(z)}. For each home we took its cheapest private room. "
          'Shared beds are left out. We never convert one currency into another, so each group stands by itself. '
          'Homes that price in another way, such as by the night, are not in these tables.</p>'
          '<h2>Use these numbers</h2><p>You are welcome to quote them in an article or newsletter. Please link to this page as the source.</p>'
          f'<p>Source: Nomadwise, What coliving costs in {year}, nomadwise.io/coliving/costs</p>'
          f'<h2>Find a home in your budget</h2><p>Every home with its rooms, prices and shortest stay.</p><p><a href="/coliving">See all {len(homes)} homes</a></p>')
    return {'name': 'What coliving costs', 'slug': 'costs', 'page-kind': 'place',
            'h1-label': f'What does coliving cost in {year}?',
            'title-tag': f'What Does Coliving Cost in {year}? Real Prices',
            'meta-description': f'Half of the homes that price in euros start at {eur} a month or less. See real room prices by country and city, '
                                f'from {n} coliving homes.',
            'breadcrumb': '<p><a href="/coliving">Coliving</a> / What it costs</p>',
            'body': b}
