/* The coliving directory on nomadwise.io (Jonathan, 23 Dec 2026): the front
   page /coliving and a page per place. Places have the same three levels as
   the coworking pages (24 Dec, migration 438): a country (/coliving/spain),
   a region (/coliving/barcelona) and an area (/coliving/barcelona-sant-andreu). Mock-ups approved
   the same day. It looks and works like the
   coworking city pages: the styles below are taken from locations.js.
   Homes, rooms and places come from coliving_dir() (migration 437). */
(function () {
  'use strict';
  if (window.__nwColDir) return; window.__nwColDir = true;
  var D = document, H = D.documentElement, path = (location.pathname || '').toLowerCase().replace(/\/+$/, '');
  var m = /^\/coliving(?:\/([a-z0-9-]+))?$/.exec(path); if (!m) return;
  var SLUG = m[1] || '', FRONT = !SLUG, LV = '';
  var SB = '__NW_SUPABASE_URL__', SBK = '__NW_SUPABASE_KEY__';
  function show() { H.classList.remove('nwcd-pre'); }
  if (SB.indexOf('__') === 0 || SBK.indexOf('__') === 0) return show();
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
  var BED = 'M3 18v-7h18v7M3 14.5h18M6 11V7h12v4', CAL = 'M5 5h14a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1M4 10h16M8 3v4M16 3v4';
  var TILES = 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png?key=cb1_5mz6_1_1ce0423d3ecf8ac7ee9553e2';
  var TILES_BY = '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a> contributors, &copy; <a href="https://carto.com/attributions" target="_blank" rel="noopener">CARTO</a>';
  var LEAFLET = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet';
  var TUB = 'M4 12h16a1 1 0 0 1 1 1v3a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4v-3a1 1 0 0 1 1-1zM6 12V5a2 2 0 0 1 2-2h3v2.25M4 21l1-1.5M20 21l-1-1.5';
  var SUN = 'M12 12m-4 0a4 4 0 1 0 8 0a4 4 0 1 0-8 0M3 12h1M12 3v1M20 12h1M12 20v1M5.6 5.6l.7.7M18.4 5.6l-.7.7M17.7 17.7l.7.7M6.3 17.7l-.7.7';
  var FORK = 'M5 3v6a2.500 2.500 0 0 0 5 0V3M7.500 11.500V21M18 3c-2.200 1.200-3.500 4-3.500 7.500H18M18 3v18', DASH = 'M6 12h12';
  var HOUSE = 'M5 12H3l9-9l9 9h-2M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-7', PAGE = 24, BUNK = 'M4 4v16M20 4v16M4 9h16M4 17h16M7 9V6.5h5V9M7 17v-2.5h5V17';
  var COSTS = false, ALL = [], L_ = [], PL = {}, HERE = null, root, maps = {}, opened = false, AM = 9, shownN = PAGE, busyT = 0;
  // The part of the map the visitor has moved to. Set only by the visitor's own
  // zoom or drag; the list then shows the homes inside it (Jonathan, 26 Dec 2026).
  var AREA_ = null, moved = 0;
  // Homes that are not this page's own: listed and pinned only once the
  // visitor moves the map to them. SEL: the home whose pin was chosen, its
  // card lit and brought into view (Jonathan, 30 Dec 2026).
  // A card that is not on screen moves to the top of the list (TOP1).
  var OUT = [], SEL = null, TOP1 = null, MK = {};
  function pool() { return AREA_ ? L_.concat(OUT) : L_; }
  var S = { loc: null, chips: {}, cap: null, mv: '', sort: '', q: '' };
  function $(i) { return D.getElementById('nwcd-' + i); }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function ico(d, c) { return '<svg class="nwl-i' + (c ? ' ' + c : '') + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="' + d + '"/></svg>'; }
  function track(ev, p) { try { if (window.posthog && posthog.capture) { p = p || {}; p.page = SLUG || 'front'; posthog.capture(ev, p); } } catch (e) {} }
  function wide() { return window.innerWidth > 991; }
  function fold(s) { s = String(s || ''); return (s.normalize ? s.normalize('NFD').replace(/[\u0300-\u036f]/g, '') : s).toLowerCase().replace(/[\u2018\u2019]/g, "'"); }
  // Places English puts 'the' before (the same list as in webflow_homes.py)
  function the(n) { return /^(Azores|Algarve|Pyrenees|French Alps|United States|United Kingdom|Philippines|Netherlands|Canary Islands|Dominican Republic|Czech Republic|Maldives|Dolomites|Alps|Gothic Quarter)$/.test(n || '') ? 'the ' + n : n; }
  function cash(n, c) { return ({ EUR: '\u20ac', GBP: '\u00a3', USD: 'US$' }[c] || (c || '') + ' ') + Number(n).toLocaleString('en-GB', n % 1 ? { minimumFractionDigits: 2, maximumFractionDigits: 2 } : {}); }
  var MON = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' '), ML = 'January February March April May June July August September October November December'.split(' ');
  function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  var TODAY = iso(new Date());

  // -------------------------------------------------------------- filters
  // A room filter looks at each room, a home filter at the home. The
  // private bathroom one waits until most rooms say which bathroom they have.
  var CH = [
    // A week to see how it is, before a month (Leonie, 28 Dec 2026).
    { k: 'week', n: 'Try It for a Week', i: I.clock, home: function (h) { return h.wk || (h.md && h.md <= 7); } },
    // Shared, or your own in each apartment (Jonathan, 31 Dec 2026). Shows only where it narrows the list.
    { k: 'kitchen', n: 'Kitchen', i: FORK, home: function (h) { return h.ki === 1; } },
    { k: 'bath', n: 'Private Bathroom', i: TUB, room: function (r) { return r.b === 1; }, on: function () { var a = 0, b = 0; L_.forEach(function (h) { h.r.forEach(function (r) { a++; if (r.b != null) b++; }); }); return a && b / a >= 0.6; } },
    { k: 'out', n: 'Balcony or Terrace', i: SUN, home: function (h) { return h.x; } },
    { k: 'big', n: 'Over 15 m\u00b2', i: I.grow, room: function (r) { return +r.m > 15; } },
    { k: 'small', n: 'Up to 5 Bedrooms', i: HOUSE, home: function (h) { return h.b && h.b <= 5; } },
    { k: 'work', n: 'Coworking on Site', i: I.desk, home: function (h) { return h.w; } },
    // A bed in a shared room (Jonathan, 26 Dec 2026). Its price has its own line and never is the main one.
    { k: 'dorm', n: 'Shared Rooms', i: BUNK, home: function (h) { return !!h.sh; } }];
  function live(c) { var n = L_.filter(function (h) { return c.home ? c.home(h) : h.r.some(c.room); }).length; return n && n < L_.length && (!c.on || c.on()); }
  // The price slider compares prices of one kind only: by the month, in the
  // currency most of the page's rooms use. Nothing is worked out or converted.
  var CUR = 'EUR', LO = 0, HI = 0;
  function money() {
    var by = {}; L_.forEach(function (h) { h.r.forEach(function (r) { if (r.p && !r.u) (by[r.c] = by[r.c] || []).push(+r.p); }); });
    CUR = Object.keys(by).sort(function (a, b) { return by[b].length - by[a].length; })[0] || 'EUR';
    var v = by[CUR] || []; LO = v.length ? Math.floor(Math.min.apply(null, v) / 25) * 25 : 0; HI = v.length ? Math.ceil(Math.max.apply(null, v) / 25) * 25 : 0;
  }
  function filtering() { return S.cap !== null || S.mv || S.chips.bath || S.chips.big; }
  function rooms(h) {
    return h.r.filter(function (r) {
      if (S.cap !== null && !(r.p && !r.u && r.c === CUR && +r.p <= S.cap)) return false;
      if (S.mv && !(r.f && r.f <= S.mv)) return false;
      return CH.every(function (c) { return !S.chips[c.k] || !c.room || c.room(r); });
    });
  }
  function place(h) { return PL[h.g] || { n: '', c: '' }; }
  // The level under this page: regions on the front and country pages, areas
  // on a region's page, nothing under an area.
  function BIG() { return FRONT || LV === 'c'; }
  function under(h) { return BIG() ? h.g : LV === 'r' ? h.k : null; }
  function link(k) { return (PL[k] || {}).pg ? '/coliving/' + k : '/coliving#' + k; }
  function ok(h) {
    if (S.loc !== null && under(h) !== S.loc && !(FRONT && (h.y === S.loc || h.k === S.loc))) return false;
    if (S.q && fold([h.n, h.l, place(h).n, place(h).c].join(' ')).indexOf(S.q) < 0) return false;
    if (!CH.every(function (c) { return !S.chips[c.k] || !c.home || c.home(h); })) return false;
    return !filtering() || rooms(h).length > 0;
  }
  // The lowest price among the rooms that fit: by the month where there is
  // one, else as the home writes it (a night, a week, four weeks).
  var UN = { '': 0, '4 weeks': 1, week: 2, night: 3 };
  function low(h) { var b = null; rooms(h).forEach(function (r) { if (!r.p) return; var u = UN[r.u || ''] || 0; if (!b || u < b.z || (u === b.z && +r.p < b.p)) b = { p: +r.p, c: r.c, u: r.u || '', z: u }; }); return b; }
  function lowM(h) { var b = low(h); return b && !b.u && b.c === CUR ? b.p : null; }
  function free(h) { return rooms(h).map(function (r) { return r.f; }).filter(Boolean).sort()[0] || null; }
  function per(u) { return u === '4 weeks' ? ' for 4 weeks' : ' a ' + (u || 'month'); }
  function sharedP(h) { return h.sh && h.sh.p ? '<b>' + esc(cash(+h.sh.p, h.sh.c)) + '</b>' + per(h.sh.u) : ''; }
  function beds(h) { return h.sh && h.r.length ? '<div class="nwcd-bed">' + (sharedP(h) ? 'Shared room from ' + sharedP(h) : 'Shared room, ask for the price') + '</div>' : ''; }
  function price(h) { if (!h.r.length && sharedP(h)) return 'Bed from ' + sharedP(h); var b = low(h); return b ? '<b>From ' + esc(cash(b.p, b.c)) + '</b>' + per(b.u) : 'Price on request'; }
  function when(h) { var f = free(h); if (!f) return 'Ask for free dates'; if (f <= TODAY) return 'Room available now'; var p = f.split('-'); return 'Next room free ' + (+p[2]) + ' ' + MON[p[1] - 1] + ' ' + p[0]; }
  function inside(h) {
    if (typeof h.a !== 'number' || typeof h.o !== 'number') return false;
    return h.a >= AREA_.s && h.a <= AREA_.n && [0, 360, -360].some(function (d) { return h.o + d >= AREA_.w && h.o + d <= AREA_.e; });
  }
  function list(all) {
    var l = pool().filter(ok), s = S.sort; if (AREA_ && !all) l = l.filter(inside);
    function by(f, d) { l.sort(function (a, b) { var x = f(a), y = f(b); if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1; return (x < y ? -1 : x > y ? 1 : 0) * d || (lowM(a) || 9e9) - (lowM(b) || 9e9) || (a.n < b.n ? -1 : 1); }); }
    if (s === 'low') by(lowM, 1); else if (s === 'high') by(lowM, -1); else if (s === 'small') by(function (h) { return h.b; }, 1); else if (s === 'az') by(function (h) { return fold(h.n); }, 1);
    else {
      by(function (h) { var f = free(h); return f && f < TODAY ? TODAY : f; }, 1);
      // On the front and country pages the places take turns, so one place with many
      // homes does not fill the top.
      if (BIG() && !s && S.loc === null) {
        var g = {}, o = []; l.forEach(function (h) { (g[h.g] = g[h.g] || []).push(h); });
        var ks = Object.keys(g).sort(function (a, b) { return g[b].length - g[a].length; });
        while (o.length < l.length) ks.forEach(function (k) { if (g[k].length) o.push(g[k].shift()); });
        l = o;
      }
    }
    // A home without a price sits below the homes that show one (Jonathan, 24 Dec 2026).
    if (s !== 'az') l = l.filter(low).concat(l.filter(function (h) { return !low(h); }));
    // Premium homes first, in the order chosen (Jonathan, 28 Dec 2026).
    return l.filter(function (h) { return h.pm; }).concat(l.filter(function (h) { return !h.pm; }));
  }

  // ---------------------------------------------------------------- cards
  function pic(h, w) { return h.ph ? '<img src="' + esc(String(h.ph).replace(/\/fit\/w_\d+,h_\d+/, '/fit/w_800,h_600')) + '" alt="' + esc(h.n) + '" loading="lazy" decoding="async">' : ''; }
  function href(h) { return '/coliving/' + h.s; }
  function kind(h) { var p = place(h).n; return 'Coliving \u00b7 ' + esc(BIG() || OUT.indexOf(h) >= 0 ? (h.l && h.l !== p ? h.l + ', ' + p : p) : h.l || p); }
  function tags(h) {
    var t = CH.filter(function (c) { return c.k !== 'big' && c.k !== 'small' && c.k !== 'dorm' && (c.k !== 'kitchen' || S.chips.kitchen) && (c.home ? c.home(h) : h.r.some(c.room)); });
    t.sort(function (a, b) { return (S.chips[b.k] ? 1 : 0) - (S.chips[a.k] ? 1 : 0); });
    return t.slice(0, 2).map(function (c) { return '<span class="nwl-tag">' + ico(c.i) + c.n + '</span>'; }).join('');
  }
  function lines(h) { return (h.b ? '<div class="nwl-hf">' + ico(BED) + h.b + (h.b === 1 ? ' bedroom' : ' bedrooms') + '</div>' : '') + '<div class="nwl-hf">' + ico(CAL) + when(h) + '</div>'; }
  function card(h, i) {
    var n = rooms(h).length;
    return '<a class="nwl-card' + (h.pm ? ' nwcd-pm' : '') + '" href="' + esc(href(h)) + '" data-h="' + esc(h.s) + '" data-n="' + i + '"' + (h.np > 1 ? ' data-np="' + h.np + '"' : '') + '><div class="nwl-ph">' + pic(h) + (h.pm ? '<span class="nwcd-pmt">Premium</span>' : '') + '</div><div class="nwl-type">' + kind(h) + '</div><h3 class="nwl-name">' + esc(h.n) + '</h3>' +
      (filtering() ? '<div class="nwcd-fit">' + n + (n === 1 ? ' room fits' : ' rooms fit') + '</div>' : '') + lines(h) +
      (h.md ? '<div class="nwl-hf">' + ico(I.clock) + 'Minimum stay ' + h.md + (h.md === 1 ? ' day' : ' days') + '</div>' : '') + (h.ki === 0 ? '<div class="nwl-hf nwcd-no">' + ico(DASH) + 'No shared kitchen mentioned</div>' : '') + '<div class="nwl-hp">' + price(h) + '</div>' + beds(h) + (h.pm && h.of ? '<div class="nwcd-of">' + esc(h.of) + '</div>' : '') + '<div class="nwl-tags">' + tags(h) + '</div></a>';
  }
  // "Saved homes" comes first in the row once something is saved (coliving-save.js).
  function chipRow() { $('chips').innerHTML = (window.nwSave ? window.nwSave.chip() : '') + chips(); }
  function chips() {
    return CH.filter(live).map(function (c) { var on = !!S.chips[c.k]; return '<button type="button" class="nwl-chip' + (on ? ' on' : '') + '" data-k="' + c.k + '" aria-pressed="' + on + '">' + ico(on ? I.check : c.i) + c.n + '</button>'; }).join('');
  }

  // ------------------------------------------- places (front), areas (place)
  function counts() { var o = {}; L_.forEach(function (h) { var k = under(h); if (!k || !PL[k]) return; o[k] = o[k] || { k: k, n: PL[k].n, c: place(h).c, x: 0 }; o[k].x++; }); return Object.keys(o).map(function (k) { return o[k]; }).sort(function (a, b) { return b.x - a.x || (a.n < b.n ? -1 : 1); }); }
  function chip(p) { return '<button type="button" class="nwl-ach' + (S.loc === p.k ? ' on' : '') + '" data-a="' + esc(p.k) + '" aria-pressed="' + (S.loc === p.k) + '">' + esc(p.n) + ' <i>' + p.x + '</i></button>'; }
  function row() {
    var l = counts(), y = FRONT && S.loc !== null && PL[S.loc] && PL[S.loc].lv !== 'r' ? PL[S.loc] : null; if (l.length < 2) return '';
    var x = '<button type="button" class="nwl-ach' + (S.loc === null && !AREA_ ? ' on' : '') + '" data-a="" aria-pressed="' + (S.loc === null && !AREA_) + '">' + (BIG() ? 'All places' : 'All areas') + ' <i>' + L_.length + '</i></button>' + (y ? chip({ k: y.s, n: y.n, x: L_.filter(function (h) { return h.y === y.s || h.k === y.s; }).length }) : ''), more = l.length > AM;
    if (!FRONT && (opened || !wide())) return x + l.map(chip).join('') + (more && wide() ? '<button type="button" class="nwl-ach nwl-amore">Fewer areas</button>' : '');
    var on = l.filter(function (p) { return p.k === S.loc; })[0], top = l.slice(0, AM); if (on && top.indexOf(on) < 0) top[top.length - 1] = on;
    var b = !more ? '' : FRONT ? '<button type="button" class="nwl-ach nwcd-all" aria-haspopup="dialog">' + ico(I.search) + 'Find a place</button>' : '<button type="button" class="nwl-ach nwl-amore">+' + (l.length - AM) + ' more</button>';
    return FRONT || !wide() ? b + x + top.map(chip).join('') : x + top.map(chip).join('') + b; // Find a place comes first (Jonathan, 26 Dec 2026)
  }
  var AREA = null, PARTS = {
    Europe: 'albania andorra austria belgium bosnia and herzegovina bulgaria croatia cyprus czech republic czechia denmark england estonia finland france georgia germany greece hungary iceland ireland italy kosovo latvia lithuania luxembourg malta moldova montenegro netherlands north macedonia northern ireland norway poland portugal romania scotland serbia slovakia slovenia spain sweden switzerland turkey ukraine united kingdom wales',
    Asia: 'armenia bangladesh cambodia china hong kong india indonesia japan kazakhstan kyrgyzstan laos macau malaysia maldives mongolia nepal pakistan philippines singapore south korea sri lanka taiwan thailand uzbekistan vietnam',
    Americas: 'argentina barbados belize bolivia brazil canada chile colombia costa rica cuba curacao dominican republic ecuador el salvador guatemala honduras jamaica mexico nicaragua panama paraguay peru puerto rico trinidad and tobago united states uruguay venezuela',
    Africa: 'algeria botswana cape verde egypt ethiopia ghana kenya madagascar mauritius morocco mozambique namibia nigeria rwanda senegal seychelles south africa tanzania tunisia uganda zambia zimbabwe',
    'Middle East': 'bahrain israel jordan kuwait lebanon oman qatar saudi arabia united arab emirates',
    Oceania: 'australia fiji french polynesia new zealand'
  };
  function part(c) { c = ' ' + fold(c) + ' '; return Object.keys(PARTS).filter(function (a) { return (' ' + PARTS[a] + ' ').indexOf(c) >= 0; })[0] || 'Elsewhere'; }
  function panel() {
    // By part of the world, a row for each country, most homes first
    // (Jonathan, 25 Dec 2026). A search looks everywhere.
    var q = fold($('pq').value.trim()), g = {}, w = {}, n = 0, cs = {}, t = '';
    Object.keys(PL).forEach(function (k) { if (PL[k].lv === 'c') cs[PL[k].n] = PL[k]; });
    counts().forEach(function (p) {
      var a = part(p.c); n += p.x; w[a] = (w[a] || 0) + p.x;
      if (S.loc !== null && (S.loc === p.k || (cs[p.c] && cs[p.c].s === S.loc))) t = a;
      (g[p.c] = g[p.c] || { c: p.c, w: a, x: 0, l: [] }).l.push(p); g[p.c].x += p.x;
    });
    var ws = Object.keys(w).sort(function (a, b) { return w[b] - w[a]; });
    if (AREA === null) AREA = t || ws[0];
    var on = q ? '' : AREA;
    var rows = Object.keys(g).map(function (c) { return g[c]; }).filter(function (r) {
      if (!q) return !on || r.w === on;
      if (fold(r.c).indexOf(q) < 0) r.l = r.l.filter(function (p) { return fold(p.n).indexOf(q) >= 0; });
      return r.l.length;
    }).sort(function (a, b) { return b.x - a.x || (a.c < b.c ? -1 : 1); });
    function btn(k, h, c) { return '<button type="button" class="nwcd-pb' + (c || '') + (S.loc === k ? ' on' : '') + '" data-p="' + esc(k) + '">' + h + '</button>'; }
    $('pl').innerHTML = '<div class="nwcd-pw" role="group" aria-label="Part of the world">' + [''].concat(ws).map(function (a) {
      return '<button type="button" class="nwl-ach' + (on === a ? ' on' : '') + '" data-w="' + esc(a) + '" aria-pressed="' + (on === a) + '">' + (a || 'All') + ' <i>' + (a ? w[a] : n) + '</i></button>';
    }).join('') + '</div>' + (rows.length ? rows.map(function (r) {
      var c = cs[r.c], h = (c && c.f ? '<img class="nwcd-fl" src="' + esc(c.f) + '" alt="" width="20" height="15">' : '<span class="nwcd-fl"></span>') + '<span>' + esc(r.c) + ' <i>' + r.x + '</i></span>';
      return '<div class="nwcd-pc">' + (c ? btn(c.s, h, ' nwcd-pt') : '<div class="nwcd-pt">' + h + '</div>') + '<div class="nwcd-ps">' + r.l.map(function (p) { return btn(p.k, esc(p.n) + ' <i>' + p.x + '</i>'); }).join('') + '</div></div>';
    }).join('') : '<p class="nwcd-pn">No coliving there yet. Try a country or a place nearby.</p>');
  }
  function openPanel(o) { if ($('pp').hidden === !o) return; $('pp').hidden = !o; H.classList.toggle('nwcd-lock', o && !wide()); if (o) { AREA = null; $('pq').value = ''; panel(); if (wide()) $('pq').focus(); track('coliving_dir_places_open'); } }

  function hash(k) { if (!FRONT) return; try { history.replaceState(null, '', location.pathname + location.search + (k ? '#' + k : '')); } catch (e) {} }
  // ---------------------------------------------------------------- draw
  var AD = null;
  function draw(fit, still) {
    if (fit) SEL = TOP1 = null;
    if (AREA_) fit = false; // a filter keeps the part of the map on screen
    var l = first(list()), nr = l.reduce(function (a, h) { return a + rooms(h).length; }, 0), g = $('grid');
    AM = wide() ? 9 : 8; $('areas').innerHTML = row();
    if (wide() && !opened) while (AM > 3 && $('areas').offsetHeight > 40) { AM--; $('areas').innerHTML = row(); }
    $('chips2').innerHTML = chips(); chipRow();
    $('count').innerHTML = '<b>' + l.length + '</b> ' + (l.length === 1 ? 'home' : 'homes') + (filtering() && l.length ? ', <b>' + nr + '</b> ' + (nr === 1 ? 'room fits' : 'rooms fit') : '') + (AREA_ ? ' in this part of the map <button type="button" class="nwl-clear nwcd-whole">' + (HERE ? 'Back to ' + esc(the(HERE.n)) : 'Show all') + '</button>' : '');
    var cap = $('cap'); cap.classList.toggle('on', S.cap !== null); cap.textContent = S.cap === null ? 'Monthly price' : 'Up to ' + cash(S.cap, CUR); $('capv').textContent = S.cap === null ? 'Any price' : cash(S.cap, CUR);
    $('mv').classList.toggle('on', !!S.mv);
    var h = '', ad = AD && l.length >= 4, end = shownN - (ad ? 1 : 0); // the banner takes one card's place, so rows stay whole
    l.slice(0, end).forEach(function (x, i) { h += card(x, i); if (ad && i === 3) h += AD; });
    if (l.length > end) h += '<div class="nwcd-more"><button type="button" class="nwcd-morb">Show more homes</button></div>';
    var nr_ = l.length ? null : nearby();
    if (nr_) h = '<div class="nwl-none"><div class="nwl-none-h">' + esc(nr_.t) + '</div>' + (nr_.p ? '<p>' + esc(nr_.p) + '</p>' : '') + '<button type="button" class="nwl-btn nwl-clear">Show all homes</button></div>' + nr_.l.map(card).join('');
    g.innerHTML = h || (AREA_ && list(true).length ? '<div class="nwl-none"><div class="nwl-none-h">No homes in this part of the map.</div><p>Zoom out or move the map to find the nearest ones.</p><button type="button" class="nwl-btn nwl-clear nwcd-whole">' + (HERE ? 'Back to ' + esc(the(HERE.n)) : 'Show all homes') + '</button></div>' : '') || '<div class="nwl-none"><div class="nwl-none-h">No homes match those filters.</div><p>Try a later move-in date, a higher monthly price or fewer filters.</p><button type="button" class="nwl-btn nwl-clear">Clear filters</button></div>';
    if (window.nwAsk) window.nwAsk(g); // the one question (ask.js)
    $('strip').innerHTML = $('sheet').hidden ? '' : strip(onMap());
    var sl = S.loc !== null && PL[S.loc] && PL[S.loc].pg ? PL[S.loc] : null, pl = $('plink');
    pl.hidden = !sl; if (sl) { pl.href = '/coliving/' + sl.s; pl.textContent = 'Open the ' + sl.n + ' page'; }
    light(false); top_(); if (!still) pins(AREA_ ? list(true) : onMap(), fit);
  }
  // The visitor moved the map: the list follows it, homes outside this place
  // too. While the map holds just the homes already listed nothing changes; a
  // chosen area or place is let go once it shows others.
  function follow(mp) {
    var b = mp.getBounds(), was = !!AREA_, loc = S.loc, names = function (l) { return l.filter(function (h) { return typeof h.a === 'number'; }).map(function (h) { return h.s; }).sort().join(); };
    AREA_ = null; var base = names(list());
    AREA_ = { s: b.getSouth(), n: b.getNorth(), w: b.getWest(), e: b.getEast() }; S.loc = null;
    var now = names(list()), box1 = AREA_; AREA_ = null;
    if (now === base) S.loc = loc; else if (now !== names(list())) AREA_ = box1;
    if (!was && !AREA_ && S.loc === loc) return;
    if (AREA_ && !was) track('coliving_dir_map_area', { homes: list().length });
    if (S.loc !== loc) hash('');
    TOP1 = SEL; // the chosen one stays on top
    shownN = PAGE; SWIPED = false; draw(false, was === !!AREA_ && S.loc === loc); $('strip').scrollLeft = 0; mark(middle(), false);
    var y = $('grid').getBoundingClientRect().top, t = root.querySelector('.nwl-flt').getBoundingClientRect().bottom;
    if (wide() && $('sheet').hidden && y < t - 40) window.scrollTo(0, window.pageYOffset + y - t - 8);
  }
  // A search for a place without homes names it and shows the nearest ones, in place of
  // "No homes match" (from the daily email, 2 Jan 2027). NEAR keeps what the database
  // answered for each search: a place with its position, or null when it knows none.
  var NEAR = {}, nearT = 0;
  function hit(h, q) { return fold([h.n, h.l, place(h).n, place(h).c].join(' ')).indexOf(q) >= 0; }
  // Homes anywhere that fit the filters, whatever was searched or chosen
  function anywhere(f) { var q = S.q, k = S.loc, l; S.q = ''; S.loc = null; l = ALL.filter(ok).filter(f); S.q = q; S.loc = k; return l; }
  function away(h, c) { var d = Math.PI / 180, x = Math.sin((h.a - c.a) * d / 2), y = Math.sin((h.o - c.o) * d / 2); return 12742 * Math.asin(Math.sqrt(x * x + Math.cos(h.a * d) * Math.cos(c.a * d) * y * y)); }
  function nearby() {
    var q = S.q, c = NEAR[q]; if (!q || AREA_) return null;
    if (ALL.some(function (h) { return hit(h, q); })) {
      var e = FRONT && S.loc === null ? [] : anywhere(function (h) { return hit(h, q); });
      return e.length ? { t: 'No homes here for \u201c' + $('q').value.trim() + '\u201d.', p: 'We found ' + (e.length === 1 ? 'one' : 'some') + ' elsewhere.', l: e.slice(0, 6) } : null;
    }
    if (!c) return { t: 'No homes found for \u201c' + $('q').value.trim() + '\u201d.', p: c === null ? 'Try a town, an island or a country.' : '', l: [] };
    var n = fold(c.n), l = anywhere(function (h) { return [h.l, place(h).n, place(h).c].some(function (x) { return x && fold(x) === n; }); });
    if (l.length) return { t: 'Homes in ' + the(c.n), p: '', l: l.slice(0, 6) };
    l = anywhere(function (h) { return typeof h.a === 'number' && typeof h.o === 'number' && away(h, c) <= (c.k ? 1500 : 500); }).sort(function (x, y) { return away(x, c) - away(y, c); }).slice(0, 3);
    if (!l.length) { // none within reach: the rest of the country
      var y = fold(c.c); l = c.k ? [] : anywhere(function (h) { return fold(place(h).c) === y; });
      return { t: 'No homes in ' + the(c.n) + ' yet.', p: l.length ? 'We have ' + (l.length === 1 ? 'one' : 'these') + ' elsewhere in ' + the(c.c) + '.' : 'There are none close by either.', l: l.slice(0, 6) };
    }
    var m = Math.max(1, Math.round(away(l[0], c))); if (m > 100) m = Math.round(m / 10) * 10;
    return { t: 'No homes in ' + the(c.n) + ' yet.', p: 'The nearest is ' + l[0].n + (c.k ? '' : ', about ' + m + ' km away') + '.', l: l };
  }
  function askNear() {
    clearTimeout(nearT); var q = S.q; if (q.length < 3 || NEAR[q] !== undefined || ALL.some(function (h) { return hit(h, q); })) return;
    nearT = setTimeout(function () {
      fetch(SB + '/rest/v1/rpc/coliving_near_place', { method: 'POST', headers: { apikey: SBK, Authorization: 'Bearer ' + SBK, 'Content-Type': 'application/json' }, body: JSON.stringify({ q: q }) })
        .then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; }).then(function (c) {
          NEAR[q] = c && c.n ? c : null; if (S.q !== q) return; draw(true);
          var n = nearby(); track('coliving_dir_near', { q: q, place: c && c.n, homes: n ? n.l.length : 0 });
        });
    }, 450);
  }
  // What the map and the phone cards show: the list, or the nearest homes in its place
  function onMap(all) { var l = list(all), n = l.length ? null : nearby(); return n && n.l.length ? n.l : l; }
  function first(l) { for (var i = 1; TOP1 && i < l.length; i++) if (l[i].s === TOP1) { l.unshift(l.splice(i, 1)[0]); break; } return l; }
  function light(scroll) {
    [].forEach.call($('grid').querySelectorAll('.nwl-card.sel'), function (x) { x.classList.remove('sel'); });
    if (!SEL) return;
    var find = function () { return $('grid').querySelector('.nwl-card[data-h="' + SEL + '"]'); }, el = find(), r = el && el.getBoundingClientRect(), t = root.querySelector('.nwl-mapbox').getBoundingClientRect().top;
    if (scroll && (!el || r.top < t - 60 || r.top > window.innerHeight - 260)) { TOP1 = SEL; draw(false, true); el = find(); }
    if (!el) return;
    el.classList.add('sel'); if (!scroll) return;
    r = el.getBoundingClientRect(); var near = r.top > -window.innerHeight && r.top < 2 * window.innerHeight;
    setTimeout(function () { el.scrollIntoView({ block: 'nearest', behavior: near ? 'smooth' : 'auto' }); }, 60);
  }
  function pinHot(slug) { Object.keys(MK).forEach(function (k) { var e = MK[k].getElement && MK[k].getElement(); if (e) e.classList.toggle('hot', k === slug); }); }
  function strip(l) { return l.slice(0, 60).map(function (x) { return '<a class="nwl-mini" href="' + esc(href(x)) + '" data-h="' + esc(x.s) + '"><div class="nwl-mph">' + pic(x) + '</div><div class="nwl-mt"><div class="nwl-type">' + kind(x) + '</div><div class="nwl-mn">' + esc(x.n) + '</div><div class="nwcd-mw">' + when(x) + '</div><div class="nwl-price">' + price(x) + '</div></div></a>'; }).join(''); }
  // The phone map (Jonathan, 27 Dec 2026): the home whose card is in the middle
  // is the dark price on the map, and the map moves when it is out of sight.
  // Tapping a pin brings its card. SWIPED: the visitor moved the cards, so the
  // map may move; a map the visitor moved is left where it is.
  var HOT = null, SWIPED = false, TAPPED = false, hotT = 0;
  function middle() {
    var s = $('strip'), m = s.getBoundingClientRect().left + s.clientWidth / 2, best = null, d = 1e9;
    [].forEach.call(s.querySelectorAll('.nwl-mini'), function (c) { var r = c.getBoundingClientRect(), x = Math.abs(r.left + r.width / 2 - m); if (x < d) { d = x; best = c; } });
    return best && best.getAttribute('data-h');
  }
  function mark(slug, move) {
    var M = maps.map2, h = M && slug && ALL.filter(function (x) { return x.s === slug; })[0];
    if (!M || $('sheet').hidden) return;
    if (M.hot) { M.m.removeLayer(M.hot); M.hot = null; } HOT = slug;
    if (!h || typeof h.a !== 'number' || typeof h.o !== 'number') return;
    var b = low(h), far = BIG() && M.m.getZoom() < 10;
    M.hot = L.marker([h.a, h.o], { keyboard: false, interactive: false, zIndexOffset: 20000, icon: L.divIcon({ className: 'nwl-pin nwl-lab nwcd-sel' + (far ? ' up' : ''), html: '<b>' + esc(b ? cash(b.p, b.c) + (b.u ? per(b.u) : '') : 'On request') + '</b>', iconSize: [0, 0] }) }).addTo(M.m);
    if (!move) return;
    var z = M.m.getSize(), p = M.m.latLngToContainerPoint([h.a, h.o]), foot = $('strip').offsetHeight;
    if (p.x < 40 || p.x > z.x - 40 || p.y < 50 || p.y > z.y - foot - 20) { moved = 0; M.m.panBy([p.x - z.x / 2, p.y - (z.y - foot) / 2], { animate: true, duration: .35 }); }
  }
  function top_() { var f = root.querySelector('.nwl-flt'); root.style.setProperty('--nwl-top', (60 + f.offsetHeight + 4) + 'px'); }

  // ------------------------------------------------------------------ map
  var LQ = null;
  function withL(cb) {
    if (window.L && L.map) return cb(); if (LQ) return LQ.push(cb); LQ = [cb];
    var c = D.createElement('link'); c.rel = 'stylesheet'; c.href = LEAFLET + '.css'; c.onload = function () { Object.keys(maps).forEach(function (k) { maps[k].m.invalidateSize(); }); }; D.head.appendChild(c);
    var s = D.createElement('script'); s.src = LEAFLET + '.js'; s.onload = function () { var q = LQ; LQ = null; q.forEach(function (f) { f(); }); }; s.onerror = function () { root.classList.add('nwl-nomap'); $('fab').hidden = true; }; D.head.appendChild(s);
  }
  function map(id) {
    if (maps[id]) { moved = 0; maps[id].m.invalidateSize({ animate: false }); if (!AREA_) return pins(onMap(), true); follow(maps[id].m); return pins(list(true), false); }
    withL(function () {
      if (maps[id]) return;
      var mp = L.map($(id), { scrollWheelZoom: true, minZoom: 2, worldCopyJump: true }); mp.attributionControl.setPrefix(false);
      L.tileLayer(TILES, { maxZoom: 19, attribution: TILES_BY }).addTo(mp);
      maps[id] = { m: mp, g: L.layerGroup().addTo(mp) }; mp.setView([41.39, 2.16], 5);
      mp.on('zoomend', function () { pins(onMap(true), false); });
      var mine = function () { moved = Date.now(); }, box_ = $(id);
      mp.on('dragstart drag dragend', mine); box_.addEventListener('wheel', mine, { passive: true }); box_.addEventListener('dblclick', mine);
      box_.addEventListener('keydown', function (e) { if (/^(Arrow|[+=-]$)/.test(e.key)) moved = Date.now(); });
      box_.addEventListener('touchmove', function (e) { if (e.touches.length > 1) moved = Date.now(); }, { passive: true });
      [].forEach.call(box_.querySelectorAll('.leaflet-control-zoom a'), function (a) { a.addEventListener('click', mine, true); });
      if (id === 'map') mp.on('click', function () { SEL = TOP1 = null; pinHot(null); light(false); });
      mp.on('moveend', function () { if (Date.now() - moved > 1500) return; moved = 0; follow(mp); });
      pins(onMap(), true);
    });
  }
  function box(a) { return a.map(function (h) { return [h.a, h.o]; }); }
  function pins(l, fit) {
    Object.keys(maps).forEach(function (id) {
      var M = maps[id], mp = M.m; if (!$(id).offsetWidth) return;
      var pos = l.filter(function (h) { return typeof h.a === 'number' && typeof h.o === 'number'; });
      if (fit !== false && pos.length) mp.fitBounds(box(pos), { paddingTopLeft: [44, 44], paddingBottomRight: [44, id === 'map2' ? $('strip').offsetHeight + 24 : 44], maxZoom: 14, animate: false });
      M.g.clearLayers(); if (id === 'map') MK = {};
      if (id === 'map2') { if (fit !== false) SWIPED = false; mark(middle(), false); }
      if ((BIG() || AREA_) && mp.getZoom() < 10) {
        // Far out: one circle per place, and places that would sit on
        // each other share one that opens up as you zoom in.
        var g = {}; pos.forEach(function (h) { (g[h.g] = g[h.g] || []).push(h); });
        var C = [];
        Object.keys(g).sort(function (a, b) { return g[b].length - g[a].length; }).forEach(function (k) {
          var a = g[k], y = 0, x = 0; a.forEach(function (h) { y += h.a / a.length; x += h.o / a.length; });
          var p = mp.latLngToLayerPoint([y, x]), hit = C.filter(function (c) { return Math.abs(c.p.x - p.x) < 62 && Math.abs(c.p.y - p.y) < 50; })[0];
          if (hit) { hit.h = hit.h.concat(a); hit.k++; } else C.push({ p: p, at: [y, x], h: a.slice(), k: 1, n: PL[k].n });
        });
        C.forEach(function (c) {
          L.marker(c.at, { keyboard: false, icon: L.divIcon({ className: 'nwl-clu', html: '<b>' + c.h.length + '</b><em>' + (c.k === 1 ? esc(c.n) : c.k + ' places') + '</em>', iconSize: [34, 34], iconAnchor: [17, 17] }) })
            .on('click', function () { moved = Date.now(); mp.fitBounds(box(c.h), { padding: [44, 44], maxZoom: 13 }); }).addTo(M.g);
        });
        return;
      }
      var taken = [];
      root.classList.toggle('nwcd-pmm', pos.some(function (h) { return h.pm; })); // a Premium pin stands out: the others go white
      pos.slice().sort(function (a, b) { return (b.pm || 0) - (a.pm || 0) || (lowM(a) || 9e9) - (lowM(b) || 9e9); }).forEach(function (h) {
        var p = mp.latLngToLayerPoint([h.a, h.o]), b = low(h), t = b ? cash(b.p, b.c) + (b.u ? per(b.u) : '') : '', w = b && b.u ? 96 : 56;
        var lab = b && !taken.some(function (q) { return Math.abs(q.x - p.x) < w && Math.abs(q.y - p.y) < 27; }); if (lab) taken.push(p);
        var mk = L.marker([h.a, h.o], { keyboard: false, title: h.n, zIndexOffset: h.pm ? 900 : lab ? 500 : 0, icon: lab ? L.divIcon({ className: 'nwl-pin nwl-lab' + (h.pm ? ' pm' : ''), html: '<b>' + esc(t) + '</b>', iconSize: [0, 0] }) : L.divIcon({ className: 'nwl-hpin sm' + (h.pm ? ' pm' : ''), html: ico(BED), iconSize: [20, 20], iconAnchor: [10, 10] }) }).addTo(M.g), says = '<a class="nwl-hpop" href="' + esc(href(h)) + '" data-h="' + esc(h.s) + '" data-from="map"><div class="nwl-hph">' + pic(h) + '</div><div class="nwl-type">' + kind(h) + '</div><div class="nwl-hn">' + esc(h.n) + '</div>' + lines(h) + '<div class="nwl-hp">' + price(h) + '</div>' + beds(h) + '</a>', opt = { closeButton: false, className: 'nwl-pop', maxWidth: 320, minWidth: 100, offset: [0, -8], autoPanPadding: [16, 60] };
        if (id !== 'map2') { mk.bindPopup(says, opt); MK[h.s] = mk; }
        mk.on('click', function () {
          track('coliving_dir_pin', { home: h.s }); if (id !== 'map2') { SEL = h.s; pinHot(SEL); return light(true); }
          var s = $('strip'), c = s.querySelector('[data-h="' + h.s + '"]');
          if (!c) { if (!mk.getPopup()) mk.bindPopup(says, opt).openPopup(); return; }
          TAPPED = true; mark(h.s, false); s.scrollTo({ left: c.offsetLeft - (s.clientWidth - c.offsetWidth) / 2, behavior: 'smooth' });
        });
      });
      if (id === 'map' && SEL) pinHot(SEL);
    });
  }
  function mode(k, keep) {
    root.classList.remove('nwl-m-normal', 'nwl-m-big', 'nwl-m-off'); root.classList.add('nwl-m-' + k);
    $('big').innerHTML = ico(k === 'big' ? I.shrink : I.grow) + (k === 'big' ? 'Smaller map' : 'Expand map');
    if (keep) { try { localStorage.setItem('nwcd_map', k); } catch (e) {} track('coliving_dir_map', { map: k }); }
    if (k === 'off' && AREA_) { AREA_ = null; draw(false); }
    if (k !== 'off' && wide()) setTimeout(function () { map('map'); }, 60);
  }

  // ------------------------------------------- what coliving there costs
  // Written on the page by webflow_homes.py (costs), so Google reads the same
  // words. Here they become the table and the questions (Jonathan, 27 Dec 2026).
  function costs(host) {
    var h = [].filter.call(host.querySelectorAll('h2'), function (x) { return /^What coliving in .+ costs$/.test(x.textContent.trim()); })[0];
    if (!h) return '';
    var sub = '', rows = [], qa = [], el = h;
    while ((el = el.nextElementSibling) && el.tagName !== 'H2') {
      if (el.tagName === 'UL') rows = [].map.call(el.children, function (li) {
        var s = li.querySelector('strong'), a = s && s.querySelector('a') || li.querySelector('a'), n = (s || a || li).textContent.trim(), t = li.textContent.trim().slice(n.length).replace(/^\s*:\s*/, ''), m = /^(\d+) homes?, (.+)$/.exec(t);
        return { n: n, to: a ? a.getAttribute('href') : '', x: m ? m[1] : '', p: m ? m[2] : t };
      });
      else if (el.tagName === 'H3') qa.push({ q: el.textContent.trim(), a: '' });
      else if (el.tagName === 'P') { if (qa.length) qa[qa.length - 1].a += (qa[qa.length - 1].a ? ' ' : '') + el.textContent.trim(); else sub = el.textContent.trim(); }
    }
    if (!rows.length) return '';
    var area = rows.some(function (r) { return r.x; }), mon = rows.every(function (r) { return / a month$/.test(r.p) || r.p === 'price on request'; }), top = wide() ? 8 : 6, more = rows.length > top + 1;
    return '<section class="nwcd-sec" id="nwcd-costs"><h2>' + esc(h.textContent.trim()) + '</h2><p class="nwcd-s">' + esc(sub) + '</p><div class="nwcd-c2"><div class="nwcd-box"><table><thead><tr><th>' + (area ? (LV === 'c' ? 'Place' : 'Area') : 'Home') + '</th>' + (area ? '<th class="n">Homes</th>' : '') + '<th class="n">Private room' + (mon ? ', a month' : '') + '</th></tr></thead><tbody>' + rows.map(function (r, i) {
      var p = r.p === 'price on request' ? 'On request' : esc(mon ? r.p.replace(/ a month$/, '') : r.p).replace(/ (a|for 4) (\w+)$/, ' $1\u00a0$2').replace(/^((?:[A-Z]{3} |US\$|[^\d\s])?[\d,.]+)/, '<b>$1</b>');
      return '<tr' + (more && i >= top ? ' class="off"' : '') + '><td>' + (r.to ? '<a href="' + esc(r.to) + '">' + esc(r.n) + '</a>' : esc(r.n)) + '</td>' + (area ? '<td class="n">' + r.x + '</td>' : '') + '<td class="n">' + p + '</td></tr>';
    }).join('') + '</tbody></table>' + (more ? '<button type="button" class="nwcd-cm">Show all ' + rows.length + (area ? (LV === 'c' ? ' places' : ' areas') : ' homes') + '</button>' : '') + '</div>' +
      (qa.length ? '<div class="nwcd-box">' + qa.map(function (x, i) { return '<details' + (i < (wide() ? 2 : 1) ? ' open' : '') + '><summary>' + esc(x.q) + '</summary><p>' + esc(x.a) + '</p></details>'; }).join('') + '</div>' : '') + '</div>' + (COSTS ? '<a class="nwcd-btn" href="/coliving/costs">Compare with other countries and cities</a>' : '') + '</section>';
  }

  // -------------------------------------------------- the bottom sections
  function bottom() {
    var x = $('extra');
    if (BIG()) {
      var l = counts(), top = l.slice(0, 8), rest = l.slice(8);
      x.innerHTML = '<h2>Coliving by place' + (FRONT ? '' : ' in ' + esc(the(HERE.n))) + '</h2><p class="nwcd-s">Every home, with its rooms, prices and free dates.</p><div class="nwcd-row4">' + top.map(function (p) {
        var a = L_.filter(function (h) { return h.g === p.k; }), f = a.filter(function (h) { return h.s === 'spain-barcelona-haaus-urgell'; })[0] || a[0], b = null;
        a.forEach(function (h) { var z = low(h); if (z && (!b || z.z < b.z || (z.z === b.z && z.c === b.c && z.p < b.p))) b = z; });
        return '<a class="nwl-card" href="' + esc(link(p.k)) + '" data-place="' + esc(p.k) + '"><div class="nwl-ph">' + pic(f) + '</div><div class="nwl-type">' + esc(p.c) + '</div><h3 class="nwl-name">' + esc(p.n) + '</h3><div class="nwl-hf">' + ico(BED) + p.x + (p.x === 1 ? ' home' : ' homes') + '</div><div class="nwl-hp nwcd-last">' + (b ? '<b>From ' + esc(cash(b.p, b.c)) + '</b>' + per(b.u) : 'Ask for prices') + '</div></a>';
      }).join('') + '</div>' + (rest.length ? '<div class="nwcd-rest">' + rest.map(function (p) { return '<a href="' + esc(link(p.k)) + '" data-place="' + esc(p.k) + '">' + esc(p.n) + ', ' + esc(p.c) + '</a>'; }).join('') + '</div>' : '') + (COSTS && FRONT ? '<a class="nwcd-btn" href="/coliving/costs">See what coliving costs by country and city</a>' : '');
      return;
    }
    var RG = LV === 'l' ? PL[HERE.u] || {} : HERE;
    if (!RG.r) { x.hidden = true; return; }
    x.hidden = true;
    var go = function () {
      fetch('https://nomadmaps.io/data/spaces.json').then(function (r) { return r.ok ? r.json() : null; }).then(function (j) {
        var a = ((j && j.spaces) || []).filter(function (r) { return r.g === RG.r; }), W = RG, to = '/region/' + RG.r;
        // An area that coworking has too, with enough in it: its own spaces.
        if (HERE.ls) { var al = a.filter(function (r) { return r.ln && fold(r.ln) === fold(HERE.n); }); if (al.length >= 4) { a = al; W = HERE; to = '/locations/' + HERE.ls; } }
        if (a.length < 2) return;
        a.sort(function (p, q) { return (q.pv || 0) - (p.pv || 0) || (q.v || 0) - (p.v || 0); });
        var f = a.filter(function (r) { return r.t === 'f'; }), c = a.filter(function (r) { return r.t !== 'f'; }), four = f.slice(0, 2).concat(c.slice(0, 2)); if (four.length < 4) four = a.slice(0, 4);
        x.innerHTML = '<h2>Places to work in ' + esc(the(W.n)) + '</h2><p class="nwcd-s">Cafes and coworking spaces to work from while you stay.</p><div class="nwcd-row4">' + four.map(function (r) {
          return '<a class="nwl-card" href="/coworking/' + esc(r.s) + '" data-work="' + esc(r.s) + '"><div class="nwl-ph"></div><div class="nwl-type">' + (r.t === 'f' ? 'Cafe' : 'Coworking space') + (r.ln ? ' \u00b7 ' + esc(r.ln) : '') + '</div><h3 class="nwl-name">' + esc(r.n) + '</h3><div class="nwl-facts nwcd-last">' + (r.r ? '<span class="nwl-f"><svg class="nwl-i nwl-star" viewBox="0 0 24 24" fill="currentColor"><path d="' + I.star + '"/></svg><b>' + Number(r.r).toFixed(1) + '</b>' + (r.v ? '<i>(' + Number(r.v).toLocaleString('en-GB') + ')</i>' : '') + '</span>' : '') + (r.w ? '<span class="nwl-f">' + ico(I.wifi) + Math.round(r.w) + ' Mbps</span>' : '') + '</div></a>';
        }).join('') + '</div><a class="nwcd-btn" href="' + esc(to) + '">See all places to work in ' + esc(the(W.n)) + '</a>';
        x.hidden = false;
        [].forEach.call(x.querySelectorAll('[data-work]'), function (el) {
          fetch('/coworking/' + el.getAttribute('data-work')).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
            var q = /<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']/i.exec(t) || /<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:image["']/i.exec(t); if (!q) return;
            var im = D.createElement('img'); im.alt = ''; im.loading = 'lazy'; im.src = q[1].replace(/&amp;/g, '&'); el.querySelector('.nwl-ph').appendChild(im);
          }).catch(function () {});
        });
      }).catch(function () {});
    };
    if ('IntersectionObserver' in window) { var io = new IntersectionObserver(function (es) { if (es.some(function (e) { return e.isIntersecting; })) { io.disconnect(); go(); } }, { rootMargin: '1200px' }); io.observe($('own')); } else go();
  }
  // The partner banner: the same one, with the same link, as the nearest
  // cafe or coworking page in that country (as on the homes' own pages).
  function banner() {
    var near = FRONT ? (counts().map(function (p) { return PL[p.k].near; }).filter(Boolean)[0]) : HERE.near; if (!near) return;
    fetch('/coworking/' + near).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
      var a = t && new DOMParser().parseFromString(t, 'text/html').querySelector('.listings-5th-col .w-dyn-list[data-advert-slot]:not(.is-hidden) .w-dyn-item a[href*="ubigi"]'); if (!a) return;
      AD = '<a class="nwcd-ad" data-ad="ubigi" target="_blank" rel="' + esc(a.getAttribute('rel') || 'noopener sponsored nofollow') + '" href="' + esc(a.getAttribute('href')) + '"><img loading="lazy" src="https://cdn.prod.website-files.com/64b6780f84d27e4bfd91f236/6b23d0b50090032126fb3482_Ubigi_summer_640x800.png" alt="Ubigi: one eSIM for 200+ destinations"><span>Partner</span></a>';
      draw(false);
    }).catch(function () {});
  }

  // ----------------------------------------------------------- breadcrumb
  // As on the coworking pages: every step up is a link, and the place you
  // are on opens the others beside it.
  function steps() { var a = [], p = HERE, n = 0; while (p && n++ < 3) { a.unshift(p); p = PL[p.u]; } return a; }
  function trail() {
    var a = steps(), sep = ico('M9 6l6 6l-6 6'), up = PL[HERE.u];
    var by = Object.keys(PL).map(function (k) { return PL[k]; }).filter(function (p) { return p.lv === LV && p.u === HERE.u; }).sort(function (x, y) { return fold(x.n) < fold(y.n) ? -1 : 1; });
    var lab = LV === 'c' ? 'Other countries' : LV === 'l' ? 'Other areas in ' + (up || {}).n : 'Other places in ' + the((up || {}).n);
    return '<nav class="nwcd-bc" aria-label="Breadcrumb"><a' + (a.length > 1 ? ' class="nwcd-far"' : '') + ' href="/coliving">Coliving</a>' + a.map(function (p, i) {
      var fl = p.f ? '<img class="nwcd-fl" src="' + esc(p.f) + '" alt="" width="20" height="15">' : '';
      if (p !== HERE) return ico('M9 6l6 6l-6 6', 'nwcd-far') + '<a' + (i < a.length - 2 ? ' class="nwcd-far"' : '') + ' href="' + esc(link(p.s)) + '">' + fl + esc(p.n) + '</a>';
      if (by.length < 2) return sep + '<b>' + fl + esc(p.n) + '</b>';
      return sep + '<span class="nwcd-sw"><button type="button" aria-expanded="false" aria-haspopup="true">' + fl + esc(p.n) + ico(I.down) + '</button><span class="nwcd-sm" hidden><em>' + esc(lab) + '</em>' + by.map(function (o) { return '<a href="' + esc(link(o.s)) + '"' + (o === p ? ' aria-current="page"' : '') + '>' + esc(o.n) + '</a>'; }).join('') + '</span></span>';
    }).join('') + '</nav>';
  }

  // ---------------------------------------------------------------- build
  function build() {
    var st = D.createElement('style'); st.textContent = CSS; D.head.appendChild(st);
    // The heading and its line are written in Webflow, so Google reads them
    // in the page itself. They are moved here, not rewritten.
    var host = D.querySelector(FRONT ? '[data-cl=dir]' : '[data-cl=page]') || D.body, h1 = host.querySelector('h1'), sub = host.querySelector('[data-cl=dir-sub]');
    var hero = D.createElement('div'); hero.className = 'nwcd-hero'; hero.innerHTML = '<div class="nwcd-w">' + (FRONT ? '' : trail()) + '</div>';
    if (!h1) { h1 = D.createElement('h1'); h1.textContent = FRONT ? 'Coliving for Digital Nomads' : 'Coliving in ' + HERE.n + (LV === 'c' ? '' : ', ' + (LV === 'l' && PL[HERE.u] ? PL[HERE.u].n : HERE.c)); }
    if (!sub) { sub = D.createElement('p'); sub.textContent = FRONT ? 'Rent a room by the month in a shared home, with places to work nearby.' : 'Rent a room by the month in a shared home, with cafes and coworking spaces nearby.'; }
    h1.className = 'nwcd-h1'; sub.className = 'nwcd-sub'; hero.firstChild.appendChild(h1); hero.firstChild.appendChild(sub);
    root = D.createElement('main'); root.className = 'nwl nwcd nwl-m-normal';
    var CO = FRONT ? '' : costs(host);
    var S_ = function (id, cls, tag, extra) { return '<' + tag + ' class="' + cls + '" id="nwcd-' + id + '"' + (extra || '') + '></' + tag + '>'; };
    var find = '<svg class="nwl-i" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="' + I.search + '"/></svg>';
    root.innerHTML = '<div class="nwl-flt"><div class="nwl-fp">' + S_('areas', 'nwl-areas', 'div') + S_('chips', 'nwl-chips', 'div') + '</div><div class="nwl-bar"><div class="nwl-count" aria-live="polite"><span id="nwcd-count"></span><a id="nwcd-plink" class="nwl-alink" hidden></a></div>' +
      '<div class="nwl-capw" id="nwcd-capw">' + S_('cap', 'nwl-cap', 'button', ' type="button" aria-haspopup="true"') + '<div class="nwl-capp" id="nwcd-capp" hidden><div class="nwl-capr"><span>Up to</span><b id="nwcd-capv"></b></div><input class="nwl-capi" id="nwcd-capi" type="range" aria-label="Highest monthly price"><div class="nwl-cape"><span>' + esc(cash(LO, CUR)) + '</span><span>' + esc(cash(HI, CUR)) + '</span></div><p id="nwcd-capn"></p></div></div>' +
      '<select class="nwl-sort nwl-at" id="nwcd-mv" aria-label="Move in"></select><select class="nwl-sort nwl-by" id="nwcd-by" aria-label="Sort by"><option value="">Sort by</option><option value="soon">Room free soonest</option><option value="low">Price (Lowest)</option><option value="high">Price (Highest)</option><option value="small">Fewest bedrooms</option><option value="az">Name (A/Z)</option></select>' +
      '<div class="nwl-qw">' + find + '<input class="nwl-q" id="nwcd-q" type="search" placeholder="Search..." aria-label="Search homes"></div>' + S_('show', 'nwl-btn nwl-show', 'button', ' type="button"') + '</div></div>' +
      '<div class="nwcd-pp" id="nwcd-pp" role="dialog" aria-label="Find a place" hidden><div class="nwcd-ph"><div class="nwl-qw">' + find + '<input class="nwl-q" id="nwcd-pq" placeholder="Search a place or country" aria-label="Search a place or country"></div>' + S_('px', 'nwl-x', 'button', ' type="button" aria-label="Close"') + '</div>' + S_('pl', 'nwcd-pl', 'div') + '</div>' +
      '<div class="nwl-body">' + S_('grid', 'nwl-grid', 'div') + '<div class="nwl-mapcol"><div class="nwl-mapbox"><div class="nwl-mbar"><span class="nwcd-mt">Move the map to see homes in that area</span><span class="nwl-key"><span class="nwl-hkey">' + ico(BED) + '<em>Coliving</em></span></span></div>' + S_('map', 'nwl-map', 'div') + '<div class="nwl-mbtns">' + S_('big', 'nwl-mb', 'button', ' type="button"') + S_('hide', 'nwl-mb', 'button', ' type="button"') + '</div></div></div></div>' +
      CO + S_('extra', 'nwcd-sec', 'section') + '<div class="nwcd-own" id="nwcd-own"><b>Run a coliving home?</b><a href="/contact">Send us a message</a> and we\'ll tell you how to be listed.</div><p class="nwcd-ft">Prices come from each home\'s own website. The home confirms the current price and free dates when you ask.</p>' + S_('fab', 'nwl-btn nwl-fab', 'button', ' type="button"');
    var sh = D.createElement('div'); sh.className = 'nwl-sheet nwcd'; sh.id = 'nwcd-sheet'; sh.hidden = true;
    sh.innerHTML = '<div class="nwl-sh-top">' + S_('sx', 'nwl-x', 'button', ' type="button" aria-label="Close map"') + S_('chips2', 'nwl-chips', 'div') + '</div><div class="nwl-sh-map"><div class="nwl-mapbox"><div class="nwl-mbar"><span class="nwcd-mt">Pins show the lowest price</span></div>' + S_('map2', 'nwl-map', 'div') + '</div>' + S_('strip', 'nwl-strip', 'div') + '</div>';
    host.parentNode.insertBefore(hero, host); host.parentNode.insertBefore(root, host); D.body.appendChild(sh);
    host.parentNode.removeChild(host); H.classList.add('nwcd-on');
    // Past the homes, the filters and the map button let go: they would cover
    // what is written there.
    if (!FRONT) {
      var end = root.querySelector('.nwl-body'), fb = $('fab'), past = function () { var y = end.getBoundingClientRect().bottom, h = window.innerHeight; root.classList.toggle('nwcd-past', y < 260); fb.classList.toggle('nwcd-gone', y < h * .6); }, tick = 0;
      window.addEventListener('scroll', function () { if (!tick) tick = requestAnimationFrame(function () { tick = 0; past(); }); }, { passive: true });
    }
    if (CO) {
      var cm = root.querySelector('.nwcd-cm');
      if (cm) cm.onclick = function () { $('costs').classList.add('all'); cm.parentNode.removeChild(cm); track('coliving_dir_costs_all'); };
      [].forEach.call(root.querySelectorAll('#nwcd-costs summary'), function (s) { s.addEventListener('click', function () { if (!s.parentNode.open) track('coliving_dir_question', { question: s.textContent }); }); });
    }

    $('big').innerHTML = ico(I.grow) + 'Expand map'; $('hide').innerHTML = ico(I.x) + 'Hide map'; $('show').innerHTML = ico(I.map) + 'Show map'; $('fab').innerHTML = ico(I.map) + 'Map'; $('sx').innerHTML = $('px').innerHTML = ico(I.x);
    var now = new Date(), o = '<option value="">Move in</option><option value="' + TODAY + '">Room free now</option>';
    for (var i = 1; i <= 8; i++) { var d = new Date(now.getFullYear(), now.getMonth() + i, 1); o += '<option value="' + iso(d) + '">By 1 ' + ML[d.getMonth()] + ' ' + d.getFullYear() + '</option>'; }
    $('mv').innerHTML = o;
    var r = $('capi'); r.min = LO; r.max = HI; r.step = 25; r.value = HI; $('capw').hidden = !(HI > LO);
    $('capn').textContent = 'Homes with a room at or under this price a month' + (CUR === 'EUR' ? ', in euros.' : CUR === 'USD' ? ', in US dollars.' : CUR === 'GBP' ? ', in pounds.' : ', in ' + CUR + '.');

    D.addEventListener('click', function (e) {
      var t = e.target, b; if (!t.closest) return;
      if (b = t.closest('.nwl-chip')) { var k = b.getAttribute('data-k'); if (S.chips[k]) delete S.chips[k]; else S.chips[k] = 1; shownN = PAGE; track('coliving_dir_filter', { filter: k, on: !!S.chips[k] }); return draw(true); }
      var sw = D.querySelector('.nwcd-sm'); if (sw) { var o_ = t.closest('.nwcd-sw button') ? sw.hidden : false; sw.hidden = !o_; sw.previousSibling.setAttribute('aria-expanded', o_ ? 'true' : 'false'); if (o_) return track('coliving_dir_switcher', { level: LV }); }
      if (t.closest('.nwcd-all')) return openPanel($('pp').hidden);
      if (b = t.closest('[data-w]')) { AREA = b.getAttribute('data-w'); $('pq').value = ''; panel(); $('pl').scrollTop = 0; b = $('pl').querySelector('[data-w="' + AREA + '"]'); if (b) b.focus(); return track('coliving_dir_places_area', { area: AREA || 'All' }); }
      if (b = t.closest('.nwcd-pb')) { pick(b.getAttribute('data-p')); return openPanel(false); }
      if (t.closest('#nwcd-px') || (!$('pp').hidden && !t.closest('#nwcd-pp'))) openPanel(false);
      if (t.closest('.nwl-amore')) { opened = !opened; return draw(false); }
      if (b = t.closest('.nwl-ach')) return pick(b.getAttribute('data-a'));
      if (t.closest('.nwcd-morb')) { shownN += PAGE; track('coliving_dir_more', { shown: shownN }); return draw(false); }
      if (t.closest('.nwcd-whole')) { AREA_ = null; shownN = PAGE; return draw(true); }
      if (t.closest('.nwl-clear')) { AREA_ = null; S = { loc: null, chips: {}, cap: null, mv: '', sort: S.sort, q: '' }; $('mv').value = ''; $('q').value = ''; r.value = HI; hash(''); return draw(true); }
      if (t.closest('#nwcd-cap')) { $('capp').hidden = !$('capp').hidden; return; }
      if (!t.closest('#nwcd-capw')) $('capp').hidden = true;
      if (b = t.closest('[data-h]')) return track('coliving_dir_click', { home: b.getAttribute('data-h'), position: +b.getAttribute('data-n') + 1 || null, from: b.getAttribute('data-from') || (b.classList.contains('nwl-mini') ? 'phone map' : 'list') });
      if (b = t.closest('[data-place]')) { track('coliving_dir_place', { place: b.getAttribute('data-place') }); if ((b.getAttribute('href') || '').indexOf('#') > 0) { e.preventDefault(); pick(b.getAttribute('data-place'), true); window.scrollTo({ top: 0, behavior: 'smooth' }); } return; }
      if (b = t.closest('[data-work]')) return track('coliving_dir_work', { space: b.getAttribute('data-work') });
      if (b = t.closest('[data-ad]')) return track('coliving_dir_partner', { partner: b.getAttribute('data-ad') });
    });
    // Hover a card: its pin lights, as on the coworking pages.
    $('grid').addEventListener('mouseover', function (e) { var c = e.target.closest('.nwl-card'); if (c) pinHot(c.getAttribute('data-h')); });
    $('grid').addEventListener('mouseleave', function () { pinHot(SEL); });
    function pick(k, force) { S.loc = k && (force || S.loc !== k) ? k : null; AREA_ = null; shownN = PAGE; hash(S.loc || ''); if (S.loc) track('coliving_dir_filter', { filter: BIG() ? 'place' : 'area', value: S.loc }); draw(true); }
    function fromHash() { var k = (location.hash || '').slice(1).toLowerCase(); if (FRONT && PL[k] && S.loc !== k) { S.loc = k; AREA_ = null; draw(true); } }
    window.addEventListener('hashchange', fromHash);
    $('pq').oninput = panel;
    $('pq').onkeydown = function (e) { if (e.key !== 'Enter' || !this.value.trim()) return; var l = $('pl').querySelectorAll('.nwcd-pc .nwcd-pb'), q = fold(this.value.trim()), b = [].filter.call(l, function (x) { return fold(x.textContent).replace(/\s*\d+$/, '').trim() === q; })[0] || (l.length ? l[l[0].classList.contains('nwcd-pt') && l.length === 2 ? 1 : 0] : null); if (b) b.click(); };
    D.addEventListener('keydown', function (e) { if (e.key !== 'Escape') return; openPanel(false); var sw = D.querySelector('.nwcd-sm'); if (sw) sw.hidden = true; $('capp').hidden = true; if (!$('sheet').hidden) shut(); });
    r.oninput = function () { S.cap = +this.value >= HI ? null : +this.value; shownN = PAGE; $('capv').textContent = S.cap === null ? 'Any price' : cash(S.cap, CUR); clearTimeout(busyT); busyT = setTimeout(function () { draw(false); }, 120); };
    r.onchange = function () { clearTimeout(busyT); draw(true); track('coliving_dir_filter', { filter: 'price', value: S.cap }); };
    $('mv').onchange = function () { S.mv = this.value; shownN = PAGE; draw(true); track('coliving_dir_filter', { filter: 'move in', value: S.mv }); };
    $('by').onchange = function () { S.sort = this.value; draw(false); track('coliving_dir_sort', { sort: S.sort }); };
    var qt = 0; $('q').oninput = function () { S.q = fold(this.value.trim()); AREA_ = null; shownN = PAGE; draw(true); askNear(); clearTimeout(qt); if (S.q) qt = setTimeout(function () { track('coliving_dir_search', { q: S.q, found: list().length }); }, 1200); };
    $('big').onclick = function () { mode(root.classList.contains('nwl-m-big') ? 'normal' : 'big', true); }; $('hide').onclick = function () { mode('off', true); }; $('show').onclick = function () { mode('normal', true); };
    function shut() { $('sheet').hidden = true; H.classList.remove('nwcd-lock'); }
    $('fab').onclick = function () { $('sheet').hidden = false; H.classList.add('nwcd-lock'); $('strip').innerHTML = strip(onMap()); $('strip').scrollLeft = 0; map('map2'); track('coliving_dir_phone_map'); };
    $('sx').onclick = shut;
    var sp = $('strip'); ['touchstart', 'wheel', 'mousedown'].forEach(function (e) { sp.addEventListener(e, function () { SWIPED = true; TAPPED = false; }, { passive: true }); });
    sp.addEventListener('scroll', function () {
      if (!TAPPED) { var m = middle(); if (m !== HOT) mark(m, false); }
      clearTimeout(hotT); hotT = setTimeout(function () { TAPPED = false; mark(middle(), SWIPED); }, 140);
    }, { passive: true });
    var fl = root.querySelector('.nwl-flt'); window.addEventListener('scroll', function () { fl.classList.toggle('stuck', wide() && fl.getBoundingClientRect().top <= 61); }, { passive: true });
    var was = wide(), rt = 0; window.addEventListener('resize', function () { clearTimeout(rt); rt = setTimeout(function () { if (wide() !== was) { was = wide(); draw(true); if (was) map('map'); } else top_(); }, 150); });
    var k0 = 'normal'; try { k0 = localStorage.getItem('nwcd_map') || 'normal'; } catch (e) {}
    var h0 = (location.hash || '').slice(1).toLowerCase(); if (FRONT && PL[h0]) S.loc = h0;
    draw(true); mode(/^(normal|big|off)$/.test(k0) ? k0 : 'normal'); bottom(); banner();
    // Save a home and compare the saved ones (Jonathan, 30 Dec 2026).
    var sv = D.createElement('script'); sv.src = 'https://nomadmaps.io/coliving-save.js'; sv.async = true;
    sv.onload = function () { if (window.nwSave) { window.nwSave.on(function () { chipRow(); top_(); }); chipRow(); top_(); } }; D.head.appendChild(sv);
    if (!FRONT) { var j = D.createElement('script'); j.type = 'application/ld+json'; j.textContent = JSON.stringify({ '@context': 'https://schema.org', '@type': 'BreadcrumbList', itemListElement: [{ s: '', n: 'Coliving' }].concat(steps().filter(function (p) { return p.pg || p === HERE; })).map(function (p, i) { return { '@type': 'ListItem', position: i + 1, name: p.n, item: 'https://www.nomadwise.io/coliving' + (p.s ? '/' + p.s : '') }; }) }); D.head.appendChild(j); }
    track('coliving_dir_view', { homes: L_.length });
  }

  var CSS = [
    ".nwl{--r:#FF444F;--d:#2C2C2C;--g:#5B6470;--b:#E3E5E8;font-family:Roboto,system-ui,sans-serif;color:var(--d);width:100%;min-width:0;max-width:var(--nwl-w,980px);margin:0 auto;padding:0 0 40px;box-sizing:border-box;text-align:left}",
    ".nwl *,.nwl-sheet *{box-sizing:border-box}",
    ".nwl [hidden],.nwl-sheet[hidden],.nwl-sheet [hidden],.nwl-fab[hidden]{display:none!important}",
    ".nwl-i{width:16px;height:16px;flex:none}",
    ".nwl-chips{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 14px}",
    ".nwl-chip{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border:1px solid #FFF1F2;border-radius:8px;background:#FFF1F2;color:var(--d);font:500 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;white-space:nowrap;margin:0}",
    ".nwl-chip .nwl-i{color:var(--r);width:14px;height:14px}",
    ".nwl-chip:hover{border-color:#FFC2C6}",
    ".nwl-areas{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 10px}",
    ".nwl-areas:empty{display:none}",
    ".nwl-ach{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:500 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;white-space:nowrap;margin:0}",
    ".nwl-ach i{font-style:normal;font-weight:400;color:var(--g)}",
    ".nwl-ach:hover{border-color:#C9CED4}",
    ".nwl-ach.on{background:var(--d);border-color:var(--d);color:#fff}",
    ".nwl-ach.on i{color:#D5D9DE}",
    ".nwl-areas:not(.all) .nwl-ax{display:none}",
    ".nwl-alink{padding:0 0 0 8px;font:500 14px Roboto,system-ui,sans-serif;color:var(--d);text-decoration:none}",
    ".nwl-alink:hover{color:var(--r)}",
    ".nwl-chip.on{background:var(--r);border-color:var(--r);color:#fff}",
    ".nwl-chip.on .nwl-i{color:#fff}",
    ".nwl-chip.on:hover{background:var(--rh,#E63B45);border-color:var(--rh,#E63B45)}",
    ".nwl-bar{display:flex;flex-wrap:wrap;align-items:center;gap:10px 12px;margin:0 0 16px;min-height:40px}",
    ".nwl-count{font-size:14px;color:var(--g);margin-right:auto}",
    ".nwl-count b{color:var(--d);font-weight:500}",
    ".nwl-clear,.nwl-back{border:0;background:none;padding:0 0 0 8px;font:500 14px Roboto,system-ui,sans-serif;color:var(--d);cursor:pointer}",
    ".nwl-clear:hover,.nwl-back:hover{color:var(--r)}",
    ".nwl-sort,.nwl-q{height:40px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:400 14px Roboto,system-ui,sans-serif;margin:0}",
    ".nwl-sort{padding:0 32px 0 12px;appearance:none;-webkit-appearance:none;cursor:pointer;background-image:url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%235B6470' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M6 9l6 6l6-6'/%3E%3C/svg%3E\");background-repeat:no-repeat;background-position:right 10px center;background-size:16px}",
    ".nwl-qw{position:relative;display:flex}",
    ".nwl-qw .nwl-i{position:absolute;left:11px;top:12px;color:var(--g);pointer-events:none}",
    ".nwl-q{width:200px;padding:0 12px 0 34px}",
    ".nwl-sort:focus,.nwl-q:focus{outline:none;border-color:var(--g);box-shadow:0 0 0 3px #EEF0F2}",
    ".nwl-capw{position:relative}",
    ".nwl-cap{display:inline-flex;align-items:center;gap:8px;height:40px;padding:0 12px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:400 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;white-space:nowrap;margin:0}",
    ".nwl-cap.on{border-color:var(--r);background:#FFF1F2;font-weight:500}",
    ".nwl-capp{position:absolute;z-index:1200;top:46px;left:0;width:300px;background:#fff;border:1px solid var(--b);border-radius:8px;box-shadow:0 8px 24px rgba(31,35,40,.14);padding:16px;font-size:13px;line-height:1.4;color:var(--d)}",
    ".nwl-capr{display:flex;justify-content:space-between;align-items:baseline;margin-bottom:10px}.nwl-capr b{font-size:16px;font-weight:500}",
    ".nwl-capi{display:block;width:100%;margin:0;accent-color:#FF444F;cursor:pointer}",
    ".nwl-cape{display:flex;justify-content:space-between;color:var(--g);font-size:12px;margin-top:8px}",
    ".nwl-capp p{color:var(--g);font-size:12px;margin:12px 0 0;padding-top:12px;border-top:1px solid var(--b)}",
    ".nwl-mbar{position:absolute;z-index:1001;left:0;right:0;top:0;height:44px;display:flex;align-items:center;gap:10px;padding:0 10px;background:#fff;border-bottom:1px solid var(--b);white-space:nowrap}",
    "@container (max-width:400px){.nwl-key em{display:none}}",
    ".nwl-btn{display:inline-flex;align-items:center;gap:7px;height:40px;padding:0 14px;border:0;border-radius:8px;background:var(--r);color:#fff;font:500 14px/1 Roboto,system-ui,sans-serif;cursor:pointer;margin:0}",
    ".nwl-btn:hover{background:#E63B45}",
    ".nwl-show{display:none}",
    ".nwl-body{display:grid;grid-template-columns:minmax(0,1fr);gap:24px;align-items:start}",
    ".nwl-grid{display:grid;grid-template-columns:minmax(0,1fr);gap:16px;align-content:start}",
    "@media (max-width:599px){.nwl-card .nwl-ph{aspect-ratio:16/9}}",
    ".nwl-card{display:flex;flex-direction:column;color:var(--d);text-decoration:none;min-width:0;border:1px solid var(--b);border-radius:8px;overflow:hidden;background:#fff;transition:box-shadow .15s ease,border-color .15s ease;--p:12px;--i:12px}",
    ".nwl-card:hover,.nwl-card.hot{border-color:#C9CED4;box-shadow:0 6px 20px rgba(31,35,40,.1)}",
    ".nwl-card{scroll-margin:calc(var(--nwl-top,76px) + 14px) 0 16px}.nwcd .nwl-card.sel{border-color:#FF444F;box-shadow:0 0 0 1px #FF444F,0 6px 20px rgba(31,35,40,.12)}",
    ".nwl-card .nwl-ph{margin:var(--i) var(--i) 0;border-radius:8px}",
    ".nwl-card .nwl-type{margin:12px var(--p) 2px}",
    ".nwl-card .nwl-name{margin:0 var(--p) 8px;font-size:17px}",
    ".nwl-card .nwl-facts{margin-left:var(--p);margin-right:var(--p)}",
    ".nwl-card .nwl-price{margin:8px var(--p) 0}",
    ".nwl-card .nwl-tags{margin:10px var(--p) var(--p)}",
    ".nwl-ph{position:relative;aspect-ratio:4/3;border-radius:8px;overflow:hidden;background:#EEF0F2}",
    ".nwl-ph img,.nwl-mph img{width:100%;height:100%;object-fit:cover;display:block;max-width:none}",
    ".nwl-card:hover .nwl-ph img{transform:scale(1.03)}",
    ".nwl-ph img{transition:transform .25s ease}",
    ".nwl-type{font-size:12px;color:var(--g);margin:10px 0 2px;letter-spacing:.01em}",
    ".nwl-name{font:500 16px/1.3 Roboto,system-ui,sans-serif;color:var(--d);margin:0 0 6px;overflow-wrap:anywhere}",
    ".nwl-card:hover .nwl-name,.nwl-card.hot .nwl-name,.nwl-mini:hover .nwl-mn{color:var(--r)}",
    ".nwl-facts{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:13px;color:var(--d);min-height:18px}",
    ".nwl-f{display:inline-flex;align-items:center;gap:5px;white-space:nowrap}",
    ".nwl-f b{font-weight:500}.nwl-f i{font-style:normal;color:var(--g)}",
    ".nwl-f .nwl-i{color:var(--g);width:15px;height:15px}.nwl-f .nwl-star{color:#F5B400;stroke-width:0}",
    ".nwl-at.on{border-color:var(--r);background-color:#FFF1F2}",
    ".nwl-price{font-size:13px;color:var(--g);margin:6px 0 0;min-height:18px}",
    ".nwl-price b{color:var(--d);font-weight:500}",
    ".nwl-tags{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0 0}",
    ".nwl-tag{display:inline-flex;align-items:center;gap:5px;background:#FFF1F2;color:var(--d);font-size:12px;line-height:1;padding:6px 8px;border-radius:8px;white-space:nowrap}",
    ".nwl-tag .nwl-i{color:var(--r);width:13px;height:13px}",
    ".nwl-none{grid-column:1/-1;border:1px solid var(--b);border-radius:8px;padding:28px 24px;color:var(--g);font-size:15px;line-height:1.5}",
    ".nwl-none-h{font:500 18px/1.3 Roboto,system-ui,sans-serif;color:var(--d);margin:0 0 6px}",
    ".nwl-none p{margin:0 0 16px}",
    ".nwl-none .nwl-clear,.nwl-none .nwl-back{padding:0 14px;color:#fff;font-size:14px}",
    ".nwl-none .nwl-clear:hover,.nwl-none .nwl-back:hover{color:#fff}",
    ".nwl-mapcol{display:none}",
    ".nwl-mapbox{position:relative;z-index:0;isolation:isolate;height:100%;border-radius:8px;overflow:hidden;border:1px solid var(--b);background:#EEF0F2;container-type:inline-size}",
    ".nwl-map{position:absolute;inset:44px 0 0 0;font-family:Roboto,system-ui,sans-serif}",
    ".nwl-mbtns{position:absolute;z-index:1000;top:54px;right:10px;display:flex;gap:8px}",
    ".nwl-mb{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);font:500 13px/1 Roboto,system-ui,sans-serif;cursor:pointer;box-shadow:0 1px 4px rgba(31,35,40,.12);margin:0}",
    ".nwl-mb:hover{border-color:#C9CED4;color:var(--r)}",
    ".nwl-key{display:flex;gap:12px;margin-left:auto;font-size:12px;color:var(--d)}",
    ".nwl-key em{font-style:normal}.nwl-key .nwl-kt{display:inline}",
    ".nwl-key span{display:inline-flex;align-items:center;gap:6px}",
    ".nwl-key i{width:10px;height:10px;border-radius:50%;background:var(--r);display:block}.nwl-key i.f{background:var(--d)}",
    ".nwl-pin{background:none;border:0}",
    ".nwl-pin i{display:block;width:22px;height:22px;border-radius:50%;background:#FF444F;border:2.5px solid #fff;box-shadow:0 1px 4px rgba(0,0,0,.35);transition:transform .12s ease}",
    ".nwl-pin.hot{z-index:9000!important}",
    ".nwl-lab b{position:absolute;left:0;top:0;transform:translate(-50%,-50%);white-space:nowrap;background:#FF444F;color:#fff;border:1.5px solid #fff;border-radius:8px;padding:5px 7px;font:500 12px/1 Roboto,system-ui,sans-serif;box-shadow:0 1px 4px rgba(0,0,0,.35)}",
    ".nwl-lab.hot b,.nwl-lab:hover b{opacity:1;box-shadow:0 0 0 4px rgba(255,68,79,.28),0 1px 4px rgba(0,0,0,.35)}",
    ".nwl-pin.hot i,.nwl-pin:hover i{transform:scale(1.4);opacity:1;box-shadow:0 0 0 4px rgba(255,68,79,.28),0 1px 4px rgba(0,0,0,.35)}",
    ".nwcd-sel{pointer-events:none}.nwcd-sel b{background:#2C2C2C;font-size:14px;padding:8px 10px;border-width:2px;box-shadow:0 2px 10px rgba(0,0,0,.45)}.nwcd-sel.up b{transform:translate(-50%,-165%)}",
    ".nwl-clu{background:none;border:0}",
    ".nwl-clu b{display:flex;align-items:center;justify-content:center;width:34px;height:34px;border-radius:50%;background:#fff;border:2px solid #2C2C2C;color:#2C2C2C;font:500 13px/1 Roboto,system-ui,sans-serif;box-shadow:0 1px 4px rgba(0,0,0,.3)}",
    ".nwl-clu em{position:absolute;left:17px;top:38px;transform:translateX(-50%);white-space:nowrap;font:500 11px/1 Roboto,system-ui,sans-serif;font-style:normal;color:#2C2C2C;background:#fff;border:1px solid #E3E5E8;border-radius:8px;padding:4px 6px;box-shadow:0 1px 3px rgba(0,0,0,.2);pointer-events:none}",
    ".nwl-clu.hot b{border-color:#FF444F;box-shadow:0 0 0 4px rgba(255,68,79,.28)}",
    ".nwl-pop .leaflet-popup-content-wrapper{border-radius:8px;padding:0;box-shadow:0 8px 24px rgba(31,35,40,.2)}",
    ".nwl-pop .leaflet-popup-content{margin:0;width:auto!important;font-family:Roboto,system-ui,sans-serif}",
    ".nwl-mini{display:flex;gap:10px;align-items:stretch;background:#fff;border-radius:8px;color:#2C2C2C;text-decoration:none;padding:8px;width:280px;max-width:78vw}",
    ".nwl-mini .nwl-mph{flex:none;width:84px;height:84px;border-radius:8px;overflow:hidden;background:#EEF0F2}",
    ".nwl-mini .nwl-mt{min-width:0;flex:1;display:flex;flex-direction:column;justify-content:center}",
    ".nwl-mini .nwl-type{margin:0 0 2px;font-size:12px;color:#5B6470}",
    ".nwl-mini .nwl-mn{font:500 15px/1.25 Roboto,system-ui,sans-serif;margin:0 0 4px;color:#2C2C2C;overflow:hidden;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical}",
    ".nwl-mini .nwl-price{margin:3px 0 0}",
    ".nwl-pop a.nwl-mini{color:#2C2C2C}",
    ".nwl-fab{position:fixed;z-index:900;left:50%;bottom:20px;transform:translateX(-50%);height:44px;padding:0 18px;box-shadow:0 4px 14px rgba(31,35,40,.3);font-size:15px;background:#FF444F;color:#fff}",
    ".nwl-fab:hover{background:#E63B45}",
    ".nwl-sheet{position:fixed;inset:0;z-index:2147483000;background:#fff;display:flex;flex-direction:column;font-family:Roboto,system-ui,sans-serif;color:#2C2C2C;--r:#FF444F;--d:#2C2C2C;--g:#5B6470;--b:#E3E5E8}",
    ".nwl-sh-top{display:flex;align-items:center;gap:8px;padding:10px 0 10px 12px;border-bottom:1px solid var(--b);flex:none}",
    ".nwl-x{flex:none;width:40px;height:40px;border:1px solid var(--b);border-radius:8px;background:#fff;color:var(--d);display:flex;align-items:center;justify-content:center;cursor:pointer;padding:0;margin:0}",
    ".nwl-x .nwl-i{width:20px;height:20px}",
    ".nwl-sheet .nwl-chips{flex-wrap:nowrap;overflow-x:auto;margin:0;padding:0 12px 0 0;scrollbar-width:none;-webkit-overflow-scrolling:touch}",
    ".nwl-sheet .nwl-chips::-webkit-scrollbar{display:none}",
    ".nwl-sh-map{position:relative;flex:1;min-height:0}",
    ".nwl-sh-map .nwl-mapbox{border:0;border-radius:0;position:absolute;inset:0;height:auto}",
    ".nwl-sh-map .nwl-mbtns{display:none}",
    ".nwl-strip{position:absolute;z-index:1001;left:0;right:0;bottom:0;display:flex;gap:10px;overflow-x:auto;padding:10px 12px 14px;scroll-snap-type:x mandatory;scrollbar-width:none;-webkit-overflow-scrolling:touch}",
    ".nwl-strip::-webkit-scrollbar{display:none}",
    ".nwl-strip .nwl-mini{flex:none;scroll-snap-align:center;box-shadow:0 2px 10px rgba(31,35,40,.22);border:1px solid transparent}",
    ".nwl-strip .nwl-mini.hot{border-color:var(--r)}",
    ".nwl-strip .nwl-mini{width:86vw;max-width:340px;padding:0;gap:0;overflow:hidden}",
    ".nwl-strip .nwl-mini .nwl-mph{width:120px;height:auto;min-height:120px;border-radius:0}",
    ".nwl-strip .nwl-mini .nwl-mt{padding:10px 12px}",
    ".nwl-strip .nwl-mini .nwl-mn{font-weight:700;font-size:16px}",
    ".nwl-strip .nwl-mini .nwl-price b{font-weight:700}",
    "@media (max-width:991px){",
    " .nwl{max-width:100vw;padding:0 16px 88px}",
    " .nwl-chips{flex-wrap:nowrap;overflow-x:auto;margin:0 -16px 12px;padding:0 16px;scrollbar-width:none;-webkit-overflow-scrolling:touch}",
    " .nwl-chips::-webkit-scrollbar{display:none}",
    " .nwl-areas{flex-wrap:nowrap;overflow-x:auto;margin:0 -16px 10px;padding:0 16px;scrollbar-width:none;-webkit-overflow-scrolling:touch}",
    " .nwl-areas::-webkit-scrollbar{display:none}",
    " .nwl-areas .nwl-ax{display:inline-flex!important}",
    " .nwl-areas .nwl-amore{display:none}",
    " .nwl-count{flex:1 1 100%}",
    " .nwl-capw,.nwl-sort,.nwl-qw{flex:1 1 calc(50% - 6px);min-width:0}",
    " .nwl-capw,.nwl-at{order:1}.nwl-by,.nwl-qw{order:2}",
    " .nwl-q{width:100%;font-size:16px}",
    " .nwl-cap{width:100%;min-width:0;overflow:hidden}",
    " .nwl-capp{width:calc(100vw - 32px);max-width:360px;right:auto}",
    " .nwl-capi{height:36px}",
    "}",
    "@media (min-width:600px) and (max-width:991px){.nwl-grid{grid-template-columns:repeat(2,minmax(0,1fr));gap:24px 16px}}",
    "@media (min-width:992px){",
    " .nwl-flt{position:sticky;top:var(--nwl-nav,0px);z-index:40;background:#fff;margin:-10px -12px 0;padding:10px 12px 0}",
    " .nwl-flt.stuck{border-bottom:1px solid var(--b);box-shadow:0 6px 10px -8px rgba(31,35,40,.25)}",
    " .nwl-fab{display:none!important}",
    " .nwl-grid{gap:28px 20px}",
    " .nwl-m-normal .nwl-body{grid-template-columns:min(660px,calc(64% - 24px)) minmax(0,1fr)}",
    " .nwl-m-normal .nwl-grid{grid-template-columns:repeat(2,minmax(0,1fr))}",
    " .nwl-m-big .nwl-body{grid-template-columns:320px minmax(0,1fr)}",
    " .nwl-m-big .nwl-grid{grid-template-columns:minmax(0,1fr)}",
    " .nwl-m-off .nwl-grid,.nwl-nomap .nwl-grid{grid-template-columns:repeat(3,minmax(0,1fr))!important}",
    " .nwl-m-off .nwl-body,.nwl-nomap .nwl-body{grid-template-columns:minmax(0,1fr)!important}",
    " .nwl-m-normal .nwl-mapcol,.nwl-m-big .nwl-mapcol{display:block;position:sticky;top:var(--nwl-top,76px);height:calc(100vh - var(--nwl-top,76px) - 16px);min-height:360px}",
    " .nwl-nomap .nwl-mapcol{display:none!important}",
    " .nwl-m-off:not(.nwl-nomap) .nwl-show{display:inline-flex}",
    "}",
    "@media (min-width:1200px){",
    " .nwl-m-off .nwl-grid,.nwl-nomap .nwl-grid{grid-template-columns:repeat(4,minmax(0,1fr))!important}",
    "}",
    ".nwl-hph{aspect-ratio:4/3;border-radius:8px;overflow:hidden;background:#EEF0F2;margin:0 0 12px}.nwl-hph img{width:100%;height:100%;object-fit:cover;display:block}",
    ".nwl-hn{margin:2px 0 8px;font:500 17px/1.3 Roboto,system-ui,sans-serif}",
    ".nwl-hf{display:flex;align-items:center;gap:8px;margin:0 0 6px;font-size:14px;line-height:1.35;color:#444B53}.nwl-hf .nwl-i{color:#FF444F}",
    ".nwl-hp{margin:4px 0 0;font-size:13px;line-height:1.4;color:#5B6470}.nwl-hp b{font-size:17px;font-weight:700;color:#2C2C2C}",
    ".nwl-hpin{display:flex!important;align-items:center;justify-content:center;background:#fff;border:2px solid #FF444F;border-radius:8px;color:#FF444F;box-shadow:0 1px 4px rgba(0,0,0,.35)}.nwl-hpin:hover{background:#FFF1F2}",
    ".nwl-hpin.sm .nwl-i{width:12px;height:12px}",
    ".nwl-hpop{display:block;width:264px;padding:10px 10px 12px;color:#2C2C2C!important;text-decoration:none;font-family:Roboto,system-ui,sans-serif}.nwl-hpop .nwl-hph{aspect-ratio:16/9}",
    ".nwl-hkey .nwl-i{color:#FF444F;width:14px;height:14px}",
    ".nwcd{max-width:1152px;--nwl-nav:60px;--nwl-top:76px;position:relative}",
    "@media(min-width:992px){.nwcd:not(.nwl-sheet),.nwcd-w{width:calc(100% - 48px)}.nwcd .nwl-chips{margin-bottom:10px}.nwcd .nwl-bar{margin-bottom:12px}}",
    ".nwl-sheet.nwcd{max-width:none;position:fixed}",
    ".nwcd-hero{margin-top:61px;background:linear-gradient(#fff,#FAFAFA);margin-bottom:16px;font-family:Roboto,system-ui,sans-serif}",
    ".nwcd-w{max-width:1152px;margin:0 auto;padding:18px 0 16px}",
    ".nwcd-bc{display:flex;align-items:center;gap:10px;font-size:14px;line-height:20px;color:#5B6470;margin:0 0 8px}.nwcd-bc a{color:#5B6470;text-decoration:none}.nwcd-bc a:hover{color:#FF444F}.nwcd-bc b{font-weight:500;color:#2C2C2C}.nwcd-bc .nwl-i{width:13px;height:13px;color:#A4ABB3;flex:none}",
    ".nwcd-bc a,.nwcd-bc b{display:inline-flex;align-items:center;gap:6px;white-space:nowrap}.nwcd-fl{width:20px;height:15px;object-fit:cover;border-radius:2px}",
    ".nwcd-sw{position:relative;display:inline-block}.nwcd-sw button{display:inline-flex;align-items:center;gap:6px;border:1px solid #E3E5E8;border-radius:8px;background:#fff;padding:5px 9px;margin:-6px 0;font:500 14px/20px Roboto,system-ui,sans-serif;color:#2C2C2C;cursor:pointer}.nwcd-sw button:hover{border-color:#2C2C2C}.nwcd-sw button .nwl-i{color:#5B6470}",
    ".nwcd-sm{position:absolute;z-index:80;left:0;top:32px;min-width:220px;max-height:320px;overflow:auto;background:#fff;border:1px solid #E3E5E8;border-radius:8px;box-shadow:0 12px 36px rgba(31,35,40,.2);padding:8px}.nwcd-sm[hidden]{display:none}.nwcd-sm em{display:block;padding:4px 8px 6px;font:500 13px/1.4 Roboto,system-ui,sans-serif;color:#5B6470}.nwcd-bc .nwcd-sm a{display:block;padding:7px 8px;border-radius:8px;color:#2C2C2C;font-weight:500}.nwcd-bc .nwcd-sm a:hover{background:#F7F8FA;color:#FF444F}.nwcd-bc .nwcd-sm a[aria-current]{background:#FFF1F2}",
    ".nwcd-hero .nwcd-h1{margin:0;padding:0;font:900 32px/1.2 Roboto,system-ui,sans-serif;color:#101010;text-align:left;max-width:none}",
    ".nwcd-hero .nwcd-sub{margin:4px 0 0;padding:0;font:300 16px/1.45 Roboto,system-ui,sans-serif;color:#5D5D5D;text-align:left;max-width:none}",
    ".nwcd-fit{margin:-2px 12px 8px;font:500 13px/1.3 Roboto,system-ui,sans-serif;color:#D92F3A}",
    ".nwcd .nwcd-no,.nwcd .nwcd-no .nwl-i{color:#5B636E}",
    ".nwcd .nwl-card .nwl-hf{margin:0 12px 6px}.nwcd .nwl-card .nwl-hp{margin:4px 12px 0}.nwcd .nwl-card .nwl-tags:empty{margin:0 0 14px}.nwcd .nwl-card .nwl-type{margin-top:12px}.nwcd .nwl-card .nwcd-last{margin-bottom:14px}",
    ".nwcd-bed{margin:2px 12px 0;font-size:14px;line-height:1.4;color:#5B6470}.nwl-hpop .nwcd-bed{margin:2px 0 0}.nwcd-bed b{font-weight:500;color:#2C2C2C}.nwcd-bed+.nwl-tags{margin-top:10px}.nwcd-mt{font-size:12px;color:#5E6670}.nwcd-mw{font-size:12px;line-height:1.35;color:#444B53}",
    ".nwcd-sec{margin:48px 0 0;border-top:1px solid #E3E5E8;padding-top:32px}.nwcd-sec h2{margin:0 0 4px;font:700 22px/1.3 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcd-s{margin:0 0 18px;font-size:15px;line-height:1.5;color:#5B6470}",
    ".nwcd.nwcd-past .nwl-flt{position:relative!important;top:auto!important;box-shadow:none!important}.nwcd-gone{visibility:hidden}",
    ".nwcd-c2{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:24px;align-items:start}.nwcd-box{border:1px solid #E3E5E8;border-radius:8px;overflow:hidden;background:#fff}",
    ".nwcd-box table{width:100%;border-collapse:collapse;margin:0;font:400 15px/1.4 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcd-box th{font-weight:400;font-size:13px;color:#5B6470;text-align:left;padding:12px 16px}.nwcd-box td{padding:11px 16px;border-top:1px solid #E3E5E8;vertical-align:top}.nwcd-box td:first-child{font-weight:500}.nwcd-box .n{text-align:right}.nwcd-box td b{font-weight:500}.nwcd-box td a{color:#2C2C2C;text-decoration:none}.nwcd-box td a:hover{color:#FF444F}",
    ".nwcd-box tr.off{display:none}.all .nwcd-box tr.off{display:table-row}.nwcd-cm{display:block;width:100%;border:0;border-top:1px solid #E3E5E8;background:#fff;padding:13px 16px;text-align:left;font:500 14px/1.4 Roboto,system-ui,sans-serif;color:#2C2C2C;cursor:pointer}.nwcd-cm:hover{color:#FF444F}",
    ".nwcd-box details+details{border-top:1px solid #E3E5E8}.nwcd-box summary{display:flex;justify-content:space-between;gap:12px;padding:14px 16px;font:500 15px/1.4 Roboto,system-ui,sans-serif;color:#2C2C2C;cursor:pointer;list-style:none}.nwcd-box summary::-webkit-details-marker{display:none}.nwcd-box summary::after{content:'+';color:#5B6470}.nwcd-box details[open] summary::after{content:'\\2212'}.nwcd-box summary:hover{color:#FF444F}.nwcd-box details p{margin:0;padding:0 16px 16px;font:400 15px/1.5 Roboto,system-ui,sans-serif;color:#5B6470}",
    ".nwcd-row4{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:20px}",
    ".nwcd-btn{display:inline-block;margin:20px 0 0;padding:11px 18px;border:1px solid #E3E5E8;border-radius:8px;color:#2C2C2C;text-decoration:none;font:500 15px/1.3 Roboto,system-ui,sans-serif}.nwcd-btn:hover{border-color:#2C2C2C;color:#2C2C2C}",
    ".nwcd-rest{display:flex;flex-wrap:wrap;gap:10px 24px;margin:22px 0 0}.nwcd-rest a{color:#2C2C2C;font:500 14px/1.5 Roboto,system-ui,sans-serif;text-decoration:none}.nwcd-rest a:hover{color:#FF444F}",
    ".nwcd-more{grid-column:1/-1;text-align:center;padding:4px 0}.nwcd-morb{height:44px;padding:0 22px;border:1px solid #E3E5E8;border-radius:8px;background:#fff;color:#2C2C2C;font:500 15px/1 Roboto,system-ui,sans-serif;cursor:pointer}.nwcd-morb:hover{border-color:#2C2C2C}",
    ".nwcd-own{margin:36px 0 0;background:#F7F8FA;border:1px solid #E3E5E8;border-radius:8px;padding:20px;font-size:15px;line-height:1.5;color:#5B6470}.nwcd-own b{display:block;color:#2C2C2C;font-weight:500;font-size:17px;margin-bottom:2px}.nwcd-own a{color:#2C2C2C;font-weight:500;text-decoration:none}.nwcd-own a:hover{color:#FF444F}",
    ".nwcd-ft{margin:16px 0 0;font-size:13px;line-height:1.5;color:#5B6470}",
    ".nwcd-ad{position:relative;display:block;border-radius:8px;overflow:hidden;background:#0B0B0B;align-self:stretch}.nwcd-ad img{display:block;width:100%;height:100%;object-fit:cover}.nwcd-ad span{position:absolute;right:12px;top:12px;font-size:12px;line-height:1;padding:6px 8px;border-radius:8px;background:rgba(11,11,11,.6);color:#fff}",
    ".nwcd .nwl-card.nwcd-pm{border-color:#054a58;box-shadow:inset 0 0 0 1px #054a58}.nwcd-pmt{position:absolute;left:8px;top:8px;padding:6px 9px;border-radius:8px;background:#054a58;color:#fff;font:500 12px/1 Roboto,system-ui,sans-serif}.nwcd-of{margin:6px 12px 0;font-size:14px;line-height:1.4;font-weight:500;color:#054a58}",
    ".nwcd-pmm .nwl-lab:not(.pm):not(.nwcd-sel) b{background:#fff;color:#2C2C2C;border-color:#C9CED4}.nwcd .nwl-lab.pm b{background:#054a58;color:#fff}.nwcd .nwl-hpin.pm{background:#054a58;border-color:#fff;color:#fff}",
    ".nwcd .nwl-lab b{cursor:pointer}.nwl-hpop .nwl-type{margin-top:0}",
    ".nwcd-all{border-color:#2C2C2C!important}.nwcd-all .nwl-i{width:14px;height:14px}",
    ".nwcd-pp{position:absolute;z-index:70;left:0;right:0;top:52px;background:#fff;border:1px solid #E3E5E8;border-radius:8px;box-shadow:0 12px 36px rgba(31,35,40,.2);display:flex;flex-direction:column;max-height:min(600px,calc(100vh - 180px))}",
    ".nwcd-ph{display:flex;gap:8px;padding:14px;border-bottom:1px solid #E3E5E8}.nwcd-ph .nwl-qw{flex:1}.nwcd-ph .nwl-q{width:100%!important;font-size:16px}",
    ".nwcd-pl{overflow:auto;padding:14px 18px 12px}.nwcd-pw{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:6px}.nwcd-pc{display:flex;gap:16px;padding:5px 0;border-top:1px solid #F0F1F3}.nwcd-pw+.nwcd-pc{border-top:0}.nwcd-ps{display:flex;flex-wrap:wrap;gap:0 6px;min-width:0}",
    ".nwcd-pb{text-align:left;border:0;background:none;padding:4px 8px;border-radius:8px;font:500 15px/1.4 Roboto,system-ui,sans-serif;color:#2C2C2C;cursor:pointer}.nwcd-pb i,.nwcd-pt i{font-style:normal;font-weight:400;color:#5B6470;font-size:13px}.nwcd-pb:hover{color:#FF444F}.nwcd-pb.on{background:#FFF1F2}.nwcd-pn{margin:12px 0;color:#5B6470;font-size:15px}",
    ".nwcd-pt{display:flex;align-items:center;align-self:flex-start;gap:10px;flex:none;width:190px;margin-left:-8px;padding:4px 8px;font:700 15px/1.4 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcd-pt .nwcd-fl{flex:none;width:20px;height:15px;margin:0}",
    ".nwcd input[type=search]::-webkit-search-cancel-button{display:none}",
    ".nwcd-lock,.nwcd-lock body{overflow:hidden}",
    "@media(max-width:991px){.nwcd-c2{grid-template-columns:minmax(0,1fr);gap:16px}.nwcd-box th,.nwcd-box td,.nwcd-box .nwcd-cm,.nwcd-box summary,.nwcd-box details p{padding-left:12px;padding-right:12px}.nwcd-w{max-width:none;margin:0 16px;padding:12px 0 14px}.nwcd-hero{margin-bottom:12px}.nwcd-bc{margin-bottom:6px}.nwcd-hero .nwcd-h1{font-size:20px}.nwcd-hero .nwcd-sub{font-size:14px}.nwl.nwcd{max-width:100vw}.nwcd-row4{display:flex;overflow-x:auto;gap:12px;margin-right:-16px;padding-right:16px;scrollbar-width:none}.nwcd-row4>*{flex:0 0 250px}.nwcd-ad img{aspect-ratio:4/5;height:auto}",
    ".nwcd-pp{position:fixed;inset:0;top:0;border:0;border-radius:0;max-height:none;z-index:2147483000}.nwcd-pl{flex:1;padding:12px 16px 24px}.nwcd-pw{flex-wrap:nowrap;overflow-x:auto;margin:0 -16px 6px;padding:0 16px;scrollbar-width:none}.nwcd-pw::-webkit-scrollbar{display:none}.nwcd-pw .nwl-ach{flex:none}.nwcd-pc{display:block;padding:6px 0}.nwcd-pt{width:auto;padding:9px 8px;font-size:16px}.nwcd-ps{padding-left:22px;gap:0 4px}.nwcd-pb{padding:9px 8px;font-size:16px}}",
    "@media(min-width:600px) and (max-width:991px){.nwcd-hero .nwcd-h1{font-size:28px}}",
    "@media(max-width:767px){.nwcd-hero{margin-top:69px}.nwcd-bc .nwcd-far{display:none}.nwcd-sw button{white-space:nowrap}}"
  ].join("\n");

  // ---------------------------------------------------- /coliving/costs
  // "What does coliving cost in 2027?" (mock-up A, Jonathan, 1 Jan 2027). The
  // words come from the page itself (scripts/coliving_costs.py); here they
  // get their boxes, tables and bars. A line that does not fit stays a line.
  function costPage() {
    var host = D.querySelector('[data-cl=page]'), h1 = host && host.querySelector('h1'), ul = host && [].filter.call(host.querySelectorAll('ul'), function (u) { return /half start at/.test(u.textContent); })[0];
    if (!h1 || !ul) return show();
    var st = D.createElement('style'); st.textContent = CSS + CSSC; D.head.appendChild(st);
    var hero = D.createElement('div'), lead = '', secs = [], cur = null, blk = null, text = ul.parentNode;
    function li(u) { return [].map.call(u.children, function (x) { var b = x.querySelector('strong') || x, a = x.querySelector('a'), n = b.textContent.trim(); return { n: n, to: a ? a.getAttribute('href') : '', t: x.textContent.trim().slice(n.length).replace(/^\s*:\s*/, '') }; }); }
    function name(r) { return r.to ? '<a href="' + esc(r.to) + '">' + esc(r.n) + '</a>' : esc(r.n); }
    function draw(u, first) {
      var L = li(u), m;
      if (L.every(function (r) { return /half start at/.test(r.t); })) return '<div class="nwcc-st">' + L.map(function (r) { m = /^(\d+) homes, half start at (.+) a (\w+) or less, (cheapest .+)$/.exec(r.t); return m ? '<div><span>' + esc(r.n) + ', half of ' + m[1] + ' homes start at</span><b>' + esc(m[2]) + ' <i>a ' + m[3] + ' or less</i></b><span>' + esc(m[4].charAt(0).toUpperCase() + m[4].slice(1)) + '</span></div>' : ''; }).join('') + '</div>';
      if (L.every(function (r) { return /^\d+ homes, lowest .+, half at or below .+$/.test(r.t); })) return '<div class="nwcd-box"><table><thead><tr><th scope="col">' + first + '</th><th scope="col" class="n">Homes</th><th scope="col" class="n">Lowest</th><th scope="col" class="n">Half start at or below</th></tr></thead><tbody>' + L.map(function (r) { m = /^(\d+) homes, lowest (.+), half at or below (.+)$/.exec(r.t); return '<tr><td>' + name(r) + '</td><td class="n">' + m[1] + '</td><td class="n">' + esc(m[2]) + '</td><td class="n"><b>' + esc(m[3]) + '</b></td></tr>'; }).join('') + '</tbody></table></div>';
      if (L.every(function (r) { return /^\d+ of \d+ homes$/.test(r.t); })) return '<div class="nwcc-bars">' + L.map(function (r) { m = /^(\d+) of (\d+)/.exec(r.t); return '<div><span>' + esc(r.n) + '</span><span class="nwcc-bar" aria-hidden="true"><i style="width:' + (100 * m[1] / m[2]).toFixed(1) + '%"></i></span><b>' + m[1] + '</b></div>'; }).join('') + '</div>';
      return '<ul>' + u.innerHTML + '</ul>';
    }
    [].forEach.call(text.children, function (el) {
      var t = el.textContent.trim(); if (!t || el.contains(h1)) return;
      if (el.tagName === 'H2') { secs.push(cur = { h: t, top: '', b: [] }); blk = null; }
      else if (el.tagName === 'H3' && cur) cur.b.push(blk = { h: t, x: '', tab: false });
      else {
        var w = el.tagName === 'UL' ? draw(el, blk && /country/.test(blk.h) ? 'Country' : 'Place') : el.tagName === 'P' ? '<p>' + el.innerHTML + '</p>' : '';
        if (blk) { blk.x += w; if (el.tagName === 'UL') blk.tab = true; } else if (cur) cur.top += w; else lead += w;
      }
    });
    hero.className = 'nwcd-hero'; hero.innerHTML = '<div class="nwcd-w nwcc-top"><nav class="nwcd-bc" aria-label="Breadcrumb"><a href="/coliving">Coliving</a>' + ico('M9 6l6 6l-6 6') + '<b>What it costs</b></nav></div>';
    h1.className = 'nwcd-h1'; hero.firstChild.appendChild(h1);
    var le = D.createElement('div'); le.className = 'nwcc-lead'; le.innerHTML = lead; hero.firstChild.appendChild(le);
    root = D.createElement('main'); root.className = 'nwl nwcd nwcc';
    root.innerHTML = secs.map(function (s) {
      var tabs = s.b.filter(function (b) { return b.tab; }), says = s.b.filter(function (b) { return !b.tab; }), q = s.h === 'Use these numbers', cta = /^Find a home/.test(s.h);
      function one(b) { return '<h3>' + esc(b.h) + '</h3>' + b.x; }
      return '<section class="nwcc-sec' + (q || s.h === 'How we counted' ? ' nwcc-half' : '') + '"' + (q ? ' id="nwcc-use"' : cta ? ' id="nwcc-go"' : '') + '><h2>' + esc(s.h) + '</h2>' + s.top + (s.b.length ? '<div class="nwcc-g">' + tabs.map(function (b) { return '<div>' + one(b) + '</div>'; }).join('') + (says.length ? '<div class="nwcc-say">' + says.map(one).join('') + '</div>' : '') + '</div>' : '') + '</section>';
    }).join('');
    host.parentNode.insertBefore(hero, host); host.parentNode.insertBefore(root, host); host.parentNode.removeChild(host); H.classList.add('nwcd-on');
    var use = D.getElementById('nwcc-use'), src = use && use.lastElementChild;
    if (src && /^Source:/.test(src.textContent)) {
      src.className = 'nwcc-src';
      var bt = D.createElement('button'); bt.type = 'button'; bt.className = 'nwcd-morb'; bt.textContent = 'Copy the source line'; use.appendChild(bt);
      bt.onclick = function () {
        track('coliving_costs_copy');
        function pickIt() { var r = D.createRange(), g = window.getSelection(); r.selectNodeContents(src); g.removeAllRanges(); g.addRange(r); bt.textContent = 'Selected, now copy it'; }
        try { navigator.clipboard.writeText(src.textContent.trim()).then(function () { bt.textContent = 'Copied'; }, pickIt); } catch (e) { pickIt(); }
      };
    }
    root.addEventListener('click', function (ev) { var a = ev.target.closest && ev.target.closest('a'); if (a) track('coliving_costs_link', { to: a.getAttribute('href') }); });
    var j = D.createElement('script'); j.type = 'application/ld+json'; j.textContent = JSON.stringify({ '@context': 'https://schema.org', '@type': 'BreadcrumbList', itemListElement: [{ '@type': 'ListItem', position: 1, name: 'Coliving', item: 'https://www.nomadwise.io/coliving' }, { '@type': 'ListItem', position: 2, name: 'What it costs', item: 'https://www.nomadwise.io/coliving/costs' }] }); D.head.appendChild(j);
    track('coliving_costs_view'); show();
  }
  var CSSC = [
    "",
    ".nwcc-top.nwcd-w{padding-bottom:24px}.nwcd-hero .nwcc-top .nwcd-h1{font-size:40px}.nwcc-lead p{margin:12px 0 0;max-width:760px;font:400 18px/1.5 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcc-lead .nwcc-st+p{font-size:14px;color:#5B6470}",
    ".nwcc-st{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:16px;margin:22px 0 0}.nwcc-st>div{display:flex;flex-direction:column;gap:4px;border:1px solid #E3E5E8;border-radius:8px;background:#fff;padding:18px 20px;font:400 15px/1.45 Roboto,system-ui,sans-serif;color:#5B6470}.nwcc-st b{font:700 32px/1.25 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcc-st i{font:400 15px/1.3 Roboto,system-ui,sans-serif;color:#5B6470;white-space:nowrap}",
    ".nwcc{display:flex;flex-wrap:wrap;gap:48px 24px;padding-top:20px}.nwcc-sec{flex:1 1 100%;min-width:0}.nwcc h2{margin:0;font:700 24px/1.3 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcc h3{margin:0 0 10px;font:700 17px/1.35 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcc p{margin:6px 0 0;max-width:720px;font:400 16px/1.5 Roboto,system-ui,sans-serif;color:#5B6470}",
    ".nwcc-g{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:28px 24px;align-items:start;margin-top:22px}.nwcc-g p{font-size:15px;margin-top:10px}.nwcc .nwcd-box thead th{font-weight:500;background:#FAFAFA;vertical-align:bottom}.nwcc .nwcd-box td b{font-weight:700}.nwcc .nwcd-box td a{display:inline-block}",
    ".nwcc-say{border:1px solid #E3E5E8;border-radius:8px;padding:20px}.nwcc-say h3{margin:0}.nwcc-say p{margin:6px 0 0;color:#2C2C2C;font-size:16px}.nwcc-say p+h3{margin-top:20px}",
    ".nwcc-bars{max-width:760px;display:grid;gap:12px;margin-top:20px;font:400 16px/1.4 Roboto,system-ui,sans-serif;color:#2C2C2C}.nwcc-bars>div{display:grid;grid-template-columns:150px minmax(0,1fr) 40px;gap:12px;align-items:center}.nwcc-bars b{text-align:right}.nwcc-bar{display:block;height:14px;border-radius:4px;background:#FFF1F2;overflow:hidden}.nwcc-bar i{display:block;height:14px;border-radius:4px;background:#FF444F}",
    ".nwcc .nwcc-half{flex:1 1 320px;border:1px solid #E3E5E8;border-radius:8px;padding:22px}.nwcc-half h2{font-size:20px}.nwcc .nwcc-src{margin:14px 0;padding:14px;border-radius:8px;background:#FAFAFA;color:#2C2C2C;font-size:15px;overflow-wrap:anywhere}",
    ".nwcc #nwcc-go a{display:inline-flex;align-items:center;justify-content:center;min-height:48px;margin-top:8px;padding:0 22px;border-radius:8px;background:#FF444F;color:#fff;font-weight:700;text-decoration:none}.nwcc #nwcc-go a:hover{background:#E63B45}",
    "@media(max-width:991px){.nwcc-g{grid-template-columns:minmax(0,1fr)}.nwcd-hero .nwcc-top .nwcd-h1{font-size:28px}.nwcc-lead p{font-size:16px}.nwcc{gap:36px 16px}.nwcc h2{font-size:22px}.nwcc-half h2{font-size:20px}.nwcc .nwcd-box th,.nwcc .nwcd-box td{padding:11px 8px;font-size:14px}.nwcc .nwcd-box th{font-size:13px}.nwcc .nwcd-box th:first-child,.nwcc .nwcd-box td:first-child{padding-left:12px}.nwcc .nwcd-box th:last-child,.nwcc .nwcd-box td:last-child{padding-right:12px}.nwcc .nwcd-box th:last-child{width:30%}.nwcc-bars>div{grid-template-columns:118px minmax(0,1fr) 34px}.nwcc-st{grid-template-columns:minmax(0,1fr);gap:12px}}"
  ].join("\n");

  function start() {
    if (SLUG === 'costs') return costPage();
    fetch(SB + '/rest/v1/rpc/coliving_dir', { method: 'POST', headers: { apikey: SBK, Authorization: 'Bearer ' + SBK, 'Content-Type': 'application/json' }, body: '{}' })
      .then(function (r) { return r.ok ? r.json() : null; }).then(function (j) {
        if (!j || !j.homes || !j.homes.length) return show();
        COSTS = !!j.costs;
        (j.places || []).forEach(function (p) { PL[p.s] = p; });
        ALL = j.homes.filter(function (h) { h.r = h.r || []; return PL[h.g]; });
        if (!FRONT) { HERE = PL[SLUG]; if (!HERE) return show(); LV = HERE.lv || 'r'; }
        L_ = FRONT ? ALL : ALL.filter(function (h) { return (LV === 'c' ? h.y : LV === 'l' ? h.k : h.g) === SLUG; });
        OUT = FRONT ? [] : ALL.filter(function (h) { return L_.indexOf(h) < 0; });
        money(); build(); show();
      }).catch(show);
  }
  if (D.readyState === 'loading') D.addEventListener('DOMContentLoaded', start); else start();
})();
