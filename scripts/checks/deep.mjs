// Read only: every word of a public page, the folded-away ones too, and every picture address
// (sliders, backgrounds, links to full size). ONLY = addresses, comma separated. PICS = words of
// a button to press first (for a page that asks you to pick a location). Nothing is filled in or sent.
import { chromium } from 'playwright';
const b = await chromium.launch(), press = (process.env.PICS || '').split('|').filter(Boolean);
for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({ viewport: { width: 1300, height: 1400 } });
  try {
    const r = await p.goto(u, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(6000);
    if ([403, 429].includes(r.status())) { console.log('RES STOP', u, r.status()); await p.close(); continue; }
    for (const w of press) { const [t, n] = w.split('#'); try { await p.getByText(t, { exact: false }).nth(+n || 0).click({ timeout: 6000 }); await p.waitForTimeout(5000); } catch (e) { console.log('RES NOPRESS', w, String(e).slice(0, 80)); } }
    for (let i = 0; i < 8; i++) { await p.mouse.wheel(0, 1300); await p.waitForTimeout(400); }
    const o = await p.evaluate(() => {
      const s = new Set(), add = x => { if (x && /^(https?:|\/)/.test(x)) s.add(new URL(x, location.href).href); };
      document.querySelectorAll('*').forEach(e => { const g = getComputedStyle(e).backgroundImage; for (const m of g.matchAll(/url\("?([^")]+)/g)) add(m[1]); for (const a of ['src', 'data-src', 'data-lazy', 'data-bg', 'data-image', 'data-thumb', 'href']) { const v = e.getAttribute && e.getAttribute(a); if (v && (/\.(jpe?g|png|webp|avif)/i.test(v) || e.tagName === 'IMG')) add(v); } });
      const c = document.body.cloneNode(true); c.querySelectorAll('script,style,noscript,svg').forEach(x => x.remove()); c.querySelectorAll('p,div,li,h1,h2,h3,h4,h5,td,br,button,a').forEach(x => x.append(' | '));
      return { at: location.href, t: c.textContent.replace(/\s+/g, ' ').replace(/(\| )+/g, '| '), i: [...s], l: [...new Set([...document.links].map(a => a.href))] };
    });
    console.log('RES READ', u, r.status(), o.at, o.t.length); for (let i = 0; i < Math.min(o.t.length, 24000); i += 1500) console.log('RES T ' + o.t.slice(i, i + 1500));
    console.log('RES I ' + o.i.join(' ').slice(0, 20000)); console.log('RES L ' + o.l.join(' ').slice(0, 8000));
  } catch (e) { console.log('RES STOP', u, String(e).slice(0, 150)); }
  await p.close();
}
await b.close();
