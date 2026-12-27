/* One question on the pages people use to choose a space (migration 463):
 * "Did you find what you needed?" (Jonathan, 27 Dec 2026, option A: a quiet
 * box that never covers anything). Loaded by chat.js on the country, region,
 * location, coliving and space pages; never on articles.
 *  - On a list: after about 8 cards on a phone and 12 on a computer, since the
 *    longest lists are 70 screens tall. A shorter list: after the last card.
 *    locations.js and coliving-dir.js redraw their list and call nwAsk(grid).
 *  - On a space's page: under the details, above the nearby spaces.
 * Gone for good once answered, or once seen on three pages without an answer.
 */
(function () {
  'use strict';
  var URL_ = '__NW_SUPABASE_URL__', KEY = '__NW_SUPABASE_KEY__', STORE = 'nw-ask';
  if (URL_.indexOf('__') === 0 || KEY.indexOf('__') === 0 || window.nwAsk || window.top !== window.self) return;
  var path = location.pathname.toLowerCase().replace(/\/+$/, ''), m = /^\/(coworking|coliving|locations|region|country)(?:\/[a-z0-9-]+)?$/.exec(path);
  if (!m || path === '/coworking') return;
  var st = {};
  try { st = JSON.parse(localStorage.getItem(STORE) || '{}') || {}; } catch (e) {}
  if (st.done || (st.seen || []).length >= 3) return;
  function keep() { try { localStorage.setItem(STORE, JSON.stringify(st)); } catch (e) {} }
  var id = 'xxxxxxxx-xxxx-4xxx-8xxx-xxxxxxxxxxxx'.replace(/x/g, function () { return (Math.random() * 16 | 0).toString(16); });
  var phone = window.innerWidth < 768, box = null, what = [];
  var CHIPS = ['Prices', 'WiFi speed', 'Opening hours', 'A space that suits me', 'Something else'];

  function track(ev, p) { try { p = p || {}; p.kind = m[1]; window.posthog.capture(ev, p); } catch (e) {} }
  function save(answer, words) {
    return fetch(URL_ + '/rest/v1/rpc/page_ask', {
      method: 'POST', keepalive: true, headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_id: id, p_page: path, p_answer: answer, p_missing: what, p_words: words || '', p_phone: phone })
    }).then(function (r) { if (!r.ok) throw new Error(); });
  }
  function thanks() {
    box.innerHTML = '<h2 tabindex="-1" style="margin-bottom:6px">Thank you</h2><p role="status">We read every answer and use it to make these pages better.</p>';
    box.firstChild.focus({ preventScroll: true });
  }
  function make() {
    var css = document.createElement('style');
    css.textContent = '.nw-ask{grid-column:1/-1;box-sizing:border-box;width:100%;min-width:0;margin:8px 0;padding:22px 20px;border:1px solid #E3E5E8;border-radius:8px;background:#F7F8FA;color:#2C2C2C;font-family:Roboto,system-ui,sans-serif;text-align:left}' +
      '.nw-ask h2{margin:0 0 14px;padding:0;font:700 20px/1.3 Roboto,system-ui,sans-serif;color:#2C2C2C;outline:0}.nw-ask p{margin:0;font-size:16px;line-height:1.5;color:#4A525C}' +
      '.nw-ask .b{min-height:48px;padding:0 22px;border:1px solid #C4CAD1;border-radius:8px;background:#fff;color:#2C2C2C;font:600 16px/1.2 Roboto,system-ui,sans-serif;cursor:pointer}.nw-ask .b:hover{border-color:#FF444F}' +
      '.nw-ask .two,.nw-ask .ch{display:flex;flex-wrap:wrap;gap:10px}.nw-ask .two .b{min-width:128px}.nw-ask .ch .b{min-height:44px;padding:0 14px;font-weight:500;font-size:15px}' +
      '.nw-ask .b[aria-pressed=true]{border-color:#FF444F;background:#FFF1F2}.nw-ask textarea{display:block;box-sizing:border-box;width:100%;max-width:560px;min-height:84px;margin:14px 0;padding:12px;border:1px solid #C4CAD1;border-radius:8px;background:#fff;color:#2C2C2C;font:400 16px/1.4 Roboto,system-ui,sans-serif;resize:vertical}' +
      '.nw-ask .r{min-height:48px;padding:0 28px;border:0;border-radius:8px;background:#FF444F;color:#fff;font:700 16px/1.2 Roboto,system-ui,sans-serif;cursor:pointer}.nw-ask .r:hover{background:#E63B45}.nw-ask .r[disabled]{opacity:.6}.nw-ask .er{margin:10px 0 0}' +
      '.nw-ask :focus-visible{outline:3px solid #FF444F;outline-offset:2px}.listing-wrapper>.nw-ask{flex:0 0 100%}' +
      '@media (max-width:767px){.nw-ask .two .b{flex:1 1 0;min-width:0}.nw-ask .r{width:100%}}';
    document.head.appendChild(css);
    box = document.createElement('section');
    box.className = 'nw-ask';
    box.setAttribute('aria-label', 'One question');
    box.innerHTML = '<h2>Did you find what you needed?</h2><div class="two"><button type="button" class="b" data-y="yes">Yes</button><button type="button" class="b" data-y="no">Not yet</button></div>';
    box.addEventListener('click', function (e) {
      var b = e.target.closest('button'); if (!b) return;
      if (b.hasAttribute('data-y')) {
        var y = b.getAttribute('data-y');
        st.done = true; keep(); track('page_ask_answer', { answer: y });
        save(y).catch(function () {});
        if (y === 'yes') return thanks();
        box.innerHTML = '<h2 tabindex="-1">What was missing?</h2><div class="ch">' + CHIPS.map(function (c) { return '<button type="button" class="b" aria-pressed="false">' + c + '</button>'; }).join('') +
          '</div><textarea maxlength="600" aria-label="Tell us more (optional)" placeholder="Tell us more (optional)"></textarea><button type="button" class="r">Send</button>';
        box.firstChild.focus({ preventScroll: true });
      } else if (b.classList.contains('r')) {
        var t = box.querySelector('textarea').value.trim();
        b.disabled = true;
        save('no', t).then(function () { track('page_ask_missing', { missing: what.join(', '), words: !!t }); thanks(); }, function () {
          b.disabled = false;
          if (!box.querySelector('.er')) box.insertAdjacentHTML('beforeend', '<p class="er" role="alert">That did not send. Please try again.</p>');
        });
      } else {
        var on = b.getAttribute('aria-pressed') !== 'true';
        b.setAttribute('aria-pressed', on);
        what = [].map.call(box.querySelectorAll('.ch [aria-pressed=true]'), function (x) { return x.textContent; });
      }
    });
    if ('IntersectionObserver' in window) {
      var io = new IntersectionObserver(function (es) {
        if (!es.some(function (x) { return x.isIntersecting; })) return;
        io.disconnect(); track('page_ask_seen');
        if (!st.done) { st.seen = (st.seen || []).filter(function (x) { return x !== path; }).concat(path); keep(); }
      }, { threshold: 0.6 });
      io.observe(box);
    }
  }

  // After whole rows only, so the list keeps no gap above the box.
  window.nwAsk = function (grid) {
    if (!grid) return;
    if (box && box.parentNode) box.parentNode.removeChild(box);
    var cards = grid.querySelectorAll('.nwl-card'), i = (window.innerWidth < 768 ? 8 : 12) - 1;
    if (!cards.length) return;
    if (!box) make();
    if (cards.length <= i + 3) { grid.appendChild(box); return; }
    for (; i < cards.length - 1; i++) {
      var a = cards[i], n = a.nextElementSibling;
      if (!n || n.offsetTop > a.offsetTop + a.offsetHeight / 2) break;
    }
    grid.insertBefore(box, cards[i].nextSibling);
  };
  // A space's own page, once its layout is ready.
  function onSpace() {
    var host = document.querySelector('.left-column .div-block-80'), near = document.querySelector('.nwv2-nearby');
    if (!host || !document.querySelector('.nwv2-facts,.nwv2-pick')) return;
    if (!box) make();
    if (near && near.parentNode === host) { if (box.nextSibling !== near) host.insertBefore(box, near); }
    else if (box.parentNode !== host || box.nextElementSibling) host.appendChild(box);
  }
  function look() {
    var grid = document.querySelector('.nwl-body .nwl-grid') || document.querySelector('.nwl-grid');
    if (grid) { if (!box || !box.parentNode) window.nwAsk(grid); } else onSpace();
  }
  // The page draws itself in parts, so the box settles over the first seconds;
  // it is far below the first screen and nothing is on screen when it moves.
  var n = 0, t = setInterval(function () { look(); if (++n > 9) clearInterval(t); }, 1200);
})();
