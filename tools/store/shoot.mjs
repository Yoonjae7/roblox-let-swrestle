import { studio } from './kit.mjs';
import fs from 'node:fs';
const st = await studio(5193), dir = process.argv[2];
const helpers = () => {
  const PI = Math.PI;
  window.meet = (at, far, up = true) => { s.put(s.them, at[0], at[1], PI); s.put(s.you, at[0], at[1] + far, 0); s.unarmed(); s.foe = () => ({}); if (up) s.handsUp(); s.run(0.6, cmd); s.put(s.them, at[0], at[1], PI); s.put(s.you, at[0], at[1] + far, 0); s.them.shield = 0; s.run(0.03, cmd); };
  window.mountTo = (place) => { square(); s.tap('tackle'); s.run(2.7, cmd); const g = s.you.grapple.ground; g.wait = 1e9; s.them.stamina = 0;
    for (let n = 0; g.at !== place; n++) { if (n > 8) throw new Error('no ' + place); s.you.stamina = 100; s.tap('tackle'); s.tap('right', 1); s.run(1.05, cmd); s.until(() => g.act.kind === 'idle', cmd); } s.run(0.3, cmd); s.you.stamina = 100; };
  window.hold = (at, name) => { meet(at, 1.05, false); const h = { ...cmd, aim: true, wheel: name }; s.until(() => s.you.grapple?.clinch?.act.kind === 'idle', h); s.run(0.4, h); s.you.stamina = 100; s.tap('defend'); s.run(1 / 60, h); s.until(() => s.you.grapple.move === name, h); };
  window.mid = () => { const a = s.bone('bot', 'hips'), b = s.bone('player', 'hips'); return { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, z: (a.z + b.z) / 2 }; };
  // `n` moments, `gap` apart, each seen from the given side
  window.film = (n, gap, [x, y, z], fov, roll, up = 0.25) => { const r = []; for (let i = 0; i < n; i++) { const p = mid(); r.push(snap({ eye: [p.x + x, y, p.z + z], at: [p.x, p.y + up, p.z], fov, roll })); s.run(gap, cmd); } return r; };
};
const cutter = () => {
  window.cut = (lens, only) => {
    snap(lens, null);
    const { scene, rig, models } = s.view, keep = new Set((only ?? ['player', 'bot']).map((n) => models[n].root)), hid = [], { background, fog } = scene, shots = [];
    const walk = (o) => { if (keep.has(o)) return; if ((o.isMesh || o.isPoints || o.isSprite || o.isLine) && o.visible) { o.visible = false; hid.push(o); } o.children.forEach(walk); }; walk(scene);
    for (const c of [0x000000, 0xffffff]) { scene.fog = null; scene.background = new (scene.children.find((o) => o.isLight).color.constructor)(c); s.draw(scene, rig.camera); const k = document.createElement('canvas'); k.width = s.canvas.width; k.height = s.canvas.height; const p = k.getContext('2d'); p.drawImage(s.canvas, 0, 0); shots.push({ k, p, d: p.getImageData(0, 0, k.width, k.height) }); }
    hid.forEach((o) => { o.visible = true; }); scene.background = background; scene.fog = fog;
    const [b, w] = shots.map((x) => x.d.data), full = w[1] - b[1];
    for (let i = 0; i < b.length; i += 4) { const a = Math.max(0, Math.min(1, 1 - (w[i + 1] - b[i + 1]) / full)); b[i + 3] = a * 255; if (a > 0) for (let c = 0; c < 3; c++) b[i + c] = Math.min(255, b[i + c] / a); }
    shots[0].p.putImageData(shots[0].d, 0, 0); return shots[0].k.toDataURL('image/png').split(',')[1];
  };
};

const jobs = {
  suplex: ['club', () => { mountTo('back'); s.tap('tackle'); s.run(1.12, cmd); return two([1.62, 0.3, 0.5, 74, -7], 0.1, -0.42); }],
  punch: ['street', () => { meet([-2.2, -0.6], 2.9); s.tap('special', 'superman'); s.run(0.36, cmd); return two([1.45, 0.4, 0.2, 72, -7], 0.2); }],
  throw: ['street', () => { hold([-2.2, -0.6], 'uchi'); s.run(0.63, cmd); return two([1.75, 0.35, 0.85, 66, 6], 0.02, -0.42); }],
  kick: ['club', () => { box(1.4); s.them.shield = 0; s.tap('special', 'backkick'); s.run(0.43, cmd); return two([-1.65, 0.5, 0.2, 72, -7], 0.16); }],
};
await Promise.all([['suplex', 'punch'], ['throw', 'kick']].map(async (list) => { for (const n of list) { const [map, job] = jobs[n], p = await st.stage({ w: 1920, h: 1080, map }); await p.evaluate(helpers); await p.evaluate(cutter);
  await p.evaluate(() => { window.two = ([x, y, z, fov, roll], up, side = 0) => { const p = mid(), lens = { eye: [p.x + x, y, p.z + z + side], at: [p.x, p.y + up, p.z + side], fov, roll }; return { full: snap(lens), cut: cut(lens) }; }; });
  try { const r = await p.evaluate(`(${job})()`); for (const k in r) fs.writeFileSync(`${dir}/${n}-${k}.png`, Buffer.from(r[k], 'base64')); console.log(n); } catch (e) { console.log(n, e.message.split('\n')[0]); } await p.close(); } }));
await st.close(); process.exit(0);
