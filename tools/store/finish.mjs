import { createRequire } from 'node:module'; import { pathToFileURL } from 'node:url'; import fs from 'node:fs';
const root = process.cwd() + '/', { chromium } = createRequire(root + 'package.json')('playwright-core'), dir = process.argv[2];
const { pixelWord } = await import(pathToFileURL(root + 'src/view/pixels/pixelFont.js'));
const b64 = (f) => `data:image/png;base64,${fs.readFileSync(f).toString('base64')}`;
// hit: where the speed comes from; burst: a hit star there. words: [text, middle x, y, pixel size]
const LIST = {
  suplex: { hit: [0.3, 0.42], light: 2, rush: 0.005, words: [['GOOD', 1480, 270, 23], ['NIGHT', 1480, 500, 23]], turn: -0.06 },
  punch: { hit: [0.56, 0.42], burst: 0.62, light: 1.15, rush: 0.0016, words: [['HE CUT THE LINE', 960, 965, 16]], turn: -0.02 },
  throw: { hit: [0.3, 0.5], light: 1.1, rush: 0.004, words: [['FOR NO', 1475, 290, 17], ['REASON', 1475, 470, 17]], turn: 0.05 },
  kick: { hit: [0.41, 0.49], burst: 0.9, light: 2, rush: 0.005, words: [['GET LOST', 960, 960, 20]], turn: -0.03 },
};
const shape = (t) => { const s = pixelWord(t); return { w: Number(s.match(/viewBox="0 0 (\S+)/)[1]), d: s.match(/ d="([^"]+)"/)[1] }; };
for (const o of Object.values(LIST)) o.words = o.words.map(([t, x, y, px]) => ({ ...shape(t), x, y, px }));
const b = await chromium.launch({ channel: 'chrome' }), page = await b.newPage(); page.on('pageerror', (e) => console.log(e.message));
await Promise.all(Object.entries(LIST).map(async ([name, o]) => {
  const url = await page.evaluate(async ({ o, full, cut }) => {
    const load = async (u) => { const i = new Image(); i.src = u; await i.decode(); return i; }, W = 1920, H = 1080;
    const INK = '#0e0b12', CREAM = '#fff2d6', HOT = '#ffd877', BLOOD = '#c42e27', bg = await load(full), man = await load(cut);
    const canvas = () => { const c = document.createElement('canvas'); c.width = W; c.height = H; return [c, c.getContext('2d')]; };
    const [c, pen] = canvas(), X = o.hit[0] * W, Y = o.hit[1] * H;
    // The place rushes past: the picture laid over itself, bigger and bigger.
    pen.filter = `brightness(${o.light}) saturate(1.15)`; pen.drawImage(bg, 0, 0); pen.filter = 'none';
    const [d, q] = canvas(); q.drawImage(c, 0, 0); for (let i = 1; i < 26; i++) { const k = 1 + i * o.rush; q.globalAlpha = 1 / (i + 1); q.drawImage(c, X - X * k, Y - Y * k, W * k, H * k); } pen.drawImage(d, 0, 0);
    // Speed lines from the edges
    let a = 41; const r = () => (a = (a * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 90; i++) { const t = r() * 6.2832, from = 560 + r() * 420, wide = 0.0025 + r() * 0.006; pen.fillStyle = i % 4 ? 'rgba(255,242,214,.30)' : 'rgba(14,11,18,.5)'; pen.beginPath(); pen.moveTo(X + Math.cos(t) * from * 1.25, Y + Math.sin(t) * from * 0.8); pen.lineTo(X + Math.cos(t - wide) * 2400, Y + Math.sin(t - wide) * 2400); pen.lineTo(X + Math.cos(t + wide) * 2400, Y + Math.sin(t + wide) * 2400); pen.fill(); }
    let g = pen.createRadialGradient(X, Y, 80, X, Y, 620); g.addColorStop(0, 'rgba(255,190,90,.5)'); g.addColorStop(1, 'rgba(255,150,60,0)'); pen.globalCompositeOperation = 'screen'; pen.fillStyle = g; pen.fillRect(0, 0, W, H); pen.globalCompositeOperation = 'source-over';
    for (let i = 0; i < 34; i++) { const t = r() * 6.2832, far = 300 + r() * 520, s = Math.round(8 + r() * 22); pen.save(); pen.translate(X + Math.cos(t) * far, Y + Math.sin(t) * far); pen.rotate(r() * 3); pen.fillStyle = [CREAM, HOT, '#35c6c8', BLOOD][i % 4]; pen.fillRect(-s / 2, -s / 2, s, s); pen.restore(); }
    // The fighters, sharp, with the same edge as the first picture
    const tint = (colour) => { const [t, p] = canvas(); p.drawImage(man, 0, 0); p.globalCompositeOperation = 'source-in'; p.fillStyle = colour; p.fillRect(0, 0, W, H); return t; };
    for (const [far, colour, dx, dy] of [[17, INK, 8, 10], [10, CREAM, 0, 0], [4, INK, 0, 0]]) { const t = tint(colour); for (let i = 0; i < 36; i++) pen.drawImage(t, dx + Math.cos(i / 36 * 6.2832) * far, dy + Math.sin(i / 36 * 6.2832) * far); }
    pen.filter = 'contrast(1.16) saturate(1.25) brightness(1.06)'; pen.drawImage(man, 0, 0); pen.filter = 'none';
    const star = (A, B, colour) => { pen.fillStyle = colour; pen.beginPath(); for (let i = 0; i < 22; i++) { const k = Math.sin(i * 12.9 + 3) * 0.5 + 0.5, far = i % 2 ? B : A * (0.72 + 0.5 * k), t = 0.2 + i / 22 * 6.2832; pen.lineTo(X + Math.cos(t) * far, Y + Math.sin(t) * far); } pen.fill(); };
    if (o.burst) for (const [A, B, colour] of [[150, 58, INK], [130, 50, BLOOD], [96, 37, HOT], [56, 23, '#fff']]) star(A * o.burst, B * o.burst, colour);
    g = pen.createRadialGradient(W / 2, H / 2, 640, W / 2, H / 2, 1180); g.addColorStop(0, 'rgba(10,6,16,0)'); g.addColorStop(1, 'rgba(10,6,16,.55)'); pen.fillStyle = g; pen.fillRect(0, 0, W, H);
    // The words: the game's own pixel letters, in the logo's colours
    pen.lineJoin = 'round';
    for (const pass of [0, 1, 2]) for (const w of o.words) { const path = new Path2D(w.d); pen.save(); pen.translate(w.x, w.y); pen.rotate(o.turn); pen.translate(-w.w * w.px / 2, -4.5 * w.px); const put = (dx, dy, fill, line) => { pen.save(); pen.translate(dx, dy); pen.scale(w.px, w.px); pen.fillStyle = fill; if (line) { pen.strokeStyle = fill; pen.lineWidth = line * 2 / w.px; pen.stroke(path); } pen.fill(path); pen.restore(); };
      if (pass === 0) { put(6, 12, INK, 24); put(12, 20, INK, 24); } if (pass === 1) { put(5, 8, BLOOD, 10); } if (pass === 2) put(0, 0, CREAM, 0); pen.restore(); }
    return c.toDataURL('image/png');
  }, { o, full: b64(`${dir}/${name}-full.png`), cut: b64(`${dir}/${name}-cut.png`) });
  fs.writeFileSync(`${dir}/store-${name}.png`, Buffer.from(url.split(',')[1], 'base64'));
}));
const p = await b.newPage({ viewport: { width: 1920, height: 1080 } });
await p.setContent(`<body style="margin:0;display:flex;flex-wrap:wrap">${Object.keys(LIST).map((n) => `<img width=960 height=540 src="${b64(`${dir}/store-${n}.png`)}">`).join('')}`); await p.waitForTimeout(300); await p.screenshot({ path: `${dir}/store.png` }); await b.close();
