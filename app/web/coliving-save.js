/* Save a coliving home and see the saved ones side by side (Jonathan, 30 Dec
 * 2026, option A). A heart on each photo in the lists, a Save button on a
 * home's own page, and "Saved homes" with the filters. Loaded by
 * coliving-dir.js and coliving.js. What somebody saves stays on their own
 * device; the facts come fresh from coliving_saved() (migration 478).
 * On a Premium page there is a Save button but no way to other homes. */
(function () {
  'use strict';
  var SB = '__NW_SUPABASE_URL__', KEY = '__NW_SUPABASE_KEY__', D = document, W = window;
  if (SB.indexOf('__') === 0 || KEY.indexOf('__') === 0 || W.nwSave) return;
  var AT = 'nw_saved_homes', MAX = 12, L = read(), SUBS = [], dlg = null, back = null, told = false;
  function read() { try { var l = JSON.parse(localStorage.getItem(AT) || '[]'); return Array.isArray(l) ? l.filter(function (s) { return /^[a-z0-9-]{3,120}$/.test(s); }).slice(-MAX) : []; } catch (e) { return L || []; } }
  function keep() { try { localStorage.setItem(AT, JSON.stringify(L)); } catch (e) {} }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function track(e, p) { try { W.posthog.capture(e, p || {}); } catch (x) {} }
  function has(s) { return L.indexOf(s) >= 0; }
  var HEART = '<svg viewBox="0 0 24 24" stroke-width="2" stroke-linejoin="round" aria-hidden="true"><path d="M19.5 12.572l-7.5 7.428l-7.5-7.428a5 5 0 1 1 7.5-6.566a5 5 0 1 1 7.5 6.572"/></svg>';
  var homes = function (n) { return n + (n === 1 ? ' saved home' : ' saved homes'); };

  function set(s, on, from) {
    if (has(s) === on) return;
    L = L.filter(function (x) { return x !== s; }); if (on) L = L.concat(s).slice(-MAX);
    keep(); track('coliving_save', { slug: s, on: on, from: from, saved: L.length }); all_();
  }
  function all_() { paint(); SUBS.forEach(function (f) { try { f(); } catch (e) {} }); }

  // ---------------------------------------------------- hearts on the cards
  function look(b, s, n) { var on = has(s); b.classList.toggle('on', on); b.setAttribute('aria-pressed', on ? 'true' : 'false'); b.setAttribute('aria-label', 'Save ' + n); b.title = on ? 'Saved' : 'Save'; }
  function name(c) { var n = c.querySelector('.nwl-name'); return n ? n.textContent.trim() : 'this home'; }
  function paint() {
    [].forEach.call(D.querySelectorAll('.nwcd .nwl-card[data-h]'), function (c) {
      var ph = c.querySelector('.nwl-ph'), b = c.querySelector('.nws-h'); if (!ph) return;
      if (!b) { b = D.createElement('button'); b.type = 'button'; b.className = 'nws-h'; b.innerHTML = HEART; ph.appendChild(b); }
      look(b, c.getAttribute('data-h'), name(c));
    });
  }
  // Before the page's own listeners, so a press on a heart does not open the home.
  D.addEventListener('click', function (e) {
    var t = e.target; if (!t.closest) return;
    var h = t.closest('.nws-h'), c = h && h.closest('.nwl-card');
    if (c) { e.preventDefault(); e.stopPropagation(); var s = c.getAttribute('data-h'), on = !has(s); set(s, on, 'list'); if (on) note(); return; }
    if (t.closest('.nws-open')) { e.preventDefault(); e.stopPropagation(); open(t.closest('.nws-open')); }
  }, true);
  // The first save of a visit says where the saved homes are: further down a
  // list the button with the filters is out of sight.
  function note() {
    if (told) return; told = true;
    var n = D.createElement('div'); n.className = 'nws-n'; n.setAttribute('role', 'status');
    n.innerHTML = '<span>Saved on this device</span><button type="button" class="nws-open">See saved homes</button>'; D.body.appendChild(n);
    setTimeout(function () { if (n.parentNode) n.parentNode.removeChild(n); }, 6000);
  }

  // ------------------------------------------------------------ side by side
  var CUR = { EUR: '\u20ac', GBP: '\u00a3', USD: 'US$' }, M = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  function cash(h) { return h.p == null ? 'Price on request' : '<b>' + esc((CUR[h.cu] || h.cu + ' ') + Number(h.p).toLocaleString('en-GB', h.p % 1 ? { minimumFractionDigits: 2, maximumFractionDigits: 2 } : {})) + '</b>' + (h.u === 'night' ? ' a night' : h.u === 'week' ? ' a week' : h.u === '4 weeks' ? ' for 4 weeks' : ' a month'); }
  function day(d) { var p = String(d).split('-'), n = new Date(), t = n.getFullYear() + '-' + ('0' + (n.getMonth() + 1)).slice(-2) + '-' + ('0' + n.getDate()).slice(-2); return d <= t ? 'Now' : +p[2] + ' ' + M[p[1] - 1] + ' ' + p[0]; }
  function pic(u) { u = String(u || ''); return /static\.wixstatic\.com\/media\/[^\/]+$/.test(u) ? u + '/v1/fill/w_560,h_400,q_85/home.jpg' : u.replace(/\/fit\/w_\d+,h_\d+/, '/fit/w_800,h_600'); }
  var ASK = '<i>Ask the home</i>', ROWS = [
    ['From', cash],
    ['Room size', function (h) { return h.m1 ? Number(h.m1) + (h.m2 > h.m1 ? ' to ' + Number(h.m2) : '') + ' m\u00b2' : ASK; }],
    ['Next room free', function (h) { return h.f ? day(h.f) : ASK; }],
    ['Minimum stay', function (h) { return h.md ? h.md + (h.md === 1 ? ' day' : ' days') : ASK; }],
    ['Kitchen', function (h) { return h.ki === 'shared' ? 'Shared' : h.ki === 'own' ? 'Your own' : h.ki === 'none' ? '<i>Not mentioned</i>' : ASK; }],
    ['Bedrooms', function (h) { return h.b || ASK; }],
    ['Bathrooms', function (h) { return h.ba || ASK; }],
    ['Google rating', function (h) { return h.r ? Number(h.r).toFixed(1) + (h.v ? ' (' + Number(h.v).toLocaleString('en-GB') + (h.v === 1 ? ' review)' : ' reviews)') : '') : '<i>No rating yet</i>'; }]];
  function fill(l) {
    var box = dlg.querySelector('.nws-in'), n = l.length;
    dlg.querySelector('h2').textContent = 'Your ' + (n > 1 ? n + ' ' : '') + (n === 1 ? 'saved home' : 'saved homes');
    box.innerHTML = '<table style="--n:' + n + '"><thead><tr><td></td>' + l.map(function (h) {
      return '<th scope="col"><a href="/coliving/' + esc(h.s) + '">' + (h.ph ? '<img src="' + esc(pic(h.ph)) + '" alt="">' : '<span class="nws-np"></span>') + '<span class="nws-nm">' + esc(h.n) + '</span></a><small>' + esc(h.l && h.l !== h.c ? h.l + ', ' + h.c : h.c) + '</small></th>';
    }).join('') + '</tr></thead><tbody>' + ROWS.map(function (r) { return '<tr><th scope="row">' + r[0] + '</th>' + l.map(function (h) { return '<td>' + r[1](h) + '</td>'; }).join('') + '</tr>'; }).join('') +
      '<tr class="nws-do"><td></td>' + l.map(function (h) { return '<td><a class="nws-go" href="/coliving/' + esc(h.s) + '#ask" data-s="' + esc(h.s) + '">Ask about a room</a><button type="button" class="nws-rm" data-s="' + esc(h.s) + '" aria-label="Remove ' + esc(h.n) + '">Remove</button></td>'; }).join('') + '</tr></tbody></table>';
  }
  function shut() { if (!dlg) return; D.body.removeChild(dlg); dlg = null; D.documentElement.classList.remove('nws-lock'); if (back && D.contains(back)) back.focus(); }
  function open(by) {
    if (dlg || !L.length) return; back = by || null;
    var list = null, me = dlg = D.createElement('div'); dlg.className = 'nws-ov';
    dlg.innerHTML = '<div class="nws-d" role="dialog" aria-modal="true" aria-labelledby="nws-t"><button type="button" class="nws-x" aria-label="Close">\u00d7</button><h2 id="nws-t">Your saved homes</h2><p>Kept on this device. No account needed.</p><div class="nws-in" tabindex="0" role="group" aria-label="Saved homes side by side"><p class="nws-w">One moment\u2026</p></div></div>';
    D.body.appendChild(dlg); D.documentElement.classList.add('nws-lock'); dlg.querySelector('.nws-x').focus();
    track('coliving_saved_open', { saved: L.length, path: location.pathname });
    dlg.addEventListener('click', function (e) {
      var t = e.target, b;
      if (t === me || t.closest('.nws-x')) return shut();
      if (b = t.closest('.nws-rm')) { var s = b.getAttribute('data-s'); set(s, false, 'saved homes'); list = list.filter(function (h) { return h.s !== s; }); if (!list.length) return shut(); fill(list); return dlg.querySelector('.nws-x').focus(); }
      if (b = t.closest('.nws-go')) { track('coliving_saved_ask', { slug: b.getAttribute('data-s'), saved: L.length }); if (location.pathname.replace(/\/+$/, '') === '/coliving/' + b.getAttribute('data-s')) shut(); }
    });
    fetch(SB + '/rest/v1/rpc/coliving_saved', { method: 'POST', headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' }, body: JSON.stringify({ p_slugs: L }) })
      .then(function (r) { if (!r.ok) throw new Error(); return r.json(); }).then(function (l) {
        if (dlg !== me) return; list = l;
        // A home that is no longer listed leaves the saved ones.
        var now = l.map(function (h) { return h.s; }); if (now.length !== L.length) { L = L.filter(function (s) { return now.indexOf(s) >= 0; }); keep(); all_(); }
        if (!l.length) me.querySelector('.nws-w').textContent = 'The homes you saved are no longer listed.'; else fill(l);
      }).catch(function () { if (dlg === me) me.querySelector('.nws-w').textContent = 'Your saved homes could not be opened. Please try again.'; });
  }
  D.addEventListener('keydown', function (e) {
    if (!dlg) return;
    if (e.key === 'Escape') { e.stopPropagation(); return shut(); }
    if (e.key !== 'Tab') return;
    var f = [].filter.call(dlg.querySelectorAll('button,a,[tabindex="0"]'), function (x) { return x.offsetParent; }), a = D.activeElement, z = f[f.length - 1];
    if (e.shiftKey && a === f[0]) { e.preventDefault(); z.focus(); } else if (!e.shiftKey && a === z) { e.preventDefault(); f[0].focus(); }
  }, true);

  var st = D.createElement('style');
  st.textContent = '.nws-lock{overflow:hidden}.nws-h{position:absolute;right:8px;top:8px;z-index:3;width:40px;height:40px;min-width:0;min-height:0;margin:0;padding:0;border:0;border-radius:8px;background:rgba(255,255,255,.94);display:flex;align-items:center;justify-content:center;cursor:pointer;box-shadow:0 1px 4px rgba(20,32,50,.25);touch-action:manipulation;-webkit-tap-highlight-color:transparent}.nws-h::after{content:"";position:absolute;inset:-8px -8px -4px -8px}' +
    '.nws-h svg,.nws-b svg,.nws-c svg{width:20px;height:20px;display:block;fill:none;stroke:#2C2C2C;pointer-events:none}.nws-h:hover svg,.nws-b:hover svg{stroke:#FF444F}.nws-h.on svg,.nws-b.on svg,.nws-c svg{fill:#FF444F;stroke:#FF444F}.nws-h:focus-visible,.nws-b:focus-visible,.nws-open:focus-visible,.nws-ov :focus-visible{outline:2px solid #2C2C2C;outline-offset:2px}' +
    '.nws-c{display:inline-flex;align-items:center;gap:6px;flex:0 0 auto;height:36px;margin:0;padding:0 12px;border:1px solid #2C2C2C;border-radius:8px;background:#fff;color:#2C2C2C;font:500 14px/1 Roboto,system-ui,sans-serif;white-space:nowrap;cursor:pointer}.nws-c svg{width:16px;height:16px}.nws-c b{font-weight:700}.nws-c:hover{border-color:#FF444F;color:#FF444F}' +
    '.nws-b{display:flex;align-items:center;justify-content:center;gap:8px;width:100%;min-height:46px;margin:10px 0 0;padding:0 12px;border:1px solid #E3E5E8;border-radius:8px;background:#fff;color:#2C2C2C;font:500 15px/1.2 Roboto,sans-serif;cursor:pointer}.nws-b:hover{border-color:#C9CED4}.nws-l{display:block;width:100%;min-height:44px;margin:2px 0 -10px;padding:0;border:0;background:none;color:#2C2C2C;font:500 14.5px/1.3 Roboto,sans-serif;text-align:center;cursor:pointer}.nws-l:hover{color:#FF444F}' +
    '.nws-n{position:fixed;left:50%;bottom:84px;transform:translateX(-50%);z-index:2147482000;display:flex;align-items:center;gap:16px;padding:6px 16px;border-radius:8px;background:#2C2C2C;color:#fff;font:400 14.5px/1.3 Roboto,sans-serif;white-space:nowrap;box-shadow:0 4px 16px rgba(20,32,50,.25)}.nws-n button{min-height:44px;margin:0;padding:0;border:0;background:none;color:#fff;font:700 14.5px/1.3 Roboto,sans-serif;cursor:pointer}@media (min-width:992px){.nws-n{bottom:24px}}' +
    '.nws-ov{position:fixed;inset:0;z-index:2147483647;display:flex;align-items:center;justify-content:center;padding:16px;background:rgba(0,0,0,.45);font-family:Roboto,sans-serif;color:#2C2C2C}.nws-d{position:relative;box-sizing:border-box;display:flex;flex-direction:column;max-width:100%;max-height:94vh;padding:24px;border-radius:8px;background:#fff;overflow:hidden}.nws-d h2{margin:0 44px 4px 0;font:700 21px/1.3 Roboto,sans-serif;color:#2C2C2C}.nws-d>p{margin:0 0 18px;font-size:14px;line-height:1.45;color:#5B636E}.nws-w{margin:0;padding:24px 0;font-size:15px;width:320px;max-width:100%}' +
    '.nws-x{position:absolute;right:10px;top:10px;width:44px;height:44px;margin:0;padding:0;border:0;border-radius:8px;background:none;color:#2C2C2C;font:400 28px/1 Roboto,sans-serif;cursor:pointer}.nws-x:hover{color:#FF444F}.nws-in{overflow:auto;-webkit-overflow-scrolling:touch;overscroll-behavior:contain;outline-offset:-2px!important}' +
    '.nws-in table{width:calc(130px + var(--n)*262px);border-collapse:separate;border-spacing:0;table-layout:fixed;margin:0;font-size:14.5px;line-height:1.4}.nws-in tr>:first-child{position:sticky;left:0;z-index:1;width:130px;padding-right:12px;background:#fff}.nws-in td,.nws-in th{box-sizing:border-box;padding:9px 20px 9px 0;border:0;border-bottom:1px solid #E3E5E8;text-align:left;vertical-align:top;font-weight:400;background:#fff}.nws-in tr>:last-child{padding-right:0}.nws-in tbody th{color:#5B636E;font-size:13.5px}.nws-in td i{font-style:normal;color:#5B636E}.nws-in td b{font-weight:700}' +
    '.nws-in thead td,.nws-in thead th{border:0;padding-top:0;padding-bottom:10px}.nws-in th a{display:block;color:#2C2C2C;text-decoration:none}.nws-in th a:hover{color:#FF444F}.nws-in img,.nws-np{display:block;width:100%;height:128px;max-width:none;object-fit:cover;border-radius:8px;background:#EEF0F2}.nws-nm{display:block;margin:10px 0 2px;font-size:16px;font-weight:700;line-height:1.3}.nws-in small{font-size:13.5px;color:#5B636E}.nws-in .nws-do td{border:0;padding-top:16px;padding-bottom:0}' +
    '.nws-in a.nws-go{display:flex;align-items:center;justify-content:center;min-height:44px;border-radius:8px;background:#FF444F;color:#fff;font-weight:500;text-decoration:none}.nws-in a.nws-go:hover{background:#E63B45}.nws-rm{display:block;width:100%;min-height:44px;margin:0;padding:0;border:0;background:none;color:#2C2C2C;font:500 14px/1.3 Roboto,sans-serif;cursor:pointer}.nws-rm:hover{color:#FF444F}' +
    '@media (max-width:640px){.nws-ov{padding:12px}.nws-d{padding:18px 0 12px 16px}.nws-d>p{margin-right:16px}.nws-in table{width:calc(84px + var(--n)*144px);font-size:14px}.nws-in tr>:first-child{width:84px;padding-right:8px;font-size:13px}.nws-in td,.nws-in th{padding-right:14px}.nws-in tr>:last-child{padding-right:16px}.nws-in img,.nws-np{height:92px}.nws-nm{font-size:15px}.nws-in a.nws-go{font-size:14px}}@media (min-width:641px) and (max-height:760px){.nws-in img,.nws-np{height:96px}.nws-in td,.nws-in th{padding-top:7px;padding-bottom:7px}}';
  D.head.appendChild(st);

  W.nwSave = {
    has: has, set: set, count: function () { return L.length; }, open: open, on: function (f) { SUBS.push(f); },
    // With the filters: only once something is saved.
    chip: function () { return L.length ? '<button type="button" class="nws-c nws-open" aria-haspopup="dialog" aria-label="' + homes(L.length) + '">' + HEART + 'Saved homes <b>' + L.length + '</b></button>' : ''; },
    // On a home's own page, under Ask about a room. solo: a Premium page.
    button: function (after, slug, nm, solo) {
      var b = D.createElement('button'), l = D.createElement('button'); b.type = l.type = 'button'; b.className = 'nws-b'; l.className = 'nws-l nws-open';
      var draw = function () {
        var on = has(slug), n = L.length; look(b, slug, nm); b.innerHTML = HEART + '<span>' + (on ? 'Saved' : 'Save') + '</span>';
        l.hidden = !!solo || !(n > 1 || (n && !on)); l.style.display = l.hidden ? 'none' : ''; l.textContent = n > 1 ? 'Compare your ' + homes(n) : 'See your saved home';
      };
      b.addEventListener('click', function () { set(slug, !has(slug), 'home page'); }); SUBS.push(draw); draw();
      after.parentNode.insertBefore(b, after.nextSibling); if (!solo) b.parentNode.insertBefore(l, b.nextSibling);
    }
  };
  W.addEventListener('storage', function (e) { if (e.key === AT) { L = read(); all_(); } });
  W.addEventListener('pageshow', function (e) { if (e.persisted) { L = read(); all_(); } });
  var due = 0;
  new MutationObserver(function () { if (!due) due = requestAnimationFrame(function () { due = 0; if (D.querySelector('.nwcd .nwl-card[data-h] .nwl-ph:not(:has(.nws-h))')) paint(); }); }).observe(D.documentElement, { childList: true, subtree: true });
  paint();
  try { D.dispatchEvent(new CustomEvent('nwsave')); } catch (e) {}
})();
