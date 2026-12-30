// Read only: opens every coliving page named in ONLY (addresses after
// /coliving/, comma separated) once on a phone and says what is wrong:
// wrong status, dead pictures, too wide, script errors, and all its words.
// Visitor counting and all sending are blocked.
import { chromium } from 'playwright';
const b = await chromium.launch(), todo = process.env.ONLY.split(',').filter(Boolean);
const c = await b.newContext({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
await c.route('**/*', r => (/posthog|ahrefs|google-analytics|googletagmanager/.test(r.request().url())
  || (r.request().method() !== 'GET' && !/supabase/.test(r.request().url()))) ? r.abort() : r.continue());
async function one(s) {
  const p = await c.newPage(), err = [];
  p.on('pageerror', x => err.push(String(x).slice(0, 90)));
  try {
    const r = await p.goto('https://www.nomadwise.io/coliving/' + s, { waitUntil: 'load', timeout: 60000 });
    await p.waitForTimeout(2500);
    for (let i = 0; i < 9; i++) { await p.evaluate(() => scrollBy(0, 1100)); await p.waitForTimeout(250); }
    await p.waitForTimeout(800);
    const o = await p.evaluate(() => ({ t: document.title, d: document.querySelector('meta[name=description]')?.content || '', can: document.querySelector('link[rel=canonical]')?.href || '', robots: document.querySelector('meta[name=robots]')?.content || '', h: document.querySelector('h1')?.innerText || '',
      bad: [...document.images].filter(i => i.complete && !i.naturalWidth && i.src && i.getClientRects().length).map(i => i.src).slice(0, 5),
      n: new Set([...document.images].filter(i => i.naturalWidth > 200).map(i => i.src)).size, wide: document.documentElement.scrollWidth - innerWidth,
      ld: document.querySelectorAll('script[type="application/ld+json"]').length, x: document.body.innerText.replace(/\s*\n\s*/g, ' | ').slice(0, 4500) }));
    console.log('ROW ' + JSON.stringify({ s, st: r.status(), u: new URL(p.url()).pathname, err: [...new Set(err)].slice(0, 2), ...o }));
  } catch (x) { console.log('ROW ' + JSON.stringify({ s, fail: String(x).slice(0, 150) })); }
  await p.close();
}
await Promise.all([1, 2, 3, 4, 5].map(async () => { while (todo.length) await one(todo.shift()); }));
await b.close();
