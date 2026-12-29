/* Flick through a space's photos on its card in the lists, without leaving
 * the page (Jonathan, 29 Dec 2026, option A, after Hotels.com: arrows always
 * showing and a count, "1 of 5"). On the location, region, country and
 * coliving lists. Loaded by chat.js, which holds the switch (PICS_LIVE).
 *  - A card carries its number of photos (data-np, from the page's own data:
 *    migration 468). With one photo there is nothing to show.
 *  - The other photos are asked for when somebody goes for them, one card at
 *    a time (card_photos), so a list is as quick as before.
 *  - Arrows, a swipe on a phone, and the left and right keys on a card
 *    reached with the keyboard. A press anywhere else opens the space.
 */
(function () {
  'use strict';
  var URL_ = '__NW_SUPABASE_URL__', KEY = '__NW_SUPABASE_KEY__';
  if (URL_.indexOf('__') === 0 || KEY.indexOf('__') === 0 || window.nwCardPics) return;
  window.nwCardPics = true;
  var LIST = {}, ASK = {}, AT = {}, FIRST = {}, TOLD = {}, D = document;

  function slugOf(c) { return c.getAttribute('data-s') || c.getAttribute('data-h') || ''; }
  function total(c) { var l = LIST[slugOf(c)]; return l ? l.length : +c.getAttribute('data-np') || 0; }
  function nameOf(c) { var n = c.querySelector('.nwl-name'); return n ? n.textContent.trim() : 'this space'; }
  function photo(c) { return c.querySelector('.nwl-ph img'); }
  // The Haaus photos come from a service that makes any size on request.
  function fit(u) { return String(u).replace(/\/fit\/w_\d+,h_\d+/, '/fit/w_800,h_600'); }
  function track(c, how) {
    var s = slugOf(c); if (TOLD[s]) return; TOLD[s] = 1;
    try { window.posthog.capture('card_photo', { slug: s, how: how, kind: c.hasAttribute('data-h') ? 'coliving' : 'coworking' }); } catch (e) {}
  }
  function photos(s) {
    if (ASK[s]) return ASK[s];
    return ASK[s] = fetch(URL_ + '/rest/v1/rpc/card_photos', {
      method: 'POST', headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' }, body: JSON.stringify({ p_slug: s })
    }).then(function (r) { if (!r.ok) throw new Error(); return r.json(); }).then(function (l) {
      return LIST[s] = (Array.isArray(l) ? l : []).filter(function (u) { return /^https:\/\//i.test(u); }).map(fit);
    }).catch(function () { delete ASK[s]; return null; });
  }

  var CSS = '.nwl-ph.nwk{touch-action:pan-y pinch-zoom}' +
    '.nwl-ph .nwk-b{position:absolute;top:50%;width:36px;height:36px;min-width:0;min-height:0;margin:-18px 0 0;padding:0;border:0;border-radius:8px;background:rgba(255,255,255,.94);color:#2C2C2C;display:flex;align-items:center;justify-content:center;cursor:pointer;box-shadow:0 1px 4px rgba(20,32,50,.25);z-index:2;touch-action:manipulation;-webkit-tap-highlight-color:transparent}' +
    '.nwl-ph .nwk-b::after{content:"";position:absolute;inset:-14px -8px}' +
    '.nwl-ph .nwk-b:hover{background:#fff;color:#FF444F}.nwl-ph .nwk-b svg{width:18px;height:18px;display:block;pointer-events:none}.nwl-ph .nwk-p{left:8px}.nwl-ph .nwk-n{right:8px}' +
    '.nwl-ph .nwk-c{position:absolute;right:8px;bottom:8px;display:flex;align-items:center;gap:5px;padding:5px 8px;border-radius:8px;background:rgba(32,36,42,.78);color:#fff;font:500 12px/1.2 Roboto,system-ui,sans-serif;z-index:1;pointer-events:none}.nwl-ph .nwk-c svg{width:14px;height:14px;display:block}' +
    '.nwl-ph.nwk-w img{opacity:.65}';
  var STROKE = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" stroke-width="';
  var PIC = STROKE + '2"><rect x="3" y="7" width="14" height="13" rx="2"/><path d="M7 4h12a2 2 0 0 1 2 2v11"/></svg>';
  function arrow(d, name) {
    var b = D.createElement('button');
    b.type = 'button'; b.className = 'nwk-b ' + (d > 0 ? 'nwk-n' : 'nwk-p'); b.tabIndex = -1;
    b.setAttribute('data-d', d); b.setAttribute('aria-label', (d > 0 ? 'Next' : 'Previous') + ' photo of ' + name);
    b.innerHTML = STROKE + '2.4"><path d="' + (d > 0 ? 'M9 5l7 7-7 7' : 'M15 5l-7 7 7 7') + '"/></svg>';
    return b;
  }
  function count(c) {
    var e = c.querySelector('.nwk-c'); if (!e) return;
    e.innerHTML = PIC + '<span>' + ((AT[slugOf(c)] || 0) + 1) + ' of ' + total(c) + '</span>';
  }
  function undress(c) {
    [].forEach.call(c.querySelectorAll('.nwk-b,.nwk-c'), function (e) { e.parentNode.removeChild(e); });
    c.setAttribute('data-np', '1');
  }
  // A list is drawn again after a filter or a sort: its cards come back with
  // the arrows, on the photo they were left on.
  function dress(c) {
    var ph = c.querySelector('.nwl-ph'), im = photo(c), s = slugOf(c);
    if (!s || !im || ph.querySelector('.nwk-b') || total(c) < 2) return;
    ph.classList.add('nwk');
    ph.appendChild(arrow(-1, nameOf(c))); ph.appendChild(arrow(1, nameOf(c)));
    var e = D.createElement('span'); e.className = 'nwk-c'; e.setAttribute('aria-hidden', 'true'); ph.appendChild(e);
    if (AT[s] && LIST[s]) put(c, im, AT[s]);
    count(c);
  }
  function put(c, im, i) {
    var s = slugOf(c);
    if (!im.hasAttribute('data-nwk')) { FIRST[s] = [im.getAttribute('src'), im.getAttribute('srcset'), im.getAttribute('sizes'), im.alt]; im.setAttribute('data-nwk', '1'); }
    var f = FIRST[s];
    if (i) { im.removeAttribute('srcset'); im.removeAttribute('sizes'); im.src = LIST[s][i]; im.alt = nameOf(c) + ', photo ' + (i + 1); return; }
    if (f[2]) im.setAttribute('sizes', f[2]);
    if (f[1]) im.setAttribute('srcset', f[1]);
    im.src = f[0]; im.alt = f[3];
  }
  function step(c, d, how) {
    var s = slugOf(c), ph = c.querySelector('.nwl-ph');
    track(c, how);
    if (!LIST[s]) ph.classList.add('nwk-w');
    photos(s).then(function (l) {
      if (!l) return ph.classList.remove('nwk-w');
      if (l.length < 2) { ph.classList.remove('nwk-w'); return undress(c); }
      go(c, ((AT[s] || 0) + d + l.length) % l.length, d);
    });
  }
  // The photo on the card stays until the next one is here. Pressed quickly,
  // only the last one asked for is shown. A photo that is gone is left out.
  function go(c, i, d) {
    var s = slugOf(c), l = LIST[s], ph = c.querySelector('.nwl-ph'), im = photo(c), t;
    if (!im) return;
    AT[s] = i; count(c);
    if (!i) { ph.classList.remove('nwk-w'); put(c, im, 0); return ahead(l, d > 0 ? 1 : l.length - 1); }
    var u = l[i];
    t = new Image(); ph.classList.add('nwk-w');
    t.onload = function () { if (AT[s] !== i || l[i] !== u) return; ph.classList.remove('nwk-w'); put(c, im, i); ahead(l, (i + d + l.length) % l.length); };
    t.onerror = function () {
      var k = l.indexOf(u); if (k > 0) l.splice(k, 1);
      if (AT[s] !== i) return count(c);
      if (l.length < 2) { AT[s] = 0; put(c, im, 0); ph.classList.remove('nwk-w'); return undress(c); }
      go(c, d > 0 ? i % l.length : Math.max(0, i - 1), d);
    };
    t.src = u;
  }
  function ahead(l, i) { if (i) { var t = new Image(); t.src = l[i]; } }

  function cardOf(t) { return t && t.closest ? t.closest('.nwl-card[data-np]') : null; }
  var swiped = 0, x0 = null, y0 = 0;
  // Before the page's own listeners, so a press on an arrow is not counted
  // as opening the space.
  D.addEventListener('click', function (e) {
    var b = e.target.closest ? e.target.closest('.nwk-b') : null, c = cardOf(e.target);
    if (!c || !b && Date.now() - swiped > 500) return;
    e.preventDefault(); e.stopPropagation();
    if (b) step(c, +b.getAttribute('data-d'), 'arrow');
  }, true);
  D.addEventListener('touchstart', function (e) {
    var ph = e.target.closest ? e.target.closest('.nwl-ph.nwk') : null;
    x0 = null; if (!ph || e.touches.length !== 1) return;
    x0 = e.touches[0].clientX; y0 = e.touches[0].clientY;
  }, { passive: true });
  D.addEventListener('touchend', function (e) {
    if (x0 === null) return;
    var t = e.changedTouches[0], dx = t.clientX - x0, dy = t.clientY - y0, c = cardOf(e.target); x0 = null;
    if (!c || total(c) < 2 || Math.abs(dx) < 36 || Math.abs(dx) < Math.abs(dy) * 1.5) return;
    swiped = Date.now(); step(c, dx < 0 ? 1 : -1, 'swipe');
  }, { passive: true });
  D.addEventListener('keydown', function (e) {
    var c = D.activeElement;
    if ((e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') || e.altKey || e.ctrlKey || e.metaKey || !c || !c.matches || !c.matches('.nwl-card[data-np]') || total(c) < 2) return;
    e.preventDefault(); step(c, e.key === 'ArrowRight' ? 1 : -1, 'key');
  });
  // The mouse on its way to an arrow: the list of photos is ready by then.
  D.addEventListener('pointerover', function (e) {
    if (e.pointerType !== 'mouse' || !e.target.closest || !e.target.closest('.nwk-b')) return;
    var c = cardOf(e.target); if (c && !LIST[slugOf(c)]) photos(slugOf(c));
  });

  var st = D.createElement('style'); st.textContent = CSS; D.head.appendChild(st);
  var due = 0;
  function look() { due = 0; [].forEach.call(D.querySelectorAll('.nwl-card[data-np]'), dress); }
  new MutationObserver(function (ms) {
    if (due) return;
    for (var i = 0; i < ms.length; i++) {
      var t = ms[i].target;
      if (t.closest && !t.closest('.leaflet-container') && ms[i].addedNodes.length) { due = requestAnimationFrame(look); return; }
    }
  }).observe(D.documentElement, { childList: true, subtree: true });
  look();
})();
