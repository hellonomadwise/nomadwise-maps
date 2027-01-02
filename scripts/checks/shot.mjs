// Read only: full-length pictures of public pages at 375 and 1440, in slices, plus the page's own article styles.
// ONLY = addresses, comma separated. Nothing is clicked, filled in or sent.
import { chromium } from 'playwright';
const b = await chromium.launch();
let k = 0;
for (const u of process.env.ONLY.split(',')) for (const w of [375, 1440]) {
  const p = await b.newPage({ viewport: { width: w, height: w < 500 ? 2600 : 2400 } });
  await p.route(/posthog|ahrefs|google-analytics|googletagmanager/, r => r.abort());
  try {
    const r = await p.goto(u, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(4000);
    console.log('RES', u, w, r.status());
    for (let s = 0; s < 3; s++) {
      await p.evaluate(y => scrollTo(0, y), s * (w < 500 ? 2600 : 2400)); await p.waitForTimeout(1800);
      const t = (await p.screenshot({ type: 'jpeg', quality: 45 })).toString('base64');
      for (let i = 0; i < t.length; i += 4000) console.log(`PIC s${k}-${w}-${s} ${t.slice(i, i + 4000)}`);
    }
    if (w > 500) {
      const h = await p.evaluate(() => { const e = document.querySelector('.nv-stay')?.closest('.w-richtext') || document.querySelector('.w-richtext'); return e ? e.outerHTML : ''; });
      for (let i = 0; i < Math.min(h.length, 90000); i += 3000) console.log('RES H ' + JSON.stringify(h.slice(i, i + 3000)));
    }
  } catch (e) { console.log('RES STOP', u, String(e).slice(0, 150)); }
  k++; await p.close();
}
await b.close();
