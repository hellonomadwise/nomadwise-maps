// Read only. Where the one question (ask.js) sits, with THIS repo's files; nothing is sent.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch(), f = n => fs.readFileSync('app/web/'+n,'utf8').replace("'__NW_SUPABASE_URL__'","'https://xclqfbuwrijpwtgbvrim.supabase.co'");
const key = /KEY = '([^']+)'/.exec(await (await fetch('https://nomadmaps.io/prices.js')).text())[1];
for (const [w,h] of [[390,800],[1440,900]]) for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({viewport:{width:w,height:h}}), errs=[], sent=[]; p.on('pageerror',e=>errs.push(String(e).slice(0,100)));
  await p.route(/posthog|google-analytics|googletagmanager|page_hit/, r=>r.abort());
  await p.route(/rpc\/page_ask/, r=>{sent.push(r.request().postData()); r.fulfill({status:204,headers:{'access-control-allow-origin':'*','access-control-allow-headers':'*'}})});
  await p.route(/nomadmaps\.io\/(ask|chat|locations|coliving-dir)\.js/, r=>r.fulfill({contentType:'application/javascript',body:f(/([a-z-]+\.js)/.exec(new URL(r.request().url()).pathname)[1]).replace("'__NW_SUPABASE_KEY__'","'"+key+"'")}));
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(9000);
  const m = await p.evaluate(()=>{const a=document.querySelectorAll('.nw-ask'),e=a[0];if(!e)return {none:1};const r=e.getBoundingClientRect(),c=[...document.querySelectorAll('.nwl-card')],k=c.filter(x=>x.compareDocumentPosition(e)&4).length,pv=e.previousElementSibling,q=pv&&pv.getBoundingClientRect(),nx=e.nextElementSibling;return {n:a.length,x:[Math.round(r.left),Math.round(r.width)],h:Math.round(r.height),y:Math.round(r.top+scrollY),after:k,of:c.length,gap:q&&Math.round(r.top-q.bottom),prev:pv&&pv.className.slice(0,40),next:nx&&nx.className.slice(0,40),over:document.documentElement.scrollWidth-innerWidth}});
  const n = u.split('/').pop()||'x';
  if(!m.none){ const e=p.locator('.nw-ask'); await e.scrollIntoViewIfNeeded(); await p.waitForTimeout(700); await p.evaluate(()=>{const r=document.querySelector('.nw-ask').getBoundingClientRect();scrollBy(0,r.top-innerHeight*.45)}); await p.waitForTimeout(500);
    await p.screenshot({path:`shots/${w}-${n}-1.jpg`,type:'jpeg',quality:50});
    if(u===process.env.ONLY.split(',')[0]){ await e.locator('[data-y=no]').click(); await e.locator('.ch .b').first().click(); await e.locator('textarea').fill('Test words'); await p.screenshot({path:`shots/${w}-${n}-2.jpg`,type:'jpeg',quality:50}); await e.locator('.r').click(); await p.waitForTimeout(500); await p.screenshot({path:`shots/${w}-${n}-3.jpg`,type:'jpeg',quality:50}); } }
  console.log('RES',w,u,JSON.stringify(m),'sent',sent.join(' ~ ').slice(0,400),errs.join('|'));
  await p.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
