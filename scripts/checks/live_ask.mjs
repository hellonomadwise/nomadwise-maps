// Read only. The live site as it is served: is the question there, is prices.js the new one. Answers are blocked.
import { chromium } from 'playwright';
const b = await chromium.launch();
for (const f of ['ask.js','prices.js','chat.js','found/found.js']) { const r=await fetch('https://nomadmaps.io/'+f+'?x='+Date.now()), t=await r.text(); console.log('RES file',f,r.status,t.length,'keys',!t.includes('__NW_SUPABASE'),'early',t.includes('nwv2-early'),'asks',t.includes('ask.js')); }
for (const w of [390,1440]) for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({viewport:{width:w,height:850}}), errs=[]; p.on('pageerror',e=>errs.push(String(e.stack||e).slice(0,260)));
  await p.route(/posthog|google-analytics|googletagmanager|page_hit|rpc\/page_ask/, r=>r.abort());
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(9000);
  console.log('RES',w,u,await p.evaluate(()=>document.querySelectorAll('.nw-ask').length+' question, new layout '+document.querySelectorAll('.nwv2-facts').length+' '+getComputedStyle(document.documentElement).overflowX+' over '+(document.documentElement.scrollWidth-innerWidth)),errs.join(' || ').replace(/\n/g,' ')); await p.close();
}
await b.close();
