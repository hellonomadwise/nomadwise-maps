// Read only. How soon a page shows its main photo on an ordinary phone, with the
// live scripts and with THIS repo's prices.js, side by side. Slow 4G, slow phone.
import { chromium, devices } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const live = await (await fetch('https://nomadmaps.io/prices.js')).text(), got = k => new RegExp(k + " = '([^']+)'").exec(live)[1];
const js = fs.readFileSync('app/web/prices.js','utf8').replace("'__NW_SUPABASE_URL__'","'"+got('URL_')+"'").replace("'__NW_SUPABASE_KEY__'","'"+got('KEY')+"'");
const b = await chromium.launch(), med = a => a.sort((x,y)=>x-y)[a.length>>1];
for (const wide of [false]) for (const u of process.env.ONLY.split(',')) for (const mode of ['live','head']) {
  const R=[]; let last={};
  for (let i=0;i<3;i++) {
    const c = await b.newContext(wide?{viewport:{width:1440,height:900}}:{...devices['Pixel 7']}), p = await c.newPage(); const errs=[]; p.on('pageerror',e=>errs.push(String(e).slice(0,120)));
    await p.route(/posthog|google-analytics|googletagmanager|analytics\.ahrefs|page_hit/, r=>r.abort());
    // both are served from here, so the only difference is the file itself
    await p.route(/nomadmaps\.io\/prices\.js/, r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:mode==='live'?live:js}));
    // 'head': the small script in the page's head also asks for prices.js at once
    if (mode==='head') await p.route(/nomadwiselistingpre/, async r=>{await r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:fs.readFileSync('webflow/listingpre-1.0.2.js','utf8')})});
    const t = await c.newCDPSession(p); await t.send('Network.enable'); await t.send('Network.emulateNetworkConditions',{offline:false,latency:100,downloadThroughput:600000,uploadThroughput:200000}); await t.send('Emulation.setCPUThrottlingRate',{rate:3});
    await p.addInitScript(()=>{window.L=[];const vis=e=>{for(;e&&e.nodeType===1;e=e.parentNode){const c=getComputedStyle(e);if(c.display==='none'||c.visibility==='hidden'||+c.opacity<.5)return false}return true};const tick=()=>{const w=innerWidth>767,n=document.querySelector(w?'.nwv2-dg':'.nwv2-ph'),o=document.querySelector(w?'.gallery__component img':'.image-div-mobile .w-slide img'),f=document.querySelector('.nwv2-facts'),h1=document.querySelector('.card_template_padding h1'),t=Math.round(performance.now());if(!window.P1&&((n&&vis(n))||(o&&o.complete&&o.naturalWidth&&vis(o))))window.P1=t;if(!window.O1&&!f&&h1&&vis(h1))window.O1=t;if(!window.N1&&f&&vis(f))window.N1=t;const q=document.querySelector('.coworkingrichtext p');window.Q=window.Q||[];if(q){const r=q.getBoundingClientRect(),v=[Math.round(r.top),vis(q)?1:0,document.documentElement.className.includes('nwv2-pre')?1:0].join('/');if((Q[Q.length-1]||'').split('@')[1]!==v)Q.push(t+'@'+v)}if(!window.N1||t<window.N1+800)requestAnimationFrame(tick)};requestAnimationFrame(tick);window.shift=0;new PerformanceObserver(l=>l.getEntries().forEach(e=>L.push([Math.round(e.startTime),String(e.element&&e.element.className).slice(0,40),(e.url||'').slice(-24),e.size,e.element&&e.element.tagName,e.element?e.element.textContent.trim().slice(0,30):'',e.element?(r=>[r.top,r.height,r.width].map(Math.round).join('/'))(e.element.getBoundingClientRect()):'',(()=>{let x=e.element,o=[];for(let k=0;x&&k<5;k++,x=x.parentElement)o.push(x.className);return o.join('<').slice(0,160)})(),!!document.querySelector('.nwv2-pick')]))).observe({type:'largest-contentful-paint',buffered:true});new PerformanceObserver(l=>l.getEntries().forEach(e=>{if(!e.hadRecentInput)shift+=e.value})).observe({type:'layout-shift',buffered:true});
      new MutationObserver(()=>{const c=document.documentElement.className;if(!window.E1&&/nwv2-early/.test(c)){window.E1=Math.round(performance.now())}if(window.SAW&&!window.E2&&!/nwv2-pre/.test(c))window.E2=Math.round(performance.now());if(/nwv2-pre/.test(c))window.SAW=1;if(!window.E3&&document.querySelector('.nwv2-facts'))window.E3=Math.round(performance.now())}).observe(document,{subtree:true,childList:true,attributes:true,attributeFilter:['class']})});
    await p.goto('https://www.nomadwise.io'+u,{waitUntil:'commit',timeout:60000});
    if(i===0&&!wide){await p.waitForFunction(()=>window.P1,null,{timeout:30000}).catch(()=>{});await p.waitForTimeout(150);await p.screenshot({path:`shots/${mode}-${u.split('/').pop()}-first.jpg`,type:'jpeg',quality:55});}
    await p.waitForFunction(()=>document.querySelector('.nwv2-facts'),null,{timeout:25000}).catch(()=>{}); await p.waitForTimeout(2500);
    last=await p.evaluate(()=>({q:(window.Q||[]).slice(-12),lcp:L[L.length-1],photo:window.P1,old:window.O1,done:window.N1,early:window.E1,shown:window.E2,drawn:window.E3,shift:+shift.toFixed(3),ph:document.querySelectorAll('.nwv2-ph').length,dg:document.querySelectorAll('.nwv2-dg').length,facts:document.querySelectorAll('.nwv2-facts').length})); last.errs=errs; R.push(last);
    if(i===0) await p.screenshot({path:`shots/${mode}-${wide?'w':'p'}-${u.split('/').pop()}.jpg`,type:'jpeg',quality:55});
    await c.close();
  }
  console.log('RES',wide?'computer':'phone',u,mode,'LCP',med(R.map(r=>r.lcp?r.lcp[0]:0)),'PHOTO',med(R.map(r=>r.photo||0)),'DONE',med(R.map(r=>r.done||0)),'OLDSHOWN',R.filter(r=>r.old).length+'/3','early',med(R.map(r=>r.early||0)),'rest',med(R.map(r=>r.shown||0)),'newlayout',med(R.map(r=>r.drawn||0)),'oldseen',R.filter(r=>r.shown&&r.drawn&&r.shown<r.drawn-60).length+'/3',JSON.stringify(last));
}
for (const f of fs.readdirSync('shots').filter(f=>/first|-p-|-w-/.test(f))) { const t=fs.readFileSync('shots/'+f).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+f.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
