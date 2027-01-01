// The street, drawn by exportMap.mjs into assets/maps/street/ and src/shared/mapLooks/street.luau.
// Nothing moves here in the web game either: the cars are parked.
import { PX, Recorder, bright, dome, film, filmed, hex, load, mapKit, mod, rgb, saveLook, short, fighterLight, toLight, unchanged, xyz } from '../mapKit.mjs';

const { MAPS } = await load('sim/world/arena.js'), BOXES = MAPS.street.boxes, { DRAW, LAMPS, LOOK, BIG: LAMP, ground, overhead } = await load('view/world/street/street.js');
const { lampLight } = await load('view/world/club/lamps.js'), { buildDusk } = await load('view/world/street/dusk.js');

const SKY = { colour: 0x8b98dc, ground: 0x8a6668, strength: 3.3 }, BIG = { at: LAMP.toArray(), colour: 0xffc88e, strength: 92, angle: 1, soft: 0.45 }, SIDE = { colour: 0xffb27a, strength: 1.7, from: [-8, 3, 0] }, FOG = { colour: 0x5b4a68, density: 0.0125 };
unchanged('view/world/street/street.js', ['0x5b4a68, 0.0125', '0x8b98dc, 0x8a6668, 3.3', '0xffc88e, 92, 0, 1.0, 0.45, 1.0', '0xffb27a, 1.7', 'position.set(-8, 3, 0)', "gunLight: 0.8"]);
const eyes = [-3.5, 2.5].flatMap((x) => [-9, -3, 3, 9].map((z) => [x, 1.6, z])), wide = ['shops', 'railings', 'site'];
const kit = mapKit({
  folder: 'assets/maps/street', sky: SKY, big: BIG, look: LOOK, eyes, gleam: 2.6, lampsAt: lampLight(BOXES.filter((b) => !['site', 'railings', 'post'].includes(b.kind)), LAMPS), casts: BOXES.filter((b) => !wide.includes(b.kind) && b.kind !== 'pavement'),
  haze: { colour: [FOG.colour >> 16, (FOG.colour >> 8) & 255, FOG.colour & 255], density: FOG.density, from: 12 }, // further than this nobody can tell that the fog is painted on
});
for (const [name, o] of [['ground'], ['walls'], ['props'], ['marks', { clear: true }]]) kit.picture(name, o);

const HOME = { shops: ['shops', 'walls'], railings: ['park', 'walls'], site: ['site', 'props'], car: ['cars', 'props'], post: ['posts', 'props'], bin: ['rubbish', 'props'], bags: ['rubbish', 'props'], phone: ['machines', 'props'], vending: ['machines', 'props'], skip: ['skip', 'props'], sand: ['sand', 'props'] };
const groups = new Map(), record = (name, picture, run) => { const m = new Recorder(), d = new Recorder(); if (!groups.has(name)) groups.set(name, { picture, solid: [], flat: [] }); const g = groups.get(name); run(m, d); g.solid.push(...m.quads, ...m.loose()); g.flat.push(...d.quads); };
for (const b of BOXES) if (HOME[b.kind]) record(...HOME[b.kind], (m, d) => DRAW[b.kind](m, d, b));
record('wires', 'props', (m) => overhead(m)); record('ground', 'ground', (m, d) => ground(m, d));
const cards = kit.settle(groups);

// ---- The ground between the fences is one picture, x from -5 to 7.5 and z from -16 to 16: pavement, road and what is painted on them
const X0 = -5, Z0 = -16, WIDE = 12.5 * PX, LONG = 32 * PX, whole = Object.fromEntries(['lit', 'plain', 'glow', 'wet'].map((k) => [k, Buffer.alloc(WIDE * LONG * 4, k === 'glow' ? 0 : 255)])), rest = [];
for (const q of groups.get('ground').solid) {
  const z = q.o[2] - q.lv / 2; if (q.n[1] < 0.9) { rest.push(q); continue; } if (Math.abs(z) > 16) { rest.push(q); continue; }
  const p = kit.paint(q); for (let y = 0; y < p.h; y++) for (let x = 0; x < p.w; x++) { const X = Math.round((q.o[0] - X0) * PX) + x, Y = Math.round((q.o[2] - q.lv - Z0) * PX) + y; if (X < WIDE && Y >= 0 && Y < LONG) for (const k of ['lit', 'plain', 'glow', 'wet']) p[k].copy(whole[k], (Y * WIDE + X) * 4, (y * p.w + x) * 4, (y * p.w + x) * 4 + 4); }
}
Object.assign(kit.pictures.ground, { w: WIDE, h: LONG, pack() { return this; }, draw: (k) => whole[k] });
const floor = kit.piece('ground', 'ground'); for (const [x0, x1, y] of [[-5, 0.5, 0.125], [0.5, 7.5, 0]]) { const k = [[x0, 16], [x1, 16], [x1, -16], [x0, -16]].map(([x, z]) => kit.corner(floor, [x, y, z], [0, 1, 0], [(x - X0) / 12.5, (z - Z0) / 32])); floor.index.push(k[0], k[1], k[2], k[0], k[2], k[3]); }
groups.set('further', { picture: 'walls', solid: rest, flat: [] }); groups.delete('ground');

/** How sharp: full where somebody can walk up to it, less for what is only seen from far or from below. */
function sharpness(name, q, cut) {
  const c = kit.point(q, (cut.a0 + cut.a1) / 2, (cut.b0 + cut.b1) / 2), away = Math.abs(c[2]) - 15;
  if ((q.n[1] > 0.9 && c[1] > 3) || (q.n[1] < -0.9 && c[1] < 0.5)) return 0.125; // nobody sees the tops of roofs
  if (name === 'further') return q.n[1] > 0.9 ? (away > 6 ? 0.125 : 0.25) : away > 1 ? 0.125 : 1;
  if (q.marks?.length && name === 'shops') return 1;
  if (name === 'shops') return away > 8 ? 0.125 : away > 0.5 ? 0.25 : c[1] > 8 ? 0.25 : c[1] > 4.1 ? 0.5 : 1;
  if (name === 'park') return c[0] > 9 || away > 4 ? 0.125 : q.lu > 1 && c[1] > 0.4 ? 0.25 : 0.5;
  if (name === 'wires') return away > 0 || c[1] > 5 ? 0.25 : 1;
  return name === 'site' && away > 1.5 ? 0.5 : 1;
}
for (const [name, g] of groups) { const p = kit.piece(name, g.picture); for (const q of g.solid) for (const cut of kit.cuts(q, 4)) kit.put(p, q, kit.pictures[g.picture].add(kit.paint(q, { ...cut, scale: sharpness(name, q, cut) })), cut); }
for (const { name, q } of cards) { const title = `${name}Cards`, p = kit.pieces.find((k) => k.name === title) ?? kit.piece(title, 'marks'); for (const cut of kit.cuts(q, 8)) kit.put(p, q, kit.pictures.marks.add(kit.paint(q, { ...cut, clear: true, scale: name === 'park' && (q.o[0] > 8 || Math.abs(q.o[2] + 2) > 19) ? 0.5 : 1 })), cut, true); }
kit.empty(); kit.savePictures();

const { data, width, height } = buildDusk().material.map.image; kit.savePicture('sky', filmed(data, width, height), width, height); dome(kit, 110, height, [-0.08, 0, 0.08, 0.2, 0.35, 0.55, 0.8, 1]);
const row = (up) => { const c = [0, 0, 0], tone = [0, 0, 0]; for (let x = 0; x < width; x++) { const o = (up * width + x) * 4; film(toLight[data[o]], toLight[data[o + 1]], toLight[data[o + 2]], tone); for (let k = 0; k < 3; k++) c[k] += tone[k] / width / 255; } return rgb(c); };

// The lamps for the fighters: one for each shop window, with both of the web game's in it, and the nearest street lamps.
const shops = LAMPS.filter((l) => l.at[1] < 2).slice(0, 8), few = [...shops.filter((_, i) => i % 2 === 0).map((l) => ({ ...l, at: [l.at[0], l.at[1], l.at[2] + 1], power: l.power * 2 })), ...LAMPS.filter((l) => l.at[1] > 5 && Math.abs(l.at[2]) < 10), ...LAMPS.slice(-2)];
const { lamp, side, fill } = fighterLight({ sky: SKY, big: BIG, side: SIDE });
saveLook('street', 'The street. Places in metres. Its fog is painted into what is far away.', {
  lamp: { at: xyz(BIG.at), to: { x: 0, y: 0, z: 0 }, colour: hex(BIG.colour), strength: BIG.strength, ...lamp, angle: short((BIG.angle * 360) / Math.PI, 1), soft: BIG.soft, shadows: true },
  lamps: few.map((l) => ({ at: xyz(l.at), colour: bright(l.colour), strength: short(l.power, 2), reach: l.reach, angle: 360, fire: false })),
  fighters: fill, cold: { at: xyz(SIDE.from), to: { x: 0, y: 1, z: 0 }, colour: hex(SIDE.colour), strength: SIDE.strength, ...side },
  fog: { colour: hex(FOG.colour), density: FOG.density }, sky: { radius: 110, colours: [20, 48, 96, 160, 255].map((y) => ({ height: short((y / height) * 90, 1), colour: row(y) })) },
  gunLight: 0.8, pieces: kit.savePieces(),
});
