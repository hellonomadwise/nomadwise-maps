// Read only: the plans a coliving home and a coworking space see on the live claim page. No claim is started.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) { const p=await (await b.newContext({viewport:{width:1300,height:1250}})).newPage(); const errs=[]; p.on('pageerror',e=>errs.push(String(e).slice(0,120)));
  await p.route(/posthog|google-analytics/, r=>r.abort());
  await p.route(/supabase\.co\/rest\/v1\/rpc\//, r=>/rpc\/(claim_search|pricing_for)/.test(r.request().url())||r.request().method()==='OPTIONS'?r.continue():r.abort());
  await p.goto('https://nomadmaps.io/?claim='+u); await p.waitForTimeout(9000); await p.screenshot({path:`shots/${u}.jpg`,type:'jpeg',quality:55}); console.log('RES',u,errs.join('|')); }
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
