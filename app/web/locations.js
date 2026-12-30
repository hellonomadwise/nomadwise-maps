/* The new location page on nomadwise.io (/locations/<slug>): design
 * "D, directory with map", picked by Jonathan on 1 Dec 2026
 * (listings/2026-12-01-location-pages-option-d-directory-with-map.md).
 *
 * crumb.js decides who gets it (the NWL_LIVE switch there). Live:
 * every visitor, unless that browser opened ...?preview=0 (kept until
 * ...?preview=1). Not live: only pages opened with ?preview=1
 * (remembered for that browser tab). Anyone else gets the page
 * exactly as it was, and this file is never even fetched.
 *
 * What it does: reads the Webflow cards already in the page (each one
 * holds its photo, rating, WiFi speed, cafe or coworking, and every
 * filter field), hides the old chips, sort, list and banner column,
 * and draws in their place:
 *   - the same filter chips, Sort and Search
 *   - a grid of photo cards with rating, WiFi, a price line and two
 *     feature tags, the whole card a link to the space
 *   - a map of our own (Leaflet + OpenStreetMap, no Google) in three
 *     sizes on a computer: normal, expanded, hidden; remembered
 *   - on a phone, two cards across and a red Map button that opens a
 *     full-screen map with the chips and cards to swipe
 * The old page stays in the HTML underneath. If anything here fails,
 * off() puts the page back as it was.
 *
 * Positions, prices and the spaces outside this area come from
 * /data/spaces.json, written by the build (scripts/export_map.py,
 * migration 377). Without that file the cards still draw, with no
 * prices and no map.
 */
(function () {
  'use strict';
  if (window.__nwLoc) return;
  // Region pages (/region/<slug>) get the same design (Jonathan, 7 Dec
  // 2026: "i would like it to be consistent with location pages"), with
  // a row of area chips on top and every space of the region in one list.
  // They have their own switch in crumb.js (NWR_LIVE) and their own
  // preview keys, so the location pages are not touched by it.
  var pm = /^\/(locations|region|country)\/([a-z0-9-]+)\/?$/i.exec(location.pathname || '');
  if (!pm) return;
  var REGION = pm[1].toLowerCase() === 'region';
  // Country pages (Jonathan, 7 Dec 2026: "upgrade the /country/ pages per
  // how the region pages are"): every space of the country from the
  // spaces file, with a chip per region in place of the area chips.
  var COUNTRY = pm[1].toLowerCase() === 'country';
  var GROUP = REGION || COUNTRY;
  var KP = REGION ? 'nwr' : COUNTRY ? 'nwc' : 'nwl';
  var LIVE = (REGION ? window.__nwrLive : COUNTRY ? window.__nwcLive : window.__nwlLive) === true;
  var ON = false;
  try {
    var pv = /[?&]preview=([01])(&|$)/.exec(location.search || '');
    if (pv) {
      if (pv[1] === '1') { sessionStorage.setItem(KP + '_preview', '1'); localStorage.removeItem(KP + '_off'); }
      else { sessionStorage.removeItem(KP + '_preview'); localStorage.setItem(KP + '_off', '1'); }
    }
    ON = LIVE ? localStorage.getItem(KP + '_off') !== '1' : sessionStorage.getItem(KP + '_preview') === '1';
  } catch (e) { ON = LIVE || /[?&]preview=1(&|$)/.test(location.search || ''); }
  // The head script on the Locations template holds the page unseen so
  // the old layout never flashes. show() lets it be seen: once the new
  // page is drawn, or at once when it is not going to be.
  function show() {
    try { clearTimeout(window.__nwlPre); document.documentElement.classList.remove('nwl-pre'); } catch (e) {}
  }
  // An area page that was made twice: visitors go on to the right one.
  // Spinningfields is in Manchester (Jonathan, 25 Dec 2026). To be taken
  // over by a redirect in Webflow at some later publish.
  var MOVED = { 'england-london-spinningfields': 'england-manchester-spinningfields' };
  if (/^\/locations\//i.test(location.pathname) && MOVED[pm[2].toLowerCase()]) {
    location.replace('/locations/' + MOVED[pm[2].toLowerCase()]);
    return;
  }
  if (!ON) { show(); return; }
  window.__nwLoc = true;
  // An area with no spaces near it keeps the old layout: it gets the
  // site's one width too (Jonathan, 25 Dec 2026).
  try {
    var wst = document.createElement('style');
    wst.textContent = '@media (min-width:992px){.hero_container,.filters_container,.container-16,.container-14,.container-12{max-width:1152px!important;width:calc(100% - 48px)!important}}';
    (document.head || document.documentElement).appendChild(wst);
  } catch (e) {}

  var LOC = pm[2].toLowerCase();
  var BASE = 'https://nomadmaps.io/';
  try {
    var cs = document.currentScript;
    if (cs && cs.src && /locations\.js/.test(cs.src)) BASE = cs.src.replace(/locations\.js.*$/, '');
  } catch (e) {}
  // The database's public address and key, written in by the build
  // (scripts/export_map.py): where an area with no space yet is, and
  // the searches typed on the page (migration 417).
  var SB = '__NW_SUPABASE_URL__', SBK = '__NW_SUPABASE_KEY__';
  var HAS_SB = SB.indexOf('__') !== 0 && SBK.indexOf('__') !== 0;
  function rpc(fn, body) {
    if (!HAS_SB) return Promise.resolve(null);
    return fetch(SB + '/rest/v1/rpc/' + fn, {
      method: 'POST',
      headers: { apikey: SBK, Authorization: 'Bearer ' + SBK, 'Content-Type': 'application/json' },
      body: JSON.stringify(body || {})
    }).then(function (r) { return r.ok ? r.text() : ''; })
      .then(function (x) { return x ? JSON.parse(x) : null; })
      .catch(function () { return null; });
  }
  var LEAFLET = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet';
  // The map background. One line to change when a quieter style is chosen.
  // {r} asks for CARTO's sharp @2x tiles on high-resolution screens
  // (Jonathan, 9 Dec 2026: the map "looks blurry"); one request per tile
  // either way, so the free allowance is used the same.
  // CARTO's "Voyager" colour map (blue sea, green parks, yellow main
  // roads), with Nomadwise's own free key (Jonathan, 8 Dec 2026: the pale
  // Positron map was "too black and white"; he picked Voyager). The key works only on nomadwise.io, www.nomadwise.io and
  // nomadwise.webflow.io (set in CARTO), and is free for commercial use up
  // to 1 million tiles a month. CARTO and OpenStreetMap must stay credited
  // on the map. OpenStreetMap's own tiles are not meant for commercial sites.
  var TILES = 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png?key=cb1_5mz6_1_1ce0423d3ecf8ac7ee9553e2';
  var TILES_BY = '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a> contributors, &copy; <a href="https://carto.com/attributions" target="_blank" rel="noopener">CARTO</a>';

  // ---------------------------------------------------------------- helpers
  function esc(t) {
    return String(t == null ? '' : t).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function clean(t) { return (t || '').replace(/\s+/g, ' ').trim(); }
  function track(ev, props) {
    try {
      if (window.posthog && window.posthog.capture) {
        props = props || {}; props.location = LOC; props.preview = true; props.live = LIVE;
        // Region pages send the same events under region_ names.
        if (REGION) { ev = ev.replace(/^location_/, 'region_'); props.region = LOC; }
        if (COUNTRY) { ev = ev.replace(/^location_/, 'country_'); props.country = LOC; }
        window.posthog.capture(ev, props);
      }
    } catch (e) {}
  }
  function ico(d, cls, fill) {
    return '<svg class="nwl-i' + (cls ? ' ' + cls : '') + '" viewBox="0 0 24 24" fill="' + (fill ? 'currentColor' : 'none') +
      '" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="' + d + '"/></svg>';
  }
  var I = {
    down: 'M6 9l6 6l6-6',
    star: 'M12 17.75l-6.172 3.245l1.179-6.873l-5-4.867l6.9-1l3.086-6.253l3.086 6.253l6.9 1l-5 4.867l1.179 6.873z',
    wifi: 'M12 18l.01 0M9.172 15.172a4 4 0 0 1 5.656 0M6.343 12.343a8 8 0 0 1 11.314 0M3.515 9.515c4.686-4.687 12.284-4.687 17 0',
    check: 'M5 12l5 5l10-10',
    cup: 'M4 9h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5zM17 10h1.5a2.5 2.5 0 0 1 0 5H17M8 3v2M12 3v2',
    map: 'M3 7l6-3l6 3l6-3v13l-6 3l-6-3l-6 3v-13M9 4v13M15 7v13',
    x: 'M18 6l-12 12M6 6l12 12',
    grow: 'M16 4l4 0l0 4M14 10l6-6M8 20l-4 0l0-4M4 20l6-6',
    shrink: 'M5 9l4 0l0-4M3 3l6 6M19 15l-4 0l0 4M21 21l-6-6',
    search: 'M10 10m-7 0a7 7 0 1 0 14 0a7 7 0 1 0-14 0M21 21l-6-6',
    clock: 'M12 12m-9 0a9 9 0 1 0 18 0a9 9 0 1 0-18 0M12 7v5l3 3',
    snow: 'M12 3v18M4.2 7.5l15.6 9M4.2 16.5l15.6-9',
    quiet: 'M15 8a5 5 0 0 1 0 8M6 15h-2a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1h2l3.5-4.5a.8.8 0 0 1 1.5.5v14a.8.8 0 0 1-1.5.5l-3.5-4.5',
    phone: 'M5 4h4l2 5l-2.5 1.5a11 11 0 0 0 5 5l1.5-2.5l5 2v4a2 2 0 0 1-2 2a16 16 0 0 1-15-15a2 2 0 0 1 2-2',
    plug: 'M9.785 6l8.215 8.215l-2.054 2.054a5.81 5.81 0 1 1-8.215-8.215l2.054-2.054zM4 20l3.5-3.5M15 4l-3.5 3.5M20 9l-3.5 3.5',
    screen: 'M3 5a1 1 0 0 1 1-1h16a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-16a1 1 0 0 1-1-1zM7 20h10M9 16v4M15 16v4',
    chair: 'M5 11a2 2 0 0 1 2 2v2h10v-2a2 2 0 1 1 4 0v4a2 2 0 0 1-2 2h-14a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2M5 11v-5a3 3 0 0 1 3-3h8a3 3 0 0 1 3 3v5M6 19v2M18 19v2',
    desk: 'M3 9a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-14a2 2 0 0 1-2-2zM8 7v-2a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2M3 13a20 20 0 0 0 18 0',
    heart: 'M19.5 12.572l-7.5 7.428l-7.5-7.428a5 5 0 1 1 7.5-6.566a5 5 0 1 1 7.5 6.572',
    hush: 'M6 15h-2a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1h2l3.5-4.5a.8.8 0 0 1 1.5.5v14a.8.8 0 0 1-1.5.5l-3.5-4.5M16 10l4 4M20 10l-4 4',
    music: 'M3 17a3 3 0 1 0 6 0a3 3 0 0 0-6 0M13 17a3 3 0 1 0 6 0a3 3 0 0 0-6 0M9 17v-13h10v13M9 8h10',
    camera: 'M5 7h1a2 2 0 0 0 2-2a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1a2 2 0 0 0 2 2h1a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-14a2 2 0 0 1-2-2v-9a2 2 0 0 1 2-2M9 13a3 3 0 1 0 6 0a3 3 0 0 0-6 0',
    leaf: 'M5 21c.5-4.5 2.5-8 7-10M9 18c6.218 0 10.5-3.288 11-12v-2h-4.014c-9 0-11.986 4-12 9c0 1 0 3 2 5h3z',
    ticket: 'M15 5v2M15 11v2M15 17v2M5 5h14a2 2 0 0 1 2 2v3a2 2 0 0 0 0 4v3a2 2 0 0 1-2 2h-14a2 2 0 0 1-2-2v-3a2 2 0 0 0 0-4v-3a2 2 0 0 1 2-2',
    drop: 'M7.5 19.4c2.6 2.1 6.4 2.1 9 0c2.6-2.1 3.3-5.7 1.6-8.5l-4.9-7.3a1.4 1.4 0 0 0-2.3 0l-4.9 7.3c-1.7 2.8-1 6.4 1.6 8.5z',
    dot: 'M12 12m-3 0a3 3 0 1 0 6 0a3 3 0 1 0-6 0'
  };
  var TAG_ICON = {
    '24 hour access': I.clock, 'aircon': I.snow, 'quiet space': I.quiet, 'good for calls': I.phone,
    'skype room': I.phone, 'enough plug sockets': I.plug, 'monitor available': I.screen,
    'office chairs': I.chair, 'comfortable seating': I.chair,
    // Every filter has an icon too, so the filters at the top look like
    // the tags on the cards (Jonathan and Leonie, 7 Dec 2026).
    'cafe': I.cup, 'coworking space': I.desk, 'cozy': I.heart, 'no traffic noise': I.hush,
    'low background music': I.music, 'instagramable': I.camera, 'vegan friendly': I.leaf,
    'pass required': I.ticket, 'free drinking water': I.drop
  };
  // Which two features a card shows, most useful for choosing first.
  var TAG_ORDER = ['24 hour access', 'quiet space', 'good for calls', 'skype room', 'monitor available',
    'office chairs', 'aircon', 'enough plug sockets', 'comfortable seating', 'no traffic noise',
    'low background music', 'free drinking water', 'vegan friendly', 'cozy', 'rice field view',
    'instagramable', 'bean bags', 'nomadwise offers'];
  // The features in spaces.json, one letter each (migration 377).
  var LETTER = { q: 'quiet space', a: 'aircon', h: '24 hour access', s: 'comfortable seating', z: 'cozy',
    t: 'no traffic noise', p: 'enough plug sockets', m: 'low background music', i: 'instagramable',
    r: 'skype room', c: 'good for calls', v: 'vegan friendly', o: 'office chairs', n: 'monitor available' };
  var TYPES = { 'cafe': 1, 'coworking space': 1 };
  function num(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ','); }
  function mbps(w) { return w >= 10 ? String(Math.round(w)) : String(Math.round(w * 10) / 10); }

  // ------------------------------------------------------------------ state
  var CARDS = [];        // the spaces of this page, from the Webflow cards
  var HELD = [];         // cards with no kind: see readCards
  var FEW = false;       // true on a page with one to three spaces
  var BY = {};           // slug -> card
  var CHIPS = [];        // {name, key}
  var DATA = null;       // slug -> row of spaces.json, once loaded
  var ROWS = [];         // every row with a position
  var OUT = {};          // slug -> a card made from a row outside this area
  var PHOTO = {};        // slug -> photo address found on the space's own page
  var S = { chips: {}, sort: '', q: '', at: null, cap: null, pin: 'wifi', map: 'normal', area: null, sheet: false, loc: null };
  var AREAS = [];        // region pages: {name, n}, biggest first
  var ASLUG = {};        // region pages: area name -> its location page slug
  var PRE = null;        // region pages: every card, read from all the list's pages
  // An area page with no space listed yet (Jonathan, 21 Dec 2026, e.g.
  // Tottenham Court Road): the nearest spaces instead, each with how far
  // it is. NEAR is the area {lat, lng, name}; null on every other page.
  var NEAR = null, NEAR_TRIED = false, SPJ = null;
  function spacesJson() {
    if (!SPJ) SPJ = fetch(BASE + 'data/spaces.json').then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
    return SPJ;
  }
  // This page's own spaces only (data/places/region-bali.json): a small
  // file, so the page is drawn once, complete and in its final order.
  // Null when there is none, or when it takes over 2.5 seconds.
  var SEED = null, SEED_TRIED = false;
  function placeJson() {
    var f = fetch(BASE + 'data/places/' + pm[1].toLowerCase() + '-' + LOC + '.json')
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (j) { return j && Array.isArray(j.spaces) && j.spaces.length ? j.spaces : null; })
      .catch(function () { return null; });
    return Promise.race([f, new Promise(function (y) { setTimeout(function () { y(null); }, 2500); })]);
  }
  try { if (sessionStorage.getItem('nwl_pin') === 'cap') S.pin = 'cap'; } catch (e) {}
  // Opening hours go by today's day of the week (monday is 0).
  var DAY = (new Date().getDay() + 6) % 7, HRS = {};
  var root, grid, mapEl, mapBox, sheet, strip, fab, aboutHome = null, oldNodes = [];
  var TILE = [], placeName = '';
  var map = null, pinLayer = null, PINS = {}, mapWanted = false, mapLoading = false;
  var autoUntil = 0, userMoved = false, hot = null, popup = null;
  // The list and the map act as one on a computer (Jonathan, 30 Dec 2026):
  // the visitor's own zoom or drag (mine) makes the list the spaces in
  // view, and a chosen pin (sel) lights its card. A card that is not on
  // screen moves to the top of the list (front).
  var mine = 0, sel = null, front = null;
  // Phones: a small map at the top of the list that opens the full map
  // (design A, Jonathan, 8 Dec 2026, after 0 of 60 phone visits tapped
  // the floating Map button).
  var prev = null, pmap = null, pLayer = null, prevSeen = false;
  // The switch: false = only in a browser that opened a page with
  // ?mapstrip=1 (remembered; ?mapstrip=0 turns it off there); true = every
  // phone visitor.
  var STRIP_LIVE = true, STRIP_ME = false;
  try {
    var sq = /[?&]mapstrip=([01])/.exec(location.search);
    if (sq) localStorage.setItem('nwl_strip', sq[1]);
    STRIP_ME = localStorage.getItem('nwl_strip') === '1';
  } catch (e) {}
  try { var sm = localStorage.getItem('nwl_map'); if (sm === 'big' || sm === 'off' || sm === 'normal') S.map = sm; } catch (e) {}
  // A link can open the page on one kind of space: ...?type=coworking or
  // ...?type=cafe. The listing page's "Compare with N more coworking
  // spaces in <area>" uses it (Jonathan, 14 Dec 2026: it "just takes the
  // user to the uluwatu locations page, with everything selected").
  try {
    var tq = /[?&]type=(coworking|cafe)(&|$)/.exec(location.search || '');
    if (tq) S.chips[tq[1] === 'cafe' ? 'cafe' : 'coworking space'] = 1;
  } catch (e) {}

  function wide() { return window.innerWidth >= 992; }

  // ------------------------------------------------------- read the old page
  function readCards(scope, base, seen) {
    var out = [];
    seen = seen || {};
    base = base || 0;
    [].forEach.call((scope || document).querySelectorAll('.w-dyn-item'), function (it, idx) {
      if (it.closest('#nwl')) return;
      var a = it.querySelector('a.card-wrapper[href*="/coworking/"]') || it.querySelector('a[href*="/coworking/"]');
      if (!a || !it.querySelector('[fs-cmsfilter-field="name"]')) return;
      var slug = (a.getAttribute('href') || '').split('?')[0].replace(/\/$/, '').split('/').pop().toLowerCase();
      if (!slug || seen[slug]) return;
      seen[slug] = 1;
      var feat = {}, typeName = '', home = false, typed = false;
      [].forEach.call(it.querySelectorAll('[fs-cmsfilter-field]'), function (f) {
        var k = tagKey(clean(f.getAttribute('fs-cmsfilter-field'))), t = tagKey(clean(f.textContent));
        if (TYPES[k]) { typed = true; if (TYPES[t]) typeName = t; else if (t === 'coliving') home = true; return; }
        if (k && t === k) feat[k] = 1;
      });
      if (home) return; // a coliving home has its own box
      if (typeName) feat[typeName] = 1;
      var img = it.querySelector('img.directory_listing_image') || it.querySelector('.blog38_image-wrapper img:not([src$=".svg"])');
      var wf = it.querySelector('[fs-cmssort-field="WiFi Rating"]:not(.premium-tag-text)');
      var rt = it.querySelector('[fs-cmssort-field="Review Rating"]'), rv = it.querySelector('[fs-cmssort-field="googlereviews"]');
      var pt = it.querySelector('.premium-tag');
      var nm = clean(it.querySelector('[fs-cmsfilter-field="name"]').textContent);
      var ln = it.querySelector('.location-name');
      if (!REGION && !placeName && ln) placeName = clean(ln.textContent);
      if (REGION && !placeName) {
        var rg = it.querySelector('[fs-cmsfilter-field="regions"]');
        if (rg) placeName = clean(rg.textContent);
      }
      // Webflow leaves the kind blank on a coliving home's card (seen
      // live, 22 Dec 2026). A card with no kind waits until spaces.json,
      // which holds cafes and coworking spaces only, says it is one.
      (typed && !typeName ? HELD : out).push({
        slug: slug, name: nm, cafe: typeName === 'cafe', feat: feat, idx: base + idx,
        area: ln ? clean(ln.textContent) : '',
        img: img ? (img.getAttribute('src') || '') : '', srcset: img ? (img.getAttribute('srcset') || '') : '',
        wifi: wf ? parseFloat(clean(wf.textContent)) || 0 : 0,
        rating: rt ? parseFloat(clean(rt.textContent)) || 0 : 0,
        reviews: rv ? parseInt(clean(rv.textContent).replace(/[^\d]/g, ''), 10) || 0 : 0,
        premium: !!(pt && !pt.classList.contains('w-condition-invisible'))
      });
    });
    return out;
  }
  // Skype closed in May 2025: visitors see "Call Room". The page's own
  // word may be either, so both read as the one feature, whose key stays
  // 'skype room' (saved links and filters keep working).
  function tagKey(t) { t = String(t || '').toLowerCase(); return t === 'call room' ? 'skype room' : t; }
  function readChips() {
    var out = [], seen = {};
    // Country pages keep their feature filters in their own block; their
    // .filters_container holds other lists.
    var sel = COUNTRY && document.querySelector('.coworking_filters_container label') ? '.coworking_filters_container label' : '.filters_container label';
    [].forEach.call(document.querySelectorAll(sel), function (l) {
      var f = l.querySelector('[fs-cmsfilter-field]');
      var name = clean(f ? f.getAttribute('fs-cmsfilter-field') : '');
      var key = tagKey(name);
      if (key === 'skype room') name = 'Call Room';
      if (!name || seen[key] || !l.querySelector('input[type=checkbox]')) return;
      seen[key] = 1;
      out.push({ name: name, key: key });
    });
    return out;
  }
  // A space outside this area, as a card: from its row in spaces.json.
  function outCard(r) {
    if (OUT[r.s]) return OUT[r.s];
    var feat = {};
    (r.k || '').split('').forEach(function (c) { if (LETTER[c]) feat[LETTER[c]] = 1; });
    if (r.q === 1) feat['pass required'] = 1;
    feat[r.t === 'f' ? 'cafe' : 'coworking space'] = 1;
    return (OUT[r.s] = {
      slug: r.s, name: r.n, cafe: r.t === 'f', feat: feat, idx: 9999, img: '', srcset: '',
      wifi: r.w || 0, rating: r.r || 0, reviews: r.v || 0, premium: r.m === 1, out: true, lname: r.ln || ''
    });
  }

  // Country pages: every space of the country, from spaces.json ('y' is
  // the country, 'g' and 'gn' the region, migration 395), best rated
  // first; Featured come first in render as on every page. The photos
  // of the few cards the page itself carries are used, the rest are read
  // from each space's own page as they scroll into view.
  function countryCards(rows) {
    var pics = {};
    [].forEach.call(document.querySelectorAll('.w-dyn-item a[href*="/coworking/"]'), function (a) {
      var it = a.closest('.w-dyn-item'), img = it && (it.querySelector('img.directory_listing_image') || it.querySelector('.blog38_image-wrapper img:not([src$=".svg"])'));
      var sl = (a.getAttribute('href') || '').split('?')[0].replace(/\/$/, '').split('/').pop().toLowerCase();
      if (sl && img && !pics[sl]) pics[sl] = [img.getAttribute('src') || '', img.getAttribute('srcset') || ''];
    });
    var mine = rows.filter(function (r) { return r && r.s && r.y === LOC && r.gn; });
    mine.sort(function (a, b) {
      return ((b.r || 0) * Math.log(1 + (b.v || 0))) - ((a.r || 0) * Math.log(1 + (a.v || 0))) || (a.n < b.n ? -1 : 1);
    });
    return mine.map(function (r, i) {
      var feat = {};
      (r.k || '').split('').forEach(function (c) { if (LETTER[c]) feat[LETTER[c]] = 1; });
      if (r.q === 1) feat['pass required'] = 1;
      feat[r.t === 'f' ? 'cafe' : 'coworking space'] = 1;
      var p = pics[r.s] || ['', ''];
      return { slug: r.s, name: r.n, cafe: r.t === 'f', feat: feat, idx: i, area: r.gn, region: r.g, lname: r.ln || '',
        img: p[0], srcset: p[1], wifi: r.w || 0, rating: r.r || 0, reviews: r.v || 0, premium: r.m === 1 };
    });
  }

  // Region pages: the cards in the page, in its own order, then the rest of
  // the region from spaces.json. Null when the file does not know the region.
  var JSON_TRIED = false, MORE = false;
  function regionCards(rows) {
    var by = {}, mine = rows.filter(function (r) { return r && r.s && r.g === LOC && (by[r.s] = r); });
    if (!mine.length) return null;
    var seen = {}, cards = readCards(document, 0, seen);
    cards.forEach(function (c) { if (by[c.slug] && by[c.slug].ln) c.area = by[c.slug].ln; });
    var rest = mine.filter(function (r) { return !seen[r.s]; });
    rest.sort(function (a, b) {
      return ((b.r || 0) * Math.log(1 + (b.v || 0))) - ((a.r || 0) * Math.log(1 + (a.v || 0))) || (a.n < b.n ? -1 : 1);
    });
    MORE = rest.length > 0;
    return cards.concat(rest.map(function (r, i) {
      var feat = {};
      (r.k || '').split('').forEach(function (c) { if (LETTER[c]) feat[LETTER[c]] = 1; });
      if (r.q === 1) feat['pass required'] = 1;
      feat[r.t === 'f' ? 'cafe' : 'coworking space'] = 1;
      return { slug: r.s, name: r.n, cafe: r.t === 'f', feat: feat, idx: 1000 + i, area: r.ln || '',
        img: '', srcset: '', wifi: r.w || 0, rating: r.r || 0, reviews: r.v || 0, premium: r.m === 1 };
    }));
  }
  // Their photos, and any space the file does not have yet, come from the
  // region's further list pages once the page itself has loaded.
  function readMore() {
    if (!MORE) return;
    MORE = false;
    function go() {
      readAll(function (all) {
        var added = 0;
        all.forEach(function (c) {
          var o = BY[c.slug];
          if (!o) { BY[c.slug] = c; CARDS.push(c); added++; return; }
          if (o.img || !c.img) return;
          o.img = c.img; o.srcset = c.srcset; PHOTO[c.slug] = c.img;
          [].forEach.call(root.querySelectorAll('.nwl-noph[data-ph="' + c.slug + '"]'), getPhoto);
        });
        if (added) { countAreas(); render(); }
      });
    }
    // After the map and the photos on screen have had their turn.
    if (document.readyState === 'complete') setTimeout(go, 3000);
    else window.addEventListener('load', function () { setTimeout(go, 3000); });
  }

  // The list block of an area page whose list is empty: the sibling of
  // the chips row that holds Webflow's "no items" box. Null otherwise.
  function emptyBlock() {
    if (GROUP || document.querySelector('.w-dyn-item a.card-wrapper[href*="/coworking/"]')) return null;
    var f = document.querySelector('.filters_container');
    if (!f || !f.parentNode) return null;
    var kids = f.parentNode.children;
    for (var i = 0; i < kids.length; i++) {
      // The block's first list is the one that holds the space cards.
      var l = kids[i] !== f && kids[i].querySelector('.w-dyn-list');
      if (l && l.querySelector(':scope > .w-dyn-empty') && !l.querySelector('.w-dyn-item')) return kids[i];
    }
    return null;
  }
  function km(a1, o1, a2, o2) {
    var rad = Math.PI / 180, da = (a2 - a1) * rad, dO = (o2 - o1) * rad;
    var h = Math.sin(da / 2) * Math.sin(da / 2) + Math.cos(a1 * rad) * Math.cos(a2 * rad) * Math.sin(dO / 2) * Math.sin(dO / 2);
    return 12742 * Math.asin(Math.min(1, Math.sqrt(h)));
  }
  // Up to 12 spaces within 3 km, nearest first; where fewer than six
  // are that close, the six nearest within 25 km.
  function nearCards(rows, c) {
    var all = rows.filter(function (r) { return r && r.s && typeof r.a === 'number' && typeof r.o === 'number'; })
      .map(function (r) { return { r: r, d: km(c.lat, c.lng, r.a, r.o) }; })
      .sort(function (x, y) { return x.d - y.d; });
    var pick = all.filter(function (x) { return x.d <= 3; }).slice(0, 12);
    if (pick.length < 6) pick = all.filter(function (x) { return x.d <= 25; }).slice(0, 6);
    return pick.map(function (x, i) {
      var r = x.r, feat = {};
      (r.k || '').split('').forEach(function (ch) { if (LETTER[ch]) feat[LETTER[ch]] = 1; });
      if (r.q === 1) feat['pass required'] = 1;
      feat[r.t === 'f' ? 'cafe' : 'coworking space'] = 1;
      return { slug: r.s, name: r.n, cafe: r.t === 'f', feat: feat, idx: i, area: '', lname: r.ln || '', km: x.d,
        img: '', srcset: '', wifi: r.w || 0, rating: r.r || 0, reviews: r.v || 0, premium: r.m === 1 };
    });
  }
  // How far a nearby space is: walking minutes, at about 80 metres a
  // minute on streets a fifth longer than the straight line; further
  // than 45 minutes, in kilometres.
  function walkText(d) {
    var m = Math.max(1, Math.round(d * 1.2 * 1000 / 80));
    if (m <= 45) return m + ' min walk';
    return (d < 10 ? (Math.round(d * 10) / 10) : Math.round(d)) + ' km away';
  }
  function andList(a) {
    return a.length < 2 ? (a[0] || '') : a.slice(0, -1).join(', ') + ' and ' + a[a.length - 1];
  }

  // --------------------------------------------------------------- the data
  function loadData() {
    spacesJson().then(function (j) {
      var rows = j && j.spaces;
      if (!Array.isArray(rows) || !rows.length) return;
      DATA = {}; ROWS = [];
      rows.forEach(function (r) {
        if (!r || !r.s || DATA[r.s]) return;
        DATA[r.s] = r;
        if (typeof r.a === 'number' && typeof r.o === 'number') ROWS.push(r);
      });
      apply(rows);
      if (hasPins()) { root.classList.remove('nwl-nomap'); fabSync(); wantMap(); prevWant(); }
      loadHomes(j);
    }).catch(function () {});
  }
  // What the rows add to the drawn page: held cards, prices, hours and
  // the filters that need them. With the page's own small file this runs
  // before the page is shown, so nothing moves afterwards.
  function apply(rows) {
      HRS = {};
      var had = CARDS.length;
      HELD.forEach(function (c) {
        var r = DATA[c.slug];
        if (!r || BY[c.slug]) return;
        c.cafe = r.t === 'f';
        c.feat[c.cafe ? 'cafe' : 'coworking space'] = 1;
        BY[c.slug] = c; CARDS.push(c);
      });
      // An older script on the page takes the last two cards out of the
      // list when it gets there first (seen 28 Dec 2026): put back from
      // the file, with their photos read from their own pages.
      if (!REGION && !COUNTRY && !GROUP && !NEAR && had) rows.forEach(function (r, i) {
        if (!r || !r.s || r.l !== LOC || BY[r.s]) return;
        var c = outCard(r); delete OUT[r.s];
        c.out = false; c.idx = 1000 + i; c.area = r.ln || '';
        BY[c.slug] = c; CARDS.push(c);
      });
      if (CARDS.length !== had) countAreas();
      ASLUG = {};
      CARDS.forEach(function (c) {
        var r = DATA[c.slug], to = r && (COUNTRY ? r.g : r.l);
        if (c.area && to && !ASLUG[c.area]) ASLUG[c.area] = to;
      });
      setCap();
      var at = root.querySelector('.nwl-at');
      if (at) at.hidden = !rows.some(function (r) { return r.h; });
      render();
  }
  function hasPins() { return CARDS.some(function (c) { return pos(c); }); }
  function pos(c) { var r = DATA && DATA[c.slug]; return r && typeof r.a === 'number' && typeof r.o === 'number' ? [r.a, r.o] : null; }

  // ------------------------------------------------------------ opening hours
  // Today's hours for a space, from spaces.json (packed by the build):
  // {k:'a'} open all day, {k:'c'} closed, {k:'t'} temporarily closed,
  // {k:'n'} not open yet (migration 475),
  // {r:[[open, close], ...]} in minutes after midnight, or null.
  function hours(c) {
    if (c.slug in HRS) return HRS[c.slug];
    var r = DATA && DATA[c.slug], h = r && r.h, out = null;
    if (!DATA) return null;
    if (h) {
      var days = String(h).split('|'), d = days.length === 1 ? days[0] : (days[DAY] || '');
      if (d === 'a' || d === 'c' || d === 't' || d === 'n') out = { k: d };
      else if (d) {
        var rs = [];
        d.split(',').forEach(function (x) {
          var m = /^(\d+)-(\d+)$/.exec(x);
          if (m) rs.push([+m[1], +m[2]]);
        });
        if (rs.length) out = { r: rs };
      }
    }
    return (HRS[c.slug] = out);
  }
  function clock(min) {
    min = min % 1440;
    if (min === 0) return 'midnight';
    var h = Math.floor(min / 60), m = min % 60, h12 = h % 12 || 12;
    return h12 + (m ? ':' + (m < 10 ? '0' : '') + m : '') + (h < 12 ? 'am' : 'pm');
  }
  function hoursLine(c) {
    var h = hours(c);
    if (!h) return '';
    var t = h.k === 'a' ? 'Open 24 hours' : h.k === 'c' ? 'Closed today' : h.k === 't' ? 'Temporarily closed' : h.k === 'n' ? '<b class="nwl-soon">Opening soon</b>'
      : h.r.map(function (x, i) { return '<u>' + clock(x[0]) + ' - ' + clock(x[1]) + (i < h.r.length - 1 ? ',' : ' <i>today</i>') + '</u>'; }).join(' ');
    return '<span class="nwl-f">' + ico(I.clock) + '<span>' + t + '</span></span>';
  }
  // The opening times picker. "Open from 7am": its doors are open at
  // 7am (it opened at 7 or earlier). "Open until 9pm": it is open in
  // the evening and shuts at 9pm or later.
  function openAt(c, at) {
    var h = hours(c), t = at.t;
    if (!h) return false;
    if (h.k) return h.k === 'a';
    if (at.m === 'f') return h.r.some(function (x) { return x[0] <= t && t < x[1]; });
    return h.r.some(function (x) { return x[0] < t && x[1] >= t; });
  }
  function opens(c) { var h = hours(c); return !h ? 9999 : h.k === 'a' ? 0 : h.k ? 9999 : h.r[0][0]; }
  function closes(c) { var h = hours(c); return !h ? -1 : h.k === 'a' ? 9999 : h.k ? -1 : h.r[h.r.length - 1][1]; }

  // ------------------------------------------------------ cappuccino price
  // What a cafe charges for a cappuccino, as typed on its page in
  // Webflow ("35k IDR", "€3.50", "70 THB"), before tax. Shown as typed,
  // never changed into another currency (Jonathan, 2 Dec 2026). The
  // slider and the sort work in the currency most cafes on the page use.
  var CUR = { BHT: 'THB', FT: 'HUF', '€': 'EUR', '£': 'GBP', '$': 'USD' };
  var CAP = null;
  function coffee(c) {
    if (!c.cafe) return null;
    var r = DATA && DATA[c.slug], t = r && r.cp ? clean(r.cp) : '';
    var m = /^([€£$])?\s*(\d[\d.,]*)\s*(k)?\s*([A-Za-z]{2,4})?$/.exec(t);
    if (!m || !(m[1] || m[4])) return null;
    var cur = (m[1] || m[4]).toUpperCase();
    cur = CUR[cur] || cur;
    var raw = /^\d{1,3}(,\d{3})+$/.test(m[2]) ? m[2].replace(/,/g, '') : m[2].replace(',', '.');
    var n = parseFloat(raw) * (m[3] ? 1000 : 1);
    if (!(n > 0)) return null;
    // "BHT" is a common slip for Thai baht: shown as THB, the amount untouched.
    // On the map a price keeps its currency: "€3.50", "110 THB", "35k IDR"
    // (Jonathan, 7 Dec 2026: Thailand's pins said only "110").
    var unit = m[1] ? '' : ' ' + (/^bht$/i.test(m[4]) ? 'THB' : m[4]);
    return { t: t.replace(/BHT$/i, 'THB'), n: n, cur: cur, s: (m[1] || '') + m[2] + (m[3] || '') + unit };
  }
  function capInfo() {
    var by = {};
    CARDS.forEach(function (c) { var k = coffee(c); if (k) (by[k.cur] = by[k.cur] || []).push(k.n); });
    var cur = Object.keys(by).sort(function (a, b) { return by[b].length - by[a].length; })[0];
    if (!cur) return null;
    var v = by[cur], lo = Math.min.apply(null, v), hi = Math.max.apply(null, v);
    var step = hi >= 10000 ? 1000 : hi >= 100 ? 5 : hi >= 20 ? 1 : 0.1;
    function r2(x) { return Math.round(x * 100) / 100; }
    return { cur: cur, n: v.length, lo: r2(Math.floor(lo / step + 1e-9) * step), hi: r2(Math.ceil(hi / step - 1e-9) * step), step: step };
  }
  function capText(n) {
    var num = n >= 1000 ? (Math.round(n / 100) / 10) + 'k' : (CAP.step < 1 ? n.toFixed(2) : String(n));
    return CAP.cur === 'EUR' ? '€' + num : CAP.cur === 'GBP' ? '£' + num : CAP.cur === 'USD' ? '$' + num : num + ' ' + CAP.cur;
  }
  // The slider shows only where at least two cafes have a price and the
  // prices differ. Pushed fully to the right it is off.
  function setCap() {
    CAP = capInfo();
    var w = root.querySelector('.nwl-capw'), ok = !!(CAP && CAP.n >= 2 && CAP.hi > CAP.lo);
    if (w) w.hidden = !ok;
    if (!ok) S.cap = null;
    var by = root.querySelector('.nwl-by');
    if (by && CAP && !by.querySelector('option[value="cheap"]')) {
      var o = document.createElement('option');
      o.value = 'cheap'; o.textContent = 'Cheapest cappuccino';
      by.insertBefore(o, by.querySelector('option[value="az"]'));
    }
    var ps = mapBox && mapBox.querySelector('.nwl-psw');
    if (ps) ps.hidden = !CAP;
    if (!CAP) S.pin = 'wifi';
    if (ok) {
      var i = w.querySelector('.nwl-capi');
      i.min = CAP.lo; i.max = CAP.hi; i.step = CAP.step;
      var e = w.querySelectorAll('.nwl-cape span');
      e[0].textContent = capText(CAP.lo); e[1].textContent = capText(CAP.hi);
      // The button keeps the width of its longest wording, so turning the
      // price on or off never moves the slider under the pointer.
      var b = w.querySelector('.nwl-cap'), wide = 0;
      b.style.minWidth = '';
      b.classList.add('on');
      [CAP.lo, CAP.hi, CAP.hi - CAP.step].forEach(function (v) {
        b.innerHTML = ico(I.cup) + 'Cappuccino up to ' + esc(capText(v));
        wide = Math.max(wide, b.offsetWidth);
      });
      if (wide && !capNarrow()) b.style.minWidth = Math.min(wide + 1, w.clientWidth || wide + 1) + 'px';
    }
    showCap();
  }
  // On phone and tablet the button shares a row, so its wording is shorter.
  function capNarrow() { return !!(window.matchMedia && window.matchMedia('(max-width:991px)').matches); }
  function showCap() {
    var w = root.querySelector('.nwl-capw');
    if (!w || !CAP) return;
    var b = w.querySelector('.nwl-cap'), on = S.cap !== null;
    b.classList.toggle('on', on);
    b.innerHTML = ico(I.cup) + (on ? (capNarrow() ? 'Up to ' : 'Cappuccino up to ') + esc(capText(S.cap)) : 'Cappuccino price');
    b.setAttribute('aria-label', on ? 'Cappuccino up to ' + capText(S.cap) : 'Cappuccino price');
    w.querySelector('.nwl-capi').value = on ? S.cap : CAP.hi;
    w.querySelector('.nwl-capv').textContent = on ? capText(S.cap) : 'Any price';
    if (mapBox) [].forEach.call(mapBox.querySelectorAll('.nwl-psw button'), function (x) { x.classList.toggle('on', x.getAttribute('data-p') === S.pin); });
  }

  // ---------------------------------------------------------------- filters
  function match(c) {
    if (S.loc !== null && c.area !== S.loc) return false;
    if (S.q && c.name.toLowerCase().indexOf(S.q) < 0) return false;
    if (S.at !== null && !openAt(c, S.at)) return false;
    // The cappuccino slider is about cafes: one over the price, or with
    // no price, drops out. Coworking spaces stay, after the cafes.
    if (S.cap !== null && CAP && c.cafe) {
      var k = coffee(c);
      if (!k || k.cur !== CAP.cur || k.n > S.cap + 1e-9) return false;
    }
    var types = [], ok = true;
    Object.keys(S.chips).forEach(function (k) {
      if (TYPES[k]) types.push(k);
      else if (!c.feat[k]) ok = false;
    });
    if (!ok) return false;
    if (types.length && !types.some(function (t) { return c.feat[t]; })) return false;
    return true;
  }
  function opened(c) { var r = DATA && DATA[c.slug]; return (r && r.pv) || 0; }
  function sorted(list) {
    var s = S.sort, l = list.slice();
    function feat(a, b) { return (b.premium ? 1 : 0) - (a.premium ? 1 : 0); }
    function by(f, dir) { l.sort(function (a, b) { return dir * (f(a) < f(b) ? -1 : f(a) > f(b) ? 1 : 0) || a.idx - b.idx; }); }
    if (s === 'wifi') by(function (c) { return c.wifi; }, -1);
    else if (s === 'rating') by(function (c) { return c.rating; }, -1);
    else if (s === 'reviews') by(function (c) { return c.reviews; }, -1);
    else if (s === 'early') by(opens, 1);
    else if (s === 'late') by(closes, -1);
    else if (s === 'az') by(function (c) { return c.name.toLowerCase(); }, 1);
    else if (s === 'za') by(function (c) { return c.name.toLowerCase(); }, -1);
    else if (s === 'cheap') by(function (c) { var k = coffee(c); return k && CAP && k.cur === CAP.cur ? k.n : Infinity; }, 1);
    // Before a visitor picks a sort, Featured (Premium) spaces come first
    // (Jonathan, 7 Dec 2026), then the spaces visitors open most in the
    // last 90 days ('pv' in spaces.json), then the page's own order
    // (Jonathan, 14 Dec 2026: Victoria visitors were scrolling past four
    // "Price on request" offices to the cafes). A sort the visitor picks
    // is followed as chosen (Jonathan, 7 Dec: Featured not forced first
    // under a chosen sort).
    // Nearby spaces on an empty area page: nearest first.
    else if (NEAR) l.sort(function (a, b) { return a.idx - b.idx; });
    else l.sort(function (a, b) { return feat(a, b) || opened(b) - opened(a) || a.idx - b.idx; });
    return l;
  }
  // The cards on show: this area's, or after "Search this area" every
  // space inside that part of the map.
  function shown() {
    var list = CARDS;
    if (S.area) {
      var b = S.area;
      list = CARDS.filter(function (c) { var p = pos(c); return p && inBox(p, b); });
      ROWS.forEach(function (r) { if (!BY[r.s] && inBox([r.a, r.o], b)) list.push(outCard(r)); });
    }
    return sorted(list.filter(match));
  }
  // A page with cafes only (no coworking space listed) still comes up for
  // "<place> coworking" searches, so it says so and points to the cafe
  // with the fastest WiFi (Jonathan, 14 Dec 2026: Koh Lanta, whose only
  // coworking space asked to be taken off, gets most of its Google
  // visits from "koh lanta coworking").
  function noteSync() {
    var el = root && root.querySelector('.nwl-note');
    if (!el) return;
    if (NEAR) {
      if (!el.innerHTML) {
        var names = [];
        CARDS.forEach(function (c) { if (c.lname && names.indexOf(c.lname) < 0 && names.length < 3) names.push(c.lname); });
        var close = CARDS[0] && CARDS[0].km * 1.2 * 1000 / 80 <= 20;
        el.classList.add('nwl-near');
        var one = CARDS.length === 1;
        el.innerHTML = '<b>No spaces listed in ' + esc(placeName) + ' yet.</b> ' + (one ? 'This is the nearest' : 'These are the nearest') +
          (names.length ? (close ? ', a few minutes away in ' : ', in ') + esc(andList(names)) : '') +
          (one ? '. The card shows how far it is.' : '. Each card shows how far it is.');
      }
      el.hidden = !!S.area;
      return;
    }
    var on = !COUNTRY && !S.area && CARDS.length >= 2 && CARDS.every(function (c) { return c.cafe; });
    if (on && !el.innerHTML) {
      var best = null;
      CARDS.forEach(function (c) { if (c.wifi > 0 && (!best || c.wifi > best.wifi)) best = c; });
      var where = placeName || 'this area';
      el.innerHTML = '<b>Looking for a coworking space?</b> None in ' + esc(where) + ' is listed yet. ' +
        'These cafes are good places to work on a laptop' +
        (best ? ', and <a href="/coworking/' + esc(best.slug) + '">' + esc(best.name) + '</a> has the fastest WiFi here, ' + Math.round(best.wifi) + ' Mbps.' : '.');
    }
    el.hidden = !on;
  }
  function inBox(p, b) { return p[0] >= b[0] && p[0] <= b[2] && p[1] >= b[1] && p[1] <= b[3]; }

  // ------------------------------------------------------------------ cards
  function priceLine(c) {
    var r = DATA && DATA[c.slug];
    if (r && (r.h === 'n' || r.h === 't')) return ''; // not open yet, or closed for now: nothing to ask or pay for
    if (c.cafe) {
      var pass = (r ? r.q === 0 : !c.feat['pass required']) ? 'No pass needed'
        : (r ? r.q === 1 : c.feat['pass required']) ? 'Pass required' : '';
      var k = coffee(c);
      return k ? 'Cappuccino <b>' + esc(k.t) + '</b>' + (pass ? '<span class="nwl-pn">' + pass + '</span>' : '') : pass;
    }
    if (!DATA) return '';
    if (r && r.p) {
      var lab = clean(r.p), from = r.pf === 1, m = /^from\s+(.+)$/i.exec(lab);
      if (m) { from = true; lab = m[1]; }
      return 'Day pass ' + (from ? 'from ' : '') + '<b>' + esc(lab) + '</b>';
    }
    return 'Price on request';
  }
  function facts(c) {
    var h = '';
    if (c.rating) h += '<span class="nwl-f">' + ico(I.star, 'nwl-star', true) + '<b>' + c.rating.toFixed(1) + '</b>' +
      (c.reviews ? '<i>(' + num(c.reviews) + ')</i>' : '') + '</span>';
    if (c.wifi) h += '<span class="nwl-f">' + ico(I.wifi) + mbps(c.wifi) + ' Mbps</span>';
    return h;
  }
  function tags(c) {
    var keys = [];
    Object.keys(S.chips).forEach(function (k) { if (!TYPES[k] && k !== 'pass required' && c.feat[k]) keys.push(k); });
    TAG_ORDER.forEach(function (k) { if (c.feat[k] && keys.indexOf(k) < 0) keys.push(k); });
    return keys.slice(0, 2).map(function (k) {
      var nm = k;
      CHIPS.forEach(function (ch) { if (ch.key === k) nm = ch.name; });
      if (nm === k) nm = k === 'skype room' ? 'Call Room' : k.charAt(0).toUpperCase() + k.slice(1);
      return '<span class="nwl-tag">' + ico(TAG_ICON[k] || I.check) + esc(nm) + '</span>';
    }).join('');
  }
  function photoTag(c, eager) {
    var src = c.img || PHOTO[c.slug] || '';
    if (!src) return '<span class="nwl-noph" data-ph="' + esc(c.slug) + '"></span>';
    return '<img src="' + esc(src) + '"' + (c.srcset ? ' srcset="' + esc(c.srcset) + '" sizes="(max-width: 600px) 92vw, 400px"' : '') +
      ' alt="' + esc(c.name) + '" loading="' + (eager ? 'eager' : 'lazy') + '" decoding="async">';
  }
  // The kind of space and where it is, on one grey line: "Cafe ·
  // Probolinggo, East Java" on country pages, "Cafe · Canggu" on region
  // pages, and the place of a nearby space from another area on location
  // pages (Jonathan, 9 Dec 2026: on the map "it isn't easy to see what
  // region or location a space is").
  function placeOf(c) {
    if (c.out || c.km != null) return c.lname || '';
    if (COUNTRY) return c.lname && c.area && c.lname.toLowerCase() !== c.area.toLowerCase() ? c.lname + ', ' + c.area : (c.lname || c.area || '');
    if (REGION) return c.area || '';
    return '';
  }
  function kindLine(c) {
    var p = placeOf(c);
    return (c.cafe ? 'Cafe' : 'Coworking space') + (p ? ' \u00b7 ' + esc(p) : '');
  }
  function cardHtml(c, i) {
    var pl = priceLine(c);
    var np = DATA && DATA[c.slug] && DATA[c.slug].np; // its photos, for cardpics.js
    return '<a class="nwl-card" href="/coworking/' + esc(c.slug) + '" data-s="' + esc(c.slug) + '" data-n="' + i + '"' + (np > 1 ? ' data-np="' + np + '"' : '') + '>' +
      '<div class="nwl-ph">' + photoTag(c, i < 6) + (c.premium ? '<span class="nwl-feat">Featured</span>' : '') + '</div>' +
      '<div class="nwl-type">' + kindLine(c) + '</div>' +
      '<h3 class="nwl-name">' + esc(c.name) + '</h3>' +
      (c.km != null ? '<div class="nwl-walk">' + walkText(c.km) + '</div>' : '') +
      '<div class="nwl-facts">' + facts(c) + '</div>' +
      '<div class="nwl-facts nwl-hrs">' + hoursLine(c) + '</div>' +
      '<div class="nwl-price">' + (pl || '&nbsp;') + '</div>' +
      '<div class="nwl-tags">' + tags(c) + '</div></a>';
  }
  // Partner tiles (Jonathan, 2 Dec 2026): each partner sits in the grid
  // as a tile the size of a space card, in our own look and marked
  // "Partner", in place of the partner's image banner. The link is the
  // one the page already carries, untouched. One tile after every six
  // spaces, the first after the fourth; on a short list they follow the
  // spaces in a row of their own.
  var PT = {
    ubigi: { l: 'Mobile data', h: 'Get an eSIM before you land', p: 'Ubigi: affordable mobile data in 200+ destinations.', b: 'See Ubigi eSIMs' },
    safetywing: { l: 'Travel insurance', h: 'Planning your next adventure? <em>Worry less.</em>', p: 'SafetyWing: medical coverage for digital nomads and travellers.', b: 'Get covered' },
    stay: { l: 'Where to stay', h: 'Stay close to where you work', p: 'Compare hotels, hostels and villas nearby, across the big booking sites.', b: 'See places to stay' }
  };
  // Drawings for the partner tiles. "Where to stay" uses the same map
  // drawing as the tile on the page today; Ubigi's is our own.
  var PTART = {
    stay: '<svg class="nwl-pt-map" viewBox="0 0 380 300" fill="none" aria-hidden="true"><g stroke="#fff" stroke-opacity=".10" stroke-width="3" stroke-linecap="round"><path d="M20 70 C 120 60, 200 110, 370 90"/><path d="M40 170 C 140 150, 230 200, 380 175"/><path d="M110 0 C 120 90, 95 180, 130 300"/><path d="M250 0 C 235 100, 270 190, 245 300"/><path d="M0 250 C 120 235, 260 265, 380 245"/></g><g fill="#7fd3d6" fill-opacity=".55"><path d="M126 95c-11 0-20 9-20 20 0 15 20 33 20 33s20-18 20-33c0-11-9-20-20-20z"/><path d="M318 150c-9 0-16 7-16 16 0 12 16 26 16 26s16-14 16-26c0-9-7-16-16-16z"/><path d="M62 22c-8 0-14 6-14 14 0 10 14 23 14 23s14-13 14-23c0-8-6-14-14-14z"/></g><path d="M250 40c-30 0-54 24-54 54 0 40 54 88 54 88s54-48 54-88c0-30-24-54-54-54z" fill="#FF444F"/><g stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" fill="none"><path d="M224 112V76"/><path d="M224 100h52v12"/><path d="M276 100v-8a10 10 0 0 0-10-10h-20v18"/></g><circle cx="234" cy="89" r="6" fill="#fff"/></svg><span class="nwl-pt-fade"></span>',
    ubigi: '<span class="nwl-pt-sky"><svg viewBox="0 0 360 232" fill="none" aria-hidden="true" preserveAspectRatio="xMidYMid slice"><g fill="#fff" fill-opacity=".7"><ellipse cx="70" cy="64" rx="54" ry="16"/><ellipse cx="104" cy="52" rx="34" ry="14"/><ellipse cx="300" cy="150" rx="60" ry="16"/><ellipse cx="270" cy="138" rx="30" ry="12"/></g><path d="M44 190 C 90 90, 250 40, 318 84" stroke="#0B7F8B" stroke-width="3" stroke-linecap="round" stroke-dasharray="2 10"/><g fill="#0B7F8B"><path d="M44 164c-9 0-16 7-16 16 0 12 16 26 16 26s16-14 16-26c0-9-7-16-16-16z"/><path d="M318 58c-9 0-16 7-16 16 0 12 16 26 16 26s16-14 16-26c0-9-7-16-16-16z"/></g><g fill="#fff"><circle cx="44" cy="180" r="5"/><circle cx="318" cy="74" r="5"/></g><rect x="134" y="34" width="92" height="172" rx="14" fill="#0B0B0B"/><rect x="141" y="42" width="78" height="156" rx="8" fill="#fff"/><g fill="#0B7F8B"><rect x="154" y="128" width="10" height="22" rx="2"/><rect x="168" y="114" width="10" height="36" rx="2"/><rect x="182" y="98" width="10" height="52" rx="2"/><rect x="196" y="80" width="10" height="70" rx="2"/></g><rect x="154" y="162" width="52" height="8" rx="4" fill="#CFE3F2"/><rect x="154" y="176" width="34" height="8" rx="4" fill="#CFE3F2"/></svg></span>',
    safetywing: ''
  };
  function tile(k, a) {
    var t = PT[k], n = document.createElement('a');
    n.href = a.href;
    if (a.target) n.target = a.target;
    n.rel = a.rel || 'nofollow sponsored noopener noreferrer';
    n.className = 'nwl-pt';
    n.setAttribute('data-pt', k);
    // SafetyWing shows the banner already made for the page (Leonie's),
    // on its own background colour so it fills a card-sized space.
    // Live for every visitor since 17 Dec 2026 (?ubigi=0 switches it off
    // in that tab): the Ubigi tile is Ubigi's own
    // new banner (640 x 800, from Simon), one card wide, in place of our
    // drawn tile. The link is unchanged.
    if (k === 'ubigi' && (function () { try { var q = /[?&]ubigi=([01])(?:&|$)/.exec(location.search); if (q) sessionStorage.setItem('nw_ubigi', q[1]); return sessionStorage.getItem('nw_ubigi') !== '0'; } catch (e) { return true; } })()) {
      n.className += ' nwl-pt-img';
      n.innerHTML = '<span class="nwl-pt-tag">Partner</span>' +
        '<img src="https://cdn.prod.website-files.com/64b6780f84d27e4bfd91f236/6b23d0b50090032126fb3482_Ubigi_summer_640x800.png" alt="Ubigi: one eSIM for 200+ destinations" width="640" height="800" loading="lazy" decoding="async">';
      return n;
    }
    var im = k === 'safetywing' ? a.querySelector('img') : null, src = im ? (im.currentSrc || im.src) : '';
    if (src) {
      n.className += ' nwl-pt-ban';
      n.innerHTML = '<span class="nwl-pt-hd"><span class="nwl-pt-tag">Partner</span><span class="nwl-pt-l">' + t.l + '</span></span>' +
        '<img src="' + esc(src) + '" alt="' + esc(im.alt || 'SafetyWing travel insurance') + '" loading="lazy" decoding="async">';
      return n;
    }
    n.innerHTML = PTART[k] + '<span class="nwl-pt-tag">Partner</span>' +
      '<span class="nwl-pt-c"><span class="nwl-pt-l">' + t.l + '</span><span class="nwl-pt-h"><b>' + t.h + '</b></span><span class="nwl-pt-p">' + t.p + '</span><span class="nwl-pt-b">' + t.b + '</span></span>';
    return n;
  }
  // The "Where to stay" link is put on the page by its own script, which
  // can finish after this one: looked for again each time tiles are placed.
  function stayTile() {
    if (TILE.some(function (t) { return t.getAttribute('data-pt') === 'stay'; })) return;
    var a = document.querySelector('.s22-slot a[href*="stay22.com"]');
    if (a) TILE.push(tile('stay', a));
  }
  var shownN = 0;
  var PT_SWAP = Math.random() < 0.5;
  function placeTiles(n) {
    if (!grid) return;
    shownN = n;
    stayTile();
    TILE.forEach(function (t) { if (t.parentNode) t.parentNode.removeChild(t); });
    var cards = grid.querySelectorAll('.nwl-card');
    // One partner tile up to 5 spaces, two from 6 spaces (Jonathan, 27 Dec
    // 2026, so "Where to stay" shows on more pages), all three above 16.
    // Ubigi always comes first where the page has it.
    // None when nothing matches, so the "no spaces match" note stands alone.
    var show = n > 16 ? 3 : n >= 6 ? 2 : n > 0 ? 1 : 0;
    // A page needs at least four spaces of its own to carry a partner tile
    // (Jonathan, 2 Dec 2026; the same rule is to apply to region and country pages).
    if (CARDS.length < 4) show = 0;
    // Ubigi keeps the first place. The tiles after it (SafetyWing and
    // "Where to stay") swap places at random, decided once per page view, so
    // each gets the second place about half the time (Jonathan, 27 Dec 2026).
    var ub = TILE.filter(function (t) { return t.getAttribute('data-pt') === 'ubigi'; });
    var rest = TILE.filter(function (t) { return t.getAttribute('data-pt') !== 'ubigi'; });
    rest.sort(function (a, b) { return a.getAttribute('data-pt') < b.getAttribute('data-pt') ? -1 : 1; });
    if (PT_SWAP) rest.reverse();
    ub.concat(rest).forEach(function (t, i) {
      t.setAttribute('data-pos', i >= show ? '' : String(i + 1));
      if (i >= show) return;
      grid.insertBefore(t, n > 5 ? (cards[4 + i * 6] || null) : null);
    });
  }
  function miniHtml(c, cls) {
    var pl = priceLine(c);
    return '<a class="nwl-mini' + (cls ? ' ' + cls : '') + '" href="/coworking/' + esc(c.slug) + '" data-s="' + esc(c.slug) + '">' +
      '<div class="nwl-mph">' + photoTag(c, true) + '</div><div class="nwl-mt">' +
      '<div class="nwl-type">' + kindLine(c) + '</div>' +
      '<div class="nwl-mn">' + esc(c.name) + '</div>' +
      (c.km != null ? '<div class="nwl-walk">' + walkText(c.km) + '</div>' : '') +
      '<div class="nwl-facts">' + facts(c) + '</div>' +
      (hoursLine(c) ? '<div class="nwl-facts nwl-hrs">' + hoursLine(c) + '</div>' : '') +
      (pl ? '<div class="nwl-price">' + pl + '</div>' : '') + '</div></a>';
  }
  // A space outside this area has no photo in the page: its own page
  // names one. Asked for only when its card comes into view.
  var phWatch = null;
  function wantPhotos(scope) {
    var els = scope.querySelectorAll('.nwl-noph[data-ph]');
    if (!els.length) return;
    if (!phWatch && 'IntersectionObserver' in window) {
      phWatch = new IntersectionObserver(function (es) {
        es.forEach(function (e) { if (e.isIntersecting) { phWatch.unobserve(e.target); getPhoto(e.target); } });
      }, { rootMargin: '200px' });
    }
    [].forEach.call(els, function (el) { if (phWatch) phWatch.observe(el); else getPhoto(el); });
  }
  function getPhoto(el) {
    var slug = el.getAttribute('data-ph');
    function put(src) {
      if (!src || !el.parentNode) return;
      var im = document.createElement('img');
      im.src = src; im.alt = ''; im.decoding = 'async';
      el.parentNode.replaceChild(im, el);
    }
    if (PHOTO[slug]) return put(PHOTO[slug]);
    if (PHOTO[slug] === '') return;
    PHOTO[slug] = '';
    fetch('/coworking/' + slug).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
      var m = /<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']/i.exec(t) ||
        /<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:image["']/i.exec(t);
      if (m) { PHOTO[slug] = m[1].replace(/&amp;/g, '&'); put(PHOTO[slug]); }
    }).catch(function () {});
  }

  // ---------------------------------------------------- coliving homes
  // Homes to rent a room in (Jonathan, 22 Dec 2026): a box of their own
  // after the first four spaces and pins of their own on the map. They
  // are never among the page's spaces, so counts, sorting and filters
  // stay about places to work. Any feature filter or search takes them
  // away; an area chip keeps that area's homes. ?coliving=1 also shows
  // homes that are not on the site yet (their links open the preview).
  var HOMES = [], homeBox = null, homeKey = '', homeSeen = false;
  var BED = 'M3 18v-7h18v7M3 14.5h18M6 11V7h12v4', CAL = 'M5 5h14a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1M4 10h16M8 3v4M16 3v4';
  var HPREV = /[?&]coliving=1(&|$)/.test(location.search || '');
  function loadHomes(j) {
    if (COUNTRY) return;
    function set(l) {
      HOMES = (Array.isArray(l) ? l : []).filter(function (h) { return h && h.n && (REGION ? h.g : h.l) === LOC; });
      // Premium homes first (Jonathan, 28 Dec 2026).
      HOMES = HOMES.filter(function (h) { return h.pm; }).concat(HOMES.filter(function (h) { return !h.pm; }));
      if (HOMES.length) render(true);
    }
    if (HPREV) rpc('coliving_list', { p_preview: true }).then(set);
    else set(j && j.homes);
  }
  function plain(t) { return String(t || '').toLowerCase().replace(/[\u2018\u2019]/g, "'"); }
  function homesOn() {
    if (!HOMES.length || Object.keys(S.chips).length || S.q || S.at || S.cap !== null) return [];
    if (S.area) return HOMES.filter(function (h) { return inBox([h.a, h.o], S.area); });
    return S.loc === null ? HOMES : HOMES.filter(function (h) { return plain(h.ln) === plain(S.loc); });
  }
  function homeHref(h) { return h.u ? h.u : h.s ? '/coworking/' + h.s : '/coworking/spain-barcelona-singular-cowork-gracia?coliving=' + h.k; }
  function homeFree(h) {
    if (!h.f) return '';
    var d = new Date(), iso = d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2);
    if (h.f <= iso) return 'Room available now';
    var p = h.f.split('-');
    return 'Next room free ' + (+p[2]) + ' ' + 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ')[p[1] - 1] + ' ' + p[0];
  }
  function homePrice(h) {
    // 'q' is a price by the night or week ('u'), for a home with none by the month.
    var by = h.p == null && h.q != null, p = by ? h.q : h.p;
    if (p == null) return 'Ask for prices';
    var c = { EUR: '\u20ac', GBP: '\u00a3', USD: 'US$' }[h.c];
    return '<b>From ' + (c || esc(h.c) + ' ') + (by && p % 1 ? Number(p).toFixed(2) : num(Math.round(p))) + (by && h.u2 === '4 weeks' ? '</b> for 4 weeks' : '</b> a ' + (by ? h.u2 || 'night' : 'month'));
  }
  function homePic(h) {
    return h.ph ? '<img src="' + esc(String(h.ph).replace(/\/fit\/w_\d+,h_\d+/, '/fit/w_800,h_600')) + '" alt="' + esc(h.n) + '" loading="lazy" decoding="async">' : '';
  }
  function homeText(h) {
    return '<div class="nwl-type">Coliving' + (h.ln && (REGION || S.loc !== null) ? ' \u00b7 ' + esc(h.ln) : '') + '</div><div class="nwl-hn">' + esc(h.n) + '</div>' +
      (h.b ? '<div class="nwl-hf">' + ico(BED) + h.b + ' bedrooms</div>' : '') +
      (h.f ? '<div class="nwl-hf">' + ico(CAL) + homeFree(h) + '</div>' : '') + '<div class="nwl-hp">' + homePrice(h) + '</div>';
  }
  function placeHomes() {
    var key = root && root.querySelector('.nwl-hkey'), l = homesOn();
    if (key) key.hidden = !l.length;
    if (homeBox && homeBox.parentNode) homeBox.parentNode.removeChild(homeBox);
    var cards = grid ? grid.querySelectorAll('.nwl-card') : [];
    if (!l.length || !cards.length) return;
    var where = S.loc !== null ? S.loc : placeName, k = where + '|' + l.map(function (h) { return h.k; }).join();
    if (!homeBox) {
      homeBox = document.createElement('section');
      homeBox.className = 'nwl-homes';
      homeBox.addEventListener('click', function (e) {
        // Four homes first, so the places to work are never pushed far
        // down (30 homes in Barcelona, 23 Dec 2026).
        if (e.target.closest('a.nwl-hall')) { track('location_coliving_page', {}); return; }
        if (e.target.closest('.nwl-hall')) { homeBox.classList.add('all'); track('location_coliving_all', { homes: homeBox.querySelectorAll('.nwl-home').length }); return; }
        var a = e.target.closest('.nwl-home');
        if (a) track('location_coliving_click', { home: a.getAttribute('data-h'), position: +a.getAttribute('data-n') + 1, from: 'box' });
      });
      if ('IntersectionObserver' in window) {
        var io = new IntersectionObserver(function (es) {
          if (homeSeen || !es.some(function (x) { return x.isIntersecting; })) return;
          homeSeen = true; io.disconnect(); track('location_coliving_seen', { homes: HOMES.length });
        }, { threshold: 0.3 });
        io.observe(homeBox);
      }
    }
    if (k !== homeKey) {
      homeKey = k;
      homeBox.setAttribute('aria-label', 'Coliving');
      homeBox.innerHTML = '<h2>Coliving' + (where ? ' in ' + esc(where) : '') + '</h2><p>Rent a room by the month, with places to work nearby.</p><div class="nwl-hrow">' +
        l.map(function (h, i) { return '<a class="nwl-home' + (i > 3 && l.length > 5 ? ' nwl-hx' : '') + (h.pm ? ' pm' : '') + '" href="' + esc(homeHref(h)) + '" data-h="' + esc(h.k) + '" data-n="' + i + '"><div class="nwl-hph">' + homePic(h) + (h.pm ? '<span class="nwl-hpt">Premium</span>' : '') + '</div>' + homeText(h) + '</a>'; }).join('') + '</div>' +
        (l[0].pg ? '<a class="nwl-hall" href="' + esc(l[0].pg) + '">See all coliving homes and prices</a>' // the place's own page (migration 437)
          : l.length > 5 ? '<button type="button" class="nwl-hall">Show all ' + l.length + ' coliving homes</button>' : '');
      homeBox.classList.remove('all');
    }
    // After whole rows only, so the list keeps no gap above the box.
    var cols = 1;
    try { cols = getComputedStyle(grid).gridTemplateColumns.split(' ').length; } catch (e) {}
    var at = cards[Math.min(cols === 3 ? 3 : 4, cards.length) - 1];
    grid.insertBefore(homeBox, at.nextSibling);
  }
  function homePins(layer, small) {
    var L = window.L;
    homesOn().forEach(function (h) {
      if (typeof h.a !== 'number' || typeof h.o !== 'number') return;
      var z = small ? 20 : 28;
      var m = L.marker([h.a, h.o], {
        icon: L.divIcon({ className: 'nwl-hpin' + (small ? ' sm' : '') + (h.pm ? ' pm' : ''), html: ico(BED), iconSize: [z, z], iconAnchor: [z / 2, z / 2] }),
        title: small ? '' : h.n, interactive: !small, keyboard: false, zIndexOffset: 850
      });
      if (!small) m.on('click', function () {
        track('location_coliving_pin', { home: h.k, phone: !wide() });
        choose(null); setHot(null);
        if (popup) map.closePopup(popup);
        popup = L.popup({ closeButton: false, className: 'nwl-pop', offset: [0, -8], autoPanPadding: [16, 60], minWidth: 100, maxWidth: 320 })
          .setLatLng([h.a, h.o]).setContent('<a class="nwl-hpop" href="' + esc(homeHref(h)) + '"><div class="nwl-hph">' + homePic(h) + '</div>' + homeText(h) + '</a>');
        autoUntil = Date.now() + 900;
        popup.openOn(map);
        var el = popup.getElement();
        if (el) el.addEventListener('click', function () { track('location_coliving_click', { home: h.k, from: 'map' }); });
      });
      m.addTo(layer);
    });
  }

  // ----------------------------------------------------------------- render
  function chipsHtml() {
    var live = CHIPS.filter(function (ch) {
      var n = 0;
      CARDS.forEach(function (c) { if (c.feat[ch.key]) n++; });
      // A chip that fits no space here is left out; so is "Cafe" on a
      // page of cafes only, where it would change nothing.
      if (!n) return false;
      if (TYPES[ch.key] && n === CARDS.length) return false;
      return true;
    });
    return live.map(function (ch) {
      var on = !!S.chips[ch.key];
      return '<button type="button" class="nwl-chip' + (on ? ' on' : '') + '" data-k="' + esc(ch.key) + '" aria-pressed="' + on + '">' +
        ico(on ? I.check : (TAG_ICON[ch.key] || I.dot)) + esc(ch.name) + '</button>';
    }).join('');
  }
  // Nothing matches: say so, show every filter that is on with a way to
  // take each one off, and keep the old page's line for space owners.
  function noneHtml() {
    var on = [], x = ico(I.x);
    if (S.at) {
      var sel = root.querySelector('.nwl-at'), o = sel && sel.options[sel.selectedIndex];
      on.push('<button type="button" class="nwl-chip on nwl-rm" data-rm="at">' + esc(o ? o.text : 'Opening times') + x + '</button>');
    }
    CHIPS.forEach(function (ch) {
      if (S.chips[ch.key]) on.push('<button type="button" class="nwl-chip on nwl-rm" data-rm="chip" data-k="' + esc(ch.key) + '">' + esc(ch.name) + x + '</button>');
    });
    if (S.q) on.push('<button type="button" class="nwl-chip on nwl-rm" data-rm="q">Search: ' + esc(S.q) + x + '</button>');
    if (S.cap !== null && CAP) on.push('<button type="button" class="nwl-chip on nwl-rm" data-rm="cap">Cappuccino up to ' + esc(capText(S.cap)) + x + '</button>');
    var filtered = on.length > 0;
    return '<div class="nwl-none"><div class="nwl-none-h">' + (filtered ? 'No spaces match those filters.' : 'No spaces in this part of the map.') + '</div>' +
      '<p>' + (filtered ? 'Try removing a filter to see more spaces in this area.' : 'Move the map, or go back to see every space in ' + esc(placeName || 'this area') + '.') + '</p>' +
      (filtered ? '<div class="nwl-none-on">' + on.join('') + '</div><button type="button" class="nwl-btn nwl-clear">Clear filters</button>'
        : '<button type="button" class="nwl-btn nwl-back">Back to ' + esc(placeName || 'this area') + '</button>') +
      '<p class="nwl-none-own">Run a cafe or coworking space here? <a href="https://nomadmaps.io/" target="_blank" rel="noopener">List it on Nomadwise</a></p></div>';
  }
  // Region pages: one chip per area, biggest first, with its number of
  // spaces. One area at a time; "All areas" (or the chosen chip again)
  // goes back to the whole region. On a computer the first ten show and
  // the rest open with "+N more"; on a phone they slide in one row.
  var AMAX = 10, aAll = false;
  function areasHtml() {
    if (!GROUP || AREAS.length < 2) return '';
    var all = S.loc === null && !S.area;
    var h = '<button type="button" class="nwl-ach' + (all ? ' on' : '') + '" data-a="" aria-pressed="' + all + '">' + (COUNTRY ? 'All regions' : 'All areas') + ' <i>' + CARDS.length + '</i></button>';
    AREAS.forEach(function (a, i) {
      var on = S.loc === a.name;
      h += '<button type="button" class="nwl-ach' + (i >= AMAX && !on ? ' nwl-ax' : '') + (on ? ' on' : '') + '" data-a="' + esc(a.name) + '" aria-pressed="' + on + '">' + esc(a.name) + ' <i>' + a.n + '</i></button>';
    });
    if (AREAS.length > AMAX) h += '<button type="button" class="nwl-ach nwl-amore">' + (aAll ? 'Fewer areas' : '+' + (AREAS.length - AMAX) + ' more') + '</button>';
    return h;
  }
  // A card already drawn is kept and moved, not rebuilt, so its photo does
  // not load again when a filter changes.
  var CEL = {};
  function cardEl(c, i) {
    var key = cardHtml(c, 99), had = CEL[c.slug];
    if (had && had.key === key) {
      had.el.setAttribute('data-n', i);
      had.el.classList.remove('hot');
      return had.el;
    }
    var d = document.createElement('div');
    d.innerHTML = cardHtml(c, i);
    CEL[c.slug] = { key: key, el: d.firstChild };
    return d.firstChild;
  }
  function render(keepMap) {
    if (!root) return;
    var list = shown(), few = CARDS.length < 2;
    for (var fi = 1; front && fi < list.length; fi++) if (list[fi].slug === front) { list.unshift(list.splice(fi, 1)[0]); break; }
    var ch = chipsHtml();
    [].forEach.call(document.querySelectorAll('.nwl-chips'), function (el) { el.innerHTML = ch; el.hidden = !ch || few; });
    root.querySelector('.nwl-bar').classList.toggle('nwl-few', few);
    var ar = root.querySelector('.nwl-areas');
    if (ar) { var asl = ar.scrollLeft; ar.innerHTML = areasHtml(); ar.scrollLeft = asl; }
    var cba = root.querySelector('.nwl-cba'), cbn = root.querySelector('.nwl-cbn'), nOn = Object.keys(S.chips).length;
    if (cba) { cba.innerHTML = esc(S.loc === null ? (COUNTRY ? 'All regions' : 'All areas') : S.loc) + ico(I.down); cba.hidden = AREAS.length < 2; }
    if (cbn) { cbn.textContent = nOn ? String(nOn) : ''; cbn.hidden = !nOn; }
    var cbf = root.querySelector('.nwl-cbf');
    if (cbf) cbf.hidden = !ch || few;
    noteSync();
    var cnt = root.querySelector('.nwl-count');
    var total = S.area ? list.length : CARDS.length;
    if (S.loc !== null && !S.area) {
      var inA = CARDS.filter(function (c) { return c.area === S.loc; }).length, sl = ASLUG[S.loc];
      cnt.innerHTML = (list.length === inA ? '<b>' + inA + '</b> ' + (inA === 1 ? 'space' : 'spaces') + ' in ' + esc(S.loc)
        : '<b>' + list.length + '</b> of ' + inA + ' spaces in ' + esc(S.loc) + ' <button type="button" class="nwl-clear">Clear filters</button>') +
        (sl ? ' <a class="nwl-alink" href="/' + (COUNTRY ? 'region' : 'locations') + '/' + esc(sl) + '">See the ' + esc(S.loc) + ' page</a>' : '');
    } else cnt.innerHTML = S.area
      ? '<b>' + list.length + '</b> ' + (list.length === 1 ? 'space' : 'spaces') + ' in this part of the map <button type="button" class="nwl-back">Back to ' + esc(placeName || 'this area') + '</button>'
      : (list.length === total ? '<b>' + total + '</b> ' + (NEAR ? 'nearby ' : '') + (total === 1 ? 'space' : 'spaces')
        : '<b>' + list.length + '</b> of ' + total + (NEAR ? ' nearby' : '') + ' spaces' + ' <button type="button" class="nwl-clear">Clear filters</button>');
    if (!list.length) {
      grid.innerHTML = noneHtml();
      placeTiles(0);
    } else {
      var els = list.map(cardEl);
      [].slice.call(grid.children).forEach(function (el) { if (els.indexOf(el) < 0) grid.removeChild(el); });
      // Only cards out of place are moved.
      els.forEach(function (el, i) { if (grid.children[i] !== el) grid.insertBefore(el, grid.children[i] || null); });
      placeTiles(list.length);
      placePrev();
    }
    placeHomes();
    if (window.nwAsk) window.nwAsk(grid); // the one question (ask.js)
    wantPhotos(grid);
    markSel();
    if (strip) {
      strip.innerHTML = list.filter(function (c) { return pos(c); }).map(function (c) { return miniHtml(c); }).join('');
      wantPhotos(strip);
    }
    drawPins(keepMap !== true);
    if (prev && !prev.hidden) { prevCap(); prevPins(); }
  }
  // The phone's small map sits after the first two spaces (design B,
  // Jonathan, 10 Dec 2026): above the list it halved how many phone
  // visitors opened a space on location pages (33% to 17%, 8 to 10 Dec).
  function placePrev() {
    if (!prev || !grid) return;
    var cards = grid.querySelectorAll('.nwl-card');
    if (!cards.length) { if (prev.parentNode) prev.parentNode.removeChild(prev); return; }
    var after = cards[Math.min(1, cards.length - 1)];
    if (after.nextSibling !== prev) grid.insertBefore(prev, after.nextSibling);
  }

  var CSS = [
    'html.nwl-on [data-nwl-old]{display:none!important}',
    '.nwl{--r:#FF444F;--d:#2C2C2C;--g:#5B6470;--b:#E3E5E8;font-family:Roboto,system-ui,sans-serif;color:var(--d);width:100%;min-width:0;max-width:var(--nwl-w,980px);margin:0 auto;padding:0 0 40px;box-sizing:border-box;text-align:left}',
    '.nwl *,.nwl-sheet *{box-sizing:border-box}',
    '.nwl [hidden],.nwl-sheet[hidden],.nwl-sheet [hidden],.nwl-fab[hidden]{display:none!important}',
    '.nwl-i{width:16px;height:16px;flex:none}',
    '.nwl-chips{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 14px}',
    // Filters look like the tags on the cards: pink with a red icon
    // (Jonathan and Leonie, 7 Dec 2026). A filter that is on turns red.
    '.nwl-chip{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border:1px solid #FFF1F2;border-radius:8px;background:#FFF1F2;color:var(--d);font:500 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;white-space:nowrap;margin:0}',
    '.nwl-chip .nwl-i{color:var(--r);width:14px;height:14px}',
    '.nwl-chip:hover{border-color:#FFC2C6}',
    '.nwl-areas{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 10px}',
    '.nwl-cb{display:none;align-items:center;gap:6px;height:40px;padding:0 14px;border:1px solid var(--d);border-radius:8px;background:#fff;color:var(--d);font:500 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;white-space:nowrap;margin:0}',
    '.nwl-cb .nwl-i{width:14px;height:14px}',
    '.nwl-cbf{background:var(--d);color:#fff}',
    '.nwl-cbn{background:var(--r);color:#fff;border-radius:8px;font:500 12px/1 Roboto,system-ui,sans-serif;padding:3px 7px}',
    '.nwl-cb[hidden],.nwl-cbn[hidden]{display:none!important}',
    '.nwl-areas:empty{display:none}',
    '.nwl-ach{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:500 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;white-space:nowrap;margin:0}',
    '.nwl-ach i{font-style:normal;font-weight:400;color:var(--g)}',
    '.nwl-ach:hover{border-color:#C9CED4}',
    '.nwl-ach.on{background:var(--d);border-color:var(--d);color:#fff}',
    '.nwl-ach.on i{color:#D5D9DE}',
    '.nwl-areas:not(.all) .nwl-ax{display:none}',
    '.nwl-alink{padding:0 0 0 8px;font:500 14px Roboto,system-ui,sans-serif;color:var(--d);text-decoration:none}',
    '.nwl-alink:hover{color:var(--r)}',
    '.nwl-chip.on{background:var(--r);border-color:var(--r);color:#fff}',
    '.nwl-chip.on .nwl-i{color:#fff}',
    '.nwl-chip.on:hover{background:var(--rh,#E63B45);border-color:var(--rh,#E63B45)}',
    '.nwl-bar{display:flex;flex-wrap:wrap;align-items:center;gap:10px 12px;margin:0 0 16px;min-height:40px}',
    '.nwl-count{font-size:14px;color:var(--g);margin-right:auto}',
    '.nwl-note{margin:4px 0 16px;padding:12px 14px;border:1px solid #E5E7EB;border-radius:8px;background:#FAFAFA;font-size:15px;line-height:1.5;color:var(--d)}',
    '.nwl-note b{font-weight:600}',
    '.nwl-note.nwl-near{background:#FFF1F2;border-color:#FFE0E3}',
    '.nwl-walk{margin:2px 0 6px;font:500 13px/1.3 Roboto,system-ui,sans-serif;color:var(--r)}',
    '.nwl-note a{color:var(--d);font-weight:500;text-decoration:none}',
    '.nwl-note a:hover{color:#FF444F}',
    '.nwl-count b{color:var(--d);font-weight:500}',
    '.nwl-clear,.nwl-back{border:0;background:none;padding:0 0 0 8px;font:500 14px Roboto,system-ui,sans-serif;color:var(--d);cursor:pointer}',
    '.nwl-clear:hover,.nwl-back:hover{color:var(--r)}',
    '.nwl-sort,.nwl-q{height:40px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:400 14px Roboto,system-ui,sans-serif;margin:0}',
    '.nwl-sort{padding:0 32px 0 12px;appearance:none;-webkit-appearance:none;cursor:pointer;background-image:url("data:image/svg+xml,%3Csvg xmlns=\'http://www.w3.org/2000/svg\' viewBox=\'0 0 24 24\' fill=\'none\' stroke=\'%235B6470\' stroke-width=\'2\' stroke-linecap=\'round\' stroke-linejoin=\'round\'%3E%3Cpath d=\'M6 9l6 6l6-6\'/%3E%3C/svg%3E");background-repeat:no-repeat;background-position:right 10px center;background-size:16px}',
    '.nwl-qw{position:relative;display:flex}',
    '.nwl-qw .nwl-i{position:absolute;left:11px;top:12px;color:var(--g);pointer-events:none}',
    '.nwl-q{width:200px;padding:0 12px 0 34px}',
    '.nwl-sort:focus,.nwl-q:focus{outline:none;border-color:var(--g);box-shadow:0 0 0 3px #EEF0F2}',
    '.nwl-few .nwl-sort,.nwl-few .nwl-qw,.nwl-few .nwl-capw{display:none}',
    '.nwl-pn{margin-left:12px}',
    '.nwl-capw{position:relative}',
    '.nwl-cap{display:inline-flex;align-items:center;gap:8px;height:40px;padding:0 12px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:400 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;white-space:nowrap;margin:0}',
    '.nwl-cap.on{border-color:var(--r);background:#FFF1F2;font-weight:500}',
    '.nwl-capp{position:absolute;z-index:1200;top:46px;left:0;width:300px;background:#fff;border:1px solid var(--b);border-radius:8px;box-shadow:0 8px 24px rgba(31,35,40,.14);padding:16px;font-size:13px;line-height:1.4;color:var(--d)}',
    '.nwl-capr{display:flex;justify-content:space-between;align-items:baseline;margin-bottom:10px}.nwl-capr b{font-size:16px;font-weight:500}',
    '.nwl-capi{display:block;width:100%;margin:0;accent-color:#FF444F;cursor:pointer}',
    '.nwl-cape{display:flex;justify-content:space-between;color:var(--g);font-size:12px;margin-top:8px}',
    '.nwl-capp p{color:var(--g);font-size:12px;margin:12px 0 0;padding-top:12px;border-top:1px solid var(--b)}',
    // The bar above the map (design C, Jonathan, 6 Dec 2026): what the
    // pins show on the left, the coworking and cafe key on the right.
    // It sits off the map itself, so nothing covers the map, and is the
    // same on the small map, the expanded map and the phone map sheet.
    '.nwl-mbar{position:absolute;z-index:1001;left:0;right:0;top:0;height:44px;display:flex;align-items:center;gap:10px;padding:0 10px;background:#fff;border-bottom:1px solid var(--b);white-space:nowrap}',
    '.nwl-psw{display:flex;align-items:center;gap:8px}',
    '.nwl-pl{font-size:12px;color:#5E6670}',
    '.nwl-seg{display:flex;border:1px solid var(--b);border-radius:8px;overflow:hidden}',
    '.nwl-psw button{border:0;background:#fff;color:var(--d);font:500 12px/1 Roboto,system-ui,sans-serif;padding:8px 10px;margin:0;cursor:pointer}',
    '.nwl-psw button.on{background:var(--d);color:#fff}',
    // A narrow map drops the label first, then shortens the key.
    '.nwl-hint{font-size:12px;color:#5E6670;overflow:hidden;text-overflow:ellipsis}.nwl-hint:has(+.nwl-psw:not([hidden])),.nwl-sheet .nwl-hint{display:none}',
    '@container (max-width:460px){.nwl-pl,.nwl-hint{display:none}}',
    '@container (max-width:400px){.nwl-key em{display:none}}',
    // With "Coliving" in the key too (Bali) the words go sooner.
    '.nwl-psw em{font-style:normal}@container (max-width:512px){.nwl-mbar:has(.nwl-hkey:not([hidden])) .nwl-pl{display:none}}@container (max-width:436px){.nwl-mbar:has(.nwl-hkey:not([hidden])) .nwl-key em{display:none}}',
    '@container (max-width:402px){.nwl-mbar:has(.nwl-hkey:not([hidden])) .nwl-psw em{display:none}.nwl-mbar:has(.nwl-hkey:not([hidden])) .nwl-psw button{padding:8px 6px}.nwl-mbar:has(.nwl-hkey:not([hidden])) .nwl-key{gap:8px}}',
    '.nwl-btn{display:inline-flex;align-items:center;gap:7px;height:40px;padding:0 14px;border:0;border-radius:8px;background:var(--r);color:#fff;font:500 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;margin:0}',
    '.nwl-btn:hover{background:#E63B45}',
    '.nwl-show{display:none}',
    '.nwl-body{display:grid;grid-template-columns:minmax(0,1fr);gap:24px;align-items:start}',
    '.nwl-grid{display:grid;grid-template-columns:minmax(0,1fr);gap:16px;align-content:start}',
    '@media (max-width:599px){.nwl-card .nwl-ph{aspect-ratio:16/9}}',
    // Each space sits in its own bordered card: photo inset at the top,
    // text padded inside (Jonathan picked this, "A", on 2 Dec 2026).
    '.nwl-card{display:flex;flex-direction:column;color:var(--d);text-decoration:none;min-width:0;border:1px solid var(--b);border-radius:8px;overflow:hidden;background:#fff;transition:box-shadow .15s ease,border-color .15s ease;--p:12px;--i:12px}',
    '.nwl-card:hover,.nwl-card.hot{border-color:#C9CED4;box-shadow:0 6px 20px rgba(31,35,40,.1)}',
    '.nwl-card{scroll-margin:calc(var(--nwl-top,76px) + 14px) 0 16px}.nwl-card.sel{border-color:#FF444F;box-shadow:0 0 0 1px #FF444F,0 6px 20px rgba(31,35,40,.12)}',
    // The photo sits inside the card with the card's border showing all
    // round it (Jonathan, 2 Dec 2026), not flush to the top.
    '.nwl-card .nwl-ph{margin:var(--i) var(--i) 0;border-radius:8px}',
    '.nwl-card .nwl-type{margin:12px var(--p) 2px}',
    '.nwl-card .nwl-name{margin:0 var(--p) 8px;font-size:17px}',
    '.nwl-card .nwl-walk{margin:-4px var(--p) 8px}',
    '.nwl-mini .nwl-walk{margin:0 0 2px}',
    '.nwl-card .nwl-facts{margin-left:var(--p);margin-right:var(--p)}',
    '.nwl-card .nwl-price{margin:8px var(--p) 0}',
    '.nwl-card .nwl-tags{margin:10px var(--p) var(--p)}',
    '.nwl-ph{position:relative;aspect-ratio:4/3;border-radius:8px;overflow:hidden;background:#EEF0F2}',
    '.nwl-ph img,.nwl-mph img{width:100%;height:100%;object-fit:cover;display:block;max-width:none}',
    '.nwl-noph{display:block;width:100%;height:100%;background:#EEF0F2}',
    '.nwl-card:hover .nwl-ph img{transform:scale(1.03)}',
    '.nwl-ph img{transition:transform .25s ease}',
    '.nwl-feat{position:absolute;left:8px;top:8px;background:var(--r);color:#fff;font:500 12px/1 Roboto,system-ui,sans-serif;padding:6px 8px;border-radius:8px}',
    '.nwl-type{font-size:12px;color:var(--g);margin:10px 0 2px;letter-spacing:.01em}',
    '.nwl-name{font:500 16px/1.3 Roboto,system-ui,sans-serif;color:var(--d);margin:0 0 6px;overflow-wrap:anywhere}',
    '.nwl-card:hover .nwl-name,.nwl-card.hot .nwl-name,.nwl-mini:hover .nwl-mn{color:var(--r)}',
    '.nwl-facts{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:13px;color:var(--d);min-height:18px}',
    '.nwl-f{display:inline-flex;align-items:center;gap:5px;white-space:nowrap}',
    '.nwl-f b{font-weight:500}.nwl-f i{font-style:normal;color:var(--g)}',
    '.nwl-f .nwl-i{color:var(--g);width:15px;height:15px}.nwl-f .nwl-star{color:#F5B400;stroke-width:0}',
    // Two sets of hours in a day ("9am - 2pm, 3pm - 6pm") go on to a second
    // line when there is no room (Jonathan, 30 Dec 2026: "text clipping outside").
    '.nwl-soon{font-weight:500;color:#8A5200}.nwl-hrs{margin-top:5px}.nwl-hrs .nwl-f{align-items:flex-start;white-space:normal}.nwl-hrs .nwl-i{margin-top:2px}.nwl-hrs u{text-decoration:none;white-space:nowrap}',
    '.nwl-at.on{border-color:var(--r);background-color:#FFF1F2}',
    '.nwl-price{font-size:13px;color:var(--g);margin:6px 0 0;min-height:18px}',
    '.nwl-price b{color:var(--d);font-weight:500}',
    '.nwl-tags{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0 0}',
    '.nwl-tag{display:inline-flex;align-items:center;gap:5px;background:#FFF1F2;color:var(--d);font-size:12px;line-height:1;padding:6px 8px;border-radius:8px;white-space:nowrap}',
    '.nwl-tag .nwl-i{color:var(--r);width:13px;height:13px}',
    '.nwl-none{grid-column:1/-1;border:1px solid var(--b);border-radius:8px;padding:28px 24px;color:var(--g);font-size:15px;line-height:1.5}',
    '.nwl-none-h{font:500 18px/1.3 Roboto,system-ui,sans-serif;color:var(--d);margin:0 0 6px}',
    '.nwl-none p{margin:0 0 16px}',
    '.nwl-none-on{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 16px}',
    '.nwl-none .nwl-rm .nwl-i{color:var(--g);margin-left:2px}',
    '.nwl-none .nwl-clear,.nwl-none .nwl-back{padding:0 14px;color:#fff;font-size:14px}',
    '.nwl-none .nwl-clear:hover,.nwl-none .nwl-back:hover{color:#fff}',
    '.nwl-none-own{margin:22px 0 0!important;padding-top:16px;border-top:1px solid var(--b);font-size:14px}',
    '.nwl-none-own a{color:var(--d);font-weight:500;text-decoration:none}',
    '.nwl-none-own a:hover{color:var(--r)}',
    // A banner is shown as it is, with no box round it (Jonathan, 2 Dec
    // 2026): one card wide, rounded corners, level with the top of the
    // cards beside it.
    // The tall Ubigi banner is always exactly one card wide, at its own
    // shape, starting level with the cards beside it. It takes two rows;
    // with few cards left after filtering it sits under them, flush left.

    '.nwl-mapcol{display:none}',
    '.nwl-mapbox{position:relative;z-index:0;isolation:isolate;height:100%;border-radius:8px;overflow:hidden;border:1px solid var(--b);background:#EEF0F2;container-type:inline-size}',
    '.nwl-map{position:absolute;inset:44px 0 0 0;font-family:Roboto,system-ui,sans-serif}',
    '.nwl-mbtns{position:absolute;z-index:1000;top:54px;right:10px;display:flex;gap:8px}',
    '.nwl-mb{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:500 13px/1 Roboto,system-ui,sans-serif;cursor:pointer;box-shadow:0 1px 4px rgba(31,35,40,.12);margin:0}',
    '.nwl-mb:hover{border-color:#C9CED4;color:var(--r)}',
    '.nwl-key{display:flex;gap:12px;margin-left:auto;font-size:12px;color:var(--d)}',
    '.nwl-key em{font-style:normal}.nwl-key .nwl-kt{display:inline}',
    '.nwl-key span{display:inline-flex;align-items:center;gap:6px}',
    '.nwl-key i{width:10px;height:10px;border-radius:50%;background:var(--r);display:block}.nwl-key i.f{background:var(--d)}',
    '.nwl-pin{background:none;border:0}',
    '.nwl-pin i{display:block;width:22px;height:22px;border-radius:50%;background:#FF444F;border:2.5px solid #fff;box-shadow:0 1px 4px rgba(0,0,0,.35);transition:transform .12s ease}',
    '.nwl-pin-f i{background:#2C2C2C}',
    '.nwl-pin-out i{width:14px;height:14px;margin:4px;opacity:.75;border-width:2px}',
    '.nwl-pt{position:relative;overflow:hidden;display:flex!important;flex-direction:column;justify-content:flex-end;min-width:0;min-height:352px;border-radius:8px;color:#fff!important;text-decoration:none!important;font-family:Roboto,system-ui,sans-serif;background:#4B5B68}',
    '.nwl-pt span{display:block}',
    '.nwl-pt[data-pt=stay]{background:radial-gradient(120% 90% at 100% 0%,#0F7A86 0%,#075664 45%,#043A44 100%)}',
    '.nwl-pt[data-pt=ubigi]{background:#0B0B0B}',
    '.nwl-pt .nwl-pt-tag{position:absolute;left:16px;top:16px;z-index:1;font-size:12px;line-height:1;padding:6px 8px;border-radius:8px;background:rgba(255,255,255,.16);color:#fff}',
    '.nwl-pt[data-pt=ubigi] .nwl-pt-tag{background:#0B0B0B}',
    '.nwl-pt-map{position:absolute;left:0;top:34px;width:100%;height:auto;opacity:.95}',
    '.nwl-pt .nwl-pt-fade{position:absolute;left:0;right:0;bottom:0;height:62%;background:linear-gradient(to top,#043A44 62%,rgba(4,58,68,0))}',
    '.nwl-pt .nwl-pt-sky{position:relative;flex:1 1 auto;min-height:118px;background:linear-gradient(180deg,#B9D9EE,#DCEBF6);overflow:hidden}',
    '.nwl-pt-sky svg{position:absolute;left:0;top:0;width:100%;height:100%}',
    '.nwl-pt .nwl-pt-c{position:relative;display:flex;flex-direction:column;gap:10px;padding:24px}',
    '.nwl-pt-l{font-size:12px;letter-spacing:.14em;text-transform:uppercase;font-weight:500;color:#7FD3D6}',
    '.nwl-pt[data-pt=ubigi] .nwl-pt-l{color:#8FD6DE}',
    '.nwl-pt-h{font-size:24px;line-height:1.15;font-weight:700}',
    '.nwl-pt-h b{font-weight:700}',
    '.nwl-pt-h em{font-style:normal;color:#8EE0DA}',
    '.nwl-pt[data-pt=ubigi] .nwl-pt-h{font-size:22px;line-height:1.55}',
    '.nwl-pt[data-pt=ubigi] .nwl-pt-h b{display:inline;background:#0B7F8B;padding:3px 8px;-webkit-box-decoration-break:clone;box-decoration-break:clone}',
    '.nwl-pt-p{font-size:15px;line-height:1.45;color:#D9E6EA}',
    '.nwl-pt .nwl-pt-b{align-self:flex-start;margin-top:6px;background:#FF444F;color:#fff;font-weight:500;font-size:15px;line-height:1;padding:15px 16px;border-radius:8px;transition:background .15s}',
    '.nwl-pt:hover .nwl-pt-b{background:#E63B45}',
    '.nwl-pt-ban{justify-content:space-between;min-height:0}',
    // The same height as the cards beside it (Jonathan, 17 Dec 2026): the
    // banner keeps its shape at the top, and its own black foot carries on
    // down to the bottom of the row, so nothing is cropped or stretched.
    '.nwl-pt.nwl-pt-img{min-height:0;background:#000!important;justify-content:flex-start;align-self:stretch}',
    '.nwl-pt-img img{display:block;width:100%;height:auto;aspect-ratio:4/5;object-fit:cover;border-radius:0}',
    '.nwl-pt.nwl-pt-img .nwl-pt-tag{left:auto;right:12px;top:12px;background:rgba(11,11,11,.6)}',
    '.nwl-pt-ban .nwl-pt-hd{position:relative;flex:1 1 auto;display:flex;flex-direction:column;justify-content:space-between;align-items:flex-start;gap:14px;padding:16px 16px 6px}',
    '.nwl-pt-ban .nwl-pt-tag{position:static}',
    '.nwl-pt-ban .nwl-pt-l{color:#8EE0DA}',
    '.nwl-pt-ban img{display:block;width:100%;height:auto;aspect-ratio:1/1;object-fit:cover}',
    '@media(max-width:599px){.nwl-pt-map{left:auto;right:-5%;top:-6%;width:56%;opacity:.9}.nwl-pt .nwl-pt-fade{display:none}.nwl-pt-h{font-size:22px}.nwl-pt[data-pt=ubigi] .nwl-pt-h{font-size:20px}.nwl-pt-p{font-size:14px}}',
    '.nwl-pin.hot{z-index:9000!important}',
    '.nwl-lab b{position:absolute;left:0;top:0;transform:translate(-50%,-50%);white-space:nowrap;background:#FF444F;color:#fff;border:1.5px solid #fff;border-radius:8px;padding:5px 7px;font:500 12px/1 Roboto,system-ui,sans-serif;box-shadow:0 1px 4px rgba(0,0,0,.35)}',
    '.nwl-lab.nwl-pin-f b{background:#2C2C2C}',
    '.nwl-lab.nwl-pin-out b{opacity:.8}',
    '.nwl-lab.hot b,.nwl-lab:hover b{opacity:1;box-shadow:0 0 0 4px rgba(255,68,79,.28),0 1px 4px rgba(0,0,0,.35)}',
    // Map colour. Grey made the pins stand out but Jonathan was unsure of
    // a black and white map (2 Dec 2026), so the map opens in soft colour
    // (sea stays blue, land pale) and a "Preview only" picker lets him
    // compare. Remove the picker and the looks not chosen once he picks.
    // The map shows in full colour (Jonathan, 2 Dec 2026, after trying grey and soft colour).
    '.nwl-pin.hot i,.nwl-pin:hover i{transform:scale(1.4);opacity:1;box-shadow:0 0 0 4px rgba(255,68,79,.28),0 1px 4px rgba(0,0,0,.35)}',
    '.nwl-clu{background:none;border:0}',
    '.nwl-clu b{display:flex;align-items:center;justify-content:center;width:34px;height:34px;border-radius:50%;background:#fff;border:2px solid #2C2C2C;color:#2C2C2C;font:500 13px/1 Roboto,system-ui,sans-serif;box-shadow:0 1px 4px rgba(0,0,0,.3)}',
    '.nwl-clu em{position:absolute;left:17px;top:38px;transform:translateX(-50%);white-space:nowrap;font:500 11px/1 Roboto,system-ui,sans-serif;font-style:normal;color:#2C2C2C;background:#fff;border:1px solid #E3E5E8;border-radius:8px;padding:4px 6px;box-shadow:0 1px 3px rgba(0,0,0,.2);pointer-events:none}',
    '.nwl-clu.hot b{border-color:#FF444F;box-shadow:0 0 0 4px rgba(255,68,79,.28)}',
    '.nwl-pop .leaflet-popup-content-wrapper{border-radius:8px;padding:0;box-shadow:0 8px 24px rgba(31,35,40,.2)}',
    '.nwl-pop .leaflet-popup-content{margin:0;width:auto!important;font-family:Roboto,system-ui,sans-serif}',
    '.nwl-mini{display:flex;gap:10px;align-items:stretch;background:#fff;border-radius:8px;color:#2C2C2C;text-decoration:none;padding:8px;width:280px;max-width:78vw}',
    '.nwl-mini .nwl-mph{flex:none;width:84px;height:84px;border-radius:8px;overflow:hidden;background:#EEF0F2}',
    '.nwl-mini .nwl-mt{min-width:0;flex:1;display:flex;flex-direction:column;justify-content:center}',
    '.nwl-mini .nwl-type{margin:0 0 2px;font-size:12px;color:#5B6470}',
    '.nwl-mini .nwl-mn{font:500 15px/1.25 Roboto,system-ui,sans-serif;margin:0 0 4px;color:#2C2C2C;overflow:hidden;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical}',
    '.nwl-mini .nwl-price{margin:3px 0 0}',
    '.nwl-pop a.nwl-mini{color:#2C2C2C}.nwl-pop a.nwl-mini:has(.nwl-hrs u+u){width:312px}',
    '.nwl-about{margin:40px 0 0;max-width:820px}',
    '.nwl-fab{position:fixed;z-index:900;left:50%;bottom:20px;transform:translateX(-50%);height:44px;padding:0 18px;box-shadow:0 4px 14px rgba(31,35,40,.3);font-size:15px;background:#FF444F;color:#fff}',
    '.nwl-fab:hover{background:#E63B45}',
    '.nwl-sheet{position:fixed;inset:0;z-index:2147483000;background:#fff;display:flex;flex-direction:column;font-family:Roboto,system-ui,sans-serif;color:#2C2C2C;--r:#FF444F;--d:#2C2C2C;--g:#5B6470;--b:#E3E5E8}',
    '.nwl-sh-top{display:flex;align-items:center;gap:8px;padding:10px 0 10px 12px;border-bottom:1px solid var(--b);flex:none}',
    '.nwl-x{flex:none;width:40px;height:40px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);display:flex;align-items:center;justify-content:center;cursor:pointer;padding:0;margin:0}',
    '.nwl-x .nwl-i{width:20px;height:20px}',
    '.nwl-sheet .nwl-chips{flex-wrap:nowrap;overflow-x:auto;margin:0;padding:0 12px 0 0;scrollbar-width:none;-webkit-overflow-scrolling:touch}',
    '.nwl-sheet .nwl-chips::-webkit-scrollbar{display:none}',
    '.nwl-sh-map{position:relative;flex:1;min-height:0}',
    '.nwl-sh-map .nwl-mapbox{border:0;border-radius:0;position:absolute;inset:0;height:auto}',
    '.nwl-sh-map .nwl-mbtns{display:none}',
    '.nwl-strip{position:absolute;z-index:1001;left:0;right:0;bottom:0;display:flex;gap:10px;overflow-x:auto;padding:10px 12px 14px;scroll-snap-type:x mandatory;scrollbar-width:none;-webkit-overflow-scrolling:touch}',
    '.nwl-strip::-webkit-scrollbar{display:none}',
    '.nwl-strip .nwl-mini{flex:none;scroll-snap-align:center;box-shadow:0 2px 10px rgba(31,35,40,.22);border:1px solid transparent}',
    '.nwl-strip .nwl-mini.hot{border-color:var(--r)}',
    // The card along the bottom of the phone map: the photo fills the
    // whole left side, the name is bolder (Jonathan, 9 Dec 2026: option A).
    '.nwl-strip .nwl-mini{width:86vw;max-width:340px;padding:0;gap:0;overflow:hidden}',
    '.nwl-strip .nwl-mini .nwl-mph{width:120px;height:auto;min-height:120px;border-radius:0}',
    '.nwl-strip .nwl-mini .nwl-mt{padding:10px 12px}',
    '.nwl-strip .nwl-mini .nwl-mn{font-weight:700;font-size:16px}',
    '.nwl-strip .nwl-mini .nwl-price b{font-weight:700}',
    '@media (max-width:991px){',
    ' .nwl{max-width:100vw;padding:0 16px 88px}',
    ' .nwl-chips{flex-wrap:nowrap;overflow-x:auto;margin:0 -16px 12px;padding:0 16px;scrollbar-width:none;-webkit-overflow-scrolling:touch}',
    ' .nwl-chips::-webkit-scrollbar{display:none}',
    ' .nwl-areas{flex-wrap:nowrap;overflow-x:auto;margin:0 -16px 10px;padding:0 16px;scrollbar-width:none;-webkit-overflow-scrolling:touch}',
    ' .nwl-areas::-webkit-scrollbar{display:none}',
    ' .nwl-areas .nwl-ax{display:inline-flex!important}',
    ' .nwl-areas .nwl-amore{display:none}',
    // Filter bar in two rows (Jonathan, 3 Dec 2026): Cappuccino price beside
    // Opening times, then Sort by beside Search. A control missing on a page
    // lets its neighbour take the row.
    ' .nwl-count{flex:1 1 100%}',
    ' .nwl-capw,.nwl-sort,.nwl-qw{flex:1 1 calc(50% - 6px);min-width:0}',
    ' .nwl-capw,.nwl-at{order:1}.nwl-by,.nwl-qw{order:2}',
    ' .nwl-q{width:100%;font-size:16px}',
    ' .nwl-cap{width:100%;min-width:0;overflow:hidden}',
    ' .nwl-capp{width:calc(100vw - 32px);max-width:360px;right:auto}',
    ' .nwl-capi{height:36px}',
    ' .nwl-mini .nwl-pn{display:none}',
    '}',
    '@media (min-width:600px) and (max-width:991px){.nwl-grid{grid-template-columns:repeat(2,minmax(0,1fr));gap:24px 16px}}',
    // One width for the whole site (Jonathan, 25 Dec 2026): the page
    // starts and ends where the header and footer do, 1152px at most
    // with 24px each side. The same in prices.js and coliving-dir.js.
    '@media (min-width:992px){html.nwl-on .hero_container,html.nwl-on .coworking_hero_container{max-width:1152px!important;width:calc(100% - 48px)!important}}',
    // The heading and its line sit on the left, above the chips.
    // Region pages use the same heading block under other class names
    // (hero_section_coworking, page_padding_coworking, an h2 line).
    'html.nwl-on .hero_section [class*="max-width"],html.nwl-on .hero_section [class*="margin-bottom"],html.nwl-on .hero_section_coworking [class*="max-width"],html.nwl-on .hero_section_coworking [class*="margin-bottom"],html.nwl-on .coworking_hero_section [class*="max-width"],html.nwl-on .coworking_hero_section [class*="margin-bottom"]{max-width:none!important;margin-left:0!important;margin-right:0!important;padding-left:0!important;padding-right:0!important;text-align:left!important;justify-content:flex-start!important;align-items:flex-start!important}',
    'html.nwl-on .hero_section h1,html.nwl-on .hero_section p,html.nwl-on .hero_section_coworking h1,html.nwl-on .hero_section_coworking .margin-bottom h2,html.nwl-on .hero_section_coworking .margin-bottom p,html.nwl-on .coworking_hero_section h1,html.nwl-on .coworking_hero_section .margin-bottom h2,html.nwl-on .coworking_hero_section .margin-bottom p{padding-left:0!important;padding-right:0!important;margin-left:0!important;margin-right:0!important;text-align:left!important;justify-content:flex-start!important}',
    '@media (min-width:992px){',
    // The filters stay in view on a computer while the list scrolls
    // (design A, Jonathan, 6 Dec 2026): every chip and the row under
    // them. At the top of the page they look as before; once stuck they
    // get a white band and a soft line so the cards pass under them.
    ' .nwl-flt{position:sticky;top:var(--nwl-nav,0px);z-index:40;background:#fff;margin:-10px -12px 0;padding:10px 12px 0}',
    ' .nwl-flt.stuck{border-bottom:1px solid var(--b);box-shadow:0 6px 10px -8px rgba(31,35,40,.25)}',
    ' .nwl-flt.compact .nwl-fp{display:none;position:absolute;left:12px;top:100%;width:min(780px,calc(100% - 24px));margin-top:6px;background:#fff;border:1px solid var(--b);border-radius:8px;box-shadow:0 10px 30px rgba(31,35,40,.18);padding:14px 14px 4px;max-height:calc(100vh - var(--nwl-nav,0px) - 110px);overflow:auto}',
    ' .nwl-flt.compact.open .nwl-fp{display:block}',
    ' .nwl-flt.compact .nwl-bar{margin-bottom:10px;flex-wrap:nowrap}',
    ' .nwl-flt.compact .nwl-count{min-width:0;overflow:hidden;white-space:nowrap;text-overflow:ellipsis}',
    ' .nwl-flt.compact .nwl-q{width:min(200px,14vw)}',
    ' .nwl-flt.compact .nwl-cb{display:inline-flex}',
    ' html.nwl-on .hero_section .page-padding-4,html.nwl-on .hero_section_coworking .page_padding_coworking,html.nwl-on .coworking_hero_section .page-padding-4{padding-left:0!important;padding-right:0!important}',
    ' .nwl-fab{display:none!important}',
    ' .nwl-grid{gap:28px 20px}',
    // Default view: two cards side by side, each no wider than the one
    // card of the expanded map (320px), so they are not too big; the map
    // takes the rest (Leonie, via Jonathan, 7 Dec 2026). On narrower
    // screens the list keeps its old share (64% less the gap).
    ' .nwl-m-normal .nwl-body{grid-template-columns:min(660px,calc(64% - 24px)) minmax(0,1fr)}',
    ' .nwl-m-normal .nwl-grid{grid-template-columns:repeat(2,minmax(0,1fr))}',
    ' .nwl-m-big .nwl-body{grid-template-columns:320px minmax(0,1fr)}',
    ' .nwl-m-big .nwl-grid{grid-template-columns:minmax(0,1fr)}',
    // Expanded map, one column of cards: the tall banner would be three
    // cards high at full width, so it sits centred in a tile of its own
    // with the same border as the cards.
    // Expanded map, one column: the tall banner is centred in a light
    // tile the width of the cards, or it would run three cards high.

    ' .nwl-m-off .nwl-grid,.nwl-nomap .nwl-grid{grid-template-columns:repeat(3,minmax(0,1fr))!important}',
    ' .nwl-m-off .nwl-body,.nwl-nomap .nwl-body{grid-template-columns:minmax(0,1fr)!important}',
    ' .nwl-m-normal .nwl-mapcol,.nwl-m-big .nwl-mapcol{display:block;position:sticky;top:var(--nwl-top,76px);height:calc(100vh - var(--nwl-top,76px) - 16px);min-height:360px}',
    ' .nwl-nomap .nwl-mapcol{display:none!important}',
    ' .nwl-m-off:not(.nwl-nomap) .nwl-show{display:inline-flex}',
    '}',
    '@media (min-width:1200px){',
    // One fewer column than before, so cards are about as wide as on
    // the old Webflow page (Jonathan, 2 Dec 2026).
    ' .nwl-m-off .nwl-grid,.nwl-nomap .nwl-grid{grid-template-columns:repeat(4,minmax(0,1fr))!important}',
    '}',
    // The phone's small map (design A, 8 Dec 2026).
    '.nwl-prev{position:relative;display:block;grid-column:1/-1;width:100%;height:150px;margin:0;padding:0;border:1px solid var(--b);border-radius:8px;overflow:hidden;background:#EEF0EA;cursor:pointer;-webkit-tap-highlight-color:transparent}',
    '.nwl-prev.nwl-pfew{height:100px}',
    '.nwl-prev:focus-visible{outline:2px solid var(--r);outline-offset:2px}',
    '.nwl-pmap{position:absolute;inset:0;z-index:0;pointer-events:none}',
    '.nwl-pmap .leaflet-control-attribution{font-size:9px;line-height:1.3;padding:0 4px;background:rgba(255,255,255,.75);pointer-events:auto}',
    '.nwl-pcap{position:absolute;left:8px;bottom:8px;z-index:500;background:#fff;color:var(--d);border-radius:8px;padding:6px 8px;font:500 12px/1 Roboto,system-ui,sans-serif;box-shadow:0 1px 4px rgba(0,0,0,.2)}',
    '.nwl-pgo{position:absolute;right:8px;bottom:8px;z-index:500;display:inline-flex;align-items:center;gap:6px;background:#FF444F;color:#fff;border-radius:8px;padding:9px 12px;font:500 14px/1 Roboto,system-ui,sans-serif;box-shadow:0 2px 8px rgba(0,0,0,.25)}',
    '.nwl-pgo svg{width:16px;height:16px}',
    '.nwl-prev:active .nwl-pgo{background:#E63B45}',
    // Smaller dots, so a busy area still reads as a map.
    '.nwl-prev .nwl-pin i{width:14px;height:14px;margin:4px;border-width:2px}',
    // Coliving: its own box, and white pins with a red bed.
    '.nwl-homes{grid-column:1/-1;min-width:0;background:#F7F8FA;border:1px solid var(--b);border-radius:8px;padding:22px 20px 20px}',
    '.nwl-homes h2{margin:0 0 4px;font:700 22px/1.3 Roboto,system-ui,sans-serif;color:var(--d)}',
    'a.nwl-hall{display:inline-block!important;text-decoration:none}',
    '.nwl-homes .nwl-hx{display:none}.nwl-homes.all .nwl-hx{display:flex}.nwl-hall{display:block;margin:18px 0 0;padding:11px 18px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:500 15px/1.3 Roboto,system-ui,sans-serif;cursor:pointer}.nwl-hall:hover{border-color:var(--d)}.nwl-homes.all .nwl-hall{display:none}',
    '.nwl-homes p{margin:0 0 16px;font-size:15px;line-height:1.5;color:var(--g)}',
    '.nwl-hrow{display:grid;grid-template-columns:repeat(auto-fill,minmax(max(230px,calc((100% - 60px) / 4)),1fr));gap:16px 20px}.nwl-home .nwl-type,.nwl-hpop .nwl-type{margin-top:0}',
    '.nwl-home{display:flex;flex-direction:column;min-width:0;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);text-decoration:none;padding:12px 12px 14px;transition:box-shadow .15s ease,border-color .15s ease}',
    '.nwl-home:hover{border-color:#C9CED4;box-shadow:0 6px 20px rgba(31,35,40,.1)}.nwl-home:hover .nwl-hn,.nwl-hpop:hover .nwl-hn{color:var(--r)}',
    '.nwl-hph{aspect-ratio:4/3;border-radius:8px;overflow:hidden;background:#EEF0F2;margin:0 0 12px}.nwl-hph img{width:100%;height:100%;object-fit:cover;display:block}',
    '.nwl-hn{margin:2px 0 8px;font:500 17px/1.3 Roboto,system-ui,sans-serif}',
    '.nwl-hf{display:flex;align-items:center;gap:8px;margin:0 0 6px;font-size:14px;line-height:1.35;color:#444B53}.nwl-hf .nwl-i{color:#FF444F}',
    '.nwl-hp{margin:4px 0 0;font-size:13px;line-height:1.4;color:#5B6470}.nwl-hp b{font-size:17px;font-weight:700;color:#2C2C2C}',
    '.nwl-hpin{display:flex!important;align-items:center;justify-content:center;background:#fff;border:2px solid #FF444F;border-radius:8px;color:#FF444F;box-shadow:0 1px 4px rgba(0,0,0,.35)}.nwl-hpin:hover{background:#FFF1F2}',
    '.nwl-hpin.pm{background:#054a58;border-color:#fff;color:#fff}.nwl-hpin.pm:hover{background:#054a58}.nwl-home.pm{border-color:#054a58!important;box-shadow:inset 0 0 0 1px #054a58}.nwl-hph{position:relative}.nwl-hpt{position:absolute;left:8px;top:8px;padding:6px 9px;border-radius:8px;background:#054a58;color:#fff;font:500 12px/1 Roboto,system-ui,sans-serif}',
    '.nwl-hpin.sm .nwl-i{width:12px;height:12px}',
    '.nwl-hpop{display:block;width:264px;padding:10px 10px 12px;color:#2C2C2C!important;text-decoration:none;font-family:Roboto,system-ui,sans-serif}.nwl-hpop .nwl-hph{aspect-ratio:16/9}',
    '.nwl-hkey .nwl-i{color:#FF444F;width:14px;height:14px}',
    '@media (max-width:599px){.nwl-homes{padding:18px 0 16px 14px}.nwl-homes h2{font-size:19px}.nwl-homes p{padding-right:14px;font-size:14px}.nwl-hrow{display:flex;gap:12px;overflow-x:auto;scroll-snap-type:x proximity;padding:0 14px 4px 0;-webkit-overflow-scrolling:touch;scrollbar-width:none}.nwl-hrow::-webkit-scrollbar{display:none}.nwl-home{flex:0 0 264px;scroll-snap-align:start}.nwl-home:only-child{flex:1 1 auto}}',
    '.nwl-prev[hidden]{display:none!important}',
    '@media (min-width:992px){.nwl-prev{display:none!important}}'
  ].join('\n');

  // ---------------------------------------------------------------- the map
  function wantMap() {
    if (map || mapLoading || !DATA || !hasPins()) return;
    if (wide() ? S.map === 'off' : !S.sheet) return;
    if (!mapWanted && wide() && 'IntersectionObserver' in window) {
      // On a computer the map loads when its box comes on screen.
      mapWanted = true;
      var io = new IntersectionObserver(function (es) {
        if (es.some(function (e) { return e.isIntersecting; })) { io.disconnect(); loadLeaflet(); }
      });
      io.observe(root.querySelector('.nwl-mapcol'));
      return;
    }
    if (!wide() || !('IntersectionObserver' in window)) loadLeaflet();
  }
  function loadLeaflet() {
    if (map || mapLoading) return;
    mapLoading = true;
    withL(function () { try { initMap(); } catch (e) { mapLoading = false; } },
      function () { mapLoading = false; root.classList.add('nwl-nomap'); fab.hidden = true; });
  }
  // Leaflet, fetched once for the map and the phone's small map alike.
  var LQ = null;
  function withL(ok, fail) {
    if (window.L && window.L.map) { ok(); return; }
    if (LQ) { LQ.push([ok, fail]); return; }
    LQ = [[ok, fail]];
    var l = document.createElement('link');
    l.rel = 'stylesheet'; l.href = LEAFLET + '.css';
    l.onload = function () { if (map) map.invalidateSize(); if (pmap) { pmap.invalidateSize(); prevPins(); } };
    document.head.appendChild(l);
    var s = document.createElement('script');
    s.src = LEAFLET + '.js';
    function done(i) { var q = LQ || []; LQ = null; q.forEach(function (f) { try { if (f[i]) f[i](); } catch (e) {} }); }
    s.onload = function () { done(0); };
    s.onerror = function () { done(1); };
    document.head.appendChild(s);
  }
  // The Map button floats only when the small map is not on screen.
  function fabSync() {
    if (!fab) return;
    fab.hidden = !!S.sheet || !hasPins() || root.classList.contains('nwl-nomap') || (prevSeen && prev && !prev.hidden);
  }

  // -------------------------------------------- the phone's small map
  // A strip under the filters: the spaces on a still map, the fastest
  // Wi-Fi (or cheapest cappuccino) written on the pins that have room,
  // and "Open map". A tap anywhere on it opens the full map. Phones and
  // tablets only; it follows the filters.
  function prevWant() {
    if (!prev) return;
    var on = (STRIP_LIVE || STRIP_ME) && !wide() && !!DATA && hasPins();
    prev.hidden = !on;
    fabSync();
    if (!on) return;
    prevCap();
    if (pmap) { pmap.invalidateSize(); prevPins(); return; }
    withL(initPrev, function () { prev.hidden = true; fabSync(); });
  }
  function initPrev() {
    var L = window.L;
    if (pmap || !prev) return;
    pmap = L.map(prev.querySelector('.nwl-pmap'), {
      zoomControl: false, attributionControl: true, dragging: false, touchZoom: false, scrollWheelZoom: false,
      doubleClickZoom: false, boxZoom: false, keyboard: false, tap: false, zoomSnap: 0.5, fadeAnimation: false
    });
    pmap.attributionControl.setPrefix(false);
    L.tileLayer(TILES, { maxZoom: 19, attribution: TILES_BY }).addTo(pmap);
    pLayer = L.layerGroup().addTo(pmap);
    prevPins();
  }
  function prevList() {
    var l = shown().filter(function (c) { return pos(c); });
    return l.length ? l : CARDS.filter(function (c) { return pos(c); });
  }
  function prevCap() {
    var cap = prev && prev.querySelector('.nwl-pcap');
    if (!cap) return;
    var n = prevList().length;
    cap.textContent = n + (n === 1 ? ' space' : ' spaces') + ' on the map';
  }
  function prevPins() {
    if (!pmap || !pLayer || !prev || prev.hidden || !prev.parentNode) return;
    pmap.invalidateSize();
    var L = window.L, list = prevList();
    if (!list.length) return;
    var pts = list.map(pos), fp = (!COUNTRY || S.loc !== null) ? core(pts) : pts;
    if (fp.length === 1) pmap.setView(fp[0], 15, { animate: false });
    else pmap.fitBounds(fp, { padding: [22, 22], maxZoom: 16, animate: false });
    pLayer.clearLayers();
    function cut(t) { return t.replace(/&[a-z#0-9]+;/gi, 'x'); }
    // Labels first for the best values, each only where it covers no
    // other label and stays inside the strip; the rest are dots.
    var W = prev.clientWidth, H = prev.clientHeight, taken = [];
    var go = prev.querySelector('.nwl-pgo'), cp = prev.querySelector('.nwl-pcap');
    [go, cp].forEach(function (el) {
      if (!el || !el.offsetWidth) return;
      taken.push([el.offsetLeft - 4, el.offsetTop - 4, el.offsetLeft + el.offsetWidth + 4, el.offsetTop + el.offsetHeight + 4]);
    });
    function val(c) {
      if (S.pin === 'cap') { var k = coffee(c); return k ? -k.n : -Infinity; }
      return c.wifi || -Infinity;
    }
    var order = list.slice().sort(function (a, b) { return val(b) - val(a); });
    var lab = {};
    order.forEach(function (c) {
      var t = pinLabel(c);
      if (!t) return;
      var p = pmap.latLngToContainerPoint(pos(c)), hw = (17 + cut(t).length * 6.7) / 2, hh = 13;
      var r = [p.x - hw, p.y - hh, p.x + hw, p.y + hh];
      if (r[0] < 2 || r[1] < 2 || r[2] > W - 2 || r[3] > H - 2) return;
      var clear = taken.every(function (o) { return !(r[0] < o[2] && r[2] > o[0] && r[1] < o[3] && r[3] > o[1]); });
      if (clear) { taken.push(r); lab[c.slug] = t; }
    });
    list.forEach(function (c) {
      var t = lab[c.slug];
      L.marker(pos(c), {
        icon: L.divIcon({
          className: 'nwl-pin ' + (t ? 'nwl-lab ' : '') + (c.cafe ? 'nwl-pin-f' : 'nwl-pin-c'),
          html: t ? '<b>' + t + '</b>' : '<i></i>', iconSize: t ? [0, 0] : [22, 22], iconAnchor: t ? [0, 0] : [11, 11]
        }),
        interactive: false, keyboard: false, zIndexOffset: t ? 500 : 0
      }).addTo(pLayer);
    });
    homePins(pLayer, true);
  }
  function homeMap() {
    var home = (!wide() && S.sheet) ? sheet.querySelector('.nwl-sh-map') : root.querySelector('.nwl-mapcol');
    if (mapBox.parentNode !== home) home.insertBefore(mapBox, home.firstChild);
    if (map) setTimeout(function () { map.invalidateSize(); }, 30);
  }
  function initMap() {
    var L = window.L;
    homeMap();
    // Half zoom steps when the map fits itself to the spaces, so they fill
    // the frame and more of their labels show (Jonathan, 6 Dec 2026, on
    // Gili Air). The + and - buttons still move a whole step.
    map = L.map(mapEl, { zoomControl: true, attributionControl: true, scrollWheelZoom: true, zoomSnap: 0.5, zoomDelta: 1 });
    // The map box grows and shrinks as the page settles; without this the
    // part added later stays grey (seen on Barcelona, 23 Dec 2026).
    if ('ResizeObserver' in window) {
      var boxT = null;
      new ResizeObserver(function () { clearTimeout(boxT); boxT = setTimeout(function () { if (!map) return; autoUntil = Date.now() + 400; map.invalidateSize({ pan: false }); }, 80); }).observe(mapEl);
    }
    L.tileLayer(TILES, { maxZoom: 19, attribution: TILES_BY }).addTo(map);
    pinLayer = L.layerGroup().addTo(map);
    fit(false);
    map.on('moveend', function () {
      if (Date.now() > autoUntil) userMoved = true;
      if (wide() && S.map !== 'off' && Date.now() - mine < 1500) { mine = 0; userMoved = true; follow(); return; }
      drawPins(false);
    });
    var own = function () { mine = Date.now(); };
    map.on('dragstart drag dragend', own);
    mapEl.addEventListener('wheel', own, { passive: true });
    mapEl.addEventListener('dblclick', own);
    mapEl.addEventListener('keydown', function (e) { if (/^(Arrow|[+=-]$)/.test(e.key)) own(); });
    mapEl.addEventListener('touchmove', function (e) { if (e.touches.length > 1) own(); }, { passive: true });
    [].forEach.call(mapEl.querySelectorAll('.leaflet-control-zoom a'), function (a) { a.addEventListener('click', own, true); });
    map.on('click', function () { choose(null); setHot(null); });
    drawPins(false);
  }
  function fit(anim) {
    if (!map) return;
    var pts = shown().map(pos).filter(Boolean);
    if (!pts.length) pts = CARDS.map(pos).filter(Boolean);
    if (!pts.length) return;
    // A country page opens on every region (Jonathan, 7 Dec 2026: "the
    // map for indonesia is too zoomed in and on bali"): its regions are
    // far apart by nature, so none is left out as a stray. Within one
    // chosen region a stray is still left out, as on region pages.
    if (!COUNTRY || S.loc !== null) pts = core(pts);
    autoUntil = Date.now() + 900;
    if (pts.length === 1) map.setView(pts[0], 15, { animate: !!anim });
    else {
      // When the page opens, the foot of the map is below the screen:
      // the spaces are fitted into the part that can be seen.
      var below = 0;
      try {
        var mr = mapEl.getBoundingClientRect();
        below = Math.max(0, Math.round(mr.bottom - window.innerHeight));
        if (below > mr.height - 200) below = 0;
      } catch (e) {}
      map.fitBounds(pts, { paddingTopLeft: [36, 36], paddingBottomRight: [36, 36 + below], maxZoom: 16, animate: !!anim });
    }
  }
  // One space placed far from the rest (a wrong position in the data)
  // must not zoom the whole map out: the opening view covers the main
  // group, and the stray pin is still there when the map is moved.
  function core(pts) {
    if (pts.length < 4) return pts;
    function med(a) { a = a.slice().sort(function (x, y) { return x - y; }); return a[Math.floor(a.length / 2)]; }
    var la = med(pts.map(function (p) { return p[0]; })), lo = med(pts.map(function (p) { return p[1]; }));
    var k = Math.cos(la * Math.PI / 180);
    var d = pts.map(function (p) { var y = p[0] - la, x = (p[1] - lo) * k; return Math.sqrt(x * x + y * y); });
    var lim = Math.max(4 * med(d), 0.03);
    var keep = pts.filter(function (p, i) { return d[i] <= lim; });
    return keep.length >= 3 ? keep : pts;
  }
  // The part of the map on screen becomes the list. While it holds just the
  // spaces already listed, nothing changes; a chosen area chip is let go.
  function follow() {
    var b = map.getBounds(), was = S.area, loc = S.loc;
    function names(l) { return l.map(function (c) { return c.slug; }).sort().join(); }
    S.area = null;
    var base = names(shown().filter(pos));
    S.area = [b.getSouth(), b.getWest(), b.getNorth(), b.getEast()]; S.loc = null;
    var now = names(shown()), box = S.area; S.area = null;
    if (now === base) S.loc = loc; else if (now !== names(shown().filter(pos))) S.area = box;
    if (!was && !S.area && S.loc === loc) { drawPins(false); return; }
    if (S.area && !was) track('location_search_area', { auto: true, spaces: shown().length });
    front = sel; // the chosen one stays on top
    render(true);
    // Far down the old list: back to the top of the new one.
    var y = grid.getBoundingClientRect().top, t = mapBox.getBoundingClientRect().top;
    if (y < t - 40) window.scrollTo(0, window.pageYOffset + y - t);
  }
  function markSel() {
    [].forEach.call(grid.querySelectorAll('.nwl-card.sel'), function (x) { if (x.getAttribute('data-s') !== sel) x.classList.remove('sel'); });
    var el = sel && grid.querySelector('.nwl-card[data-s="' + sel + '"]');
    if (el) el.classList.add('sel');
    return el;
  }
  // A pin was chosen. A space from outside the list (a smaller pin) joins it.
  function choose(slug) {
    sel = slug;
    var el = markSel();
    if (!slug) { front = null; return; }
    if (!wide() || S.map === 'off') return;
    var r = el && el.getBoundingClientRect(), t = mapBox.getBoundingClientRect().top;
    if (!el) follow();
    else if (r.top < t - 60 || r.top > window.innerHeight - 260) { front = slug; render(true); }
    el = markSel();
    if (!el) return;
    r = el.getBoundingClientRect();
    var near = r.top > -window.innerHeight && r.top < 2 * window.innerHeight;
    setTimeout(function () { el.scrollIntoView({ block: 'nearest', behavior: near ? 'smooth' : 'auto' }); }, 60);
  }
  function unpick() { choose(null); setHot(null); if (popup && map) map.closePopup(popup); popup = null; }
  // Pins for the cards on show, and for every other space on this part
  // of the map (smaller). Pins that would overlap become one bubble
  // with a count; a click on it zooms in.
  // A pin says the space's Wi-Fi speed, the thing only Nomadwise has
  // (Jonathan, 2 Dec 2026). A space without one keeps its plain dot.
  // Where cafes have cappuccino prices a switch on the map lets the
  // pins say those instead; a coworking space then keeps a dot.
  // The best value in a group, under its circle: the fastest Wi-Fi, or
  // the cheapest cappuccino (same currency as the page).
  function cluText(items) {
    if (S.pin === 'cap') {
      var lo = null;
      items.forEach(function (x) { var k = coffee(x.c); if (k && (!lo || k.n < lo.n)) lo = k; });
      return lo ? 'From ' + esc(lo.s) : '';
    }
    var hi = 0;
    items.forEach(function (x) { if (x.c.wifi > hi) hi = x.c.wifi; });
    // Jonathan, 7 Dec 2026: "Up to 106 Mbps", with the unit.
    return hi ? 'Up to ' + mbps(hi) + ' Mbps' : '';
  }
  function pinLabel(c) {
    if (S.pin === 'cap') { var k = coffee(c); return k ? esc(k.s) : ''; }
    return c.wifi ? mbps(c.wifi) + ' Mbps' : '';
  }
  function drawPins(refit) {
    if (!map || !pinLayer) return;
    var L = window.L;
    if (refit && !userMoved && !S.area) fit(true);
    pinLayer.clearLayers();
    PINS = {};
    var list = [], have = {};
    shown().forEach(function (c) { var p = pos(c); if (p) { list.push({ c: c, p: p, out: !!c.out }); have[c.slug] = 1; } });
    var b = map.getBounds().pad(0.15);
    ROWS.forEach(function (r) {
      if (have[r.s] || BY[r.s]) return;
      if (!b.contains([r.a, r.o])) return;
      var c = outCard(r);
      if (match(c)) list.push({ c: c, p: [r.a, r.o], out: true });
    });
    // Pins join one bubble only when their labels would really cover
    // each other (none at street level). Each pin is measured as it
    // will be drawn: a label by the length of its words, a dot as a dot.
    // So short labels (cappuccino prices) and dots sit closer together
    // than long ones, and more of them show (Jonathan, 6 Dec 2026: "the
    // listings are being clustered too soon").
    var z = map.getZoom(), lap = 4, groups = {}, gl = [];
    function cut(t) { return t.replace(/&[a-z#0-9]+;/gi, 'x'); }
    list.forEach(function (it) {
      var pt = map.project(it.p, z), g = null;
      var lb = cut(pinLabel(it.c));
      var w = lb ? 17 + lb.length * 6.7 : 22, h = lb ? 25 : 22;
      if (z < 17) {
        for (var i = 0; i < gl.length; i++) {
          var dx = Math.abs(gl[i].x - pt.x), dy = Math.abs(gl[i].y - pt.y);
          if (dx < (gl[i].w + w) / 2 - lap && dy < (gl[i].h + h) / 2 - lap) { g = gl[i]; break; }
        }
      }
      if (!g) { g = { x: pt.x, y: pt.y, w: w, h: h, items: [] }; gl.push(g); groups[gl.length] = g.items; }
      // A bubble is 34px across: the group keeps at least that size.
      else { g.w = Math.max(g.w, 34); g.h = Math.max(g.h, 34); }
      g.items.push(it);
    });
    // Each circle shows its best value in a small label underneath
    // (design B, 7 Dec 2026), but only where that label has room: it
    // never covers another label or circle, and it never makes pins join
    // a circle. Biggest circles get first claim on the room.
    var taken = [], cluLab = {};
    Object.keys(groups).forEach(function (k) {
      var g = groups[k];
      if (g.length === 1) {
        var lb = cut(pinLabel(g[0].c)), pt = map.project(g[0].p, z);
        var hw = (lb ? 17 + lb.length * 6.7 : 22) / 2, hh = (lb ? 25 : 22) / 2;
        taken.push([pt.x - hw, pt.y - hh, pt.x + hw, pt.y + hh]);
      } else {
        var la = 0, lo = 0;
        g.forEach(function (x) { la += x.p[0]; lo += x.p[1]; });
        var c = map.project([la / g.length, lo / g.length], z);
        g._c = c;
        taken.push([c.x - 17, c.y - 17, c.x + 17, c.y + 17]);
      }
    });
    Object.keys(groups).filter(function (k) { return groups[k].length > 1; })
      .sort(function (a, b) { return groups[b].length - groups[a].length; })
      .forEach(function (k) {
        var g = groups[k], t = cluText(g);
        // Country pages, zoomed out: a group within one region says which
        // ("East Java · Up to 33 Mbps"), so the map reads as regions
        // (Jonathan, 9 Dec 2026).
        if (COUNTRY && S.loc === null && z <= 9) {
          var rn = g[0].c.area || '';
          if (rn && g.every(function (x) { return x.c.area === rn; })) t = esc(rn) + (t ? ' \u00b7 ' + t : '');
        }
        if (!t) return;
        var hw = (14 + cut(t).length * 6) / 2, c = g._c;
        var r = [c.x - hw, c.y + 21, c.x + hw, c.y + 44];
        var clear = taken.every(function (o) { return !(r[0] < o[2] - 2 && r[2] > o[0] + 2 && r[1] < o[3] - 2 && r[3] > o[1] + 2); });
        if (clear) { cluLab[k] = t; taken.push(r); }
      });
    Object.keys(groups).forEach(function (k) {
      var g = groups[k];
      if (g.length === 1) {
        var it = g[0], lab = pinLabel(it.c);
        var mk = L.marker(it.p, {
          icon: L.divIcon({
            className: 'nwl-pin ' + (lab ? 'nwl-lab ' : '') + (it.c.cafe ? 'nwl-pin-f' : 'nwl-pin-c') + (it.out ? ' nwl-pin-out' : '') + (hot === it.c.slug ? ' hot' : ''),
            html: lab ? '<b>' + lab + '</b>' : '<i></i>', iconSize: lab ? [0, 0] : [22, 22], iconAnchor: lab ? [0, 0] : [11, 11]
          }),
          title: it.c.name, keyboard: false, zIndexOffset: it.out ? 0 : 500
        });
        mk.on('click', function () { pinTap(it.c, it.p); });
        mk.on('mouseover', function () { if (wide()) lightCard(it.c.slug, true); });
        mk.on('mouseout', function () { if (wide()) lightCard(it.c.slug, false); });
        mk.addTo(pinLayer);
        PINS[it.c.slug] = mk;
      } else {
        var la = 0, lo = 0;
        g.forEach(function (x) { la += x.p[0]; lo += x.p[1]; });
        var isHot = g.some(function (x) { return x.c.slug === hot; });
        var cm = L.marker([la / g.length, lo / g.length], {
          icon: L.divIcon({ className: 'nwl-clu' + (isHot ? ' hot' : ''), html: '<b>' + g.length + '</b>' + (cluLab[k] ? '<em>' + cluLab[k] + '</em>' : ''), iconSize: [34, 34], iconAnchor: [17, 17] }),
          keyboard: false, zIndexOffset: 800
        });
        cm.on('click', function () {
          userMoved = true; mine = Date.now();
          map.fitBounds(g.map(function (x) { return x.p; }), { padding: [60, 60], maxZoom: 18 });
        });
        cm.addTo(pinLayer);
        g.forEach(function (x) { PINS[x.c.slug] = cm; });
      }
    });
    homePins(pinLayer, false);
  }
  function pinEl(slug) { var m = PINS[slug]; return m && m.getElement ? m.getElement() : null; }
  function setHot(slug) {
    if (hot === slug) return;
    var o = hot && pinEl(hot);
    if (o) o.classList.remove('hot');
    hot = slug;
    var n = slug && pinEl(slug);
    if (n) n.classList.add('hot');
  }
  function lightCard(slug, on) {
    var el = grid.querySelector('.nwl-card[data-s="' + slug + '"]');
    if (el) el.classList.toggle('hot', on);
  }
  function pinTap(c, p) {
    track('location_pin_tap', { slug: c.slug, outside: !!c.out, phone: !wide() });
    setHot(c.slug);
    if (!wide() && S.sheet) {
      var el = strip.querySelector('.nwl-mini[data-s="' + c.slug + '"]');
      if (el) {
        stripQuiet = Date.now() + 700;
        [].forEach.call(strip.querySelectorAll('.hot'), function (x) { x.classList.remove('hot'); });
        el.classList.add('hot');
        strip.scrollTo({ left: el.offsetLeft - (strip.clientWidth - el.offsetWidth) / 2, behavior: 'smooth' });
        return;
      }
    }
    var L = window.L;
    if (popup) map.closePopup(popup);
    popup = L.popup({ closeButton: false, className: 'nwl-pop', offset: [0, -8], autoPanPadding: [16, 60], minWidth: 100, maxWidth: 320 })
      .setLatLng(p).setContent(miniHtml(c, 'nwl-popc'));
    autoUntil = Date.now() + 900;
    popup.openOn(map);
    choose(c.slug);
    setTimeout(function () { var e = popup.getElement(); if (e) wantPhotos(e); }, 300);
  }

  // -------------------------------------------------------------- map sizes
  function setMapSize(to, by) {
    S.map = to;
    try { localStorage.setItem(FEW ? 'nwl_map_few' : 'nwl_map', to); } catch (e) {}
    root.classList.remove('nwl-m-normal', 'nwl-m-big', 'nwl-m-off');
    root.classList.add('nwl-m-' + to);
    var g = mapBox.querySelector('.nwl-grow');
    g.innerHTML = to === 'big' ? ico(I.shrink) + 'Smaller map' : ico(I.grow) + 'Expand map';
    if (to === 'off' && S.area) { S.area = null; }
    if (by) track('location_map_size', { to: to });
    render();
    if (to !== 'off') {
      wantMap();
      if (map) setTimeout(function () { map.invalidateSize(); if (!userMoved) fit(false); }, 60);
    }
  }
  var stripQuiet = 0, stripT = 0;
  function openSheet(v, from) {
    S.sheet = v;
    sheet.hidden = !v;
    fabSync();
    document.documentElement.style.overflow = v ? 'hidden' : '';
    if (v) {
      track('location_map_open', { from: from || 'button' });
      if (map) { homeMap(); setTimeout(function () { map.invalidateSize(); if (!userMoved) fit(false); }, 80); }
      else homeMapLater();
    } else if (map && wide()) homeMap();
  }
  function homeMapLater() {
    var home = sheet.querySelector('.nwl-sh-map');
    if (mapBox.parentNode !== home) home.insertBefore(mapBox, home.firstChild);
    loadLeaflet();
  }

  function countAreas() {
    if (!GROUP) return;
    var cnt0 = {};
    CARDS.forEach(function (c) { if (c.area) cnt0[c.area] = (cnt0[c.area] || 0) + 1; });
    AREAS = Object.keys(cnt0).map(function (k) { return { name: k, n: cnt0[k] }; })
      .sort(function (a, b) { return b.n - a.n || (a.name < b.name ? -1 : 1); });
  }
  // ------------------------------------------------------------------ build
  function build() {
    var filters = COUNTRY ? (document.querySelector('.coworking_filters_container') || document.querySelector('.filters_container')) : document.querySelector('.filters_container');
    var first = document.querySelector(COUNTRY ? '.w-dyn-item a[href*="/coworking/"]' : '.w-dyn-item a.card-wrapper[href*="/coworking/"]');
    var nearBlock = NEAR ? emptyBlock() : null;
    if (!filters || (!first && !nearBlock)) return false;
    CARDS = PRE || readCards();
    if (COUNTRY && !CARDS.length) return false;
    countAreas();
    // A page with one, two or three spaces opens with the expanded map, so the
    // map and the nearby pins fill the page (Jonathan, 2 Dec 2026). A visitor's
    // own choice on these small pages is remembered apart from the big pages.
    FEW = CARDS.length > 0 && CARDS.length < 4;
    if (FEW) {
      S.map = 'big';
      try { var sf = localStorage.getItem('nwl_map_few'); if (sf === 'big' || sf === 'off' || sf === 'normal') S.map = sf; } catch (e) {}
    }
    if (!CARDS.length) return false;
    CARDS.forEach(function (c) { BY[c.slug] = c; });
    CHIPS = readChips();

    // The old block that holds the list: the sibling of the chips row
    // that contains the cards.
    var block = first || nearBlock;
    while (block && block.parentNode !== filters.parentNode) block = block.parentNode;
    if (!block) return false;

    // Banners, as the page shows them today.
    function ad(host) {
      return [].filter.call(block.querySelectorAll('a[href*="' + host + '"]'), function (x) {
        return x.querySelector('img') && !x.closest('.w-condition-invisible') && !x.closest('.w-dyn-item .card-wrapper');
      })[0] || null;
    }
    // Ubigi first (after the fourth space), then SafetyWing, where their
    // banners sat; "Where to stay" follows.
    TILE = [];
    ['ubigi', 'safetywing'].forEach(function (k) { var a = ad(k); if (a) TILE.push(tile(k, a)); });
    [1500, 4000].forEach(function (ms) {
      setTimeout(function () { var had = TILE.length; stayTile(); if (TILE.length !== had) placeTiles(shownN); }, ms);
    });

    var st = document.createElement('style');
    st.id = 'nwl-css';
    st.textContent = CSS;
    document.head.appendChild(st);

    root = document.createElement('div');
    root.id = 'nwl';
    root.className = 'nwl nwl-nomap nwl-m-' + S.map;
    root.innerHTML =
      '<div class="nwl-flt"><div class="nwl-fp">' + (GROUP ? '<div class="nwl-areas" role="group" aria-label="' + (COUNTRY ? 'Regions' : 'Areas') + '"></div>' : '') +
      '<div class="nwl-chips" role="group" aria-label="Filters"></div></div>' +
      '<div class="nwl-bar">' + (GROUP ? '<button type="button" class="nwl-cb nwl-cba" aria-expanded="false"></button>' : '') +
      '<button type="button" class="nwl-cb nwl-cbf" aria-expanded="false">Filters<span class="nwl-cbn"></span></button>' +
      '<div class="nwl-count"></div>' +
      '<div class="nwl-capw" hidden><button type="button" class="nwl-cap" aria-haspopup="true"></button>' +
      '<div class="nwl-capp" hidden><div class="nwl-capr"><span>Cappuccino up to</span><b class="nwl-capv"></b></div>' +
      '<input type="range" class="nwl-capi" aria-label="Highest cappuccino price">' +
      '<div class="nwl-cape"><span></span><span></span></div>' +
      '<p>Prices are for a cappuccino, before tax, as each cafe lists it. Coworking spaces stay in the list.</p></div></div>' +
      '<select class="nwl-sort nwl-at" aria-label="Opening times" hidden><option value="">Opening times</option><optgroup label="Early"><option value="f300">Open from 5am</option><option value="f360">Open from 6am</option><option value="f420">Open from 7am</option><option value="f480">Open from 8am</option><option value="f540">Open from 9am</option><option value="f600">Open from 10am</option></optgroup><optgroup label="Late"><option value="u1200">Open until 8pm</option><option value="u1260">Open until 9pm</option><option value="u1320">Open until 10pm</option><option value="u1380">Open until 11pm</option><option value="u1440">Open until midnight</option></optgroup></select>' +
      '<select class="nwl-sort nwl-by" aria-label="Sort by"><option value="">Sort by</option><option value="wifi">WiFi (Highest)</option>' +
      '<option value="rating">Rating (Highest)</option><option value="reviews">Reviews (Highest)</option>' +
      '<option value="early">Opens earliest</option><option value="late">Closes latest</option>' +
      '<option value="az">Name (A/Z)</option><option value="za">Name (Z/A)</option></select>' +
      '<div class="nwl-qw">' + ico(I.search) + '<input class="nwl-q" type="search" placeholder="Search..." aria-label="Search" autocomplete="off"></div>' +
      '<button type="button" class="nwl-btn nwl-show">' + ico(I.map) + 'Show map</button></div></div>' +
      '<p class="nwl-note" hidden></p>' +
      '<div class="nwl-body"><div class="nwl-grid"></div><aside class="nwl-mapcol" aria-label="Map"></aside></div>' +
      '<div class="nwl-about"></div>';
    grid = root.querySelector('.nwl-grid');

    prev = document.createElement('div');
    prev.className = 'nwl-prev' + (FEW ? ' nwl-pfew' : '');
    prev.hidden = true;
    prev.setAttribute('role', 'button');
    prev.setAttribute('tabindex', '0');
    prev.setAttribute('aria-label', 'Open the map');
    prev.innerHTML = '<div class="nwl-pmap" aria-hidden="true"></div><span class="nwl-pcap"></span><span class="nwl-pgo" aria-hidden="true">' + ico(I.map) + 'Open map</span>';
    // Placed in the list by placePrev() on each render.

    mapBox = document.createElement('div');
    mapBox.className = 'nwl-mapbox';
    mapBox.innerHTML = '<div class="nwl-map"></div>' +
      '<div class="nwl-mbtns"><button type="button" class="nwl-mb nwl-grow"></button>' +
      '<button type="button" class="nwl-mb nwl-hide">' + ico(I.x) + 'Hide map</button></div>' +
      '<div class="nwl-mbar"><span class="nwl-hint">Move the map to see spaces in that area</span><div class="nwl-psw" hidden role="group" aria-label="What the pins show"><span class="nwl-pl">Pins show</span>' +
      '<span class="nwl-seg"><button type="button" data-p="wifi" class="on">WiFi<em> speed</em></button><button type="button" data-p="cap">Cappuccino</button></span></div>' +
      '<div class="nwl-key"><span><i></i><span class="nwl-kt">Coworking<em> space</em></span></span><span><i class="f"></i>Cafe</span><span class="nwl-hkey" hidden>' + ico(BED) + 'Coliving</span></div></div>';
    mapEl = mapBox.querySelector('.nwl-map');
    root.querySelector('.nwl-mapcol').appendChild(mapBox);

    fab = document.createElement('button');
    fab.type = 'button';
    fab.className = 'nwl-btn nwl-fab';
    fab.hidden = true;
    fab.innerHTML = ico(I.map) + 'Map';

    sheet = document.createElement('div');
    sheet.className = 'nwl-sheet';
    sheet.hidden = true;
    sheet.setAttribute('role', 'dialog');
    sheet.setAttribute('aria-label', 'Map');
    sheet.innerHTML = '<div class="nwl-sh-top"><button type="button" class="nwl-x" aria-label="Close map">' + ico(I.x) + '</button>' +
      '<div class="nwl-chips" role="group" aria-label="Filters"></div></div>' +
      '<div class="nwl-sh-map"><div class="nwl-strip"></div></div>';
    strip = sheet.querySelector('.nwl-strip');

    // In: our page before the old chips row; the old rows hidden.
    filters.parentNode.insertBefore(root, filters);
    oldNodes = [filters, block].concat([].slice.call(document.querySelectorAll('.sort_wrapper-container')));
    // Region pages: the old row of area chips in the heading goes; ours
    // sits on top of the filters.
    if (REGION) oldNodes = oldNodes.concat([].slice.call(document.querySelectorAll('.location_filters_container')));
    // Country pages: the old region row and the page's other filter
    // blocks go; ours sit on top of the list.
    if (COUNTRY) oldNodes = oldNodes.concat([].slice.call(document.querySelectorAll('.filters_container,.filters_container_region,.location_filters_container')));
    oldNodes.forEach(function (n) { n.setAttribute('data-nwl-old', '1'); });
    document.body.appendChild(fab);
    document.body.appendChild(sheet);

    // "A little bit about <place>" moves under the grid, words untouched.
    var h2 = block.querySelector('h2.h2_header_description') || block.querySelector('h2');
    var about = h2 ? (h2.closest('.div-block-182') || h2.parentNode) : null;
    if (about && about !== block && block.contains(about)) {
      aboutHome = { el: about, parent: about.parentNode, next: about.nextSibling };
      root.querySelector('.nwl-about').appendChild(about);
    }

    // The heading lines up with the wider page on a computer.
    // The menu is .nwh since 17 Dec 2026. The old bar around it is still
    // in the page with no height, so measuring that one slid the filters
    // up behind the menu (Leonie, 28 Dec 2026).
    var nav = document.querySelector('.nwh') || document.querySelector('.navbar-2,.w-nav');
    if (nav && /fixed|sticky/.test(getComputedStyle(nav).position)) root.style.setProperty('--nwl-top', (nav.offsetHeight + 16) + 'px');
    stickFilters(nav && /fixed|sticky/.test(getComputedStyle(nav).position) ? nav : null);

    document.documentElement.classList.add('nwl-on');
    widen();
    wire();
    setMapSize(S.map, false);
    return true;
  }
  // Sticky filters on a computer: they sit under the menu bar, and the
  // map sits under them, so a chip clicked further down the list still
  // updates the map in view. The map's top follows the filters' height
  // (the chips can wrap onto two or three lines).
  function openPanel(v) {
    var flt = root && root.querySelector('.nwl-flt');
    if (!flt) return;
    v = !!v && flt.classList.contains('compact');
    flt.classList.toggle('open', v);
    [].forEach.call(flt.querySelectorAll('.nwl-cb'), function (b) { b.setAttribute('aria-expanded', String(v)); });
  }
  function stickFilters(nav) {
    var flt = root.querySelector('.nwl-flt');
    if (!flt) return;
    var navH = 0, raf = 0;
    function size() {
      navH = nav ? Math.floor(nav.getBoundingClientRect().height) : 0;
      root.style.setProperty('--nwl-nav', navH + 'px');
      if (wide()) root.style.setProperty('--nwl-top', (navH + flt.offsetHeight + 12) + 'px');
      else if (nav) root.style.setProperty('--nwl-top', (navH + 16) + 'px');
      stuck();
    }
    // Once scrolled further, the filters fold into one row (design B,
    // Jonathan, 7 Dec 2026: the sticky block "is taking up too much of
    // the fold"): area and Filters buttons open the chips in a panel.
    // The fold waits until the full block's extra height has scrolled
    // by, and keeps that space in the page, so nothing jumps.
    var fullH = 0, compH = 66;
    function stuck() {
      raf = 0;
      var top = root.getBoundingClientRect().top;
      var on = wide() && top < navH - 1;
      if (flt.classList.contains('stuck') !== on) flt.classList.toggle('stuck', on);
      var isC = flt.classList.contains('compact');
      if (!isC) fullH = flt.offsetHeight;
      var extra = Math.max(0, fullH - compH);
      var c = on && extra > 24 && top < navH - 1 - extra;
      if (c !== isC) {
        flt.classList.toggle('compact', c);
        if (c) { compH = flt.offsetHeight; flt.style.marginBottom = Math.max(0, fullH - compH) + 'px'; }
        else { flt.style.marginBottom = ''; openPanel(false); }
      }
    }
    window.addEventListener('scroll', function () { if (!raf) raf = requestAnimationFrame(stuck); }, { passive: true });
    window.addEventListener('resize', size);
    try { new ResizeObserver(size).observe(flt); } catch (e) {}
    size();
  }
  // Our page takes the exact width of the heading's box above it.
  function widen() {
    var h1 = document.querySelector('.hero_section h1') || document.querySelector('h1');
    var box = document.querySelector('.hero_container') || (h1 && h1.closest('[class*="container"]'));
    var w = box ? Math.round(box.getBoundingClientRect().width) : 0;
    if (w > 600) root.style.setProperty('--nwl-w', w + 'px');
  }

  function wire() {
    function chipClick(e) {
      var b = e.target.closest('.nwl-chip');
      if (!b) return;
      var k = b.getAttribute('data-k');
      if (S.chips[k]) delete S.chips[k]; else S.chips[k] = 1;
      track('location_filter', { chip: k, on: !!S.chips[k], in_map: !!b.closest('.nwl-sheet') });
      var sl = b.parentNode.scrollLeft, par = b.parentNode;
      render();
      par.scrollLeft = sl;
    }
    root.addEventListener('click', function (e) {
      var rm = e.target.closest('.nwl-rm');
      if (rm) {
        var what = rm.getAttribute('data-rm');
        if (what === 'chip') delete S.chips[rm.getAttribute('data-k')];
        else if (what === 'q') { S.q = ''; root.querySelector('.nwl-q').value = ''; }
        else if (what === 'at') { S.at = null; var a0 = root.querySelector('.nwl-at'); a0.value = ''; a0.classList.remove('on'); }
        else if (what === 'cap') { S.cap = null; showCap(); }
        track('location_filter_removed', { what: what });
        render();
        return;
      }
      if (e.target.closest('.nwl-cb')) {
        var fl = root.querySelector('.nwl-flt');
        openPanel(!fl.classList.contains('open'));
        track('location_filters_panel', { open: fl.classList.contains('open') });
        return;
      }
      var ac = e.target.closest('.nwl-ach');
      if (ac) {
        if (ac.classList.contains('nwl-amore')) {
          aAll = !aAll;
          root.querySelector('.nwl-areas').classList.toggle('all', aAll);
          ac.textContent = aAll ? 'Fewer areas' : '+' + (AREAS.length - AMAX) + ' more';
          return;
        }
        var an = ac.getAttribute('data-a');
        S.loc = !an || S.loc === an ? null : an;
        unpick(); S.area = null; userMoved = false;
        track('location_area', { area: S.loc || 'all' });
        render();
        openPanel(false);
        return;
      }
      chipClick(e);
      var capp = root.querySelector('.nwl-capp');
      if (e.target.closest('.nwl-cap')) capp.hidden = !capp.hidden;
      if (e.target.closest('.nwl-clear')) {
        S.chips = {}; S.q = ''; S.at = null; S.cap = null; showCap();
        root.querySelector('.nwl-q').value = '';
        var at = root.querySelector('.nwl-at');
        at.value = ''; at.classList.remove('on');
        render();
      }
      if (e.target.closest('.nwl-back')) { unpick(); S.area = null; userMoved = false; render(); }
      if (e.target.closest('.nwl-show')) setMapSize('normal', true);
      var card = e.target.closest('.nwl-card');
      var pt = e.target.closest ? e.target.closest('.nwl-pt') : null;
      if (pt) track('location_partner_click', { partner: pt.getAttribute('data-pt'), pos: +pt.getAttribute('data-pos') || null, order: PT_SWAP ? 'stay-first' : 'safetywing-first' });
      if (card) track('location_card_click', { slug: card.getAttribute('data-s'), position: +card.getAttribute('data-n') + 1, from: 'grid', map: wide() ? S.map : 'phone' });
    });
    sheet.addEventListener('click', function (e) {
      chipClick(e);
      if (e.target.closest('.nwl-x')) openSheet(false);
      var mini = e.target.closest('.nwl-strip .nwl-mini');
      if (mini) track('location_card_click', { slug: mini.getAttribute('data-s'), from: 'phone-map' });
    });
    mapBox.addEventListener('click', function (e) {
      var pb = e.target.closest('.nwl-psw button');
      if (pb) {
        S.pin = pb.getAttribute('data-p') === 'cap' ? 'cap' : 'wifi';
        try { sessionStorage.setItem('nwl_pin', S.pin); } catch (x) {}
        showCap();
        drawPins(false);
        track('location_pins', { show: S.pin });
        return;
      }
      if (e.target.closest('.nwl-grow')) setMapSize(S.map === 'big' ? 'normal' : 'big', true);
      else if (e.target.closest('.nwl-hide')) setMapSize('off', true);
      var pc = e.target.closest('.nwl-popc');
      if (pc) track('location_card_click', { slug: pc.getAttribute('data-s'), from: 'map' });
    });
    fab.addEventListener('click', function () { openSheet(true); });
    prev.addEventListener('click', function (e) {
      if (e.target.closest && e.target.closest('a')) return;
      openSheet(true, 'preview');
    });
    prev.addEventListener('keydown', function (e) {
      if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openSheet(true, 'preview'); }
    });
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(function (es) {
        prevSeen = es[es.length - 1].isIntersecting;
        fabSync();
      }, { threshold: 0 }).observe(prev);
    }
    var capi = root.querySelector('.nwl-capi'), capT = null, capR = null;
    capi.addEventListener('change', function () { clearTimeout(capR); render(true); });
    capi.addEventListener('input', function () {
      if (!CAP) return;
      var v = Math.round(+this.value * 100) / 100;
      v = v >= CAP.hi ? null : v;
      if (v === S.cap) return;
      S.cap = v;
      showCap();
      clearTimeout(capR);
      capR = setTimeout(function () { render(true); }, 140);
      clearTimeout(capT);
      capT = setTimeout(function () { track('location_cappuccino', { max: S.cap === null ? 'any' : S.cap, currency: CAP.cur }); }, 900);
    });
    document.addEventListener('pointerdown', function (e) {
      if (!e.target.closest('.nwl-flt')) openPanel(false);
      var pp = root.querySelector('.nwl-capp');
      if (pp && !pp.hidden && !e.target.closest('.nwl-capw')) pp.hidden = true;
    });
    root.querySelector('.nwl-by').addEventListener('change', function () { S.sort = this.value; track('location_sort', { by: S.sort }); render(); });
    root.querySelector('.nwl-at').addEventListener('change', function () {
      var v = this.value;
      S.at = v === '' ? null : { m: v.charAt(0), t: +v.slice(1) };
      this.classList.toggle('on', S.at !== null);
      track('location_open_at', { time: S.at ? clock(S.at.t) : '', kind: S.at ? (S.at.m === 'f' ? 'from' : 'until') : '' });
      render();
    });
    var q = root.querySelector('.nwl-q'), qt = 0, lt = 0, lastLog = '';
    // Every search is kept (migration 417, Jonathan, 21 Dec 2026): once
    // the visitor stops typing for a moment, or presses Enter, with how
    // many spaces it found. Not every letter, and the same words once.
    function logQ(now) {
      clearTimeout(lt);
      var v = clean(q.value);
      if (v.length < 2 || v.toLowerCase() === lastLog) return;
      lt = setTimeout(function () {
        if (clean(q.value) !== v) return;
        lastLog = v.toLowerCase();
        var n = shown().length;
        track('location_search', { q: v, results: n, empty_area: !!NEAR });
        rpc('page_search_log', { p_kind: REGION ? 'region' : COUNTRY ? 'country' : 'location', p_slug: LOC, p_q: v, p_results: n, p_empty: !!NEAR });
      }, now ? 0 : 1500);
    }
    q.addEventListener('input', function () {
      clearTimeout(qt);
      qt = setTimeout(function () { S.q = clean(q.value).toLowerCase(); render(); }, 120);
      logQ(false);
    });
    // The whole page sits inside a Webflow form: Enter must not send it.
    q.addEventListener('keydown', function (e) {
      if (e.key !== 'Enter') return;
      e.preventDefault();
      clearTimeout(qt);
      S.q = clean(q.value).toLowerCase();
      render();
      logQ(true);
      q.blur();
    });
    // Hover a card: its pin lights.
    grid.addEventListener('mouseover', function (e) { var c = e.target.closest('.nwl-card'); if (c) setHot(c.getAttribute('data-s')); });
    grid.addEventListener('mouseleave', function () { setHot(sel); });
    // Swipe the cards on the phone map: the map follows.
    strip.addEventListener('scroll', function () {
      clearTimeout(stripT);
      stripT = setTimeout(function () {
        if (Date.now() < stripQuiet || !map) return;
        var mid = strip.scrollLeft + strip.clientWidth / 2, best = null, bd = 1e9;
        [].forEach.call(strip.children, function (el) {
          var d = Math.abs(el.offsetLeft + el.offsetWidth / 2 - mid);
          if (d < bd) { bd = d; best = el; }
        });
        if (!best) return;
        [].forEach.call(strip.querySelectorAll('.hot'), function (x) { x.classList.remove('hot'); });
        best.classList.add('hot');
        var slug = best.getAttribute('data-s'), c = BY[slug] || OUT[slug], p = c && pos(c);
        if (p) { autoUntil = Date.now() + 900; map.panTo(p, { animate: true }); setTimeout(function () { setHot(slug); }, 320); }
      }, 140);
    });
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && S.sheet) openSheet(false); });
    var rt = 0, was = wide();
    window.addEventListener('resize', function () {
      clearTimeout(rt);
      rt = setTimeout(function () {
        var now = wide();
        widen();
        placeHomes();
        if (now !== was) {
          was = now;
          if (now && S.sheet) openSheet(false);
          if (map) homeMap();
          wantMap();
          prevWant();
        }
        if (map) map.invalidateSize();
      }, 150);
    });
    // Webflow loads long lists in parts: when more cards arrive, read again.
    var list = oldNodes[1], mt = 0;
    if ('MutationObserver' in window) {
      new MutationObserver(function () {
        clearTimeout(mt);
        mt = setTimeout(function () {
          var again = readCards();
          if (again.length <= CARDS.length) return;
          CARDS = again; BY = {};
          CARDS.forEach(function (c) { BY[c.slug] = c; });
          render();
        }, 400);
      }).observe(list, { childList: true, subtree: true });
    }
  }

  // Everything back as it was.
  function off() {
    try {
      document.documentElement.classList.remove('nwl-on');
      document.documentElement.style.overflow = '';
      oldNodes.forEach(function (n) { n.removeAttribute('data-nwl-old'); });
      if (aboutHome) aboutHome.parent.insertBefore(aboutHome.el, aboutHome.next);
      [root, fab, sheet].forEach(function (n) { if (n && n.parentNode) n.parentNode.removeChild(n); });
    } catch (e) {}
  }

  // ------------------------------------------------ a place with no spaces
  // A city page with no space, and an area page with none within 25 km
  // (Jonathan, 25 Dec 2026, option A of the mock-ups): four good places
  // to go instead, the nearest coliving home and "List your space". All
  // from place_empty (migration 451); with no answer the old page stays.
  function emptyPlace() {
    var gone = false, tm = setTimeout(function () { gone = true; show(); }, 4000);
    rpc('place_empty', { p_kind: REGION ? 'region' : 'location', p_slug: LOC }).then(function (d) {
      if (gone) return;
      clearTimeout(tm);
      try { if (d && d.cities && d.cities.length >= 3) emptyDraw(d); } catch (e) { off(); try { console.error('[nwl]', e); } catch (x) {} }
      show();
    });
  }
  function emptyDraw(d) {
    var host = document.querySelector('.global_padding_coworking') || document.querySelector('.global_padding');
    var block = host && host.querySelector(':scope > .container-14');
    if (!block) return;
    placeName = d.name || '';
    var st = document.createElement('style');
    st.id = 'nwl-css';
    st.textContent = CSS + EMPTY_CSS;
    document.head.appendChild(st);
    function many(n, one, more) { return n ? n + ' ' + (n === 1 ? one : more) : ''; }
    function img(u, alt) { return '<span class="nwe-ph">' + (u ? '<img src="' + esc(String(u).replace(/\/fit\/w_\d+,h_\d+/, '/fit/w_800,h_600')) + '" alt="' + esc(alt) + '" loading="lazy" decoding="async">' : '') + '</span>'; }
    var cities = '<section><h2>Popular places to work' + (d.part ? ' in ' + esc(d.part) : ' from') + '</h2><div class="nwe-g nwe-n' + d.cities.length + '">' +
      d.cities.map(function (c) {
        c.n = c.n.replace(/, [A-Z]{2}$/, '');
        return '<a class="nwe-c" data-e="city" href="/region/' + esc(c.s) + '" data-from="' + esc(c.from || '') + '">' + img(c.ph, 'A place to work in ' + c.n) +
          '<small>' + esc(c.c) + '</small><b>' + esc(c.n) + '</b><span>' +
          [many(c.w, 'coworking space', 'coworking spaces'), many(c.f, 'cafe', 'cafes')].filter(Boolean).join(', ') + '</span></a>';
      }).join('') + '</div></section>';
    var h = d.home, here = h && (h.km <= 15 || h.g === placeName);
    var cur = { EUR: '\u20ac', GBP: '\u00a3', USD: 'US$' };
    var home = h ? '<section><h2>Coliving ' + (here ? 'in ' : 'near ') + esc(placeName) + '</h2><a class="nwe-h" data-e="coliving" href="/coliving/' + esc(h.s) + '">' + img(h.ph, h.n) +
      '<span class="nwe-t"><small>Coliving \u00b7 ' + esc(h.l && h.l !== h.g ? h.l + ', ' + h.g : h.g) + '</small><b>' + esc(h.n) + '</b>' +
      (h.b ? '<span>' + many(h.b, 'bedroom', 'bedrooms') + '</span>' : '') +
      (h.m ? '<span>Minimum stay ' + many(h.m, 'day', 'days') + '</span>' : '') +
      (here ? '' : '<span>About ' + h.km + ' km from ' + esc(placeName) + '</span>') +
      (h.p ? '<span>From <strong>' + esc((cur[h.u] || (h.u || '') + ' ') + Number(h.p).toLocaleString('en-GB')) + '</strong> ' + (h.per === '4 weeks' ? 'for 4 weeks' : 'a ' + esc(h.per || 'month')) + '</span>' : '') +
      '</span></a></section>' : '';
    var own = '<section><h2>Run a space in ' + esc(placeName) + '?</h2><div class="nwe-o"><b>Be the first one listed here</b><span>It\u2019s free, and takes a few minutes.</span>' +
      '<a class="nwe-b" data-e="list" href="https://nomadmaps.io/?claim&amp;from=' + encodeURIComponent(REGION ? '/region' : '/locations') + '" target="_blank" rel="noopener">List your space</a></div></section>';
    var two = '<div class="nwe-r' + (h ? '' : ' nwe-one') + '">' + home + own + '</div>';
    root = document.createElement('div');
    root.id = 'nwl';
    root.className = 'nwl nwe';
    root.innerHTML = '<p class="nwl-note nwl-near"><b>No spaces listed in ' + esc(placeName) + ' yet.</b> ' +
      (here ? 'There is a coliving home here, and these are good places to work from instead.' : 'These are good places to work from instead.') + '</p>' +
      (here ? two + cities : cities + two) + '<div class="nwe-g nwe-n4 nwe-ads"></div><div class="nwl-about"></div>';
    // The page's own partner banners, one card wide, as on other pages.
    ['ubigi', 'safetywing'].forEach(function (k) {
      var a = [].filter.call(block.querySelectorAll('a[href*="' + k + '"]'), function (x) { return x.querySelector('img') && !x.closest('.w-condition-invisible'); })[0];
      if (a) root.querySelector('.nwe-ads').appendChild(tile(k, a));
    });
    oldNodes = [].slice.call(host.querySelectorAll(':scope > .filters_container,:scope > .sort_wrapper-container,:scope > .container-14'))
      .concat([].slice.call(document.querySelectorAll('.location_filters_container')));
    host.insertBefore(root, host.firstChild);
    oldNodes.forEach(function (n) { n.setAttribute('data-nwl-old', '1'); });
    // "A little bit about <place>" keeps its place at the foot, when it has words.
    var h2 = block.querySelector('h2.h2_header_description'), about = h2 ? (h2.closest('.div-block-182') || h2.parentNode) : null;
    if (about && about !== block && block.contains(about) && clean(about.textContent).length > clean(h2.textContent).length + 60) {
      aboutHome = { el: about, parent: about.parentNode, next: about.nextSibling };
      root.querySelector('.nwl-about').appendChild(about);
    }
    document.documentElement.classList.add('nwl-on');
    widen();
    window.addEventListener('resize', widen);
    // A city with no photo kept, or one that is gone: from a space's own page.
    [].forEach.call(root.querySelectorAll('[data-from]'), function (a) {
      var u = a.getAttribute('data-from'), im = a.querySelector('img');
      if (im && !im.__nwe) { im.__nwe = 1; im.addEventListener('error', function () { look(a, u); }); } else look(a, u);
    });
    function look(a, u) {
      if (u) fetch('/coworking/' + u, { credentials: 'same-origin' }).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
        var m = /<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']/i.exec(t) || /<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:image["']/i.exec(t);
        if (m) a.querySelector('.nwe-ph').innerHTML = '<img src="' + esc(m[1].replace(/&amp;/g, '&')) + '" alt="' + esc('A place to work in ' + a.querySelector('b').textContent) + '" decoding="async">';
      }).catch(function () {});
    }
    root.addEventListener('click', function (e) {
      var a = e.target.closest('a');
      if (a) track('location_empty_click', { what: a.getAttribute('data-e') || a.getAttribute('data-pt') || 'other', to: a.getAttribute('data-pt') ? '' : a.getAttribute('href') });
    });
    track('location_empty_view', { cities: d.cities.length, coliving: !!h, phone: !wide() });
  }
  var EMPTY_CSS = [
    '.nwe{padding-top:4px}.nwe section{min-width:0;display:flex;flex-direction:column}.nwe .nwl-note{margin:20px 0 24px}',
    '.nwe h2{font:600 21px/1.3 Roboto,system-ui,sans-serif;color:var(--d);margin:0 0 14px;text-align:left}',
    '.nwe-g{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:20px;margin:0 0 32px}.nwe-g.nwe-n3{grid-template-columns:repeat(3,minmax(0,1fr))}.nwe-ads:empty{display:none}.nwe-ads{align-items:start}',
    '.nwe a.nwe-c,.nwe a.nwe-h{color:var(--d);text-decoration:none;border:1px solid var(--b);border-radius:8px;background:#fff;padding:12px;min-width:0;transition:box-shadow .15s ease,border-color .15s ease}',
    '.nwe a.nwe-c:hover,.nwe a.nwe-h:hover{border-color:#C9CED4;box-shadow:0 6px 20px rgba(31,35,40,.1)}.nwe a.nwe-c:hover b,.nwe a.nwe-h:hover b{color:#FF444F}',
    '.nwe-c{display:flex;flex-direction:column}.nwe-ph{display:block;border-radius:8px;overflow:hidden;background:#EEF0F2;aspect-ratio:3/2}.nwe-n3 .nwe-ph{aspect-ratio:16/9}.nwe-ph img{display:block;width:100%;height:100%;object-fit:cover}',
    '.nwe small{font-size:13px;line-height:1.4;color:var(--g)}.nwe-c small{margin-top:10px}.nwe-c b,.nwe-h b,.nwe-o b{font-weight:600;font-size:17px;line-height:1.35;margin:2px 0 4px}.nwe-c span:last-child,.nwe-t>span{font-size:14px;line-height:1.5}',
    '.nwe-r{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:20px;margin:0 0 32px}.nwe-r.nwe-one{grid-template-columns:minmax(0,1fr)}',
    '.nwe-h{display:grid;grid-template-columns:minmax(0,220px) minmax(0,1fr);gap:16px;align-items:center;flex:1}.nwe-t{display:flex;flex-direction:column;min-width:0}.nwe-t strong{font-weight:600}',
    '.nwe-o{flex:1;border:1px solid var(--b);border-radius:8px;padding:20px;display:flex;flex-direction:column;justify-content:center;align-items:flex-start;font-size:15px}.nwe-o span{color:var(--g)}',
    '.nwe a.nwe-b{display:inline-flex;align-items:center;min-height:44px;margin-top:14px;padding:0 16px;border:1px solid #D9DCE0;border-radius:8px;background:#fff;color:var(--d);font-weight:500;text-decoration:none}.nwe a.nwe-b:hover{border-color:#FF444F;color:#FF444F}',
    '@media(max-width:991px){.nwe-g,.nwe-g.nwe-n3{grid-template-columns:repeat(2,minmax(0,1fr))}}',
    '@media(max-width:767px){.nwe .nwl-note{margin:14px 0 18px}.nwe h2{font-size:18px;margin-bottom:10px}.nwe-g,.nwe-g.nwe-n3{gap:12px;margin-bottom:24px}.nwe a.nwe-c{padding:8px}.nwe-c small{font-size:12px;margin-top:8px}.nwe-c b{font-size:15px;margin:0 0 2px}.nwe-c span:last-child{font-size:12.5px;line-height:1.4}' +
      '.nwe-r{grid-template-columns:minmax(0,1fr);gap:20px;margin-bottom:24px}.nwe-h{grid-template-columns:112px minmax(0,1fr);gap:12px}.nwe-h .nwe-ph{aspect-ratio:1/1}.nwe-t>span{font-size:13px}.nwe-ads{grid-template-columns:minmax(0,1fr)}.nwe-n3 .nwe-c:last-child{grid-column:1/-1}.nwe-n3 .nwe-c:last-child .nwe-ph{aspect-ratio:2/1}}'
  ].join('\n');

  // A region page holds its spaces 24 at a time over several pages
  // (?xxxx_page=2, 3, ...). Every page is read first, eight at a time,
  // so the list, the counts and the map cover the whole region. Gives
  // up after six seconds and goes on with what it has.
  function readAll(done) {
    var first = document.querySelector('.w-dyn-item a.card-wrapper[href*="/coworking/"]');
    var lst = first && first.closest('.w-dyn-list');
    var nx = lst && lst.querySelector('.w-pagination-next');
    var m = nx && /[?&]([a-z0-9]+_page)=(\d+)/i.exec(nx.getAttribute('href') || '');
    var seen = {}, cards = readCards(document, 0, seen), over = false;
    if (!m) return done(cards);
    var key = m[1];
    var tm = setTimeout(function () { over = true; done(cards); }, 6000);
    function batch(from) {
      var ps = [];
      for (var n = from; n < from + 8; n++) {
        ps.push(fetch(location.pathname + '?' + key + '=' + n, { credentials: 'same-origin' })
          .then(function (r) { return r.ok ? r.text() : ''; }).catch(function () { return ''; }));
      }
      Promise.all(ps).then(function (ts) {
        if (over) return;
        var more = false;
        ts.forEach(function (t, i) {
          if (!t) return;
          var d = new DOMParser().parseFromString(t, 'text/html');
          cards = cards.concat(readCards(d, (from + i) * 1000, seen));
          if (i === ts.length - 1) {
            var f2 = d.querySelector('.w-dyn-item a.card-wrapper[href*="/coworking/"]');
            var l2 = f2 && f2.closest('.w-dyn-list');
            more = !!(l2 && l2.querySelector('.w-pagination-next'));
          }
        });
        if (more && from < 40) batch(from + 8);
        else { clearTimeout(tm); over = true; done(cards); }
      }).catch(function () { if (!over) { clearTimeout(tm); over = true; done(cards); } });
    }
    batch(+m[2]);
  }
  function start() {
    if (!SEED_TRIED) {
      SEED_TRIED = true;
      placeJson().then(function (rows) {
        SEED = rows;
        if (rows) {
          DATA = {}; ROWS = [];
          rows.forEach(function (r) {
            if (!r || !r.s || DATA[r.s]) return;
            DATA[r.s] = r;
            if (typeof r.a === 'number' && typeof r.o === 'number') ROWS.push(r);
          });
        }
        start();
      });
      return;
    }
    if (COUNTRY && !PRE) {
      // Country name for "Back to ..." and the empty-list line: from the
      // heading ("... in Indonesia"), else from the address.
      var h1 = document.querySelector('h1'), hm = h1 && /\bin\s+([^,:|]+)\s*$/i.exec(clean(h1.textContent));
      placeName = hm ? hm[1] : LOC.charAt(0).toUpperCase() + LOC.slice(1).replace(/-/g, ' ');
      (SEED ? Promise.resolve({ spaces: SEED }) : spacesJson()).then(function (j) {
        PRE = countryCards((j && j.spaces) || []);
        if (!PRE.length) { show(); return; }
        start();
      }).catch(function () { show(); });
      return;
    }
    if (REGION && !PRE) {
      // A file from the build holds every space of the region, so the page is
      // drawn from the cards already here and its own small file. Before (to 28
      // Dec 2026) every further list page was read first, eight pages of
      // 0.8 MB for Bali, and the old layout showed meanwhile.
      if (!JSON_TRIED && document.querySelector('.w-dyn-item a.card-wrapper[href*="/coworking/"]')) {
        JSON_TRIED = true;
        (SEED ? Promise.resolve({ spaces: SEED }) : spacesJson()).then(function (j) {
          PRE = regionCards((j && j.spaces) || []);
          start();
        }).catch(function () { PRE = null; start(); });
        return;
      }
      // A city with no space listed: places to go instead.
      if (!document.querySelector('.w-dyn-item a.card-wrapper[href*="/coworking/"]') && document.querySelector('.global_padding_coworking > .container-14')) { emptyPlace(); return; }
      try { readAll(function (cards) { PRE = cards; start(); }); }
      catch (e) { show(); }
      return;
    }
    if (!GROUP && !PRE && !NEAR_TRIED && emptyBlock()) {
      NEAR_TRIED = true;
      Promise.all([rpc('page_area_centre', { p_slug: LOC }), spacesJson()]).then(function (res) {
        var c = res[0], j = res[1];
        var cards = c && typeof c.lat === 'number' && typeof c.lng === 'number' ? nearCards((j && j.spaces) || [], c) : [];
        if (!cards.length) { emptyPlace(); return; }
        NEAR = c; placeName = c.name || ''; PRE = cards;
        start();
      }).catch(function () { show(); });
      return;
    }
    try {
      if (window.__nwCrumbRun) window.__nwCrumbRun();
      var drawn = build();
      if (drawn && SEED) {
        apply(SEED);
        // The map keeps its place from the start, so the cards do not go
        // from four in a row to two.
        if (hasPins()) { root.classList.remove('nwl-nomap'); fabSync(); wantMap(); prevWant(); }
      }
      show();
      if (!drawn) return;
      loadData();
      readMore();
      track('location_preview_view', { spaces: CARDS.length, areas: AREAS.length, phone: !wide(), empty_area: !!NEAR });
    } catch (e) {
      off();
      show();
      try { console.error('[nwl]', e); } catch (x) {}
    }
  }
  // The cards are drawn by Webflow's own scripts; give them a moment.
  function ready() {
    var tries = 0;
    (function wait() {
      // Country pages draw from the spaces file and their cards carry
      // another class, so they need not wait.
      // An area with no space has nothing to wait for either.
      if (COUNTRY || document.querySelector('.w-dyn-item a.card-wrapper[href*="/coworking/"]') || emptyBlock() || (REGION && document.querySelector('.global_padding_coworking > .container-14')) || tries++ > 40) start();
      else setTimeout(wait, 100);
    })();
  }
  // As soon as the footer is in, everything above it is: no need to wait for
  // the scripts at the foot of the page, which take a second or more.
  (function parsed() {
    if (document.readyState !== 'loading' || document.querySelector('.footer1_component')) ready();
    else setTimeout(parsed, 40);
  })();
})();
