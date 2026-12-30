/* Nomadwise chat box (migration 190).
 *
 * Loaded on every nomadwise.io page from https://nomadmaps.io/chat.js,
 * but shown only on the homepage, About us, the coworking listing pages
 * and the Country, Region and Location pages, and on the few blog
 * articles chosen in Nomad Maps (Chats, Website, Blog articles;
 * migration 192). Never on the other articles and guides, where it
 * would get in the way of the reading and the affiliate links
 * (Jonathan, 20 Oct 2026). On a blog article it offers help with the
 * guide ("Need a hand with anything?"), not coworking.
 * A round button bottom right; tapping it opens the chat. The visitor's
 * chat key lives in their browser (localStorage), so a chat carries on
 * across pages and visits. Answers come from Nomadwise's assistant, or
 * from Jonathan once he takes a chat over in Nomad Maps (Chats,
 * Website).
 *
 * A returning visitor starts afresh (migration 206): when the last chat
 * has been quiet for 30 minutes, or they press "New chat", the box begins
 * again ("Welcome back!") and the old chat stays in Nomad Maps, linked
 * to the new one, which keeps how to reach them. A new chat is the
 * default (Jonathan, 22 Oct 2026): someone reading a few articles in a
 * row keeps the same chat, someone coming back later starts over.
 *
 * Light on the database: nothing is asked until the visitor writes;
 * then the box looks for an answer every 2 seconds while one is on its
 * way, every 10 seconds while the box is open, and stops when it is
 * closed, the tab is hidden, or nothing has happened for 15 minutes.
 *
 * The build fills in the two values below (scripts/export_map.py).
 */
/* "Did you find what you needed?" (ask.js, migration 463), on the pages
 * people use to choose a space. Never on articles.
 */
(function () {
  try {
    if (window.top !== window.self || !/^\/(coworking|coliving|locations|region|country)(\/[a-z0-9-]+)?\/?$/i.test(location.pathname)) return;
    var s = document.createElement('script'); s.src = 'https://nomadmaps.io/ask.js'; s.async = true; document.head.appendChild(s);
  } catch (e) {}
})();
/* People or robots on the coliving pages (Jonathan, 29 Dec 2026): the first
 * time somebody moves the mouse, taps, turns the wheel or presses a key, one
 * coliving_human goes to PostHog. Robots that only load the page never send
 * it. The phone alert, the Visitors list and the daily email go by it.
 * Two signs at least two seconds apart since 30 Dec 2026: a robot moved the
 * mouse as the page opened, was gone in two seconds and set off two alerts.
 */
(function () {
  try {
    if (window.top !== window.self || navigator.webdriver || !/^\/coliving(\/[a-z0-9-]+)?\/?$/i.test(location.pathname)) return;
    var E = ['pointermove', 'pointerdown', 'touchstart', 'wheel', 'keydown'], moves = 0, t0 = Date.now(), first = 0, O = { capture: true, passive: true };
    function on(e) {
      if (!e.isTrusted || (e.type === 'pointermove' && ++moves < 3)) return;
      if (!first) first = Date.now();
      if (Date.now() - first < 2000) return;
      E.forEach(function (k) { window.removeEventListener(k, on, O); });
      var tries = 0, p = { how: e.type, after: Math.round((Date.now() - t0) / 1000) };
      (function send() {
        if (window.posthog && window.posthog.capture && window.posthog.__loaded !== false) return window.posthog.capture('coliving_human', p);
        if (++tries < 40) setTimeout(send, 500);
      })();
    }
    E.forEach(function (k) { window.addEventListener(k, on, O); });
  } catch (e) {}
})();
/* Photos to flick through on the cards of the lists (cardpics.js, Jonathan,
 * 29 Dec 2026; live on his "go ahead" the same day). PICS_LIVE false is the
 * off switch: then only a tab opened with ?pics=1 has them. ?pics=0 leaves
 * them out of that tab either way.
 */
(function () {
  try {
    var PICS_LIVE = true, q = /[?&]pics=([01])(?:&|$)/.exec(location.search), f = null;
    if (window.top !== window.self || !/^\/(coliving|locations|region|country)(\/[a-z0-9-]+)?\/?$/i.test(location.pathname)) return;
    try { if (q) sessionStorage.setItem('nw_pics', q[1]); f = sessionStorage.getItem('nw_pics'); } catch (e) { f = q ? q[1] : null; }
    if (f === '0' || (f !== '1' && !PICS_LIVE)) return;
    var s = document.createElement('script'); s.src = 'https://nomadmaps.io/cardpics.js'; s.async = true; document.head.appendChild(s);
  } catch (e) {}
})();
/* /coliving used to send people to the home page, for good (a 301), and a
 * browser keeps that: whoever had been there before 24 Dec 2026 still landed
 * on the home page (Jonathan, 25 Dec 2026). Looks only in the browser's own
 * memory, so nobody else loads anything, and has it forget the old answer.
 * Can go in 2028.
 */
(function () {
  try {
    if (window.top !== window.self || !window.fetch || !/(^|\.)nomadwise\.io$/.test(location.hostname)) return;
    fetch('/coliving', { cache: 'only-if-cached', mode: 'same-origin', redirect: 'manual' }).then(function (r) {
      if (r.type === 'opaqueredirect') return fetch('/coliving', { cache: 'reload' });
    }).catch(function () {});
  } catch (e) {}
})();

/* The new /insurance page (web/insurance.js). LIVE for everyone since
 * 18 Dec 2026 (Jonathan: "can we put it live"). ?ins=0 shows the old page
 * for that browser tab, ?ins=1 switches back. To turn the new page off for
 * all visitors, set INS_LIVE to false: it then shows only with ?ins=1.
 * The old cards are hidden straight away so they do not flash before the
 * new page draws; if insurance.js does not arrive within 4 seconds they
 * come back, so the page is never left empty.
 */
(function () {
  var INS_LIVE = true;
  try {
    if (!/^\/insurance\/?$/.test(location.pathname) || window.top !== window.self) return;
    var q = /[?&]ins=([01])(?:&|$)/.exec(location.search), f = null;
    try { if (q) sessionStorage.setItem('nw_ins', q[1]); f = sessionStorage.getItem('nw_ins'); } catch (e) { f = q ? q[1] : null; }
    if (f === '0' || (!INS_LIVE && f !== '1')) return;
    var pre = document.createElement('style');
    pre.id = 'nwins-pre';
    pre.textContent = '.quick_stack_insurance,.container-12>._5th_column{visibility:hidden}';
    document.head.appendChild(pre);
    setTimeout(function () { if (!document.getElementById('nwins') && pre.parentNode) pre.parentNode.removeChild(pre); }, 4000);
    var cs = document.currentScript;
    var from = cs && cs.src ? cs.src.replace(/chat\.js.*$/, '') : 'https://nomadmaps.io/';
    var s = document.createElement('script');
    s.src = from + 'insurance.js';
    s.async = true;
    s.onerror = function () { if (pre.parentNode) pre.parentNode.removeChild(pre); };
    document.head.appendChild(s);
  } catch (e) {}
})();

/* Christmas snow (Jonathan, 16 Dec 2026). Light snowfall over the page,
 * the way thetrainline.com does it. It lives in this file because this
 * is the one script every nomadwise.io page already loads.
 *
 *   SNOW_LIVE false  only where the address has ?snow=1 (kept for that
 *                    browser tab; ?snow=0 turns it off again).
 *   SNOW_LIVE true   every visitor, on every page, blog articles included
 *                    (Jonathan, 16 Dec 2026).
 * It stops by itself: nothing is drawn from 26 Dec 2026 on (the
 * visitor's own clock). This block can then be deleted.
 * Clicks pass straight through it, it starts after the page has loaded,
 * pauses while the tab is hidden, and is skipped for anyone whose device
 * asks for less motion.
 */
(function () {
  try {
    var SNOW_LIVE = false; // off for everyone (Jonathan, 18 Dec 2026)
    if (new Date() >= new Date(2026, 11, 26) || window.__nwSnow) return;
    if (window.top !== window.self) return;
    var q = /[?&]snow=([01])(?:&|$)/.exec(location.search), pv = null;
    try { if (q) sessionStorage.setItem('nw_snow', q[1]); pv = sessionStorage.getItem('nw_snow'); } catch (e) { pv = q ? q[1] : null; }
    if (pv === '0') return;
    if (pv !== '1' && !SNOW_LIVE) return;
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    window.__nwSnow = true;
    var start = function () {
      var cv = document.createElement('canvas'), cx = cv.getContext && cv.getContext('2d');
      if (!cx) return;
      cv.setAttribute('aria-hidden', 'true');
      cv.style.cssText = 'position:fixed;left:0;top:0;width:100%;height:100%;pointer-events:none;z-index:950';
      document.body.appendChild(cv);
      var W = 0, H = 0, D = 1, F = [], last = 0, raf = 0;
      function flake(top) {
        var r = 1.2 + Math.random() * 2.2;
        return { x: Math.random() * W, y: top ? -8 : Math.random() * H, r: r,
          v: 18 + r * 11 + Math.random() * 10, a: Math.random() * 6.28, s: 0.4 + Math.random() * 0.8,
          o: 0.45 + Math.random() * 0.4 };
      }
      function size() {
        W = window.innerWidth; H = window.innerHeight; D = Math.min(window.devicePixelRatio || 1, 2);
        cv.width = W * D; cv.height = H * D; cx.setTransform(D, 0, 0, D, 0, 0);
        var n = Math.max(12, Math.min(60, Math.round(W / 26)));
        while (F.length < n) F.push(flake(false));
        F.length = n;
      }
      function tick(t) {
        raf = requestAnimationFrame(tick);
        var dt = Math.min((t - (last || t)) / 1000, 0.05); last = t;
        cx.clearRect(0, 0, W, H);
        for (var i = 0; i < F.length; i++) {
          var f = F[i];
          f.y += f.v * dt; f.a += f.s * dt; f.x += Math.sin(f.a) * 12 * dt;
          if (f.y > H + 8) F[i] = f = flake(true);
          cx.globalAlpha = f.o;
          cx.fillStyle = '#FFFFFF'; cx.beginPath(); cx.arc(f.x, f.y, f.r + 0.6, 0, 6.2832); cx.fill();
          cx.fillStyle = '#A9BDD4'; cx.beginPath(); cx.arc(f.x, f.y, f.r, 0, 6.2832); cx.fill();
        }
      }
      size();
      window.addEventListener('resize', size);
      document.addEventListener('visibilitychange', function () {
        cancelAnimationFrame(raf); last = 0;
        if (!document.hidden) raf = requestAnimationFrame(tick);
      });
      if (!document.hidden) raf = requestAnimationFrame(tick);
    };
    if (document.readyState === 'complete') setTimeout(start, 300);
    else window.addEventListener('load', function () { setTimeout(start, 300); });
  } catch (e) {}
})();

/* The old newsletter bar at the top of the home page (Kit form fe4012e290,
 * "Newsletter Footer Form") is archived in Kit, but its code is still in the
 * home page's own custom code in Webflow. It is not shown (Jonathan, 28 Dec
 * 2026: "yes go ahead"). The footer box and the pop-up are other forms and are
 * not touched. Any other Kit bar sits in front of the site menu (.nwh, 990).
 * This rule can go once the script tag is out of the home page. */
(function () {
  try {
    var st = document.createElement('style');
    st.textContent = '.formkit-sticky-bar{z-index:1000 !important}' +
      '.formkit-sticky-bar .formkit-form[data-uid="fe4012e290"]{display:none !important}';
    // A rule of its own: a browser that does not know :has() drops only this one.
    var st2 = document.createElement('style');
    st2.textContent = '.formkit-sticky-bar:has(.formkit-form[data-uid="fe4012e290"]){display:none !important}';
    var to = document.head || document.documentElement;
    to.appendChild(st); to.appendChild(st2);
  } catch (e) {}
})();

/* Newsletter pop-up wording on the coworking directory pages (Jonathan,
 * 23 Dec 2026: "the wording that appears isnt really relevant as its
 * mentioning esims"). The Kit pop-up (form 929650d89c) on location, region
 * and country pages talks about eSIM discount codes. On those pages only,
 * the words are swapped for a places-to-work message that matches the footer
 * box. Blog articles keep Kit's own wording. Nothing changes in Kit: same
 * form, same list, same fields.
 *   NLP_LIVE false  only where the address has ?nlp=1 (kept for that tab)
 *   NLP_LIVE true   every visitor on those pages
 * ?nlp=0 shows Kit's own wording in that tab either way. */
(function () {
  try {
    var NLP_LIVE = true; // live for every visitor (Jonathan, 23 Dec 2026: "go live")
    if (!/^\/(locations|region|country)\/[^\/]+\/?$/i.test(location.pathname || '') || window.top !== window.self) return;
    var q = /[?&]nlp=([01])(?:&|$)/.exec(location.search), f = null;
    try { if (q) sessionStorage.setItem('nw_nlp', q[1]); f = sessionStorage.getItem('nw_nlp'); } catch (e) { f = q ? q[1] : null; }
    if (f === '0' || (f !== '1' && !NLP_LIVE)) return;
    var HEAD = 'Working remotely?<br>Get new cafes and coworking spaces in your inbox';
    var BTN = 'Keep me posted';
    var DONE = 'Almost there! Check your inbox and confirm your email.';
    function apply() {
      var form = document.querySelector('form[data-uid="929650d89c"]');
      if (!form) return null;
      var h = form.querySelector('.formkit-header h2');
      if (h && h.getAttribute('data-nw') !== '1') { h.innerHTML = HEAD; h.setAttribute('data-nw', '1'); }
      var b = form.querySelector('.formkit-submit span');
      if (b && b.textContent !== BTN) b.textContent = BTN;
      var ok = form.querySelector('.formkit-alert-success');
      if (ok && ok.textContent !== DONE) ok.textContent = DONE;
      return form;
    }
    var watched = null;
    function run() {
      var form = apply();
      if (form && watched !== form && window.MutationObserver) {
        watched = form;
        new MutationObserver(apply).observe(form, { childList: true, subtree: true });
      }
      return form;
    }
    if (!run() && window.MutationObserver) {
      var mo = new MutationObserver(function () { if (run()) mo.disconnect(); });
      mo.observe(document.documentElement, { childList: true, subtree: true });
      setTimeout(function () { try { mo.disconnect(); } catch (e) {} }, 60000);
    }
  } catch (e) {}
})();

(function () {
  'use strict';
  var URL_ = '__NW_SUPABASE_URL__';
  var KEY = '__NW_SUPABASE_KEY__';
  if (URL_.indexOf('__') === 0 || KEY.indexOf('__') === 0) return;
  if (window.__nwChat) return;

  // Where the chat box shows: / , /about-us, /coworking/<listing>,
  // /country/<country>, /region/<region>, /locations/<location>, and
  // the blog articles on the list kept in Nomad Maps.
  var path = (location.pathname || '/').replace(/\/+$/, '') || '/';
  var core = path === '/' || path === '/about-us' ||
    /^\/(coworking|coliving|country|region|locations)\/[^\/]+$/.test(path);
  var BLOG = !core && /^\/blog\/[a-z0-9-]+$/.test(path.toLowerCase());
  if (!core && !BLOG) return;
  window.__nwChat = true;

  var RED = '#FF444F', INK = '#142032', BG = '#F7F7F7';
  var STORE = 'nw-chat';
  var state = load();
  var open = false, busy = false, typing = false, mode = 'bot';
  var pollTimer = null, waitingSince = 0, lastActivity = Date.now();
  var shown = {};

  var FRESH_AFTER = 30 * 60000; // quiet this long: a new chat
  function load() {
    try {
      var s = JSON.parse(localStorage.getItem(STORE) || '{}');
      if (s && s.token) {
        var last = s.last || s.at || 0;
        if (Date.now() - last > FRESH_AFTER) {
          return { token: null, after: 0, msgs: [], prev: s.token };
        }
        return s;
      }
      if (s && s.prev) return { token: null, after: 0, msgs: [], prev: s.prev };
    } catch (e) {}
    return { token: null, after: 0, msgs: [] };
  }
  function save() {
    try {
      localStorage.setItem(STORE, JSON.stringify({
        token: state.token, after: state.after,
        msgs: state.msgs.slice(-60), at: Date.now(),
        last: state.last || Date.now(), prev: state.prev || null
      }));
    } catch (e) {}
  }
  // "New chat": the conversation so far stays with us; the box begins
  // again.
  function fresh() {
    if (busy) return;
    if (!state.token && !state.msgs.length) return;
    if (pollTimer) clearTimeout(pollTimer);
    pollTimer = null;
    state = { token: null, after: 0, msgs: [], prev: state.token || state.prev };
    shown = {};
    mode = 'bot';
    typing = false;
    waitingSince = 0;
    save();
    render();
    try { input.focus(); } catch (e) {}
  }
  function uuid() {
    if (window.crypto && crypto.randomUUID) return crypto.randomUUID();
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function (c) {
      var r = Math.random() * 16 | 0;
      return (c === 'x' ? r : (r & 3 | 8)).toString(16);
    });
  }
  // Counted in the site's analytics (PostHog), when it is on the page:
  // the box opened, and a chat started, so we can see whether people
  // who chatted then went on to a provider.
  function track(name) {
    try {
      if (window.posthog && typeof window.posthog.capture === 'function') {
        window.posthog.capture(name, { chat_page: BLOG ? 'blog' : 'site' });
      }
    } catch (e) {}
  }

  // On a blog article: what the guide says, for the assistant. Its
  // title and headings, the start of the text, and the names on the
  // buttons that lead to providers.
  function outline() {
    if (!BLOG) return null;
    var out = [], seen = {};
    function add(t) {
      t = String(t || '').replace(/\s+/g, ' ').trim();
      if (t && !seen[t]) { seen[t] = true; out.push(t); }
    }
    try {
      var h1 = document.querySelector('h1');
      if (h1) add('Title: ' + h1.textContent);
      var hs = document.querySelectorAll('h2, h3');
      for (var i = 0; i < hs.length && i < 50; i++) {
        add((hs[i].tagName === 'H2' ? '- ' : '-- ') + hs[i].textContent);
      }
      var links = document.querySelectorAll('a[href^="http"]'), names = [];
      for (var j = 0; j < links.length && names.length < 25; j++) {
        var a = links[j];
        if (/nomadwise|nomadmaps/i.test(a.hostname || '') || host.contains(a)) continue;
        var t = (a.textContent || '').replace(/\s+/g, ' ').trim();
        if (t && t.length < 80 && names.indexOf(t) < 0) names.push(t);
      }
      if (names.length) add('Buttons and links to providers: ' + names.join(' | '));
      var body = document.querySelector('.w-richtext');
      if (body) add('Opening text: ' + (body.innerText || body.textContent || '').slice(0, 1800));
    } catch (e) {}
    // Nothing found: keep what was read before.
    return out.length ? out.join('\n').slice(0, 3900) : null;
  }

  function rpc(name, args) {
    return fetch(URL_.replace(/\/$/, '') + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: {
        'apikey': KEY, 'Authorization': 'Bearer ' + KEY,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify(args)
    }).then(function (r) {
      return r.json().then(function (j) {
        if (!r.ok) throw new Error((j && j.message) || 'Something went wrong.');
        return j;
      });
    });
  }

  // ------------------------------------------------------------ view
  var host = document.createElement('div');
  host.id = 'nw-chat';
  var root = host.attachShadow ? host.attachShadow({ mode: 'open' }) : host;
  root.innerHTML =
    '<style>' +
    ':host{all:initial}' +
    '*{box-sizing:border-box;font-family:Roboto,system-ui,-apple-system,"Segoe UI",sans-serif}' +
    '.btn{position:fixed;right:18px;bottom:18px;width:58px;height:58px;border-radius:50%;background:' + RED + ';border:0;cursor:pointer;box-shadow:0 6px 20px rgba(20,32,50,.25);z-index:2147483000;display:flex;align-items:center;justify-content:center}' +
    '.btn svg{width:28px;height:28px;fill:#fff}' +
    '.dot{position:absolute;top:4px;right:4px;width:12px;height:12px;border-radius:50%;background:' + INK + ';border:2px solid #fff;display:none}' +
    '.panel{position:fixed;right:18px;bottom:88px;width:370px;max-width:calc(100vw - 24px);height:560px;max-height:calc(100vh - 110px);background:#fff;border-radius:16px;box-shadow:0 12px 40px rgba(20,32,50,.25);z-index:2147483001;display:none;flex-direction:column;overflow:hidden;color:' + INK + '}' +
    '.panel.on{display:flex}' +
    '.head{background:' + INK + ';color:#fff;padding:14px 16px;display:flex;align-items:center;gap:10px}' +
    '.head b{font-size:16px;display:block}.head span{font-size:12px;opacity:.8}' +
    '.x{background:none;border:0;color:#fff;font-size:24px;cursor:pointer;line-height:1;padding:0 4px}' +
    '.new{margin-left:auto;background:rgba(255,255,255,.12);border:0;color:#fff;font-size:12px;font-weight:600;border-radius:12px;padding:5px 10px;cursor:pointer;display:none}' +
    '.new:hover{background:rgba(255,255,255,.22)}' +
    '.list{flex:1;overflow-y:auto;padding:14px;background:' + BG + '}' +
    '.m{max-width:85%;margin:0 0 10px;padding:9px 12px;border-radius:14px;font-size:14px;line-height:1.45;white-space:pre-wrap;word-wrap:break-word}' +
    '.them{background:#fff;border:1px solid rgba(20,32,50,.08);border-bottom-left-radius:4px}' +
    '.me{background:' + INK + ';color:#fff;margin-left:auto;border-bottom-right-radius:4px}' +
    '.who{font-size:11px;font-weight:700;color:#5C6773;margin:0 0 3px}' +
    '.m a{color:' + RED + ';font-weight:600}' +
    '.me a{color:#fff;text-decoration:underline}' +
    '.chips{display:flex;flex-wrap:wrap;gap:6px;margin:4px 0 10px}' +
    '.chip{background:#fff;border:1px solid ' + RED + ';color:' + RED + ';border-radius:16px;padding:6px 12px;font-size:13px;font-weight:600;cursor:pointer}' +
    '.typing{font-size:12px;color:#5C6773;margin:0 0 10px;display:none}' +
    '.err{font-size:12.5px;color:' + RED + ';padding:6px 14px 0;display:none}' +
    '.foot{border-top:1px solid rgba(20,32,50,.08);padding:10px;display:flex;gap:8px;align-items:flex-end;background:#fff}' +
    'textarea{flex:1;resize:none;border:1px solid rgba(20,32,50,.18);border-radius:10px;padding:9px 10px;font-size:14px;line-height:1.4;max-height:110px;min-height:40px;color:' + INK + ';outline:none}' +
    'textarea:focus{border-color:' + INK + '}' +
    '.send{background:' + RED + ';color:#fff;border:0;border-radius:10px;padding:0 14px;height:40px;font-weight:700;font-size:14px;cursor:pointer}' +
    '.send:disabled{opacity:.5;cursor:default}' +
    '.note{font-size:11px;color:#5C6773;padding:0 12px 9px;background:#fff;line-height:1.35}' +
    '@media (max-width:520px){.panel{right:0;left:0;bottom:0;width:100%;max-width:100%;height:85vh;max-height:85vh;border-radius:16px 16px 0 0}.btn{right:14px;bottom:calc(14px + var(--nw-chat-lift,0px))}}' +
    '</style>' +
    '<button class="btn" aria-label="Chat with Nomadwise"><svg viewBox="0 0 24 24"><path d="M4 4h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H8l-4 4V6a2 2 0 0 1 2-2z"/></svg><i class="dot"></i></button>' +
    '<div class="panel" role="dialog" aria-label="Chat with Nomadwise">' +
    '<div class="head"><div><b>Nomadwise</b><span>' +
    (BLOG ? 'Questions about this article? Ask us' : 'Ask us about places to work, or your listing') +
    '</span></div><button class="new" aria-label="Start a new chat">New chat</button><button class="x" aria-label="Close">&times;</button></div>' +
    '<div class="list"></div>' +
    '<div class="err"></div>' +
    '<div class="foot"><textarea rows="1" maxlength="800" placeholder="Write a message"></textarea><button class="send">Send</button></div>' +
    '<div class="note">Our assistant answers first; Jonathan from the team reads every chat and can join in. Chats are kept so we can help you.</div>' +
    '</div>';
  var $ = function (s) { return root.querySelector(s); };
  var btn = $('.btn'), dot = $('.dot'), panel = $('.panel'), list = $('.list');
  var newBtn = $('.new');
  var input = $('textarea'), sendBtn = $('.send'), err = $('.err');

  function esc(t) {
    return String(t || '').replace(/[&<>"]/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c];
    });
  }
  function linkify(t) {
    return esc(t).replace(/https?:\/\/[^\s<]+[^\s<.,;:!?)\]]/g, function (u) {
      return '<a href="' + u + '" target="_blank" rel="noopener">' + u + '</a>';
    });
  }
  function bubble(role, author, body) {
    var d = document.createElement('div');
    d.className = 'm ' + (role === 'visitor' ? 'me' : 'them');
    d.innerHTML = (role === 'team' && author ? '<div class="who">' + esc(author) + '</div>' : '') + linkify(body);
    return d;
  }
  var typingEl = document.createElement('div');
  typingEl.className = 'typing';
  typingEl.textContent = 'Writing...';

  function render() {
    list.innerHTML = '';
    newBtn.style.display = state.msgs.length ? 'block' : 'none';
    var back = !!state.prev && !state.msgs.length;
    list.appendChild(bubble('bot', null, BLOG
      ? (back ? 'Welcome back! Need a hand with anything, or have a question about this article?'
              : 'Need a hand with anything, or have a question about this article?')
      : (back ? 'Welcome back! Looking for a good place to work, or is it about your cafe or coworking space?'
              : 'Hi! I am Nomadwise\'s assistant. Looking for a good place to work, or do you run a cafe or coworking space?')));
    if (!state.msgs.length) {
      var chips = document.createElement('div');
      chips.className = 'chips';
      (BLOG
        ? [['Help me choose', 'Can you help me choose?']]
        : [['I run a cafe or coworking space', 'I run a cafe or coworking space.'],
           ['I am looking for a place to work', 'I am looking for a place to work.']]).forEach(function (c) {
        var b = document.createElement('button');
        b.className = 'chip';
        b.textContent = c[0];
        b.onclick = function () { send(c[1]); };
        chips.appendChild(b);
      });
      list.appendChild(chips);
    }
    state.msgs.forEach(function (m) { list.appendChild(bubble(m.role, m.author, m.body)); });
    typingEl.style.display = typing ? 'block' : 'none';
    list.appendChild(typingEl);
    list.scrollTop = list.scrollHeight;
  }

  function take(view) {
    if (!view) return false;
    mode = view.mode || mode;
    typing = !!view.typing;
    if (typing && !waitingSince) waitingSince = Date.now();
    var fresh = false;
    (view.messages || []).forEach(function (m) {
      if (shown[m.id]) return;
      shown[m.id] = true;
      if (m.id > state.after) state.after = m.id;
      state.msgs.push({ id: m.id, role: m.role, author: m.author, body: m.body });
      if (m.role !== 'visitor') fresh = true;
    });
    if (fresh) {
      lastActivity = Date.now();
      state.last = Date.now();
      if (!open) dot.style.display = 'block';
    }
    save();
    render();
    return fresh;
  }

  // ------------------------------------------------------------ talk
  function send(text) {
    text = String(text || '').trim();
    if (!text || busy) return;
    busy = true;
    sendBtn.disabled = true;
    err.style.display = 'none';
    if (!state.token) {
      state.token = uuid();
      track('nw_chat_started');
    }
    var temp = { id: -Date.now(), role: 'visitor', body: text };
    state.msgs.push(temp);
    typing = true;
    render();
    state.last = Date.now();
    var args = {
      p_token: state.token, p_body: text,
      p_page: location.href.slice(0, 500), p_title: document.title.slice(0, 200),
      p_after: state.after, p_outline: outline()
    };
    // The first message of a returning visitor's new chat: the last
    // chat's key, so the two are linked in Nomad Maps.
    if (state.prev && !state.after) args.p_prev = state.prev;
    var mine = state;
    rpc('site_chat_send', args).then(function (view) {
      if (state !== mine) return; // a new chat was started meanwhile
      state.prev = null;
      state.msgs = state.msgs.filter(function (m) { return m !== temp; });
      input.value = '';
      input.style.height = '';
      lastActivity = Date.now();
      waitingSince = Date.now();
      take(view);
      schedule();
    }).catch(function (e) {
      if (state !== mine) return;
      state.msgs = state.msgs.filter(function (m) { return m !== temp; });
      typing = false;
      render();
      input.value = text;
      err.textContent = e.message || 'That did not send. Please try again.';
      err.style.display = 'block';
    }).then(function () {
      busy = false;
      sendBtn.disabled = false;
    });
  }

  function poll() {
    pollTimer = null;
    if (!state.token || document.hidden) return schedule();
    var tok = state.token;
    rpc('site_chat_poll', { p_token: state.token, p_after: state.after })
      // dropped if a new chat was started while it was on its way
      .then(function (view) { if (state.token === tok) take(view); })
      .catch(function () {})
      .then(schedule);
  }

  // How soon to look again, if at all.
  function schedule() {
    if (pollTimer) clearTimeout(pollTimer);
    pollTimer = null;
    if (!state.token) return;
    var idle = Date.now() - lastActivity;
    var delay = null;
    if (typing && Date.now() - waitingSince < 90000) delay = 2000;
    else if (open && idle < 15 * 60000) delay = 10000;
    else if (mode === 'team' && idle < 15 * 60000) delay = 30000;
    if (delay !== null) pollTimer = setTimeout(poll, delay);
  }

  function toggle(on) {
    open = on;
    panel.classList.toggle('on', on);
    if (on) {
      track('nw_chat_opened');
      dot.style.display = 'none';
      lastActivity = Date.now();
      render();
      setTimeout(function () { try { input.focus(); } catch (e) {} }, 50);
      if (state.token) poll();
    } else {
      schedule();
    }
  }

  btn.onclick = function () { toggle(!open); };
  $('.x').onclick = function () { toggle(false); };
  newBtn.onclick = fresh;
  // "Send us a message" under a listing page's claim line (Jonathan,
  // 16 Dec 2026, after Attendant Coffee Roasters could only find the
  // chat on About Us): opens the chat, also on a listing page where
  // the bubble no longer shows by itself.
  window.nwChatOpen = function () {
    if (!host.parentNode) document.body.appendChild(host);
    document.body.classList.add('nwv2-chat');
    toggle(true);
  };
  sendBtn.onclick = function () { send(input.value); };
  input.addEventListener('keydown', function (e) {
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault();
      send(input.value);
    }
  });
  input.addEventListener('input', function () {
    input.style.height = 'auto';
    input.style.height = Math.min(110, input.scrollHeight) + 'px';
  });
  document.addEventListener('visibilitychange', function () {
    if (!document.hidden && open && state.token) poll();
  });

  state.msgs.forEach(function (m) { if (m.id > 0) shown[m.id] = true; });
  // On a listing page the bubble waits 30 seconds (Jonathan, 24 Nov
  // 2026: "the chat bubble shouldn't be there straight away, maybe it
  // should appear after a certain amount of time"). The page's one job
  // is the request, and on a phone the bubble covered the price link.
  // A visitor who already has a chat sees it at once.
  // Since 11 Dec 2026 (Jonathan: remove it from listing pages) the
  // bubble no longer shows on listing pages at all: five chats ever,
  // none since October, and the request is the page's one action. A
  // visitor who already has a chat going still sees it, so no
  // conversation is cut off.
  function mount() {
    if (!state.token && /^\/(coworking|coliving)\/[a-z0-9-]+\/?$/i.test(location.pathname || '')) return;
    document.body.appendChild(host);
    // A chat from the last day: one quiet look for anything new.
    var s = null;
    try { s = JSON.parse(localStorage.getItem(STORE) || '{}'); } catch (e) {}
    if (state.token && s && s.at && Date.now() - s.at < 86400000) poll();
  }
  function go() {
    if (document.body) mount();
    else document.addEventListener('DOMContentLoaded', mount);
  }

  // A blog article shows the box only when it is on the list. The list
  // is kept in the visitor's browser for an hour, so reading it costs
  // one small request an hour at most.
  var LIST = 'nw-chat-pages';
  function onList(paths) {
    return (paths || []).indexOf(path.toLowerCase()) >= 0;
  }
  if (!BLOG) {
    go();
  } else {
    var cached = null;
    try { cached = JSON.parse(localStorage.getItem(LIST) || 'null'); } catch (e) {}
    if (cached && cached.at && Date.now() - cached.at < 3600000) {
      if (onList(cached.paths)) go();
    } else {
      rpc('site_chat_pages_public', {}).then(function (paths) {
        try {
          localStorage.setItem(LIST, JSON.stringify({ at: Date.now(), paths: paths }));
        } catch (e) {}
        if (onList(paths)) go();
      }).catch(function () {});
    }
  }
})();
