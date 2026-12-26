// Read only: pictures of the live room table on coliving homes. ONLY holds the
// address and WIDTHS one width.
import { chromium } from 'playwright';
import fs from 'fs';
fs.mkdirSync('shots', { recursive: true });
const b = await chromium.launch();
for (const [w, u] of [[1440, process.env.ONLY.split(',')[0]], [375, process.env.ONLY.split(',')[0]], [1440, process.env.ONLY.split(',')[1]]]) {
  const c = await b.newContext({ viewport: { width: w, height: 1000 }, isMobile: w === 375, hasTouch: w === 375, deviceScaleFactor: w === 375 ? 2 : 1.5 });
  await c.route('**/*', r => (/posthog|ahrefs|google-analytics|googletagmanager/.test(r.request().url()) || (r.request().method() !== 'GET' && !/supabase/.test(r.request().url()))) ? r.abort() : r.continue());
  const p = await c.newPage(); await p.goto('https://www.nomadwise.io/coliving/' + u, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(6000);
  const n = await p.evaluate(() => { const s = document.createElement('style'); s.textContent = '.nwc-bar,.nwh,.nwv2-hdr{display:none!important}'; document.head.append(s); [...document.querySelectorAll('body *')].forEach(e => { if (getComputedStyle(e).position === 'fixed') e.style.display = 'none'; }); return document.querySelectorAll('.nwc-who').length + ' who, ' + [...document.querySelectorAll('.nwc-tx li')].filter(e => /^Sleeps/.test(e.textContent)).length + ' sleeps'; });
  console.log('RES', w, u, 'rooms', n); await p.evaluate(() => document.querySelector('#rooms .nwc-t').scrollIntoView()); await p.waitForTimeout(3000);
  const el = p.locator('.nwc-t'); await el.screenshot({ path: `shots/${w}-${u}.jpg`, type: 'jpeg', quality: 72 });
  const t = fs.readFileSync(`shots/${w}-${u}.jpg`).toString('base64'); for (let i = 0; i < t.length; i += 4000) console.log(`PIC ${w}-${u} ${t.slice(i, i + 4000)}`);
}
await b.close();
