// Faces, guns and the logo for the menus, as small pixel pictures:   node tools/exportPictures.mjs
// The web game draws them itself (view/opponents.js, view/items/gunPictures.js). They go to assets/pictures/*.png to look at,
// and as text to src/client/hudParts/pictureData.luau, so nothing has to be uploaded.
// Starts the web game's own server on port 5203 and stops it at the end. Only one can run at a time: if there is one
// already, give its address instead:   WEB_URL=http://localhost:5202 node tools/exportPictures.mjs
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.env.WEB_GAME ?? path.join(root, "../Let's Wrestle"));
const PORT = 5203, FACE = 72, GUN = [128, 52], LOGO = [200, 68], MOST = 60; // most colours in one picture
const { chromium } = createRequire(path.join(game, 'package.json'))('playwright-core');
const URL = process.env.WEB_URL ?? `http://localhost:${PORT}`, server = process.env.WEB_URL ? null : spawn(process.execPath, [path.join(game, 'node_modules/vite/bin/vite.js'), '--port', String(PORT), '--strictPort'], { cwd: game, stdio: ['ignore', 'ignore', 'pipe'] }); let said = ''; server?.stderr.on('data', (d) => { said += d; });
let browser, found;
try {
  for (let i = 0; ; i++) { if (server && server.exitCode !== null) throw new Error(`the web game's server stopped. Only one can run at a time, so wait for the other one:\n${said}`); try { if ((await fetch(`${URL}/`)).ok) break; } catch { /* not up yet */ } if (i > 60) throw new Error('the web game does not start'); await new Promise((r) => setTimeout(r, 500)); }
  browser = await chromium.launch({ channel: 'chrome', args: ['--mute-audio', '--enable-gpu', '--use-angle=d3d11'] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  await page.goto(`${URL}/?guns=pistol,smg`); await page.waitForFunction(() => window.__game?.view.gunPictures?.pistol, null, { timeout: 60000 });
  found = await page.evaluate(async () => {
    const portraitOf = (who) => __game.view.portraitOf(who), list = { player: portraitOf('player'), reed: portraitOf('easy'), flint: portraitOf('normal'), slab: portraitOf('hard') }, out = {};
    const { gunPictures } = await import('/src/view/items/gunPictures.js'), { GUN_VIEWS } = await import('/src/guns/models.js');
    for (const [id, url] of [...Object.entries(list), ...Object.entries(gunPictures(__game.view.renderer, Object.keys(GUN_VIEWS)))]) {
      const img = new Image(); img.src = url; await img.decode(); const c = new OffscreenCanvas(img.width, img.height), g = c.getContext('2d'); g.drawImage(img, 0, 0);
      out[id] = { w: img.width, h: img.height, px: Array.from(g.getImageData(0, 0, img.width, img.height).data) };
    }
    const svg = (await (await fetch('/logo.svg')).text()).replace('<svg ', '<svg width="1021" height="332" '), img = new Image(); img.src = `data:image/svg+xml,${encodeURIComponent(svg)}`; await img.decode();
    const c = new OffscreenCanvas(1021, 332), g = c.getContext('2d'); g.drawImage(img, 0, 0); out.logo = { w: 1021, h: 332, px: Array.from(g.getImageData(0, 0, 1021, 332).data) };
    return out;
  });
} finally { await browser?.close(); server?.kill(); }

/** Smaller: each new pixel is the average of what it covers, and solid or not there at all. */
function shrink({ w, h, px }, [W, H]) {
  const out = new Array(W * H * 4).fill(0);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const sum = [0, 0, 0, 0]; let n = 0;
    for (let j = Math.floor(y * h / H); j < Math.ceil((y + 1) * h / H); j++) for (let i = Math.floor(x * w / W); i < Math.ceil((x + 1) * w / W); i++) { const k = (j * w + i) * 4, a = px[k + 3]; n++; sum[3] += a; for (let c = 0; c < 3; c++) sum[c] += px[k + c] * a; }
    if (sum[3] / n > 110) { for (let c = 0; c < 3; c++) out[(y * W + x) * 4 + c] = sum[c] / sum[3]; out[(y * W + x) * 4 + 3] = 255; }
  }
  const solid = (x, y) => x >= 0 && y >= 0 && x < W && y < H && out[(y * W + x) * 4 + 3] === 255, edge = [];
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (!solid(x, y) && (solid(x - 1, y) || solid(x + 1, y) || solid(x, y - 1) || solid(x, y + 1))) edge.push((y * W + x) * 4);
  for (const k of edge) out.splice(k, 4, 13, 12, 20, 254); // an ink outline
  return { w: W, h: H, px: out };
}
/** The name of the game in mat orange, light on its upper edges, standing on thick ink. */
function painted({ w, h, px }) {
  const [W, H] = LOGO, DEEP = 4, EDGE = 1, out = new Array(W * H * 4).fill(0), iw = W - DEEP - EDGE * 2, ih = H - DEEP - EDGE * 2, solid = Array.from({ length: H }, () => new Array(W).fill(false));
  for (let y = 0; y < ih; y++) for (let x = 0; x < iw; x++) { let sum = 0, n = 0; for (let j = Math.floor(y * h / ih); j < (y + 1) * h / ih; j++) for (let i = Math.floor(x * w / iw); i < (x + 1) * w / iw; i++) { sum += px[(j * w + i) * 4 + 3] ?? 0; n++; } solid[y + EDGE][x + EDGE] = sum / n > 127; }
  const at = (x, y) => !!solid[y]?.[x], put = (x, y, c) => { const k = (y * W + x) * 4; out[k] = c[0]; out[k + 1] = c[1]; out[k + 2] = c[2]; out[k + 3] = 255; };
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (at(x, y)) { put(x, y, !at(x, y - 1) ? [255, 216, 119] : !at(x, y + 1) ? [217, 122, 22] : [238, 154, 6]); continue; }
    let ink = false; for (let d = 0; d <= DEEP && !ink; d++) for (let j = -EDGE; j <= EDGE; j++) for (let i = -EDGE; i <= EDGE; i++) ink ||= at(x - d + i, y - d + j);
    if (ink) put(x, y, [13, 12, 20]);
  }
  return { w: W, h: H, px: out };
}
/** At most MOST colours: boxes of colours are cut in two where they differ most. */
function fewer({ w, h, px }) {
  const all = new Map(); for (let k = 0; k < px.length; k += 4) if (px[k + 3]) { const c = [px[k], px[k + 1], px[k + 2]].map(Math.round), id = c.join(); all.set(id, { c, n: (all.get(id)?.n ?? 0) + 1 }); }
  const boxes = [[...all.values()]], span = (b) => [0, 1, 2].map((i) => Math.max(...b.map((e) => e.c[i])) - Math.min(...b.map((e) => e.c[i])));
  while (boxes.length < MOST) {
    const at = boxes.map((b, i) => [b.length > 1 ? Math.max(...span(b)) * Math.sqrt(b.reduce((s, e) => s + e.n, 0)) : 0, i]).sort((a, b) => b[0] - a[0])[0]; if (!at[0]) break;
    const b = boxes[at[1]], s = span(b), i = s.indexOf(Math.max(...s)), half = b.reduce((t, e) => t + e.n, 0) / 2; b.sort((p, q) => p.c[i] - q.c[i]);
    let n = 0, cut = 0; while (cut < b.length - 1 && (n += b[cut].n) < half) cut++; boxes.splice(at[1], 1, b.slice(0, Math.max(1, cut)), b.slice(Math.max(1, cut)));
  }
  const to = new Map(), colours = boxes.map((b, i) => { const n = b.reduce((s, e) => s + e.n, 0); for (const e of b) to.set(e.c.join(), i); return [0, 1, 2].map((k) => Math.round(b.reduce((s, e) => s + e.c[k] * e.n, 0) / n)); });
  const index = []; for (let k = 0; k < px.length; k += 4) index.push(px[k + 3] ? to.get([px[k], px[k + 1], px[k + 2]].map(Math.round).join()) : -1);
  return { w, h, colours, index };
}
// One letter a pixel; a space is see-through. No quotes and no backslash.
const SIGNS = [...'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'];
const order = ['player', 'reed', 'flint', 'slab', 'pistol', 'smg', 'rifle', 'sniper', 'logo'], rows = [];
fs.mkdirSync(path.join(root, 'assets/pictures'), { recursive: true });
const painter = await chromium.launch({ channel: 'chrome' }), page = await painter.newPage();
for (const id of order) {
  const p = found[id]; if (!p) throw new Error(`no picture of ${id}`);
  const small = fewer(id === 'logo' ? painted(p) : p.w === FACE ? p : shrink(p, GUN));
  rows.push(`\t${id} = {\n\t\tw = ${small.w}, h = ${small.h},\n\t\tcolours = { ${small.colours.map(([r, g, b]) => `0x${((r << 16) | (g << 8) | b).toString(16).padStart(6, '0')}`).join(', ')} },\n\t\tpixels = "${small.index.map((i) => (i < 0 ? ' ' : SIGNS[i])).join('')}",\n\t},`);
  const url = await page.evaluate(({ w, h, colours, index }) => { const c = Object.assign(document.createElement('canvas'), { width: w, height: h }), g = c.getContext('2d'); index.forEach((n, i) => { if (n < 0) return; g.fillStyle = `rgb(${colours[n]})`; g.fillRect(i % w, Math.floor(i / w), 1, 1); }); return c.toDataURL(); }, small);
  fs.writeFileSync(path.join(root, `assets/pictures/${id}.png`), Buffer.from(url.split(',')[1], 'base64'));
}
await painter.close();
const text = `-- Made by tools/exportPictures.mjs from the web game, don't edit by hand.\n-- One letter a pixel, row after row: ${SIGNS.slice(0, MOST).join('')} are the colours, a space is see-through.\nreturn {\n${rows.join('\n')}\n}\n`;
fs.writeFileSync(path.join(root, 'src/client/hudParts/pictureData.luau'), text); console.log(`pictureData.luau: ${order.length} pictures, ${Math.round(text.length / 1024)} KB`);
process.exit(0);
