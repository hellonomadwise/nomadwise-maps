// Mock-up only (26 Dec 2026): who a room's price is for. Opens the live iSlow
// page, changes the words in this browser alone and takes pictures.
import { chromium } from 'playwright';
import fs from 'fs';
fs.mkdirSync('shots', { recursive: true });
const b = await chromium.launch();
const R = { 'A Eira': [1, 'Sleeps 1'], 'As Vacas': [1, 'Sleeps 2'], 'O Avó': [2, 'Sleeps 2'], 'O Cabanote': [2, 'Sleeps up to 5'], 'O Galiñeiro': [2, 'Sleeps up to 4'], 'O Medio': [1, 'Sleeps 2'] };
for (const w of [1440, 375]) {
  const c = await b.newContext({ viewport: { width: w, height: 1000 }, isMobile: w === 375, hasTouch: w === 375, deviceScaleFactor: w === 375 ? 2 : 1.5 });
  await c.route('**/*', r => (/posthog|ahrefs|google-analytics|googletagmanager/.test(r.request().url()) || (r.request().method() !== 'GET' && !/supabase/.test(r.request().url()))) ? r.abort() : r.continue());
  const p = await c.newPage(); await p.goto('https://www.nomadwise.io/coliving/' + process.env.ONLY, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(6000);
  const n = await p.evaluate(R => {
    const U = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.5"/><path d="M3 20v-1a5 5 0 0 1 5-5h2a5 5 0 0 1 5 5v1M16 4.7a3.5 3.5 0 0 1 0 6.6M21 20v-1a5 5 0 0 0-3.5-4.8"/></svg>';
    let n = 0; document.querySelectorAll('.nwc-r:not(.nwc-hd)').forEach(r => {
      const h = r.querySelector('h3'), k = Object.keys(R).find(x => h.textContent.startsWith(x)); if (!k) return; n++;
      h.textContent = h.textContent.replace(/ for up to (five|four)/, '');
      r.querySelector('.nwc-tx ul').insertAdjacentHTML('afterbegin', '<li>' + U + '<span>' + R[k][1] + '</span></li>');
      const s = r.querySelector('.nwc-pr small'); s.innerHTML = s.textContent + (innerWidth < 768 ? ', ' : '<br>') + 'for ' + R[k][0] + (R[k][0] > 1 ? ' people' : ' person');
    }); document.querySelectorAll('.nwc-bar,.w-webflow-badge').forEach(e => e.remove()); window.scrollTo(0, 0); return n; }, R);
  console.log('RES', w, 'rooms', n); await p.evaluate(() => document.querySelector('#rooms .nwc-t').scrollIntoView()); await p.waitForTimeout(3000);
  const el = p.locator('.nwc-t'); await el.screenshot({ path: `shots/${w}.jpg`, type: 'jpeg', quality: 72 });
  const t = fs.readFileSync(`shots/${w}.jpg`).toString('base64'); for (let i = 0; i < t.length; i += 4000) console.log(`PIC ${w} ${t.slice(i, i + 4000)}`);
}
await b.close();
