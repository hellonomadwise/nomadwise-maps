"""Adds checked coliving homes from homes/<FILE>.json to the database, one by
one, through coliving_home_add. They are not published: that still needs an
approval on each home. FILE is the file name without .json."""
import json, os, re, sys, urllib.error, urllib.request
f = os.environ['FILE']
if not re.fullmatch(r'[a-z0-9-]+', f): sys.exit('bad file name')
U, K = os.environ['SUPABASE_URL'].rstrip('/'), os.environ['SUPABASE_SERVICE_ROLE_KEY']
bad = 0
for h in json.load(open(f'homes/{f}.json')):
    q = urllib.request.Request(U + '/rest/v1/rpc/coliving_home_add', json.dumps({'p': h}).encode(),
        {'apikey': K, 'Authorization': 'Bearer ' + K, 'Content-Type': 'application/json'})
    try: print('RES', h['name'], urllib.request.urlopen(q, timeout=60).read().decode()[:200])
    except urllib.error.HTTPError as e: bad = 1; print('RES FAILED', h['name'], e.read().decode()[:300])
sys.exit(bad)
