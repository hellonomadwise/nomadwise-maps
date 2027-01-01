#!/usr/bin/env python3
"""One-off, 1 Jan 2027 (Jonathan's yes in chat): 2026 becomes 2027 in the
titles and headings of 415 blog articles. Real dates ("Prices as of July
2026") stay. Remove this file and its call once it has run.

Only ever STAGES changes: nothing here publishes. An article is written
only when the finished text matches a fingerprint checked beforehand, so
an article edited since is left alone. Running it again does nothing.
"""
import base64, hashlib, json, os, re, time, urllib.error, urllib.request

COLLECTION, LOCALE = '663e012035b04bf57f122728', '65fa86d0e0379bf78d524477'
OK = base64.b64decode(
    'AEhOAS8AAW1ZAfGIAoMkAwz2AzGYA0c6A7etBAddBB5pBO1rBZl6Bf4HBgSJBq3fB0qJB/mZCYEICaR0Cb6hCdrOCw4KDN6JDaFp'
    'Do2JDy1ZEOAiEcfQEpxNEwV4EwtdEyIXFIxVFLAnFQuKFQ8GFRoCFV7zFdpPFlumFvQDFvWHF0raF61yF/J1GSQkGWY6G/cHHqr5'
    'HyYuH3XJIPV7IRpXIbFgIb7LIffAIgdsIpXcItmjIxG4I0muJFXKJHnlJURNJsO3Jv3OJyHhJ0brKNBdKmEIKsyPK4TaLCwELC6q'
    'LDWMLqHcLw4GL6/1L9QqMDRMMEX7MO6kMY13MmgWM0XSM25iNAd+NES9NGyVNRz/NYISNcYtNgKuNiAoNnNjNrcfOBxeOQ+YORt4'
    'OYb5OyP1O3kiO+EQPPx4PRQmPYf+PvoLQQDzQSUFQ3eOQ4FkRDx5RLWIRTbIRcB4RhOERhRZRiOnRl5KRzEnR6F9SAJPSIzzSZZS'
    'SjjpSkPOStIKSyxjSzQcTO5wTQIATQQAT0vwT2gsT/TIUORqUf2YUkfaUy9CVWMaV8EgWNnLWU2bWVgcWWV1Wp5CWxo/XAbjXMLI'
    'XaJMXbZTX7koYHJtYOPVYguXYqYNY01fY193Y3lYY5E4ZAmCZVX3ZdCVZkCwZzrJaK9SaLFba3Wua45xa62pbELobILHbNAhbRl0'
    'bvl8cD4qcORQcST0cZBZcZrzck1+cp1EdL1kdelcdenFdkiTdmqkdntkeCpweQy4eROxeXuHeYPoepmieqzsezvWfDdrfjVgfsP+'
    'fw9df0EGf41MgGItgtwMgzRKg/r+hBiKhSDchTCZh7twiFLJig0yityZizgFi/TBi/zzjD6tjS18jeeEjevRjjKZjjU3jubIj5IU'
    'j7Jej+5GkHXqkhWfktTYkt+Tk0qBk42flFMhlIN4lLHXlOwSlRQtlWDLlisclm4/lr12l/CVmBfdmPDCmSNCmbVqmgUWmi3UmtbS'
    'mwGNmynMmyyZnOoMnTtOnW6YnvsjnxQIn5gSoLT4oPCmoaBkoq5uovrFo5ZNo8pupFlPpGvrpMZupPcFpbUKpdwvpnv/ppjGqL60'
    'qMMKqN5ZqgYpqwcaq+5BrFFvrFe9rLKVrhoyrng4rpHdr05Ir3wcr/0IsCs8sLussMCQsox5sp1tst4Wst6DsxgUs1l+s1qqs4hS'
    'tHnvtTzmtX71tnGOt5SmuBWvuLBcuNOduS+eubRwudHnuko9vEZ9vLqtvm8Rvon3vxqev8ukv/LEwkqCwloAwxn+w0yMw54rw6zu'
    'xBRLxCBdxF9CxHcixI17xXLgxb+wxd83xyncx8kix9qQyIKNyIQGygDhyiRsypqdyuRayya6y2hYy6WwzQaQzRAuzRD/zT5JzW10'
    'zZH+zZjvzjHqzr9Zz4Zlz/VH0G9i0OH90dbc0hV70hz60h/x0kpN1G3o1LAc1QqI1Q531gun2Ttu2f5D2tcC3Ar63GrR3JYc3WrE'
    '4KAM4/LP5S815Vf25eiO5o0t6iFE64vy69aB6+WR7B6/7ELi7KnS7WzD7W2B7Yf07aIp7nMp70Jq734k770U8Hbf8RRo8VUp8aN/'
    '8bgE827I87r58+Ed9EmU9FTA9QxH/GJw/KXg/M8u/Nr9/S2k/gyc/r1t//Fo')
OK = {OK[i:i + 3] for i in range(0, len(OK), 3)}
MON = (r'(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sept?|Oct|Nov|Dec|January|February|March|April|June|July|'
       r'August|September|October|November|December)\.?')
META = ['name', 'meta-title-label', 'meta-description-label', 'footer-title']
BODY = ['blog-post', 'tldr', 'main-body', 'faq-section']
HOLD = {'digital-nomad-visa-portugal', 'digital-nomad-visa-spain', 'portugal-d7-visa',
        'bangkok-to-chiang-mai-travel-guide'}
RULES = [
    ('eSIMs? (?:for|in) [^.?!<>]{2,45} in $', None),
    ('(?:global eSIMs?|eSIMs) (?:in|for) $', None),
    ('(?:our )?top picks for $', None),
    ('[Tt]rip $', '^"?\\W'),
    ('rip $', '^(&quot;|"|”)'),
    ('Summary:[^.]{3,110}(?: in | ?\\(| )$', None),
    ('(?:Essential|insurance|Insurance)[^.]{0,70}\\($', '^\\)'),
    ('(?:eSIMs?|VPNs?) for [^.?!]{2,45}[ (]$', '^\\)?'),
    ('VPNs? (?:for|in) [^.?!]{2,45} in $', None),
]
EXTRA = [
    ('best-esims-spain', 'main-body', 'connected across Spain in $'),
    ('best-esims-uk', 'blog-post', '^\\s*In $'),
    ('genki-insurance-review', 'main-body', 'How much does Genki cost in $'),
    ('how-to-get-to-gili-trawangan-from-bali', 'blog-post', '(Planning a trip to Gili Trawangan from Bali in|easiest way to get to Gili Trawangan from Bali in|well known operators in) $'),
    ('how-to-get-to-jakarta-from-bali', 'blog-post', 'Travel Tips for Going from Bali to Jakarta in $'),
    ('best-budget-travel-insurance-digital-nomads', 'blog-post', 'options for $'),
    ('best-digital-nomad-insurance-costa-rica', 'blog-post', 'is essential in $'),
    ('best-digital-nomad-insurance-indonesia', None, 'visa requirements for $'),
    ('best-digital-nomad-insurance-malaysia', 'main-body', 'medical insurance Malaysia $'),
    ('best-digital-nomad-insurance-mexico', 'main-body', '^\\s*The best insurance for digital nomads in Mexico in $'),
    ('best-digital-nomad-insurance-panama', 'blog-post', 'insurance for Panama in $'),
    ('best-digital-nomad-insurance-poland', 'faq-section', 'Does Poland have a digital nomad visa in $'),
    ('best-digital-nomad-insurance-south-korea', 'blog-post', 'insurance South Korea $'),
    ('best-digital-nomad-insurance-sri-lanka', 'blog-post', 'options for Sri Lanka in $'),
]


def wanted(slug, field, v, p):
    """Is the 2026 at position p a title or heading, not a real date?"""
    before, after = v[:p], v[p + 4:]
    if before.rfind('<') > before.rfind('>'):
        return bool(re.search(r'aria-label=["\']FAQ[^"\'>]*$', before[-80:]))
    full = re.sub(r'<(?!/?(?:strong|em|a|b|span)\b)[^>]*>', '|', v[max(0, p - 400):p])
    full = re.sub(r'<[^>]*>', '', full).split('|')[-1]
    if re.search(MON + r'(?:\s|&nbsp;)+(?:\d{1,2}(?:st|nd|rd|th)?,?\s+)?(?:of )?$', full):
        return False
    if re.search(r'\d[./-]$', full) or re.match(r'[-/]\d', re.sub(r'<[^>]*>', '|', after[:100])):
        return False
    pre, post = full[-110:], re.sub(r'<[^>]*>', '|', after[:100])[:60]
    if re.search(r'price per 4 weeks \($', pre):
        return False
    if field in META or any(re.search(a, pre) and (b is None or re.match(b, post)) for a, b in RULES):
        return True
    if field == 'faq-section' and re.search(r'(^|\n)\s*FAQ\b[^.|]{3,80}[ (]$', pre):
        return True
    return any(slug == s and (f is None or f == field) and re.search(r, pre) for s, f, r in EXTRA)


def edits(fd):
    out = {}
    for k in META + BODY:
        v = fd.get(k)
        if not isinstance(v, str):
            continue
        n = v
        for m in re.finditer('2026', v):
            if wanted(fd['slug'], k, v, m.start()):
                n = n[:m.start()] + '2027' + n[m.end():]
        if n != v:
            out[k] = n
    return out


def plan(items):
    """[(id, slug, new fields)] for the articles that match a fingerprint."""
    out = []
    for i in items:
        fd = i['fieldData']
        if i.get('isDraft') or i.get('isArchived') or fd['slug'] in HOLD:
            continue
        if (i.get('lastUpdated') or '') > (i.get('lastPublished') or ''):
            continue  # someone else's changes are waiting: leave it
        new = edits(fd)
        if new and hashlib.sha256((i['id'] + json.dumps(new, sort_keys=True)).encode()).digest()[:3] in OK:
            out.append((i['id'], fd['slug'], new))
    return out


def wf(path, method='GET', body=None):
    for n in range(5):
        try:
            r = urllib.request.Request(
                'https://api.webflow.com/v2/collections/' + COLLECTION + path, method=method,
                data=json.dumps(body).encode() if body is not None else None,
                headers={'Authorization': 'Bearer ' + os.environ['WEBFLOW_API_TOKEN'],
                         'Content-Type': 'application/json', 'accept': 'application/json'})
            t = urllib.request.urlopen(r, timeout=90).read()
            time.sleep(1.1)
            return json.loads(t) if t.strip() else None
        except urllib.error.HTTPError as e:
            if e.code != 429 and e.code < 500 or n == 4:
                raise
            time.sleep(int(e.headers.get('Retry-After') or 20) + 1)


def run():
    items = {}
    for off in range(0, 2000, 100):
        page = wf(f'/items?limit=100&offset={off}&cmsLocaleId={LOCALE}&sortBy=slug&sortOrder=asc')['items']
        items.update((i['id'], i) for i in page)
        if len(page) < 100:
            break
    todo = plan(items.values())
    print('blog year:', len(items), 'articles read,', len(todo), 'to stage')
    for n, (id_, slug, new) in enumerate(todo):
        try:
            wf('/items/' + id_, 'PATCH', {'cmsLocaleId': LOCALE, 'fieldData': new})
            print('staged', slug)
            if n == 0:  # prove it on one article before the rest
                got = wf(f'/items/{id_}?cmsLocaleId={LOCALE}')
                was = items[id_]
                if (got['lastPublished'] != was['lastPublished'] or got['isDraft']
                        or got['fieldData'] != dict(was['fieldData'], **new)):
                    print('STOP: the first article did not read back as expected', slug)
                    return
        except Exception as e:  # noqa: BLE001
            print('failed', slug, e)
