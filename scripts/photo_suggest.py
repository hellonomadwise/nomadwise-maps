#!/usr/bin/env python3
"""Photo suggestions for spaces queued for nomadwise.io.

For every queued, not yet approved space that has no suggestions yet:
  1. take the place's Google photo names from the nightly snapshot
     (free; one Details call only when the snapshot has none) and the
     approved community photos nomads uploaded in the app;
  2. resolve each Google photo to its plain image link (the same
     lh3.googleusercontent.com address the founder used to copy by
     hand), paying one Photo media call only for links the venue does
     not already hold; the links are kept on the venue
     (google_photo_urls) so the app shows them for free afterwards;
  3. score every candidate against a written brief of what a listing
     photo should show (the room, seating, the front, people working)
     and should not (food close-ups, a lone drink, menus, selfies),
     plus the founder's own taste learned from earlier picks;
  4. save the candidates on the venue, and when the founder has not
     pasted anything yet, pre-fill the page's photos with the best
     ones (five, up to ten when they are good), flagged as suggested. Approve stays the gate.

`--learn` (nightly) turns the founder's picks and skips into a taste
vector that nudges future scores. Best-effort throughout: any failure
leaves the space exactly as it was and the founder can still paste.

`--learn` also resolves links for a slice of the existing venues each
night (the backlog), so map cards and space pages stop paying too.

`--food` (and the end of every `--learn` run) looks at every venue's
default Google photos, the ones the app shows when no page photos
were chosen, and marks the food and drink close-ups
(venues.food_photos) so the app leaves them out. Same brief and
same food rule as the suggestions above; free, since it reads the
plain links the refresh already made. Each photo is judged once
(venues.photos_checked); the founder's "show this photo again" on a
space page overrides a wrong call.

Cost: at most six Photo media calls per space, once, and none when
the venue's links are already known. Scoring runs locally (CLIP,
open weights); no API.
"""
import datetime
import io
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import google_meter  # noqa: E402
google_meter.install('photo check' if ('--learn' in sys.argv or '--food' in sys.argv) else 'photo suggestions')

SUPABASE_URL = os.environ.get('SUPABASE_URL', '').rstrip('/')
SERVICE_KEY = os.environ.get('SUPABASE_SERVICE_ROLE_KEY', '')
PLACES_KEY = os.environ.get('GOOGLE_PLACES_KEY', '')
LEARN = '--learn' in sys.argv
FOOD_ONLY = '--food' in sys.argv

MAX_GOOGLE = 10       # Google returns at most ten photos per place
SUGGEST = 5           # the target: filled up with weak ones when needed
MOST = 10             # and up to ten when they are good and different
                      # (Jonathan, 24 Dec 2026; migration 439)
MIN_SUGGEST = 3       # the app refuses Approve below three
GOOD = 0.30           # "shows the space" probability to count as good

# The brief. Positive prompts describe what a listing photo is for;
# negative ones what the founder keeps skipping. CLIP compares each
# photo with every sentence; the share of belief landing on the
# positive side is the base score.
POSITIVE = [
    'the interior of a cafe with tables, chairs and seating',
    'the interior of a coworking space with desks and chairs',
    'a bright room where people are working on laptops',
    'the front entrance and facade of a cafe or coworking space',
    'an outdoor terrace or garden seating area of a cafe',
    'a coffee on a table in a cafe with the room visible behind it',
    'a lounge or common area of a coliving space',
    # Food is fine only as an overview of what the place offers, with
    # the counter or room in view.
    'a cafe counter with a wide display of pastries and food, the shop visible',
]
# Food close-ups first: they get the hard rule below as well as the
# ordinary negative weight, because the taste vector alone let a few
# through.
FOOD = [
    'a close-up photo of food on a plate',
    'a plate of food photographed from above, filling the frame',
    'a sandwich, salad, bowl or burger close up',
    'a slice of cake or a pastry on a plate',
    'a close-up photo of a cup of coffee or a drink',
    'a latte with latte art filling the frame',
    'a close-up of pastries or cakes in a display case',
]
# Positive sentences that are about food or drink with the place in
# view: fine for one photo, not for several.
FOOD_LED = [
    'a coffee on a table in a cafe with the room visible behind it',
    'a cafe counter with a wide display of pastries and food, the shop visible',
]
NEGATIVE = FOOD + [
    'a menu or price list',
    'a selfie or a portrait of a person looking at the camera',
    'a logo, sign or text graphic',
    'a blurry or very dark photo',
]
TASTE_WEIGHT = 1.0    # how much the learned taste vector moves scores
PROMPT_VERSION = 4    # bump when the brief changes: scored spaces still
                      # waiting for approval are rescored under the new one
                      # (3: no near-identical photos chosen together;
                      # 4: one food or drink photo at most)
SAME = 0.95           # embeddings this close are the same photo or nearly
                      # (a crop, a resize, the same shot twice): never two
                      # of them on one page (migration 369 checks it too)
SIMILAR = 0.92        # this close is usually two views of one corner:
                      # avoided while there are other good photos
LIVE_PER_RUN = 3      # live pages short of photos looked at per run
                      # (migration 404 stops after 100 in all)
FOOD_MAX = 1          # food or drink photos among the five picked
                      # (Jonathan, 13 Dec 2026: "there should be less
                      # photos of food/drink. probably limited to only 1")
FOOD_SOME = 0.12      # this much belief on the food and drink sentences
                      # makes a photo count towards FOOD_MAX, even when
                      # it is not a hard close-up (an iced coffee, a
                      # frappe with the table behind it)
FOOD_HARD = 0.30      # this much belief that it is a food close-up and
                      # the photo is never "good", whatever the taste
                      # bonus says; it sinks to the bottom of the list

report = {'started': datetime.datetime.now(datetime.timezone.utc).isoformat(),
          'spaces': 0, 'suggested': 0, 'errors': []}


def finish(code=0):
    report['finished'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    os.makedirs('ci-debug', exist_ok=True)
    name = 'food_photos_report' if FOOD_ONLY else 'photo_suggest_report'
    with open(f'ci-debug/{name}.json', 'w') as fh:
        json.dump(report, fh, indent=2)
    print(json.dumps(report, indent=2))
    sys.exit(code)


if not (SUPABASE_URL and SERVICE_KEY):
    report['errors'].append('missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY')
    finish(0)


# ---------------------------------------------------------------- http
def _call(url, headers, method='GET', body=None, raw=False, retries=3):
    data = json.dumps(body).encode() if body is not None else None
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(urllib.request.Request(
                    url, data=data, method=method, headers=headers),
                    timeout=60) as r:
                blob = r.read()
                if raw:
                    return blob
                txt = blob.decode()
                return json.loads(txt) if txt else None
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < retries - 1:
                time.sleep(int(e.headers.get('Retry-After', '10')) + 1)
                continue
            raise


def sb(path, method='GET', body=None, prefer=None):
    headers = {'apikey': SERVICE_KEY,
               'Authorization': f'Bearer {SERVICE_KEY}',
               'Content-Type': 'application/json'}
    if prefer:
        headers['Prefer'] = prefer
    return _call(f'{SUPABASE_URL}/rest/v1/{path}', headers, method, body)


def google(path, params=None, mask=None):
    url = 'https://places.googleapis.com/v1/' + path
    if params:
        url += '?' + urllib.parse.urlencode(params)
    headers = {'X-Goog-Api-Key': PLACES_KEY}
    if mask:
        headers['X-Goog-FieldMask'] = mask
    return _call(url, headers)


def fetch_bytes(url):
    return _call(url, {'User-Agent': 'nomadmaps-photos'}, raw=True)


def thumb_of(uri):
    """A smaller copy of an lh3 link for scoring and thumbnails: the
    size lives in the =s... suffix, which the CDN honours for free."""
    if 'googleusercontent.com' in uri and '=' in uri.rsplit('/', 1)[-1]:
        base = uri.rsplit('=', 1)[0]
        return base + '=s512'
    return uri


# --------------------------------------------------------------- model
_model = None


def ensure_model():
    """CLIP ViT-B/32, installed on first use (cached between runs by
    the workflow). Returns (encode_images, encode_texts) or None."""
    global _model
    if _model is not None:
        return _model
    try:
        import torch  # noqa: F401
        import open_clip  # noqa: F401
    except ImportError:
        try:
            # torch and torchvision must come from the same (CPU) index
            # in one go, or pip pairs a CPU torch with a GPU torchvision
            # and the model fails with "operator torchvision::nms".
            subprocess.run(
                [sys.executable, '-m', 'pip', 'install', '--quiet',
                 'torch', 'torchvision', '--index-url',
                 'https://download.pytorch.org/whl/cpu'],
                check=True, timeout=900)
            subprocess.run(
                [sys.executable, '-m', 'pip', 'install', '--quiet',
                 'open_clip_torch', 'pillow'],
                check=True, timeout=900)
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f'model install failed: {e}')
            return None
        # Packages installed a moment ago land in the user site folder,
        # which was not on the path when this process started.
        import importlib
        import site
        for d in (site.getusersitepackages(), *site.getsitepackages()):
            if d and os.path.isdir(d) and d not in sys.path:
                sys.path.append(d)
        importlib.invalidate_caches()
    try:
        import torch
        import open_clip
        from PIL import Image
        model, _, preprocess = open_clip.create_model_and_transforms(
            'ViT-B-32-quickgelu', pretrained='openai')
        tokenizer = open_clip.get_tokenizer('ViT-B-32-quickgelu')
        model.eval()

        def encode_images(blobs):
            ims = []
            for b in blobs:
                ims.append(preprocess(Image.open(io.BytesIO(b)).convert('RGB')))
            with torch.no_grad():
                x = model.encode_image(torch.stack(ims))
                x = x / x.norm(dim=-1, keepdim=True)
            return x.tolist()

        def encode_texts(texts):
            with torch.no_grad():
                t = model.encode_text(tokenizer(texts))
                t = t / t.norm(dim=-1, keepdim=True)
            return t.tolist()

        _model = (encode_images, encode_texts)
        return _model
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'model load failed: {e}')
        return None


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def softmax(xs):
    import math
    m = max(xs)
    es = [math.exp(x - m) for x in xs]
    s = sum(es)
    return [e / s for e in es]


def score(img, prompts, taste):
    """Base score = belief that the photo is one of the positive kinds;
    label = the single best-matching sentence, for the app to show."""
    sims = [dot(img, p) * 100 for p in prompts]
    probs = softmax(sims)
    n_pos = len(POSITIVE)
    base = sum(probs[:n_pos])
    best = max(range(len(prompts)), key=lambda i: probs[i])
    label = (POSITIVE + NEGATIVE)[best]
    bonus = TASTE_WEIGHT * dot(img, taste) if taste else 0.0
    food = sum(probs[n_pos:n_pos + len(FOOD)])
    if food >= FOOD_HARD:
        # A food close-up, however well the taste vector likes it.
        return base, base + bonus - 1.0, (POSITIVE + NEGATIVE)[
            n_pos + max(range(len(FOOD)), key=lambda i: probs[n_pos + i])], False
    return base, base + bonus, label, best < n_pos


def taste_vector():
    try:
        rows = sb("sync_settings?key=eq.photo_taste&select=value")
        if rows and rows[0].get('value'):
            return rows[0]['value'].get('vector')
    except Exception:  # noqa: BLE001
        pass
    return None


# --------------------------------------------------------------- learn
def learn():
    """Founder's picks and skips -> a direction in embedding space.
    Stored under sync_settings.photo_taste; used as a score bonus."""
    try:
        picks = sb('photo_picks?select=uri,picked&limit=5000')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'picks read: {e}')
        return
    if not picks:
        report['taste'] = 'no picks yet'
        return
    uris = sorted({p['uri'] for p in picks})
    embs = {}
    for i in range(0, len(uris), 100):
        chunk = uris[i:i + 100]
        q = ','.join('"' + u.replace('"', '') + '"' for u in chunk)
        try:
            for r in sb(f'photo_embeddings?uri=in.({q})&select=uri,embedding') or []:
                embs[r['uri']] = r['embedding']
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f'embeddings read: {e}')
            return
    picked = [embs[p['uri']] for p in picks if p['picked'] and p['uri'] in embs]
    skipped = [embs[p['uri']] for p in picks if not p['picked'] and p['uri'] in embs]
    if len(picked) < 10 or len(skipped) < 10:
        report['taste'] = f'not enough yet ({len(picked)} picked, {len(skipped)} skipped)'
        return
    dim = len(picked[0])
    mp = [sum(e[i] for e in picked) / len(picked) for i in range(dim)]
    ms = [sum(e[i] for e in skipped) / len(skipped) for i in range(dim)]
    v = [a - b for a, b in zip(mp, ms)]
    norm = sum(x * x for x in v) ** 0.5 or 1.0
    v = [round(x / norm, 5) for x in v]
    sb('sync_settings?on_conflict=key', method='POST',
       body=[{'key': 'photo_taste',
              'value': {'vector': v, 'picked': len(picked), 'skipped': len(skipped)},
              'updated_at': datetime.datetime.now(datetime.timezone.utc).isoformat()}],
       prefer='resolution=merge-duplicates,return=minimal')
    report['taste'] = f'updated from {len(picked)} picked, {len(skipped)} skipped'


# ------------------------------------------------------------- suggest
def resolve_names(v, names):
    """Photo names -> plain links, using what the venue already holds
    and paying (one media call) only for the rest. Saves new links on
    the venue so nothing is paid for twice."""
    known = dict(v.get('google_photo_urls') or {})
    fresh = {}
    for name in names:
        if name in known:
            continue
        try:
            m = google(f'{name}/media',
                       {'maxWidthPx': 1600, 'maxHeightPx': 1600,
                        'skipHttpRedirect': 'true'}) or {}
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"{v.get('name')}: media {e}")
            continue
        uri = m.get('photoUri')
        if uri:
            fresh[name] = uri
        time.sleep(0.2)
    if fresh:
        known.update(fresh)
        try:
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'google_photo_urls': known}, prefer='return=minimal')
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"{v.get('name')}: links save {e}")
        report['photos_resolved'] = report.get('photos_resolved', 0) + len(fresh)
    return [known[n] for n in names if n in known]


def candidates_for(v, wide=False):
    """Google photos (plain links) then community photos. The names
    come from the nightly snapshot (six, free); with wide=True the
    place's full list (up to ten) is fetched with one Details call.
    Each: {uri, thumb, source}."""
    out = []
    snap = v.get('photos') or ((v.get('g_details') or {}).get('photos') or [])
    names = [p.get('name') for p in snap if p.get('name')]
    pid = v.get('google_place_id')
    if (wide or not names) and pid and PLACES_KEY:
        try:
            d = google(f'places/{pid}', mask='photos') or {}
            full = [p.get('name') for p in (d.get('photos') or [])[:MAX_GOOGLE]
                    if p.get('name')]
            if full:
                names = full
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"{v.get('name')}: details {e}")
    if names and PLACES_KEY:
        for uri in resolve_names(v, names[:MAX_GOOGLE]):
            out.append({'uri': uri, 'thumb': thumb_of(uri), 'source': 'google'})
    try:
        rows = sb(f"venue_photos?venue_id=eq.{v['id']}"
                  '&select=photo_path&order=verified_at.asc&limit=10') or []
        for r in rows:
            if r.get('photo_path'):
                uri = (f'{SUPABASE_URL}/storage/v1/object/public/'
                       f"submission-photos/{r['photo_path']}")
                out.append({'uri': uri, 'thumb': uri, 'source': 'community'})
    except Exception:  # noqa: BLE001
        pass
    seen, uniq = set(), []
    for c in out:
        if c['uri'] not in seen:
            seen.add(c['uri'])
            uniq.append(c)
    return uniq


def score_all(v, cands, model, prompts, taste):
    """Score candidates; returns the scored list (empty without a
    model). Embeddings are kept for learning."""
    scored = []
    blobs, keep = [], []
    for c in cands:
        try:
            blobs.append(fetch_bytes(c['thumb']))
            keep.append(c)
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"{v.get('name')}: fetch {e}")
    try:
        embs = model[0](blobs) if blobs else []
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f"{v.get('name')}: encode {e}")
        embs = []
    rows = []
    for c, e in zip(keep, embs):
        base, total, label, good = score(e, prompts, taste)
        probs = softmax([dot(e, p) * 100 for p in prompts])
        n_pos = len(POSITIVE)
        food = sum(probs[n_pos:n_pos + len(FOOD)])
        scored.append(dict(c, score=round(total, 3), base=round(base, 3),
                           label=label, good=good, pv=PROMPT_VERSION,
                           food=round(food, 3),
                           foodish=bool(food >= FOOD_SOME or label in FOOD
                                        or label in FOOD_LED),
                           _e=e))
        rows.append({'uri': c['uri'], 'venue_id': v['id'],
                     'embedding': [round(x, 4) for x in e],
                     'label': label, 'base': round(base, 3)})
    if rows:
        try:
            sb('photo_embeddings?on_conflict=uri', method='POST', body=rows,
               prefer='resolution=merge-duplicates,return=minimal')
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f'embeddings write: {e}')
    return scored


def pick_best(scored, most=SUGGEST):
    """The scored candidates best first, and the ones picked from them:
    good and different first (up to `most`), then good ones that are only similar,
    then the best of the weak ones (flagged). Marks each candidate
    suggested or not and drops the embeddings. Used for queued spaces
    and live pages alike."""
    ranked = sorted(scored, key=lambda c: -c['score'])

    def close(c, picked, limit):
        # Too like a photo already picked (Jonathan, 28 Nov 2026: no
        # duplicates within the selected five).
        e = c.get('_e')
        return e is not None and any(
            x.get('_e') is not None and dot(e, x['_e']) >= limit
            for x in picked)

    chosen = []

    def food_full(c):
        # At most FOOD_MAX food or drink photos among the five; the
        # rest show the place. Fewer than five is better than a second
        # drink (Jonathan, 13 Dec 2026).
        return c.get('foodish') and sum(
            1 for x in chosen if x.get('foodish')) >= FOOD_MAX

    # Good and different first; then good ones that are only similar
    # (two views of a room); never the same photo twice.
    # Past five only good ones that are clearly different.
    for limit, full in ((SIMILAR, most), (SAME, SUGGEST)):
        for c in ranked:
            if len(chosen) >= full:
                break
            if (c.get('good') and c not in chosen and not food_full(c)
                    and not close(c, chosen, limit)):
                chosen.append(c)
    # Five is the target; the rest are filled with the best of the
    # weak ones, flagged so the card says "check them".
    for c in ranked:
        if len(chosen) >= SUGGEST:
            break
        if c not in chosen and not food_full(c) and not close(c, chosen, SAME):
            c['weak'] = True
            chosen.append(c)
    # Each candidate that repeats a better one is marked, so the
    # card can say so if it is picked by hand.
    for i, c in enumerate(ranked):
        for x in ranked[:i]:
            if (c.get('_e') is not None and x.get('_e') is not None
                    and dot(c['_e'], x['_e']) >= SAME):
                c['same_as'] = x['uri']
                break
    for c in ranked:
        c.pop('_e', None)
    chosen_uris = {c['uri'] for c in chosen}
    for c in ranked:
        c['suggested'] = c['uri'] in chosen_uris
    return ranked, chosen


def live_suggest(live, model, prompts, taste, now):
    """Live pages short of photos (migration 404): the same search and
    scoring as a queued space, kept on the venue for the founder to
    look at in Pages short of photos. Nothing goes on the page until
    "Use these 5" is pressed there."""
    done = 0
    for v in live:
        errs_before = len(report['errors'])
        cands = candidates_for(v)
        if not cands and len(report['errors']) > errs_before:
            continue        # Google failed: tried again next run
        scored = score_all(v, cands, model, prompts, taste) if cands else []
        if scored and sum(1 for c in scored if c.get('good')) < SUGGEST:
            more = [c for c in candidates_for(v, wide=True)
                    if c['uri'] not in {x['uri'] for x in scored}]
            if more:
                scored.extend(score_all(v, more, model, prompts, taste))
        ranked, chosen = pick_best(scored) if scored else ([], [])
        for i, c in enumerate(chosen):
            c['pick'] = i
        try:
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'live_photo_suggestions': ranked,
                     'live_photo_suggested_at': now},
               prefer='return=minimal')
            done += 1
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"{v.get('name')}: live save {e}")
    report['live_pages'] = done


def suggest():
    cols = ('&select=id,name,google_place_id,website_photos,website_photos_auto,'
            'google_photo_urls,photos:g_details->photos,'
            'website_photo_candidates')
    try:
        todo = sb('venues?website_status=eq.queued&website_approved_at=is.null'
                  '&website_photo_candidates=is.null' + cols +
                  '&order=created_at.asc&limit=20') or []
        # Spaces that only got Google's order because the model was not
        # available at the time: score them properly now.
        # Also spaces scored under an older brief (the food rule, say):
        # rescored so the shortlist reflects the current rules.
        redo = sb('venues?website_status=eq.queued&website_approved_at=is.null'
                  '&website_photo_candidates->0->>uri=not.is.null'
                  '&or=(website_photo_candidates->0->>base.is.null,'
                  'website_photo_candidates->0->>pv.is.null,'
                  f'website_photo_candidates->0->>pv.neq.{PROMPT_VERSION})'
                  + cols + '&order=created_at.asc&limit=20') or []
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'venues read: {e}')
        return
    for v in redo:
        v['_rescore'] = True
    todo = todo + redo
    report['spaces'] = len(todo)
    report['rescored'] = len(redo)
    # Live pages short of photos (migration 404): a few per run.
    try:
        live = sb('rpc/live_photo_todo', method='POST',
                  body={'p_limit': LIVE_PER_RUN}) or []
    except Exception as e:  # noqa: BLE001
        # A warning, not an error: the first run after the upload can
        # land before the build has applied migration 404.
        report['live_read'] = str(e)[:160]
        live = []
    if not todo and not live:
        return
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    model = ensure_model()
    prompts = model[1](POSITIVE + NEGATIVE) if model else None
    taste = taste_vector() if model else None
    if live and model:
        live_suggest(live, model, prompts, taste, now)

    for v in todo:
        errs_before = len(report['errors'])
        cands = candidates_for(v)
        if v.get('_rescore'):
            # Rescoring keeps every photo found before (some came from
            # the wider list, which is not asked for again).
            have = {c['uri'] for c in cands}
            for c in (v.get('website_photo_candidates') or []):
                if isinstance(c, dict) and c.get('uri') and c['uri'] not in have:
                    cands.append({'uri': c['uri'],
                                  'thumb': c.get('thumb') or thumb_of(c['uri']),
                                  'source': c.get('source') or 'google'})
                    have.add(c['uri'])
        if not cands and len(report['errors']) > errs_before:
            # Google failed for this place (8 Dec 2026: a whole batch of
            # Crete cafes came back with none, though Google has photos
            # of them). Not recorded as "none found": the next run tries
            # again, so a passing error does not leave the card empty.
            continue
        if not cands:
            # Nothing to offer; remember we looked so it is not retried
            # every ten minutes. "Find photos" on the card clears it.
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'website_photo_candidates': [],
                     'website_photo_candidates_at': now},
               prefer='return=minimal')
            continue

        scored = score_all(v, cands, model, prompts, taste) if model else []
        good_n = sum(1 for c in scored if c.get('good'))
        if model and scored and good_n < SUGGEST and not v.get('_rescore'):
            # Not five usable ones among the snapshot's six: widen to the
            # place's full list (one Details call, a few more links).
            more = [c for c in candidates_for(v, wide=True)
                    if c['uri'] not in {x['uri'] for x in scored}]
            if more:
                scored.extend(score_all(v, more, model, prompts, taste))
                report['widened'] = report.get('widened', 0) + 1
        if not scored and v.get('_rescore'):
            continue        # still no model; leave the fallback as is
        if not scored:
            # No scoring available: Google's own order is a fair guess
            # (the first photos are usually the owner's or the most
            # viewed), community photos after.
            for i, c in enumerate(cands):
                scored.append(dict(c, score=round(1.0 - i * 0.05, 3),
                                   base=None, label=None, good=True))

        ranked, chosen = pick_best(scored, MOST)

        pasted = [u for u in (v.get('website_photos') or [])
                  if str(u).startswith('http')]
        patch = {'website_photo_candidates': ranked,
                 'website_photo_candidates_at': now}
        # Untouched suggestions are replaced by the scored ones; photos
        # the founder chose or pasted are never overwritten.
        if (not pasted or v.get('website_photos_auto')) and chosen:
            # Pre-fill the page's photos; the founder sees them on the
            # card, flagged as suggested, and Approve confirms them.
            patch['website_photos'] = [c['uri'] for c in chosen]
            patch['website_photos_auto'] = True
            report['suggested'] += 1
        try:
            sb(f"venues?id=eq.{v['id']}", method='PATCH', body=patch,
               prefer='return=minimal')
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f"{v.get('name')}: save {e}")


# Existing venues get free photo links a slice a night. Off (0) while
# the app has no real traffic: photo views cost nothing at that scale
# and the free photo calls are better spent on the website pipeline.
# 150 a night clears the backlog in about five nights for about $20;
# 30 a night stays inside the free allowance and takes a few months.
RESOLVE_PER_NIGHT = 0


def resolve_backlog():
    """Give every venue on the map free photo links, a slice a night.
    Venues whose snapshot has photos but whose links are missing."""
    if not PLACES_KEY or RESOLVE_PER_NIGHT <= 0:
        report['backlog_venues'] = 'off'
        return
    try:
        rows = sb('venues?google_photo_urls=is.null&g_details=not.is.null'
                  '&select=id,name,google_photo_urls,photos:g_details->photos'
                  f'&order=created_at.desc&limit={RESOLVE_PER_NIGHT}') or []
    except Exception as e:  # noqa: BLE001
        report['errors'].append(f'backlog read: {e}')
        return
    done = 0
    for v in rows:
        names = [p.get('name') for p in (v.get('photos') or []) if p.get('name')]
        if not names:
            # Nothing to resolve; mark so it is not re-read every night.
            sb(f"venues?id=eq.{v['id']}", method='PATCH',
               body={'google_photo_urls': {}}, prefer='return=minimal')
            continue
        resolve_names(v, names[:6])
        done += 1
    report['backlog_venues'] = done


# ---------------------------------------------------------------- food
FOOD_VENUES_PER_RUN = 500   # about 3,000 photos, ten minutes or so;
                            # the backlog clears over a few nights,
                            # then only newly refreshed photos are new


def is_food(img, prompts):
    """The same food rule the suggestions use: this much of CLIP's
    belief on the food and drink close-up sentences."""
    probs = softmax([dot(img, p) * 100 for p in prompts])
    n_pos = len(POSITIVE)
    return sum(probs[n_pos:n_pos + len(FOOD)]) >= FOOD_HARD


def food_pass():
    """Mark the food photos among each venue's default Google photos.
    Works from the plain links the nightly refresh keeps, so it costs
    no Google calls. Names Google no longer lists are dropped from
    both lists, which keeps them small."""
    try:
        sb('venues?select=id,food_photos,photos_checked&limit=1')
    except Exception as e:  # noqa: BLE001
        report['errors'].append(
            f'food_photos not installed yet (migration 87): {e}')
        return
    todo, offset = [], 0
    while True:
        try:
            rows = sb('venues?select=id,name,google_photo_urls,food_photos,'
                      'photos_checked&google_photo_urls=not.is.null'
                      f'&order=id&limit=1000&offset={offset}') or []
        except Exception as e:  # noqa: BLE001
            report['errors'].append(f'venues read: {e}')
            return
        for v in rows:
            links = v.get('google_photo_urls') or {}
            checked = set(v.get('photos_checked') or [])
            new = [n for n in links if n not in checked]
            if new:
                v['_new'] = new
                todo.append(v)
        if len(rows) < 1000:
            break
        offset += 1000
    report['food_backlog'] = len(todo)
    todo = todo[:FOOD_VENUES_PER_RUN]
    if not todo:
        return
    model = ensure_model()
    if not model:
        return
    prompts = model[1](POSITIVE + NEGATIVE)
    from concurrent.futures import ThreadPoolExecutor

    def grab(uri):
        try:
            return fetch_bytes(thumb_of(uri))
        except Exception:  # noqa: BLE001
            return None

    looked, found, venues_done = 0, 0, 0
    with ThreadPoolExecutor(max_workers=8) as pool:
        for v in todo:
            links = v.get('google_photo_urls') or {}
            names = v['_new']
            blobs = list(pool.map(grab, [links[n] for n in names]))
            pairs = [(n, b) for n, b in zip(names, blobs) if b]
            try:
                embs = model[0]([b for _, b in pairs]) if pairs else []
            except Exception as e:  # noqa: BLE001
                report['errors'].append(f"{v.get('name')}: encode {e}")
                continue
            food_now = [n for (n, _), e in zip(pairs, embs)
                        if is_food(e, prompts)]
            live = set(links)
            food = [n for n in (v.get('food_photos') or []) if n in live]
            food += [n for n in food_now if n not in food]
            # A photo that could not be downloaded is tried again next run.
            done = [n for n in (v.get('photos_checked') or []) if n in live]
            done += [n for n, _ in pairs if n not in done]
            try:
                sb(f"venues?id=eq.{v['id']}", method='PATCH',
                   body={'food_photos': food, 'photos_checked': done},
                   prefer='return=minimal')
            except Exception as e:  # noqa: BLE001
                report['errors'].append(f"{v.get('name')}: food save {e}")
                continue
            looked += len(pairs)
            found += len(food_now)
            venues_done += 1
    report['food_venues'] = venues_done
    report['food_photos_looked_at'] = looked
    report['food_photos_found'] = found


if FOOD_ONLY:
    food_pass()
    finish(0)
if LEARN:
    learn()
    resolve_backlog()
suggest()
if LEARN:
    # Nightly: judge the Google photos refreshed since last night.
    food_pass()
finish(0)
