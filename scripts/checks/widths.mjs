// Read only: opens live pages and measures whether each starts and ends
// where the header does. Visitor counting and all sending are blocked.
import { chromium } from 'playwright';
import fs from 'fs';
fs.mkdirSync('shots', { recursive: true });
const P = {
  listing: '/coworking/thailand-bangkok-linuxx-serviced-offices-emporium', premium: '/coworking/monday',
  cafe: '/coworking/macro-kitchen', region: '/region/bangkok', country: '/country/thailand',
  location: '/locations/argentina-buenos-aires-palermo', area: '/workspace/office-space-soho-london',
  coliving: '/coliving', place: '/coliving/barcelona', home: '/coliving/spain-barcelona-casa-pardal',
  cwglobal: '/coworking-global', insurance: '/insurance', front: '/', blog: '/blog', esim: '/blog/best-esims-california' };
const b = await chromium.launch();
for (const w of [1024, 1280, 1440, 1920, 375]) {
  const c = await b.newContext({ viewport: { width: w, height: w === 375 ? 812 : 900 }, isMobile: w === 375, hasTouch: w === 375 });
  await c.route('**/*', r => (/posthog|ahrefs|google-analytics|googletagmanager/.test(r.request().url())
    || (r.request().method() !== 'GET' && !/supabase/.test(r.request().url()))) ? r.abort() : r.continue());
  await Promise.all(Object.entries(P).map(async ([k, u]) => {
    const p = await c.newPage(); const err = [];
    p.on('pageerror', x => err.push(String(x).slice(0, 90)));
    try {
      await p.goto('https://www.nomadwise.io' + u, { waitUntil: 'load', timeout: 60000 });
      await p.waitForTimeout(7000);
      const m = await p.evaluate(() => {
        const q = s => [...document.querySelectorAll(s)].find(e => e.getBoundingClientRect().width > 0);
        const x = (s, pad) => { const e = q(s); if (!e) return null; const r = e.getBoundingClientRect(), t = getComputedStyle(e);
          return [Math.round(r.left + (pad ? parseFloat(t.paddingLeft) : 0)), Math.round(r.right - (pad ? parseFloat(t.paddingRight) : 0))].join('-'); };
        const card = q('.nwl-grid > *');
        return { head: x('.nwh-in', 1), h1: x('h1'), list: x('.nwl'), gallery: x('.row-4.is-gallery'), side: x('.listings-5th-col.directory'),
          near: x('.nwv2-nearby', 1), aw: x('[data-aw=wrap]', 1), foot: x('.nwf > *', 1), map: x('.nwl-mapcol'),
          card: card ? Math.round(card.getBoundingClientRect().width) : null,
          over: document.documentElement.scrollWidth - document.documentElement.clientWidth };
      });
      console.log('RES', w, k, JSON.stringify(m), err.length ? 'ERR ' + err.slice(0, 2).join(' | ') : '');
      await p.screenshot({ path: `shots/${w}-${k}.jpg`, type: 'jpeg', quality: 60 });
      if (w === 1440 && (k === 'region' || k === 'coliving')) {
        const h = p.getByText('Hide map').first();
        if (await h.count()) { await h.click(); await p.waitForTimeout(1200); await p.screenshot({ path: `shots/${w}-${k}-nomap.jpg`, type: 'jpeg', quality: 60 }); }
      }
    } catch (x) { console.log('RES', w, k, 'FAILED', String(x).slice(0, 150)); }
    await p.close();
  }));
  await c.close();
}
await b.close();
