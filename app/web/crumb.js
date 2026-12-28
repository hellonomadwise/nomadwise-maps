// Breadcrumb on nomadwise.io country, region, location and listing pages
// (22 Nov 2026). Loaded by the NomadwiseCrumb site script in Webflow.
//
// Before: every step was a dropdown with no visible arrow, so clicking
// "London" on the Shoreditch page opened a list of English cities instead
// of going to London, and listing pages left out the area.
// Now: every step is a plain link up to its page; only the last step (the
// page you are on) opens a switcher, with a search box when the list is
// long. Listing pages get their area (from Nomad Maps: venues ->
// webflow_locations, both readable by anyone) and end with the space's
// name. The old dropdowns stay in the page, hidden, so nothing else that
// uses them breaks; if anything here fails they simply stay visible.
// Adds BreadcrumbList data for Google.
(function () {
  // The head scripts of the location, region and country templates load this
  // file at once; the site script at the foot of the page asks again.
  if (window.__nwCrumb) return;
  window.__nwCrumb = true;
  // The page stays held until the new design is drawn (Jonathan, 28 Dec
  // 2026: "it initially goes to the webflow old layout, and then flicks to
  // the new design"). The head script's own timer let go after 3 seconds,
  // drawn or not. Nine seconds is only for when something fails.
  function hold() {
    var d = document.documentElement;
    if (!d.classList.contains('nwl-pre')) return;
    clearTimeout(window.__nwlPre);
    window.__nwlPre = setTimeout(function () { d.classList.remove('nwl-pre'); }, 9000);
  }
  // Area, region and country pages sit inside a Webflow form ("Email
  // Form") that holds the filters and the old search box. Enter in that
  // box sent the whole form to hello@ as an email, eleven times so far
  // (Leonie, 21 Dec 2026: "when does this form actually happen?"). It is
  // never sent now. Other forms on the page (the newsletter) are not
  // touched: only a form holding the page's filters is stopped.
  try {
    if (/^\/(locations|region|country)\/[a-z0-9-]+\/?$/i.test(location.pathname || '')) {
      window.addEventListener('submit', function (e) {
        var f = e.target;
        if (f && f.querySelector && f.querySelector('.filters_container, [fs-cmsfilter-field]') &&
            !f.querySelector('input[type=email], input[name=email_address], input[name=email]')) {
          e.preventDefault();
          e.stopImmediatePropagation();
        }
      }, true);
    }
  } catch (eF) {}
  // The new location page (web/locations.js, design D, 1 Dec 2026).
  //
  // NWL_LIVE is the one switch for everyone:
  //   true   every visitor to a /locations/ page gets the new design.
  //          ...?preview=0 shows the old page in that browser (kept
  //          until ...?preview=1 is opened there).
  //   false  the new design is a preview again: only on pages opened
  //          with ?preview=1 (remembered for that browser tab).
  // A small script in the head of the Webflow Locations template
  // ("NomadwiseLocationPre") holds the page unseen for a moment so the
  // old layout never flashes; whenever the new design is not going to
  // be drawn, the hold is taken off here at once. If anything fails
  // the page stays exactly as it was.
  // LIVE FOR EVERYONE from 6 Dec 2026 (Jonathan: "can we get the new
  // locations design live", then "Publish and go live now").
  var NWL_LIVE = true;
  try {
    if (/^\/locations\/[a-z0-9-]+\/?$/i.test(location.pathname || '')) {
      var nwlGo = NWL_LIVE;
      try {
        var pvw = /[?&]preview=([01])(&|$)/.exec(location.search || '');
        if (pvw) {
          if (pvw[1] === '1') { sessionStorage.setItem('nwl_preview', '1'); localStorage.removeItem('nwl_off'); }
          else { sessionStorage.removeItem('nwl_preview'); localStorage.setItem('nwl_off', '1'); }
        }
        nwlGo = NWL_LIVE ? localStorage.getItem('nwl_off') !== '1' : sessionStorage.getItem('nwl_preview') === '1';
      } catch (e2) {}
      var nwlShow = function () {
        try { clearTimeout(window.__nwlPre); document.documentElement.classList.remove('nwl-pre'); } catch (e3) {}
      };
      if (nwlGo) {
        hold();
        window.__nwlLive = NWL_LIVE;
        var me = document.currentScript;
        var from = me && me.src && /crumb\.js/.test(me.src) ? me.src.replace(/crumb\.js.*$/, '') : 'https://nomadmaps.io/';
        var ls = document.createElement('script');
        ls.src = from + 'locations.js';
        ls.async = true;
        ls.onerror = nwlShow;
        document.head.appendChild(ls);
      } else nwlShow();
    }
    // Region pages in the same design (Jonathan, 7 Dec 2026).
    // LIVE FOR EVERYONE from 7 Dec 2026 (Jonathan: "go"). false = preview
    // only (?preview=1). Per browser, ?preview=0 shows the old page until
    // ?preview=1. The head script NomadwiseRegionPre on the Regions
    // template holds the page unseen until the new one is drawn; the hold
    // is taken off here at once when the new design is not going to draw.
    var NWR_LIVE = true;
    if (/^\/region\/[a-z0-9-]+\/?$/i.test(location.pathname || '')) {
      var nwrGo = NWR_LIVE;
      try {
        var pvr = /[?&]preview=([01])(&|$)/.exec(location.search || '');
        if (pvr) {
          if (pvr[1] === '1') { sessionStorage.setItem('nwr_preview', '1'); localStorage.removeItem('nwr_off'); }
          else { sessionStorage.removeItem('nwr_preview'); localStorage.setItem('nwr_off', '1'); }
        }
        nwrGo = NWR_LIVE ? localStorage.getItem('nwr_off') !== '1' : sessionStorage.getItem('nwr_preview') === '1';
      } catch (e5) {}
      var nwrShow = function () {
        try { clearTimeout(window.__nwlPre); document.documentElement.classList.remove('nwl-pre'); } catch (e6) {}
      };
      if (nwrGo) {
        hold();
        window.__nwrLive = NWR_LIVE;
        var me2 = document.currentScript;
        var from2 = me2 && me2.src && /crumb\.js/.test(me2.src) ? me2.src.replace(/crumb\.js.*$/, '') : 'https://nomadmaps.io/';
        var rs = document.createElement('script');
        rs.src = from2 + 'locations.js';
        rs.async = true;
        rs.onerror = nwrShow;
        document.head.appendChild(rs);
      } else nwrShow();
    }
    // Country pages in the same design (Jonathan, 7 Dec 2026).
    // LIVE FOR EVERYONE from 7 Dec 2026 (Jonathan: "Put country pages live
    // please"). false = preview only (?preview=1). Per browser, ?preview=0
    // shows the old page until ?preview=1. The head script
    // NomadwiseCountryPre on the Country template holds the page unseen
    // until the new one is drawn.
    var NWC_LIVE = true;
    if (/^\/country\/[a-z0-9-]+\/?$/i.test(location.pathname || '')) {
      var nwcGo = NWC_LIVE;
      try {
        var pvc = /[?&]preview=([01])(&|$)/.exec(location.search || '');
        if (pvc) {
          if (pvc[1] === '1') { sessionStorage.setItem('nwc_preview', '1'); localStorage.removeItem('nwc_off'); }
          else { sessionStorage.removeItem('nwc_preview'); localStorage.setItem('nwc_off', '1'); }
        }
        nwcGo = NWC_LIVE ? localStorage.getItem('nwc_off') !== '1' : sessionStorage.getItem('nwc_preview') === '1';
      } catch (e7) {}
      var nwcShow = function () {
        try { clearTimeout(window.__nwlPre); document.documentElement.classList.remove('nwl-pre'); } catch (e8) {}
      };
      if (nwcGo) {
        hold();
        window.__nwcLive = NWC_LIVE;
        var me3 = document.currentScript;
        var from3 = me3 && me3.src && /crumb\.js/.test(me3.src) ? me3.src.replace(/crumb\.js.*$/, '') : 'https://nomadmaps.io/';
        var cs3 = document.createElement('script');
        cs3.src = from3 + 'locations.js';
        cs3.async = true;
        cs3.onerror = nwcShow;
        document.head.appendChild(cs3);
      } else nwcShow();
    }
  } catch (e) {
    try { document.documentElement.classList.remove('nwl-pre'); } catch (e4) {}
  }

  var URL_ = '__NW_SUPABASE_URL__';
  var KEY = '__NW_SUPABASE_KEY__';
  var CSS = [
    '.nwbc{font:400 13px/1.4 Roboto,system-ui,sans-serif;color:#5B6470;margin:8px 0;position:relative;z-index:20}',
    '.nwbc ol{list-style:none;margin:0;padding:0;display:flex;flex-wrap:wrap;align-items:center;gap:2px}',
    '.nwbc li{display:flex;align-items:center;margin:0}',
    '.nwbc li[hidden],.nwbc-none[hidden]{display:none!important}',
    '.nwbc a.nwbc-l{display:inline-flex;align-items:center;gap:7px;color:#5B6470;text-decoration:none;padding:6px 8px;border-radius:8px;min-height:32px;box-sizing:border-box}',
    '.nwbc a.nwbc-l:hover{background:#F2F3F5;color:#1F2328}',
    '.nwbc .nwbc-s{color:#A3AAB3;width:14px;height:14px;flex:none}',
    '.nwbc .nwbc-b{display:none;width:14px;height:14px;margin-right:-3px}',
    '.nwbc img.nwbc-f{width:20px;height:15px;border-radius:2px;object-fit:cover;box-shadow:0 0 0 .5px #D5D9DE;display:block;flex:none}',
    '.nwbc .nwbc-c{display:inline-flex;align-items:center;gap:7px;color:#1F2328;font:500 13px/1.4 Roboto,system-ui,sans-serif;padding:5px 10px;border-radius:8px;margin-left:4px;min-height:32px;box-sizing:border-box}',
    '.nwbc button.nwbc-c{border:1px solid #E3E5E8;background:#fff;cursor:pointer}',
    '.nwbc button.nwbc-c:hover,.nwbc button.nwbc-c[aria-expanded=true]{border-color:#C9CED4;background:#F7F8F9}',
    '.nwbc .nwbc-car{width:14px;height:14px;color:#5B6470;transition:transform .15s}',
    '.nwbc button[aria-expanded=true] .nwbc-car{transform:rotate(180deg)}',
    '.nwbc-m{position:absolute;top:calc(100% + 6px);left:0;width:280px;max-width:calc(100vw - 32px);background:#fff;border:1px solid #E3E5E8;border-radius:8px;box-shadow:0 8px 24px rgba(31,35,40,.12);padding:8px;box-sizing:border-box}',
    '.nwbc-m[hidden]{display:none}',
    // An open menu sits above the new page's sticky filters (z-index 40),
    // which otherwise cover it and take its clicks (7 Dec 2026).
    '.nwbc:has(.nwbc-m:not([hidden])),.nwbc.nwbc-up{z-index:60}',
    '.nwbc-mh{font-size:12px;color:#7A828C;padding:4px 8px 8px}',
    '.nwbc-m input{width:100%;height:36px;border:1px solid #C9CED4;border-radius:8px;padding:0 10px;font:400 14px Roboto,system-ui,sans-serif;margin:0 0 6px;box-sizing:border-box;color:#1F2328;background:#fff}',
    '.nwbc-m input:focus{outline:none;border-color:#5B6470;box-shadow:0 0 0 3px #EEF0F2}',
    '.nwbc-m ul{list-style:none;margin:0;padding:0;max-height:300px;overflow:auto}',
    '.nwbc-m li{display:block}',
    '.nwbc-m li a{display:flex;align-items:center;gap:8px;width:100%;box-sizing:border-box;padding:8px;border-radius:8px;color:#3A424C;text-decoration:none;font-size:14px}',
    '.nwbc-m li a:hover,.nwbc-m li a:focus{background:#F2F3F5;color:#1F2328;outline:none}',
    '.nwbc-m li a[aria-current]{font-weight:500;color:#1F2328}',
    '.nwbc-none{padding:8px;font-size:13px;color:#7A828C}',
    '.nwbc a.nwbc-l .nwbc-car{width:12px;height:12px;margin-left:-3px;color:#A3AAB3}',
    '.nwbc li.nwbc-open a.nwbc-l{background:#F2F3F5;color:#1F2328}',
    '.nwbc li.nwbc-open a.nwbc-l .nwbc-car{transform:rotate(180deg)}',
    'html.nwbc-on .product-pagination-wrap,html.nwbc-on .product-pagination-wrap-listings,html.nwbc-on [data-aw=crumb]{display:none!important}',
    '[data-aw] .nwbc{margin:0 0 12px}',
    '@media (max-width:767px){',
    ' .nwbc{margin:0}',
    ' .nwbc li.nwbc-far{display:none}',
    ' .nwbc li.nwbc-par .nwbc-s,.nwbc li.nwbc-par img.nwbc-f{display:none}',
    ' .nwbc li.nwbc-par .nwbc-b{display:block}',
    ' .nwbc .nwbc-c{min-height:32px;padding:4px 10px}',
    ' .nwbc a.nwbc-l{min-height:32px;padding:4px 8px}',
    '}'
  ].join('\n');

  function svg(cls, d) {
    return '<svg class="' + cls + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="' + d + '"/></svg>';
  }
  var CHEV = svg('nwbc-s', 'M9 6l6 6l-6 6');
  var BACK = svg('nwbc-b', 'M15 6l-6 6l6 6');
  var CARET = svg('nwbc-car', 'M6 9l6 6l6 -6');
  function clean(t) { return (t || '').replace(/\s+/g, ' ').trim(); }
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function kind(h) {
    if (/^\/coliving(#[a-z0-9-]+|\/[a-z0-9-]+)?$/.test(h || '')) return 'coliving'; // the directory (migration 437)
    var m = (h || '').match(/^\/(country|region|locations)\//); return m ? m[1] : '';
  }
  function good(src) { return !!src && src.indexOf('placeholder') < 0; }
  function track(ev, props) { try { if (window.posthog) window.posthog.capture(ev, props); } catch (e) {} }
  // Hovering a step shows the places beside it (other areas, cities or
  // countries) while a click still goes up to that step's page (Jonathan,
  // 26 Nov 2026). Computers only. Live for everyone with the new
  // listing page; ?preview=0 on a listing page turns it off in a browser.
  var HOVER = false;
  try {
    HOVER = localStorage.getItem('nw_preview') !== '0' && window.innerWidth >= 768 &&
      window.matchMedia('(hover:hover) and (pointer:fine)').matches;
  } catch (e) {}

  function run() {
    if (document.querySelector('.nwbc')) return;
    var path = location.pathname.replace(/\/$/, '');
    var listing = /^\/coworking\//.test(path);
    var area = /^\/(workspace|coliving)\//.test(path);
    var wrap = area ? document.querySelector('[data-aw=crumb]')
      : document.querySelector('.product-pagination-wrap,.product-pagination-wrap-listings');
    if (!wrap) return;
    var steps = [], flagAt = 0;

    // Area pages (/workspace/, made by scripts/webflow_area_pages.py): the
    // breadcrumb is links and the page's own name, "England / London /
    // Shoreditch / Office space". No switcher: the tabs on the page switch.
    if (area) {
      [].slice.call(wrap.querySelectorAll('a[href]')).forEach(function (a) {
        var h = a.getAttribute('href').replace(/^https?:\/\/[^/]+/, '').replace(/\/$/, '');
        var im = a.querySelector('img');
        if (kind(h)) steps.push({ name: clean(a.textContent), href: h, opts: [], kind: kind(h), pic: im ? im.getAttribute('src') : '' });
      });
      var label = clean(wrap.textContent).split('/').pop().trim();
      var fi = wrap.querySelector('img');
      if (steps.length && label) {
        // The flag stays with its country: "Coliving / Spain / Barcelona".
        steps[0].flag = fi ? fi.getAttribute('src') : '';
        steps.forEach(function (s, i) { if (s.pic) flagAt = i; });
        steps.push({ name: label, href: path, opts: [], kind: 'area', current: true });
      } else return;
    }

    // The steps, from the old dropdowns: each toggle's name, and its list
    // of links (the names sit beside each link, in .checkbox_label).
    if (!area) [].slice.call(wrap.children).forEach(function (dd) {
      if (!dd.classList.contains('w-dropdown') || getComputedStyle(dd).display === 'none') return;
      var tog = dd.querySelector('.w-dropdown-toggle'), list = dd.querySelector('.w-dropdown-list');
      if (!tog || !list) return;
      // The visible label; a hidden "Heading" placeholder sits beside it.
      var pt = [].filter.call(tog.querySelectorAll('[class*=pagination-text]'), function (x) {
        return getComputedStyle(x).display !== 'none' && clean(x.textContent);
      })[0];
      var name = clean(pt ? pt.textContent : tog.textContent);
      if (!name) return;
      var seen = {}, opts = [];
      [].slice.call(list.querySelectorAll('a[href]')).forEach(function (a) {
        var box = a.parentElement, lb = box.querySelector('.checkbox_label');
        var h = a.getAttribute('href').replace(/^https?:\/\/[^/]+/, '').replace(/\/$/, '');
        var t = clean(lb ? lb.textContent : a.textContent);
        if (!t || !kind(h) || seen[h]) return;
        seen[h] = 1;
        var im = box.querySelector('img');
        opts.push({ name: t.split(',')[0].trim(), full: t, href: h, flag: im ? im.getAttribute('src') : '' });
      });
      var me = null;
      opts.forEach(function (o) { if (o.href === path) me = o; });
      if (!me) opts.forEach(function (o) { if (!me && o.name.toLowerCase() === name.toLowerCase()) me = o; });
      if (!me) return; // a filter, not a step ("All Cities / Areas Selected")
      steps.push({ name: name, href: me.href, flag: me.flag, opts: opts, kind: kind(me.href) });
    });
    if (!steps.length) return;

    if (area) {
      // the steps are complete
    } else if (listing) {
      var h1 = document.querySelector('h1'), t = h1 ? clean(h1.textContent) : '';
      var k = t.lastIndexOf(' in ' + steps[steps.length - 1].name);
      var cur = k > 0 ? t.slice(0, k) : t;
      if (!cur) return;
      steps.push({ name: cur, href: path, opts: [], kind: 'space', current: true });
    } else if (steps[steps.length - 1].href === path) {
      steps[steps.length - 1].current = true;
    } else return;

    var flag = steps[0].flag;
    if (!good(flag)) {
      var pf = document.querySelector('img.icon-country-image-coworking,img[alt^="Flag of"]:not([src*="placeholder"])');
      flag = pf ? pf.getAttribute('src') : '';
    }

    var st = document.createElement('style');
    st.textContent = CSS;
    document.head.appendChild(st);
    var nav = document.createElement('nav');
    nav.className = 'nwbc';
    nav.setAttribute('aria-label', 'Breadcrumb');
    wrap.parentNode.insertBefore(nav, wrap);

    function menuHtml(s, i) {
      var lab = s.kind === 'country' ? 'Other countries'
        : s.kind === 'region' ? 'Other places in ' + steps[0].name
        : 'Other areas in ' + (steps[i - 1] ? steps[i - 1].name : '');
      return '<div class="nwbc-m" hidden><div class="nwbc-mh">' + esc(lab) + '</div>' +
        (s.opts.length > 12 ? '<input type="search" placeholder="Search ' + s.opts.length + (s.kind === 'country' ? ' countries' : ' places') + '" aria-label="Search">' : '') +
        '<ul>' + s.opts.map(function (o) {
          return '<li><a href="' + esc(o.href) + '"' + (o.href === s.href ? ' aria-current="page"' : '') + '>' +
            (s.kind === 'country' && good(o.flag) ? '<img class="nwbc-f" src="' + esc(o.flag) + '" alt="" width="20" height="15">' : '') +
            esc(o.name) + '</a></li>';
        }).join('') + '</ul><div class="nwbc-none" hidden>No matches</div></div>';
    }

    function render() {
      var n = steps.length, ci = n - 1, par = ci - 1, html = '<ol>';
      steps.forEach(function (s, i) {
        var cls = i < par ? 'nwbc-far' : i === par ? 'nwbc-par' : '';
        var sep = i ? CHEV : '';
        var fl = i === flagAt && good(flag) ? '<img class="nwbc-f" src="' + esc(flag) + '" alt="" width="20" height="15">' : '';
        var inner;
        if (s.current && s.opts.length > 1) {
          inner = '<button type="button" class="nwbc-c" aria-expanded="false" aria-haspopup="true" aria-current="page">' + fl + esc(s.name) + CARET + '</button>' + menuHtml(s, i);
        } else if (s.current) {
          inner = '<span class="nwbc-c" aria-current="page">' + fl + esc(s.name) + '</span>';
        } else {
          var hov = HOVER && s.opts.length > 1;
          inner = '<a class="nwbc-l" href="' + esc(s.href) + '">' + BACK + fl + esc(s.name) + (hov ? CARET : '') + '</a>' + (hov ? menuHtml(s, i) : '');
          if (hov) cls += (cls ? ' ' : '') + 'nwbc-h';
        }
        html += '<li' + (cls ? ' class="' + cls + '"' : '') + '>' + sep + inner + '</li>';
      });
      nav.innerHTML = html + '</ol>';
      wire();
      schema();
    }

    function place(menu, el) {
      menu.style.left = Math.max(0, Math.min(el.offsetLeft, nav.clientWidth - menu.offsetWidth)) + 'px';
    }
    function shut(menu) {
      if (menu.hidden) return;
      var li = menu.parentNode;
      if (li.classList.contains('nwbc-h')) { menu.hidden = true; li.classList.remove('nwbc-open'); }
      else if (nav._open) nav._open(false);
    }
    function wire() {
      nav._open = null;
      [].forEach.call(nav.querySelectorAll('.nwbc-m'), function (menu) {
        var q = menu.querySelector('input'), none = menu.querySelector('.nwbc-none');
        if (q) q.addEventListener('input', function () {
          var v = q.value.toLowerCase().trim(), shown = 0;
          [].forEach.call(menu.querySelectorAll('li'), function (x) {
            var ok = !v || x.textContent.toLowerCase().indexOf(v) > -1;
            x.hidden = !ok;
            if (ok) shown++;
          });
          none.hidden = shown > 0;
        });
      });
      // Steps above the page you are on: the list opens on hover.
      [].forEach.call(nav.querySelectorAll('li.nwbc-h'), function (li) {
        var menu = li.querySelector('.nwbc-m'), t = 0;
        li.addEventListener('mouseenter', function () {
          clearTimeout(t);
          t = setTimeout(function () {
            if (!menu.hidden) return;
            [].forEach.call(nav.querySelectorAll('.nwbc-m'), function (m) { if (m !== menu) shut(m); });
            menu.hidden = false;
            li.classList.add('nwbc-open');
            place(menu, li);
            track('breadcrumb_switcher_open', { page: path, hover: true });
          }, 150);
        });
        li.addEventListener('mouseleave', function () {
          clearTimeout(t);
          t = setTimeout(function () {
            // Someone typing in the search box keeps it open.
            if (menu.contains(document.activeElement)) return;
            shut(menu);
          }, 300);
        });
      });
      var btn = nav.querySelector('button.nwbc-c'), menu = btn ? btn.parentNode.querySelector('.nwbc-m') : null;
      if (!btn || !menu) return;
      function open(v) {
        btn.setAttribute('aria-expanded', v ? 'true' : 'false');
        menu.hidden = !v;
        if (!v) return;
        place(menu, btn);
        var q = menu.querySelector('input');
        (q || menu.querySelector('a')).focus();
        track('breadcrumb_switcher_open', { page: path });
      }
      btn.addEventListener('click', function (e) { e.stopPropagation(); open(menu.hidden); });
      nav._open = open;
    }
    document.addEventListener('click', function (e) {
      [].forEach.call(nav.querySelectorAll('.nwbc-m'), function (m) { if (!m.contains(e.target)) shut(m); });
    });
    document.addEventListener('keydown', function (e) {
      if (e.key !== 'Escape') return;
      [].forEach.call(nav.querySelectorAll('.nwbc-m'), function (m) {
        if (m.hidden) return;
        var b = m.parentNode.querySelector('button.nwbc-c');
        shut(m);
        if (b) b.focus();
      });
    });
    nav.addEventListener('click', function (e) {
      var a = e.target.closest('a');
      if (a) track('breadcrumb_click', { to: a.getAttribute('href'), from: path, switcher: !!a.closest('.nwbc-m') });
    });

    function schema() {
      var old = document.querySelector('script[data-nwbc]');
      if (old) old.parentNode.removeChild(old);
      var items = steps.map(function (s, i) {
        return { '@type': 'ListItem', position: i + 1, name: s.name, item: location.origin + s.href };
      });
      if (items.length < 2) return;
      var ld = document.createElement('script');
      ld.type = 'application/ld+json';
      ld.setAttribute('data-nwbc', '1');
      ld.textContent = JSON.stringify({ '@context': 'https://schema.org', '@type': 'BreadcrumbList', itemListElement: items });
      document.head.appendChild(ld);
    }

    render();
    document.documentElement.classList.add('nwbc-on');

    // Listing pages: add the area (Shoreditch) between the city and the
    // space, when Nomad Maps knows it and its page is in the sitemap.
    if (listing && URL_.indexOf('__') !== 0) {
      var slug = path.split('/').pop();
      var hdr = { apikey: KEY, Authorization: 'Bearer ' + KEY };
      fetch(URL_ + '/rest/v1/venues?select=webflow_location_id&webflow_slug=eq.' + encodeURIComponent(slug) + '&limit=1', { headers: hdr })
        .then(function (r) { return r.ok ? r.json() : []; })
        .then(function (v) {
          var id = v && v[0] && v[0].webflow_location_id;
          if (!id) return [];
          return fetch(URL_ + '/rest/v1/webflow_locations?select=name,slug,region_id&sitemap_added_at=not.is.null&id=eq.' + encodeURIComponent(id) + '&limit=1', { headers: hdr })
            .then(function (r) { return r.ok ? r.json() : []; });
        })
        .then(function (l) {
          var loc = l && l[0];
          if (!loc || !loc.slug || !loc.name) return;
          var href = '/locations/' + loc.slug;
          if (steps.some(function (s) { return s.href === href; })) return;
          var step = { name: loc.name, href: href, opts: [], kind: 'locations' };
          steps.splice(steps.length - 1, 0, step);
          render();
          // The other areas of the same city, for the hover list.
          if (!HOVER || !loc.region_id) return;
          return fetch(URL_ + '/rest/v1/webflow_locations?select=name,slug&sitemap_added_at=not.is.null&region_id=eq.' + encodeURIComponent(loc.region_id) + '&order=name&limit=300', { headers: hdr })
            .then(function (r) { return r.ok ? r.json() : []; })
            .then(function (all) {
              if (!Array.isArray(all) || all.length < 2) return;
              step.opts = all.filter(function (o) { return o.slug && o.name; }).map(function (o) {
                return { name: String(o.name).split(',')[0].trim(), href: '/locations/' + o.slug };
              });
              render();
            });
        })
        .catch(function () {});
    }
  }

  var ran = false;
  function once() { if (!ran) { ran = true; run(); } }
  // locations.js calls this just before it draws, so the old breadcrumb is
  // never on screen either.
  window.__nwCrumbRun = once;
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', once);
  else once();
})();
