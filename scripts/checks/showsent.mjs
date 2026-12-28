// Read only: the look-only link of a coliving home's Request sent screen.
import { chromium } from 'playwright';
const b = await chromium.launch(), p = await (await b.newContext({viewport:{width:390,height:844}})).newPage(), posts=[];
await p.route(/posthog|google-analytics|page_hit/, r=>r.abort());
p.on('request',r=>{ if(r.method()==='POST') posts.push(r.url().split('/').pop().slice(0,40)); });
await p.goto('https://www.nomadwise.io/coliving/'+process.env.ONLY+'?show=sent',{waitUntil:'load'}); await p.waitForTimeout(6000);
const look=()=>p.evaluate(()=>[(document.querySelector('.nwc-ov h2')||{}).textContent,(document.querySelector('.nwc-ov .nwc-d>p')||{}).textContent,(document.querySelector('.nwc-al h3')||{}).textContent,document.querySelectorAll('.nwc-alc').length].join(' | '));
console.log('RES',await look()); await p.evaluate(()=>document.querySelector('.nwc-alc').click()); await p.evaluate(()=>document.querySelector('[data-go]').click()); await p.waitForTimeout(2500);
console.log('RES',await look(),'posts',[...new Set(posts)].join(',')); await b.close();
