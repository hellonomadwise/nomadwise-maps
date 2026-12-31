// Read only: what a home's own booking page says about each room. ONLY =
// addresses, comma separated. It opens the page and prints the data answers the
// page itself loads (rooms, prices, photo addresses). Nothing is sent or booked.
// WIDTHS = dates to look at in the page's calendar, first and last day, such as
// "18 January 2027>15 February 2027". Without it no date is chosen.
const D = (process.env.WIDTHS || '').split('>').map(x => x.trim()).filter(Boolean);
import { chromium } from 'playwright';
// Of each picture only the full size address is kept.
const short = d => { try { return JSON.stringify(JSON.parse(d), (k, v) => v && typeof v === 'object' && v.original && v.tiny ? v.original : v === null || v === '' || v === false ? undefined : v); } catch { return d; } };
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({ viewport: { width: 1300, height: 1400 } }), got = [];
  p.on('response', async r => { try { if (/json/.test(r.headers()['content-type'] || '')) got.push([r.request().method(), r.url(), r.status(), await r.text()]); } catch {} });
  try {
    const r = await p.goto(u, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(9000);
    for (let i = 0; i < 4; i++) { await p.mouse.wheel(0, 1300); await p.waitForTimeout(600); }
    if (D.length === 2) {
      got.length = 0;
      await p.getByText('Choose dates').first().click({ timeout: 8000 }).catch(() => {});
      await p.locator('input[placeholder], [class*=DateInput], [class*=DateRange]').first().click({ timeout: 8000 }).catch(() => {});
      await p.waitForTimeout(1500);
      for (const d of D) {
        for (let i = 0; i < 14; i++) {
          if (!i) console.log('RES STEP open days', (await p.evaluate(() => [...document.querySelectorAll('[aria-label*="s available"]')].map(e => e.ariaLabel.replace(/^Choose \w+, | as your.*/g, '')))).slice(0, 8).join(', '));
          const x = p.locator(`[aria-label*=", ${d}"]:visible`).first();
          if (await x.count()) {
            // The calendar redraws while it loads, and can swallow the click.
            await p.waitForTimeout(3000); console.log('RES STEP', d, await x.getAttribute('aria-label'));
            for (let n = 0; n < 4; n++) {
              await x.click({ timeout: 5000 }).catch(e => console.log('RES STEP no click', String(e).slice(0, 80)));
              await p.waitForTimeout(3000);
              if (d === D[0] ? await p.locator('[aria-label*="check-out date"]').count() : got.some(g => /transfer_options|\/accommodations/.test(g[1]))) break;
            }
            break;
          }
          await p.locator('[aria-label*="Move forward"], [aria-label*="ext month"], [class*=rightButton], [class*=NavigationButton_button]').last().click({ timeout: 4000 }).catch(() => {});
          await p.waitForTimeout(900);
          if (i === 13) console.log('RES STEP not found', d, (await p.evaluate(() => [...document.querySelectorAll('button,[aria-label]')].map(e => e.className + '~' + (e.ariaLabel || e.innerText)).join(' ; '))).slice(0, 3000));
        }
        await p.waitForTimeout(3500);
      }
      await p.waitForTimeout(8000);
    }
    const t = await p.evaluate(() => document.body.innerText.replace(/\s*\n\s*/g, ' | '));
    console.log('RES READ', u, r.status(), t.length); console.log('RES T ' + t.slice(0, 3000));
    for (const [m, x, s, d] of got) {
      console.log('RES J', m, x.slice(0, 300), s, d.length);
      if (!/room|image|photo|accommodation/i.test(d)) continue;
      const c = short(d); for (let i = 0; i < Math.min(c.length, 120000); i += 3000) console.log('RES D ' + c.slice(i, i + 3000));
    }
  } catch (e) { console.log('RES STOP', u, String(e).slice(0, 150)); }
  await p.close();
}
await b.close();
