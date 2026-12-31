// Read only: does a picture say in its own file that an AI tool made or changed
// it? ChatGPT, Gemini and Firefly write a note (C2PA or IPTC) into the file.
// ONLY = picture addresses, separated by spaces. No note proves
// nothing: many sites remove it. Prints size, kind and any note found.
// Only pictures with a note are printed when there are more than 40.
const L = (process.env.ONLY || '').split(/ +/).filter(Boolean).slice(0, 900);
const W = ['c2pa', 'OpenAI', 'ChatGPT', 'GPT-4o', 'gpt-image', 'trainedAlgorithmicMedia', 'compositeWithTrained', 'Google AI', 'Made with Google', 'Gemini', 'Adobe Firefly', 'Midjourney', 'Photoshop', 'Lightroom', 'Canva', 'iPhone', 'samsung', 'Canon', 'NIKON', 'SONY'];
const AI = W.slice(0, 12);
let k = 0, tried = 0;
await Promise.all([...Array(8)].map(async () => {
  while (k < L.length) {
    const n = k, u = L[k++];
    try {
      const r = await fetch(u, { headers: { 'User-Agent': 'Mozilla/5.0 (Nomadwise photo check)', Accept: 'image/png,image/jpeg,*/*' }, signal: AbortSignal.timeout(40000) });
      const b = Buffer.from(await r.arrayBuffer()), t = b.toString('latin1');
      const f = W.filter(w => t.includes(w)); tried++;
      if (L.length < 41 || AI.some(w => f.includes(w))) console.log('RES', n, u.split('/').pop().slice(0, 70), r.status, r.headers.get('content-type'), Math.round(b.length / 1024) + ' KB', '|', f.join(', ') || 'no note');
    } catch (e) { console.log('RES', u.slice(-60), 'no answer', String(e.message).slice(0, 60)); }
  }
}));
console.log('RES opened', tried, 'of', L.length);
