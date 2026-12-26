// Mock-up only (26 Dec 2026): a bed in a shared room on a coliving page and on
// the directory card. Changes the words in this browser alone, takes pictures.
import { chromium } from 'playwright';
import fs from 'fs';
fs.mkdirSync('shots', { recursive: true });
const b = await chromium.launch();
const shot = async (n, t) => { const s = t.toString('base64'); for (let i = 0; i < s.length; i += 4000) console.log(`PIC ${n} ${s.slice(i, i + 4000)}`); };
const J = { type: 'jpeg', quality: 72 };
for (const w of [1440, 375]) {
  const c = await b.newContext({ viewport: { width: w, height: w === 375 ? 900 : 1000 }, isMobile: w === 375, hasTouch: w === 375, deviceScaleFactor: w === 375 ? 2 : 1.25 });
  await c.route('**/*', r => (/posthog|ahrefs|google-analytics|googletagmanager/.test(r.request().url()) || (r.request().method() !== 'GET' && !/supabase/.test(r.request().url()))) ? r.abort() : r.continue());
  const p = await c.newPage(); await p.goto('https://www.nomadwise.io/coliving/spain-tenerife-cactus-coliving-valle', { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(6000);
  console.log('RES', w, await p.evaluate(() => {
    const G = 'https://cdn.prod.website-files.com/651c681b93d7343879ca306f/', out = [];
    const ic = d => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + d + '</svg>';
    const BUNK = ic('<path d="M4 4v16M20 4v16M4 9h16M4 17h16M7 9V6.5h5V9M7 17v-2.500h5V17"/>'), PPL = ic('<circle cx="9" cy="8" r="3.5"/><path d="M3 20v-1a5 5 0 0 1 5-5h2a5 5 0 0 1 5 5v1M16 4.7a3.5 3.5 0 0 1 0 6.6M21 20v-1a5 5 0 0 0-3.5-4.8"/>'), TUB = ic('<path d="M4 12h16v3a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4zM6 12V6a2 2 0 0 1 4 0"/>');
    const st = document.createElement('style'); st.textContent = '.nwc-bar{display:none!important}.mk-g{padding:12px 20px;background:#FAFAFB;border-top:1px solid #E3E5E8;font:700 15px/1.4 Roboto,sans-serif;color:#2C2C2C}.mk-g span{display:block;font-weight:400;font-size:13.5px;color:#5B636E}.nwc-hd+.mk-g{border-top:0}.mk-b{margin:4px 0 0;font:400 15px/1.45 Roboto,sans-serif;color:#2C2C2C}.mk-b b{font-weight:700}@media(max-width:767px){.mk-g{margin:0 0 12px;padding:0;background:none;border:0;font-size:16px}.mk-g+.nwc-r~.mk-g{margin-top:22px}}'; document.head.append(st);
    const k = [...document.querySelectorAll('body *')].find(e => !e.children.length && /^Your own room in a shared home$/.test(e.textContent.trim())) || [...document.querySelectorAll('.nwc-kind')][0];
    if (k) { if (k.children.length) k.lastChild.textContent = 'Your own room, or a bed in a shared room'; else k.textContent = 'Your own room, or a bed in a shared room'; out.push('kind'); }
    const t = document.querySelector('.nwc-t'), r = t.querySelector('.nwc-r:not(.nwc-hd)'), g = (a, z) => { const d = document.createElement('div'); d.className = 'mk-g'; d.innerHTML = a + '<span>' + z + '</span>'; return d; };
    const d = r.cloneNode(true); d.querySelector('h3').textContent = 'Bed in a shared room, from the lowest priced';
    d.querySelector('ul').innerHTML = '<li>' + BUNK + '<span>4 or 5 beds in the room</span></li><li>' + PPL + '<span>Mixed room or women only</span></li><li>' + TUB + '<span>Bathroom shared</span></li>';
    d.querySelector('.nwc-pr b').textContent = '\u20ac686'; d.querySelector('.nwc-pr small').innerHTML = 'a month<span class="nwc-who">1 bed</span>';
    const im = d.querySelector('.nwc-ph img'); im.loading = 'eager'; im.removeAttribute('srcset'); im.src = G + '653e785943889296cd863da8_Girls-Quad-3.webp'; d.querySelector('.nwc-ph i').textContent = '2 photos';
    r.before(g('Private rooms', 'A room to yourself, with a door you can lock')); t.append(g('Shared rooms', 'Your own bed in a room with other residents'), d);
    const pr = document.querySelector('.nwv2-pick .nwv2-pr'); if (pr) { pr.insertAdjacentHTML('afterend', '<p class="mk-b">Bed in a shared room from <b>\u20ac686</b> a month</p>'); out.push('box'); }
    window.scrollTo(0, 0); return out.join(',');
  })); await p.waitForTimeout(3500);
  await shot(w + '-top', await p.screenshot(J));
  await p.evaluate(() => { [...document.querySelectorAll('body *')].forEach(e => { const s = getComputedStyle(e).position; if (s === 'fixed' || s === 'sticky') e.style.setProperty('position', 'static', 'important'); }); });
  await p.evaluate(() => document.querySelector('.nwc-t').scrollIntoView()); await p.waitForTimeout(2500);
  await shot(w + '-table', await p.locator('.nwc-t').screenshot(J));
  if (w === 1440) {
    const q = await c.newPage(); await q.goto('https://www.nomadwise.io/coliving/tenerife', { waitUntil: 'load', timeout: 60000 }); await q.waitForTimeout(6000);
    const card = q.locator('.nwl-grid .nwl-card', { hasText: 'Cactus Coliving Valle' }).first();
    console.log('RES card', await card.count(), await card.evaluate(e => { const x = e.querySelector('.nwl-hp'); x.insertAdjacentHTML('afterend', '<div style="margin:2px 12px 12px;font:400 14px/1.4 Roboto,sans-serif;color:#5B6470">Shared room from <b style="color:#2C2C2C;font-weight:500">\u20ac686</b> a month</div>'); return e.innerText.replace(/\n+/g, ' | '); }));
    await card.scrollIntoViewIfNeeded(); await q.waitForTimeout(1500); await shot('card', await card.screenshot(J));
  }
}
await b.close();
