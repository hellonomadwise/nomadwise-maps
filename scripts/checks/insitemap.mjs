// Read only: which of these /coliving addresses are not in the live sitemap yet.
const t = await (await fetch('https://www.nomadwise.io/sitemap.xml?x=' + Date.now())).text();
const L = [...t.matchAll(/<loc>\s*([^<\s]+)\s*<\/loc>/g)].map(m => m[1]);
console.log('RES entries', L.length, 'coliving', L.filter(x => x.includes('/coliving/')).length);
for (const s of process.env.ONLY.split(',')) console.log('RES', L.includes('https://www.nomadwise.io/coliving/' + s) ? 'in' : 'MISSING', s);
