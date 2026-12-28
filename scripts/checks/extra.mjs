// Read only. Which cards the new region page adds that the old way left out.
import { chromium } from 'playwright'; import fs from 'fs';
const b=await chromium.launch(), J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1], ALL=(await (await fetch('https://nomadmaps.io/data/spaces.json')).json()).spaces;
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
for(const u of process.env.ONLY.split(',')){ const S={};
 for(const mode of ['live','js']){ const p=await b.newPage({viewport:{width:1440,height:900}}); await p.route(/posthog|page_hit/,r=>r.abort());
  if(mode==='js'){ await p.route(/nomadmaps\.io\/(crumb|locations)\.js/, r=>r.fulfill({contentType:'application/javascript',body:f('app/web/'+/(crumb|locations)\.js/.exec(r.request().url())[0])})); await p.route(/data\/places\//, r=>{const m=/region-([a-z0-9-]+)\.json/.exec(r.request().url()),l=ALL.filter(x=>x.g===m[1]);r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({spaces:l})})}); }
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'domcontentloaded'}); await p.waitForTimeout(16000);
  S[mode]=await p.evaluate(()=>[...document.querySelectorAll('.nwl-card')].map(a=>a.getAttribute('href').split('/').pop()+' ['+(a.querySelector('.nwl-type')||{}).textContent+']')); await p.close(); }
 const A=new Set(S.live),B=new Set(S.js); console.log('RES',u,'live',S.live.length,'js',S.js.length,'added',S.js.filter(x=>!A.has(x)).join('; '),'| lost',S.live.filter(x=>!B.has(x)).join('; '),'| dup',S.js.length-B.size,'| in file',S.js.filter(x=>!A.has(x)).map(x=>{const r=ALL.find(y=>y.s===x.split(' ')[0]);return r?r.g:'no'}).join());
}
await b.close();
