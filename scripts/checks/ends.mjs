// Read only. What sits at the end of each kind of page, for placing a new part.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch();
for (const [w,h] of [[390,800],[1440,900]]) for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({viewport:{width:w,height:h}}); await p.route(/posthog|google-analytics|googletagmanager|page_hit/, r=>r.abort());
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6000);
  console.log('RES',w,u,JSON.stringify(await p.evaluate(()=>{const d=e=>{const r=e.getBoundingClientRect();return e.tagName+'#'+e.id+'.'+String(e.className).slice(0,46)+' '+Math.round(r.top+scrollY)+'+'+Math.round(r.height)+' x'+Math.round(r.left)+'w'+Math.round(r.width)};
    return {doc:document.documentElement.scrollHeight,body:[...document.body.children].filter(e=>e.offsetHeight>5).map(d),parts:[...document.querySelectorAll('.nwl-root,.nwl-about,.nwl-list,.nwv2-near,.nwv2-cowork,.nwv2-wide,.nwv2-stick,footer,[class*=footer],#nwcd-costs,.nwe-ads,[class*=nwv2-also]')].filter(e=>e.offsetHeight>5).slice(0,22).map(d)}})));
  await p.close();
}
await b.close();
