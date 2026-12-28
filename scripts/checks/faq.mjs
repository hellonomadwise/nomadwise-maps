// Read only: folded answers and every picture address with its words, for public pages. Nothing is clicked or sent.
import { chromium } from 'playwright';
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({ viewport: { width: 1300, height: 1400 } });
  const r = await p.goto(u, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(5000);
  if ([401, 403, 429].includes(r.status())) { console.log('RES STOP', u, r.status()); break; }
  for (let i = 0; i < 8; i++) { await p.mouse.wheel(0, 1300); await p.waitForTimeout(400); }
  const o = await p.evaluate(() => ({
    d: [...document.querySelectorAll('details')].map(x => x.textContent.replace(/\s+/g, ' ').trim()),
    i: [...document.images].map(x => (x.alt || '') + ' > ' + (x.dataset.optSrc || x.dataset.src || x.currentSrc || x.src) + ' ' + x.naturalWidth),
    b: [...new Set([...document.querySelectorAll('*')].flatMap(x => [...(getComputedStyle(x).backgroundImage || '').matchAll(/url\("?([^")]+)/g)].map(m => m[1])).filter(x => /^http/.test(x)))],
    a: [...document.links].filter(x => /\.(jpe?g|png|webp|avif)/i.test(x.href)).map(x => (x.dataset.elementorLightboxSlideshow || '') + ' ' + x.href) }));
  console.log('RES FAQ', u, r.status()); for (const k of ['d', 'i', 'b', 'a']) for (const x of o[k]) console.log('RES', k, x.slice(0, 900));
}
await b.close();
