// Read only. The live "Did they reply?" page with made-up answers; nothing reaches the database.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch(), K='11111111-1111-4111-8111-111111111111';
const V=n=>({first:'Sam',near:{name:'Kuta',url:'https://www.nomadwise.io/locations/kuta'},spaces:[{id:'a1',name:'Hub Bali',answer:null,reminded:false},{id:'b2',name:'Casa Lumen Coworking',answer:null,reminded:false}].slice(0,n)});
for (const [w,h] of [[390,800],[1100,800]]) for (const [n,a] of [[1,'none'],[1,''],[2,'none'],[2,'going'],[0,'none']]) {
  const p = await b.newPage({viewport:{width:w,height:h}}), errs=[], sent=[]; p.on('pageerror',e=>errs.push(String(e)));
  const H={'access-control-allow-origin':'*','access-control-allow-headers':'*'};
  if(n) await p.route(/rpc\/enquiry_reply/, r=>{ if(r.request().method()==='OPTIONS') return r.fulfill({status:200,headers:H}); const v=V(n); if(/answer/.test(r.request().url())){ sent.push(r.request().postData()); v.spaces.forEach(s=>s.reminded=true);} r.fulfill({status:200,headers:H,contentType:'application/json',body:JSON.stringify(v)}); });
  const x=await p.goto(`https://nomadmaps.io/found/?k=${K}&a=${a}`,{waitUntil:'load'}); await p.waitForTimeout(1500);
  const t1=await p.locator('#out').innerText(); if(w===390) await p.screenshot({path:`shots/f${n}${a||'x'}-1.jpg`,type:'jpeg',quality:50});
  const before=sent.length; if(n===2&&a==='going') await p.locator('[name=who]').first().check(); if(n&&a){ await p.locator('button.go').click(); await p.waitForTimeout(600); if(w===390) await p.screenshot({path:`shots/f${n}${a}-2.jpg`,type:'jpeg',quality:50}); }
  console.log('RES',w,n,a,x.status(),'sentOnOpen',before,'sent',sent.join('~'),'|',t1.replace(/\n+/g,' / '),'=>',(await p.locator('#out').innerText()).replace(/\n+/g,' / '),errs.join('|'), 'over', await p.evaluate(()=>document.documentElement.scrollWidth-innerWidth)); await p.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
