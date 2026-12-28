// Read only: opens coliving pages at 390 and 1440, says what they show and takes a picture of the top.
import { chromium } from 'playwright';
const b = await chromium.launch(), J = [];
for (const s of process.env.ONLY.split(',')) for (const w of [390, 1440]) {
  const p = await b.newPage({ viewport: { width: w, height: w < 500 ? 844 : 900 } });
  await p.route(/posthog|ahrefs|google-analytics|googletagmanager/, r => r.abort());
  const r = await p.goto('https://www.nomadwise.io/coliving/' + s, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(5000);
  const top = (await p.screenshot({ type: 'jpeg', quality: 55 })).toString('base64');
  for (let i = 0; i < 9; i++) { await p.mouse.wheel(0, 900); await p.waitForTimeout(350); }
  const o = await p.evaluate(() => ({ t: document.title, h: document.querySelector('h1')?.innerText, bad: [...document.images].filter(i => i.complete && !i.naturalWidth && i.src && i.getClientRects().length).map(i => i.src).slice(0, 4), wide: document.documentElement.scrollWidth - innerWidth, n: [...document.images].filter(i => i.naturalWidth > 200).length, x: document.body.innerText.replace(/\s*\n\s*/g, ' | ').slice(0, 1500) }));
  console.log('RES', s, w, r.status(), o.t, '|', o.h, '| pictures', o.n, '| broken', o.bad.length, o.bad.join(' '), '| too wide', o.wide);
  if (w === 390) console.log('RES TXT', o.x);
  for (let i = 0; i < top.length; i += 4000) console.log(`PIC ${s}-${w} ${top.slice(i, i + 4000)}`);
  await p.close();
}
await b.close();
