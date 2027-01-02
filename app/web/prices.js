/* Price cards and one-price enquiries on nomadwise.io listing pages
 * (migration 243; mockup approved by Jonathan, 3 Nov 2026).
 *
 * Loaded on every nomadwise.io page from https://nomadmaps.io/prices.js
 * by a small Webflow site script; does something only on a coworking
 * listing page (/coworking/<slug>) whose prices are switched on in Nomad
 * Maps (sync_settings 'price_cards': OUR HQ first, then every page).
 *
 * Under the description: on a computer a price list (each group with a
 * small photo, its "From" price, and every price with its own Request
 * button); on a phone tabs, one group at a time with its photo. Request
 * opens a pop-up (sliding up full screen on a phone) with that price
 * already chosen: how many people, when (a calendar; for a meeting room
 * also the start time and how long), name, email, an optional note.
 *
 * Sending goes through the page's own enquiry form (the "Research
 * Form" pop-up), so it reaches Nomad Maps like every enquiry does: the
 * import every ten minutes, then to the space or held for Premium
 * (free pages: 2 enquiries, migration 215). Nothing else on the page is
 * changed; the old booking-engine parts stay hidden as they are.
 *
 * The build fills in the two values below (scripts/export_map.py).
 */
(function () {
  'use strict';
  var URL_ = '__NW_SUPABASE_URL__';
  var KEY = '__NW_SUPABASE_KEY__';
  if (URL_.indexOf('__') === 0 || KEY.indexOf('__') === 0) return;
  if (window.__nwPrices) return;
  // A coliving home has its own address, /coliving/<slug>, and a lighter
  // Webflow page (23 Dec 2026); the layout is coliving.js on both.
  var m = /^\/(?:coworking|coliving)\/([a-z0-9-]+)\/?$/i.exec(location.pathname || '');
  // An area page ("Meeting rooms in Shoreditch", /workspace/<slug>):
  // each Request button opens this same pop-up on the area page itself,
  // for that space and price (Jonathan, 22 Nov 2026). Sending goes
  // through that space's own page, loaded out of sight (see areaFrame).
  var AREA = !m && /^\/workspace\/[a-z0-9-]+\/?$/i.test(location.pathname || '');
  // A space's page loaded out of sight by an area page: no price list
  // and no page count, only the form the area page sends through.
  var FRAMED = false;
  try { FRAMED = window.top !== window.self; } catch (e) { FRAMED = true; }
  if (!m && !AREA) return;
  // Area pages start and end where the header and footer do, like every
  // other page (Jonathan, 25 Dec 2026). The template says 1160px.
  if (AREA) {
    var ast = document.createElement('style');
    ast.textContent = '[data-aw=wrap]{max-width:1200px!important}';
    (document.head || document.documentElement).appendChild(ast);
  }
  window.__nwPrices = true;
  var SLUG = m ? m[1].toLowerCase() : '';
  var AREA_PIC = '', AREA_BTN = null;

  var RED = '#FF444F', TEAL = '#05434F';
  var GROUPS = [
    ['coworking', 'Coworking'],
    ['private_office', 'Private offices'],
    ['meeting_room', 'Meeting rooms'],
    ['other', 'Other']
  ];
  var PER = { hour: '/hr', 'half day': '/half day', day: '/day', week: '/wk', month: '/mo', year: '/yr' };
  var PER_LONG = { hour: '/hour', 'half day': '/half day', day: '/day', week: '/week', month: '/month', year: '/year' };
  var BY = { hour: 'the hour', 'half day': 'the half day', day: 'the day', week: 'the week', month: 'the month', year: 'the year' };

  var data = null;      // {space, groups:[...]} once loaded
  var root = null;      // our section
  var sheet = null;     // the phone enquiry sheet
  var S = {
    tab: 0, more: {}, bad: null, picked: null, sent: false, sending: false, error: '',
    calOpen: false, monthOffset: 0, date: null, flexible: false,
    people: 'Just me', time: '10:00', length: '1 hour',
    name: '', email: '', message: '', news: false, sheetOpen: false, focusKey: null
  };

  // "Want to also send your request to these spaces?" on the Request
  // sent screen (Jonathan, 27 Nov 2026; see alsoHtml below).
  var ALSO = { list: [], on: {}, st: {}, pics: {}, busy: false, did: 0, detail: null };
  // What each nearby space's own page says (photos, features, hours,
  // area, map) and its full price list, read once when first needed.
  var INFO = {}, DET = {};
  // Which of a space's photos its card is showing.
  var PH = {};
  // A look at the Request sent screen without sending anything
  // (/coworking/<slug>?show=sent; see sentDemo).
  var DEMO = false;
  // A request sent from the site's own pop-up (a page with no prices):
  // what the visitor wrote, so the same can go to spaces nearby.
  var SITE = null;
  var SPACE = '';
  function spaceName() { return (data && data.space && data.space !== 'this space' ? data.space : SPACE) || 'this space'; }

  // ------------------------------------------------------------ helpers
  function esc(t) {
    return String(t == null ? '' : t).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function track(ev, props) {
    try { if (window.posthog && window.posthog.capture) window.posthog.capture(ev, props || {}); } catch (e) {}
  }
  // Does the visitor reach the box on a listing, and for how long is it
  // on screen? (Jonathan, 10 Dec 2026: most visitors never touch it;
  // this tells "never reached" apart from "reached and passed".)
  var BOXW = null;
  function boxWatch(box, kind) {
    if (BOXW || !box || !('IntersectionObserver' in window)) return;
    var t0 = (window.performance && performance.now) ? performance.now() : 0;
    var w = BOXW = { kind: kind, seen: false, vis: 0, since: 0, acted: false, sent: false, timer: 0 };
    function now() { return (window.performance && performance.now) ? performance.now() : Date.now(); }
    function phone() { return window.matchMedia ? !window.matchMedia('(min-width:768px)').matches : false; }
    function pos() { var t = Math.round(box.getBoundingClientRect().top + (window.scrollY || 0)), vh = window.innerHeight || 0; return { box_top: t, screens_down: vh ? Math.round(t / vh * 10) / 10 : null }; }
    box.addEventListener('click', function () { w.acted = true; }, true);
    var io = new IntersectionObserver(function (es) {
      es.forEach(function (e) {
        var on = e.isIntersecting && e.intersectionRatio >= 0.4;
        if (on && !w.since) {
          w.since = now();
          if (!w.seen) w.timer = setTimeout(function () {
            if (w.seen || !w.since) return;
            w.seen = true;
            var p = pos();
            track('prices_box_seen', { slug: SLUG, kind: kind, secs: Math.round((now() - t0) / 1000),
              box_top: p.box_top, screens_down: p.screens_down, device: phone() ? 'phone' : 'computer' });
          }, 1000);
        } else if (!on && w.since) {
          w.vis += now() - w.since; w.since = 0; clearTimeout(w.timer);
        }
      });
    }, { threshold: [0, 0.4, 1] });
    io.observe(box);
    function leave() {
      if (w.sent) return; w.sent = true;
      if (w.since) { w.vis += now() - w.since; w.since = 0; }
      var p = pos();
      track('prices_box_left', { slug: SLUG, kind: kind, seen: w.seen, secs_on_screen: Math.round(w.vis / 1000), acted: w.acted,
        secs_on_page: Math.round((now() - t0) / 1000), box_top: p.box_top, screens_down: p.screens_down, device: phone() ? 'phone' : 'computer' });
    }
    window.addEventListener('pagehide', leave);
    document.addEventListener('visibilitychange', function () { if (document.visibilityState === 'hidden') leave(); });
  }
  // The price as a row shows it: the usual price struck through, then
  // ours, then a small "Nomadwise discount" mark.
  // The price in three parts ("from", the amount, "/mo"), so a design
  // can make only the amount bold. Without extra styling it reads
  // exactly as before.
  function priceParts(text) {
    var m = /^(from\s+)?([^\s\d]*\d[\d,.]*)(.*)$/i.exec(text || '');
    if (!m) return esc(text || '');
    return (m[1] ? '<span class="nwp-pre">' + esc(m[1]) + '</span>' : '') + '<span class="nwp-amt">' + esc(m[2]) + '</span>' +
      (m[3] ? '<span class="nwp-unit">' + esc(m[3]) + '</span>' : '');
  }
  function priceHtml(it) {
    if (!it.was) return priceParts(it.priceText);
    return '<s class="nwp-was">' + esc(it.was) + '</s>' + priceParts(it.priceText) +
      '<em class="nwp-deal">Nomadwise discount</em>';
  }
  function today0() { var d = new Date(); d.setHours(0, 0, 0, 0); return d; }
  function addDays(d, n) { var x = new Date(d); x.setDate(x.getDate() + n); return x; }
  function nextMonday() { var t = today0(); return addDays(t, ((8 - t.getDay()) % 7) || 7); }
  // The days of the week the space is closed (0 = Sunday), from its
  // opening hours; the date a request starts on skips them (Jonathan,
  // 22 Nov 2026). The visitor can still pick any date.
  var SHUT = [];
  function openDay(d) {
    for (var i = 0; i < 7 && SHUT.indexOf(d.getDay()) >= 0; i++) d = addDays(d, 1);
    return d;
  }
  function sameDay(a, b) { return a && b && a.getTime() === b.getTime(); }
  // A request by the hour never asks for a time that has gone
  // (Jonathan, 23 Nov 2026, after a test asked for 10:00 on a day that
  // was already 13:57). By the visitor's own clock: the page does not
  // know the space's time zone.
  var HOUR_FIRST = 7, HOUR_LAST = 20;
  function firstHourOn(d) {
    if (!d || !sameDay(d, today0())) return HOUR_FIRST;
    return Math.max(HOUR_FIRST, new Date().getHours() + 1);
  }
  function hourText(h) { return (h < 10 ? '0' : '') + h + ':00'; }
  // Moves the day and time on when they have passed; true when it did.
  function keepAhead(kind) {
    if (kind !== 'hour' || S.flexible || !S.date) return false;
    var moved = false, t = today0();
    if (S.date < t) { S.date = t; moved = true; }
    if (firstHourOn(S.date) > HOUR_LAST) {
      S.date = openDay(addDays(t, 1)); moved = true;
    }
    if (moved) S.monthOffset = (S.date.getFullYear() - t.getFullYear()) * 12 + S.date.getMonth() - t.getMonth();
    var first = firstHourOn(S.date);
    if (parseInt(S.time, 10) < first) { S.time = hourText(first); moved = true; }
    return moved;
  }
  function fmtDate(d, long) {
    return d.toLocaleDateString('en-GB', long
      ? { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }
      : { weekday: 'short', day: 'numeric', month: 'long' });
  }
  function money(amount, currency, label) {
    if (label) return String(label).trim();
    if (amount == null || amount === '') return 'Price on request';
    var n = Number(amount);
    // Pounds, euros and dollars have a sign everybody reads; any other
    // currency is the number and its code, "790,000 COP" (migration 446).
    if (currency && !/^(EUR|GBP|USD)$/.test(currency)) return n.toLocaleString('en-GB', { maximumFractionDigits: n % 1 ? 2 : 0 }) + ' ' + currency;
    try {
      return new Intl.NumberFormat('en-GB', { style: 'currency', currency: currency || 'EUR',
        maximumFractionDigits: n % 1 ? 2 : 0 }).format(n);
    } catch (e) { return n + ' ' + (currency || ''); }
  }

  // What a price is for: its period, a shorter name and its note.
  function periodOf(name, details, cat) {
    var n = String(name || '').toLowerCase().replace(/-/g, ' ');
    var b = /\((hour|half day|day|week|month|year)\)\s*$/.exec(n);
    if (b) return b[1];
    // "1 Month (Hot Desk)", "Meeting Room 1 Hour": one of a unit is that
    // unit (benchmark, 23 Nov 2026: every price shows its unit).
    var one = /(^|[^\d.,])(1|one)\s*(hour|day|week|month|year)\b(?!s)/.exec(n);
    if (one && !/\b(?!1\b)\d+\s*(hour|day|week|month|year)s?\b/.test(n.replace(one[0], ' '))) return one[3];
    // A bundle ("10 Day Passes", "Hourly Pass - 100 Hours") is one price
    // for the lot: no period.
    if (/\b\d+\s*(hour|day|week|month)s?\b/.test(n)) return null;
    // The name first, then the price's own words, exact phrases only.
    if (/\bhalf day\b/.test(n)) return 'half day';
    if (/\bhourly\b|\bper hour\b/.test(n)) return 'hour';
    if (/\bmonth(ly)?\b/.test(n)) return 'month';
    if (/\bweek(ly)?\b/.test(n)) return 'week';
    if (/\byear(ly)?\b|\bannual\b/.test(n)) return 'year';
    if (/\bday pass\b|\bfull day\b|\bdaily\b|\b1 day\b/.test(n)) return 'day';
    var d = details.join(' | ').toLowerCase();
    if (/\b(price )?per hour\b|\ban hour\b/.test(d)) return 'hour';
    if (/\b(price )?per month\b|\ba month\b|^monthly\b|\| monthly\b/.test(d)) return 'month';
    if (/\b(price )?per week\b|\ba week\b/.test(d)) return 'week';
    if (/\b(price )?per day\b/.test(d)) return 'day';
    if (cat === 'meeting_room') return 'hour';
    if (cat === 'private_office') return 'month';
    return null;
  }
  function shape(raw) {
    var groups = {};
    var vatWords = null, vatSame = true;
    (raw.prices || []).forEach(function (p, pi) {
      var cat = GROUPS.some(function (g) { return g[0] === p.category; }) ? p.category : 'other';
      var details = (p.details || []).map(function (x) { return String(x || '').trim(); }).filter(Boolean);
      var period = periodOf(p.name, details, cat);
      var name = String(p.name || '').replace(/\s*\((hour|half day|day|week|month|year)\)\s*$/i, '').trim();
      // "Meeting room Tokyo" reads as "Tokyo" under Meeting rooms, but a
      // room the space calls "Meeting Room 1" or "Meeting Room LG.02"
      // keeps its name: the space has to recognise it in a request.
      if (cat === 'meeting_room' && /^meeting room\s+[a-z]{3,}/i.test(name) && !/^meeting room\s+\S*[\d.&]/i.test(name)) name = name.replace(/^meeting room\s+/i, '');
      var label = money(p.amount, p.currency, p.label);
      // Webflow's "Starting from" marks the price shown on a phone, not
      // a "from" price: "from" comes only from the price's own words.
      var from = false;
      // A label that already says "From £118" is a "from" price: keep
      // the word out of the label so it is never written twice.
      if (/^from\s+\S/i.test(label)) { from = true; label = label.replace(/^from\s+/i, ''); }
      var vat = null;
      var notes = details.filter(function (d) {
        var l = d.toLowerCase();
        if (/^(per|a|an) (hour|day|week|month|year)$|^monthly$|^daily$|^hourly$/.test(l) && period) return false;
        if (/^price per room, per (hour|day)$|^per (person|desk), per (month|day)$|^per desk$/.test(l) && period) return false;
        if (/\bvat\b/.test(l) && d.length < 30) { vat = d; return false; }
        if (/^from\b/.test(l) && l.indexOf(label.toLowerCase()) >= 0) { from = true; return false; }
        return true;
      });
      if (pi === 0) vatWords = vat; else if (vatWords !== vat) vatSame = false;
      var item = {
        id: p.id, cat: cat, name: name || String(p.name || 'Price'),
        full: cat === 'meeting_room' && name && !/meeting|room/i.test(name) ? 'Meeting room ' + name : (name || p.name),
        amount: p.amount == null ? null : Number(p.amount), currency: p.currency,
        label: label, period: period, from: from,
        note: notes.slice(0, 2).join(' · '),
        priceText: (from ? 'from ' : '') + label + (period && p.amount != null ? ' ' + PER[period] : ''),
        // A price the space gives Nomadwise visitors: its usual price is
        // shown struck through beside it (Jonathan, 22 Nov 2026).
        was: p.was ? String(p.was) : '',
        // The space's own words say the price is for each person, so a
        // team total may be worked out from it (listing redesign, step 2).
        perPerson: /\bper (person|desk|member|seat)\b|\bp\.?p\.?\b|\/\s*(person|desk)/i.test(String(p.name || '') + ' | ' + details.join(' | '))
      };
      item.askText = item.priceText + (item.was ? ', Nomadwise discount, usually ' + item.was : '');
      (groups[cat] = groups[cat] || []).push(item);
    });
    var out = [];
    GROUPS.forEach(function (g) {
      var items = groups[g[0]];
      if (!items || !items.length) return;
      var priced = items.filter(function (i) { return i.amount != null; });
      var cur0 = priced.length ? priced[0].currency : null;
      var oneCur = priced.every(function (i) { return i.currency === cur0; });
      // The "from" price is the lowest one that says per what, so the
      // first number a visitor sees always has its unit; a group with no
      // such price falls back to its lowest price.
      var withUnit = priced.filter(function (i) { return i.period; });
      var pool = withUnit.length ? withUnit : priced;
      var low = oneCur ? pool.slice().sort(function (a, b) { return a.amount - b.amount; })[0] : pool[0];
      var periods = [];
      items.forEach(function (i) { if (i.period && periods.indexOf(i.period) < 0) periods.push(i.period); });
      var caps = [];
      items.forEach(function (i) {
        var c = /up to (\d+)/i.exec(i.note); if (c && caps.indexOf(+c[1]) < 0) caps.push(+c[1]);
      });
      var spec;
      // "4 to 12 people" only when the sizes differ ("3 to 3" never shows).
      if (caps.length > 1) spec = Math.min.apply(null, caps) + ' to ' + Math.max.apply(null, caps) + ' people';
      else spec = items.length + (items.length === 1 ? ' option' : ' options');
      if (periods.length) spec += ' · by ' + periods.map(function (x) { return BY[x]; }).join(' or ').replace(/ or the /g, ' or ');
      out.push({
        key: g[0], title: g[1], items: items, spec: spec,
        fromWord: low && (items.length > 1 || low.from) ? 'From' : '',
        // No priced option in the group: the top says "Price on request"
        // where the price would stand (it read "Ask" until 23 Nov 2026).
        price: low ? low.label : '',
        per: low && low.period ? PER_LONG[low.period] : ''
      });
    });
    return {
      space: raw.space || 'this space', groups: out, vat: vatSame && vatWords ? vatWords : '',
      checked: checkedWords(raw.checked_on),
      site: /^https?:\/\//i.test(raw.website || '') ? String(raw.website) : ''
    };
  }

  // "checked November 2026": the month the prices were last checked
  // (Jonathan, 23 Nov 2026). Only the month, and only while the check
  // is under six months old, so the page never shows a stale date.
  function checkedWords(day) {
    var m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(day || ''));
    if (!m) return '';
    var d = new Date(+m[1], +m[2] - 1, +m[3]);
    var age = (Date.now() - d.getTime()) / 86400000;
    if (isNaN(age) || age < -2 || age > 183) return '';
    return 'checked ' + d.toLocaleDateString('en-GB', { month: 'long', year: 'numeric' });
  }

  function pickedItem() {
    if (!data || !S.picked) return null;
    for (var i = 0; i < data.groups.length; i++) {
      for (var j = 0; j < data.groups[i].items.length; j++) {
        if (data.groups[i].items[j].id === S.picked) return data.groups[i].items[j];
      }
    }
    return null;
  }
  function kindOf(it) {
    if (!it) return 'start';
    if (it.period === 'day') return 'day';
    if (it.period === 'hour' || it.period === 'half day' || (it.cat === 'meeting_room' && !it.period)) return 'hour';
    // A pass with no unit given whose name says it is for hours or a day
    // ("4 hour pass", "Day pass") is used on one day: "Which day?", not
    // "When would you like to start?" (Jonathan, 10 Dec 2026, Monday).
    if (!it.period && /\b(hours?|hrs?|half[- ]day|day)\b/i.test(String(it.full || it.name || '')) && !/\b(week|month|year|membership|weekly|monthly|yearly|annual)\b/i.test(String(it.full || it.name || ''))) return 'day';
    return 'start';
  }

  // ------------------------------------------------------------- styles
  // Jonathan, 3 Nov 2026: on a computer a price list (every price with its
  // own Request button, a small photo per group); on a phone tabs (one
  // group at a time, its photo at full width). Request opens a pop-up
  // with the form: "super slick, as if we are a fully funded series A
  // SaaS". Motion is turned off for people who ask their device for less.
  function addStyles() {
    if (document.getElementById('nwp-css')) return;
    var EASE = 'cubic-bezier(.2,.8,.2,1)';
    var css = [
      '.nwp,.nwp-sheet{--nwp-red:' + RED + ';--nwp-red-ink:#D7303A;--nwp-teal:#2C2C2C;--nwp-ink:#2C2C2C;--nwp-muted:#5E6670;--nwp-line:rgba(0,0,0,.08);--nwp-soft:#F8F8FA}',
      '.nwp *,.nwp-sheet *{box-sizing:border-box}',
      '.nwp label,.nwp-sheet label{margin:0;font-weight:400}',
      '.nwp{margin:28px 0 36px;font-family:inherit;color:var(--nwp-ink);scroll-margin-top:84px;animation:nwp-in .35s ' + EASE + ' both}',
      '.nwp-mr{list-style:none;margin:0;padding:0;border-top:1px solid rgba(0,0,0,.05)}',
      '.nwp-more{display:block;width:100%;min-height:44px;margin:0;padding:0;border:0;background:transparent;font-family:inherit;font-size:14.5px;font-weight:500;color:var(--nwp-ink);text-decoration:none;text-align:center;cursor:pointer}',
      '.nwp-more:hover,.nwp-site:hover,.nwp-trust a:hover{color:var(--nwp-red)}',
      '.nwp-addr{display:flex;flex-wrap:wrap;align-items:baseline;gap:0 8px;margin:2px 0 8px;font-family:Roboto,sans-serif;font-size:14px;line-height:1.4;color:#5E6670}',
      '.nwp-addr span{white-space:nowrap}',
      '.nwp-addr a{flex:none;color:#05434F;font-weight:700;text-decoration:underline;white-space:nowrap}',
      '.nwp-jump{display:none}',
      // Phones: the heading at 20px (24px took three lines), and the
      // facts under it flow as one wrapped line: rating, area, country,
      // kind of space, directions (Jonathan, 24 Nov 2026: 'do 1, 2 and
      // 3'; tried on Alt_ChiangMai at phone width first).
      '@media (max-width: 767px){' +
        'h1.nwp-h1{font-size:20px !important;line-height:1.3 !important}' +
        '.nwp-top{display:flex !important;flex-wrap:wrap;align-items:center;gap:4px 14px !important}' +
        '.nwp-top>.div-block-138{flex:0 0 100%}' +
        '.nwp-top>.div-block-156,.nwp-top>.div-block-header-3{display:contents !important}' +
        '.nwp-top .google-rating-wrapper{order:1}' +
        '.nwp-top .location-div{order:2}' +
        '.nwp-top .div-block-137{order:3}' +
        '.nwp-top .cafe-coworking-wrapper{order:4}' +
        '.nwp-top .wifi-wrapper{order:5}' +
        '.nwp-top>.nwp-addr{order:6;margin:0}' +
        // The star lines up with the heading and the row under it.
        '.nwp-top .google-rating-wrapper,.nwp-top .cafe-coworking-wrapper{padding-left:0 !important}' +
        '.nwbc li.nwp-bc-cur,.nwbc li:has(>span.nwbc-c){display:none !important}' +
      '}',
      '.nwp-hrs,.nwp-bar{display:none}',
      '@media (max-width: 767px){' +
        '.nwp-hrs{display:flex;align-items:center;justify-content:space-between;gap:12px;width:100%;min-height:44px;margin:0;padding:0;border:0;background:transparent;font-family:Roboto,sans-serif;text-align:left;color:#2C2C2C;cursor:pointer}' +
        '.nwp-hrs b{font-size:15px;font-weight:500;line-height:1.3}' +
        '.nwp-hrs span{flex:none;font-size:14px;font-weight:700;color:#05434F;text-decoration:underline}' +
        '.nwp-week.nwp-shut{display:none !important}' +
        '.nwp-bar.on{display:flex;align-items:center;justify-content:center;gap:8px;position:fixed;left:12px;right:88px;bottom:18px;min-height:52px;padding:6px 14px;border:0;border-radius:8px;background:' + RED + ';color:#fff;font-family:Roboto,sans-serif;box-shadow:0 6px 20px rgba(20,32,50,.25);z-index:2147482990;cursor:pointer}' +
        '.nwp-bar b{font-size:15px;font-weight:700;white-space:nowrap}' +
        '.nwp-bar span{font-size:13.5px;font-weight:400;opacity:.95;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}' +
      '}',
      '@media (max-width: 767px){.nwp-jump{display:flex;align-items:center;justify-content:flex-start;min-height:44px;margin:4px 0 0;font-family:Roboto,sans-serif;font-size:14.5px;line-height:1.3;font-weight:700;color:#05434F;text-decoration:underline;text-align:left}}',
      '@keyframes nwp-in{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:none}}',
      '.nwp h2.nwp-h{margin:0 0 4px;font-size:21px;font-weight:700;line-height:1.25}',
      '.nwp-sub{margin:0 0 14px;font-size:14px;line-height:1.45;color:var(--nwp-muted)}',
      '.nwp-site{color:var(--nwp-ink);font-weight:500;text-decoration:none;white-space:nowrap}',
      // shared: the Request button
      '.nwp-enq{flex:none;min-height:34px;padding:0 14px;border-radius:8px;border:1.5px solid var(--nwp-red);background:#fff;color:var(--nwp-red-ink);font-family:inherit;font-weight:700;font-size:13.5px;line-height:1;cursor:pointer;transition:background .15s,color .15s,transform .1s}',
      '.nwp-enq:hover{background:var(--nwp-red);color:#fff}',
      '.nwp-enq:active{transform:scale(.97)}',
      '.nwp button:focus-visible,.nwp-sheet button:focus-visible,.nwp-sheet input:focus-visible,.nwp-sheet select:focus-visible,.nwp-sheet textarea:focus-visible,.nwp-sheet a:focus-visible{outline:2px solid var(--nwp-teal);outline-offset:2px}',
      // the computer: a price list
      '.nwp-box{border:1px solid var(--nwp-line);border-radius:8px;overflow:hidden;background:#fff}',
      '.nwp-grp + .nwp-grp{border-top:1px solid var(--nwp-line)}',
      '.nwp-gh{display:flex;align-items:center;gap:14px;padding:12px 16px;background:var(--nwp-soft)}',
      '.nwp-gimg{width:88px;height:66px;border-radius:8px;object-fit:cover;display:block;flex:none;background:#E6E9ED}',
      '.nwp-gt{flex:1 1 auto;min-width:0}',
      '.nwp-gt b{display:block;font-size:16px;line-height:1.3}',
      '.nwp-gt span{display:block;font-size:13px;line-height:1.35;color:var(--nwp-muted);margin-top:2px}',
      '.nwp-from{text-align:right;white-space:nowrap;line-height:1.1}',
      '.nwp-from small{display:block;font-size:10px;font-weight:700;letter-spacing:.08em;color:var(--nwp-muted);margin-bottom:2px}',
      '.nwp-from b{font-size:19px;font-weight:900}',
      '.nwp-from i{font-style:normal;font-size:13px;color:var(--nwp-muted)}',
      '.nwp-req b{font-size:15px;font-weight:700}',
      '.nwp-rows{list-style:none;margin:0;padding:0 16px}',
      '.nwp-r{display:flex;align-items:center;gap:14px;padding:9px 0;border-bottom:1px solid rgba(0,0,0,.05);transition:background .15s}',
      '.nwp-r:last-child{border-bottom:0}',
      '.nwp-rn{flex:1 1 auto;min-width:0;font-size:14.5px;line-height:1.35}',
      '.nwp-rn b{font-weight:700}',
      '.nwp-rn span{color:var(--nwp-muted);font-size:13px}',
      '.nwp-dot{font-style:normal}',
      '.nwp-rp{font-size:14.5px;font-weight:700;white-space:nowrap}',
      '.nwp-rpw{white-space:normal;text-align:right}',
      '.nwp-tp .nwp-rpw{text-align:left}',
      '.nwp-was{font-weight:400;opacity:.6;margin-right:6px}',
      '.nwp-deal{display:inline-block;font-style:normal;font-size:12px;font-weight:500;line-height:1.3;color:#D42F3A;border:1px solid #D42F3A;border-radius:8px;padding:1px 6px;margin-left:6px;white-space:nowrap}',
      // the phone: tabs
      '.nwp-tabs{display:flex;overflow-x:auto;scrollbar-width:none;background:var(--nwp-soft);border-bottom:1px solid var(--nwp-line)}',
      '.nwp-tabs::-webkit-scrollbar{display:none}',
      '.nwp-tab{flex:0 0 auto;min-height:56px;padding:8px 14px;border:0;background:transparent;color:var(--nwp-ink);text-align:left;cursor:pointer;font-family:inherit;box-shadow:inset 0 -3px 0 transparent;transition:box-shadow .2s,background .2s}',
      '.nwp-tab[aria-selected="true"]{background:#fff;box-shadow:inset 0 -3px 0 var(--nwp-red)}',
      '.nwp-tab b{display:block;font-size:14.5px;line-height:1.3}',
      '.nwp-tab span{display:block;font-size:12.5px;color:var(--nwp-muted);line-height:1.3}',
      // A long price ("from €24.20 (VAT included)/day") wraps. Kept on one
      // line it made the whole page wider than a phone (29 Dec 2026).
      '.nwp-tabs-fit{overflow:hidden;contain:inline-size}',
      '.nwp-tabs-fit .nwp-tab{flex:1 1 0;min-width:0;padding:8px 6px;text-align:center}',
      '.nwp-tabs-fit .nwp-tab b{font-size:13.5px}',
      '.nwp-tabs-fit .nwp-tab span{font-size:12px}',
      '.nwp-tabs:not(.nwp-tabs-fit){-webkit-mask-image:linear-gradient(90deg,#000 86%,transparent);mask-image:linear-gradient(90deg,#000 86%,transparent)}',
      '.nwp-tp{animation:nwp-in .25s ' + EASE + ' both}',
      '.nwp-timg{display:block;width:100%;aspect-ratio:16/10;object-fit:cover;background:#E6E9ED}',
      '.nwp-tp .nwp-rows{padding:2px 14px 6px}',
      '.nwp-tp .nwp-r{padding:10px 0}',
      '.nwp-tp .nwp-rn{display:flex;flex-direction:column}',
      // 44px: the height a thumb needs (visitor audit, 23 Nov 2026).
      '.nwp-tp .nwp-enq{min-height:44px}',
      '.nwp-tp .nwp-r{gap:12px}',
      // The phone row (Jonathan, 21 Nov 2026): the name has the row's
      // width, its price sits under it, the button to the right of both.
      '.nwp-tp .nwp-r{display:grid;grid-template-columns:minmax(0,1fr) auto;column-gap:14px;row-gap:3px;align-items:center;padding:13px 0}',
      '.nwp-tp .nwp-rn{grid-column:1;grid-row:1;line-height:1.3}',
      '.nwp-tp .nwp-rn b{font-size:15px}',
      '.nwp-tp .nwp-rp{grid-column:1;grid-row:2;font-size:15px;font-weight:400;white-space:normal}',
      '.nwp-tp .nwp-enq{grid-column:2;grid-row:1 / span 2}',
      // the pop-up
      '.nwp-sheet{position:fixed;inset:0;z-index:2147483002;display:none;align-items:center;justify-content:center;padding:24px;font-family:Roboto,sans-serif;color:var(--nwp-ink);background:rgba(20,32,50,0);-webkit-backdrop-filter:blur(0);backdrop-filter:blur(0);transition:background .2s,backdrop-filter .2s,-webkit-backdrop-filter .2s}',
      '.nwp-sheet.open{display:flex}',
      // Same for the request window: the site's menu could cover its top
      // and its X on those screen widths (see html.nwv2-lock .navbar-2).
      'html:has(.nwp-sheet.open) .navbar-2{z-index:1000 !important}',
      '.nwp-sheet.in{background:rgba(20,32,50,.5);-webkit-backdrop-filter:blur(3px);backdrop-filter:blur(3px)}',
      '.nwp-dlg{position:relative;background:#fff;border-radius:8px;width:100%;max-width:480px;max-height:calc(100vh - 48px);display:flex;flex-direction:column;box-shadow:0 24px 64px rgba(20,32,50,.28),0 2px 8px rgba(20,32,50,.08);overflow:hidden;opacity:0;transform:translateY(10px) scale(.98);transition:opacity .2s ' + EASE + ',transform .24s ' + EASE + '}',
      '.nwp-sheet.in .nwp-dlg{opacity:1;transform:none}',
      '.nwp-hd{display:flex;align-items:flex-start;gap:12px;padding:14px 10px 14px 16px;border-bottom:1px solid var(--nwp-line)}',
      '.nwp-hd img{width:56px;height:56px;border-radius:8px;object-fit:cover;flex:none;background:#E6E9ED}',
      '.nwp-hd-t{flex:1 1 auto;min-width:0}',
      '.nwp-hd-t small{display:block;font-size:12px;color:var(--nwp-muted);line-height:1.3}',
      '.nwp-hd-t h2{margin:1px 0 0;font-size:17px;font-weight:700;line-height:1.25;overflow-wrap:anywhere}',
      '.nwp-chipp{display:inline-block;margin-top:7px;font-size:13px;font-weight:700;padding:4px 9px;border-radius:8px;background:#FFF1F2;color:var(--nwp-red-ink);white-space:nowrap}',
      '.nwp-x{flex:none;width:38px;height:38px;border:0;border-radius:8px;background:transparent;color:var(--nwp-ink);cursor:pointer;display:flex;align-items:center;justify-content:center;transition:background .15s}',
      '.nwp-x:hover{background:var(--nwp-soft)}',
      '.nwp-bd{flex:1 1 auto;overflow-y:auto;padding:16px;display:flex;flex-direction:column;gap:16px;overscroll-behavior:contain}',
      '.nwp-fl{display:flex;flex-direction:column;gap:7px}',
      '.nwp-fl > .nwp-lt{font-size:13px;font-weight:500;color:var(--nwp-ink)}',
      '.nwp-fl > .nwp-lt i{font-style:normal;font-weight:400;color:var(--nwp-muted)}',
      '.nwp-pplsum{display:flex;align-items:center;justify-content:space-between;gap:12px;min-height:46px;padding:0 4px 0 14px;border:1px solid var(--nwp-line);border-radius:8px;background:var(--nwp-soft);font-size:15px}',
      '.nwp-pplch,.nwp-addnote{background:none;border:0;padding:10px;font-family:inherit;font-size:15px;font-weight:500;color:var(--nwp-red);cursor:pointer;border-radius:8px}',
      '.nwp-addnote{align-self:flex-start;padding:4px 0;text-align:left}',
      '.nwp-when.bad{border-color:#D92D3A!important;box-shadow:0 0 0 1px #D92D3A}',
      '.nwp-when.nwp-when-none span{color:var(--nwp-muted)}',
      '.nwp-hint-on{color:#D92D3A;font-size:13px}',
      '.nwp-seg{display:flex;flex-wrap:wrap;gap:6px}',
      // People: five buttons of the same width (Jonathan, 4 Nov 2026).
      '.nwp-seg-people{display:grid;grid-template-columns:repeat(5,minmax(0,1fr))}.nwp-seg-people .nwp-sg{padding:0 4px;white-space:nowrap}',
      '.nwp-sg{min-height:38px;padding:0 13px;border-radius:8px;border:1.5px solid #D5DAE0;background:#fff;color:var(--nwp-ink);font-family:inherit;font-size:14px;font-weight:500;cursor:pointer;transition:border-color .15s,background .15s,color .15s}',
      '.nwp-sg:hover{border-color:#AEB6BF}',
      // The chosen one: white with a red outline and red bold words
      // (Jonathan, 27 Nov 2026: the teal fill was too heavy; lighter,
      // "but clear that it's been selected").
      '.nwp-sg[aria-checked="true"]{border-color:var(--nwp-red);background:#fff;color:var(--nwp-red-ink)}',
      '.nwp-in{height:42px;border:1.5px solid #D5DAE0;border-radius:8px;padding:0 12px;font-family:inherit;font-size:15px;background:#fff;color:var(--nwp-ink);width:100%;transition:border-color .15s,box-shadow .15s}',
      '.nwp-in:focus{border-color:var(--nwp-teal);box-shadow:0 0 0 3px rgba(44,44,44,.10);outline:none}',
      // One ring when typing, not two.
      '.nwp-sheet .nwp-in:focus-visible{outline:none}',
      '.nwp-in.bad{border-color:#D93025;box-shadow:0 0 0 3px rgba(217,48,37,.10)}',
      '.nwp-ck{display:flex;align-items:flex-start;gap:10px;font-size:13.5px;line-height:1.45;color:var(--nwp-ink);cursor:pointer}',
      '.nwp-ck input{flex:none;width:18px;height:18px;margin:1px 0 0;accent-color:var(--nwp-red);cursor:pointer}',
      'textarea.nwp-in{height:auto;min-height:64px;padding:10px 12px;resize:vertical;line-height:1.45}',
      '.nwp-hint{font-size:12.5px;color:#C5221F;min-height:0}',
      '.nwp-hint:empty{display:none}',
      '.nwp-two{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}',
      '.nwp-when{display:flex;align-items:center;gap:10px;height:42px;padding:0 12px;border-radius:8px;background:#fff;cursor:pointer;border:1.5px solid #D5DAE0;font-family:inherit;font-size:15px;color:var(--nwp-ink);width:100%;text-align:left;transition:border-color .15s}',
      '.nwp-when:hover{border-color:#AEB6BF}',
      '.nwp-when[aria-expanded="true"]{border-color:var(--nwp-teal)}',
      '.nwp-when .nwp-chev{margin-left:auto;transition:transform .2s}',
      '.nwp-when[aria-expanded="true"] .nwp-chev{transform:rotate(180deg)}',
      '.nwp-cal{border:1px solid var(--nwp-line);border-radius:8px;padding:12px;display:flex;flex-direction:column;gap:10px;animation:nwp-in .2s ' + EASE + ' both;background:#fff;box-shadow:0 6px 18px rgba(20,32,50,.06)}',
      '.nwp-quick{display:flex;gap:6px;flex-wrap:wrap}',
      '.nwp-q{min-height:32px;padding:0 11px;border-radius:8px;font-family:inherit;font-weight:500;font-size:13px;cursor:pointer;background:var(--nwp-soft);color:var(--nwp-ink);border:1.5px solid var(--nwp-soft);transition:border-color .15s}',
      '.nwp-q:hover{border-color:#D5DAE0}',
      '.nwp-q.on{background:#FFF1F2;border-color:var(--nwp-red)}',
      '.nwp-mh{display:flex;align-items:center;justify-content:space-between}',
      '.nwp-mh b{font-size:14.5px}',
      '.nwp-nav{width:34px;height:34px;border:0;border-radius:8px;background:var(--nwp-soft);color:var(--nwp-ink);cursor:pointer;display:flex;align-items:center;justify-content:center}',
      '.nwp-nav:disabled{color:#B4BAC1;cursor:default}',
      '.nwp-grid{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:3px}',
      '.nwp-wd{text-align:center;font-size:11px;font-weight:700;color:var(--nwp-muted);padding-bottom:2px}',
      '.nwp-d{height:36px;border-radius:8px;font-family:inherit;font-size:14px;cursor:pointer;background:#fff;color:var(--nwp-ink);border:1px solid transparent;padding:0;transition:background .12s,border-color .12s}',
      '.nwp-d:hover:not(:disabled){background:var(--nwp-soft)}',
      '.nwp-d.today{font-weight:700;border-color:#AEB6BF}',
      '.nwp-d.on{background:var(--nwp-red);color:#fff;font-weight:700;border-color:var(--nwp-red)}',
      '.nwp-d:disabled{color:#B4BAC1;cursor:default;text-decoration:line-through;background:transparent}',
      '.nwp-d.blank{visibility:hidden}',
      '.nwp-ft{padding:12px 16px calc(14px + env(safe-area-inset-bottom));border-top:1px solid var(--nwp-line);background:#fff;display:flex;flex-direction:column;gap:8px}',
      '.nwp-err{margin:0;font-size:13px;color:#C5221F}',
      '.nwp-send{position:relative;min-height:46px;border:0;border-radius:8px;font-family:inherit;font-weight:700;font-size:16px;cursor:pointer;background:var(--nwp-red);color:#fff;width:100%;transition:filter .15s,transform .1s;display:flex;align-items:center;justify-content:center;gap:10px}',
      '.nwp-send:hover{filter:brightness(.95)}',
      '.nwp-send:active{transform:scale(.99)}',
      '.nwp-send[disabled]{cursor:default;filter:none;opacity:.85}',
      '.nwp-spin{width:18px;height:18px;border-radius:50%;border:2.5px solid rgba(255,255,255,.4);border-top-color:#fff;animation:nwp-rot .7s linear infinite}',
      '@keyframes nwp-rot{to{transform:rotate(360deg)}}',
      '.nwp-trust{margin:0;font-size:12px;color:var(--nwp-muted);text-align:left;line-height:1.45}',
      '.nwp-trust a{color:var(--nwp-ink);font-weight:500;text-decoration:none}',
      // sent
      '.nwp-ok{padding:28px 20px 22px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:10px}',
      '.nwp-ok svg circle{stroke-dasharray:151;stroke-dashoffset:151;animation:nwp-draw .5s ' + EASE + ' forwards}',
      '.nwp-ok svg path{stroke-dasharray:36;stroke-dashoffset:36;animation:nwp-draw .35s .35s ' + EASE + ' forwards}',
      '@keyframes nwp-draw{to{stroke-dashoffset:0}}',
      '.nwp-ok h3{margin:4px 0 0;font-size:19px;font-weight:700}',
      '.nwp-ok p{margin:0;font-size:14px;color:var(--nwp-muted);line-height:1.5;max-width:340px}',
      '.nwp-sum{width:100%;margin:8px 0 4px;border:1px solid var(--nwp-line);border-radius:8px;text-align:left;font-size:14px}',
      '.nwp-sum div{display:flex;gap:12px;padding:9px 12px;border-bottom:1px solid rgba(0,0,0,.05)}',
      '.nwp-sum div:last-child{border-bottom:0}',
      '.nwp-sum span{width:70px;flex:none;color:var(--nwp-muted)}',
      '.nwp-done-btn{min-height:44px;width:100%;border:0;border-radius:8px;background:var(--nwp-red);color:#fff;font-family:inherit;font-size:15px;font-weight:700;cursor:pointer}',
      // Red, as every main button on the page (Jonathan, 27 Nov 2026: "use the red option"; it was teal).
      '.nwp-done-btn:hover{filter:brightness(.96)}',
      // also send to spaces nearby (27 Nov 2026)
      '.nwp-ok.nwp-ok-s{padding:18px 4px 0;gap:8px}',
      '.nwp-ok.nwp-ok-s>svg{width:44px;height:44px;flex:none;overflow:visible}',
      '.nwp-ok.nwp-ok-s h3{margin:2px 0 0}',
      '.nwp-ok.nwp-ok-s .nwp-sum{margin:10px 0 0}',
      '.nwp-also{grid-column:1/-1;display:flex;flex-direction:column;gap:12px;padding:8px 4px 12px;text-align:left}',
      '.nwp-also h4{margin:8px 0 0;font-size:16px;line-height:1.35;font-weight:700;color:var(--nwp-ink)}',
      '.nwp-ok.nwp-still svg circle,.nwp-ok.nwp-still svg path,.nwp-ok-ic.nwp-still svg circle,.nwp-ok-ic.nwp-still svg path{animation:none;stroke-dashoffset:0}',
      '.nwp-hd.nwp-hd-sent{align-items:center;gap:12px}',
      '.nwp-ok-ic{flex:none;display:flex}',
      '.nwp-ok-ic svg{width:38px;height:38px;overflow:visible}',
      '.nwp-ok-ic svg circle{stroke-dasharray:151;stroke-dashoffset:151;animation:nwp-draw .5s ' + EASE + ' forwards}',
      '.nwp-ok-ic svg path{stroke-dasharray:36;stroke-dashoffset:36;animation:nwp-draw .35s .35s ' + EASE + ' forwards}',
      '.nwp-hd-sent h2{margin:0 0 2px}',
      '.nwp-hd-sent small{display:block;font-size:13.5px;line-height:1.4;color:var(--nwp-muted)}',
      '.nwp-hd-sent small b{color:var(--nwp-ink);font-weight:500}',
      '.nwp-sent-line{grid-column:1/-1;margin:0;padding:0 4px;font-size:13.5px;line-height:1.45;color:var(--nwp-ink);text-align:left}',
      '.nwp-sent-line span{color:var(--nwp-muted)}',
      '.nwp-bd-sent .nwp-also{padding-top:0}',
      '.nwp-bd-sent .nwp-also h4{margin-top:2px}',
      '.nwp-al-wrap{position:relative}',
      '.nwp-al-nav{display:none}',
      '.nwp-al-list{display:flex;flex-direction:column;border:1px solid rgba(0,0,0,.16);border-radius:8px;overflow:hidden}',
      '.nwp-al-row{position:relative;display:flex;align-items:stretch;border-top:1px solid var(--nwp-line);background:#fff}',
      '.nwp-al-row:first-child{border-top:0}',
      '.nwp-al{flex:1 1 auto;min-width:0;display:flex;align-items:center;gap:12px;margin:0;padding:12px 4px 12px 12px;border:0;background:transparent;text-align:left;font:inherit;color:var(--nwp-ink);cursor:pointer}',
      '.nwp-al[disabled]{cursor:default}',
      '.nwp-al:not([disabled]):hover{background:var(--nwp-soft)}',
      '.nwp-al-box{flex:none;width:22px;height:22px;border:1.5px solid #9AA1A9;border-radius:6px;display:flex;align-items:center;justify-content:center;color:#fff;background:#fff}',
      '.nwp-al-box svg{width:15px;height:15px;opacity:0}',
      '.nwp-al[aria-checked="true"] .nwp-al-box{background:var(--nwp-red);border-color:var(--nwp-red)}',
      '.nwp-al[aria-checked="true"] .nwp-al-box svg{opacity:1}',
      '.is-sent .nwp-al-box{background:#1F8A4C !important;border-color:#1F8A4C !important}',
      '.is-fail .nwp-al-box{visibility:hidden}',
      '.nwp-al-spin{flex:none;width:18px;height:18px;margin:0 2px;border-color:rgba(0,0,0,.18);border-top-color:var(--nwp-ink)}',
      '.nwp-al-pic{flex:none;width:56px;height:56px;border-radius:8px;background:#E9ECEF center/cover no-repeat}',
      '.nwp-al-tx{min-width:0;display:flex;flex-direction:column;gap:3px;font-size:13px;line-height:1.4;color:var(--nwp-muted)}',
      '.nwp-al-tx b{font-size:14.5px;line-height:1.3;font-weight:700;color:var(--nwp-ink);overflow-wrap:anywhere}',
      '.nwp-al-tx i{font-style:normal;color:#E8A317}',
      '.nwp-al-st{font-weight:700;color:#1F8A4C}',
      '.nwp-al-st.nwp-al-bad{color:#B3261E;font-weight:500}',
      '.nwp-al-view{flex:none;display:flex;align-items:center;margin:0;padding:0 14px;border:0;background:none;font-family:inherit;font-size:13.5px;font-weight:500;color:var(--nwp-ink);text-decoration:none;cursor:pointer;white-space:nowrap}',
      '.nwp-al-pr{color:var(--nwp-ink)}',
      '.nwp-ph-nav{display:none}',
      '.nwp-chips{display:flex;flex-wrap:wrap;gap:5px;margin-top:3px}',
      '.nwp-chip{padding:2px 8px;border-radius:8px;background:#FFF0F1;color:#2C2C2C;font-size:12px;line-height:1.5;white-space:nowrap}',
      // one space's details, inside the pop-up
      '.nwp-det{grid-column:1/-1;display:flex;flex-direction:column;gap:14px;text-align:left;font-size:14px;line-height:1.45;color:var(--nwp-ink)}',
      '.nwp-det-back{align-self:flex-start;display:inline-flex;align-items:center;gap:4px;min-height:32px;margin:-4px 0 -6px -4px;padding:0 6px 0 0;border:0;background:none;font-family:inherit;font-size:14px;font-weight:500;color:var(--nwp-ink);cursor:pointer}',
      '.nwp-det-back svg{width:18px;height:18px;transform:rotate(90deg)}',
      '.nwp-det-back:hover{color:var(--nwp-red)}',
      '.nwp-det-meta{margin:0;color:var(--nwp-muted)}',
      '.nwp-det-meta i{font-style:normal;color:#E8A317}',
      '.nwp-det-phw{position:relative}',
      '.nwp-det-ph{display:flex;gap:8px;overflow-x:auto;scroll-snap-type:x mandatory;scrollbar-width:none;border-radius:8px}',
      '.nwp-det-ph::-webkit-scrollbar{display:none}',
      '.nwp-det-ph img{flex:0 0 auto;height:150px;width:auto;min-width:120px;max-width:82%;border-radius:8px;object-fit:cover;scroll-snap-align:start;background:#E9ECEF}',
      '.nwp-det-cols{display:grid;grid-template-columns:minmax(0,1fr);gap:16px}',
      '.nwp-det-cols>div{display:flex;flex-direction:column;gap:16px;min-width:0}',
      '.nwp-det h5{margin:0 0 6px;font-size:14px;line-height:1.3;font-weight:700}',
      '.nwp-det section p{margin:0 0 8px;color:var(--nwp-muted)}',
      '.nwp-det-list{border:1px solid rgba(0,0,0,.12);border-radius:8px}',
      '.nwp-det-list div{display:flex;justify-content:space-between;gap:12px;padding:7px 12px;border-top:1px solid rgba(0,0,0,.06);font-size:13.5px}',
      '.nwp-det-list div:first-child{border-top:0}',
      '.nwp-det-list span{color:var(--nwp-muted);min-width:0;overflow-wrap:anywhere}',
      '.nwp-det-list b{font-weight:500;text-align:right;white-space:nowrap}',
      '.nwp-det-more{margin:6px 0 0 !important;font-size:13px}',
      '.nwp-det-map{display:block;width:100%;height:150px;border:0;border-radius:8px;background:#E9ECEF;margin:0 0 8px}',
      '.nwp-det-link{align-self:flex-start;font-size:13.5px;font-weight:500;color:var(--nwp-ink);text-decoration:none}',
      '.nwp-det-link:hover{color:var(--nwp-red)}',
      '.nwp-al-view:hover{color:var(--nwp-red)}',
      '.nwp-al-no{min-height:36px;margin:0;padding:0 8px;border:0;background:none;font-family:inherit;font-size:14px;font-weight:500;color:var(--nwp-muted);cursor:pointer}',
      '.nwp-al-no:hover{color:var(--nwp-ink)}',
      '.nwp-al-demo{margin:0;font-size:12.5px;color:var(--nwp-muted)}',
      '.nwp-ft.nwp-ft-also{display:flex !important;flex-direction:column;gap:6px}',
      '.nwp-ft-also .nwp-send,.nwp-ft-also .nwp-done-btn{width:100% !important;min-width:0}',
      // On a computer the screen is laid out landscape, like the request
      // form (Jonathan, 27 Nov 2026: the height was too much; the other
      // spaces side by side). "Request sent" sits in one row, what was
      // asked in one strip, the spaces as cards in a row, the button at
      // the bottom right.
      '@media (min-width:768px){' +
      '.nwp-ok.nwp-ok-s{display:grid;grid-template-columns:auto minmax(0,1fr);align-items:center;column-gap:14px;row-gap:2px;text-align:left;padding:8px 4px 0}' +
      '.nwp-ok.nwp-ok-s>svg{grid-row:1/3}' +
      '.nwp-ok.nwp-ok-s h3{margin:0;align-self:end}' +
      '.nwp-ok.nwp-ok-s p{max-width:none;align-self:start}' +
      '.nwp-ok.nwp-ok-s .nwp-sum{grid-column:1/-1;display:flex;margin:14px 0 0}' +
      '.nwp-ok.nwp-ok-s .nwp-sum div{flex:1 1 0;min-width:0;flex-direction:column;gap:2px;padding:10px 14px;border-bottom:0;border-right:1px solid rgba(0,0,0,.06)}' +
      '.nwp-ok.nwp-ok-s .nwp-sum div:last-child{border-right:0}' +
      '.nwp-ok.nwp-ok-s .nwp-sum span{width:auto;font-size:12.5px}' +
      '.nwp-also{padding:6px 4px 8px}' +
      '.nwp-al-list:not(.nwp-al-n1){flex-direction:row;gap:12px;border:0;border-radius:0;overflow:visible}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al-row{flex:1 1 0;min-width:0;flex-direction:column;border:1px solid rgba(0,0,0,.16);border-radius:8px;overflow:hidden}' +
      '.nwp-al-list.nwp-al-n3,.nwp-al-list.nwp-al-n4{overflow-x:auto;scroll-snap-type:x mandatory;scrollbar-width:none;overscroll-behavior-x:contain}' +
      '.nwp-al-list.nwp-al-n3::-webkit-scrollbar,.nwp-al-list.nwp-al-n4::-webkit-scrollbar{display:none}' +
      '.nwp-al-list.nwp-al-n3 .nwp-al-row,.nwp-al-list.nwp-al-n4 .nwp-al-row{flex:0 0 calc((100% - 24px) / 2.5);scroll-snap-align:start}' +
      '.nwp-al-nav{position:absolute;top:73px;transform:translateY(-50%);width:36px;height:36px;border-radius:50%;border:1px solid rgba(0,0,0,.14);background:#fff;color:#2C2C2C;display:flex;align-items:center;justify-content:center;padding:0;cursor:pointer;box-shadow:0 2px 8px rgba(20,32,50,.18);z-index:2}' +
      '.nwp-al-nav[hidden]{display:none}' +
      '.nwp-al-nav svg{width:18px;height:18px}' +
      '.nwp-al-next{right:-8px}.nwp-al-next svg{transform:rotate(-90deg)}' +
      '.nwp-al-prev{left:-8px}.nwp-al-prev svg{transform:rotate(90deg)}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al{flex-direction:column;align-items:stretch;gap:10px;padding:0 0 4px}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al-pic{width:100%;height:146px;border-radius:0}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al-box,.nwp-al-list:not(.nwp-al-n1) .nwp-al-spin{position:absolute;top:10px;left:10px;margin:0;box-shadow:0 1px 4px rgba(20,32,50,.25)}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al-spin{background:#fff;box-shadow:0 0 0 4px #fff,0 1px 6px 4px rgba(20,32,50,.2)}' +
      '.nwp-al-list:not(.nwp-al-n1) .is-fail .nwp-al-box{display:none}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al-tx{padding:0 12px}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al-view{align-self:flex-start;padding:6px 12px 12px}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al{padding-bottom:12px}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-ph-nav{position:absolute;top:73px;transform:translateY(-50%);width:28px;height:28px;border-radius:50%;border:0;background:rgba(255,255,255,.92);color:#2C2C2C;display:flex;align-items:center;justify-content:center;padding:0;cursor:pointer;box-shadow:0 1px 4px rgba(20,32,50,.25);opacity:0;transition:opacity .15s}' +
      '.nwp-al-list:not(.nwp-al-n1) .nwp-al-row:hover .nwp-ph-nav,.nwp-al-list:not(.nwp-al-n1) .nwp-ph-nav:focus-visible{opacity:1}' +
      '@media (hover:none){.nwp-al-list:not(.nwp-al-n1) .nwp-ph-nav{opacity:1}}' +
      '.nwp-ph-nav svg{width:16px;height:16px}' +
      '.nwp-ph-next{right:8px}.nwp-ph-next svg{transform:rotate(-90deg)}' +
      '.nwp-ph-prev{left:8px}.nwp-ph-prev svg{transform:rotate(90deg)}' +
      '.nwp-det-cols:not(.one){grid-template-columns:repeat(2,minmax(0,1fr));gap:20px}' +
      '.nwp-det-ph img{height:180px}' +
      '.nwp-al-nav.nwp-det-nav{top:50%}.nwp-det-nav.nwp-al-next{right:8px}.nwp-det-nav.nwp-al-prev{left:8px}' +
      '.nwp-ft.nwp-ft-also{flex-direction:row-reverse;align-items:center;justify-content:flex-start;gap:8px 20px}' +
      '.nwp-ft-also .nwp-send,.nwp-ft-also .nwp-done-btn{width:auto !important;min-width:230px;padding:0 24px}' +
      '}',
      // phone: the pop-up slides up and fills the screen
      '@media (max-width: 767px){.nwp-sheet{padding:0;align-items:flex-end}.nwp-dlg{max-width:none;max-height:none;height:100%;border-radius:0;transform:translateY(100%);opacity:1;transition:transform .3s ' + EASE + '}.nwp-sheet.in .nwp-dlg{transform:none}.nwp-in,.nwp-when{height:46px;font-size:16px}.nwp-sg{min-height:42px;font-size:15px}.nwp-d{height:40px;font-size:15px}.nwp-send{min-height:50px;font-size:17px}.nwp-q{min-height:36px;font-size:14px}.nwp-nav{width:40px;height:40px}.nwp-two{grid-template-columns:1fr}.nwp-x{width:44px;height:44px}}',
      '@media (prefers-reduced-motion: reduce){.nwp,.nwp *,.nwp-sheet,.nwp-sheet *{animation:none !important;transition:none !important}}'
    ].join('\n');
    var st = document.createElement('style');
    st.id = 'nwp-css';
    // A tall product photo (an owner's poster: the room on top, words
    // underneath) in a wide box is cut from the top, so the room shows
    // and not half the words (NODE Bali, 11 Dec 2026).
    st.textContent = css + '\n.nwp-tall{object-position:center top !important}';
    document.head.appendChild(st);
    var tallSel = '.nwp-gimg,.nwp-timg,.nwp-hd img';
    var markTall = function (im) {
      if (im && im.naturalWidth > 0 && im.naturalHeight > im.naturalWidth * 1.15) im.classList.add('nwp-tall');
    };
    // "load" does not bubble, so it is caught on the way down.
    document.addEventListener('load', function (e) {
      var im = e.target;
      if (im && im.tagName === 'IMG' && im.matches && im.matches(tallSel)) markTall(im);
    }, true);
    [].slice.call(document.querySelectorAll(tallSel)).forEach(function (im) { if (im.complete) markTall(im); });
  }

  // ------------------------------------------------------------ the page
  var ICON_CAL = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#5E6670" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="5" width="18" height="16" rx="2"></rect><path d="M3 10h18M8 3v4M16 3v4"></path></svg>';
  var ICON_CHEV = '<svg class="nwp-chev" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#5E6670" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 9l6 6 6-6"></path></svg>';
  var ICON_L = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M15 18l-6-6 6-6"></path></svg>';
  var ICON_R = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 18l6-6-6-6"></path></svg>';
  var ICON_X = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"></path></svg>';
  var ICON_OK = '<svg width="60" height="60" viewBox="0 0 52 52" fill="none" aria-hidden="true"><circle cx="26" cy="26" r="24" stroke="#1E7A43" stroke-width="2.5"></circle><path d="M15 27l7 7 15-16" stroke="#1E7A43" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"></path></svg>';

  var PEOPLE = ['Just me', '2', '3 to 5', '6 to 10', 'More than 10'];
  var PEOPLE_LABEL = { 'Just me': 'Just me', '2': '2', '3 to 5': '3-5', '6 to 10': '6-10', 'More than 10': '10+' };
  var LENGTHS = ['1 hour', '2 hours', '3 hours', 'Half a day', 'All day'];

  function photos() {
    if (AREA) return AREA_PIC ? [AREA_PIC] : [];
    var out = [];
    document.querySelectorAll('.gallery__image').forEach(function (img) {
      var src = img.currentSrc || img.src;
      if (src && out.indexOf(src) < 0) out.push(src);
    });
    return out;
  }
  function photoFor(gi) {
    var pics = photos();
    return pics.length ? pics[AREA ? 0 : (gi + 1) % pics.length] : '';
  }
  function groupOf(id) {
    for (var i = 0; i < data.groups.length; i++) {
      for (var j = 0; j < data.groups[i].items.length; j++) {
        if (data.groups[i].items[j].id === id) return i;
      }
    }
    return 0;
  }

  function enqBtn(it) {
    return '<button type="button" class="nwp-enq" data-a="enq" data-v="' + esc(it.id) + '" data-k="e-' + esc(it.id) + '" aria-label="Request ' + esc(it.full) + '">Request</button>';
  }

  // The computer: every group, every price, a Request on each.
  // A long group shows its first five lines and a "Show all" button
  // (benchmark, 23 Nov 2026). Seven or more only, so the button never
  // hides a single line.
  function shownItems(g) {
    return S.more[g.key] || g.items.length <= 6 ? g.items : g.items.slice(0, 5);
  }
  function moreBtn(g) {
    if (S.more[g.key] || g.items.length <= 6) return '';
    return '<li class="nwp-mr"><button type="button" class="nwp-more" data-a="more" data-v="' + esc(g.key) +
      '" data-k="more-' + esc(g.key) + '">Show all ' + g.items.length + '</button></li>';
  }

  function listHtml() {
    var h = '<div class="nwp-box">';
    data.groups.forEach(function (g, gi) {
      var pic = photoFor(gi);
      h += '<section class="nwp-grp" aria-label="' + esc(g.title) + '"><div class="nwp-gh">' +
        (pic ? '<img class="nwp-gimg" src="' + esc(pic) + '" alt="" loading="lazy">' : '') +
        '<div class="nwp-gt"><b>' + esc(g.title) + '</b><span>' + esc(g.spec) + '</span></div>' +
        (g.price ? '<div class="nwp-from">' + (g.fromWord ? '<small>FROM</small>' : '') + '<b>' + esc(g.price) + '</b><i>' + esc(g.per) + '</i></div>' : '<div class="nwp-from nwp-req"><b>Price on request</b></div>') + '</div>' +
        '<ul class="nwp-rows">';
      shownItems(g).forEach(function (it) {
        h += '<li class="nwp-r"><span class="nwp-rn"><b>' + esc(it.name) + '</b>' + (it.note ? ' <span><i class="nwp-dot">· </i>' + esc(it.note) + '</span>' : '') + '</span>' +
          '<span class="nwp-rp' + (it.was ? ' nwp-rpw' : '') + '">' + priceHtml(it) + '</span>' + enqBtn(it) + '</li>';
      });
      h += moreBtn(g) + '</ul></section>';
    });
    return h + '</div>';
  }

  // The phone: one group at a time.
  function tabsHtml() {
    var gi = Math.min(S.tab, data.groups.length - 1);
    var g = data.groups[gi];
    var h = '<div class="nwp-box">';
    if (data.groups.length > 1) {
      // Three or fewer share the width; more than that scroll sideways.
      var fit = data.groups.length <= 3;
      h += '<div class="nwp-tabs' + (fit ? ' nwp-tabs-fit' : '') + '" role="tablist" aria-label="Kinds of space">';
      data.groups.forEach(function (x, i) {
        var on = i === gi;
        h += '<button type="button" class="nwp-tab" role="tab" id="nwp-tab-' + i + '" aria-controls="nwp-tp" aria-selected="' + on + '" tabindex="' + (on ? 0 : -1) + '" data-a="tab" data-v="' + i + '" data-k="t' + i + '">' +
          '<b>' + esc(fit && x.key === 'private_office' ? 'Offices' : x.title) + '</b><span>' + (x.price ? (x.fromWord ? 'from ' : '') + esc(x.price) + esc(x.per.replace('/month', '/mo').replace('/hour', '/hr')) : 'Price on request') + '</span></button>';
      });
      h += '</div>';
    }
    var pic = photoFor(gi);
    h += '<div class="nwp-tp" id="nwp-tp" role="tabpanel" aria-labelledby="nwp-tab-' + gi + '" data-gi="' + gi + '">' +
      (pic ? '<img class="nwp-timg" src="' + esc(pic) + '" alt="">' : '') + '<ul class="nwp-rows">';
    shownItems(g).forEach(function (it) {
      h += '<li class="nwp-r"><span class="nwp-rn"><b>' + esc(it.name) + '</b>' + (it.note ? '<span>' + esc(it.note) + '</span>' : '') + '</span>' +
        '<span class="nwp-rp' + (it.was ? ' nwp-rpw' : '') + '">' + priceHtml(it) + '</span>' + enqBtn(it) + '</li>';
    });
    return h + moreBtn(g) + '</ul></div></div>';
  }

  function calendarHtml(kind) {
    var t = today0();
    var first = new Date(t.getFullYear(), t.getMonth() + S.monthOffset, 1);
    var title = first.toLocaleDateString('en-GB', { month: 'long', year: 'numeric' });
    var lead = (first.getDay() + 6) % 7;
    var inMonth = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
    var cells = Math.ceil((lead + inMonth) / 7) * 7;
    // Just the calendar: people are used to picking a date (Jonathan, 3 Nov 2026).
    var h = '<div class="nwp-cal">';
    h += '<div class="nwp-mh"><button type="button" class="nwp-nav" data-a="prev" data-k="prev" aria-label="Previous month"' + (S.monthOffset <= 0 ? ' disabled' : '') + '>' + ICON_L + '</button>' +
      '<b aria-live="polite">' + esc(title) + '</b>' +
      '<button type="button" class="nwp-nav" data-a="next" data-k="next" aria-label="Next month"' + (S.monthOffset >= 11 ? ' disabled' : '') + '>' + ICON_R + '</button></div>' +
      '<div class="nwp-grid" role="group" aria-label="' + esc(title) + '">';
    ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'].forEach(function (w) { h += '<span class="nwp-wd" aria-hidden="true">' + w + '</span>'; });
    for (var i = 0; i < cells; i++) {
      var n = i - lead + 1;
      if (n < 1 || n > inMonth) { h += '<span class="nwp-d blank" aria-hidden="true"></span>'; continue; }
      var d = new Date(first.getFullYear(), first.getMonth(), n);
      var isT = sameDay(d, t), on = !S.flexible && sameDay(d, S.date);
      var past = d < t || (kind === 'hour' && isT && firstHourOn(d) > HOUR_LAST);
      h += '<button type="button" class="nwp-d' + (isT ? ' today' : '') + (on ? ' on' : '') + '" data-a="day" data-v="' + d.getTime() + '" data-k="d' + d.getTime() + '"' +
        (past ? ' disabled' : '') + ' aria-pressed="' + on + '" aria-label="' + esc(fmtDate(d, true) + (isT ? ', today' : '')) + '">' + n + '</button>';
    }
    return h + '</div></div>';
  }

  function segHtml(field, options, labels, value, name) {
    var h = '<div class="nwp-seg nwp-seg-' + field + '" role="radiogroup" aria-label="' + esc(name) + '">';
    options.forEach(function (o, i) {
      var on = value === o;
      var tab = on || (i === 0 && options.indexOf(value) < 0);
      h += '<button type="button" class="nwp-sg" role="radio" aria-checked="' + on + '" tabindex="' + (tab ? 0 : -1) + '" data-a="seg" data-f="' + field + '" data-v="' + esc(o) + '" data-k="' + field + i + '">' + esc(labels ? labels[o] : o) + '</button>';
    });
    return h + '</div>';
  }

  // ---------------------------------------------- also send to nearby
  // After a request is sent, the same request can go to up to three
  // spaces nearby (Jonathan, 27 Nov 2026: "Want to also send your
  // request to these spaces?"). That morning a visitor sent a request
  // for a team of 3 to 5, went to a nearby space's page and had to
  // start again; the second request arrived as one person, no date.
  //  - Nothing is ticked to start with: a space only gets a request
  //    from a visitor who chose it by name.
  //  - The spaces are the page's own "Also in <area>" ones (page_nearby),
  //    so a page on Nomadwise Premium offers none (26 Nov 2026 rule).
  //  - Each one is sent through that space's own page, loaded out of
  //    sight, exactly as an area page does, so it is filed, passed on
  //    and counted like any other request. The space is not told the
  //    visitor asked anyone else.
  function askedList() {
    try { return JSON.parse(sessionStorage.getItem('nw_asked') || '[]') || []; } catch (e) { return []; }
  }
  function askedAdd(slug) {
    try {
      var l = askedList();
      if (l.indexOf(slug) < 0) { l.push(slug); sessionStorage.setItem('nw_asked', JSON.stringify(l.slice(-30))); }
    } catch (e) {}
  }

  // ------------------------------------------- the last request, carried
  // A visitor who sends a request and then goes on to another space in
  // the same visit (a space nearby, the back button, another listing)
  // finds their answers already in: how many people, the date, name,
  // email and message, all still editable. Kept in this browser tab
  // only (sessionStorage), never sent anywhere by this, gone when the
  // tab closes and forgotten after three hours (Jonathan, 8 Dec 2026,
  // after the Dubai visitor of 27 Nov had to type it all twice).
  var MEM_KEY = 'nw_req', MEM_TTL = 3 * 3600 * 1000;
  var PEOPLE_N = { 'Just me': 1, '2': 2, '3 to 5': 3, '6 to 10': 6, 'More than 10': 11 };
  function memGet() {
    if (FRAMED) return null;
    try {
      var m = JSON.parse(sessionStorage.getItem(MEM_KEY) || 'null');
      if (!m || typeof m !== 'object' || !(Date.now() - (+m.t || 0) < MEM_TTL)) return null;
      return m;
    } catch (e) { return null; }
  }
  function memPut(m) {
    if (FRAMED) return;
    try { m.t = Date.now(); sessionStorage.setItem(MEM_KEY, JSON.stringify(m)); } catch (e) {}
  }
  function memText(v, n) { return String(v == null ? '' : v).slice(0, n); }
  function memPeople(m) { return m && PEOPLE.indexOf(m.people) >= 0 ? m.people : ''; }
  // The day they asked for, if it has not gone by yet.
  function memDate(m) {
    if (!m || m.flex || !m.date) return null;
    var d = new Date(+m.date);
    if (isNaN(d.getTime())) return null;
    d.setHours(0, 0, 0, 0);
    return d < today0() ? null : d;
  }
  // After a request from the price list.
  function memSaveSheet() {
    var pn = (S.peopleN && bucket(S.peopleN) === S.people) ? S.peopleN : (PEOPLE_N[S.people] || 0);
    memPut({
      name: memText(S.name, 200), email: memText(S.email, 200), news: !!S.news,
      msg: memText(S.message.trim(), 1500), people: S.people, pn: pn,
      date: (!S.flexible && S.date) ? S.date.getTime() : 0, flex: !!S.flexible
    });
  }
  // After a request from the site's own pop-up (no people or date there,
  // so those keep what an earlier request said).
  function memSaveSite(w) {
    if (!w || !EMAIL_OK(String(w.email || '').trim())) return;
    var m = memGet() || {};
    m.name = memText(String(w.name || '').trim(), 200);
    m.email = memText(String(w.email || '').trim(), 200);
    m.news = !!w.news;
    if (String(w.text || '').trim()) m.msg = memText(String(w.text).trim(), 1500);
    memPut(m);
  }
  // The site's own pop-up, as it opens: the empty boxes get the last
  // name, email and message. Anything already typed is left alone.
  function memFillSite() {
    if (FRAMED || S.sending || ALSO.busy) return;
    var m = memGet();
    var f = document.getElementById('wf-form-Research-Form');
    if (!m || !f) return;
    [['Text-area', m.msg], ['Name-Of-Customer-2', m.name], ['email-of-customer-2', m.email]].forEach(function (p) {
      var el = f.querySelector('[name="' + p[0] + '"]');
      if (!el || !p[1] || String(el.value || '').trim()) return;
      el.value = memText(p[1], p[0] === 'Text-area' ? 1500 : 200);
      el.dispatchEvent(new Event('input', { bubbles: true }));
      el.dispatchEvent(new Event('change', { bubbles: true }));
    });
  }
  document.addEventListener('click', function (e) {
    var t = e.target && e.target.closest && e.target.closest('.research-button, #research-button-wrapper');
    if (t) setTimeout(memFillSite, 60);
  }, true);
  (function () {
    var m = memGet();
    if (!m) return;
    S.name = memText(m.name, 200); S.email = memText(m.email, 200); S.news = !!m.news;
    if (memPeople(m)) S.people = memPeople(m);
  })();
  function awayText(metres) {
    var m = Number(metres);
    if (!isFinite(m)) return '';
    return (m < 1000 ? Math.max(50, Math.round(m / 10) * 10) + ' m' : (m / 1000).toFixed(1).replace(/\.0$/, '') + ' km');
  }
  // What is being asked, in words any space understands: the price's own
  // name belongs to the space it came from ("Meeting room Tokyo").
  function alsoWhat(it) {
    if (it.cat === 'meeting_room') return 'A meeting room';
    if (it.cat === 'private_office') return 'A private office';
    if (it.cat === 'coworking' && it.period === 'day') return 'A day pass';
    if (it.cat === 'coworking' && it.period === 'month') return 'A desk for the month';
    return it.full;
  }
  function alsoOffer(cb) {
    // Requests still going out from the last one are left to finish.
    if (ALSO.busy) return;
    ALSO.list = []; ALSO.on = {}; ALSO.st = {}; ALSO.did = 0; ALSO.detail = null;
    if (AREA || FRAMED || !PREVIEW || CAFE) return;
    var from = SLUG;
    nearbyList().then(function (list) {
      if (!Array.isArray(list) || !S.sent || SLUG !== from) return;
      var asked = askedList();
      ALSO.list = list.filter(function (s) { return s && s.slug && s.name && asked.indexOf(String(s.slug).toLowerCase()) < 0; }).slice(0, 4);
      if (cb) cb(ALSO.list.length);
      if (!ALSO.list.length) return;
      if (!DEMO) track('also_offer_shown', { slug: SLUG, spaces: ALSO.list.length, from: SITE ? 'site' : 'prices' });
      render();
      ALSO.list.forEach(alsoInfo);
    }).catch(function () {});
  }
  // A nearby space's own page, read once: its photos, features, week of
  // hours, area and map, so a visitor can decide without leaving this
  // screen (Jonathan, 27 Nov 2026: "View" took them away from sending).
  // Every piece is optional: what the page does not have is left out.
  function alsoInfo(s) {
    if (INFO[s.slug]) return;
    var info = INFO[s.slug] = { photos: [], tags: [], hours: [], area: '', map: '' };
    fetch('/coworking/' + s.slug).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
      if (!t) return;
      var mm = /<meta[^>]+property="og:image"[^>]+content="([^"]+)"/i.exec(t) ||
        /<meta[^>]+content="([^"]+)"[^>]+property="og:image"/i.exec(t);
      if (mm && /^https:\/\//i.test(mm[1])) ALSO.pics[s.slug] = mm[1].replace(/"/g, '%22');
      try {
        var d = new DOMParser().parseFromString(t, 'text/html');
        var gone = function (el) { return !!(el.closest && el.closest('.w-condition-invisible')); };
        [].slice.call(d.querySelectorAll('.gallery__component img.gallery__image, .image-div-mobile .w-slide img')).forEach(function (im) {
          var u = im.getAttribute('src') || im.getAttribute('data-src') || '';
          if (/^https:\/\//i.test(u) && info.photos.indexOf(u) < 0 && info.photos.length < 8 && !gone(im)) info.photos.push(u);
        });
        [].slice.call(d.querySelectorAll('.modal-filtertag-div .modal-filtertag-tag')).forEach(function (el) {
          if (gone(el) || el.classList.contains('modal-filtertag-tag-empty')) return;
          var w = String(el.textContent || '').replace(/\s+/g, ' ').trim();
          if (w && w.length <= 32 && !/^add a tag$/i.test(w) && info.tags.indexOf(w) < 0) info.tags.push(w);
        });
        var grid = d.querySelector('.div-block-77 .wifi-openinghours-quickstack');
        var cells = grid ? grid.querySelectorAll('.w-layout-cell') : [];
        if (cells.length >= 14) {
          for (var i = 0; i < 7; i++) {
            var dy = String(cells[i * 2].textContent || '').replace(/\s+/g, ' ').trim();
            var vl = String(cells[i * 2 + 1].textContent || '').replace(/\s+/g, ' ').trim();
            if (!dy || !vl) { info.hours = []; break; }
            info.hours.push([dy, vl]);
          }
        }
        var loc = d.querySelector('.location-div');
        var ar = loc ? String(loc.textContent || '').split(',')[0].replace(/\s+/g, ' ').trim() : '';
        if (ar && ar.length < 40) info.area = ar;
        var fr = d.querySelector('.map-div-mobile iframe');
        var src = fr ? (fr.getAttribute('src') || fr.getAttribute('data-src') || '') : '';
        if (/^https:\/\/(www\.)?google\.[a-z.]+\/maps/i.test(src)) info.map = src;
      } catch (e) {}
      if (!info.photos.length && ALSO.pics[s.slug]) info.photos.push(ALSO.pics[s.slug]);
      if (S.sheetOpen && S.sent && !ALSO.busy) render();
    }).catch(function () {});
  }
  // The price on a card answers what was just asked: a day pass shows
  // that space's day pass. A space with prices but not for this says so.
  var NEED_WORD = { day: 'Day pass', desk: 'Desk', office: 'Private office', room: 'Meeting room' };
  var PER_SAY = { hour: ' an hour', 'half day': ' a half day', day: ' a day', week: ' a week', month: ' a month', year: ' a year' };
  function alsoPrice(s) {
    var it = SITE ? null : pickedItem();
    var need = it ? needOfKind(it.cat, it.period) : null;
    if (!need) return nearPrice(s.prices);
    var best = null, bper = '';
    (s.prices || []).forEach(function (p) {
      if (p.amount == null) return;
      var details = (p.details || []).map(function (x) { return String(x || '').trim(); }).filter(Boolean);
      var per = periodOf(p.name, details, p.category);
      if (needOfKind(p.category, per) !== need) return;
      if (!best || Number(p.amount) < Number(best.amount)) { best = p; bper = per; }
    });
    if (!best) return (s.prices || []).length ? NEED_WORD[need] + ': price on request' : '';
    return NEED_WORD[need] + ' from ' + money(best.amount, best.currency, best.label).replace(/^from\s+/i, '') +
      (need === 'day' && bper === 'day' ? '' : (PER_SAY[bper] || ''));
  }
  function alsoWhere(s) {
    var away = awayText(s.metres), info = INFO[s.slug] || {};
    var from = away ? away + ' from ' + (String(spaceName()).split(' - ')[0].trim() || 'this space') : '';
    return [info.area, from].filter(Boolean).join(' \u00b7 ');
  }
  function alsoRate(s) {
    if (!s.rating) return '';
    var n = Number(s.reviews);
    return '<i aria-hidden="true">\u2605</i> ' + esc(String(s.rating)) + ' on Google' + (n > 0 ? ' (' + esc(String(n)) + (n === 1 ? ' review)' : ' reviews)') : '');
  }
  function chips(list, max) {
    var l = (list || []).slice(0, max || 99);
    return l.length ? '<span class="nwp-chips">' + l.map(function (w) { return '<span class="nwp-chip">' + esc(w) + '</span>'; }).join('') + '</span>' : '';
  }
  function detailSpace() {
    return ALSO.detail ? ALSO.list.filter(function (s) { return s.slug === ALSO.detail; })[0] || null : null;
  }
  function alsoOpenDetail(slug) {
    ALSO.detail = slug;
    var s = detailSpace();
    if (!s) { ALSO.detail = null; return; }
    if (!DEMO) track('also_details', { slug: SLUG, to: slug });
    alsoInfo(s);
    if (!DET[slug]) {
      DET[slug] = { loading: true };
      fetch(URL_ + '/rest/v1/rpc/page_prices', {
        method: 'POST',
        headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_slug: slug })
      }).then(function (r) { return r.ok ? r.json() : null; }).then(function (raw) {
        DET[slug] = raw || {};
        if (S.sheetOpen && S.sent && ALSO.detail === slug) render();
      }).catch(function () { DET[slug] = {}; });
    }
    S.focusKey = 'det-back';
    render();
    try { sheet.querySelector('.nwp-bd').scrollTop = 0; } catch (e) {}
  }
  // One space, in this same pop-up: photos, where it is, hours, prices
  // and features, with "Add to my request" at the bottom.
  function alsoDetailHtml(s) {
    var info = INFO[s.slug] || {}, raw = DET[s.slug] || {};
    var h = '<div class="nwp-det"><button type="button" class="nwp-det-back" data-a="det-back" data-k="det-back">' + ICON_CHEV + 'Back to spaces</button>';
    var meta = [alsoRate(s), esc(alsoWhere(s))].filter(Boolean);
    if (meta.length) h += '<p class="nwp-det-meta">' + meta.join(' \u00b7 ') + '</p>';
    var ph = info.photos || [];
    if (ph.length) {
      h += '<div class="nwp-det-phw"><div class="nwp-det-ph">' + ph.map(function (u, i) {
        return '<img src="' + esc(u) + '" alt="' + esc(s.name) + ', photo ' + (i + 1) + '" loading="' + (i < 2 ? 'eager' : 'lazy') + '">';
      }).join('') + '</div>' + (ph.length > 1
        ? '<button type="button" class="nwp-al-nav nwp-al-prev nwp-det-nav" data-a="also-nav" data-v="-1" aria-label="Earlier photos" hidden>' + ICON_CHEV + '</button>' +
          '<button type="button" class="nwp-al-nav nwp-al-next nwp-det-nav" data-a="also-nav" data-v="1" aria-label="More photos">' + ICON_CHEV + '</button>' : '') + '</div>';
    }
    var left = '', right = '';
    // Where it is.
    var addr = String(raw.address || '').replace(/\s+/g, ' ').trim();
    if (/^[A-Z0-9]{4}\+[A-Z0-9]{2,}/i.test(addr)) addr = '';
    var lat = Number(raw.lat), lng = Number(raw.lng), hasLL = raw.lat != null && raw.lng != null && isFinite(lat) && isFinite(lng);
    var mapSrc = info.map || (hasLL ? 'https://www.google.com/maps?q=' + lat + ',' + lng + '&z=15&output=embed' : '');
    var gm = hasLL ? 'https://www.google.com/maps/search/?api=1&query=' + lat + ',' + lng + (raw.place ? '&query_place_id=' + encodeURIComponent(raw.place) : '') : '';
    if (addr || mapSrc || info.area) {
      left += '<section><h5>Where it is</h5>' +
        (addr || info.area ? '<p>' + esc([addr, info.area].filter(Boolean).join(', ')) + '</p>' : '') +
        (mapSrc ? '<iframe class="nwp-det-map" src="' + esc(mapSrc) + '" title="Map of ' + esc(s.name) + '" loading="lazy" referrerpolicy="no-referrer-when-downgrade"></iframe>' : '') +
        (gm ? '<a class="nwp-det-link" href="' + esc(gm) + '" target="_blank" rel="noopener">Open in Google Maps</a>' : '') + '</section>';
    }
    // Hours.
    if (info.hours && info.hours.length === 7) {
      left += '<section><h5>Opening hours</h5><div class="nwp-det-list">' + info.hours.map(function (r) {
        return '<div><span>' + esc(r[0]) + '</span><b>' + esc(r[1]) + '</b></div>';
      }).join('') + '</div></section>';
    }
    // Prices, as on the space's own page.
    var groups = [];
    try { if (raw && raw.show && raw.prices && raw.prices.length) groups = shape(raw).groups; } catch (e) {}
    if (groups.length) {
      var rows = [];
      groups.forEach(function (g) { g.items.forEach(function (it) { rows.push(it); }); });
      right += '<section><h5>Prices</h5><div class="nwp-det-list">' + rows.slice(0, 10).map(function (it) {
        return '<div><span>' + esc(it.full) + '</span><b>' + esc(it.priceText) + '</b></div>';
      }).join('') + '</div>' + (rows.length > 10 ? '<p class="nwp-det-more">And ' + (rows.length - 10) + ' more on their page.</p>' : '') + '</section>';
    } else if (DET[s.slug] && DET[s.slug].loading) {
      right += '<section><h5>Prices</h5><p>Loading\u2026</p></section>';
    }
    if (info.tags && info.tags.length) right += '<section><h5>What\u2019s here</h5>' + chips(info.tags) + '</section>';
    if (left || right) h += '<div class="nwp-det-cols' + (left && right ? '' : ' one') + '">' + (left ? '<div>' + left + '</div>' : '') + (right ? '<div>' + right + '</div>' : '') + '</div>';
    h += '<a class="nwp-det-link" href="/coworking/' + esc(s.slug) + '" target="_blank" rel="noopener" data-a="also-view" data-v="' + esc(s.slug) + '">Open their full page in a new tab</a>';
    return h + '</div>';
  }
  function alsoHtml() {
    if (!ALSO.list.length) return '';
    var n = ALSO.list.filter(function (s) { return ALSO.on[s.slug]; }).length;
    var head = ALSO.did && !ALSO.busy
      ? 'Sent to ' + ALSO.did + ' more ' + (ALSO.did === 1 ? 'space' : 'spaces') + '. Each one replies to you by email.'
      : 'Want to also send your request to these spaces?';
    var h = '<div class="nwp-also"><h4 id="nwp-also-h">' + esc(head) + '</h4><div class="nwp-al-wrap"><div class="nwp-al-list nwp-al-n' + ALSO.list.length + '" role="group" aria-labelledby="nwp-also-h">';
    ALSO.list.forEach(function (s) {
      var st = ALSO.st[s.slug] || '';
      var on = !!ALSO.on[s.slug];
      var info = INFO[s.slug] || {};
      var rate = alsoRate(s), where = alsoWhere(s);
      var price = alsoPrice(s);
      var hrs = '';
      try { if (info.hours && info.hours.length === 7) hrs = hoursLine(info.hours.map(function (r) { return r[1]; })).replace(/:00\b/g, ''); } catch (e) {}
      var nph = (info.photos || []).length;
      var mark = st === 'sending' ? '<span class="nwp-spin nwp-al-spin" aria-hidden="true"></span>'
        : '<span class="nwp-al-box" aria-hidden="true">' + TICK + '</span>';
      var word = st === 'sent' ? '<span class="nwp-al-st">Sent</span>'
        : st === 'sending' ? '<span class="nwp-al-st">Sending</span>'
        : st === 'fail' ? '<span class="nwp-al-st nwp-al-bad">Not sent. Open their page to ask them.</span>' : '';
      var pic = nph ? info.photos[(PH[s.slug] || 0) % nph] : ALSO.pics[s.slug];
      h += '<div class="nwp-al-row' + (st ? ' is-' + st : '') + '">' +
        '<button type="button" class="nwp-al" role="checkbox" aria-checked="' + (on || st === 'sent') + '" data-a="also" data-v="' + esc(s.slug) + '" data-k="also-' + esc(s.slug) + '"' + (st || ALSO.busy ? ' disabled' : '') + '>' +
        mark + '<span class="nwp-al-pic" data-s="' + esc(s.slug) + '"' + (pic ? ' style="background-image:url(&quot;' + esc(pic) + '&quot;)"' : '') + '></span>' +
        '<span class="nwp-al-tx"><b>' + esc(s.name) + '</b>' + (rate ? '<span>' + rate + '</span>' : '') + (where ? '<span>' + esc(where) + '</span>' : '') +
        (hrs ? '<span>' + esc(hrs) + '</span>' : '') +
        (price ? '<span class="nwp-al-pr">' + esc(price) + '</span>' : '') + chips(info.tags, 2) + word + '</span></button>' +
        // Everything needed to decide is on the card itself; there is no
        // link away and no second screen (Jonathan, 27 Nov 2026: "just
        // the info they need to know or want to know, within the card").
        // The photo can be flicked through where the space has several.
        (nph > 1 ? '<button type="button" class="nwp-ph-nav nwp-ph-prev" data-a="card-ph" data-v="' + esc(s.slug) + '" data-d="-1" aria-label="Previous photo of ' + esc(s.name) + '">' + ICON_CHEV + '</button>' +
          '<button type="button" class="nwp-ph-nav nwp-ph-next" data-a="card-ph" data-v="' + esc(s.slug) + '" data-d="1" aria-label="Next photo of ' + esc(s.name) + '">' + ICON_CHEV + '</button>' : '') + '</div>';
    });
    // Three or four: the row scrolls sideways on a computer, two and a
    // half cards in view so each photo is wider, with an arrow at each
    // end that has more to show (Jonathan, 27 Nov 2026).
    h += '</div>' + (ALSO.list.length > 2
      ? '<button type="button" class="nwp-al-nav nwp-al-prev" data-a="also-nav" data-v="-1" aria-label="Earlier spaces" hidden>' + ICON_CHEV + '</button>' +
        '<button type="button" class="nwp-al-nav nwp-al-next" data-a="also-nav" data-v="1" aria-label="More spaces">' + ICON_CHEV + '</button>' : '');
    return h + '</div>' + (DEMO ? '<p class="nwp-al-demo">This is a preview. Nothing is sent from this screen.</p>' : '') + '</div>';
  }
  // Its button stays in view under the list, as Send request does.
  function alsoFoot() {
    if (!ALSO.list.length) return '';
    var n = ALSO.list.filter(function (s) { return ALSO.on[s.slug]; }).length;
    var h = '<div class="nwp-ft nwp-ft-also">';
    var ds = detailSpace();
    if (ds) {
      var dst = ALSO.st[ds.slug];
      if (dst || ALSO.busy) h += '<button type="button" class="nwp-done-btn" data-a="det-back" data-k="det-go">Back to spaces</button>';
      else if (ALSO.on[ds.slug]) h += '<button type="button" class="nwp-send" data-a="det-back" data-k="det-go">Added. Back to spaces</button>' +
        '<button type="button" class="nwp-al-no" data-a="det-remove" data-k="det-rm">Remove from my request</button>';
      else h += '<button type="button" class="nwp-send" data-a="det-add" data-k="det-go">Add to my request</button>' +
        '<button type="button" class="nwp-al-no" data-a="det-back" data-k="det-no">Back</button>';
      return h + '</div>';
    }
    if (ALSO.busy) {
      h += '<button type="button" class="nwp-send" disabled aria-busy="true"><span class="nwp-spin" aria-hidden="true"></span>Sending</button>';
    } else if (n > 0) {
      h += '<button type="button" class="nwp-send" data-a="also-send" data-k="also-send">Send to ' + n + (n === 1 ? ' space' : ' spaces') + '</button>' +
        '<button type="button" class="nwp-al-no" data-a="close" data-k="done">No thanks</button>';
    } else {
      h += '<button type="button" class="nwp-done-btn" data-a="close" data-k="done">' + 'Done' + '</button>';
    }
    return h + '</div>';
  }
  // One space: its own page, out of sight; its form filled and sent by
  // Webflow's own handler. Never tried twice, so nothing is sent twice.
  function alsoSendOne(s, text, cb) {
    var fr = document.createElement('iframe');
    fr.setAttribute('aria-hidden', 'true');
    fr.tabIndex = -1;
    fr.title = '';
    fr.style.cssText = 'position:absolute;left:-10000px;top:0;width:400px;height:600px;border:0;opacity:0;pointer-events:none';
    fr.src = '/coworking/' + s.slug;
    document.body.appendChild(fr);
    var over = false;
    var end = function (ok) {
      if (over) return;
      over = true;
      // The page inside asks for the request to be filed a moment after
      // it is sent (nudge); it is left alone until then.
      setTimeout(function () { try { fr.remove(); } catch (e) {} }, ok ? 5000 : 0);
      cb(ok);
    };
    var t0 = Date.now();
    (function ready() {
      var form = null, W = null;
      try {
        var d = fr.contentDocument;
        W = fr.contentWindow;
        if (d && d.readyState === 'complete' && W && (W.Webflow || W.jQuery)) form = d.getElementById('wf-form-Research-Form');
      } catch (e) { end(false); return; }
      if (!form) {
        if (Date.now() - t0 < 25000) { setTimeout(ready, 300); return; }
        end(false); return;
      }
      var box = form.closest('.w-form');
      var done = box && box.querySelector('.w-form-done');
      var fail = box && box.querySelector('.w-form-fail');
      if (!done) { end(false); return; }
      try {
        fillForm(form, W, text);
        if (form.checkValidity && !form.checkValidity()) { end(false); return; }
        var btn = form.querySelector('[type="submit"]');
        if (form.requestSubmit) form.requestSubmit(btn || undefined);
        else if (W.jQuery) W.jQuery(form).trigger('submit');
        else if (btn) btn.click();
        else { end(false); return; }
      } catch (e) { end(false); return; }
      var t1 = Date.now();
      var shown = function (el) { try { return el && W.getComputedStyle(el).display !== 'none'; } catch (e) { return false; } };
      (function wait() {
        if (shown(done)) { end(true); return; }
        if (shown(fail) || Date.now() - t1 > 45000) { end(false); return; }
        setTimeout(wait, 300);
      })();
    })();
  }
  function alsoSend() {
    var it = pickedItem();
    if ((!it && !SITE) || ALSO.busy || !S.sent) return;
    var todo = ALSO.list.filter(function (s) { return ALSO.on[s.slug] && !ALSO.st[s.slug]; });
    if (!todo.length) return;
    var text = SITE ? SITE.text : requestText(it, alsoWhat(it));
    var from = SLUG;
    ALSO.busy = true;
    if (!DEMO) track('also_send_pressed', { slug: SLUG, spaces: todo.length });
    var i = 0;
    (function next() {
      if (i >= todo.length) {
        ALSO.busy = false; S.focusKey = 'done';
        if (S.sheetOpen && S.sent) {
          render();
          try { sheet.querySelector('.nwp-bd').scrollTop = 0; } catch (e) {}
        }
        return;
      }
      var s = todo[i++];
      ALSO.st[s.slug] = 'sending'; ALSO.on[s.slug] = false;
      if (S.sheetOpen && S.sent) render();
      // The preview only acts it out.
      if (DEMO) { setTimeout(function () { ALSO.st[s.slug] = 'sent'; ALSO.did++; next(); }, 900); return; }
      alsoSendOne(s, text, function (ok) {
        ALSO.st[s.slug] = ok ? 'sent' : 'fail';
        if (ok) { ALSO.did++; askedAdd(String(s.slug).toLowerCase()); }
        track('also_request_sent', { slug: from, to: s.slug, ok: !!ok });
        next();
      });
    })();
  }

  // The green tick draws itself once, when the screen first shows. A
  // later redraw (a space ticked, a request going out) leaves it still
  // (Jonathan, 27 Nov 2026: it replayed on every click).
  var OK_DRAWN = false;
  function okStill() {
    var was = OK_DRAWN;
    OK_DRAWN = true;
    return was ? ' nwp-still' : '';
  }
  // The arrows beside a row of more than three spaces.
  function alsoArrows() {
    if (!sheet) return;
    [].slice.call(sheet.querySelectorAll('.nwp-al-wrap, .nwp-det-phw')).forEach(function (w) {
      var l = w.firstElementChild, p = w.querySelector('.nwp-al-prev'), n = w.querySelector('.nwp-al-next');
      if (!l || !p || !n) return;
      var more = l.scrollWidth - l.clientWidth > 4;
      p.hidden = !more || l.scrollLeft < 4;
      n.hidden = !more || l.scrollLeft > l.scrollWidth - l.clientWidth - 4;
    });
  }

  // The pop-up's inside: the price, the form, Send; or "Sent".
  // The Request sent screen with spaces to offer keeps its top short:
  // the tick, "Request sent" and who replies sit in the top bar itself,
  // and what was asked is one line (Jonathan, 27 Nov 2026: "does it
  // not still feel a little tall").
  function sentHead() {
    return '<div class="nwp-hd nwp-hd-sent" role="status"><span class="nwp-ok-ic' + okStill() + '" aria-hidden="true">' + ICON_OK + '</span>' +
      '<div class="nwp-hd-t"><h2 id="nwp-dlg-h">Request sent</h2><small>' + esc(spaceName()) + ' will reply to you by email' +
      (S.email ? ' at <b>' + esc(S.email) + '</b>' : '') + '.</small></div>' +
      '<button type="button" class="nwp-x" data-a="close" data-k="x" aria-label="Close">' + ICON_X + '</button></div>';
  }
  function modalHtml() {
    var ds = S.sent ? detailSpace() : null;
    if (ds) {
      return '<div class="nwp-hd"><div class="nwp-hd-t"><small>A space nearby</small><h2 id="nwp-dlg-h">' + esc(ds.name) + '</h2></div>' +
        '<button type="button" class="nwp-x" data-a="close" data-k="x" aria-label="Close">' + ICON_X + '</button></div>' +
        '<div class="nwp-bd">' + alsoDetailHtml(ds) + '</div>' + alsoFoot();
    }
    if (SITE) {
      return sentHead() + '<div class="nwp-bd nwp-bd-sent">' + alsoHtml() + '</div>' + alsoFoot();
    }
    var it = pickedItem();
    if (!it) return '';
    var gi = groupOf(it.id);
    var pic = photoFor(gi);
    var head = '<div class="nwp-hd">' + (pic ? '<img src="' + esc(pic) + '" alt="">' : '') +
      '<div class="nwp-hd-t"><small>Send a request to ' + esc(data.space) + '</small><h2 id="nwp-dlg-h">' + esc(it.full) + '</h2>' +
      '<span class="nwp-chipp">' + esc(it.priceText) + (it.was ? ' · Nomadwise discount' : '') + '</span></div>' +
      '<button type="button" class="nwp-x" data-a="close" data-k="x" aria-label="Close">' + ICON_X + '</button></div>';
    if (S.sent) {
      var rows = [['What', it.full + ' (' + it.askText + ')'], ['People', S.people], ['When', S.sentWhen]];
      if (S.sentTime) rows.push(['Time', S.sentTime]);
      var sum = '<div class="nwp-sum">' + rows.map(function (r) { return '<div><span>' + esc(r[0]) + '</span><b>' + esc(r[1]) + '</b></div>'; }).join('') + '</div>';
      var also = alsoHtml();
      if (also) {
        var line = [it.full + ' (' + it.askText + ')', S.people === 'Just me' ? '1 person' : S.people + ' people', S.sentWhen, S.sentTime].filter(Boolean).join(' \u00b7 ');
        return sentHead() + '<div class="nwp-bd nwp-bd-sent"><p class="nwp-sent-line"><span>Your request:</span> ' + esc(line) + '</p>' + also + '</div>' + alsoFoot();
      }
      return head + '<div class="nwp-bd"><div class="nwp-ok' + (also ? ' nwp-ok-s' : '') + okStill() + '" role="status">' + ICON_OK +
        '<h3>Request sent</h3><p>' + esc(data.space) + ' will reply to you by email at <b>' + esc(S.email) + '</b>.</p>' +
        // Once the extra requests have gone the table steps aside, so
        // "Sent" beside each space is in view without scrolling.
        (also && ALSO.did && !ALSO.busy ? '' : sum) +
        (also ? '' : '<button type="button" class="nwp-done-btn" data-a="close" data-k="done">Done</button>') + '</div>' + also + '</div>' + alsoFoot();
    }
    var kind = kindOf(it);
    keepAhead(kind);
    var whenLabel = kind === 'start' ? 'When would you like to start?' : 'Which day?';
    var whenText = S.date ? fmtDate(S.date, true) : (kind === 'start' ? 'Pick a start date' : 'Pick a day');
    var h = head + '<div class="nwp-bd">';
    // Phones (Jonathan, 10 Dec 2026): the number of people already chosen
    // shows as one line with "Change", so the form fits on one screen.
    if (S.phone && S.people && !S.pplOpen && S.bad !== 'people') {
      h += '<div class="nwp-fl"><span class="nwp-lt">How many people?</span><div class="nwp-pplsum"><b>' +
        esc(S.people === 'Just me' ? 'Just me' : S.people + ' people') + '</b>' +
        '<button type="button" class="nwp-pplch" data-a="ppl" data-k="pplch" aria-label="Change how many people">Change</button></div></div>';
    } else {
      h += '<div class="nwp-fl"><span class="nwp-lt" id="nwp-ppl">How many people?</span>' + segHtml('people', PEOPLE, PEOPLE_LABEL, S.people, 'How many people') + '</div>';
    }
    h += '<div class="nwp-fl"><span class="nwp-lt" id="nwp-when-l">' + whenLabel + '</span>' +
      '<button type="button" class="nwp-when' + (S.bad === 'when' ? ' bad' : '') + (S.date ? '' : ' nwp-when-none') + '" data-a="cal" data-k="cal" aria-labelledby="nwp-when-l" aria-expanded="' + S.calOpen + '"' + (S.bad === 'when' ? ' aria-invalid="true"' : '') + '>' + ICON_CAL +
      '<span>' + esc(whenText) + '</span>' + ICON_CHEV + '</button>' +
      (S.bad === 'when' ? '<span class="nwp-hint nwp-hint-on">' + esc(S.error) + '</span>' : '') +
      (S.calOpen ? calendarHtml(kind) : '') + '</div>';
    if (kind === 'hour') {
      h += '<div class="nwp-fl"><label class="nwp-lt" for="nwp-time">Starting at</label><select class="nwp-in" id="nwp-time" data-f="time" data-k="time">';
      var hr0 = S.date ? firstHourOn(S.date) : HOUR_FIRST;
      for (var hr = hr0; hr <= HOUR_LAST; hr++) {
        var tt = hourText(hr);
        h += '<option' + (S.time === tt ? ' selected' : '') + '>' + tt + '</option>';
      }
      h += '</select>' + (hr0 > HOUR_FIRST ? '<span style="font-size:12.5px;color:#5D5D5D">Earlier times today have already passed.</span>' : '') +
        '</div><div class="nwp-fl"><span class="nwp-lt">For how long?</span>' + segHtml('length', LENGTHS, null, S.length, 'For how long') + '</div>';
    }
    h += '' +
      '<div class="nwp-fl"><label class="nwp-lt" for="nwp-name">Your name</label><input class="nwp-in' + (S.bad === 'name' ? ' bad' : '') + '" id="nwp-name" type="text" autocomplete="name" maxlength="120" data-f="name" data-k="name" value="' + esc(S.name) + '"' + (S.bad === 'name' ? ' aria-invalid="true"' : '') + '></div>' +
      '<div class="nwp-fl"><label class="nwp-lt" for="nwp-email">Your email</label><input class="nwp-in' + (S.bad === 'email' ? ' bad' : '') + '" id="nwp-email" type="email" inputmode="email" autocomplete="email" maxlength="200" data-f="email" data-k="email" value="' + esc(S.email) + '" aria-describedby="nwp-email-hint"' + (S.bad === 'email' ? ' aria-invalid="true"' : '') + '>' +
      '<span class="nwp-hint" id="nwp-email-hint">' + (S.bad === 'email' ? esc(S.error) : '') + '</span></div>';
    if (S.phone && !S.noteOpen && !S.message.trim()) {
      h += '<button type="button" class="nwp-addnote" data-a="note" data-k="addnote">+ Add a note (optional)</button>';
    } else {
      h += '<div class="nwp-fl"><label class="nwp-lt" for="nwp-msg">Anything to add? <i>(optional)</i></label>' +
        '<textarea class="nwp-in" id="nwp-msg" rows="2" maxlength="1500" data-f="message" data-k="message">' + esc(S.message) + '</textarea></div>';
    }
    // Newsletter for nomads (Jonathan, 6 Nov 2026): never ticked for them.
    h += '<label class="nwp-ck"><input type="checkbox" data-f="news" data-k="news"' + (S.news ? ' checked' : '') + '>' +
      '<span><b>Where to work from next?</b> Our monthly email has destination ideas and tips for working on the road. Unsubscribe any time.</span></label>';
    h += '</div><div class="nwp-ft">' +
      (S.error && S.bad !== 'email' && S.bad !== 'when' ? '<p class="nwp-err" role="alert">' + esc(S.error) + '</p>' : '') +
      '<button type="button" class="nwp-send" data-a="send" data-k="send"' + (S.sending ? ' disabled aria-busy="true"' : '') + '>' +
      (S.sending ? '<span class="nwp-spin" aria-hidden="true"></span>Sending' : 'Send request') + '</button>' +
      '<p class="nwp-trust">Free, with no obligation. ' + esc(data.space) + ' replies by email. Nomadwise receives a copy of replies, so we can help if you don\'t hear back. By sending you agree to our <a href="/legal-information" target="_blank" rel="noopener">terms</a>.</p></div>';
    return h;
  }

  function render() {
    if (!sheet && (!root || !data)) return;
    var active = document.activeElement;
    var key = S.focusKey || (active && active.getAttribute && active.getAttribute('data-k'));
    var drawList = !!(root && data);
    var phone = drawList ? root.clientWidth < 560 : window.innerWidth < 768;
    S.phone = phone;
    // The strip of tabs keeps its place when the list is redrawn, so
    // choosing "Other" does not jump the strip back to the start
    // (Jonathan, 24 Nov 2026).
    var strip = drawList ? root.querySelector('.nwp-tabs') : null;
    var stripAt = strip ? strip.scrollLeft : 0;
    if (drawList) root.innerHTML =
      '<h2 class="nwp-h">Passes and prices at ' + esc(data.space) + '</h2>' +
      '<p class="nwp-sub">' + (data.vat ? 'All prices ' + esc(data.vat.replace(/^prices?\s+/i, '')) + ', set by ' + esc(data.space) : 'Prices set by ' + esc(data.space)) +
      (data.checked ? ', ' + esc(data.checked) : '') + '. ' +
      'Sending a request is free and there\'s no obligation.' +
      // A Premium page links to the space's own website; a free page
      // does not, so the Request button stays the way to ask.
      (data.site ? ' <a class="nwp-site" href="' + esc(data.site) + '" target="_blank" rel="noopener">Visit website</a>' : '') + '</p>' +
      (phone ? tabsHtml() : listHtml());
    if (drawList) try {
      strip = root.querySelector('.nwp-tabs');
      if (strip && strip.scrollWidth > strip.clientWidth) {
        strip.scrollLeft = stripAt;
        // And the chosen tab is brought fully into view.
        var sel = strip.querySelector('.nwp-tab[aria-selected="true"]');
        if (sel) {
          var l = sel.offsetLeft - strip.offsetLeft, r = l + sel.offsetWidth;
          if (l < strip.scrollLeft) strip.scrollLeft = Math.max(0, l - 12);
          else if (r > strip.scrollLeft + strip.clientWidth) strip.scrollLeft = r - strip.clientWidth + 12;
        }
      }
    } catch (e) {}
    if (sheet) {
      // The pop-up keeps its place when it is redrawn (ticking a space
      // near the bottom must not jump the list back to the top).
      var bd0 = sheet.querySelector('.nwp-bd');
      var bdAt = bd0 && S.sent ? bd0.scrollTop : 0;
      var al0 = sheet.querySelector('.nwp-al-list');
      var alAt = al0 ? al0.scrollLeft : 0;
      sheet.querySelector('.nwp-dlg').innerHTML = S.sheetOpen ? modalHtml() : '';
      var bd1 = sheet.querySelector('.nwp-bd');
      if (bd1 && bdAt) bd1.scrollTop = bdAt;
      var al1 = sheet.querySelector('.nwp-al-list');
      if (al1 && alAt) al1.scrollLeft = alAt;
      alsoArrows();
    }
    if (key) {
      var scope = S.sheetOpen && sheet ? sheet : root;
      var el = scope && scope.querySelector('[data-k="' + key + '"]');
      if (el && el.focus) { try { el.focus({ preventScroll: true }); } catch (e) { el.focus(); } }
    }
    S.focusKey = null;
  }

  // ------------------------------------------------------- the pop-up
  var REDUCED = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  function openSheet(id, fromKey) {
    S.picked = id; S.sent = false; S.error = ''; S.bad = null; S.calOpen = false; S.returnKey = fromKey;
    var it = pickedItem();
    if (!it) return;
    var k = kindOf(it);
    var mem = DEMO ? null : memGet();
    if (S.kindFor !== k) {
      // The day from their last request in this visit, if there was one.
      // No day is filled in for them: the visitor picks it, so every
      // request carries a real date (Jonathan, 10 Dec 2026). A day they
      // picked on an earlier request in this visit is kept.
      S.date = memDate(mem);
      S.flexible = false; S.kindFor = k;
      // A meeting room starts with no number picked, so the space is
      // never told "just me" for a boardroom by mistake (a real number
      // carried from their last request is kept).
      if (k === 'hour') S.people = memPeople(mem) && memPeople(mem) !== 'Just me' ? memPeople(mem) : '';
      else if (!S.people) S.people = memPeople(mem) || 'Just me';
      var t = today0();
      S.monthOffset = S.date ? (S.date.getFullYear() - t.getFullYear()) * 12 + S.date.getMonth() - t.getMonth() : 0;
    }
    S.pplOpen = false; S.noteOpen = false;
    if (!S.message && mem && mem.msg) S.message = memText(mem.msg, 1500);
    S.sheetOpen = true;
    S.focusKey = 'people' + Math.max(0, PEOPLE.indexOf(S.people));
    document.documentElement.style.overflow = 'hidden';
    sheet.classList.add('open');
    render();
    // next frame: fade and rise in
    requestAnimationFrame(function () { requestAnimationFrame(function () { sheet.classList.add('in'); }); });
    track('price_enquiry_opened', { space: data.space, price: it.full, slug: SLUG });
    // Counted once per visit and page: the early sign that prices are
    // being acted on (Prices overview).
    hit('request');
  }
  function closeSheet() {
    if (!S.sheetOpen) return;
    if (DEMO) { DEMO = false; ALSO.list = []; ALSO.busy = false; S.email = ''; S.people = 'Just me'; S.kindFor = null; }
    S.sheetOpen = false;
    sheet.classList.remove('in');
    document.documentElement.style.overflow = '';
    var back = S.returnKey;
    var finish = function () {
      sheet.classList.remove('open');
      if (S.sent) { S.sent = false; S.message = ''; }
      SITE = null; ALSO.detail = null;
      sheet.querySelector('.nwp-dlg').innerHTML = '';
      var bt = AREA ? AREA_BTN : (back && root && root.querySelector('[data-k="' + back + '"]'));
      if (bt) { try { bt.focus({ preventScroll: true }); } catch (e) { bt.focus(); } }
    };
    if (REDUCED) finish(); else setTimeout(finish, S.phone ? 300 : 200);
  }

  // ------------------------------------------------------------- events
  function onClick(e) {
    var b = e.target.closest && e.target.closest('[data-a]');
    if (!b) return;
    var a = b.getAttribute('data-a'), v = b.getAttribute('data-v');
    S.focusKey = b.getAttribute('data-k');
    if (a === 'enq') { openSheet(v, b.getAttribute('data-k')); return; }
    if (a === 'close') { closeSheet(); return; }
    if (a === 'send') { send(); return; }
    if (a === 'also-send') { alsoSend(); return; }
    if (a === 'also-nav') {
      var row = b.parentElement && b.parentElement.firstElementChild, card = row && row.firstElementChild;
      var step = row && row.classList.contains('nwp-det-ph') ? Math.round(row.clientWidth * 0.7) : (card ? card.offsetWidth + 12 : 0);
      if (row && step) { try { row.scrollBy({ left: (+v) * step, behavior: REDUCED ? 'auto' : 'smooth' }); } catch (e) { row.scrollLeft += (+v) * step; } }
      return;
    }
    if (a === 'also-detail') { alsoOpenDetail(v); return; }
    if (a === 'card-ph') {
      var pl = (INFO[v] || {}).photos || [];
      if (pl.length < 2) return;
      PH[v] = ((PH[v] || 0) + (+b.getAttribute('data-d')) + pl.length) % pl.length;
      var pe = sheet.querySelector('.nwp-al-pic[data-s="' + v + '"]');
      if (pe) pe.style.backgroundImage = 'url("' + pl[PH[v]].replace(/"/g, '%22') + '")';
      if (!DEMO) track('also_photo', { slug: SLUG, to: v });
      return;
    }
    if (a === 'det-back' || a === 'det-add' || a === 'det-remove') {
      var cur = ALSO.detail;
      if (cur && a !== 'det-back' && !ALSO.busy && !ALSO.st[cur]) {
        ALSO.on[cur] = a === 'det-add';
        if (!DEMO) track('also_tick', { slug: SLUG, to: cur, on: !!ALSO.on[cur], from: 'details' });
      }
      ALSO.detail = null;
      S.focusKey = cur ? 'view-' + cur : null;
      render();
      try { sheet.querySelector('.nwp-bd').scrollTop = 0; } catch (e) {}
      return;
    }
    if (a === 'also-view') { track('also_view', { slug: SLUG, to: v }); return; }
    if (a === 'also') {
      if (ALSO.busy || ALSO.st[v]) return;
      ALSO.on[v] = !ALSO.on[v];
      if (!DEMO) track('also_tick', { slug: SLUG, to: v, on: !!ALSO.on[v] });
      // Only the tick and the button change; the rest of the screen is
      // left exactly as it is.
      b.setAttribute('aria-checked', String(!!ALSO.on[v]));
      var ft = sheet.querySelector('.nwp-ft-also');
      if (ft) ft.outerHTML = alsoFoot(); else render();
      return;
    }
    if (a === 'tab') { S.tab = +v; }
    else if (a === 'more') { S.more[v] = true; track('prices_show_all', { slug: SLUG, group: v }); }
    else if (a === 'seg') {
      S[b.getAttribute('data-f')] = v;
      if (S.bad === 'people' && b.getAttribute('data-f') === 'people') { S.bad = null; S.error = ''; }
    }
    else if (a === 'cal') { S.calOpen = !S.calOpen; }
    else if (a === 'ppl') { S.pplOpen = true; S.focusKey = 'people' + Math.max(0, PEOPLE.indexOf(S.people)); }
    else if (a === 'note') { S.noteOpen = true; S.focusKey = 'message'; }
    else if (a === 'prev') { S.monthOffset = Math.max(0, S.monthOffset - 1); }
    else if (a === 'next') { S.monthOffset = Math.min(11, S.monthOffset + 1); }
    else if (a === 'day') { S.date = new Date(+v); S.flexible = false; S.calOpen = false; S.focusKey = 'cal'; if (S.bad === 'when') { S.bad = null; S.error = ''; } }
    else if (a === 'quick') {
      if (v === 'flex') { S.flexible = true; }
      else {
        S.date = new Date(+v); S.flexible = false;
        var t = today0();
        S.monthOffset = (S.date.getFullYear() - t.getFullYear()) * 12 + S.date.getMonth() - t.getMonth();
      }
      S.calOpen = false; S.focusKey = 'cal';
    }
    render();
  }
  function onChange(e) {
    var f = e.target.getAttribute && e.target.getAttribute('data-f');
    if (f && e.target.tagName !== 'BUTTON') S[f] = e.target.type === 'checkbox' ? e.target.checked : e.target.value;
  }
  function onInput(e) {
    var t = e.target, f = t.getAttribute && t.getAttribute('data-f');
    if (!f || t.tagName === 'BUTTON') return;
    if (t.type === 'checkbox') { S[f] = t.checked; return; }
    S[f] = t.value;
    // Fixing a flagged field clears the flag as you type.
    if (S.bad === f && (f !== 'email' || EMAIL_OK(t.value))) {
      S.bad = null; S.error = '';
      t.classList.remove('bad'); t.removeAttribute('aria-invalid');
      var hint = sheet.querySelector('#nwp-email-hint'); if (hint && f === 'email') hint.textContent = '';
    }
  }
  function EMAIL_OK(v) { return /^[^@\s]+@[^@\s]+\.[^@\s]{2,}$/.test(String(v || '').trim()); }
  // Leaving the email box with a typo: say so there and then.
  function onFocusOut(e) {
    var t = e.target;
    if (!t.getAttribute || t.getAttribute('data-f') !== 'email') return;
    var v = t.value.trim();
    if (v && !EMAIL_OK(v)) {
      S.bad = 'email'; S.error = "That email doesn't look quite right.";
      t.classList.add('bad'); t.setAttribute('aria-invalid', 'true');
      var hint = sheet.querySelector('#nwp-email-hint'); if (hint) hint.textContent = S.error;
    }
  }
  // Arrow keys move along the tabs and the one-tap choices.
  function onKey(e) {
    var t = e.target;
    if (!t.getAttribute) return;
    var role = t.getAttribute('role');
    if ((role !== 'tab' && role !== 'radio') || ['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Home', 'End'].indexOf(e.key) < 0) return;
    var group = t.parentElement ? [].slice.call(t.parentElement.querySelectorAll('[role="' + role + '"]')) : [];
    var i = group.indexOf(t);
    if (i < 0) return;
    e.preventDefault();
    var n = e.key === 'Home' ? 0 : e.key === 'End' ? group.length - 1
      : (i + (e.key === 'ArrowLeft' || e.key === 'ArrowUp' ? -1 : 1) + group.length) % group.length;
    group[n].click();
  }

  // ------------------------------------------------------------ sending
  // The request as the space reads it. The emails that follow pick out
  // these lines (Asking about, People, Day or Starting, Time), so they
  // keep their wording.
  function requestText(it, what) {
    var kind = kindOf(it);
    var when = S.flexible ? 'Flexible on dates' : (S.date ? fmtDate(S.date, true) : 'Not given');
    var lines = [
      'Asking about: ' + what,
      'People: ' + S.people,
      (kind === 'start' ? 'Starting: ' : 'Day: ') + when
    ];
    if (kind === 'hour') lines.push('Time: from ' + S.time + ', ' + S.length);
    if (S.message.trim()) lines.push('', S.message.trim());
    lines.push('', '(Sent from the price list on the page.)');
    return lines.join('\n');
  }
  function fillForm(form, W, text) {
    function set(name, val) {
      var el = form.querySelector('[name="' + name + '"]');
      if (!el) return;
      if (el.type === 'checkbox') el.checked = !!val; else el.value = val;
      el.dispatchEvent(new W.Event('input', { bubbles: true }));
      el.dispatchEvent(new W.Event('change', { bubbles: true }));
    }
    set('Text-area', text);
    set('Name-Of-Customer-2', S.name);
    set('email-of-customer-2', S.email);
    set('ticked-terms-2', true);
    set('Agree-to-Receive-Marketing-2', S.news);
  }
  function send() {
    var it = pickedItem();
    if (!it || S.sending) return;
    S.name = S.name.trim(); S.email = S.email.trim();
    if (!S.people) { S.error = 'Please choose how many people.'; S.bad = 'people'; S.focusKey = 'people0'; render(); return; }
    if (!S.date) { S.error = kindOf(it) === 'start' ? 'Please pick the day you would like to start.' : 'Please pick a day.'; S.bad = 'when'; S.focusKey = 'cal'; S.calOpen = true; render(); return; }
    if (!S.name) { S.error = 'Please add your name.'; S.bad = 'name'; S.focusKey = 'name'; render(); return; }
    if (!EMAIL_OK(S.email)) { S.error = "That email doesn't look quite right."; S.bad = 'email'; S.focusKey = 'email'; render(); return; }
    S.bad = null;
    if (keepAhead(kindOf(it))) {
      S.error = 'That time has already passed, so we moved it on. Please check the day and time, then send again.';
      S.focusKey = 'time'; render(); return;
    }
    if (AREA && !frameForm()) {
      // The space's page is still loading out of sight: wait for it.
      if (!S.waitFrame) S.waitFrame = Date.now();
      if (Date.now() - S.waitFrame < 20000) {
        if (!S.frameWaitShown) { S.frameWaitShown = true; S.error = ''; render(); }
        setTimeout(send, 300);
        return;
      }
      S.waitFrame = 0; S.frameWaitShown = false;
      S.error = 'Sorry, this could not be sent from here. Please try again, or email spaces@nomadwise.io.';
      render();
      return;
    }
    S.waitFrame = 0; S.frameWaitShown = false;
    var form = AREA ? frameForm() : document.getElementById('wf-form-Research-Form');
    var W = (form && form.ownerDocument && form.ownerDocument.defaultView) || window;
    var box = form && form.closest('.w-form');
    if (!form) { S.error = 'Sorry, this could not be sent from here. Please email spaces@nomadwise.io.'; render(); return; }
    var kind = kindOf(it);
    fillForm(form, W, requestText(it, it.full + ' (' + it.askText + ')'));
    // The form's own checks (its email field is stricter than ours).
    if (form.checkValidity && !form.checkValidity()) {
      var bad = form.querySelector(':invalid');
      var nm = bad && bad.getAttribute('name');
      S.error = nm === 'email-of-customer-2' ? 'Please check your email address.'
        : (nm === 'Name-Of-Customer-2' ? 'Please check your name.' : 'Sorry, this could not be sent. Please email spaces@nomadwise.io.');
      S.focusKey = nm === 'email-of-customer-2' ? 'email' : (nm === 'Name-Of-Customer-2' ? 'name' : null);
      S.bad = S.focusKey;
      render();
      return;
    }
    var done = box && box.querySelector('.w-form-done');
    var fail = box && box.querySelector('.w-form-fail');
    // A thank-you still showing from the site's own pop-up is not ours.
    try { if (done) done.style.display = 'none'; if (fail) fail.style.display = 'none'; form.style.display = ''; } catch (e) {}
    S.sending = true; S.error = ''; S.focusKey = null; render();
    var started = Date.now(), gaveUp = false;
    function shown(el) { return el && W.getComputedStyle(el).display !== 'none'; }
    try {
      // Webflow's own handler sends it (its AJAX post); never a plain
      // browser submit, which would put the details in the address.
      var btn = form.querySelector('[type="submit"]');
      if (form.requestSubmit) form.requestSubmit(btn || undefined);
      else if (W.jQuery) W.jQuery(form).trigger('submit');
      else if (btn) btn.click();
    } catch (e) {
      S.sending = false; S.error = 'Sorry, that did not send. Please try again.'; render(); return;
    }
    (function wait() {
      if (shown(done)) {
        S.sending = false; S.sent = true; S.error = ''; S.focusKey = 'done'; OK_DRAWN = false;
        S.sentWhen = S.flexible ? 'Flexible on dates' : (S.date ? (kind === 'start' ? 'Starting ' : '') + fmtDate(S.date, true) : 'Not given');
        S.sentTime = kind === 'hour' ? 'From ' + S.time + ', ' + S.length : '';
        var gi = groupOf(it.id), ahead = S.date ? Math.round((new Date(S.date).setHours(12, 0, 0, 0) - today0().setHours(12, 0, 0, 0)) / 864e5) : null;
        track('price_enquiry_sent', { space: data.space, price: it.full, slug: SLUG, newsletter: !!S.news, from: AREA ? location.pathname : 'listing',
          need: (V2 && V2.need) || null, option: it.full, option_group: (data.groups[gi] || {}).title || null, option_kind: kind,
          people: S.people || null, people_n: S.people === 'Just me' ? 1 : (parseInt(S.people, 10) || null), days_ahead: isNaN(ahead) ? null : ahead,
          with_note: !!S.message.trim(), device: S.phone ? 'phone' : 'computer' });
        memSaveSheet();
        if (!AREA) { askedAdd(SLUG); alsoOffer(); }
        // the pop-up form is ready again for the next one
        setTimeout(function () {
          try {
            done.style.display = 'none'; form.style.display = ''; form.reset();
            form.querySelectorAll('.w--redirected-checked').forEach(function (x) { x.classList.remove('w--redirected-checked'); });
          } catch (e) {}
        }, 1500);
        render();
        return;
      }
      if (shown(fail)) {
        S.sending = false;
        S.error = 'Sorry, that did not send. Please try again, or email spaces@nomadwise.io.';
        try { fail.style.display = 'none'; form.style.display = ''; } catch (e) {}
        render();
        return;
      }
      // Slow: say so, but keep watching (and keep Send off) for a minute,
      // so a late success still counts and nothing is sent twice.
      if (!gaveUp && Date.now() - started > 20000) {
        gaveUp = true;
        S.error = 'This is taking a while. Please wait a moment.';
        render();
      }
      if (Date.now() - started > 60000) {
        S.sending = false;
        S.error = 'Sorry, that did not send. Please try again, or email spaces@nomadwise.io.';
        render();
        return;
      }
      setTimeout(wait, 300);
    })();
  }

  // ------------------------------------------------------------- start
  function mount() {
    if (root) { render(); return true; }
    var desc = document.querySelector('.left-column .modal-more-div') ||
      document.querySelector('.modal-more-div');
    var host = desc && desc.parentElement;
    if (!host && !AREA) return false;
    addStyles();
    root = document.createElement('section');
    root.className = 'nwp';
    root.id = 'prices';
    root.setAttribute('aria-label', 'Passes and prices');
    if (AREA) { root.hidden = true; document.body.appendChild(root); }
    else host.insertBefore(root, desc.nextSibling);
    [root].forEach(function (el) {
      el.addEventListener('click', onClick);
      el.addEventListener('change', onChange);
      el.addEventListener('input', onInput);
      el.addEventListener('keydown', onKey);
    });
    ensureSheet();
    render();
    // Tabs on a phone, the list on a computer: switch when the column crosses over.
    var rt = null;
    window.addEventListener('resize', function () {
      clearTimeout(rt);
      rt = setTimeout(function () { if ((root.clientWidth < 560) !== S.phone) render(); }, 150);
    });
    return true;
  }
  // The pop-up itself, made once. A page with no price list has it too,
  // for the Request sent screen after the site's own pop-up.
  function ensureSheet() {
    if (sheet) return;
    addStyles();
    sheet = document.createElement('div');
    sheet.className = 'nwp-sheet';
    sheet.innerHTML = '<div class="nwp-dlg" role="dialog" aria-modal="true" aria-labelledby="nwp-dlg-h"></div>';
    document.body.appendChild(sheet);
    // A click on the dimmed page around the pop-up closes it.
    sheet.addEventListener('mousedown', function (e) { if (e.target === sheet) closeSheet(); });
    [sheet].forEach(function (el) {
      el.addEventListener('click', onClick);
      el.addEventListener('change', onChange);
      el.addEventListener('input', onInput);
      el.addEventListener('keydown', onKey);
    });
    sheet.addEventListener('focusout', onFocusOut);
    sheet.addEventListener('load', function (e) { if (e.target && e.target.tagName === 'IMG') alsoArrows(); }, true);
    sheet.addEventListener('scroll', function (e) { if (e.target && e.target.classList && (e.target.classList.contains('nwp-al-list') || e.target.classList.contains('nwp-det-ph'))) alsoArrows(); }, true);
    document.addEventListener('keydown', function (e) {
      if (!S.sheetOpen) return;
      if (e.key === 'Escape') { closeSheet(); return; }
      // Tab stays inside the pop-up while it is open
      if (e.key === 'Tab') {
        var f = [].slice.call(sheet.querySelectorAll('button:not([disabled]):not([tabindex="-1"]),select,input,textarea,a[href]'));
        if (!f.length) return;
        var first = f[0], last = f[f.length - 1];
        if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
        else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
        else if (!sheet.contains(document.activeElement)) { e.preventDefault(); first.focus(); }
      }
    });
  }

  // Any enquiry sent from this page (the price list or the site's own
  // Send an enquiry pop-up): ask for it to be filed now, so the person
  // gets their confirmation email within minutes (migration 244).
  function nudge() {
    try {
      fetch(URL_ + '/rest/v1/rpc/enquiry_nudge', {
        method: 'POST', keepalive: true,
        headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
        body: '{}'
      }).catch(function () {});
    } catch (e) {}
  }
  document.addEventListener('submit', function (ev) {
    var f = ev.target;
    if (!f || f.id !== 'wf-form-Research-Form') return;
    var box = f.parentElement, done = box && box.querySelector('.w-form-done'), t0 = Date.now();
    // Whose send this is, and what was written, are read now: by the
    // time the thank-you shows the form may be cleared.
    var ours = S.sending || ALSO.busy || FRAMED;
    var val = function (n) { var el = f.querySelector('[name="' + n + '"]'); return el ? (el.type === 'checkbox' ? el.checked : String(el.value || '')) : ''; };
    var wrote = { text: val('Text-area'), name: val('Name-Of-Customer-2'), email: val('email-of-customer-2'), news: !!val('Agree-to-Receive-Marketing-2') };
    (function look() {
      if (done && getComputedStyle(done).display !== 'none') {
        setTimeout(nudge, 1500);
        // A request sent from the site's own pop-up ("What do you need"
        // on a page with no matching price) had no "sent" step in the
        // visitor numbers; one from the price list is counted already
        // (Jonathan, 27 Nov 2026).
        if (!ours) { track('site_enquiry_sent', { slug: SLUG }); askedAdd(SLUG); memSaveSite(wrote); siteSent(wrote); }
        return;
      }
      if (Date.now() - t0 < 60000) setTimeout(look, 500);
    })();
  }, true);

  // After a request sent from the site's own pop-up, the Request sent
  // screen with the spaces nearby opens over it (Jonathan, 27 Nov 2026:
  // "do 1"). Only when there is a space to offer; otherwise the site's
  // own thank-you is left as it is.
  function siteSent(w) {
    if (AREA || FRAMED || !PREVIEW || CAFE || S.sheetOpen || ALSO.busy) return;
    if (!w || !w.text.trim() || !EMAIL_OK(w.email)) return;
    SITE = { text: w.text };
    S.name = w.name.trim(); S.email = w.email.trim(); S.news = !!w.news;
    S.picked = null; S.sent = true; S.error = ''; S.bad = null; OK_DRAWN = false;
    alsoOffer(function (n) {
      if (!n || !SITE) { SITE = null; S.sent = false; return; }
      ensureSheet();
      S.sheetOpen = true; S.returnKey = null; S.focusKey = null;
      document.documentElement.style.overflow = 'hidden';
      sheet.classList.add('open');
      requestAnimationFrame(function () { requestAnimationFrame(function () { sheet.classList.add('in'); }); });
    });
  }

  // ------------------------------------------- temporarily closed
  // The owner marked the space temporarily closed in their Owner
  // account (CR-36, migration 250): a notice under the page title until
  // the day it opens again. Every listing page, price list or not.
  var DAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  var MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December'];
  function longDay(iso) {
    var p = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso || ''));
    if (!p) return '';
    var d = new Date(Date.UTC(+p[1], +p[2] - 1, +p[3]));
    return DAYS[d.getUTCDay()] + ' ' + d.getUTCDate() + ' ' + MONTHS[d.getUTCMonth()] + ' ' + d.getUTCFullYear();
  }
  function showClosed(c) {
    var day = longDay(c && c.reopens_on);
    if (!day || document.querySelector('.nwp-closed')) return;
    var h1 = document.querySelector('h1');
    var box = h1 && h1.parentElement && h1.parentElement.parentElement;
    if (!box) return;
    var el = document.createElement('div');
    el.className = 'nwp-closed';
    el.setAttribute('role', 'status');
    el.setAttribute('style', 'display:flex;align-items:flex-start;gap:10px;margin:14px 0 4px;padding:12px 14px;' +
      'border-radius:8px;background:#FFF6E5;border:1px solid #F3D28B;color:#4A3200;' +
      'font-family:inherit;font-size:15px;line-height:1.45;max-width:640px;box-sizing:border-box');
    el.innerHTML =
      '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#B26B00" stroke-width="2" ' +
      'stroke-linecap="round" aria-hidden="true" style="flex:none;margin-top:1px">' +
      '<circle cx="12" cy="12" r="9"></circle><path d="M12 7v5l3 2"></path></svg>' +
      '<div><strong style="display:block;font-weight:700;color:#3A2700">Temporarily closed</strong>' +
      esc((c.space || 'This space') + ' opens again on ' + day + '.') + '</div>';
    box.appendChild(el);
  }

  // ------------------------------------------------ our own page counts
  // Views of this listing page and taps on its Directions link, for the
  // owner's Performance tab and monthly email (migration 251). Once per
  // visitor session per page, no cookies (sessionStorage only).
  function hit(kind) {
    // A team device (nomadwise.io/?team) is not a visitor: its views
    // and taps are left out of the counts (Jonathan, 22 Nov 2026).
    try { if (localStorage.getItem('nw_team')) return; } catch (e) {}
    var key = 'nw_' + kind + '_' + SLUG;
    try { if (sessionStorage.getItem(key)) return; sessionStorage.setItem(key, '1'); } catch (e) {}
    try {
      fetch(URL_ + '/rest/v1/rpc/page_hit', {
        method: 'POST', keepalive: true,
        headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_slug: SLUG, p_kind: kind })
      }).catch(function () {});
    } catch (e) {}
  }
  // A page view only counts for a person, not an automated browser
  // (Jonathan, 1 Dec 2026: from 6 Nov the counter ran about 3 times
  // PostHog's people-only figure, mostly crawlers loading many pages
  // once). Skipped: browsers that say they are automated, headless or
  // bot user agents, and Chrome, Firefox or Edge 100 to 125 (old builds
  // crawlers pose as). Counted once the page has been in view for 5
  // seconds, so a bot that loads and leaves is not counted.
  var BOT_UA = /(headless|phantom|curl|python|bot|spider|crawler|lighthouse|(Chrome|Firefox|Edg)\/1(0[0-9]|1[0-9]|2[0-5])\.)/i;
  function looksAutomated() {
    try {
      if (navigator.webdriver) return true;
      if (BOT_UA.test(navigator.userAgent || '')) return true;
      if (!navigator.languages || !navigator.languages.length) return true;
    } catch (e) { return true; }
    return false;
  }
  function realView() {
    if (looksAutomated()) return;
    var seen = 0, last = 0, done = false, timer = null;
    function tick() {
      if (done) return;
      if (document.visibilityState === 'visible') {
        var now = Date.now();
        if (last) seen += now - last;
        last = now;
        if (seen >= 5000) { done = true; clearInterval(timer); hit('view'); }
      } else {
        last = 0;
      }
    }
    last = document.visibilityState === 'visible' ? Date.now() : 0;
    timer = setInterval(tick, 1000);
  }
  var MAPS = /(google\.[a-z.]+\/maps|maps\.google\.|maps\.app\.goo\.gl|goo\.gl\/maps|maps\.apple\.com)/i;
  document.addEventListener('click', function (ev) {
    var a = ev.target && ev.target.closest ? ev.target.closest('a[href]') : null;
    if (a && MAPS.test(a.getAttribute('href') || '')) hit('directions');
  }, true);

  // A Request button on an area page ("Meeting rooms in Shoreditch",
  // /workspace/<slug>) links here as /coworking/<slug>?request=<price id>:
  // the request pop-up opens with that price already chosen (Jonathan,
  // 22 Nov 2026). An id that is not on this page opens nothing.
  function fromLink() {
    var id = '';
    try { id = new URLSearchParams(location.search).get('request') || ''; } catch (e) { return; }
    if (!/^[0-9a-f-]{36}$/i.test(id)) return;
    S.picked = id;
    if (!pickedItem()) { S.picked = null; return; }
    S.picked = null;
    try { root.scrollIntoView({ block: 'start' }); } catch (e) {}
    openSheet(id);
    track('area_page_request_opened', { slug: SLUG, from: document.referrer || '' });
  }

  // /coworking/<slug>?show=sent opens the Request sent screen as a
  // visitor would see it after sending, with the spaces nearby, so it
  // can be looked at on the real page (Jonathan, 27 Nov 2026: "show me
  // example live url"). Nothing is sent or counted; pressing the button
  // only acts it out.
  function sentDemo() {
    var q = '';
    try { q = new URLSearchParams(location.search).get('show') || ''; } catch (e) { return; }
    if (q !== 'sent' || !data || !data.groups.length || !sheet) return;
    var it = data.groups[0].items[0];
    if (!it) return;
    DEMO = true; OK_DRAWN = false;
    S.picked = it.id;
    var k = kindOf(it);
    S.kindFor = k;
    S.date = openDay(k === 'start' ? nextMonday() : addDays(today0(), 1));
    S.flexible = false;
    S.people = '3 to 5';
    S.email = 'you@example.com';
    S.sent = true; S.error = ''; S.bad = null;
    S.sentWhen = (k === 'start' ? 'Starting ' : '') + fmtDate(S.date, true);
    S.sentTime = k === 'hour' ? 'From ' + S.time + ', ' + S.length : '';
    S.sheetOpen = true;
    document.documentElement.style.overflow = 'hidden';
    sheet.classList.add('open');
    render();
    requestAnimationFrame(function () { requestAnimationFrame(function () { sheet.classList.add('in'); }); });
    alsoOffer();
  }

  // ---------------------------------------------------- area pages
  // The space's own page, loaded out of sight, so a request sent from
  // the area page goes through that page's form exactly as one sent on
  // the page itself (same form, same listing name, same import).
  var frame = null, frameSlug = '', cache = {};
  function areaFrame(slug) {
    if (frame && frameSlug === slug) return;
    if (frame) { try { frame.remove(); } catch (e) {} }
    frameSlug = slug;
    frame = document.createElement('iframe');
    frame.setAttribute('aria-hidden', 'true');
    frame.tabIndex = -1;
    frame.title = '';
    frame.style.cssText = 'position:absolute;left:-10000px;top:0;width:400px;height:600px;border:0;opacity:0;pointer-events:none';
    frame.src = '/coworking/' + slug;
    document.body.appendChild(frame);
  }
  function frameForm() {
    try {
      var d = frame && frame.contentDocument;
      if (!d || d.readyState !== 'complete') return null;
      var w = frame.contentWindow;
      if (!w.Webflow && !w.jQuery) return null;
      return d.getElementById('wf-form-Research-Form');
    } catch (e) { return null; }
  }
  function areaOpen(slug, id, btn, href) {
    AREA_BTN = btn;
    var card = btn.closest && btn.closest('.aw-card');
    var img = card && card.querySelector('img');
    AREA_PIC = img ? (img.currentSrc || img.src) : '';
    areaFrame(slug);
    var got = cache[slug] ? Promise.resolve(cache[slug]) : fetch(URL_ + '/rest/v1/rpc/page_prices', {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_slug: slug })
    }).then(function (r) { return r.ok ? r.json() : null; });
    got.then(function (raw) {
      if (!raw || !raw.prices) throw new Error('no prices');
      cache[slug] = raw;
      SLUG = slug;
      SHUT = Array.isArray(raw.closed_days) ? raw.closed_days.map(Number) : [];
      data = shape(raw);
      S.picked = id;
      if (!pickedItem() || !mount()) throw new Error('no price');
      S.sent = false;
      openSheet(id);
    }).catch(function () { location.href = href; });
  }
  if (AREA) {
    document.addEventListener('click', function (ev) {
      var a = ev.target && ev.target.closest ? ev.target.closest('a.aw-req') : null;
      if (!a || ev.metaKey || ev.ctrlKey || ev.shiftKey) return;
      var u;
      try { u = new URL(a.href, location.href); } catch (e) { return; }
      var mm = /^\/coworking\/([a-z0-9-]+)\/?$/i.exec(u.pathname);
      var id = u.searchParams.get('request') || '';
      if (!mm || !/^[0-9a-f-]{36}$/i.test(id)) return;
      ev.preventDefault();
      areaOpen(mm[1].toLowerCase(), id, a, a.href);
    }, true);
  }

  // "Google rating" beside the stars, so a visitor knows whose rating
  // it is (visitor audit, 23 Nov 2026). Plain words, no link.
  function ratingLabel() {
    try {
      var w = document.querySelectorAll('.google-rating-wrapper');
      for (var i = 0; i < w.length; i++) {
        if (w[i].querySelector('.nwp-gr') || !/\d/.test(w[i].textContent || '')) continue;
        var sp = document.createElement('span');
        sp.className = 'nwp-gr';
        sp.textContent = 'Google rating';
        sp.style.cssText = 'font-size:13px;font-weight:400;color:#5E6670;margin-left:4px;white-space:nowrap';
        w[i].appendChild(sp);
      }
    } catch (e) {}
  }

  // The grey tags under the photos: a tag shown twice shows once, and a
  // tag that only says "No" (or nothing) is not shown (visitor audit,
  // 23 Nov 2026: "Skype Room" twice on five of six pages; Jonathan, 24
  // Nov 2026: "remove the doubled skype room", "and the stray no tag").
  // The page's own tags are untouched; the repeats are only hidden.
  function tidyTags() {
    try {
      var boxes = document.querySelectorAll('.modal-filtertag-div');
      for (var b = 0; b < boxes.length; b++) {
        var seen = {}, tags = boxes[b].querySelectorAll('.modal-filtertag-tag');
        for (var i = 0; i < tags.length; i++) {
          var tx = tags[i].querySelector('.modal-filtertag-tagtext');
          if (!tx) continue;
          if (tags[i].classList.contains('w-condition-invisible')) continue;
          // Skype closed in May 2025: the tag says "Call Room".
          if (/^\s*skype room\s*$/i.test(tx.textContent || '')) tx.textContent = 'Call Room';
          var k = String(tx.textContent || '').replace(/\s+/g, ' ').trim().toLowerCase();
          if (!k || k === 'no' || k === 'none' || k === 'n/a' || seen[k]) tags[i].style.display = 'none';
          else seen[k] = 1;
        }
      }
    } catch (e) {}
  }

  // On a phone the price list sits two to four screens down, below the
  // hours, map, tags and description (visitor audit, 23 Nov 2026). A
  // link under the top "Send a request" button says the prices are
  // there and jumps to them. Phones only (see .nwp-jump).
  function jumpLink() {
    try {
      if (!data || !data.groups.length || document.querySelector('.nwp-jump')) return;
      var bw = document.querySelector('.left-column .buttons-wrapper');
      if (!bw || !bw.parentElement) return;
      var g = data.groups[0];
      var from = g.price
        ? ', from ' + g.price + g.per.replace('/month', '/mo').replace('/hour', '/hr') : '';
      var a = document.createElement('a');
      a.className = 'nwp-jump';
      a.href = '#prices';
      a.textContent = from ? 'See prices' + from : 'See passes and options';
      a.addEventListener('click', function () { track('prices_jump_link', { slug: SLUG }); });
      bw.parentElement.insertBefore(a, bw.nextSibling);
    } catch (e) {}
  }

  // On a phone the full week of opening hours sits above the prices
  // and takes a third of a screen (benchmark, 23 Nov 2026). It becomes
  // one line, "Open Mon to Fri, 8:30 AM - 6:00 PM", and the week folds
  // out on a tap. The line is built only from the hours on the page and
  // never says "open now": the visitor may be in another time zone.
  function hoursLine(rows) {
    var D = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    var say = function (v) { return /24\s*hours/i.test(v) ? '24 hours' : v; };
    var open = [], vals = [];
    // Some pages carry "Temporarily Closed" or "Permanently Closed" as
    // their hours: never "Open every day, Temporarily Closed" (Quinn, 21
    // Dec 2026).
    var shut = rows.filter(function (r) { return /^(temporarily|permanently)\s+closed$/i.test(r); });
    if (shut.length === rows.length) return /^permanently/i.test(shut[0]) ? 'Permanently closed' : 'Temporarily closed';
    rows.forEach(function (r, k) {
      if (/^((temporarily|permanently)\s+)?closed$/i.test(r)) return;
      open.push(k);
      if (vals.indexOf(r) < 0) vals.push(r);
    });
    if (!open.length) return '';
    var first = open[0], last = open[open.length - 1];
    var run = last - first + 1 === open.length;
    // Which days: every day, one unbroken run, or a count.
    var days = open.length === 7 ? 'every day'
      : run ? (last > first ? D[first] + ' to ' + D[last] : D[first])
      : open.length + ' days a week';
    // One set of hours is said; several are left to the full week.
    return 'Open ' + days + ', ' + (vals.length === 1 ? say(vals[0]) : 'hours vary');
  }
  function foldHours() {
    try {
      var grid = document.querySelector('.left-column .div-block-77 .wifi-openinghours-quickstack');
      if (!grid || document.querySelector('.nwp-hrs')) return;
      var cells = grid.querySelectorAll('.w-layout-cell');
      // Seven rows of day and hours; the page's grid carries two spare
      // cells after Sunday.
      if (cells.length < 14) return;
      var names = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
      var rows = [];
      for (var i = 0; i < 7; i++) {
        var day = (cells[i * 2].textContent || '').trim().toLowerCase();
        var val = (cells[i * 2 + 1].textContent || '').replace(/\s+/g, ' ').trim();
        if (day !== names[i] || !val) return;
        rows.push(val);
      }
      var line = hoursLine(rows);
      if (!line) return;
      if (!grid.id) grid.id = 'nwp-week';
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'nwp-hrs';
      b.setAttribute('aria-expanded', 'false');
      b.setAttribute('aria-controls', grid.id);
      b.innerHTML = '<b>' + esc(line) + '</b><span>See all hours</span>';
      grid.classList.add('nwp-week', 'nwp-shut');
      b.addEventListener('click', function () {
        var open = grid.classList.toggle('nwp-shut') === false;
        b.setAttribute('aria-expanded', open ? 'true' : 'false');
        b.lastChild.textContent = open ? 'Hide hours' : 'See all hours';
        if (open) track('hours_opened', { slug: SLUG });
      });
      grid.parentElement.insertBefore(b, grid);
    } catch (e) {}
  }

  // On a phone the top "Send a request" button scrolls away (benchmark,
  // 23 Nov 2026: the best pages keep the action in view). A bar at the
  // bottom of the screen takes its place for the rest of the page.
  // Nomadwise red, always. It leaves room for the chat bubble.
  function requestBar() {
    try {
      if (!data || !data.groups.length || document.querySelector('.nwp-bar')) return;
      if (!window.IntersectionObserver) return;
      var top = document.querySelector('.left-column .buttons-wrapper .research-button');
      if (!top) return;
      var g = data.groups[0];
      var from = g.price && g.price !== 'Ask'
        ? 'from ' + g.price + g.per.replace('/month', '/mo').replace('/hour', '/hr') : '';
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'nwp-bar';
      b.innerHTML = '<b>Send a request</b>' + (from ? '<span>' + esc(from) + '</span>' : '');
      document.body.appendChild(b);
      // Shown whenever the top button is off screen (Jonathan, 23 Nov
      // 2026: it only appeared near the footer, because on most pages the
      // price list comes on screen as the top button leaves).
      new IntersectionObserver(function (es) {
        if (V2.go) return;
        b.classList.toggle('on', !es[es.length - 1].isIntersecting);
      }).observe(top);
      b.addEventListener('click', function () {
        track('request_bar_tap', { slug: SLUG });
        if (V2.go) { V2.go('bar'); return; }
        (top.querySelector('#research-button-wrapper') || top).click();
      });
    } catch (e) {}
  }

  // The heading keeps its words (it carries the city and area for
  // search) and is a little smaller on phones, so it takes two lines
  // where it took three (Jonathan, 24 Nov 2026: "make it slightly
  // smaller on mobile"). Size only: see h1.nwp-h1.
  function smallHeading() {
    try {
      var h = document.querySelector('h1');
      if (!h) return;
      h.classList.add('nwp-h1');
      var box = h.closest('.div-block-136');
      if (box && box.querySelector('.div-block-header-3')) box.classList.add('nwp-top');
    } catch (e) {}
    trimCrumb(0);
  }
  // On a phone the breadcrumb ends at the area ("< Old City"): the
  // space's own name is the heading right under it. Only the plain
  // name is hidden, never the button that switches between places.
  // The breadcrumb is drawn by its own script, so this looks a few
  // times.
  function trimCrumb(n) {
    try {
      var cur = document.querySelector('.nwbc span.nwbc-c');
      var li = cur && cur.closest('li');
      if (li) { li.classList.add('nwp-bc-cur'); return; }
    } catch (e) { return; }
    if (n < 10) setTimeout(function () { trimCrumb(n + 1); }, 400);
  }

  // The street address in words under the name, with "Get directions"
  // (benchmark, 23 Nov 2026). The address is the short one from the
  // space's Google listing, as it is; directions open at its own pin.
  function addressLine(raw) {
    try {
      var addr = String(raw.address || '').replace(/\s+/g, ' ').trim();
      if (document.querySelector('.nwp-addr')) return;
      // A short, clean address is shown whole. A long one, or a map
      // code such as "9533+M38", is left out and only the link shows:
      // never cut, never an ellipsis (Jonathan, 24 Nov 2026: the long
      // one was "too long", and "I don't really like the ...").
      if (addr.length > 34 || /^[A-Z0-9]{4}\+[A-Z0-9]{2,}/i.test(addr)) addr = '';
      var lat = Number(raw.lat), lng = Number(raw.lng);
      var href = raw.lat != null && raw.lng != null && isFinite(lat) && isFinite(lng)
        ? 'https://www.google.com/maps/dir/?api=1&destination=' + lat + ',' + lng +
          (raw.place ? '&destination_place_id=' + encodeURIComponent(raw.place) : '')
        : '';
      var w = document.querySelectorAll('.google-rating-wrapper');
      for (var i = 0; i < w.length; i++) {
        var row = w[i].closest('.div-block-header-3') || w[i].parentElement;
        if (!row || !row.parentElement) continue;
        var el = document.createElement('div');
        el.className = 'nwp-addr';
        if (!addr && !href) return;
        el.innerHTML = (addr ? '<span>' + esc(addr) + '</span>' : '') + (href ? '<a href="' + esc(href) + '" target="_blank" rel="noopener">Get directions</a>' : '');
        var a = el.querySelector('a');
        if (a) a.addEventListener('click', function () { track('directions_tap', { slug: SLUG }); });
        row.parentElement.insertBefore(el, row);
      }
    } catch (e) {}
  }

  // ------------------------------------------- new page, step 1 (preview)
  // The listing page redesign Jonathan chose on 26 Nov 2026 (design
  // canvas "Coworking listing page: three directions", Combined). Built
  // behind a preview switch so the 8 Dec read of batches 1 to 3 stays
  // clean: nomadwise.io/...?preview=1 turns it on for that browser,
  // ?preview=0 turns it off. Visitors see today's page.
  // Step 1: two fact lines under the name, "How a request works", other
  // spaces nearby, and one small claim line.
  // LIVE FOR EVERYONE from 26 Nov 2026 (Jonathan: "im looking to move
  // this design to live"). The switch stays as a way back: ...?preview=0
  // shows the old page in that browser, ?preview=1 returns to the new one.
  // To take the new page off for all visitors, set PREVIEW to false here.
  var PREVIEW = true;
  try {
    var pq = new URLSearchParams(location.search).get('preview');
    if (pq === '1') localStorage.setItem('nw_preview', '1');
    if (pq === '0') localStorage.setItem('nw_preview', '0');
    PREVIEW = localStorage.getItem('nw_preview') !== '0';
  } catch (e) {}

  // "Compare" (Jonathan, 14 Dec 2026: "yes, go for it").
  //  - Coworking page: one line under the facts, "Compare with N more
  //    coworking spaces in <area>", leading to the area's own page. The
  //    space's page stays its own; comparing happens on the area page.
  //  - Cafe page: "Coworking spaces near <cafe>" after What's here.
  //    Cafes take no requests, so this is where their visitors go on.
  //  - Every row of other spaces: Nomadwise Premium first, marked
  //    Featured, and each card shows its Wi-Fi speed.
  // A Premium page still shows no other space and no compare line.
  // LIVE FOR EVERYONE from 14 Dec 2026 (Jonathan: "yes switch on for all
  // visitors"). The switch stays as a way back: ...?compare=0 shows the
  // page without these in that browser, ?compare=1 returns them. To take
  // them off for all visitors, set CMP to false here.
  var CMP = true;
  try {
    var cq = new URLSearchParams(location.search).get('compare');
    if (cq === '1') localStorage.setItem('nw_compare', '1');
    if (cq === '0') localStorage.setItem('nw_compare', '0');
    CMP = localStorage.getItem('nw_compare') !== '0';
  } catch (e) {}

  // No flash of the old layout (Jonathan, 26 Nov 2026: "for a split
  // second it shows the old template widths, and then moves to the new
  // one"). The page's own layout arrives first and the new one is built
  // a moment later, once the space's prices have come back. So the
  // listing is held unseen from the moment this script runs and fades in
  // when the new layout is ready. It shows anyway after 2.5 seconds, or
  // at once if anything fails, so the page can never stay blank.
  // A small script in the head of the Webflow listing template adds the
  // same nwv2-pre class before first paint; preShow() below clears both.
  var PRE = null;
  function headStart() {
    return document.readyState === 'loading' && window.innerWidth < 768 && document.documentElement.classList.contains('nwv2-p0');
  }
  function preShow() {
    if (PRE === null) return;
    clearTimeout(PRE);
    PRE = null;
    try { document.documentElement.classList.remove('nwv2-pre'); } catch (e) {}
  }
  // With the old page chosen (?preview=0), anything the head script set
  // on this load is taken straight off again.
  if (!PREVIEW) { try { document.documentElement.classList.remove('nwv2-pre', 'nwv2-w'); } catch (e) {} }
  if (PREVIEW && SLUG && !AREA && !FRAMED) {
    try {
      var pst = document.createElement('style');
      pst.textContent = '.card_template_padding{transition:opacity .15s ease}html.nwv2-pre .card_template_padding{opacity:0;transition:none}' +
        // Phones: the photos are the first thing on the page and need nothing
        // from the price list, so they show at once and the rest fades in under
        // them (Jonathan, 27 Dec 2026: "1 go"; see early() below).
        '.card_template_padding>*{transition:opacity .15s ease}html.nwv2-pre.nwv2-early .card_template_padding{opacity:1}html.nwv2-pre.nwv2-early .card_template_padding>:not(.image-div-mobile){opacity:0;visibility:hidden;transition:none}';
      document.documentElement.classList.add('nwv2-w');
      (document.head || document.documentElement).appendChild(pst);
      document.documentElement.classList.add('nwv2-pre');
      // Loaded from the head, this file runs long before the page has
      // arrived; the 2.5 seconds then count from start() instead, since
      // the head script already shows the photos (webflow/listingpre).
      PRE = setTimeout(preShow, headStart() ? 6500 : 2500);
    } catch (e) {}
  }

  function v2Styles() {
    if (document.getElementById('nwv2-css')) return;
    var st = document.createElement('style');
    st.id = 'nwv2-css';
    st.textContent = [
      // The old fact rows and the two claim boxes give way to the new ones.
      '.nwv2 .div-block-156,.nwv2 .nwp-addr,.nwv2 .div-block-header-3{display:none !important}',
      '.nwv2 .claim-banner,.nwv2 .claim-line-sidebar{display:none !important}',
      // The chat bubble waits 30 seconds: someone still on the page by
      // then may have a question (Jonathan, 26 Nov 2026).
      'body.nwv2:not(.nwv2-chat) #nw-chat{display:none !important}',
      // The lines must never widen the page: they take the width they
      // are given and no more (found on Masco, 26 Nov 2026: a long
      // address stretched the whole card on a phone).
      '.nwv2-facts{display:flex;flex-direction:column;gap:6px;margin:8px 0 12px;font-family:Roboto,sans-serif;font-size:14.5px;line-height:1.5;color:#444B53;flex:0 0 100%;width:100%;max-width:100%;contain:inline-size}',
      '.nwv2-ln{white-space:nowrap;overflow:hidden;width:0;min-width:100%}',
      '.nwv2-ln.wrap{white-space:normal}',
      // Each fact starts with a small icon (star, pin, clock) so the eye
      // finds the rating, the address and the hours at once, and the two
      // facts on the first line stand apart (Leonie, 26 Nov 2026: plain
      // text, "missing some sort of icon", "too much unrelated info in the
      // same style"). Links: dark, a little heavier, no underline, no arrow,
      // red on hover (Jonathan and Leonie, 26 Nov 2026: no teal, no
      // underline, no arrow).
      '.nwv2-ln a{color:#2C2C2C;font-weight:500;text-decoration:none;white-space:nowrap}',
      '.nwv2-ln a:hover{color:#FF444F}',
      '.nwv2-ln svg{width:16px;height:16px;vertical-align:-3px;margin-right:6px;color:#FF444F}',
      '.nwv2-ln svg.nwv2-star{color:#F5A623}',
      '.nwv2-ln b{font-weight:700;color:#2C2C2C}',
      '.nwv2-ln .gap{display:inline-block;width:20px}',
      '.nwv2-ln .dot{margin:0 6px}',
      '.nwv2-ln.wrap a[data-nwv2="hours"]{display:block;margin-left:22px}',
      '.nwv2-ln.wrap .dot:has(+ a[data-nwv2="hours"]){display:none}',
      // The Ubigi banner is off listing pages for now, until Ubigi send a
      // shorter one (Jonathan, 26 Nov 2026). It stays on country, region
      // and location pages. To put it back, delete the next line.
      // Preview of Ubigi's new wide banner (17 Dec 2026): ...?ubigi=1 shows
      // it again, under SafetyWing, at the full width of the column.
      'body.nwv2:not(.nw-ubigi) .listings-5th-col .w-dyn-item:has(a[href*="ubigi"]){display:none !important}',
      // Ubigi sits below the insurance banner (the Ubigi contract).
      'body.nw-ubigi .listings-5th-col .w-dyn-list>.w-dyn-items{display:flex;flex-direction:column}',
      'body.nw-ubigi .listings-5th-col .w-dyn-item.nwv2-ubwide{max-width:none !important;width:100%;order:9}',
      'body.nw-ubigi .nwv2-ubwide .monis-rent-banner-desktop,body.nw-ubigi .nwv2-ubwide a{display:block;width:100%;max-width:none;height:auto}',
      'body.nw-ubigi .nwv2-ubwide img{display:block;width:100%;height:auto;aspect-ratio:740/420;object-fit:cover;border-radius:8px}',
      // The "Where to stay" banner is off the new page for now (Jonathan,
      // 26 Nov 2026). Ubigi and SafetyWing stay.
      'body.nwv2 .listings-5th-col .w-dyn-item:has(img[src*="stay-nearby-banner"]),body.nwv2 .listings-5th-col .w-dyn-item:has(img[alt^="Where to stay"]){display:none !important}',
      '.nwv2-sec{margin:32px 0;font-family:Roboto,sans-serif;color:#2C2C2C;contain:inline-size}',
      '.nwv2-sec h2{margin:0 0 14px;font-size:20px;line-height:1.3;font-weight:700}',
      '.nwv2-steps{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:16px;margin:0;padding:0;list-style:none}',
      '.nwv2-steps li{display:flex;gap:10px;align-items:flex-start;font-size:15px;line-height:1.45;margin:0}',
      '.nwv2-steps b{flex:0 0 28px;height:28px;border-radius:8px;background:#FFF1F2;display:flex;align-items:center;justify-content:center;font-weight:700;font-size:14px}',
      '.nwv2-near{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px}',
      '@media (min-width:768px) and (max-width:1199px){.nwv2-near{grid-template-columns:repeat(2,minmax(0,1fr))}}',
      // A photo with a proper 4:3 shape and the words under it, no box
      // round the card (Jonathan, 26 Nov 2026: the boxed cards with a
      // shallow photo "look too wide somehow").
      '.nwv2-card{display:block;color:#2C2C2C;text-decoration:none}',
      '.nwv2-pic{position:relative}',
      '.nwv2-ft{position:absolute;left:8px;top:8px;background:#fff;color:#2C2C2C;border-radius:8px;padding:3px 8px;font:700 11.5px/1.4 Roboto,sans-serif;font-style:normal}',
      '.nwv2-pn{position:absolute;top:50%;transform:translateY(-50%);width:30px;height:30px;border-radius:8px;background:rgba(255,255,255,.94);color:#2C2C2C;display:flex;align-items:center;justify-content:center;cursor:pointer;box-shadow:0 1px 4px rgba(20,32,50,.25);opacity:0;transition:opacity .15s}',
      '.nwv2-pn-l{left:8px}', '.nwv2-pn-r{right:8px}',
      '.nwv2-pn svg{width:16px;height:16px;display:block}', '.nwv2-pn-l svg{transform:rotate(180deg)}',
      '.nwv2-card:hover .nwv2-pn,.nwv2-pn:focus-visible{opacity:1}',
      '.nwv2-pn:hover{background:#fff;color:#FF444F}',
      '@media (hover:none){.nwv2-pn{opacity:1}}',
      '.nwv2-gtk{display:none}',
      '@media (max-width:767px){' +
        '.nwv2-gtk{display:block;margin:24px 0 8px}' +
        '.nwv2-gtk[hidden]{display:none}' +
        '.nwv2-gk{border:1px solid #E3E5E8;border-radius:8px;padding:2px 14px}' +
        '.nwv2-gr{display:flex;align-items:center;gap:12px;padding:11px 0;font-family:Roboto,sans-serif}' +
        '.nwv2-gr[hidden]{display:none}' +
        '.nwv2-gr:not([hidden])~.nwv2-gr{border-top:1px solid #E3E5E8}' +
        '.nwv2-gr i{flex:0 0 34px;width:34px;height:34px;border-radius:8px;background:#FFF1F2;color:#FF444F;display:flex;align-items:center;justify-content:center;font-style:normal}' +
        '.nwv2-gr i svg{width:18px;height:18px}' +
        '.nwv2-gr span{flex:1;min-width:0;color:#5E6670;font-size:15px;line-height:1.35}' +
        '.nwv2-gr span small{display:block;font-size:12.5px;color:#7A828C}' +
        '.nwv2-gr b{font-size:15.5px;font-weight:700;color:#2C2C2C;white-space:nowrap}' +
        '.nwv2-gr b.no{font-weight:400;color:#5E6670;font-size:14.5px}' +
        '.nwv2-gb{flex:none;border:1px solid #D1D5DB;border-radius:8px;background:#fff;color:#2C2C2C;font:500 13.5px/1 Roboto,sans-serif;padding:8px 11px;cursor:pointer;white-space:nowrap}' +
        '.nwv2-gb:hover{color:#FF444F;border-color:#FF444F}' +
        '.nwv2-gtk-on .left-column .nwv2-wifi,.nwv2-gtk-on .left-column .div-block-80>.modal-prices-div{display:none!important}' +
        '.nwv2-gtk-box .left-column .div-block-80>.modal-link-circles-container{display:none!important}' +
      '}',
      '.nwv2-cmp{display:inline-flex;align-items:center;gap:8px;align-self:flex-start;margin-top:2px;color:#2C2C2C;font-weight:500;text-decoration:none;font-size:14.5px;line-height:1.5}',
      '.nwv2-cmp:hover{color:#FF444F}',
      '.nwv2-cmp i{font-style:normal;background:#FFF1F2;color:#FF444F;border-radius:8px;padding:1px 7px;font-size:12.5px;font-weight:700}',
      '@media (min-width:768px){.nwv2-cowork .nwv2-near{grid-template-columns:repeat(3,minmax(0,1fr))}}',
      '.nwv2-stay i{align-self:flex-start;display:inline-flex;align-items:center;justify-content:center;box-sizing:border-box;min-width:21px;height:21px;padding:0 4px;flex:none}.nwv2-stay svg{width:13px;height:13px;display:block}.nwv2-stay em{font-style:normal}',
      '.nwv2-stays{scroll-margin-top:140px;outline:0}.nwv2-stays>p{margin:-8px 0 14px;font-size:15px;line-height:1.45;color:#5E6670}',
      'a.nwv2-stay-all{display:inline-block;margin-top:14px;font-size:15px;font-weight:500;color:#2C2C2C;text-decoration:none}a.nwv2-stay-all:hover{color:#FF444F}',
      '@media (max-width:991px){.nwv2-stay em{display:none}.nwv2-stays{scroll-margin-top:88px}}',
      // One home near: a card with its words beside the photo.
      '.nwv2-stays.one .nwv2-near{display:block;margin-right:0;padding-right:0;overflow:visible}.nwv2-stays.one .nwv2-card{display:grid;grid-template-columns:220px minmax(0,1fr);gap:16px;align-items:center;max-width:620px;border:1px solid #E3E5E8;border-radius:8px;padding:12px}.nwv2-stays.one .nwv2-tx{padding:0}',
      '@media (max-width:767px){.nwv2-stays.one .nwv2-card{grid-template-columns:116px minmax(0,1fr);gap:12px;padding:10px}.nwv2-stays.one .nwv2-pic{aspect-ratio:1/1}}',
      '.nwv2-pic{aspect-ratio:4/3;border-radius:8px;background:#E9ECEF center/cover no-repeat}',
      '.nwv2-card:hover .nwv2-pic{opacity:.92}',
      '.nwv2-card:hover b{text-decoration:underline}',
      '.nwv2-tx{padding:10px 0 0;font-size:14px;line-height:1.4}',
      '.nwv2-tx b{display:block;font-weight:700}',
      '.nwv2-tx span{display:block;color:#5E6670}',
      '.nwv2-tx b{margin-bottom:4px}',
      '.nwv2-rate i{font-style:normal;color:#2C2C2C}',
      '.nwv2-tx .nwv2-cp{margin-top:6px;color:#2C2C2C;font-weight:500}',
      '.nwv2-claim{margin:8px 0 24px;font-family:Roboto,sans-serif;font-size:13px;color:#5E6670}',
      '.nwv2-claim a{color:#5E6670;text-decoration:underline}',
      // Step 2: the "What do you need?" box. With it on the page the old
      // top button and the "See prices" link step aside.
      '.nwv2-haspick .left-column .div-block-80>.buttons-wrapper>.research-button,.nwv2-haspick .left-column .div-block-80>.buttons-wrapper>.div-block-829,.nwv2-haspick .nwp-jump{display:none !important}',
      // The same business's other page: rooms on a coworking page, desks
      // on a coliving one (24 Dec 2026, migration 440).
      '.nwv2-twin{display:flex;gap:12px;align-items:flex-start;margin:0 0 24px;padding:16px 18px;border:1px solid #E3E5E8;border-radius:8px;background:#fff;font:400 14px/1.45 Roboto,sans-serif;color:#5B6470}',
      '.nwv2-twin svg{flex:none;width:20px;height:20px;margin-top:1px;color:#FF444F}',
      '.nwv2-twin b{display:block;font-size:16px;font-weight:700;color:#2C2C2C}',
      '.nwv2-twin a{display:inline-block;margin-top:6px;font-weight:500;color:#2C2C2C;text-decoration:none}.nwv2-twin a:hover{color:#FF444F}',
      '.nwv2-wide .nwv2-stick .nwv2-twin{margin:14px 0 0}',
      '.nwv2-pick{margin:4px 0 24px;padding:18px;border:1px solid rgba(0,0,0,.1);border-radius:8px;background:#fff;font-family:Roboto,sans-serif;color:#2C2C2C;display:flex;flex-direction:column;gap:14px;max-width:560px;contain:inline-size;scroll-margin-top:84px}',
      '.nwv2-pick *{box-sizing:border-box}',
      '@keyframes nwv2flash{0%,100%{box-shadow:0 0 0 0 rgba(255,68,79,0)}25%,60%{box-shadow:0 0 0 3px rgba(255,68,79,.55)}}',
      '.nwv2-pick.nwv2-flash{animation:nwv2flash 1.6s ease 1}',
      '.nwv2-pick .nwv2-hint0{margin:0;font-size:14px;color:#5B6470}',
      '.nwv2-pick .nwv2-err{margin:0;font-size:14px;color:#D92D3A}',
      '.nwv2-pick .nwv2-needs.nwv2-bad button{border-color:#D92D3A}',
      '.nwv2-pick .nwv2-res.nwv2-bad .nwv2-rad{box-shadow:0 0 0 2px #D92D3A}',
      '.nwv2-pick h2{margin:0;font-size:18px;line-height:1.3;font-weight:700}',
      '.nwv2-needs{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px}',
      '.nwv2-needs button{min-height:48px;margin:0;padding:8px 10px;border:1px solid #C9CED4;border-radius:8px;background:#fff;font:500 14px/1.25 Roboto,sans-serif;color:#2C2C2C;cursor:pointer}',
      '.nwv2-needs button[aria-pressed="true"]{border:2px solid #FF444F;background:#FFF1F2;padding:7px 9px}',
      '.nwv2-needs button:only-child{grid-column:1/-1}',
      '.nwv2-needs button:last-child:nth-child(3){grid-column:1/-1}',
      '.nwv2-ppl{display:flex;align-items:center;justify-content:space-between;gap:12px;font-size:15px}',
      '.nwv2-ppl>div{display:flex;align-items:center;gap:12px}',
      '.nwv2-ppl button{width:44px;height:44px;margin:0;padding:0;border:1px solid #C9CED4;border-radius:8px;background:#fff;font:400 20px/1 Roboto,sans-serif;color:#2C2C2C;cursor:pointer}',
      '.nwv2-ppl button[disabled]{opacity:.4;cursor:default}',
      '.nwv2-ppl b{min-width:24px;text-align:center;font-weight:700}',
      '.nwv2-res{display:flex;flex-direction:column;gap:0;padding-top:14px;border-top:1px solid rgba(0,0,0,.08)}',
      '.nwv2-it{padding:12px 0;border-top:1px solid rgba(0,0,0,.08)}',
      '.nwv2-res>.nwv2-it:first-child{border-top:0;padding-top:0}',
      '.nwv2-it-top{display:flex;flex-wrap:wrap;align-items:baseline;justify-content:space-between;gap:2px 12px}',
      '.nwv2-it-top>b{font:700 15px/1.35 Roboto,sans-serif;color:#2C2C2C;min-width:0}',
      '.nwv2-note{display:block;margin-top:3px;font:400 13.5px/1.45 Roboto,sans-serif;color:#5E6670}',
      '.nwv2-pr{font:400 13.5px/1.35 Roboto,sans-serif;color:#5E6670;white-space:nowrap}',
      '.nwv2-pr b{font-size:15px;font-weight:700;color:#2C2C2C}',
      '.nwv2-all{padding-top:4px;font-size:14px;font-weight:500;color:#2C2C2C;text-decoration:none}',
      '.nwv2-all:hover{color:#FF444F}',
      // The request form on a computer: wider and shorter, two fields to a
      // row, the button beside the small print, so it fits a laptop screen
      // without scrolling (Jonathan, 26 Nov 2026: it was cut off on
      // Leonie's laptop). Phones keep the full-screen form.
      '@media (min-width:768px){' +
      'body.nwv2 .nwp-dlg{max-width:740px}' +
      'body.nwv2 .nwp-hd{padding:14px 14px 14px 20px}' +
      'body.nwv2 .nwp-bd{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px 16px;align-items:start;padding:16px 20px}' +
      'body.nwv2 .nwp-bd>.nwp-ok,body.nwv2 .nwp-bd>.nwp-ck,body.nwv2 .nwp-bd>.nwp-fl:has(textarea){grid-column:1/-1}' +
      'body.nwv2 .nwp-bd .nwp-seg:not(.nwp-seg-people){display:flex;flex-wrap:nowrap}' +
      'body.nwv2 .nwp-bd .nwp-seg:not(.nwp-seg-people) .nwp-sg{flex:1 1 auto;padding:0 6px;white-space:nowrap}' +
      'body.nwv2 .nwp-ft{display:grid;grid-template-columns:minmax(0,1fr) auto;align-items:center;gap:8px 20px;padding:12px 20px 14px}' +
      'body.nwv2 .nwp-ft>.nwp-err{grid-column:1/-1;grid-row:1}' +
      'body.nwv2 .nwp-ft>.nwp-send{grid-column:2;grid-row:2;width:auto;min-width:230px;padding:0 24px}' +
      'body.nwv2 .nwp-ft>.nwp-trust{grid-column:1;grid-row:2}' +
      '}',
      // Options a visitor can pick: the request then names that one.
      '.nwv2-pick button.nwv2-opt{display:grid;grid-template-columns:16px minmax(0,1fr);column-gap:10px;align-items:start;width:100%;margin:0;padding:12px 0;border:0;border-top:1px solid rgba(0,0,0,.08);border-radius:0;background:none;text-align:left;font:inherit;color:inherit;cursor:pointer}',
      '.nwv2-pick .nwv2-res>button.nwv2-opt:first-child{border-top:0;padding-top:0}',
      '.nwv2-opt>span:last-child{display:block;min-width:0}',
      '.nwv2-opt .nwv2-it-top{display:flex}',
      '.nwv2-rad{box-sizing:border-box;width:16px;height:16px;margin-top:2px;border:1.5px solid #9AA1A9;border-radius:8px;background:#fff}',
      '.nwv2-opt:hover .nwv2-rad{border-color:#2C2C2C}',
      '.nwv2-opt[aria-pressed="true"] .nwv2-rad{border-color:#FF444F;background:#FF444F;box-shadow:inset 0 0 0 3px #fff}',
      '.nwv2-tot{margin:4px 0 0;padding:10px 12px;border-radius:8px;background:#F6F7F8;font-size:14px;line-height:1.45}',
      '.nwv2-none{margin:0;font-size:14px;line-height:1.45;color:#5E6670}',
      '.nwv2-alt{display:flex;justify-content:space-between;gap:12px;font-size:14.5px;color:#2C2C2C;text-decoration:none}',
      '.nwv2-alt span{text-decoration:underline;color:#05434F;font-weight:700}',
      '.nwv2-alt b{font-weight:400;white-space:nowrap}',
      '.nwv2-go{min-height:48px;margin:0;padding:10px 16px;border:0;border-radius:8px;background:#FF444F;color:#fff;font:500 16px/1.2 Roboto,sans-serif;cursor:pointer}',
      '.nwv2-go:hover{background:#E63B45}',
      '.nwv2-row{display:flex;align-items:center;gap:12px}',
      '.nwv2-row>.nwv2-body{flex:1;min-width:0}',
      '.nwv2-row .nwv2-it-top{display:block}',
      '.nwv2-row .nwv2-it-top>b,.nwv2-row .nwv2-pr{display:block}',
      '.nwv2-pick .nwv2-res>.nwv2-row:first-child{border-top:0;padding-top:4px}',
      '.nwv2-rq{flex:none;min-height:44px;margin:0;padding:8px 16px;border:0;border-radius:8px;background:#FF444F;color:#fff;font:500 15px/1.2 Roboto,sans-serif;cursor:pointer}',
      '.nwv2-rq:hover{background:#E63B45}',
      '.nwv2-rq:focus-visible{outline:2px solid #142032;outline-offset:2px}',
      '.nwv2-pick button:focus-visible,.nwv2-pick a:focus-visible{outline:2px solid #2C2C2C;outline-offset:2px}',
      '.nwv2-sure{display:flex;flex-direction:column;gap:5px;margin:0;padding:0;list-style:none;font-size:13px;line-height:1.4;color:#5E6670;text-align:left}',
      '.nwv2-sure li{display:flex;align-items:flex-start;gap:8px;margin:0;padding:0}',
      '.nwv2-sure svg{flex:0 0 14px;width:14px;height:14px;margin-top:2px}',
      '@media (max-width:767px){' +
        '.nwv2-steps{grid-template-columns:1fr;gap:12px}' +
        // The hours are in the fact line; the week below stays out of
        // the way until "See all hours" is tapped.
        '.nwv2 .map-div-mobile{background:#E9ECEF;border-radius:8px;overflow:hidden}' +
        // No request bar stuck to the bottom of a phone for now (Jonathan,
        // 26 Nov 2026): the box and the price list carry the buttons.
        'body.nwv2 .nwp-bar{display:none !important}' +
        'body:not(.nwv2-hrs-seen) .nwv2 .div-block-77:has(.nwp-week.nwp-shut){display:none}' +
        '.nwv2-sec{margin:26px 0}.nwv2-sec h2{font-size:17px}' +
        '.nwv2-near{display:flex;overflow-x:auto;gap:10px;margin-right:-20px;padding-right:20px;scroll-snap-type:x mandatory;scrollbar-width:none}' +
        '.nwv2-near::-webkit-scrollbar{display:none}' +
        // One and a half cards across, so the next one shows there is
        // more to swipe to.
        '.nwv2-card{flex:0 0 64%;scroll-snap-align:start}' +
        '.nwv2-tx{font-size:14.5px;line-height:1.45}' +
        '.nwv2-tx b{font-size:16px}' +
      '}',
      // The price list on a computer as an aligned list (design A,
      // Jonathan, 26 Nov 2026: the old one "seems a bit difficult to
      // read"): a thin heading per kind of space, the name with its
      // description on a line of its own, prices in one column with only
      // the amount bold.
      // These rules reach only the list form (it has .nwp-grp), never
      // the tabbed form shown in a narrow column.
      '.nwv2 .nwp-box:has(.nwp-grp){border:0;border-radius:0;overflow:visible;background:none}',
      // Each kind of space sits in its own thin box with its heading inside
      // at the top (Leonie, 26 Nov 2026: the black line under a heading
      // read as the bottom edge of the group above). Headings are black,
      // the item names bold grey, descriptions a lighter grey.
      '.nwv2 .nwp-grp{border:1px solid #E3E5E8;border-radius:8px;padding:16px 18px 4px}',
      '.nwv2 .nwp-grp + .nwp-grp{border-top:1px solid #E3E5E8;margin-top:16px}',
      '.nwv2 .nwp-grp .nwp-gh{background:none;padding:0 0 4px;border-bottom:0;align-items:baseline;gap:12px}',
      '.nwv2 .nwp-grp .nwp-gimg,.nwv2 .nwp-grp .nwp-gh .nwp-from{display:none}',
      '.nwv2 .nwp-grp .nwp-gt{display:flex;align-items:baseline;justify-content:space-between;gap:12px}',
      '.nwv2 .nwp-grp .nwp-gt b{font-size:14px;letter-spacing:.06em;text-transform:uppercase;color:#2C2C2C}',
      '.nwv2 .nwp-grp .nwp-gt span{margin:0;font-size:13px}',
      '.nwv2 .nwp-grp .nwp-rows{padding:0}',
      '.nwv2 .nwp-grp .nwp-r{display:grid;grid-template-columns:minmax(0,1fr) auto 96px;gap:16px;align-items:center;padding:14px 0;border-bottom:1px solid #ECEEF0}',
      '.nwv2 .nwp-grp .nwp-r:last-child{border-bottom:0}',
      '.nwv2 .nwp-grp .nwp-rn b{display:block;font-size:16px;line-height:1.35;color:#5E6670}',
      '.nwv2 .nwp-grp .nwp-rn span{display:block;margin-top:2px;font-size:14px;line-height:1.45;color:#7A828C}',
      '.nwv2 .nwp-grp .nwp-dot{display:none}',
      '.nwv2 .nwp-grp .nwp-rp{font-weight:400;font-size:14px;color:#2C2C2C;text-align:right}',
      '.nwv2 .nwp-grp .nwp-rp .nwp-pre,.nwv2 .nwp-grp .nwp-rp .nwp-unit{font-size:13px;color:#5E6670}',
      '.nwv2 .nwp-grp .nwp-rp .nwp-amt{font-weight:700;font-size:17px}',
      '.nwv2 .nwp-grp .nwp-enq{justify-self:end;min-height:40px;font-weight:500;font-size:14px}',
      // Step 3: photos, "What's here", and the two columns on a computer.
      '.nwv2-h{margin:28px 0 14px;font:700 20px/1.3 Roboto,sans-serif;color:#2C2C2C}',
      // What's here
      '.nwv2-amen{display:grid !important;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px 20px;margin:0 0 8px !important;height:auto !important;contain:inline-size}',
      '.nwv2-amen .modal-filtertag-tag{border:0;background:none;box-shadow:none;padding:0;margin:0;gap:12px;height:auto;min-width:0;align-items:center}',
      '.nwv2-amen .modal-filtertag-tag .modal-filtertag-tagtext{font:400 15px/1.35 Roboto,sans-serif !important;color:#2C2C2C;white-space:normal}',
      '.nwv2-amen .modal-filtertag-tag .nw-amen-ico{width:22px !important;height:22px !important;flex:0 0 22px;color:#2C2C2C !important;stroke-width:1.6}',
      '.nwv2-amen:not(.all) .nwv2-x{display:none !important}',
      '.nwv2-amen-row{display:flex;flex-wrap:wrap;align-items:center;gap:12px 24px;margin:16px 0 0}',
      '.nwv2-amen-row:empty{display:none}',
      '.nwv2-amen-row .nwv2-btn2{margin:0}',
      '.nwv2-amen-row .modal-filtertag-tag-empty{border:0;background:none;box-shadow:none;padding:0;margin:0;height:auto;font-size:14px;color:#5E6670}',
      '.nwv2-amen-row:not(.all) .modal-filtertag-tag-empty{display:none}',
      '@media (min-width:768px){.nwv2-amen-row.m .modal-filtertag-tag-empty{display:inline-flex}}',
      '.nwv2-btn2{display:inline-flex;align-items:center;justify-content:center;min-height:44px;margin:8px 0 0;padding:8px 18px;border:1px solid #2C2C2C;border-radius:8px;background:#fff;font:500 15px/1.2 Roboto,sans-serif;color:#2C2C2C;cursor:pointer}',
      '.nwv2-btn2:hover{background:#F6F7F8}',
      '@media (min-width:768px){.nwv2-amen-btn.nwv2-m{display:none}}',
      '.nwv2-btn2:focus-visible,.nwv2-view button:focus-visible{outline:2px solid #2C2C2C;outline-offset:2px}',
      // Photos
      '.nwv2-all-ph{position:absolute;right:12px;bottom:12px;z-index:3;min-height:40px;margin:0;padding:6px 14px;border:1px solid #2C2C2C;border-radius:8px;background:#fff;font:500 14px/1.2 Roboto,sans-serif;color:#2C2C2C;cursor:pointer}',
      '.nwv2-ph{display:none}',
      // Computer, fewer than five photos. Webflow shows its five-photo
      // grid only when the fifth photo is set, and otherwise a narrow
      // slider with an empty space beside it. A grid like the five-photo
      // one is drawn in its place: one large photo and two beside it,
      // two side by side, or one across (Jonathan, 30 Nov 2026).
      '.nwv2-dg{display:none}',
      '@media (min-width:768px){' +
        '.nwv2-hasdg .div-block-212>.w-slider{display:none !important}' +
        '.nwv2-dg{position:relative;display:grid;grid-template-columns:minmax(0,2fr) minmax(0,1fr);grid-template-rows:minmax(0,1fr) minmax(0,1fr);gap:10px;width:100%;height:clamp(320px,min(36vw,50vh),520px)}' +
        '.nwv2-dg button.t{margin:0;padding:0;border:0;border-radius:8px;background:#E9ECEF center/cover no-repeat;cursor:pointer;min-width:0}' +
        '.nwv2-dg button.t.tall{background-position:center top}' +
        '.nwv2-dg button.t:first-child{grid-row:1/3}' +
        '.nwv2-dg.n2{grid-template-columns:minmax(0,1fr) minmax(0,1fr);grid-template-rows:minmax(0,1fr)}' +
        '.nwv2-dg.n1{grid-template-columns:minmax(0,1fr);grid-template-rows:minmax(0,1fr)}' +
        '.nwv2-dg.n1 button.t:first-child,.nwv2-dg.n2 button.t:first-child{grid-row:auto}' +
      '}',
      '.nwv2-view{position:fixed;inset:0;z-index:2147483000;background:#fff;overflow-y:auto;-webkit-overflow-scrolling:touch;font-family:Roboto,sans-serif}',
      '.nwv2-view-top{position:sticky;top:0;z-index:1;display:flex;align-items:center;justify-content:space-between;gap:12px;padding:10px 16px;background:#fff;border-bottom:1px solid rgba(0,0,0,.08)}',
      '.nwv2-view-top b{font-size:15px;font-weight:700;color:#2C2C2C;min-width:0;overflow-wrap:anywhere}',
      '.nwv2-view-top button{flex:none;min-height:44px;margin:0;padding:8px 16px;border:1px solid #2C2C2C;border-radius:8px;background:#fff;font:500 15px/1.2 Roboto,sans-serif;color:#2C2C2C;cursor:pointer}',
      '.nwv2-view-list{display:flex;flex-direction:column;gap:8px;max-width:900px;margin:0 auto;padding:12px 12px 40px}',
      '.nwv2-view-list img{display:block;width:100%;height:auto;border-radius:8px;background:#E9ECEF}',
      // The photo viewer, one photo at a time (10 Dec 2026).
      '.nwv2-view.nwv2-dark{background:#111;overflow:hidden;display:flex;flex-direction:column;color:#fff}',
      '.nwv2-vt{flex:none;display:flex;align-items:center;justify-content:space-between;gap:12px;padding:10px 12px 10px 16px}',
      '.nwv2-vt b{font:500 15px/1.3 Roboto,sans-serif;color:#fff;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
      '.nwv2-vc{color:rgba(255,255,255,.75)}',
      '.nwv2-vx{flex:none;width:44px;height:44px;display:flex;align-items:center;justify-content:center;border:0;border-radius:8px;background:rgba(255,255,255,.14);color:#fff;cursor:pointer;padding:0;margin:0}',
      '.nwv2-vs{position:relative;flex:1 1 auto;min-height:0}',
      '.nwv2-vtrack{position:absolute;inset:0;display:flex;overflow-x:auto;overflow-y:hidden;scroll-snap-type:x mandatory;scrollbar-width:none;-webkit-overflow-scrolling:touch;outline:0}',
      '.nwv2-vtrack::-webkit-scrollbar{display:none}',
      '.nwv2-vslide{box-sizing:border-box;flex:0 0 100%;scroll-snap-align:center;scroll-snap-stop:always;display:flex;align-items:center;justify-content:center;padding:0 8px}',
      '.nwv2-vslide img{max-width:100%;max-height:100%;object-fit:contain;border-radius:8px;user-select:none;-webkit-user-drag:none}',
      '.nwv2-va{position:absolute;top:50%;transform:translateY(-50%);width:44px;height:44px;border:0;border-radius:50%;background:rgba(255,255,255,.92);color:#2C2C2C;font:400 28px/1 Roboto,sans-serif;cursor:pointer;display:none;align-items:center;justify-content:center;padding:0 0 3px;margin:0}',
      '.nwv2-va.p{left:16px}.nwv2-va.n{right:16px}.nwv2-va:disabled{opacity:.3;cursor:default}',
      '@media (min-width:768px){.nwv2-va{display:flex}.nwv2-vslide{padding:0 76px}}',
      '.nwv2-vd{flex:none;display:flex;justify-content:center;gap:6px;padding:12px 0 4px}',
      '.nwv2-vd i{width:6px;height:6px;border-radius:50%;background:rgba(255,255,255,.35)}.nwv2-vd i.on{background:#fff}',
      '.nwv2-vh{flex:none;text-align:center;font:400 13px/1.4 Roboto,sans-serif;color:rgba(255,255,255,.6);padding:4px 0 2px;transition:opacity .3s}.nwv2-vh.gone{opacity:0}',
      '.nwv2-vth{flex:none;display:flex;gap:6px;overflow-x:auto;scrollbar-width:none;padding:10px 16px 4px;justify-content:safe center}',
      '.nwv2-vth button{flex:0 0 76px;height:52px;border:0;border-radius:8px;background-size:cover;background-position:center;opacity:.55;cursor:pointer;padding:0;margin:0}',
      '.nwv2-vth button.on{opacity:1;outline:2px solid #fff;outline-offset:1px}',
      '.nwv2-vbar{flex:none;display:flex;flex-direction:column;gap:10px;margin-top:12px;background:#fff;color:#2C2C2C;border-radius:16px 16px 0 0;padding:14px 16px calc(16px + env(safe-area-inset-bottom))}',
      '.nwv2-vbt small{display:block;font:400 13px/1.3 Roboto,sans-serif;color:#5B6470}.nwv2-vbt b{display:block;font:700 16px/1.3 Roboto,sans-serif;margin-top:2px}',
      '.nwv2-vgo{display:flex;align-items:center;justify-content:center;min-height:50px;border:0;border-radius:8px;background:#FF444F;color:#fff!important;font:700 17px/1 Roboto,sans-serif;text-decoration:none!important;cursor:pointer;padding:0 22px;margin:0}',
      '.nwv2-vgo:hover{background:#E63B45}',
      '@media (min-width:768px){.nwv2-vbar{flex-direction:row;align-items:center;justify-content:space-between;border-radius:0;padding:14px 24px}.nwv2-vgo{min-width:240px}}',
      'html.nwv2-lock,html.nwv2-lock body{overflow:hidden !important}',
      // The site's own menu has the highest layer number there is on screens
      // 1280 to 1439 and 1920 or more wide, so it sat over the top of the
      // photo viewer and hid its X (Jonathan, 12 Dec 2026). While one of
      // our full-screen layers is open the menu goes behind it.
      'html.nwv2-lock .navbar-2{z-index:1000 !important}',
      '@media (max-width:767px){' +
      '.nwv2-h{margin:24px 0 12px;font-size:17px}' +
        '.nwv2-amen{grid-template-columns:minmax(0,1fr);gap:16px}' +
        '.nwv2-amen .modal-filtertag-tag{gap:16px}' +
        '.nwv2-amen .modal-filtertag-tag .modal-filtertag-tagtext{font-size:16px !important}' +
        '.nwv2-amen .modal-filtertag-tag .nw-amen-ico{width:24px !important;height:24px !important;flex-basis:24px}' +
        '.nwv2-amen:not(.all) .nwv2-x5{display:none !important}' +
        '.nwv2-amen-btn{display:flex;width:100%;min-height:48px;font-size:16px}' +
      '.nwv2-hasph .image-div-mobile .div-block-209{display:none !important}' +
        // The photo block keeps a 3:2 shape of its own, which left a gap
        // under the grid that grew on wider phones (Jonathan, 26 Nov 2026).
        '.nwv2-hasph .image-div-mobile{height:auto !important;min-height:0 !important;aspect-ratio:auto !important}' +
        // The breadcrumb sits midway between the photos and the card
        // below (Jonathan, 26 Nov 2026): 12px above its words, 13 below.
        '.nwv2-hasph .image-div-mobile+.section-8{padding:5px 0 0}' +
      // Three photos in one row, 112px tall, so the price and the
      // request button fit on the first screen of a phone (Jonathan,
      // 8 Dec 2026, option B: was one large and two small, 238px).
      '.nwv2-ph{position:relative;display:grid;grid-template-columns:repeat(3,minmax(0,1fr));grid-template-rows:1fr;gap:4px;height:112px;margin:8px 12px 0;border-radius:8px;overflow:hidden;contain:inline-size}' +
      '.nwv2-ph button.t{margin:0;padding:0;border:0;background:#E9ECEF center/cover no-repeat;cursor:pointer;min-width:0}' +
      // A tall photo is cut from the top, a little closer in when three
      // share the row (see v2TallPhotos).
      '.nwv2-ph button.t.tall{background-position:center top}' +
      '.nwv2-ph.n3 button.t.tall{background-size:125% auto}' +
      // Fewer than three photos (Jonathan, 30 Nov 2026: a space can be
      // listed with fewer, "the listing page just needs to still look
      // ok"): two side by side, or one across the width.
      '.nwv2-ph.n2{grid-template-columns:minmax(0,1fr) minmax(0,1fr);grid-template-rows:1fr}' +
      '.nwv2-ph.n1{grid-template-columns:minmax(0,1fr);grid-template-rows:1fr}' +
      '.nwv2-all-ph{right:8px;bottom:8px}' +
      '}',
      // Computer: two columns, the box on the right stays in view.
      '.nwv2-stick,.nwv2-hrs-card{display:none}',
      // Computer: once the box has scrolled away, a slim bar under the
      // menu keeps the request one click away all the way down the page.
      '.nwv2-topbar{display:none}',
      '@media (min-width:992px){' +
        '.nwv2-topbar.on{display:block;position:fixed;left:0;right:0;z-index:900;background:#fff;border-bottom:1px solid rgba(0,0,0,.1);box-shadow:0 4px 14px rgba(20,32,50,.06);font-family:Roboto,sans-serif}' +
        '.nwv2-topbar>div{display:flex;align-items:center;justify-content:space-between;gap:20px;margin:0 auto;padding:10px 3px;box-sizing:border-box}' +
        '.nwv2-topbar b.n{font-size:16px;font-weight:700;color:#2C2C2C;min-width:0;overflow-wrap:anywhere}' +
        '.nwv2-topbar .r{display:flex;align-items:center;gap:16px;flex:none}' +
        '.nwv2-topbar .p{font-size:14px;color:#5E6670;white-space:nowrap}' +
        '.nwv2-topbar .p b{font-size:16px;font-weight:700;color:#2C2C2C}' +
        '.nwv2-topbar .nwv2-go{min-height:44px;padding:8px 22px}' +
      '}',
      // From tablet width up the week of hours sits in the page and the
      // old button in the side column gives way to the box.
      '@media (min-width:768px){.nwv2-wide .nwv2-hrs-card{display:block;max-width:340px;margin:0 0 8px}.nwv2-wide .listings-5th-col.directory>.div-block-835{display:none !important}}',
      '@media (min-width:992px){' +
      // The page's own container hides overflow, which would stop the
      // box from staying in view.
      '.nwv2-wide .container-listings,.nwv2-wide .listing-wrapper{overflow:visible}' +
        // The banners keep their own width in the wider column.
        // Banners: tall ones stay 260 wide in the middle of the column; the
        // wide SafetyWing one (740 x 420, made for this column) runs its
        // full width (Jonathan, 26 Nov 2026). Ubigi is left as it is.
        '.nwv2-wide .listings-5th-col.directory>.w-dyn-list{width:100%;max-width:none;align-self:stretch}' +
        '.nwv2-wide .listings-5th-col.directory>.w-dyn-list>.w-dyn-items{display:flex;flex-direction:column;align-items:center;width:100%;max-width:none}' +
        '.nwv2-wide .listings-5th-col.directory>.w-dyn-list .w-dyn-item{width:100%;max-width:260px}' +
        '.nwv2-wide .listings-5th-col.directory>.w-dyn-list .w-dyn-item.nwv2-widead{max-width:none}' +
        '.nwv2-wide .nwv2-widead .monis-rent-banner-desktop,.nwv2-wide .nwv2-widead a{display:block;width:100%;max-width:none;height:auto}' +
        '.nwv2-wide .nwv2-widead img{display:block;width:100%;height:auto;aspect-ratio:740/420;object-fit:cover;border-radius:8px}' +
      '.nwv2-wide .listing-wrapper{flex-wrap:wrap;align-items:stretch}' +
      '.nwv2-wide .listing-wrapper>.quick-stack{flex:1 1 0;min-width:0;width:auto}' +
      '.nwv2-wide .listings-5th-col.directory{align-self:stretch;height:auto;flex:0 0 340px;width:340px;max-width:none;display:flex;flex-direction:column}' +
      '.nwv2-wide .nwv2-stick{display:block;flex:0 0 auto;align-self:stretch;width:100%;padding-bottom:16px}' +
      '.nwv2-wide .nwv2-stick .nwv2-pick{margin:0;max-width:none;box-shadow:0 6px 20px rgba(20,32,50,.08)}' +
      '.nwv2-wide .nwv2-stick .nwv2-claim{margin:12px 0 0;text-align:center}' +
      // Under the box, as on the mock-up Jonathan liked: a small map
      // with the address and directions, then the week of hours.
      '.nwv2-mapcard{width:100%;margin:0 0 16px;border:1px solid rgba(0,0,0,.1);border-radius:8px;overflow:hidden;background:#fff;font-family:Roboto,sans-serif}' +
      '.nwv2-mapcard .map-div-main{height:220px !important;min-height:0 !important;margin:0 !important}' +
      '.map-div-main.nwv2-mapwide{display:block !important;height:360px !important;min-height:0 !important;margin:0 0 28px !important;border-radius:8px;overflow:hidden}' +
      '.map-div-main.nwv2-mapwide>*,.map-div-main.nwv2-mapwide iframe{height:360px !important;width:100% !important}' +
      '.nwv2-mapcard .map-div-main>*,.nwv2-mapcard .map-div-main iframe{height:220px !important}' +
      '.nwv2-mapfoot{display:flex;flex-direction:column;gap:10px;padding:14px 16px 16px;font-size:14.5px;line-height:1.4;color:#2C2C2C}' +
      '.nwv2-mapfoot .nwv2-btn2{margin:0;text-decoration:none;width:100%}' +
      '.nwv2-info.nwv2-wide .nwv2-hrs-card{display:none}' +
      '.nwv2-hrs{padding:14px 16px 12px;border-top:1px solid rgba(0,0,0,.08);color:#2C2C2C}' +
      '.nwv2-hrs .h{display:block;margin:0 0 6px;font-size:15px;font-weight:700}' +
      '.nwv2-hrs .r{display:flex;justify-content:space-between;gap:12px;font-size:14px;line-height:1.9}' +
      '.nwv2-hrs .r span:last-child{color:#5E6670;text-align:right}' +
      '.nwv2-site{display:flex;justify-content:space-between;gap:12px;padding:14px 16px;border-top:1px solid rgba(0,0,0,.08);font-size:14.5px;font-weight:700;color:#2C2C2C;text-decoration:none}' +
      '.nwv2-site:hover{background:#F6F7F8}' +
      // The name sits on the page itself across the full width; the
        // photos fill the left column and the box starts level with them
        // (Jonathan, 26 Nov 2026, after an earlier mock-up he liked).
        '.nwv2-head{flex:0 0 100%;width:100%;padding:8px 3px 14px;contain:inline-size}' +
        '.nwv2-wide .listings-content-container{box-shadow:none;padding:0;border-radius:0}' +
        '.nwv2-wide .listing-wrapper{column-gap:28px}' +
        '.nwv2-wide .left-column .quick-stack-41,.nwv2-wide .left-column .div-block-208,.nwv2-wide .gallery__component{display:block}' +
        '.nwv2-wide .row-4.is-gallery{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);grid-template-rows:minmax(0,1fr);gap:8px;height:clamp(320px,min(36vw,50vh),520px);border-radius:8px;overflow:hidden}' +
        '.nwv2-wide .row-4.is-gallery>.col{height:100%;min-height:0;width:auto;max-width:none;padding:0}' +
        '.nwv2-wide .row-4.is-gallery>.col:last-child{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);grid-template-rows:minmax(0,1fr) minmax(0,1fr);gap:8px}' +
        '.nwv2-wide .gallery-popup__image-wrapper{height:100%;padding:0 !important;aspect-ratio:auto}' +
        '.nwv2-wide .gallery-popup__image-wrapper img{width:100%;height:100%;object-fit:cover;border-radius:0}' +
        '.nwv2-wide .gallery-popup__image-wrapper img.nwv2-tall{object-position:center top}' +
        '.nwv2-wide .listing-wrapper>.nwv2-nearby{flex:0 0 100%;width:100%;margin:8px 0 32px;padding:0 3px}' +
      '.nwv2-wide .listing-wrapper>.nwv2-nearby .nwv2-near,.nwv2-wide .listing-wrapper>.nwv2-stays .nwv2-near{grid-template-columns:repeat(4,minmax(0,1fr))}' +
      '.nwv2-wide .listing-wrapper>.nwv2-stays{flex:0 0 100%;width:100%;margin:8px 0 32px;padding:0 3px}' +
      '}',
      '@media (min-width:1200px){.nwv2-wide .listings-5th-col.directory{flex-basis:370px;width:370px}}',
      // The Nomadwise look (26 Nov 2026). Leonie: the page "looks too much
      // like airbnb", and should be spotted at once as Nomadwise. So: one
      // large photo with two stacked beside it, each with its own rounded
      // corners and a dark label, instead of the one-and-four mosaic with a
      // white button; "What's here" as soft pink tags with red icons, all
      // shown, instead of a two-column icon list with "Show all". Red is
      // the only accent, no teal.
      '.nwv2-sure svg{color:#FF444F}',
      // The label sits bottom right, on the lower small photo, where the eye
      // looks for it (Jonathan, 21 Dec 2026). It keeps the dark look.
      '.nwv2-all-ph{border:0;background:rgba(44,44,44,.92);color:#fff}',
      // Phone photo row: a small "5 photos" tag in the corner of the
      // last photo, so the first photo is clear (Jonathan, 8 Dec 2026).
      '@media (max-width:767px){.nwv2-all-ph{left:8px;right:auto}.nwv2-ph .nwv2-all-ph{left:auto;right:6px;bottom:6px;min-height:0;padding:4px 8px;font-size:12px}}',
      '.nwv2-amen{display:flex !important;flex-wrap:wrap;gap:8px}',
      '.nwv2-amen .modal-filtertag-tag{flex:0 0 auto;width:auto;gap:8px;padding:8px 12px;border-radius:8px;background:#FFF1F2}',
      '.nwv2-amen .modal-filtertag-tag .modal-filtertag-tagtext{font:500 14px/1.3 Roboto,sans-serif !important;color:#2C2C2C;white-space:nowrap}',
      '.nwv2-amen .modal-filtertag-tag .nw-amen-ico{width:18px !important;height:18px !important;flex:0 0 18px;color:#FF444F !important;stroke-width:2}',
      '.nwv2-amen-row{margin:12px 0 0}',
      // The nearby cards stay as they were, a photo with the words under
      // it and no box (Jonathan, 26 Nov 2026: "we should keep this").
      '@media (min-width:992px){' +
        '.nwv2-wide .row-4.is-gallery{grid-template-columns:minmax(0,2fr) minmax(0,1fr);gap:10px;border-radius:0;overflow:visible}' +
        '.nwv2-wide .row-4.is-gallery>.col:last-child{grid-template-columns:minmax(0,1fr);grid-template-rows:none;grid-auto-rows:minmax(0,1fr);gap:10px}' +
        '.nwv2-wide .row-4.is-gallery>.col:last-child>*:nth-child(n+3){display:none}' +
        '.nwv2-wide .row-4.is-gallery>.col>*,.nwv2-wide .gallery-popup__image-wrapper{border-radius:8px;overflow:hidden}' +
      '}',
      // The cafe box. Its directions and website replace the ones in the
      // map card under it, so they are not shown twice.
      '.nwv2-work{display:flex;align-items:center;gap:8px;margin:4px 0 10px;font-family:Roboto,sans-serif;font-size:14px;font-weight:400;line-height:1.3;color:#5C6773}',
      '.nwv2-work svg{flex:none}',
      '.nwv2-cafebox .nwv2-cl{display:flex;flex-direction:column;gap:8px;font-size:14.5px;line-height:1.4;color:#444B53}',
      '.nwv2-cafebox .nwv2-cl>div{display:flex;align-items:flex-start;gap:8px}',
      '.nwv2-cafebox .nwv2-cl svg{flex:0 0 16px;width:16px;height:16px;margin-top:2px;color:#FF444F}',
      '.nwv2-cafebox .nwv2-cl svg.nwv2-star{color:#F5A623}',
      '.nwv2-cafebox .nwv2-cl b{font-weight:700;color:#2C2C2C}',
      '.nwv2-cafebox a.nwv2-go{display:flex;align-items:center;justify-content:center;text-decoration:none}',
      '.nwv2-cafebox a.nwv2-btn2{margin:0;text-decoration:none;min-height:48px}',
      '.nwv2-cafe .nwv2-mapfoot .nwv2-btn2,.nwv2-cafe .nwv2-site{display:none}',
      '.nwv2-cafe .nwv2-mapfoot:not(:has(span)){display:none}',
      // On a phone the rating and hours sit just above in the fact lines.
      '@media (max-width:991px){.nwv2-cafebox .nwv2-cl{display:none}}',
      // One width for the whole site (Jonathan, 25 Dec 2026): the page
      // starts and ends where the header and footer do, 1152px at most
      // with 24px each side. The listing's own parts sit 6px inside
      // their box, so the box is 6px wider on each side. The same width
      // is in locations.js and coliving-dir.js. Article pages untouched.
      '@media (min-width:992px){.nwv2-wide .container_coworking,.nwv2-wide .container-31{max-width:1164px !important;width:calc(100% - 36px) !important}.nwv2-wide .container_coworking .container-listings,.nwv2-wide .listing-wrapper{max-width:none !important;width:100% !important}}'
    ].join('\n');
    document.head.appendChild(st);
  }

  // Line 1: rating, Get directions, street address. Line 2: the opening
  // hours line, plus "members 24/7" when the space's own prices say so.
  // Each line must fit on one line of the visitor's screen; if it does
  // not, the least useful piece is left out whole, never cut with "..."
  // (Jonathan, 26 Nov 2026: "simply putting ... won't work"). The full
  // address and the full week stay further down the page.
  function v2Facts(raw) {
    var top = document.querySelector('.div-block-136');
    if (!top || top.querySelector('.nwv2-facts')) return;
    var rw = top.querySelector('.google-rating-wrapper');
    var rt = rw ? String(rw.textContent || '').replace(/\s+/g, ' ') : '';
    var rm = /(\d(?:[.,]\d)?)\s*\/?\s*\((\d[\d,]*)\)/.exec(rt);
    var rating = rm ? '<b>' + esc(rm[1]) + '</b> (' + esc(rm[2]) + ' Google reviews)' : '';
    var addr = String(raw.address || '').replace(/\s+/g, ' ').trim();
    if (/^[A-Z0-9]{4}\+[A-Z0-9]{2,}/i.test(addr)) addr = '';
    var lat = Number(raw.lat), lng = Number(raw.lng), dir = '';
    if (raw.lat != null && raw.lng != null && isFinite(lat) && isFinite(lng)) {
      dir = 'https://www.google.com/maps/dir/?api=1&destination=' + lat + ',' + lng +
        (raw.place ? '&destination_place_id=' + encodeURIComponent(raw.place) : '');
    } else {
      var ll = top.querySelector('a.location-link');
      if (ll && MAPS.test(ll.getAttribute('href') || '')) dir = ll.getAttribute('href');
    }
    if (OPENING) dir = ''; // nobody is sent to a door that is still shut
    // Hours from the page's own week, as in foldHours.
    var hours = '';
    try {
      var grid = document.querySelector('.left-column .div-block-77 .wifi-openinghours-quickstack');
      var cells = grid ? grid.querySelectorAll('.w-layout-cell') : [];
      var names = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'], rows = [];
      if (cells.length >= 14) {
        for (var i = 0; i < 7; i++) {
          var dy = (cells[i * 2].textContent || '').trim().toLowerCase();
          var vl = (cells[i * 2 + 1].textContent || '').replace(/\s+/g, ' ').trim();
          if (dy !== names[i] || !vl) { rows = []; break; }
          rows.push(vl);
        }
      }
      if (rows.length === 7) hours = hoursLine(rows);
    } catch (e) {}
    var allDay = false;
    (raw.prices || []).forEach(function (p) {
      var t = (p.name || '') + ' ' + (p.details || []).join(' ');
      if (/24\s*\/\s*7|24 hour access|24h access/i.test(t)) allDay = true;
    });
    if (/24 hours/.test(hours)) allDay = false;

    // A cafe's cappuccino price, exactly as its page holds it
    // ("27k IDR"). Cafes with a price only (Jonathan, 6 Dec 2026).
    var cof = '';
    if (CAFE) {
      try {
        var labs = document.querySelectorAll('.text-block-104, ._5th-col-text-header');
        for (var ci = 0; ci < labs.length && !cof; ci++) {
          if (!/^\s*cappuccino\s*:?\s*$/i.test(labs[ci].textContent || '')) continue;
          var cc = labs[ci].closest ? labs[ci].closest('.w-layout-cell') : null;
          var cn = cc ? cc.nextElementSibling : null;
          var cv = cn ? cn.querySelector('.text-block-104, ._5th-col-text') : null;
          var ct = cv && !cv.classList.contains('w-dyn-bind-empty') ? String(cv.textContent || '').replace(/\s+/g, ' ').trim() : '';
          // "BHT" is a common slip for Thai baht: shown as THB, as on
          // the location pages, the amount untouched.
          if (/\d/.test(ct) && ct.length <= 24) cof = ct.replace(/BHT$/i, 'THB');
        }
      } catch (e) {}
    }

    var box = document.createElement('div');
    box.className = 'nwv2-facts';
    var l1 = [], l2 = [];
    var IC = {
      r: '<svg class="nwv2-star" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 2.6l2.9 5.9 6.5.9-4.7 4.6 1.1 6.5-5.8-3.1-5.8 3.1 1.1-6.5L2.6 9.4l6.5-.9z"/></svg>',
      a: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/></svg>',
      h: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>',
      t: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 9h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5z"/><path d="M17 10h1.5a2.5 2.5 0 0 1 0 5H17"/><path d="M8 3v3M12 3v3"/></svg>',
      c: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20.6 13.4l-7.2 7.2a2 2 0 0 1-2.8 0L3 13V3h10l7.6 7.6a2 2 0 0 1 0 2.8z"/><circle cx="7.5" cy="7.5" r="1"/></svg>'
    };
    if (CAFE) l1.push({ k: 'type', g: 't', h: 'Cafe' });
    if (rating) l1.push({ k: 'rating', g: 'r', h: rating });
    var cofPart = cof ? { k: 'coffee', g: 'c', h: 'Cappuccino <b>' + esc(cof) + '</b>' } : null;
    if (cofPart) l1.push(cofPart);
    if (addr) l1.push({ k: 'addr', g: 'a', h: esc(addr) });
    if (dir) l1.push({ k: 'dir', g: 'a', h: '<a href="' + esc(dir) + '" target="_blank" rel="noopener" data-nwv2="dir">Get directions</a>' });
    if (OPENING) hours = '';
    if (hours) l2.push({ k: 'hours', g: 'h', h: esc(hours) });
    if (hours && allDay) l2.push({ k: 'members', g: 'h', h: 'members 24/7' });
    if (hours) l2.push({ k: 'all', g: 'h', h: '<a href="#nwp-week" data-nwv2="hours">See all hours</a>' });
    var draw = function (parts) {
      // The first fact of each kind carries the icon; a wider gap sets
      // the kinds apart, a dot joins what belongs together.
      var out = '', last = null;
      parts.forEach(function (p) {
        if (last !== null) out += p.g === last ? '<span class="dot" aria-hidden="true">·</span>' : '<span class="gap"></span>';
        out += (p.g !== last ? IC[p.g] : '') + p.h;
        last = p.g;
      });
      return out;
    };
    var ln1 = document.createElement('div'), ln2 = document.createElement('div'), ln3 = document.createElement('div');
    var lnW = document.createElement('div'), wifiPart = null;
    ln1.className = ln2.className = ln3.className = lnW.className = 'nwv2-ln';
    if (l1.length) box.appendChild(ln1);
    // The cappuccino price's own line, used only where line 1 has no
    // room for it (a phone).
    if (cofPart) { ln3.style.display = 'none'; box.appendChild(ln3); }
    if (l2.length) box.appendChild(ln2);
    if (!box.children.length) return;
    var h1box = top.querySelector('.div-block-138');
    if (h1box && h1box.nextSibling) top.insertBefore(box, h1box.nextSibling); else top.appendChild(box);
    var fit = function () {
      var rows = [[ln1, l1, ['addr', 'type']], [ln2, l2, ['members']]];
      if (cofPart) {
        // Does line 1 hold the price once the address and "Cafe" have
        // made way? If not, the price moves to a line of its own and
        // line 1 is fitted without it.
        ln3.style.display = 'none';
        var lean = l1.filter(function (p) { return p.k !== 'addr' && p.k !== 'type'; });
        ln1.classList.remove('wrap');
        ln1.innerHTML = draw(lean);
        if (ln1.scrollWidth > ln1.clientWidth + 1) {
          ln3.style.display = '';
          rows = [[ln1, l1.filter(function (p) { return p.k !== 'coffee'; }), ['addr', 'type']], [ln3, [cofPart], []], [ln2, l2, ['members']]];
        }
      }
      if (wifiPart) {
        // The WiFi speed joins the hours line where it fits in full;
        // otherwise (a phone) it takes a line of its own.
        lnW.style.display = 'none';
        ln2.classList.remove('wrap');
        ln2.innerHTML = draw(l2.concat([wifiPart]));
        var w2 = ln2.scrollWidth <= ln2.clientWidth + 1;
        if (!w2) lnW.style.display = '';
        rows = rows.map(function (x) { return x[0] === ln2 && w2 ? [ln2, l2.concat([wifiPart]), x[2]] : x; });
        if (!w2) rows.push([lnW, [wifiPart], []]);
      }
      rows.forEach(function (x) {
        var el = x[0], parts = x[1].slice(), drop = x[2].slice();
        el.classList.remove('wrap');
        el.innerHTML = draw(parts);
        while (el.scrollWidth > el.clientWidth + 1 && drop.length) {
          var k = drop.shift();
          parts = parts.filter(function (p) { return p.k !== k; });
          el.innerHTML = draw(parts);
        }
        // A narrow phone: "See all hours" shortens to "All hours" before
        // the line is allowed to break.
        if (el.scrollWidth > el.clientWidth + 1) {
          var sa = el.querySelector('a[data-nwv2="hours"]');
          if (sa) sa.textContent = 'All hours';
        }
        // Still too long: shorter words for the same facts, one step at a
        // time, before the line may break (Jonathan, 8 Dec 2026: on a
        // phone the rating and the hours lines each broke onto two lines,
        // ACME Pererenan). Nothing is cut; the words get shorter.
        var SHORT = [
          ['rating', / Google reviews\)/, ' reviews)'],
          ['dir', />Get directions</, '>Directions<'],
          ['hours', /^Open every day/, 'Open daily'],
          ['hours', /:00(?=\s*[AP]M)/g, ''],
          ['hours', /\s+[\u2013-]\s+/g, '\u2013']
        ];
        for (var si = 0; si < SHORT.length && el.scrollWidth > el.clientWidth + 1; si++) {
          var sh = SHORT[si];
          if (!parts.some(function (p) { return p.k === sh[0]; })) continue;
          parts = parts.map(function (p) { return p.k === sh[0] ? { k: p.k, g: p.g, h: p.h.replace(sh[1], sh[2]) } : p; });
          el.innerHTML = draw(parts);
          var sc = el.querySelector('a[data-nwv2="hours"]');
          if (sc) sc.textContent = 'All hours';
        }
        // Still too long with only what must stay: let it wrap rather
        // than cut anything off.
        if (el.scrollWidth > el.clientWidth + 1) {
          el.classList.add('wrap');
          // The hours link then takes a line of its own, in full.
          var sb = el.querySelector('a[data-nwv2="hours"]');
          if (sb) sb.textContent = 'See all hours';
        }
      });
    };
    fit();
    V2.fit = fit;
    V2.addr = addr;
    V2.dir = dir;
    V2.rating = rating;
    V2.hours = hours;
    V2.coffee = cof;
    V2.ic = IC;
    // The WiFi speed joins the hours line when it arrives (v2Wifi).
    V2.addWifi = function (mb) {
      IC.w = WIFI_IC;
      wifiPart = { k: 'wifi', g: 'w', h: 'WiFi <b>' + esc(mb) + ' Mbps</b>' };
      if (!ln2.parentNode && l2.length) box.appendChild(ln2);
      if (!lnW.parentNode) box.appendChild(lnW);
      if (!l2.length) { lnW.innerHTML = draw([wifiPart]); return; }
      fit();
    };
    var t = null;
    window.addEventListener('resize', function () { clearTimeout(t); t = setTimeout(fit, 150); });
    box.addEventListener('click', function (e) {
      var a = e.target.closest && e.target.closest('a[data-nwv2]');
      if (!a) return;
      var what = a.getAttribute('data-nwv2');
      if (what === 'dir') { track('directions_tap', { slug: SLUG, from: 'facts' }); return; }
      if (what === 'hours') {
        e.preventDefault();
        var b = document.querySelector('.nwp-hrs');
        var g = document.querySelector('.left-column .div-block-77 .wifi-openinghours-quickstack');
        // Once opened from here the hours stay on the page: "Hide" folds
        // them back to one line and no longer makes the block vanish
        // (Jonathan, 26 Nov 2026).
        document.body.classList.add('nwv2-hrs-seen');
        if (V2.map) V2.map();
        if (b && b.getAttribute('aria-expanded') !== 'true') b.click();
        var seen = function (el) { return el && el.getClientRects().length ? el : null; };
        var at = seen(b) || seen(g) || seen(document.getElementById('nwv2-hours')) || seen(document.querySelector('.nwv2-hrs'));
        if (at) { try { at.scrollIntoView({ behavior: 'smooth', block: 'center' }); } catch (er) { at.scrollIntoView(); } }
        track('hours_opened', { slug: SLUG, from: 'facts' });
      }
    });
  }

  function v2Steps(space) {
    if (document.querySelector('.nwv2-how')) return;
    var host = document.querySelector('.left-column .div-block-80');
    if (!host) return;
    var who = space || 'the space';
    var sec = document.createElement('section');
    sec.className = 'nwv2-sec nwv2-how';
    sec.setAttribute('aria-label', 'How a request works');
    sec.innerHTML = '<h2>How a request works</h2><ol class="nwv2-steps">' +
      '<li><b>1</b><span>Tell us what you need and when. It takes about a minute.</span></li>' +
      '<li><b>2</b><span>We pass it on to ' + esc(who) + '.</span></li>' +
      '<li><b>3</b><span>They reply to you by email. You decide, with no obligation.</span></li></ol>';
    var after = document.getElementById('prices') || host.querySelector('.modal-more-div');
    if (after && after.parentElement === host) host.insertBefore(sec, after.nextSibling);
    else host.appendChild(sec);
  }

  // The lowest price that says per what: a day pass first, then a month,
  // then an hour. Words a visitor reads, from the space's own prices.
  function nearPrice(prices) {
    var best = {};
    (prices || []).forEach(function (p) {
      var details = (p.details || []).map(function (x) { return String(x || '').trim(); }).filter(Boolean);
      var per = periodOf(p.name, details, p.category);
      if (!per || p.amount == null) return;
      var key = per === 'month' ? (p.category === 'private_office' ? 'office' : 'month') : per;
      if (!best[key] || Number(p.amount) < Number(best[key].amount)) best[key] = p;
    });
    var say = function (p) { return money(p.amount, p.currency, p.label).replace(/^from\s+/i, ''); };
    if (best.day) return 'Day pass from ' + say(best.day);
    if (best.month) return 'Desk from ' + say(best.month) + ' a month';
    if (best.office) return 'Office from ' + say(best.office) + ' a month';
    if (best.hour) return 'Meeting room from ' + say(best.hour) + ' an hour';
    return '';
  }

  var CAFE = false, COLIVE = false, OPENING = null;
  var V2 = { map: null, sel: null, need: null, people: 1, go: null, near: null, stay: null, place: null, fit: null, addr: '', dir: '' };
  // The team size from their last request in this visit.
  (function () { var m = memGet(); if (m && +m.pn > 0) V2.people = Math.max(1, Math.min(50, Math.round(+m.pn))); })();
  function nearbyList() {
    if (!V2.near) {
      V2.near = fetch(URL_ + '/rest/v1/rpc/page_nearby', {
        method: 'POST',
        headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_slug: SLUG })
      }).then(function (r) { return r.ok ? r.json() : []; }).catch(function () { return []; });
    }
    return V2.near;
  }
  function nearbyPlus() {
    if (!V2.plus) {
      V2.plus = fetch(URL_ + '/rest/v1/rpc/page_nearby_plus', {
        method: 'POST',
        headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_slug: SLUG })
      }).then(function (r) { return r.ok ? r.json() : {}; }).catch(function () { return {}; });
    }
    return V2.plus;
  }
  // One card of another space: photo, name, rating, Wi-Fi, how far, price.
  function nearCardHtml(s, from) {
    var m = Number(s.metres);
    var away = isFinite(m) ? (m < 1000 ? Math.max(50, Math.round(m / 10) * 10) + ' m' : (m / 1000).toFixed(1).replace(/\.0$/, '') + ' km') + ' from ' + from : '';
    var rate = s.rating ? '<span class="nwv2-rate"><i aria-hidden="true">\u2605</i> ' + esc(String(s.rating)) + (s.reviews ? ' (' + esc(String(s.reviews)) + ')' : '') + ' on Google</span>' : '';
    var w = Number(s.wifi);
    var wifi = isFinite(w) && w >= 1 ? '<span>WiFi ' + Math.round(w) + ' Mbps</span>' : '';
    var price = nearPrice(s.prices);
    return '<a class="nwv2-card" href="/coworking/' + esc(s.slug) + '" data-slug="' + esc(s.slug) + '">' +
      '<div class="nwv2-pic" aria-hidden="true">' + (s.featured ? '<em class="nwv2-ft">Featured</em>' : '') + '</div><div class="nwv2-tx"><b>' + esc(s.name) + '</b>' +
      rate + wifi + (away ? '<span>' + esc(away) + '</span>' : '') + (price ? '<span class="nwv2-cp">' + esc(price) + '</span>' : '') + '</div></a>';
  }
  // The cards' photos, fetched only when the row comes near the screen.
  // Each card takes that page's own photos, with arrows to flick through
  // them without leaving the page (Jonathan, 14 Dec 2026: "left and right
  // arrows on each ... so a user could flick between photos").
  function nearPics(sec) {
    var CH = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 6l6 6-6 6"></path></svg>';
    var load = function () {
      [].slice.call(sec.querySelectorAll('a.nwv2-card')).forEach(function (a) {
        var pic = a.querySelector('.nwv2-pic'), to = a.getAttribute('data-slug');
        var nm = (a.querySelector('.nwv2-tx b') || {}).textContent || 'this space';
        fetch('/coworking/' + to).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
          if (!t || !pic) return;
          var list = [];
          try {
            var d = new DOMParser().parseFromString(t, 'text/html');
            [].slice.call(d.querySelectorAll('.gallery__component img.gallery__image, .image-div-mobile .w-slide img')).forEach(function (im) {
              var u = im.getAttribute('src') || im.getAttribute('data-src') || '';
              if (im.closest && im.closest('.w-condition-invisible')) return;
              if (/^https:\/\//i.test(u) && list.indexOf(u) < 0 && list.length < 8) list.push(u);
            });
          } catch (e) {}
          var mm = /<meta[^>]+property="og:image"[^>]+content="([^"]+)"/i.exec(t) ||
            /<meta[^>]+content="([^"]+)"[^>]+property="og:image"/i.exec(t);
          if (!list.length && mm && /^https:\/\//i.test(mm[1])) list.push(mm[1]);
          if (!list.length) return;
          var at = 0;
          var show = function () { pic.style.backgroundImage = 'url("' + list[at].replace(/"/g, '%22') + '")'; };
          show();
          if (list.length < 2) return;
          pic.removeAttribute('aria-hidden');
          [[-1, 'Previous', 'l'], [1, 'Next', 'r']].forEach(function (k) {
            var b = document.createElement('span');
            b.className = 'nwv2-pn nwv2-pn-' + k[2];
            b.setAttribute('role', 'button');
            b.setAttribute('tabindex', '0');
            b.setAttribute('aria-label', k[1] + ' photo of ' + nm);
            b.innerHTML = CH;
            var go = function (e) {
              e.preventDefault(); e.stopPropagation();
              at = (at + k[0] + list.length) % list.length;
              show();
              try { new Image().src = list[(at + k[0] + list.length) % list.length]; } catch (x) {}
              track('nearby_photo', { slug: SLUG, to: to });
            };
            b.addEventListener('click', go);
            b.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') go(e); });
            pic.appendChild(b);
          });
        }).catch(function () {});
      });
    };
    if (window.IntersectionObserver) {
      var io = new IntersectionObserver(function (es) {
        if (es.some(function (x) { return x.isIntersecting; })) { io.disconnect(); load(); }
      }, { rootMargin: '600px 0px' });
      io.observe(sec);
    } else load();
  }
  // Coworking page, preview: the one line that leads to the area page.
  function v2Compare() {
    if (!CMP || CAFE || document.querySelector('.nwv2-cmp:not(.nwv2-stay)')) return;
    var facts = document.querySelector('.nwv2-facts');
    if (!facts) return;
    nearbyPlus().then(function (d) {
      var a = d && d.area, n = a ? Number(a.more) : 0;
      if (!a || !a.slug || !a.name || !(n > 0) || document.querySelector('.nwv2-cmp:not(.nwv2-stay)')) return;
      var el = document.createElement('a');
      el.className = 'nwv2-cmp';
      // The area page opens on coworking spaces only (Jonathan, 14 Dec 2026).
      el.href = '/locations/' + encodeURIComponent(a.slug) + '?type=coworking';
      el.innerHTML = '<i aria-hidden="true">' + n + '</i><span>Compare with ' + n + ' more coworking space' + (n === 1 ? '' : 's') + ' in ' + esc(a.name) + '</span>';
      facts.insertBefore(el, facts.querySelector('.nwv2-stay'));
      el.addEventListener('click', function () { track('compare_link_click', { slug: SLUG, to: a.slug, more: n }); });
      track('compare_link_shown', { slug: SLUG, more: n });
    }).catch(function () {});
  }
  // Coliving close by (Jonathan, 30 Dec 2026, option A): a line under the
  // facts that goes down to a row of homes, above the other spaces. Only
  // with a home within 5 km, never on a Premium page: coliving_near
  // (migration 474). Off: sync_settings 'coliving_near_off' = true;
  // ?stay=1 shows it all the same.
  function stayNear() {
    if (!V2.stay) {
      V2.stay = fetch(URL_ + '/rest/v1/rpc/coliving_near', {
        method: 'POST',
        headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_slug: (/[?&]stay=1(&|$)/.test(location.search) ? 'preview:' : '') + SLUG })
      }).then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
    }
    return V2.stay;
  }
  function v2Stay(name) {
    stayNear().then(function (d) {
      var l = d && d.homes, host = document.querySelector('.left-column .div-block-80'), wrap = document.querySelector('.listing-wrapper');
      if (!Array.isArray(l) || !l.length || !host || document.querySelector('.nwv2-stays')) return;
      var far = function (h) { return h.m < 1000 ? Math.max(50, Math.round(h.m / 10) * 10) + ' m' : (h.m / 1000).toFixed(1).replace(/\.0$/, '') + ' km'; };
      var cost = function (h) { return h.p == null ? '' : 'from ' + money(h.p, h.c) + (h.u === '4 weeks' ? ' for 4 weeks' : ' a ' + (h.u || 'month')); };
      var the = function (n) { return /^(Azores|Algarve|Pyrenees|United States|United Kingdom|Philippines|Netherlands|Canary Islands|United Arab Emirates)$/.test(n || '') ? 'the ' + n : n; };
      var nm = String(name || '').replace(/\s+/g, ' ').trim(), here = CAFE ? 'this cafe' : 'this space', all = d.all;
      var sec = document.createElement('section');
      sec.className = 'nwv2-sec nwv2-stays' + (l.length === 1 ? ' one' : '');
      sec.tabIndex = -1;
      sec.innerHTML = '<h2>' + esc(nm && nm.length < 40 ? 'Coliving near ' + nm : 'Coliving nearby') + '</h2><p>Rent a room by the month, close to where you work.</p><div class="nwv2-near">' + l.map(function (h, i) {
        return '<a class="nwv2-card" href="/coliving/' + esc(h.s) + '" data-s="' + esc(h.s) + '" data-i="' + (i + 1) + '"><div class="nwv2-pic" aria-hidden="true" data-ph="' + esc(String(h.ph).replace(/\/fit\/w_\d+,h_\d+/, '/fit/w_800,h_600')) + '"></div><div class="nwv2-tx"><b>' + esc(h.n) + '</b>' +
          (h.r ? '<span class="nwv2-rate"><i aria-hidden="true">\u2605</i> ' + esc(String(h.r)) + (h.v ? ' (' + esc(String(h.v)) + ')' : '') + ' on Google</span>'
            : '<span>' + esc(h.w || '') + (h.b ? (h.w ? ' \u00b7 ' : '') + h.b + (h.b === 1 ? ' bedroom' : ' bedrooms') : '') + '</span>') +
          '<span>' + far(h) + ' from ' + here + '</span><span class="nwv2-cp">' + (h.p == null ? 'Price on request' : 'Rooms ' + esc(cost(h))) + '</span></div></a>';
      }).join('') + '</div><a class="nwv2-stay-all" href="/coliving' + (all ? '/' + esc(all.s) : '') + '">See all ' + (all ? all.x + ' coliving homes in ' + esc(the(all.n)) : 'coliving homes') + '</a>';
      // Beside "More spaces nearby", which the page moves between its
      // phone and computer layouts, so this looks again when it does.
      var put = function () {
        var near = document.querySelector('.nwv2-nearby'), how = host.querySelector('.nwv2-how');
        if (near) { if (near.previousElementSibling !== sec) near.parentNode.insertBefore(sec, near); }
        else if (wrap && document.body.classList.contains('nwv2-wide') && window.matchMedia('(min-width:992px)').matches) { if (sec.parentNode !== wrap) wrap.appendChild(sec); }
        else if (how) { if (how.nextElementSibling !== sec) how.parentNode.insertBefore(sec, how.nextSibling); }
        else if (sec.parentNode !== host) host.insertBefore(sec, host.querySelector('.nwv2-claim'));
      };
      put();
      if (window.MutationObserver) { var mo = new MutationObserver(put); mo.observe(host, { childList: true }); if (wrap) mo.observe(wrap, { childList: true }); }
      sec.addEventListener('click', function (e) {
        var a = e.target.closest && e.target.closest('a');
        if (!a) return;
        if (a.className === 'nwv2-stay-all') track('coliving_near_all', { slug: SLUG, to: all ? all.s : 'all' });
        else track('coliving_near_click', { slug: SLUG, to: a.getAttribute('data-s'), position: +a.getAttribute('data-i') });
      });
      var facts = document.querySelector('.nwv2-facts');
      if (facts) {
        var el = document.createElement('a');
        el.className = 'nwv2-cmp nwv2-stay';
        el.href = '#coliving-near';
        el.innerHTML = '<i aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 18v-7h18v7M3 14.5h18M6 11V7h12v4"></path></svg></i><span><em>Need a room too? </em>Coliving ' + far(l[0]) + ' away' + (l[0].p == null ? '' : ', ' + esc(cost(l[0]))) + '</span>';
        el.addEventListener('click', function (e) {
          e.preventDefault();
          sec.scrollIntoView({ behavior: 'smooth', block: 'start' });
          try { sec.focus({ preventScroll: true }); } catch (x) {}
          track('coliving_near_line', { slug: SLUG });
        });
        facts.appendChild(el);
      }
      track('coliving_near_shown', { slug: SLUG, n: l.length, metres: l[0].m });
      var load = function () { [].forEach.call(sec.querySelectorAll('[data-ph]'), function (x) { x.style.backgroundImage = 'url("' + x.getAttribute('data-ph').replace(/"/g, '%22') + '")'; x.removeAttribute('data-ph'); }); };
      if (!window.IntersectionObserver) { load(); return; }
      var on = function (es) { return es.some(function (x) { return x.isIntersecting; }); };
      var io = new IntersectionObserver(function (es) { if (on(es)) { io.disconnect(); load(); } }, { rootMargin: '600px 0px' });
      io.observe(sec);
      var seen = new IntersectionObserver(function (es) { if (on(es)) { seen.disconnect(); track('coliving_near_seen', { slug: SLUG }); } }, { threshold: 0.4 });
      seen.observe(sec);
    }).catch(function () {});
  }
  // Cafe page on a phone, preview: one "Good to know" card under the map
  // (Jonathan, 14 Dec 2026, on the two round icons and the plain Prices
  // list: "can we make this area better on mobile"; he chose the single
  // card, "option B is really good"). WiFi, cappuccino and food share
  // one card. The two round icons go, since Get directions and Visit
  // website are in the Visit box at the top; they stay where a page has
  // no Visit box. The WiFi row's button opens the same test as before.
  function v2Know() {
    if (!CMP || !CAFE || document.querySelector('.nwv2-gtk')) return;
    var col = document.querySelector('.left-column .div-block-80');
    if (!col) return;
    var circ = col.querySelector('.modal-link-circles-container');
    var old = col.querySelector('.modal-prices-div');
    var food = '';
    if (old) {
      var cells = [].slice.call(old.querySelectorAll('.w-layout-cell')).filter(function (c) { return !(c.closest && c.closest('.w-condition-invisible')); });
      cells.forEach(function (c, i) {
        if (!/^food price/i.test(String(c.textContent || '').trim()) || !cells[i + 1]) return;
        // The value only: the cell also holds a hidden "(click to add)"
        // link, which shows when the value is empty.
        var v = cells[i + 1].querySelector('.text-block-104');
        if (!v) {
          v = cells[i + 1].cloneNode(true);
          [].slice.call(v.querySelectorAll('a,.w-condition-invisible')).forEach(function (x) { x.parentNode.removeChild(x); });
        }
        food = String(v.textContent || '').replace(/\s+/g, ' ').trim();
      });
    }
    if (food.length > 24) food = '';
    var CUP = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 9h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5z"/><path d="M17 10h1.5a2.5 2.5 0 0 1 0 5H17"/><path d="M8 3v3M12 3v3"/></svg>';
    var FORK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M7 3v8M4 3v5a3 3 0 0 0 6 0V3M7 11v10"/><path d="M17 3c-2 2-3 4-3 7h3zM17 10v11"/></svg>';
    var sec = document.createElement('section');
    sec.className = 'nwv2-sec nwv2-gtk';
    sec.setAttribute('aria-label', 'Good to know');
    sec.innerHTML = '<h2>Good to know</h2><div class="nwv2-gk">' +
      '<div class="nwv2-gr nwv2-gw" hidden></div>' +
      (V2.coffee ? '<div class="nwv2-gr"><i>' + CUP + '</i><span>Cappuccino</span><b>' + esc(V2.coffee) + '</b></div>' : '') +
      (food ? '<div class="nwv2-gr"><i>' + FORK + '</i><span>Food</span><b>' + esc(food) + '</b></div>' : '') + '</div>';
    var at = circ || old || col.querySelector('.nwv2-wifi');
    if (at && at.parentNode === col) col.insertBefore(sec, at); else col.appendChild(sec);
    var row = sec.querySelector('.nwv2-gw'), card = sec.querySelector('.nwv2-gk');
    var show = function () { sec.hidden = !card.querySelector('.nwv2-gr:not([hidden])'); };
    show();
    document.body.classList.add('nwv2-gtk-on');
    if (document.querySelector('.nwv2-cafebox')) document.body.classList.add('nwv2-gtk-box');
    // The WiFi row mirrors the WiFi card, which is drawn a moment later
    // and again after a test.
    var tries = 0, seen = null;
    var sync = function () {
      var n = seen.querySelector('.nwv2-wn'), b = seen.querySelector('button'), sb = seen.querySelector('.nwv2-ws');
      if (!n || !b) return;
      var has = !n.classList.contains('s');
      var sub = sb && /^Tested /.test(String(sb.textContent || '')) ? String(sb.textContent).trim() : '';
      row.innerHTML = '<i>' + WIFI_IC + '</i><span>WiFi' + (sub ? '<small>' + esc(sub) + '</small>' : '') + '</span><b' + (has ? '' : ' class="no"') + '>' + esc(has ? String(n.textContent).trim() : 'Not tested yet') + '</b>' +
        '<button type="button" class="nwv2-gb">Test it</button>';
      row.hidden = false;
      row.querySelector('button').addEventListener('click', function () {
        track('good_to_know_wifi_test', { slug: SLUG });
        var real = seen.querySelector('button');
        if (real) real.click();
      });
      show();
    };
    var find = setInterval(function () {
      seen = document.querySelector('.left-column .nwv2-wifi');
      if (seen || ++tries > 40) clearInterval(find);
      if (!seen) return;
      sync();
      if (window.MutationObserver) new MutationObserver(sync).observe(seen, { childList: true });
    }, 250);
  }
  // Cafe page, preview: coworking spaces nearby, after What's here.
  function v2Cowork(name) {
    if (!CMP || !CAFE || document.querySelector('.nwv2-cowork')) return;
    var host = document.querySelector('.left-column .div-block-80');
    if (!host) return;
    nearbyPlus().then(function (d) {
      var list = d && d.cowork;
      if (!Array.isArray(list) || !list.length || document.querySelector('.nwv2-cowork')) return;
      var nm = String(name || '').replace(/\s+/g, ' ').trim();
      var sec = document.createElement('section');
      sec.className = 'nwv2-sec nwv2-cowork';
      sec.setAttribute('aria-label', 'Coworking spaces nearby');
      var h = '<h2>' + esc(nm && nm.length < 40 ? 'Coworking spaces near ' + nm : 'Coworking spaces nearby') + '</h2><div class="nwv2-near">';
      list.forEach(function (s) { h += nearCardHtml(s, 'this cafe'); });
      sec.innerHTML = h + '</div>';
      var am = document.querySelector('.left-column .nwv2-amen-row');
      if (am && am.parentNode) am.parentNode.insertBefore(sec, am.nextSibling); else host.appendChild(sec);
      sec.addEventListener('click', function (e) {
        var a = e.target.closest && e.target.closest('a.nwv2-card');
        if (a) track('nearby_click', { slug: SLUG, to: a.getAttribute('data-slug'), kind: 'cowork' });
      });
      track('cowork_row_shown', { slug: SLUG, n: list.length });
      nearPics(sec);
    }).catch(function () {});
  }

  // ------------------------------------------- new page, step 2 (preview)
  // "What do you need?": a day pass, a desk for the month, an office, a
  // meeting room, and for how many people. Only the prices that match
  // are shown; the button says what is being asked ("Request an office
  // for 4") and opens the request with that price and team size filled
  // in. A team total is shown only when the space's own words say the
  // price is per person. Only what the space itself lists is offered.
  var NEEDS = [
    ['day', 'A day pass', 'a day pass', 'day passes'],
    ['desk', 'A desk for the month', 'a desk', 'monthly desks'],
    ['office', 'An office for my team', 'an office', 'private offices'],
    ['room', 'A meeting room', 'a meeting room', 'meeting rooms']
  ];
  function needOfKind(cat, period) {
    if (cat === 'meeting_room') return 'room';
    if (cat === 'private_office') return 'office';
    if (cat !== 'coworking') return null;
    return period === 'month' || period === 'year' ? 'desk' : 'day';
  }
  function needItems(need) {
    var out = [];
    if (!data) return out;
    data.groups.forEach(function (g) {
      g.items.forEach(function (it) { if (needOfKind(it.cat, it.period) === need) out.push(it); });
    });
    // Priced first, lowest first; "Price on request" after.
    return out.sort(function (a, b) {
      if ((a.amount == null) !== (b.amount == null)) return a.amount == null ? 1 : -1;
      return (a.amount || 0) - (b.amount || 0);
    });
  }
  var TICK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
  function bucket(n) { return n <= 1 ? 'Just me' : n === 2 ? '2' : n <= 5 ? '3 to 5' : n <= 10 ? '6 to 10' : 'More than 10'; }

  function v2Picker() {
    if (!data || !data.groups.length || document.querySelector('.nwv2-pick')) return;
    var host = document.querySelector('.left-column .div-block-80');
    if (!host) return;
    var first = null;
    NEEDS.forEach(function (n) { if (!first && needItems(n[0]).length) first = n[0]; });
    if (!first) return;
    // The first need's prices show straight away and every option has
    // its own Request button: one tap asks about that exact option
    // (Jonathan, 18 Dec 2026). From 10 to 18 Dec nothing was chosen and
    // a request took three taps; presses fell from 1.9% to 0.4% of
    // visits and no request was sent. No option is ever picked for the
    // visitor (10 Dec: "a selection needs to be made").
    V2.need = first; V2.err = '';
    var box = document.createElement('section');
    box.className = 'nwv2-pick';
    box.id = 'nwv2-pick';
    box.setAttribute('aria-label', 'What do you need?');
    host.insertBefore(box, host.firstChild);
    boxWatch(box, 'prices');
    document.body.classList.add('nwv2-haspick');
    var have = NEEDS.filter(function (n) { return needItems(n[0]).length > 0; });
    if (have.length === 1) V2.need = have[0][0];
    var bar = document.querySelector('.nwp-bar');

    var state = function () {
      var def = NEEDS.filter(function (n) { return n[0] === V2.need; })[0];
      var items = V2.need ? needItems(V2.need) : [];
      var many = V2.people > 1;
      var cta = 'Send a request';
      if (items.length && def) {
        cta = V2.need === 'desk' && many ? 'Request desks for ' + V2.people
          : 'Request ' + def[2] + (many ? ' for ' + V2.people : '');
      }
      var sel = items.filter(function (it) { return String(it.id) === String(V2.sel); })[0] || (items.length === 1 ? items[0] : null);
      return { def: def, items: items, many: many, cta: cta, sel: sel };
    };
    var draw = function (focusKey) {
      var st = state(), h = '<h2>What do you need?</h2><div class="nwv2-needs' + (V2.err && !V2.need ? ' nwv2-bad' : '') + '" role="group" aria-label="What do you need?">';
      // Only what this space itself offers: its page never points a
      // visitor to another space (Jonathan, 26 Nov 2026: an owner whose
      // page advertises other spaces would be rightly annoyed).
      have.forEach(function (n) {
        h += '<button type="button" data-need="' + n[0] + '" data-k="need-' + n[0] + '" aria-pressed="' + (n[0] === V2.need) + '">' + esc(n[1]) + '</button>';
      });
      h += '</div><div class="nwv2-ppl"><span id="nwv2-ppl-l">How many people?</span><div role="group" aria-labelledby="nwv2-ppl-l">' +
        '<button type="button" data-step="-1" data-k="less" aria-label="Fewer people"' + (V2.people <= 1 ? ' disabled' : '') + '>&minus;</button>' +
        '<b aria-live="polite">' + V2.people + '</b>' +
        '<button type="button" data-step="1" data-k="more" aria-label="More people"' + (V2.people >= 50 ? ' disabled' : '') + '>+</button></div></div>';
      h += '<div class="nwv2-res' + (V2.err && V2.need && !st.sel ? ' nwv2-bad' : '') + '">';
      if (!V2.need) h += '<p class="nwv2-hint0">Choose what you need to see the prices.</p>';
      if (st.items.length) {
        st.items.slice(0, 3).forEach(function (it) {
          // Name and price share the first line (the price drops under
          // the name when both do not fit); the description gets the
          // full width below. Only the amount itself is bold (Jonathan,
          // 26 Nov 2026: the two narrow columns looked cluttered).
          var pm = /^(from\s+)?([^\s\d]*\d[\d,.]*)(.*)$/i.exec(it.priceText || '');
          var ph = pm ? esc(pm[1] || '') + '<b>' + esc(pm[2]) + '</b>' + esc(pm[3]) : esc(it.priceText || '');
          if (it.perPerson && it.amount != null) ph += ' per person';
          var body = '<span class="nwv2-it-top"><b>' + esc(it.name) + '</b><span class="nwv2-pr">' + ph + '</span></span>' +
            (it.note ? '<span class="nwv2-note">' + esc(it.note) + '</span>' : '');
          // With more than one option each row can be picked, so the
          // request names the one the visitor wants (Jonathan, 26 Nov
          // 2026). The cheapest starts picked.
          h += '<div class="nwv2-it nwv2-row"><div class="nwv2-body">' + body + '</div>' +
            '<button type="button" class="nwv2-rq" data-req="' + esc(it.id) + '" data-k="rq-' + esc(it.id) + '" aria-label="Request ' + esc(it.name) + '">Request</button></div>';
        });
        if (st.items.length > 3) h += '<a class="nwv2-all" href="#prices">See all ' + st.items.length + ' options</a>';
        // The total: only from a price the space gives per person (a
        // desk is for one person by its nature).
        var low = st.items[0];
        if (st.many && low.amount != null && (low.perPerson || V2.need === 'desk') && (low.period === 'month' || low.period === 'day')) {
          var tot = money(low.amount * V2.people, low.currency, '') + (/\+\s*vat/i.test(low.label) ? ' + VAT' : '');
          h += '<p class="nwv2-tot">For ' + V2.people + ' people: from ' + esc(tot) + (low.period === 'month' ? ' a month' : ' a day') +
            ', based on the price per person. ' + esc(data.space) + ' confirms the exact offer.</p>';
        }
      }
      h += '</div>' + (V2.err ? '<p class="nwv2-err" role="alert">' + esc(V2.err) + '</p>' : '') +
        (st.items.length ? '' : '<button type="button" class="nwv2-go" data-k="go">' + esc(st.cta) + '</button>') +
        // Three short lines, left aligned, each with a small tick
        // (Jonathan, 26 Nov 2026: the centred paragraph looked poor).
        '<ul class="nwv2-sure"><li>' + TICK + 'Free, with no obligation</li><li>' + TICK + esc(data.space) + ' replies to you by email</li>' +
        (data.checked ? '<li>' + TICK + 'Prices from their own website, ' + esc(data.checked) + '</li>' : '') + '</ul>';
      box.innerHTML = h;
      if (bar) bar.innerHTML = '<b>' + (st.items.length ? 'See prices and request' : esc(st.cta)) + '</b>';
      if (focusKey) {
        var el = box.querySelector('[data-k="' + focusKey + '"]');
        if (el && !el.disabled) { try { el.focus({ preventScroll: true }); } catch (e) { el.focus(); } }
      }
    };
    // The phone bar and the computer top bar bring the visitor to the
    // box, with focus on the first Request button.
    V2.go = function (from) {
      var st = state();
      if (st.items.length) {
        track('picker_to_box', { slug: SLUG, need: V2.need, from: from || 'box' });
        try { box.scrollIntoView({ block: 'center', behavior: REDUCED ? 'auto' : 'smooth' }); } catch (e) { box.scrollIntoView(); }
        box.classList.remove('nwv2-flash'); void box.offsetWidth; box.classList.add('nwv2-flash');
        var rq = box.querySelector('.nwv2-rq');
        if (rq) { try { rq.focus({ preventScroll: true }); } catch (e) {} }
        return;
      }
      if (!V2.need || (st.items.length > 1 && !st.sel)) {
        V2.err = !V2.need ? 'Choose what you need first.' : 'Choose one of the options above.';
        track('picker_unchosen', { slug: SLUG, need: V2.need || 'none', from: from || 'box' });
        draw(!V2.need ? (have[0] ? 'need-' + have[0][0] : null) : (st.items[0] ? 'it-' + st.items[0].id : null));
        if (from === 'bar') { try { box.scrollIntoView({ block: 'center', behavior: REDUCED ? 'auto' : 'smooth' }); } catch (e) { box.scrollIntoView(); } }
        return;
      }
      track('picker_request', { slug: SLUG, need: V2.need, people: V2.people, from: from || 'box', matched: st.items.length > 0 });
      if (!st.items.length) {
        var top = document.querySelector('.left-column .buttons-wrapper .research-button');
        if (top) (top.querySelector('#research-button-wrapper') || top).click();
        return;
      }
      openSheet((st.sel || st.items[0]).id, 'go');
      // The team size chosen here is carried into the request.
      S.people = bucket(V2.people); S.peopleN = V2.people;
      render();
    };
    box.addEventListener('click', function (e) {
      var t = e.target.closest ? e.target.closest('button,a') : null;
      if (!t) return;
      if (t.hasAttribute('data-need')) {
        V2.need = t.getAttribute('data-need');
        V2.sel = null; V2.err = '';
        track('picker_need', { slug: SLUG, need: V2.need });
        draw('need-' + V2.need);
      } else if (t.hasAttribute('data-step')) {
        var up = t.getAttribute('data-step') === '1';
        V2.people = Math.max(1, Math.min(50, V2.people + (up ? 1 : -1)));
        draw(up ? (V2.people >= 50 ? 'less' : 'more') : (V2.people <= 1 ? 'more' : 'less'));
      } else if (t.hasAttribute('data-item')) {
        V2.sel = t.getAttribute('data-item'); V2.err = '';
        track('picker_item', { slug: SLUG, need: V2.need, item: V2.sel });
        draw('it-' + V2.sel);
      } else if (t.hasAttribute('data-req')) {
        var id = t.getAttribute('data-req');
        V2.sel = id; V2.err = '';
        var rst = state();
        track('picker_request', { slug: SLUG, need: V2.need, item: id, people: V2.people, from: 'row', matched: true,
          row: rst.items.map(function (x) { return String(x.id); }).indexOf(String(id)) + 1 });
        openSheet(id, 'go');
        // The team size chosen here is carried into the request.
        S.people = bucket(V2.people); S.peopleN = V2.people;
        render();
      } else if (t.classList.contains('nwv2-go')) {
        V2.go('box');
      }
    });
    draw();
    // On a phone the bar at the bottom shows whenever the box's own
    // button is off screen, and says the same thing.
    if (bar && window.IntersectionObserver) {
      new IntersectionObserver(function (es) {
        var e = es[es.length - 1];
        var go = box.querySelector('.nwv2-go');
        bar.classList.toggle('on', !e.isIntersecting);
        if (!go) return;
      }, { threshold: 0 }).observe(box);
    }
  }

  function v2Nearby() {
    if (document.querySelector('.nwv2-nearby')) return;
    var host = document.querySelector('.left-column .div-block-80');
    if (!host) return;
    (CMP && !COLIVE ? nearbyPlus().then(function (d) { return (d && d.same) || []; }) : nearbyList()).then(function (list) {
      if (!Array.isArray(list) || !list.length || document.querySelector('.nwv2-nearby')) return;
      var sec = document.createElement('section');
      sec.className = 'nwv2-sec nwv2-nearby';
      sec.setAttribute('aria-label', 'Other spaces nearby');
      // The list is the nearest spaces of the same kind, and some sit in
      // the next area along, so the heading names no area (21 Dec 2026).
      var h = '<h2>' + (COLIVE ? 'Places to work nearby' : CAFE ? 'More cafes nearby' : 'More coworking spaces nearby') + '</h2><div class="nwv2-near">';
      list.forEach(function (s) {
        if (CMP) { h += nearCardHtml(s, COLIVE ? 'this home' : 'this space'); return; }
        var m = Number(s.metres);
        // The distance says what it is measured from (Jonathan, 26 Nov
        // 2026: "is that in context of the listing page? unclear").
        var away = isFinite(m) ? (m < 1000 ? Math.max(50, Math.round(m / 10) * 10) + ' m' : (m / 1000).toFixed(1).replace(/\.0$/, '') + ' km') + ' from this space' : '';
        var rate = s.rating ? '<span class="nwv2-rate"><i aria-hidden="true">\u2605</i> ' + esc(String(s.rating)) + (s.reviews ? ' (' + esc(String(s.reviews)) + ')' : '') + ' on Google</span>' : '';
        var price = nearPrice(s.prices);
        h += '<a class="nwv2-card" href="/coworking/' + esc(s.slug) + '" data-slug="' + esc(s.slug) + '">' +
          '<div class="nwv2-pic" aria-hidden="true"></div><div class="nwv2-tx"><b>' + esc(s.name) + '</b>' +
          rate + (away ? '<span>' + esc(away) + '</span>' : '') + (price ? '<span class="nwv2-cp">' + esc(price) + '</span>' : '') + '</div></a>';
      });
      sec.innerHTML = h + '</div>';
      var how = host.querySelector('.nwv2-how');
      if (how) host.insertBefore(sec, how.nextSibling); else host.appendChild(sec);
      if (V2.place) V2.place();
      sec.addEventListener('click', function (e) {
        var a = e.target.closest && e.target.closest('a.nwv2-card');
        if (a) track('nearby_click', { slug: SLUG, to: a.getAttribute('data-slug') });
      });
      // Each card's photo is that page's own share picture, fetched only
      // when the section comes near the screen.
      if (CMP) { nearPics(sec); return; }
      var load = function () {
        [].slice.call(sec.querySelectorAll('a.nwv2-card')).forEach(function (a) {
          fetch('/coworking/' + a.getAttribute('data-slug')).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
            var mm = /<meta[^>]+property="og:image"[^>]+content="([^"]+)"/i.exec(t || '') ||
              /<meta[^>]+content="([^"]+)"[^>]+property="og:image"/i.exec(t || '');
            if (mm && /^https:\/\//i.test(mm[1])) a.querySelector('.nwv2-pic').style.backgroundImage = 'url("' + mm[1].replace(/"/g, '%22') + '")';
          }).catch(function () {});
        });
      };
      if (window.IntersectionObserver) {
        var io = new IntersectionObserver(function (es) {
          if (es.some(function (x) { return x.isIntersecting; })) { io.disconnect(); load(); }
        }, { rootMargin: '600px 0px' });
        io.observe(sec);
      } else load();
    }).catch(function () {});
  }

  function v2Claim() {
    if (document.querySelector('.nwv2-claim')) return;
    var host = document.querySelector('.left-column .div-block-80');
    // On a page with an owner Webflow hides all three, so the link must be
    // one it shows: claimed pages asked to be claimed (found 1 Jan 2027).
    var link = [].slice.call(document.querySelectorAll('.claim-banner a[href], .claim-line a[href], .claim-line-sidebar a[href]')).filter(function (a) { return !a.closest('.w-condition-invisible'); })[0];
    if (!host || !link) return;
    var p = document.createElement('p');
    p.className = 'nwv2-claim';
    // Jonathan, 16 Dec 2026: a way to reach us for an owner who does
    // not want to claim (one who wanted the page gone found only the
    // chat on About Us). "Send us a message" opens the chat.
    p.innerHTML = 'Own or manage this ' + (COLIVE ? 'home' : 'space') + '? <a href="' + esc(link.getAttribute('href')) +
      '">Claim it for free</a> or <a href="https://www.nomadwise.io/about-us" class="nwv2-msg">send us a message</a>';
    p.querySelector('.nwv2-msg').addEventListener('click', function (e) {
      if (typeof window.nwChatOpen !== 'function') return;
      e.preventDefault();
      window.nwChatOpen();
    });
    host.appendChild(p);
  }

  // "Rooms to stay here" on a coworking page and "Work here too" on a
  // coliving one: the same business's other page (Jonathan, 24 Dec 2026).
  // Only when both pages are live, so it never points at nothing.
  function v2Twin(kind, t) {
    if (!t || !/^\/(coliving|coworking)\/[a-z0-9-]+$/.test(t.u || '') || document.querySelector('.nwv2-twin')) return;
    var pick = document.querySelector('.nwv2-pick'), host = document.querySelector('.left-column .div-block-80');
    if (!pick && !host) return;
    var stay = kind === 'stay', cur = { EUR: '\u20ac', GBP: '\u00a3', USD: 'US$' }[t.c] || (t.c || '') + ' ';
    var price = stay && t.p ? 'From ' + cur + Number(t.p).toLocaleString('en-GB') + (t.per === '4 weeks' ? ' for 4 weeks' : ' a ' + (t.per || 'month')) : '';
    var box = document.createElement('div');
    box.className = 'nwv2-twin';
    box.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="' +
      (stay ? 'M3 7v11M3 14h18v4M21 14v-2a3 3 0 0 0-3-3h-7v5M7 10.5m-1.5 0a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0-3 0' : 'M4 5h16a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1zM2 20h20') + '"/></svg><div><b>' +
      (stay ? 'Rooms to stay here' : 'Work here too') + '</b>' +
      (stay ? (price ? esc(price) : 'Private rooms in a shared home') : (t.t === 'cafe' ? 'It is a cafe to work from as well.' : 'It is a coworking space as well.')) +
      '<br><a href="' + esc(t.u) + '">' + (stay ? 'See the rooms' : t.t === 'cafe' ? 'See the cafe page' : 'See the coworking page') + '</a></div>';
    box.querySelector('a').addEventListener('click', function () { track('twin_page_click', { slug: SLUG, to: kind }); });
    if (pick) pick.parentNode.insertBefore(box, pick.nextSibling); else host.insertBefore(box, host.firstChild);
  }

  // ------------------------------------------- new page, step 3 (preview)
  // Photos as a grid with "Show all N photos", the tags as a "What's
  // here" list, and on a computer the "What do you need?" box fixed on
  // the right while the page scrolls.
  function v2Amen() {
    var box = document.querySelector('.left-column .modal-filtertag-div');
    if (!box || box.classList.contains('nwv2-amen')) return;
    var tags = [].slice.call(box.querySelectorAll('.modal-filtertag-tag')).filter(function (t) {
      return !t.classList.contains('w-condition-invisible') && t.style.display !== 'none';
    });
    // With no tags at all, the lone "Add a tag" box is left out too.
    if (!tags.length) { box.style.display = 'none'; return; }
    box.classList.add('nwv2-amen');
    var h = document.createElement('h2');
    h.className = 'nwv2-h';
    h.textContent = 'What’s here';
    box.parentNode.insertBefore(h, box);
    // "Add a tag" is something a visitor can do, not something the space
    // has, so it leaves the list and sits as a quiet link in a row of
    // its own under it, beside the button (Jonathan, 26 Nov 2026: "a
    // bit close and out of place").
    var row = document.createElement('div');
    row.className = 'nwv2-amen-row';
    box.parentNode.insertBefore(row, box.nextSibling);
    var add = box.querySelector('.modal-filtertag-tag-empty');
    if (add) row.appendChild(add);
    // As tags they are compact, so all of them show and there is no
    // "Show all" button (26 Nov 2026).
    box.classList.add('all');
    row.classList.add('all');
  }

  // ------------------------------------------------- WiFi (migration 396)
  // The space's WiFi speed with who tested it and when, and a "Test the
  // WiFi" button (Jonathan, 9 Dec 2026, option B). The visitor stands in
  // the space on its WiFi; the page measures the download speed itself
  // from nomadmaps.io and the browser's location shows it was done
  // there. A test that passes goes on the page at once, with the first
  // name given and the month. The location itself is not kept, only
  // how far away it was.
  var WIFI = null;
  var WIFI_IC = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12.55a11 11 0 0 1 14.08 0"/><path d="M1.42 9a16 16 0 0 1 21.16 0"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><path d="M12 20h.01"/></svg>';
  function wifiLoad() {
    if (WIFI || !SLUG) return;
    WIFI = fetch(URL_ + '/rest/v1/rpc/page_wifi', {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_slug: SLUG })
    }).then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
  }
  function wifiMonth(d) {
    var m = /^(\d{4})-(\d{2})/.exec(String(d || ''));
    if (!m) return '';
    return ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][Number(m[2]) - 1] + ' ' + m[1];
  }
  // Download speed, measured for 10 seconds after a short warm-up, on
  // four downloads at once, stopping early after 40 MB.
  function wifiMeasure(onTick) {
    return new Promise(function (res, rej) {
      var SRC = 'https://nomadmaps.io/speedtest.bin', CAP = 40 * 1048576, WIN = 10000;
      var total = 0, t0 = 0, done = false, ctl = [], began = Date.now(), iv = null;
      var finish = function () {
        if (done) return;
        done = true;
        clearInterval(iv);
        ctl.forEach(function (c) { try { c.abort(); } catch (e) {} });
        var secs = t0 ? (Date.now() - t0) / 1000 : 0;
        if (!t0 || secs < 0.25 || total < 150000) rej(new Error('test')); else res(total * 8 / secs / 1e6);
      };
      var stream = function () {
        if (done) return;
        var c = window.AbortController ? new AbortController() : null;
        if (c) ctl.push(c);
        fetch(SRC + '?cb=' + Date.now() + '' + Math.floor(Math.random() * 1e6), { cache: 'no-store', signal: c ? c.signal : undefined })
          .then(function (r) {
            if (!r.ok || !r.body || !r.body.getReader) throw new Error('read');
            var rd = r.body.getReader();
            var pump = function () {
              return rd.read().then(function (x) {
                if (done) { try { rd.cancel(); } catch (e) {} return; }
                if (x.done) { stream(); return; }
                if (t0) total += x.value.length;
                if (total >= CAP) { finish(); return; }
                return pump();
              });
            };
            return pump();
          })
          .catch(function () {});
      };
      for (var i = 0; i < 4; i++) stream();
      iv = setInterval(function () {
        var now = Date.now();
        if (!t0 && now - began >= 1500) t0 = now;
        if (t0) {
          var el = now - t0;
          if (onTick) onTick(Math.min(1, el / WIN), Math.max(0, Math.ceil((WIN - el) / 1000)));
          if (el >= WIN) finish();
        } else if (onTick) onTick(0, 10);
      }, 200);
      setTimeout(function () { if (!done) { if (t0) finish(); else { done = true; clearInterval(iv); rej(new Error('test')); } } }, 25000);
    });
  }
  function wifiLocate() {
    return new Promise(function (res) {
      if (!navigator.geolocation) { res(null); return; }
      navigator.geolocation.getCurrentPosition(function (p) {
        res({ lat: p.coords.latitude, lng: p.coords.longitude, acc: p.coords.accuracy });
      }, function () { res(null); }, { enableHighAccuracy: true, timeout: 15000, maximumAge: 60000 });
    });
  }
  function v2Wifi(name) {
    if (!WIFI || document.querySelector('.nwv2-wifi')) return;
    // In sentences the name before " - " or " | " ("NODE Bali" for
    // "NODE Bali - Coliving & Coworking Space").
    var short = function (n) {
      n = String(n || '').trim();
      var c = n.split(/\s+[-|\u2013\u2014]\s+/)[0];
      return c.length >= 3 ? c : n;
    };
    var space = name && name !== 'this space' ? short(name) : '';
    var css = document.createElement('style');
    css.textContent = [
      '.nwv2-wifi{display:flex;align-items:center;justify-content:space-between;gap:16px;border:1px solid #E5E7EB;border-radius:8px;padding:16px 18px;margin:24px 0 0}',
      '.nwv2-wifi .nwv2-wl{display:flex;align-items:center;gap:14px;min-width:0}',
      '.nwv2-wifi .nwv2-wi{flex:0 0 40px;width:40px;height:40px;border-radius:8px;background:#FFF1F2;color:#FF444F;display:flex;align-items:center;justify-content:center}',
      '.nwv2-wifi .nwv2-wi svg{width:22px;height:22px}',
      '.nwv2-wifi .nwv2-wn{font:700 22px/1.2 Roboto,sans-serif;color:#2C2C2C}',
      '.nwv2-wifi .nwv2-wn.s{font-size:17px}',
      '.nwv2-wifi .nwv2-ws{margin-top:2px;font:400 14px/1.4 Roboto,sans-serif;color:#5E6670}',
      '.nwv2-wbtn{flex:none;border:0;border-radius:8px;background:#FF444F;color:#fff;font:500 15px/1 Roboto,sans-serif;padding:12px 16px;cursor:pointer;white-space:nowrap}',
      '.nwv2-wbtn:hover{background:#E63B45}',
      '.nwv2-wbtn.g{background:#fff;color:#2C2C2C;border:1px solid #D1D5DB}',
      '.nwv2-wbtn.g:hover{background:#fff;color:#FF444F;border-color:#FF444F}',
      '.nwv2-wbtn[disabled]{opacity:.6;cursor:default}',
      '@media (max-width:520px){.nwv2-wifi{flex-wrap:wrap}.nwv2-wifi .nwv2-wbtn{width:100%;min-height:46px}}',
      '.nwv2-wov{position:fixed;inset:0;z-index:2147483000;background:rgba(17,24,39,.45);display:flex;align-items:center;justify-content:center;padding:16px}',
      '.nwv2-wp{position:relative;width:100%;max-width:380px;background:#fff;border-radius:8px;box-shadow:0 10px 30px rgba(0,0,0,.18);padding:24px;font-family:Roboto,sans-serif;color:#2C2C2C}',
      '.nwv2-wp h3{margin:0 28px 8px 0;font:700 19px/1.3 Roboto,sans-serif;color:#2C2C2C}',
      '.nwv2-wp p{margin:0 0 14px;font-size:15px;line-height:1.5;color:#444B53}',
      '.nwv2-wp label{display:block;margin:0 0 6px;font-size:13px;color:#5E6670}',
      '.nwv2-wp input{display:block;width:100%;box-sizing:border-box;border:1px solid #D1D5DB;border-radius:8px;padding:11px 12px;font:15px Roboto,sans-serif;color:#2C2C2C;margin:0 0 16px}',
      '.nwv2-wp .nwv2-wbtn{width:100%;min-height:46px}',
      '.nwv2-wp .nwv2-wx{position:absolute;top:14px;right:14px;width:32px;height:32px;border:0;background:none;border-radius:8px;cursor:pointer;color:#5E6670;font-size:22px;line-height:32px}',
      '.nwv2-wp .nwv2-wx:hover{color:#FF444F}',
      '.nwv2-wp .nwv2-wsm{margin:12px 0 0;font-size:13px;line-height:1.45;color:#7A828C}',
      '.nwv2-wp label.nwv2-wck{display:flex;gap:10px;align-items:flex-start;border:1px solid #E5E7EB;border-radius:8px;padding:12px;margin:0 0 16px;font-size:15px;line-height:1.4;color:#2C2C2C;cursor:pointer}',
      '.nwv2-wp label.nwv2-wck input{display:block;width:18px;height:18px;margin:1px 0 0;padding:0;border:0;flex:none;accent-color:#FF444F}',
      '.nwv2-wp label.nwv2-wck.on{border-color:#FF444F;background:#FFF1F2}',
      '.nwv2-wp .nwv2-wbtn[disabled]{opacity:.45}',
      '.nwv2-wp .nwv2-wbar{height:8px;background:#F3F4F6;border-radius:8px;overflow:hidden;margin:16px 0 8px}',
      '.nwv2-wp .nwv2-wbar i{display:block;height:100%;width:0;background:#FF444F;border-radius:8px;transition:width .2s linear}',
      '.nwv2-wp .nwv2-wk{font-size:13px;color:#7A828C}',
      '.nwv2-wp .nwv2-wr{font:700 34px/1.15 Roboto,sans-serif;color:#2C2C2C;margin:2px 0 4px}',
      '.nwv2-wp .nwv2-wm{display:flex;gap:9px;align-items:flex-start;background:#F9FAFB;border-radius:8px;padding:11px 12px;margin:10px 0 16px;font-size:14px;line-height:1.45;color:#444B53}',
      '.nwv2-wp .nwv2-wm svg{flex:0 0 16px;width:16px;height:16px;margin-top:2px;color:#16A34A}',
      '.nwv2-wp .nwv2-wm.n svg{color:#9CA3AF}'
    ].join('');
    document.head.appendChild(css);

    var host = document.querySelector('.left-column .nwv2-amen');
    var before = host && host.previousElementSibling && host.previousElementSibling.classList.contains('nwv2-h') ? host.previousElementSibling : host;
    if (!before) before = document.querySelector('.left-column .modal-filtertag-div');
    var box = null;
    var draw = function (w) {
      if (!space) space = short((w && w.space) || spaceName());
      var mb = w && w.mbps ? Number(w.mbps) : 0;
      if (mb && V2.addWifi) V2.addWifi(mb);
      if (!box) return;
      var sub, btn;
      if (mb && w.at) {
        var who = w.src === 'visitor' && w.by ? ' by ' + esc(w.by) : (w.src === 'owner' ? ' by its owner' : '');
        sub = 'Tested at ' + esc(space) + who + ', ' + esc(wifiMonth(w.at));
        btn = '<button type="button" class="nwv2-wbtn g">Test it yourself</button>';
      } else if (mb) {
        sub = 'Been here lately? Check it’s still right.';
        btn = '<button type="button" class="nwv2-wbtn g">Test it yourself</button>';
      } else {
        sub = 'Working at ' + esc(space) + '? Test it in 15 seconds and it goes on this page.';
        btn = '<button type="button" class="nwv2-wbtn">Test the WiFi</button>';
      }
      box.style.display = '';
      box.innerHTML = '<div class="nwv2-wl"><div class="nwv2-wi">' + WIFI_IC + '</div><div>' +
        (mb ? '<div class="nwv2-wn">' + mb + ' Mbps</div>' : '<div class="nwv2-wn s">No WiFi speed yet</div>') +
        '<div class="nwv2-ws">' + sub + '</div></div></div>' + btn;
      box.querySelector('button').addEventListener('click', open);
    };
    var view = null;
    var shut = function () {
      if (!view) return;
      view.parentNode.removeChild(view);
      view = null;
      document.documentElement.classList.remove('nwv2-lock');
      document.removeEventListener('keydown', onKey);
    };
    var onKey = function (e) { if (e.key === 'Escape' && view && !view.busy) shut(); };
    var panel = function (html) {
      if (!view) return null;
      var p = view.querySelector('.nwv2-wp');
      p.innerHTML = '<button type="button" class="nwv2-wx" aria-label="Close">×</button>' + html;
      p.querySelector('.nwv2-wx').addEventListener('click', function () { if (!view.busy) shut(); });
      return p;
    };
    var PIN = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/></svg>';
    var TICK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6L9 17l-5-5"/></svg>';
    var say = function (title, msg, again) {
      var p = panel('<h3>' + esc(title) + '</h3><div class="nwv2-wm n">' + PIN + '<span>' + msg + '</span></div>' +
        (again ? '<button type="button" class="nwv2-wbtn" data-w="again">Try again</button>' : '<button type="button" class="nwv2-wbtn g" data-w="close">Close</button>'));
      if (!p) return;
      var b = p.querySelector('[data-w]');
      b.addEventListener('click', function () { if (b.getAttribute('data-w') === 'again') ask(); else shut(); });
    };
    var ask = function () {
      var nm = '';
      try { nm = localStorage.getItem('nw_wifi_name') || ''; } catch (e) {}
      var p = panel('<h3>Test the WiFi at ' + esc(space) + '</h3>' +
        // A tick box before Start (Jonathan, 23 Dec 2026, after testing
        // Paludan Bog & Cafe on his phone's mobile data by mistake).
        '<p>This measures ' + esc(space) + '’s WiFi, so join it first. A test on mobile data can’t go on the page. It takes about 15 seconds, and your browser will ask for your location to check you’re there.</p>' +
        '<label for="nwv2-wname">Your first name (shown with the result)</label>' +
        '<input id="nwv2-wname" type="text" maxlength="20" autocomplete="given-name" value="' + esc(nm) + '">' +
        '<label class="nwv2-wck"><input type="checkbox" data-w="on"><span>I’m connected to ' + esc(space) + '’s WiFi</span></label>' +
        '<button type="button" class="nwv2-wbtn" data-w="go" disabled>Start the test</button>' +
        '<p class="nwv2-wsm">We don’t keep your location, only how far you were from ' + esc(space) + '.</p>');
      if (!p) return;
      var ck = p.querySelector('[data-w="on"]'), go = p.querySelector('[data-w="go"]');
      ck.addEventListener('change', function () {
        go.disabled = !ck.checked;
        ck.parentNode.classList.toggle('on', ck.checked);
      });
      go.addEventListener('click', function () {
        if (!ck.checked) return;
        var who = String(p.querySelector('#nwv2-wname').value || '').trim();
        try { if (who) localStorage.setItem('nw_wifi_name', who); } catch (e) {}
        run(who);
      });
    };
    var run = function (who) {
      var conn = navigator.connection || navigator.mozConnection || navigator.webkitConnection;
      var ctype = conn && conn.type ? String(conn.type) : '';
      if (ctype === 'cellular') {
        track('wifi_test_result', { slug: SLUG, verdict: 'mobile_data' });
        say('You’re on mobile data', 'Connect to ' + esc(space) + '’s WiFi and try again, so the test measures the WiFi.', true);
        return;
      }
      view.busy = true;
      var p = panel('<h3>Checking you’re at ' + esc(space) + '…</h3><p>Allow your location when your browser asks.</p>');
      wifiLocate().then(function (loc) {
        if (!view) return;
        if (!loc) {
          view.busy = false;
          track('wifi_test_result', { slug: SLUG, verdict: 'no_location' });
          say('We need your location', 'Your location is how we check the test was done at ' + esc(space) + '. Allow location for this page in your browser and try again.', true);
          return;
        }
        p = panel('<h3>Testing the WiFi…</h3><p>Stay on ' + esc(space) + '’s WiFi until it finishes.</p>' +
          '<div class="nwv2-wbar"><i></i></div><div class="nwv2-wk">Warming up</div>');
        var bar = p.querySelector('.nwv2-wbar i'), lab = p.querySelector('.nwv2-wk');
        wifiMeasure(function (f, left) {
          bar.style.width = Math.round(f * 100) + '%';
          if (f > 0) lab.textContent = 'Measuring, ' + left + ' second' + (left === 1 ? '' : 's') + ' left';
        }).then(function (mbps) {
          if (!view) return null;
          return fetch(URL_ + '/rest/v1/rpc/page_wifi_test', {
            method: 'POST',
            headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
            body: JSON.stringify({ p_slug: SLUG, p_mbps: Math.round(mbps * 10) / 10, p_lat: loc.lat, p_lng: loc.lng,
              p_accuracy: loc.acc, p_connection: ctype || null, p_name: who || null })
          }).then(function (r) {
            return r.json().then(function (j) { if (!r.ok) throw new Error((j && j.message) || 'save'); return j; });
          }).then(function (j) { done(j, mbps); });
        }).catch(function (e) {
          if (!view) return;
          view.busy = false;
          var m = e && e.message && !/^(test|read|save)$/.test(e.message) && e.message.length < 140 ? esc(e.message) : 'The test didn’t finish. Check you’re connected to ' + esc(space) + '’s WiFi and try again.';
          track('wifi_test_result', { slug: SLUG, verdict: 'failed' });
          say('That didn’t work', m, true);
        });
      });
    };
    var done = function (j, mbps) {
      if (!view) return;
      view.busy = false;
      var mb = j && j.mbps ? j.mbps : Math.round(mbps);
      var v = j && j.verdict;
      track('wifi_test_result', { slug: SLUG, verdict: v || 'unknown', mbps: mb });
      var msg, ok = v === 'at_space';
      if (ok) {
        msg = 'Tested at ' + esc(space) + '. It’s on this page now' + (j.by ? ', with your name. Thank you, ' + esc(j.by) + '.' : '. Thank you.');
        draw({ mbps: mb, at: j.at, by: j.by, src: 'visitor' });
      } else if (v === 'too_far') {
        var km = j.distance_m >= 1000 ? (Math.round(j.distance_m / 100) / 10) + ' km' : Math.round(j.distance_m) + ' m';
        msg = 'You seem to be ' + km + ' from ' + esc(space) + ', so this can’t go on the page. Try again when you’re there, on its WiFi.';
      } else if (v === 'rough_location') {
        msg = 'Your location wasn’t precise enough to check you’re at ' + esc(space) + ', so this can’t go on the page. Turn on precise location and try again.';
      } else if (v === 'mobile_data') {
        msg = 'You seem to be on mobile data, so this can’t go on the page. Connect to ' + esc(space) + '’s WiFi and try again.';
      } else {
        msg = 'We can’t check ' + esc(space) + '’s location yet, so this can’t go on the page.';
      }
      var p = panel('<div class="nwv2-wk">' + (ok ? esc(space) + '’s WiFi' : 'Your WiFi') + '</div><div class="nwv2-wr">' + mb + ' Mbps</div>' +
        '<div class="nwv2-wm' + (ok ? '' : ' n') + '">' + (ok ? TICK : PIN) + '<span>' + msg + '</span></div>' +
        '<button type="button" class="nwv2-wbtn' + (ok ? '' : ' g') + '" data-w="close">' + (ok ? 'Done' : 'Close') + '</button>');
      if (p) p.querySelector('[data-w]').addEventListener('click', shut);
    };
    var open = function () {
      if (view) return;
      track('wifi_test_open', { slug: SLUG });
      view = document.createElement('div');
      view.className = 'nwv2-wov';
      view.innerHTML = '<div class="nwv2-wp" role="dialog" aria-modal="true" aria-label="Test the WiFi"></div>';
      view.addEventListener('click', function (e) { if (e.target === view && !view.busy) shut(); });
      document.body.appendChild(view);
      document.documentElement.classList.add('nwv2-lock');
      document.addEventListener('keydown', onKey);
      ask();
    };
    if (before && before.parentNode) {
      box = document.createElement('div');
      box.className = 'nwv2-wifi';
      box.style.display = 'none';
      before.parentNode.insertBefore(box, before);
    }
    // Drawn once the speed is known, so the box does not change under
    // the reader's eyes.
    WIFI.then(function (w) { draw(w || null); });
  }

  // "Popular with people working on laptops" under a cafe's name
  // (Jonathan, 17 Dec 2026; migration 412). Only where page_wifi says
  // we have shown people work there; soft grey, like the facts below.
  function v2WorkLine() {
    if (!WIFI) return;
    WIFI.then(function (w) {
      if (!w || w.work !== true || document.querySelector('.nwv2-work')) return;
      var h1 = document.querySelector('h1');
      if (!h1 || !h1.parentNode) return;
      var d = document.createElement('div');
      d.className = 'nwv2-work';
      d.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="#FF444F" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4" y="5" width="16" height="11" rx="2"/><path d="M2 19h20"/></svg><span>Popular with people working on laptops</span>';
      h1.parentNode.insertBefore(d, h1.nextSibling);
    });
  }

  // An owner's photos 6 to 10 (migration 415): Webflow's Images entry
  // holds five, so the rest are read here and added to the viewer.
  var MORE = null;
  function moreLoad() {
    if (MORE || !SLUG) return;
    MORE = fetch(URL_ + '/rest/v1/rpc/page_more_photos', {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_slug: SLUG })
    }).then(function (r) { return r.ok ? r.json() : []; }).catch(function () { return []; });
  }

  function v2Photos(space) {
    if (document.querySelector('.nwv2-all-ph, .nwv2-ph, .nwv2-dg')) return;
    var list = [], small = [], seen = {};
    [].slice.call(document.querySelectorAll('.gallery__component img.gallery__image, .image-div-mobile .w-slide img, [data-cl=photos] > img')).forEach(function (im) {
      var s = im.getAttribute('src') || '';
      if (!/^https:\/\//i.test(s) || seen[s]) return;
      if (im.classList.contains('w-dyn-bind-empty') || (im.closest && im.closest('.w-condition-invisible'))) return;
      seen[s] = 1;
      list.push(s);
      // The size the browser already fetched for the page's own slider.
      small.push(im.currentSrc && im.complete && im.naturalWidth ? im.currentSrc : s);
    });
    if (!list.length) return;
    var n = Math.min(list.length, 3);
    var name = space || 'this space';
    var view = null, last = null;
    var shut = function () {
      if (!view) return;
      try { track('photos_close', { slug: SLUG, seen: Object.keys(view._seen || {}).length, of: list.length }); } catch (e) {}
      view.parentNode.removeChild(view);
      view = null;
      document.documentElement.classList.remove('nwv2-lock');
      document.removeEventListener('keydown', onKey);
      if (last && last.focus) { try { last.focus({ preventScroll: true }); } catch (e) {} }
    };
    var close = function () {
      // Opening added a step to the browser's history, so the phone's
      // back button closes the photos; closing by hand takes it back.
      if (history.state && history.state.nwv2 === 'photos') history.back(); else shut();
    };
    var onKey = function (e) {
      if (e.key === 'Escape') close();
      else if (view && view._go && e.key === 'ArrowRight') { e.preventDefault(); view._go(1); }
      else if (view && view._go && e.key === 'ArrowLeft') { e.preventDefault(); view._go(-1); }
    };
    window.addEventListener('popstate', shut);
    // One photo at a time, swiped sideways (Jonathan, 10 Dec 2026: the
    // long list drew 28 swipes in a fortnight that did nothing), with the
    // space and a request button along the bottom.
    var open = function (at, from) {
      if (view) return;
      last = document.activeElement;
      var N = list.length, idx = Math.max(0, Math.min(N - 1, at || 0)), seen = {}, swiped = false;
      var wideV = !!(window.matchMedia && window.matchMedia('(min-width:768px)').matches);
      var g0 = null;
      if (data && data.groups) data.groups.forEach(function (g) { if (!g0 && g.price && /\d/.test(g.price)) g0 = g; });
      var priceLine = g0 ? g0.title + ' from ' + g0.price + (g0.per || '') : '';
      var dirA = CAFE ? (V2.dir || '') : '';
      if (CAFE && !dirA) { var da = document.querySelector('a[href*="google.com/maps"], a[href*="maps.app.goo.gl"]'); if (da) dirA = da.getAttribute('href') || ''; }
      var hasReq = !CAFE && !!document.querySelector('.nwv2-pick .nwv2-go, .nwv2-pick .nwv2-rq, .left-column .buttons-wrapper .research-button');
      // With a price list the visitor has not said what they want yet, so
      // the button takes them to "What do you need?" rather than opening a
      // request for a product they did not pick (Jonathan, 10 Dec 2026).
      var pickBox = document.querySelector('.nwv2-pick .nwv2-needs') ? document.querySelector('.nwv2-pick') : null;
      view = document.createElement('div');
      view.className = 'nwv2-view nwv2-dark';
      view.setAttribute('role', 'dialog');
      view.setAttribute('aria-modal', 'true');
      view.setAttribute('aria-label', 'Photos of ' + name);
      var h = '<div class="nwv2-vt"><b><span class="nwv2-vn">' + esc(space || '') + '</span><span class="nwv2-vc"></span></b>' +
        '<button type="button" class="nwv2-vx" aria-label="Close photos">' +
        '<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/></svg></button></div>' +
        '<div class="nwv2-vs"><div class="nwv2-vtrack" tabindex="-1">';
      list.forEach(function (src, i) {
        h += '<div class="nwv2-vslide"><img src="' + esc(src) + '" alt="' + esc(name) + ', photo ' + (i + 1) + ' of ' + N + '" loading="' + (Math.abs(i - idx) <= 1 ? 'eager' : 'lazy') + '" draggable="false"></div>';
      });
      h += '</div>' + (N > 1 ? '<button type="button" class="nwv2-va p" aria-label="Previous photo">&#8249;</button><button type="button" class="nwv2-va n" aria-label="Next photo">&#8250;</button>' : '') + '</div>';
      if (N > 1 && N <= 15) { h += '<div class="nwv2-vd" aria-hidden="true">'; for (var d = 0; d < N; d++) h += '<i></i>'; h += '</div>'; }
      if (N > 1 && !wideV) h += '<div class="nwv2-vh">Swipe for more photos</div>';
      if (N > 1 && wideV) {
        h += '<div class="nwv2-vth">';
        list.forEach(function (src, i) { h += '<button type="button" data-i="' + i + '" aria-label="Photo ' + (i + 1) + '" style="background-image:url(&quot;' + esc(src) + '&quot;)"></button>'; });
        h += '</div>';
      }
      if (hasReq || dirA) {
        h += '<div class="nwv2-vbar"><div class="nwv2-vbt"><small>' + esc(space || '') + '</small>' + (priceLine && !CAFE ? '<b>' + esc(priceLine) + '</b>' : '') + '</div>' +
          (CAFE ? '<a class="nwv2-vgo" href="' + esc(dirA) + '" target="_blank" rel="noopener">Get directions</a>' : '<button type="button" class="nwv2-vgo">' + (pickBox ? 'See prices and request' : 'Send a request') + '</button>') + '</div>';
      }
      view.innerHTML = h;
      document.body.appendChild(view);
      document.documentElement.classList.add('nwv2-lock');
      var strack = view.querySelector('.nwv2-vtrack');
      var count = view.querySelector('.nwv2-vc');
      var dots = view.querySelectorAll('.nwv2-vd i'), thumbs = view.querySelectorAll('.nwv2-vth button');
      var hint = view.querySelector('.nwv2-vh');
      var show = function () {
        count.textContent = (space ? ' · ' : '') + (idx + 1) + ' of ' + N;
        [].forEach.call(dots, function (x, i) { x.classList.toggle('on', i === idx); });
        [].forEach.call(thumbs, function (x, i) { x.classList.toggle('on', i === idx); });
        var pb = view.querySelector('.nwv2-va.p'), nb = view.querySelector('.nwv2-va.n');
        if (pb) pb.disabled = idx === 0;
        if (nb) nb.disabled = idx === N - 1;
        seen[idx] = 1;
      };
      var go = function (i, smooth) {
        idx = Math.max(0, Math.min(N - 1, i));
        strack.scrollTo({ left: idx * strack.clientWidth, behavior: smooth && !REDUCED ? 'smooth' : 'auto' });
        show();
      };
      var st = 0;
      strack.addEventListener('scroll', function () {
        clearTimeout(st);
        st = setTimeout(function () {
          var i = Math.round(strack.scrollLeft / Math.max(1, strack.clientWidth));
          if (i !== idx) { idx = i; show(); if (!swiped) { swiped = true; if (hint) hint.classList.add('gone'); } }
        }, 60);
      }, { passive: true });
      // A tap on the left or right quarter of the photo moves one step.
      strack.addEventListener('click', function (e) {
        var r = strack.getBoundingClientRect(), x = e.clientX - r.left;
        if (x < r.width * 0.25) go(idx - 1, true); else if (x > r.width * 0.75) go(idx + 1, true);
      });
      view.addEventListener('click', function (e) {
        var t = e.target.closest ? e.target.closest('button') : null;
        if (!t) return;
        if (t.classList.contains('nwv2-vx')) close();
        else if (t.classList.contains('nwv2-va')) go(idx + (t.classList.contains('n') ? 1 : -1), true);
        else if (t.hasAttribute('data-i')) go(Number(t.getAttribute('data-i')), true);
        else if (t.classList.contains('nwv2-vgo')) {
          track('photos_request', { slug: SLUG, photo: idx + 1, of: N, to: pickBox ? 'prices' : 'form' });
          close();
          var tries = 0;
          setTimeout(function after() {
            // Wait until the viewer is really gone (closing goes through the
            // browser's back step), or the page cannot scroll yet.
            if ((view || document.documentElement.classList.contains('nwv2-lock')) && tries++ < 20) { setTimeout(after, 50); return; }
            if (pickBox) {
              try { pickBox.scrollIntoView({ block: 'center', behavior: REDUCED ? 'auto' : 'smooth' }); } catch (e) { pickBox.scrollIntoView(); }
              pickBox.classList.remove('nwv2-flash'); void pickBox.offsetWidth; pickBox.classList.add('nwv2-flash');
              var first = pickBox.querySelector('.nwv2-rq') || pickBox.querySelector('.nwv2-needs button');
              if (first) { try { first.focus({ preventScroll: true }); } catch (e) {} }
              return;
            }
            var b = document.querySelector('.nwv2-pick .nwv2-go');
            if (b) b.click();
            else { var top = document.querySelector('.left-column .buttons-wrapper .research-button'); if (top) (top.querySelector('#research-button-wrapper') || top).click(); }
          }, 150);
        }
      });
      var ga = view.querySelector('a.nwv2-vgo');
      if (ga) ga.addEventListener('click', function () { track('directions_tap', { slug: SLUG, from: 'photos' }); });
      document.addEventListener('keydown', onKey);
      try { history.pushState({ nwv2: 'photos' }, ''); } catch (e) {}
      var xb = view.querySelector('.nwv2-vx');
      try { xb.focus({ preventScroll: true }); } catch (e) { xb.focus(); }
      view._go = function (dlt) { go(idx + dlt, true); };
      requestAnimationFrame(function () { go(idx, false); });
      view._seen = seen;
      track('photos_open', { slug: SLUG, from: from, count: N });
    };
    var label = 'Show all ' + list.length + ' photos';
    // Computer: the page's own grid, with the button on it.
    var grid = document.querySelector('.gallery__component');
    if (grid && list.length > 1) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'nwv2-all-ph';
      b.textContent = label;
      b.addEventListener('click', function () { open(0, 'button'); });
      grid.appendChild(b);
      grid.addEventListener('click', function (e) {
        var a = e.target.closest && e.target.closest('a.w-lightbox');
        if (!a) return;
        e.preventDefault();
        e.stopPropagation();
        var im = a.querySelector('img'), at = im ? list.indexOf(im.getAttribute('src')) : 0;
        open(at < 0 ? 0 : at, 'grid');
      }, true);
    }
    // Computer, when Webflow's grid is not shown (fewer than five
    // photos): our own grid over the slider's place.
    var host = (grid && grid.parentElement) || document.querySelector('.div-block-212');
    var gridOff = !grid || grid.classList.contains('w-condition-invisible');
    if (host && gridOff && (host.querySelector('.w-slider') || host.getAttribute('data-cl') === 'photos')) {
      var dg = document.createElement('div');
      dg.className = 'nwv2-dg n' + n;
      var dh = '';
      for (var j = 0; j < n; j++) {
        dh += '<button type="button" class="t" data-i="' + j + '" aria-label="' + esc(name) + ', photo ' + (j + 1) + ' of ' + list.length +
          '" style="background-image:url(&quot;' + esc(list[j]) + '&quot;)"></button>';
      }
      dg.innerHTML = dh + (list.length > 1 ? '<button type="button" class="nwv2-all-ph" data-i="0">' + label + '</button>' : '');
      dg.addEventListener('click', function (e) {
        var t = e.target.closest && e.target.closest('button');
        if (t) open(Number(t.getAttribute('data-i')) || 0, 'grid');
      });
      host.insertBefore(dg, host.firstChild);
      document.body.classList.add('nwv2-hasdg');
    }
    // Phone: three photos in one row instead of the slider.
    var mob = document.querySelector('.image-div-mobile');
    if (mob) {
      var g = document.createElement('div');
      g.className = 'nwv2-ph n' + n;
      var hh = '';
      for (var i = 0; i < n; i++) {
        hh += '<button type="button" class="t" data-i="' + i + '" aria-label="' + esc(name) + ', photo ' + (i + 1) + ' of ' + list.length +
          '" style="background-image:url(&quot;' + esc(small[i]) + '&quot;)"></button>';
      }
      g.innerHTML = hh + (list.length > 1 ? '<button type="button" class="nwv2-all-ph" data-i="0" aria-label="' + label + '">' +
        list.length + ' photos</button>' : '');
      g.addEventListener('click', function (e) {
        var t = e.target.closest && e.target.closest('button');
        if (t) open(Number(t.getAttribute('data-i')) || 0, 'phone');
      });
      mob.appendChild(g);
      document.body.classList.add('nwv2-hasph');
    }
    // An owner's photos 6 to 10 join the list, and the buttons say so.
    if (MORE) MORE.then(function (more) {
      var added = 0;
      (Array.isArray(more) ? more : []).forEach(function (u) {
        u = String(u || '');
        if (!/^https:\/\//i.test(u) || seen[u]) return;
        seen[u] = 1;
        list.push(u);
        added++;
      });
      if (!added) return;
      var lab = 'Show all ' + list.length + ' photos';
      [].forEach.call(document.querySelectorAll('.nwv2-all-ph'), function (b) {
        if (b.hasAttribute('aria-label')) { b.setAttribute('aria-label', lab); b.textContent = list.length + ' photos'; }
        else b.textContent = lab;
      });
    });
    // The main photos are cut from the middle, as the control centre
    // shows them (Jonathan, 15 Dec 2026, Living On Air Kertasari: the
    // top cut and zoom for tall photos left only the roof of a photo
    // whose person sat at the bottom). v2TallPhotos (11 Dec, for NODE
    // Bali's posters) is no longer called; the prices box keeps its own
    // top cut for posters.
  }

  // A tall photo in a wide box was cut from its middle. Owners' posters
  // (the room on top, words underneath: NODE Bali, 11 Dec 2026) lost
  // the room and kept half the words. A photo clearly taller than wide
  // is now cut from the top. The full viewer shows it whole as before.
  function v2TallPhotos(list) {
    var tall = function (w, h) { return w > 0 && h > w * 1.15; };
    // On a narrower computer screen the photo boxes are closer to
    // square, and the top cut alone still let the words in (checked at
    // 1024 wide, 11 Dec 2026). A tall photo shows its top 62% at most:
    // it is brought closer in, by up to 1.3 times, until that holds.
    var zoomFor = function (el, w, h) {
      var r = el.getBoundingClientRect();
      if (!r.width || !r.height) return 1;
      var f = (r.height / r.width) / (h / w);
      return f > 0.62 ? Math.min(1.3, f / 0.62) : 1;
    };
    var fits = [];
    var fitAll = function () { fits.forEach(function (fn) { try { fn(); } catch (e) {} }); };
    [].slice.call(document.querySelectorAll('.gallery__component img.gallery__image')).forEach(function (im) {
      var mark = function () {
        if (!tall(im.naturalWidth, im.naturalHeight)) return;
        im.classList.add('nwv2-tall');
        var fit = function () {
          var z = zoomFor((im.closest && im.closest('.gallery-popup__image-wrapper')) || im.parentElement || im, im.naturalWidth, im.naturalHeight);
          im.style.transformOrigin = 'center top';
          im.style.transform = z > 1.01 ? 'scale(' + z.toFixed(3) + ')' : '';
        };
        fits.push(fit);
        fit();
      };
      if (im.complete && im.naturalWidth) mark(); else im.addEventListener('load', mark);
    });
    [].slice.call(document.querySelectorAll('.nwv2-dg button.t, .nwv2-ph button.t')).forEach(function (b) {
      var u = list[Number(b.getAttribute('data-i')) || 0];
      if (!u) return;
      var probe = new Image();
      probe.onload = function () {
        if (!tall(probe.naturalWidth, probe.naturalHeight)) return;
        b.classList.add('tall');
        // The phone row has its own fixed rule; this is the computer grid.
        if (!b.closest || !b.closest('.nwv2-dg')) return;
        var fit = function () {
          var z = zoomFor(b, probe.naturalWidth, probe.naturalHeight);
          b.style.backgroundSize = z > 1.01 ? (z * 100).toFixed(1) + '% auto' : '';
        };
        fits.push(fit);
        fit();
      };
      probe.src = u;
    });
    var fitT = 0;
    window.addEventListener('resize', function () {
      clearTimeout(fitT);
      fitT = setTimeout(fitAll, 150);
    });
  }

  // Computer: the box moves to the right-hand column and stays in view
  // while the page scrolls; the week of hours it replaces there moves
  // into the page, and "Also in <area>" runs the full width underneath.
  // The phone map is loaded lazily by the browser, so jumping to the hours
  // with "See all hours" landed on an empty white block where the map was
  // still to come (Jonathan, 26 Nov 2026). It now starts loading well
  // before it scrolls into view, and shows as a grey block until it has.
  function v2MapSoon() {
    var f = document.querySelector('.map-div-mobile iframe');
    if (!f || f.getAttribute('data-nwv2')) return;
    f.setAttribute('data-nwv2', '1');
    var go = function () {
      if (f.getAttribute('loading') !== 'lazy') return;
      f.setAttribute('loading', 'eager');
      var src = f.getAttribute('src');
      if (src) f.setAttribute('src', src);
    };
    V2.map = go;
    if (!window.IntersectionObserver) { go(); return; }
    var io = new IntersectionObserver(function (es) {
      if (es[es.length - 1].isIntersecting) { io.disconnect(); go(); }
    }, { rootMargin: '1200px 0px' });
    io.observe(f.parentNode);
  }

  function v2Wide() {
    var side = document.querySelector('.listings-5th-col.directory');
    var wrapper = document.querySelector('.listing-wrapper');
    var host = document.querySelector('.left-column .div-block-80');
    var pick = document.querySelector('.nwv2-pick');
    if (!side || !wrapper || !host || !pick || !window.matchMedia || document.querySelector('.nwv2-stick')) return;
    if (side.parentNode !== wrapper) return;
    var stick = document.createElement('div');
    stick.className = 'nwv2-stick';
    var inner = document.createElement('div');
    inner.className = 'nwv2-stick-in';
    stick.appendChild(inner);
    side.insertBefore(stick, side.firstChild);
    // The hours card and the two round links, into the page.
    var card = document.createElement('div');
    card.className = 'nwv2-hrs-card';
    card.id = 'nwv2-hours';
    [].slice.call(side.children).forEach(function (c) {
      if (!c.classList || !c.classList.contains('place_wrapper')) return;
      // A week with no hours in it is not shown as an empty box
      // (Jonathan, 26 Nov 2026, Living On Air Kertasari).
      var week = c.querySelector('.wifi-openinghours-quickstack-5th');
      if (week) {
        var cells = week.querySelectorAll('.w-layout-cell'), any = false;
        for (var i = 1; i < cells.length && i < 14; i += 2) {
          if (/\d|closed|open/i.test(cells[i].textContent || '')) any = true;
        }
        if (!any) { c.style.display = 'none'; return; }
      }
      card.appendChild(c);
    });
    var before = host.querySelector('section.nwp') || host.querySelector('.nwv2-how');
    if (card.children.length) { if (before) host.insertBefore(card, before); else host.appendChild(card); }
    // The map, small, with the address and directions under it.
    var map = host.querySelector('.map-div-main'), mapHome = null, mapCard = null;
    var mapLeft = !host.querySelector('section.nwp');
    var mapH = document.createElement('h2');
    mapH.className = 'nwv2-h nwv2-map-h';
    mapH.textContent = 'Where it is';
    if (map && map.parentNode === host) {
      mapHome = document.createComment('map');
      host.insertBefore(mapHome, map);
      mapCard = document.createElement('div');
      mapCard.className = 'nwv2-mapcard';
      var foot = document.createElement('div');
      foot.className = 'nwv2-mapfoot';
      foot.innerHTML = (V2.addr ? '<span>' + esc(V2.addr) + '</span>' : '') +
        (V2.dir ? '<a class="nwv2-btn2" href="' + esc(V2.dir) + '" target="_blank" rel="noopener">Get directions</a>' : '');
      if (foot.children.length) mapCard.appendChild(foot);
      foot.addEventListener('click', function (e) {
        if (e.target.closest && e.target.closest('a')) track('directions_tap', { slug: SLUG, from: 'mapcard' });
      });
      // The week of hours and the space's website live in the same card
      // as the map, as plain rows, instead of a separate box and two
      // round icons (Jonathan, 26 Nov 2026: "the opening hours looks
      // misplaced, needs to be integrated better").
      var wk = card.querySelector('.wifi-openinghours-quickstack-5th');
      var wc = wk ? wk.querySelectorAll('.w-layout-cell') : [];
      if (wc.length >= 14) {
        var rows = '';
        for (var d = 0; d < 7; d++) {
          var dn = String(wc[d * 2].textContent || '').replace(/\s+/g, ' ').trim();
          var dv = String(wc[d * 2 + 1].textContent || '').replace(/\s+/g, ' ').trim();
          if (dn && dv) rows += '<div class="r"><span>' + esc(dn) + '</span><span>' + esc(dv) + '</span></div>';
        }
        if (rows) {
          var hb = document.createElement('div');
          hb.className = 'nwv2-hrs';
          hb.innerHTML = '<b class="h">Opening hours</b>' + rows;
          mapCard.appendChild(hb);
        }
      }
      var site = card.querySelector('.modal-link-circles-container-5th a[href]');
      var sh = site ? String(site.getAttribute('href') || '') : '';
      if (/^https?:\/\//i.test(sh) && !MAPS.test(sh)) {
        var host2 = '';
        try { host2 = new URL(sh).hostname.replace(/^www\./i, ''); } catch (e) {}
        if (host2) {
          var sa = document.createElement('a');
          sa.className = 'nwv2-site';
          sa.href = sh;
          sa.target = '_blank';
          sa.rel = site.getAttribute('rel') || 'noopener';
          sa.innerHTML = '<span>' + esc(host2) + '</span><span aria-hidden="true">\u2197</span>';
          sa.setAttribute('aria-label', 'Website of this space, ' + host2);
          sa.addEventListener('click', function () { track('website_tap', { slug: SLUG, from: 'infocard' }); });
          mapCard.appendChild(sa);
        }
      }
      document.body.classList.add('nwv2-info');
    }
    // The name and fact lines run the full width above the two columns
    // (Jonathan, 26 Nov 2026: "the photos might not be big enough"; the
    // main one was 324px wide on a laptop).
    var lc = document.querySelector('.left-column');
    var top = lc ? lc.querySelector('.div-block-136') : null;
    var topHome = top ? top.parentNode : null;
    var head = null;
    if (top && topHome) {
      head = document.createElement('div');
      head.className = 'nwv2-head';
    }
    // The banners stay where they are, in the side column under the
    // card (Jonathan, 26 Nov 2026: "absolutely no" to a row of banners
    // in the page).
    document.body.classList.add('nwv2-wide');
    var mq = window.matchMedia('(min-width:992px)');
    // The SafetyWing banner: the site's own square one below 992px, the
    // wide one at the full width of this column from 992px up.
    var SW_WIDE = 'https://cdn.prod.website-files.com/64b6780f84d27e4bfd91f2d6/6b082a12e4cbe2034361b684_0002-1992240321205237671.jpeg';
    // Ubigi's new wide banner (740 x 420, from Simon, 17 Dec 2026), live for
    // every visitor since 17 Dec 2026 (Jonathan: "Ubigi on"). ...?ubigi=0
    // shows the page without it in that tab.
    try {
      if ((function () { try { var q = /[?&]ubigi=([01])(?:&|$)/.exec(location.search); if (q) sessionStorage.setItem('nw_ubigi', q[1]); return sessionStorage.getItem('nw_ubigi') !== '0'; } catch (e) { return true; } })()) {
        var ubImg = side.querySelector('.w-dyn-item a[href*="ubigi"] img');
        var ubItem = ubImg && ubImg.closest ? ubImg.closest('.w-dyn-item') : null;
        if (ubItem) {
          document.body.classList.add('nw-ubigi');
          ubItem.classList.add('nwv2-ubwide');
          ubImg.removeAttribute('srcset'); ubImg.removeAttribute('sizes');
          ubImg.setAttribute('src', 'https://cdn.prod.website-files.com/64b6780f84d27e4bfd91f236/6b23d0ab0090032126fb316c_Ubigi_summer_740x420.png');
          ubImg.setAttribute('alt', 'Ubigi: one eSIM for 200+ destinations');
        }
      }
    } catch (e) {}
    var swImg = side.querySelector('.w-dyn-item a[href*="safetywing.com"] img');
    var swItem = swImg && swImg.closest ? swImg.closest('.w-dyn-item') : null;
    var swOld = swImg ? { src: swImg.getAttribute('src'), srcset: swImg.getAttribute('srcset'), sizes: swImg.getAttribute('sizes') } : null;
    var swSet = function (wide) {
      if (!swImg || !swItem) return;
      if (wide === swItem.classList.contains('nwv2-widead')) return;
      swItem.classList.toggle('nwv2-widead', wide);
      if (wide) {
        swImg.removeAttribute('srcset');
        swImg.removeAttribute('sizes');
        swImg.setAttribute('src', SW_WIDE);
      } else {
        if (swOld.srcset) swImg.setAttribute('srcset', swOld.srcset);
        if (swOld.sizes) swImg.setAttribute('sizes', swOld.sizes);
        swImg.setAttribute('src', swOld.src);
      }
    };
    var place = function () {
      var near = document.querySelector('.nwv2-nearby');
      var claim = document.querySelector('.nwv2-claim');
      swSet(mq.matches);
      if (mq.matches) {
        if (pick.parentNode !== inner) inner.insertBefore(pick, inner.firstChild);
        if (claim && claim.parentNode !== inner) inner.appendChild(claim);
        if (near && near.parentNode !== wrapper) wrapper.appendChild(near);
        if (head) {
          if (head.parentNode !== wrapper) wrapper.insertBefore(head, wrapper.firstChild);
          if (top.parentNode !== head) head.appendChild(top);
        }
        var after = stick;
        if (mapCard) {
          if (mapCard.parentNode !== side) side.insertBefore(mapCard, after.nextSibling);
          if (mapLeft) {
            // A page with no price list is short on the left, so its map
            // stays in the page, wide, under the photos and tags, and
            // the card on the right keeps the address and the hours
            // (Jonathan, 26 Nov 2026: "theres a bit of a gap here").
            if (!map.classList.contains('nwv2-mapwide')) {
              map.classList.add('nwv2-mapwide');
              var row = host.querySelector('.nwv2-amen-row');
              var at = row && row.parentNode === host ? row.nextSibling : host.firstChild;
              host.insertBefore(mapH, at);
              host.insertBefore(map, mapH.nextSibling);
            }
          } else if (map.parentNode !== mapCard) mapCard.insertBefore(map, mapCard.firstChild);
          after = mapCard;
        }
      } else {
        if (mapCard && (map.parentNode !== host || map.classList.contains('nwv2-mapwide'))) {
          map.classList.remove('nwv2-mapwide');
          if (mapH.parentNode) mapH.parentNode.removeChild(mapH);
          host.insertBefore(map, mapHome);
          if (mapCard.parentNode) mapCard.parentNode.removeChild(mapCard);
        }

        if (head && top.parentNode !== topHome) {
          topHome.insertBefore(top, topHome.firstChild);
          if (head.parentNode) head.parentNode.removeChild(head);
        }
        if (pick.parentNode !== host) host.insertBefore(pick, host.firstChild);
        if (claim && claim.parentNode !== host) host.appendChild(claim);
        if (near && near.parentNode !== host) {
          var how = host.querySelector('.nwv2-how');
          if (how) host.insertBefore(near, how.nextSibling); else host.appendChild(near);
        }
      }
    };
    V2.place = function () { place(); if (V2.fit) V2.fit(); };
    V2.place();
    if (mq.addEventListener) mq.addEventListener('change', V2.place); else if (mq.addListener) mq.addListener(V2.place);
    if (!pick.classList.contains('nwv2-cafebox')) v2TopBar(pick, wrapper);
  }

  // The request follows the visitor down the page on a computer: when
  // the box is out of view, a slim bar under the menu shows the space,
  // the price for what is picked and the same button (Jonathan, 26 Nov
  // 2026: map and hours beside the photos, and the request still
  // following down the page).
  function v2TopBar(pick, wrapper) {
    if (document.querySelector('.nwv2-topbar') || !window.IntersectionObserver) return;
    var h1 = document.querySelector('.div-block-136 h1');
    var name = data && data.space !== 'this space' ? data.space : (h1 ? String(h1.textContent || '').replace(/\s+/g, ' ').trim() : '');
    var bar = document.createElement('div');
    bar.className = 'nwv2-topbar';
    bar.innerHTML = '<div><b class="n">' + esc(name) + '</b><span class="r"><span class="p"></span><button type="button" class="nwv2-go"></button></span></div>';
    document.body.appendChild(bar);
    var btn = bar.querySelector('button'), price = bar.querySelector('.p');
    var sync = function () {
      var go = pick.querySelector('.nwv2-go'), pr = pick.querySelector('.nwv2-pr');
      btn.textContent = go ? go.textContent : (pick.querySelector('.nwv2-rq') ? 'See prices and request' : 'Send a request');
      price.innerHTML = pr ? pr.innerHTML : '';
    };
    sync();
    if (window.MutationObserver) new MutationObserver(sync).observe(pick, { childList: true });
    btn.addEventListener('click', function () {
      var go = pick.querySelector('.nwv2-go');
      track('topbar_request', { slug: SLUG });
      if (go) go.click(); else if (V2.go) V2.go('top');
    });
    // .nwh is the menu since 17 Dec 2026; the old bar around it has no height.
    var nav = document.querySelector('.nwh') || document.querySelector('.w-nav');
    new IntersectionObserver(function (es) {
      var e = es[es.length - 1];
      var on = !e.isIntersecting && e.boundingClientRect.top < 0;
      if (on) {
        // One pixel under the menu's edge, so no sliver of the page shows
        // between the two (Jonathan, 26 Nov 2026).
        bar.style.top = (nav ? Math.floor(nav.getBoundingClientRect().bottom) - 1 : 67) + 'px';
        bar.firstChild.style.maxWidth = Math.round(wrapper.getBoundingClientRect().width) + 'px';
      }
      bar.classList.toggle('on', on);
    }, { threshold: 0 }).observe(pick);
  }

  // A space with no prices on its page still gets the box, so every
  // listing reads the same way: one place to send a request from.
  function v2Ask(space) {
    if (document.querySelector('.nwv2-pick')) return;
    var host = document.querySelector('.left-column .div-block-80');
    var top = document.querySelector('.left-column .buttons-wrapper .research-button');
    if (!host || !top) return;
    var who = space || 'this space';
    var box = document.createElement('section');
    box.className = 'nwv2-pick';
    box.id = 'nwv2-pick';
    box.setAttribute('aria-label', 'Ask for prices');
    box.innerHTML = '<h2>Ask for prices</h2><p class="nwv2-none">We do not have prices for ' + esc(who) +
      ' yet. Send a request, say what you need, and they reply to you by email.</p>' +
      '<button type="button" class="nwv2-go">Send a request</button><ul class="nwv2-sure"><li>' + TICK + 'Free, with no obligation</li><li>' + TICK + 'They reply to you by email</li></ul>';
    host.insertBefore(box, host.firstChild);
    boxWatch(box, 'ask');
    document.body.classList.add('nwv2-haspick');
    box.querySelector('.nwv2-go').addEventListener('click', function () {
      track('picker_request', { slug: SLUG, need: 'ask', people: 1, from: 'box', matched: false });
      (top.querySelector('#research-button-wrapper') || top).click();
    });
  }

  // A space that is not open yet (Jonathan, 30 Dec 2026; migration 475):
  // a notice under its name like "Temporarily closed", and in place of the
  // request box its website and the other spaces in the area. No request,
  // WiFi test, hours or directions until it opens. ...?opening=1 shows it
  // on any page. The same for a place Google has as temporarily closed
  // (migration 476), until Google shows it open; ...?shut=1.
  function v2Opening(space) {
    var top = document.querySelector('.div-block-136'), host = document.querySelector('.left-column .div-block-80');
    if (!top || !host || document.querySelector('.nwv2-pick')) return;
    document.body.classList.add('nwv2-haspick', 'nwv2-opening');
    var who = OPENING.space || space || 'This space', day = longDay(OPENING.on), shut = !!OPENING.shut;
    var css = document.createElement('style');
    css.textContent = '.nwv2-soon{display:flex;align-items:flex-start;gap:10px;width:fit-content;max-width:100%;margin:10px 0 12px;padding:12px 14px;box-sizing:border-box;border:1px solid #F3D28B;border-radius:8px;background:#FFF6E5;color:#4A3200;font:400 15px/1.45 Roboto,sans-serif}' +
      '.nwv2-soon svg{flex:none;margin-top:1px}.nwv2-soon b{display:block;font-weight:700;color:#3A2700}' +
      '.nwv2-openbox a{display:flex;align-items:center;justify-content:center;margin:0;text-align:center;text-decoration:none}' +
      '.nwv2-opening .nwv2-work,.nwv2-opening .nwp-closed,.nwv2-opening .nwv2-hrs,.nwv2-opening .left-column .div-block-77{display:none !important}';
    document.head.appendChild(css);
    var el = document.createElement('div');
    el.className = 'nwv2-soon';
    el.setAttribute('role', 'status');
    el.innerHTML = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#B26B00" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg><div><b>' + (shut ? 'Temporarily closed' : 'Opening soon') + '</b>' +
      (shut ? 'Google shows ' + esc(who) + ' as closed for now.' : esc(who) + (day ? ' opens on ' + day + '.' : ' is not open yet.')) + '</div>';
    var fx = top.querySelector('.nwv2-facts'), h1box = top.querySelector('.div-block-138');
    top.insertBefore(el, fx || (h1box ? h1box.nextSibling : null));
    var site = document.querySelector('.modal-link-circles-container-5th a[href], .modal-link-circles-container a[href]');
    var sh = site ? String(site.getAttribute('href') || '') : '';
    if (!/^https?:\/\//i.test(sh) || MAPS.test(sh)) sh = '';
    var box = document.createElement('section');
    box.className = 'nwv2-pick nwv2-cafebox nwv2-openbox';
    box.id = 'nwv2-pick';
    box.setAttribute('aria-label', shut ? 'Temporarily closed' : 'Opening soon');
    box.innerHTML = '<h2>' + (shut ? (CAFE ? 'Closed for now' : 'Not taking requests for now') : CAFE ? 'Not open yet' : 'Not taking requests yet') + '</h2><p class="nwv2-none">' +
      (shut ? 'Check that ' + esc(who) + ' is open again before you go.' : esc(who) + (day ? ' opens on ' + day : ' opens soon') + '.' + (sh ? ' See its website for news.' : '')) + '</p>' +
      (sh ? '<a class="nwv2-go" href="' + esc(sh) + '" target="_blank" rel="' + esc(site.getAttribute('rel') || 'noopener') + '">Visit website</a>' : '');
    host.insertBefore(box, host.firstChild);
    boxWatch(box, shut ? 'shut' : 'opening');
    if (sh) box.querySelector('.nwv2-go').addEventListener('click', function () { track('website_tap', { slug: SLUG, from: 'openbox' }); });
    nearbyPlus().then(function (d) {
      var a = d && d.area, n = a ? Number(a.more) : 0;
      if (!a || !a.slug || !a.name || !(n > 0)) return;
      var m = document.createElement('a');
      m.className = 'nwv2-btn2';
      m.href = '/locations/' + encodeURIComponent(a.slug) + '?type=' + (CAFE ? 'cafe' : 'coworking');
      m.textContent = 'See ' + n + ' more ' + (CAFE ? 'cafe' : 'space') + (n === 1 ? '' : 's') + ' in ' + a.name;
      m.addEventListener('click', function () { track('compare_link_click', { slug: SLUG, to: a.slug, more: n, from: 'openbox' }); });
      box.appendChild(m);
    });
  }

  // The cafe box (design B, Jonathan, 26 Nov 2026): where a coworking
  // space has its request box, a cafe has "Visit <name>" with what it
  // is, its rating and hours, a red "Get directions" and "Visit
  // website". Everything in it is already on the page; nothing is asked
  // of the visitor.
  function v2Cafe(name) {
    var host = document.querySelector('.left-column .div-block-80');
    if (!host || document.querySelector('.nwv2-pick')) return;
    var h1 = document.querySelector('.div-block-136 h1');
    var full = h1 ? String(h1.textContent || '').replace(/\s+/g, ' ').trim() : '';
    var cut = full.lastIndexOf(' in ');
    var who = name || (cut > 0 ? full.slice(0, cut) : full) || 'this cafe';
    var loc = document.querySelector('.location-div');
    var area = loc ? String(loc.textContent || '').split(',')[0].replace(/\s+/g, ' ').trim() : '';
    var IC = V2.ic || {};
    var site = document.querySelector('.modal-link-circles-container-5th a[href], .modal-link-circles-container a[href]');
    var sh = site ? String(site.getAttribute('href') || '') : '';
    if (!/^https?:\/\//i.test(sh) || MAPS.test(sh)) sh = '';
    var box = document.createElement('section');
    box.className = 'nwv2-pick nwv2-cafebox';
    box.id = 'nwv2-pick';
    box.setAttribute('aria-label', 'Visit ' + who);
    var h = '<h2>Visit ' + esc(who) + '</h2><div class="nwv2-cl">' +
      '<div>' + (IC.t || '') + '<span>Cafe' + (area ? ' in ' + esc(area) : '') + '</span></div>' +
      (V2.rating ? '<div>' + (IC.r || '') + '<span>' + V2.rating + '</span></div>' : '') +
      (V2.hours ? '<div>' + (IC.h || '') + '<span>' + esc(V2.hours) + '</span></div>' : '') +
      (V2.coffee ? '<div>' + (IC.c || '') + '<span>Cappuccino <b>' + esc(V2.coffee) + '</b></span></div>' : '') + '</div>';
    if (V2.dir) h += '<a class="nwv2-go" href="' + esc(V2.dir) + '" target="_blank" rel="noopener" data-c="dir">Get directions</a>';
    if (sh) h += '<a class="nwv2-btn2" href="' + esc(sh) + '" target="_blank" rel="' + esc(site.getAttribute('rel') || 'noopener') + '" data-c="site">Visit website</a>';
    if (!V2.dir && !sh && !V2.rating && !V2.hours) return;
    box.innerHTML = h;
    host.insertBefore(box, host.firstChild);
    boxWatch(box, 'cafe');
    box.addEventListener('click', function (e) {
      var a = e.target.closest ? e.target.closest('a[data-c]') : null;
      if (!a) return;
      track(a.getAttribute('data-c') === 'dir' ? 'directions_tap' : 'website_tap', { slug: SLUG, from: 'cafebox' });
    });
  }

  function v2(raw) {
    try {
      v2Styles();
      // Drawn early for the photos: these rules must still come last.
      var css = document.getElementById('nwv2-css');
      if (css && css.parentNode) css.parentNode.appendChild(css);
      var top = document.querySelector('.div-block-136');
      if (top) top.classList.add('nwv2');
      var page = document.querySelector('.left-column');
      if (page) page.classList.add('nwv2');
      document.body.classList.add('nwv2');
      var name = data && data.space !== 'this space' ? data.space : (raw.space || '');
      // A cafe is somewhere to go and work, not somewhere to send a
      // request (Jonathan, 26 Nov 2026: "there are no prices for these").
      // So a cafe with no prices gets no request box, no "How a request
      // works" and no request bar: the map with a red "Get directions"
      // leads the right-hand column instead. The page says which it is.
      CAFE = !!document.querySelector('.cafe-coworking-wrapper .cafe-type:not(.w-condition-invisible)');
      // The week of hours in the page is headed "Overview" in Webflow;
      // where it shows as it is (pages with no price list, on a phone)
      // it says what it is.
      var hh = document.querySelector('.left-column .div-block-77>.heading-14');
      if (hh && /^\s*overview\s*$/i.test(hh.textContent || '')) hh.textContent = 'Opening hours';
      // A week with no hours in it is not shown as day names with
      // nothing beside them (Jonathan, 3 Dec 2026, Ellipsis in Chiang
      // Mai: Google has no hours for some spaces). The computer layout
      // already leaves it out (Living On Air Kertasari, 26 Nov 2026).
      try {
        var wkGrid = document.querySelector('.left-column .div-block-77 .wifi-openinghours-quickstack');
        if (wkGrid) {
          var wkCells = wkGrid.querySelectorAll('.w-layout-cell'), wkAny = false;
          for (var wi = 1; wi < wkCells.length && wi < 14; wi += 2) {
            if (/\d|closed|open/i.test(wkCells[wi].textContent || '')) wkAny = true;
          }
          if (!wkAny) wkGrid.closest('.div-block-77').style.display = 'none';
        }
      } catch (e) {}
      v2Facts(raw);
      v2Photos(name);
      if (OPENING) v2Opening(name); else v2Picker();
      var plainCafe = CAFE && !document.querySelector('.nwv2-pick');
      if (plainCafe) {
        document.body.classList.add('nwv2-cafe');
        v2Cafe(name);
      } else if (!document.querySelector('.nwv2-pick')) v2Ask(name);
      v2Amen();
      if (!OPENING) v2Wifi(name);
      if (!plainCafe && !OPENING) v2Steps(name);
      v2Nearby();
      v2Compare();
      v2Stay(name);
      v2Cowork(name);
      v2Know();
      v2Claim();
      v2MapSoon();
      v2Wide();
      if (WIFI) WIFI.then(function (w) { v2Twin('stay', w && w.stay); });
      setTimeout(function () { document.body.classList.add('nwv2-chat'); }, 30000);
      track('listing_v2_preview', { slug: SLUG });
    } catch (e) {}
    preShow();
  }

  // The written price list in the description ("Prices at <space>",
  // then one line per price), kept in the page itself so search
  // engines and AI tools can read the prices without running this
  // script (lean prices, 2 Dec 2026). When the price list above is
  // drawn it says the same, so the written one is hidden.
  function hideSummary() {
    var rt = document.querySelector('.modal-more-div .w-richtext');
    if (!rt) return;
    var on = false, left = false;
    [].slice.call(rt.children).forEach(function (el) {
      if (/^H[1-6]$/.test(el.tagName)) on = /^prices at /i.test((el.textContent || '').trim());
      if (on) el.style.display = 'none';
      else if ((el.textContent || '').trim()) left = true;
    });
    if (!left) rt.style.display = 'none';
  }

  // A coliving home (22 Dec 2026): its layout is a file of its own,
  // read only on those pages. ...?coliving=<key> on any listing page
  // shows a home that is not on the site yet, and sends nothing.
  var COLKEY = '';
  try { COLKEY = (new URLSearchParams(location.search).get('coliving') || '').toLowerCase().replace(/[^a-z0-9-]/g, ''); } catch (e) {}
  function coliving(raw) {
    COLIVE = true;
    var s = document.createElement('script');
    s.src = 'https://nomadmaps.io/coliving.js';
    s.onerror = preShow;
    s.onload = function () {
      try {
        window.__nwColiving(raw, { preview: !!COLKEY, slug: SLUG, esc: esc, track: track, money: money, S: S, V2: V2,
          fillForm: fillForm, emailOk: EMAIL_OK, api: URL_, key: KEY, styles: v2Styles, facts: v2Facts, photos: v2Photos, steps: v2Steps,
          nearby: v2Nearby, claim: v2Claim, mapSoon: v2MapSoon, wide: v2Wide, twin: v2Twin });
      } catch (e) {}
      preShow();
    };
    document.head.appendChild(s);
  }

  // The photos before the prices (27 Dec 2026). Since 26 Nov the whole page
  // waited unseen for the price list, with the first photo already loaded:
  // three in four phone visits saw it within 3.8 seconds, 2.4 before. A
  // coworking or cafe page draws its photos straight away; v2() finds them
  // there and goes on with the rest.
  function early() {
    if (!PREVIEW || PRE === null || COLKEY || !/^\/coworking\//.test(location.pathname)) return;
    try {
      CAFE = !!document.querySelector('.cafe-coworking-wrapper .cafe-type:not(.w-condition-invisible)');
      var og = document.querySelector('meta[property="og:title"]');
      v2Styles();
      document.body.classList.add('nwv2');
      v2Photos(((og && og.content) || '').split(':')[0].trim());
      if (document.querySelector('.nwv2-ph')) document.documentElement.classList.add('nwv2-early');
    } catch (e) {}
  }

  function start() {
    if (AREA || FRAMED) return;
    ratingLabel();
    tidyTags();
    realView();
    if (PREVIEW) wifiLoad();
    if (PREVIEW && /^\/coworking\//i.test(location.pathname)) stayNear(); // asked early, so the line does not come in late
    v2WorkLine();
    moreLoad();
    early();
    if (PRE !== null) { clearTimeout(PRE); PRE = setTimeout(preShow, 2500); }
    (ASK || askPrices()).then(function (r) { return r.ok ? r.json() : null; })
      .then(function (raw) {
        if (raw && raw.coliving) { coliving(raw); return; }
        if (raw && !raw.opening && /[?&]opening=1(&|$)/.test(location.search)) raw.opening = {};
        if (raw && !raw.opening && !raw.closed && (raw.shut || /[?&]shut=1(&|$)/.test(location.search))) raw.opening = { space: raw.space, shut: true };
        if (PREVIEW && raw && raw.opening && /^\/coworking\//i.test(location.pathname)) { OPENING = raw.opening; raw.show = false; }
        if (raw && raw.closed) showClosed(raw.closed);
        if (raw && raw.space) SPACE = String(raw.space);
        if (raw && raw.show) {
          SHUT = Array.isArray(raw.closed_days) ? raw.closed_days.map(Number) : [];
          data = shape(raw);
          if (data.groups.length && mount()) { hideSummary(); smallHeading(); jumpLink(); foldHours(); requestBar(); addressLine(raw); fromLink(); sentDemo(); }
        }
        if (PREVIEW) v2(raw || {});
      })
      .catch(function () { preShow(); });
  }
  // Asked for as soon as this file runs, not once the page has settled.
  function askPrices() {
    return fetch(URL_ + '/rest/v1/rpc/page_prices', {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_slug: COLKEY ? 'preview:' + COLKEY : SLUG })
    });
  }
  var ASK = null;
  if (document.readyState === 'loading') {
    if (!AREA && !FRAMED && SLUG) { ASK = askPrices(); ASK.catch(function () {}); }
    document.addEventListener('DOMContentLoaded', start);
  } else start();
})();
