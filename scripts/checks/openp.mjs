// Read only: does each coliving page open.
import { chromium } from 'playwright';
const b=await chromium.launch(), p=await b.newPage();
for (const u of process.env.ONLY.split(',')) { const r=await p.goto('https://www.nomadwise.io/coliving/'+u,{waitUntil:'domcontentloaded',timeout:60000}); await p.waitForTimeout(3000); console.log('RES',u,r.status(),await p.title(),await p.evaluate(()=>document.querySelectorAll('img').length)); }
await b.close();
