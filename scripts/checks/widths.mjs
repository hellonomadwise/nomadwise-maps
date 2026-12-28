// Read only: opens live pages and measures whether each starts and ends
// where the header does. Visitor counting and all sending are blocked.
import { chromium } from 'playwright';
import fs from 'fs';
fs.mkdirSync('shots', { recursive: true });
const P = {
  listing: '/coworking/thailand-bangkok-linuxx-serviced-offices-emporium', premium: '/coworking/monday',
  cafe: '/coworking/macro-kitchen', region: '/region/bangkok', country: '/country/thailand',
  location: '/locations/england-london-stratford', bare: '/locations/argentina-buenos-aires-palermo', city0: '/region/japan-osaka', city1: '/region/argentina-buenos-aires', city2: '/region/united-states-california-los-angeles', city3: '/region/ireland-dublin', city4: '/region/australia-brisbane', city5: '/region/vietnam-hoi-an', city6: '/region/mexico-cancun', city7: '/region/india-goa-anjuna', moved: '/locations/england-london-spinningfields', ph0: '/coworking/colombia-bogota-wework-chico-norte', ph1: '/coworking/colombia-bogota-wework-calle-127', ph2: '/coworking/colombia-medellin-wework-av-las-palmas', ph3: '/coworking/colombia-bogota-wework-cl-81-11-08', ph4: '/coworking/colombia-bogota-wework-calle-100', area: '/workspace/office-space-soho-london',
  coliving: '/coliving', medc: '/coliving/medellin', 'cost-med': '/coliving/medellin', pranik: '/coliving/colombia-medellin-pranik-coliving', comed: '/coliving/colombia-medellin-co404', cosan: '/coliving/mexico-san-cristobal-de-las-casas-co404', dwell: '/coliving/portugal-azores-dwell-azores', onda: '/coliving/portugal-peniche-onda-coliving', banana: '/coliving/portugal-madeira-banana-house', wonder: '/coliving/spain-catalonia-wonder-house-coliving', 'cost-bcn': '/coliving/barcelona', 'cost-bali': '/coliving/bali', 'cost-tnf': '/coliving/tenerife', 'cost-mx': '/coliving/mexico', 'cost-lpa': '/coliving/gran-canaria-las-palmas', 'cost-es': '/coliving/spain', zagc: '/coliving/uruguay-punta-del-este-zag-coliving', wnlab: '/coliving/bulgaria-sofia-worknomads-lab-coliving', tbase: '/coliving/germany-berlin-the-base-berlin-one', blkp: '/coliving/united-kingdom-blackpool-somewhere-different', zeta: '/coliving/united-states-austin-zeta-house', hzst: '/coliving/brazil-belo-horizonte-horizonte-coliving-santa-tereza', nisk: '/coliving/japan-niseko-niseko-nomads', ntam: '/coliving/morocco-tamraght-nomadico-downtown', nrio: '/coliving/brazil-rio-de-janeiro-nomadico', nflo: '/coliving/brazil-florianopolis-nomadico', npue: '/coliving/mexico-puerto-escondido-nomadico-centro', nban: '/coliving/bulgaria-bansko-nomadico', nant: '/coliving/guatemala-antigua-nomadico', noma: '/coliving/portugal-algarve-noma-village', carv: '/coliving/portugal-soure-quinta-da-carvalheira', bomd: '/coliving/portugal-azores-quinta-do-bom-despacho', navi: '/coliving/italy-marche-navitas-coliving', sabat: '/coliving/colombia-manizales-aldea-sabatinga', playw: '/coliving/montenegro-tivat-playworking', shoph: '/coliving/malaysia-kuala-lumpur-nomad-shophouse', surfb: '/coliving/united-states-honolulu-surfbreak-coliving', swiss: '/coliving/switzerland-valais-swiss-alps-coliving', azores: '/coliving/azores', amat: '/coliving/mexico-mexico-city-covive-casa-amatlan', rioj: '/coliving/mexico-mexico-city-covive-casa-rio-de-janeiro', dvn: '/coliving/mexico-mexico-city-covive-casa-del-valle-norte', growth: '/coliving/spain-galicia-growth-coliving', fem: '/coliving/spain-catalonia-fem-coliving', kalart: '/coliving/spain-catalonia-kalart-coliving', ntar: '/coliving/spain-tarifa-nomadico', nbug: '/coliving/spain-mallorca-nomadico-buger', bednd: '/coliving/spain-mallorca-bedndesk', coco: '/coliving/spain-fuerteventura-coco-surfhouse', posada: '/coliving/spain-aragon-posada-de-la-luz', nets: '/coliving/sri-lanka-ahangama-nets-cowork-colive', cme: '/coliving/sri-lanka-ahangama-coliveme', slow: '/coliving/sri-lanka-hiriketiya-slow-life', place: '/coliving/barcelona', bali: '/coliving/bali', tanaga: '/coliving/indonesia-bali-tanaga-coliving', bustle: '/coliving/indonesia-bali-bustle-base', chara: '/coliving/indonesia-bali-cove-chara', miles: '/coliving/indonesia-bali-miles-coliving', rukita: '/coliving/indonesia-bali-rukita-sunset-road', tevana: '/coliving/indonesia-bali-cove-tevana', blive: '/coliving/indonesia-bali-blive-coliving', same: '/coliving/portugal-lisbon-samesame-coliving', colisbon: '/coliving/portugal-lisbon-co-lisbon', kuta: '/coliving/indonesia-bali-bali-bustle-kuta', regl: '/region/lisbon', tres: '/coliving/portugal-ericeira-tres-bandeiras', ericeira: '/coliving/ericeira', cactus: '/coliving/spain-tenerife-cactus-coliving-valle', canaria: '/coliving/gran-canaria', alsatia: '/coliving/spain-gran-canaria-casa-alsatia', macaw: '/coliving/spain-gran-canaria-macaw-25', vera: '/coliving/spain-gran-canaria-casa-vera', home: '/coliving/spain-barcelona-casa-pardal',
  cwglobal: '/coworking-global', insurance: '/insurance', front: '/', blog: '/blog', esim: '/blog/best-esims-california' };
// ONLY="region,bare" and WIDTHS="1440" narrow a run; PICS="1440-region"
// prints those pictures into the log as text, and BOXES=1 lists wide boxes.
const env = (k, d) => (process.env[k] ? process.env[k].split(',') : d);
for (const k of Object.keys(P)) if (!env('ONLY', [k]).includes(k)) delete P[k];
const PICS = env('PICS', []);
const b = await chromium.launch();
for (const w of env('WIDTHS', ['1024', '1280', '1440', '1920', '375']).map(Number)) {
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
          near: x('.nwv2-nearby', 1), aw: x('[data-aw=wrap]', 1), empty: x('.nwe'), pics: [...document.querySelectorAll('.nwe-ph img')].filter(i => i.naturalWidth > 50).length + '/' + document.querySelectorAll('.nwe-ph').length, foot: x('.nwf > *', 1), map: x('.nwl-mapcol'),
          card: card ? Math.round(card.getBoundingClientRect().width) : null,
          over: document.documentElement.scrollWidth - document.documentElement.clientWidth };
      });
      console.log('RES', w, k, new URL(p.url()).pathname, JSON.stringify(m), err.length ? 'ERR ' + err.slice(0, 2).join(' | ') : '');
      if (process.env.BOXES) console.log('RES', w, k, 'BOXES', JSON.stringify(await p.evaluate(() => [...document.querySelectorAll('.w-container')]
        .filter(e => e.getBoundingClientRect().width > 0 && !e.closest('.nwh,.nwf')).map(e => e.className.replace(/w-layout-blockcontainer |w-container/g, '') + Math.round(e.getBoundingClientRect().left) + '-' + Math.round(e.getBoundingClientRect().right)))));
      // The page's "What coliving there costs", when asked for as cost-<name>
      if (/^cost-/.test(k)) await p.evaluate(() => { const s = document.querySelector('#nwcd-costs'); if (s) window.scrollTo(0, s.getBoundingClientRect().top + scrollY - 70); }), await p.waitForTimeout(6000);
      await p.screenshot({ path: `shots/${w}-${k}.jpg`, type: 'jpeg', quality: 60, fullPage: /^(city|bare)/.test(k) });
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
for (const n of PICS) if (fs.existsSync(`shots/${n}.jpg`)) {
  const t = fs.readFileSync(`shots/${n}.jpg`).toString('base64');
  for (let i = 0; i < t.length; i += 4000) console.log(`PIC ${n} ${t.slice(i, i + 4000)}`);
}
