
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch();
const H=(pm,pt)=>({home:{id:'x',name:'Casa Test',city:'Barcelona',area:'Gracia',currency:'EUR',about:'A shared house with a garden.',included:['Wi-Fi','Cleaning'],shared:['Kitchen','Garden'],photos:[],bedrooms:6,min_stay:30,website:'https://casatest.example',requests_to:'hello@casatest.example',premium:pm,extra_half:pt==='half',partner:pt==='agreed',partner_words:pt==='agreed'?'4% of the rent when a guest we send you books.':null,whatsapp:pm?'+34600123456':null,instagram:pm?'https://www.instagram.com/casatest':null,offer:pm?{title:'10% off stays from three months',text:'For move-ins before 1 March.'}:null},rooms:[],requests:[],waiting:[],returned:[]});
const sites=[['home-free','shot=home',false,''],['home-prem','shot=home',true,''],['plan-free','shot=plan',false,''],['plan-half','shot=plan',false,'half'],['plan-agreed','shot=plan',true,'agreed'],['claim','claim=spain-barcelona-circles-house',false,'']];
for (const w of [1300,390]) for (const [n,q,pm,pt] of sites) {
  const c=await b.newContext({viewport:{width:w,height:n==='claim'?(w<700?1900:1250):(w<700?2300:1500)}}), p=await c.newPage(); const errs=[], called=new Set();
  p.on('console',m=>{ if(m.type()==='error'&&!/Failed to load|ERR_/.test(m.text())) errs.push(m.text().slice(0,160)); });
  await p.route(/posthog|google-analytics/, r=>r.abort());
  await p.route(/supabase\.co\//, async r=>{ const u=r.request().url(), f=(/rpc\/(\w+)/.exec(u)||[])[1]||''; called.add(f); 
    if(/^(claim_search|pricing_for)$/.test(f)) return r.continue();
    const j=f==='owner_home'?H(pm,pt):f==='owner_billing'?{tier:pm?'verified':'free',connected:false}:null;
    return r.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*','access-control-allow-headers':'*'},body:JSON.stringify(j)}); });
  await p.goto('http://localhost:8765/?'+q); await p.waitForTimeout(7000);
  if(n==='claim'){ await p.screenshot({path:`shots/${w}-claim0.jpg`,type:'jpeg',quality:55}); const [x,y]=w<700?[195,430]:[650,430]; if(process.env.WIDTHS){ const m=process.env.WIDTHS.split('x').map(Number); await p.mouse.click(w<700?m[0]:m[2],w<700?m[1]:m[3]); await p.waitForTimeout(3500);} }
  await p.screenshot({path:`shots/${w}-${n}.jpg`,type:'jpeg',quality:55});
  console.log('RES',w,n,[...called].join(','),errs.slice(0,3).join('|')); await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
