// Mock-up only (2 Jan 2027): draws the two stay mock-ups at 375 and 1440. Reads hotel photos from their own sites, changes nothing.
import { chromium } from 'playwright';
import fs from 'fs';
const b = await chromium.launch();
for (const f of ['stay_article', 'stay_area']) for (const w of [375, 1440]) {
  const p = await b.newPage({ viewport: { width: w, height: 1000 }, deviceScaleFactor: w < 500 ? 2 : 1.25 });
  await p.setContent(fs.readFileSync(`scripts/checks/mock/${f}.html`, 'utf8'), { waitUntil: 'networkidle', timeout: 90000 }).catch(e => console.log('RES slow', String(e).slice(0, 80)));
  const o = await p.evaluate(() => ({ h: document.body.scrollHeight, wide: document.documentElement.scrollWidth - innerWidth, bad: [...document.images].filter(i => !i.naturalWidth).map(i => i.src) }));
  console.log('RES', f, w, JSON.stringify(o));
  const t = (await p.screenshot({ type: 'jpeg', quality: 72, fullPage: true })).toString('base64');
  for (let i = 0; i < t.length; i += 4000) console.log(`PIC ${f}-${w} ${t.slice(i, i + 4000)}`);
}
await b.close();
