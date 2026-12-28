// Read only: spaces in a place page's own HTML that its drawn list leaves out.
import { chromium } from 'playwright';
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) for (let k=0;k<4;k++) {
  const c = await b.newContext({viewport:{width:1440,height:900}}), p = await c.newPage();
  await p.route(/posthog|google-analytics|googletagmanager|page_hit/, r=>r.abort());
  let html=''; p.on('response', async r=>{ if(r.url().endsWith(u)&&!html) html=await r.text().catch(()=>''); });
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'load'}); await p.waitForTimeout(9000);
  const inHtml=[...new Set([...html.matchAll(/card-wrapper[^>]*href="\/coworking\/([a-z0-9-]+)"|href="\/coworking\/([a-z0-9-]+)"[^>]*card-wrapper/g)].map(m=>m[1]||m[2]))];
  const r=await p.evaluate(()=>({cards:[...document.querySelectorAll('.nwl-card')].map(e=>e.getAttribute('href').split('/').pop()),dom:[...new Set([...document.querySelectorAll('.w-dyn-item a.card-wrapper')].filter(e=>!e.closest('#nwl')).map(e=>(e.getAttribute('href')||'').split('/').pop()))]}));
  console.log('RES',u,k,'html',inHtml.length,'dom',r.dom.length,'cards',r.cards.length,'missing',inHtml.filter(s=>!r.cards.includes(s)).join(','),'| not in dom',inHtml.filter(s=>!r.dom.includes(s)).join(','));
  await c.close();
}
await b.close();
