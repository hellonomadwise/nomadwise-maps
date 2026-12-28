// Read only: which of these addresses is a home's own website. ONLY holds
// addresses separated by commas or spaces. One plain request each: prints the
// answer, where it ended, the title and the first words.
const L = (process.env.ONLY || '').split(/[ ,]+/).filter(Boolean).slice(0, 60);
await Promise.all(L.map(async u => {
  try {
    const r = await fetch('https://' + u.replace(/^https?:\/\//, ''), { headers: { 'User-Agent': 'Mozilla/5.0 (Nomadwise photo check)' }, signal: AbortSignal.timeout(20000) });
    const h = await r.text(), t = (h.match(/<title[^>]*>([^<]*)/i) || [])[1] || '';
    const w = h.replace(/<(script|style|svg)\b[\s\S]*?<\/\1>/gi, ' ').replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim();
    console.log('RES', u, r.status, r.url, '|', t.trim().slice(0, 90), '|', h.length, '|', w.slice(0, 160));
  } catch (e) { console.log('RES', u, 'no answer', String(e.cause?.code || e.message).slice(0, 60)); }
}));
