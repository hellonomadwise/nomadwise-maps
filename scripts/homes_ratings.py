"""Google ratings for the coliving homes still in the queue (Jonathan,
27 Dec 2026: yes to one lookup per home, inside the free allowance and
the daily limit). One search per home, ever: what Google said is kept in
coliving_candidates.facts.google_look, and a home that has it is never
asked again. It decides nothing and publishes nothing.

Stops at MAX lookups in all, at 950 searches of this kind in the month
(1,000 are free), at the daily limit, and at the first refusal."""
import datetime, json, os, sys, time, urllib.parse, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import google_meter
google_meter.install('coliving ratings')
MAX, MONTH_STOP, LINE = 130, 950, 'Text Search Enterprise'
U, K = os.environ['SUPABASE_URL'].rstrip('/'), os.environ['SUPABASE_SERVICE_ROLE_KEY']
G = os.environ['GOOGLE_PLACES_KEY']
MASK = ','.join('places.' + f for f in ('id', 'displayName', 'rating', 'userRatingCount', 'businessStatus',
                                        'location', 'formattedAddress', 'websiteUri', 'primaryType'))


def sb(path, method='GET', body=None):
    q = urllib.request.Request(f'{U}/rest/v1/{path}', None if body is None else json.dumps(body).encode(),
        {'apikey': K, 'Authorization': 'Bearer ' + K, 'Content-Type': 'application/json',
         'Prefer': 'return=representation'}, method=method)
    return json.loads(urllib.request.urlopen(q, timeout=60).read() or b'null')


if google_meter._budget['limit'] is None:
    sys.exit('the daily limit could not be read, so Google is not asked')
today = datetime.datetime.now(datetime.timezone.utc).date()
used = sum(r['calls'] for r in sb(f'api_usage?day=gte.{today.replace(day=1)}&sku=eq.{urllib.parse.quote(LINE)}&select=calls'))
had = len(sb('coliving_candidates?facts->google_look=not.is.null&select=id'))
room = min(MAX - had, MONTH_STOP - used)
todo = sb('coliving_candidates?stage=eq.found&facts->google_look=is.null&seen_in=cs.'
          + urllib.parse.quote('{"Market list, 26 Dec 2026"}') + '&order=sort&select=id,name,town,country,facts')
print('RES', 'waiting', len(todo), 'room', room, 'used this month', used)
for c in todo[:max(room, 0)]:
    body = {'textQuery': ', '.join(x for x in (c['name'], c['town'], c['country']) if x), 'pageSize': 3, 'languageCode': 'en'}
    try:
        r = json.loads(urllib.request.urlopen(urllib.request.Request(
            'https://places.googleapis.com/v1/places:searchText', json.dumps(body).encode(),
            {'Content-Type': 'application/json', 'X-Goog-Api-Key': G, 'X-Goog-FieldMask': MASK}), timeout=40).read())
    except Exception as e:  # noqa: BLE001
        sys.exit(f"RES STOP at {c['name']}: {str(e)[:150]}")
    found = [{'id': p.get('id'), 'name': (p.get('displayName') or {}).get('text'), 'rating': p.get('rating'),
              'reviews': p.get('userRatingCount'), 'status': p.get('businessStatus'), 'type': p.get('primaryType'),
              'lat': (p.get('location') or {}).get('latitude'), 'lng': (p.get('location') or {}).get('longitude'),
              'address': p.get('formattedAddress'), 'website': p.get('websiteUri')} for p in r.get('places') or []]
    # An error here ends the run, so a home is never asked twice by mistake.
    sb(f"coliving_candidates?id=eq.{c['id']}", 'PATCH',
       {'facts': {**(c.get('facts') or {}), 'google_look': {'on': str(today), 'found': found}}})
    f = found[0] if found else {}
    print('RES', c['name'], '|', f.get('name'), f.get('rating'), f.get('reviews'))
    time.sleep(0.3)
