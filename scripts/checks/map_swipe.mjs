// Read only. The coliving phone map with THIS repo's coliving-dir.js, before it
// is live: swipes the cards and looks at which home is marked on the map.
import { chromium } from 'playwright';
import fs from 'fs';
fs.mkdirSync('shots', { recursive: true });
// The build fills in the site's public address and key: take them from the live file.
const live = await (await fetch('https://nomadmaps.io/coliving-dir.js')).text(), got = /SB = '([^']+)', SBK = '([^']+)'/.exec(live);
const js = fs.readFileSync('app/web/coliving-dir.js', 'utf8').replace("'__NW_SUPABASE_URL__'", "'" + got[1] + "'").replace("'__NW_SUPABASE_KEY__'", "'" + got[2] + "'");
const pages = (process.env.ONLY || 'barcelona,spain').split(',');
const b = await chromium.launch();
const c = await b.newContext({ viewport: { width: 393, height: 760 }, isMobile: true, hasTouch: true, deviceScaleFactor: 2 });
await c.route('**/*', r => {
  const u = r.request().url();
  if (/coliving-dir\.js/.test(u)) return r.fulfill({ contentType: 'application/javascript', body: js });
  if (/posthog|ahrefs|google-analytics|googletagmanager/.test(u) || (r.request().method() !== 'GET' && !/supabase/.test(u))) return r.abort();
  return r.continue();
});
for (const k of pages) {
  const p = await c.newPage(); p.on('pageerror', x => console.log('RES ERROR', k, String(x).slice(0, 200)));
  await p.goto('https://www.nomadwise.io/coliving' + (k === 'front' ? '' : '/' + k), { waitUntil: 'load', timeout: 60000 });
  await p.waitForSelector('#nwcd-fab', { timeout: 30000 }); await p.waitForTimeout(2500);
  await p.evaluate(() => document.getElementById('nwcd-fab').click()); await p.waitForTimeout(4000);
  const see = async n => {
    const m = await p.evaluate(() => {
      const s = document.getElementById('nwcd-strip'), x = innerWidth / 2;
      const card = [...s.children].find(e => { const r = e.getBoundingClientRect(); return r.left <= x && r.right >= x; });
      const q = document.querySelectorAll('.nwcd-sel b'), r = q[0] && q[0].getBoundingClientRect(), t = s.getBoundingClientRect().top;
      return { card: card && card.querySelector('.nwl-mn').textContent, price: card && card.querySelector('.nwl-price').textContent, marked: q.length, says: q[0] && q[0].textContent, inView: !!r && r.left >= 0 && r.right <= innerWidth && r.top > 60 && r.bottom < t + 8, homes: s.children.length, popup: document.querySelectorAll('.leaflet-popup').length };
    });
    console.log('RES', k, n, JSON.stringify(m));
    await p.screenshot({ path: `shots/${k}-${n}.jpg`, type: 'jpeg', quality: 60 });
  };
  const t = await c.newCDPSession(p);
  const swipe = async n => { for (let i = 0; i < n; i++) {
    const at = (type, x) => t.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x, y: 690 }] });
    await at('touchStart', 340); for (let x = 320; x >= 60; x -= 20) { await at('touchMove', x); await p.waitForTimeout(16); } await at('touchEnd'); await p.waitForTimeout(1100);
  } };
  if (process.env.WIDTHS === 'debug') {
    console.log('RES', k, 'debug', JSON.stringify(await p.evaluate(async () => {
      const s = document.getElementById('nwcd-strip'), o = {}, w = n => new Promise(r => setTimeout(r, n)); let ev = 0, mut = 0; s.addEventListener('scroll', () => ev++); new MutationObserver(() => mut++).observe(s, { childList: true });
      o.w = [s.clientWidth, s.scrollWidth, getComputedStyle(s).overflowX, getComputedStyle(s).display, s.children[0].offsetLeft, s.children[2].offsetLeft];
      s.scrollLeft = 700; o.now = s.scrollLeft; await w(600); o.later = s.scrollLeft; o.ev = ev; o.mut = mut; s.scrollTo({ left: 1400, behavior: 'smooth' }); await w(1200); o.smooth = s.scrollLeft; o.ev2 = ev; o.mut2 = mut; const r = s.getBoundingClientRect(); o.box = [r.top, r.bottom]; o.at = document.elementFromPoint(300, r.top + 60).className; s.scrollLeft = 0; await w(500); return o; })));
  }
  await see('open'); await swipe(1); await see('swipe1'); await swipe(2); await see('swipe3'); await swipe(4); await see('swipe7');
  await p.evaluate(() => document.querySelector('#nwcd-map2 .leaflet-control-zoom-in').click()); await p.waitForTimeout(1500); await see('zoom1'); await swipe(2); await see('zoom2');
  // A tap on another price: its card comes to the middle
  const tap = await p.evaluate(() => { const t = document.getElementById('nwcd-strip').getBoundingClientRect().top; const e = [...document.querySelectorAll('#nwcd-map2 .nwl-lab:not(.nwcd-sel) b')].find(e => { const r = e.getBoundingClientRect(); const x = r.left + r.width / 2, y = r.top + r.height / 2; return x > 60 && x < innerWidth - 20 && y > 130 && y < t - 20 && document.elementFromPoint(x, y) === e; }); if (!e) return null; const r = e.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2, t: e.textContent }; });
  if (tap) { await p.touchscreen.tap(tap.x, tap.y); await p.waitForTimeout(1800); console.log('RES', k, 'tapped', tap.t); await see('tap'); }
  await p.close();
}
await b.close();
for (const f of fs.readdirSync('shots').sort()) { const t = fs.readFileSync('shots/' + f).toString('base64'); for (let i = 0; i < t.length; i += 4000) console.log('PIC', f.replace('.jpg', ''), t.slice(i, i + 4000)); }
