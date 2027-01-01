// The yard (the club map), drawn by exportMap.mjs into assets/map/ and src/shared/mapLook.luau.
import fs from 'node:fs';
import path from 'node:path';
import { luau } from '../luau.mjs';
import { PX, Recorder, bright, dome, film, filmed, flip, hex, load, mapKit, minus, mod, png, rgb, root, short, toLight, unchanged, way, xyz } from '../mapKit.mjs';

const { MAPS } = await load('sim/world/arena.js'), ARENA = MAPS.club, { KINDS, ground, overhead, beyond, crowdRows, LAMP } = await load('view/world/club/club.js');
const { LAMPS, lampLight } = await load('view/world/club/lamps.js'), { buildSky } = await load('view/world/club/sky.js'), { buildCrowd } = await load('view/world/club/crowd.js');

const SKY = { colour: 0x8592cc, ground: 0x6a5148, strength: 3 }, BIG = { at: LAMP.toArray(), colour: 0xffc894, strength: 165, angle: 0.98, soft: 0.25 }, COLD = { colour: 0x7fcfd6, strength: 2.6, from: [-10, 7, 0] }, FIRE = [1, 0.42, 0.12], FOG = { colour: 0x33283a, density: 0.0135 };
unchanged('view/world/club/club.js', ['0x33283a, 0.0135', '0x8592cc, 0x6a5148, 3.0', '0xffc894, 165, 0, 0.98, 0.25, 1.0', '0x7fcfd6, 2.6']);
const casts = ARENA.boxes.filter((b) => !['mat', 'warehouse', 'retaining', 'fence', 'sheets', 'deck', 'canopy'].includes(b.kind));
const kit = mapKit({ folder: 'assets/map', sky: SKY, big: BIG, casts, lampsAt: lampLight(ARENA.boxes) }), { out, paint, point, pictures, pieces, piece, corner, put, cuts } = kit;
for (const [name, o] of [['ground'], ['mud'], ['walls'], ['props'], ['far'], ['marks', { clear: true }]]) kit.picture(name, o); pictures.mud.rough = true;

// Which box belongs to which piece and picture.
const HOME = { mat: ['mat', 'props'], table: ['table', 'props'], dock: ['dock', 'props'], step: ['dock', 'props'], pallets: ['dock', 'props'], jersey: ['barriers', 'props'], crate: ['crates', 'props'], drum: ['drums', 'props'], pillar: ['pillars', 'props'], van: ['van', 'props'], bonnet: ['van', 'props'], container: ['container', 'props'], generator: ['container', 'props'],
  warehouse: ['warehouse', 'walls'], canopy: ['warehouse', 'walls'], retaining: ['streetWall', 'walls'], fence: ['fence', 'walls'], sheets: ['sheets', 'walls'], deck: ['flyover', 'far'] };
const groups = new Map(), group = (name, picture) => { if (!groups.has(name)) groups.set(name, { picture, solid: [], flat: [] }); return groups.get(name); };
const record = (name, picture, run) => { const m = new Recorder(), d = new Recorder(), g = group(name, picture); run(m, d); g.solid.push(...m.quads); g.flat.push(...d.quads); };
ARENA.boxes.forEach((b, i) => record(...HOME[b.kind], (m, d) => KINDS[b.kind](m, d, b, i)));
record('rig', 'far', (m) => overhead(m)); record('city', 'far', (m, d) => beyond(m, d)); record('ground', 'ground', (m, d) => ground(m, d));

const cards = kit.settle(groups);

// The ground inside the walls is one picture, 32 by 32 m, and one flat piece. The mud has its own, so it can be shiny.
const MUD = { x: -10, z: -4, w: 4, d: 8 }, yard = { w: 1024, h: 1024, ...Object.fromEntries(['lit', 'plain', 'glow', 'wet'].map((k) => [k, Buffer.alloc(1024 * 1024 * 4, k === 'glow' ? 0 : 255)])) }, outside = [];
const painted = new Uint8Array(1024 * 1024), mudPatch = { w: MUD.w * PX, h: MUD.d * PX }; for (const k of ['lit', 'plain', 'glow', 'wet']) mudPatch[k] = Buffer.alloc(mudPatch.w * mudPatch.h * 4, 255);
for (const q of groups.get('ground').solid) {
  const x0 = q.o[0], z0 = q.o[2] - q.lv; if (x0 >= 16 || x0 + q.lu <= -16 || z0 >= 16 || q.o[2] <= -16) { outside.push(q); continue; } if (Math.abs(z0 + q.lv / 2) > 15) outside.push(q);
  const p = paint(q); for (let y = 0; y < p.h; y++) for (let x = 0; x < p.w; x++) { const X = Math.round((x0 + 16) * PX) + x, Y = Math.round((z0 + 16) * PX) + y; if (X < 1 * PX || Y < 0 || X > 31 * PX - 1 || Y > 1023) continue; painted[Y * 1024 + X] = 1; for (const k of ['lit', 'plain', 'glow', 'wet']) p[k].copy(yard[k], (Y * 1024 + X) * 4, (y * p.w + x) * 4, (y * p.w + x) * 4 + 4); }
}
for (let y = 0; y < 1024; y++) for (let x = 0; x < 1024; x++) { // under the mat and outside the walls: repeat the nearest paint, or it shines through at the edges
  if (painted[y * 1024 + x]) continue; let d = 1; while (d < 1024 && !(painted[y * 1024 + x - d] && x - d >= 0) && !(painted[y * 1024 + x + d] && x + d < 1024)) d++;
  const from = (y * 1024 + (x - d >= 0 && painted[y * 1024 + x - d] ? x - d : x + d)) * 4; for (const k of ['lit', 'plain', 'glow', 'wet']) yard[k].copy(yard[k], (y * 1024 + x) * 4, from, from + 4);
}
for (const k of ['lit', 'plain', 'glow', 'wet']) for (let y = 0; y < mudPatch.h; y++) { const from = (((MUD.z + 16) * PX + y) * 1024 + (MUD.x + 16) * PX) * 4; yard[k].copy(mudPatch[k], y * mudPatch.w * 4, from, from + mudPatch.w * 4); }
// Only what is between the walls is kept: 30 by 30 m.
const SIDE = 30 * PX, kept = { w: SIDE, h: SIDE }; for (const k of ['lit', 'plain', 'glow', 'wet']) { kept[k] = Buffer.alloc(SIDE * SIDE * 4); for (let y = 0; y < SIDE; y++) { const from = ((y + PX) * 1024 + PX) * 4; yard[k].copy(kept[k], y * SIDE * 4, from, from + SIDE * 4); } }
for (const [name, patch] of [['ground', kept], ['mud', mudPatch]]) { Object.assign(pictures[name], { w: patch.w, h: patch.h, pack() { return this; } }); pictures[name].patches.set('all', Object.assign(patch, { x: 0, y: 0 })); pictures[name].draw = (k) => patch[k]; }
const floor = (p, x, z, w, d, uv) => { const k = [[x, z + d], [x + w, z + d], [x + w, z], [x, z]].map(([X, Z]) => corner(p, [X, 0, Z], [0, 1, 0], uv(X, Z))); p.index.push(k[0], k[1], k[2], k[0], k[2], k[3]); };
const inYard = (x, z) => [(x + 15) / 30, (z + 15) / 30], yardPiece = piece('ground', 'ground'), R = MUD.x + MUD.w, B = MUD.z + MUD.d;
for (const [x, z, w, d] of [[-15, -15, 30, MUD.z + 15], [-15, MUD.z, MUD.x + 15, MUD.d], [R, MUD.z, 15 - R, MUD.d], [-15, B, 30, 15 - B]]) floor(yardPiece, x, z, w, d, inYard);
floor(piece('mud', 'mud'), MUD.x, MUD.z, MUD.w, MUD.d, (x, z) => [(x - MUD.x) / MUD.w, (z - MUD.z) / MUD.d]);
groups.delete('ground'); groups.get('city').solid.push(...outside);

/** How sharp: full inside the yard, less for what is only seen from far or high up (picture memory is short, see memory.mjs). */
function sharpness(name, q, cut) {
  const c = point(q, (cut.a0 + cut.a1) / 2, (cut.b0 + cut.b1) / 2), away = Math.max(Math.abs(c[0]) - 16, Math.abs(c[2]) - 16, 0);
  if ((q.n[1] > 0.9 && c[1] > 3.2) || (q.n[1] < -0.9 && c[1] < 0.5)) return 0.125; // nobody sees the tops of roofs
  if (name === 'city') return q.n[1] > 0.9 && !q.flat ? (c[2] > 0 || away > 10 ? 0.125 : 0.5) : away > 12 ? 0.25 : 0.5;
  return away > 3 ? 0.25 : name === 'flyover' || (c[1] > 5 && (name === 'warehouse' || name === 'streetWall')) ? 0.5 : name === 'streetWall' && c[0] > 16.5 ? 0.25 : 1;
}
for (const [name, g] of groups) {
  const p = piece(name, g.picture);
  for (const q of g.solid) for (const cut of cuts(q, 4)) put(p, q, pictures[g.picture].add(paint(q, { ...cut, scale: sharpness(name, q, cut) })), cut);
}
const CARD = { fence: 'fenceWire', sheets: 'sheetsWire', warehouse: 'neonSign' };
for (const { name, q } of cards) {
  if (q.frames) { // flames: one mesh for each picture of the loop
    const shift = Math.floor(mod(q.o[0] * 3, q.frames));
    for (let f = 0; f < q.frames; f++) { const p = pieces.find((k) => k.name === `fire${f + 1}`) ?? piece(`fire${f + 1}`, 'marks', { frame: f + 1 }); put(p, q, pictures.marks.add(paint(q, { clear: true, frame: (f + shift) % q.frames })), {}, true); }
    continue;
  }
  const title = CARD[name] ?? `${name}Signs`, p = pieces.find((k) => k.name === title) ?? piece(title, 'marks');
  for (const cut of cuts(q, 16)) put(p, q, pictures.marks.add(paint(q, { ...cut, clear: true })), cut, true);
}
kit.empty(); kit.savePictures();

// ---- The crowd: flat cards. Two meshes, standing about and going wild; show one of them.
{
  const mesh = buildCrowd(crowdRows(), { time: { value: 0 }, cheer: { value: 0 } }), g = mesh.geometry.attributes, { data, width, height } = mesh.material.map.image, people = flip(data, width, height); kit.savePicture('crowd', people, width, height, true);
  const calm = piece('crowd', 'crowd', { clear: true }), wild = piece('crowdCheer', 'crowd', { clear: true }); let seed = 9; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647), tone = [0, 0, 0];
  for (let i = 0; i < g.position.count; i += 4) {
    const phone = g.aWho.getZ(i) > 0.5, dice = rnd(), jump = Math.floor(rnd() * 5) / 32, at = [0, 1, 2, 3].map((k) => [g.position.getX(i + k), g.position.getY(i + k), g.position.getZ(i + k)]), uv = [0, 1, 2, 3].map((k) => [g.uv.getX(i + k), g.uv.getY(i + k)]);
    const a = minus(at[1], at[0]), b = minus(at[3], at[0]), n = [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]], len = Math.hypot(...n), colour = [g.color.getX(i), g.color.getY(i), g.color.getZ(i)];
    for (const [p, pose, up] of [[calm, dice < 0.55 ? 0 : 1, 0], [wild, dice < 0.35 ? 2 : 3, jump]]) {
      // The tint that brings this card closest to what the web game's film look makes of it.
      const u0 = Math.round(Math.min(uv[0][0], uv[1][0]) * width), u1 = Math.round(Math.max(uv[0][0], uv[1][0]) * width), v0 = Math.round((uv[0][1] + (phone ? 0 : pose / 4)) * height), v1 = Math.round((uv[3][1] + (phone ? 0 : pose / 4)) * height), top = [0, 0, 0], low = [1e-6, 1e-6, 1e-6];
      for (let y = v0; y < v1; y++) for (let x = u0; x < u1; x++) { const o = ((height - 1 - y) * width + x) * 4; if (people[o + 3] < 128) continue; film(...colour.map((c, k) => toLight[people[o + k]] * c), tone); for (let k = 0; k < 3; k++) { top[k] += tone[k] * people[o + k]; low[k] += people[o + k] ** 2; } }
      const tint = top.map((v, k) => Math.min(1, v / low[k])), first = p.pos.length / 3;
      at.forEach((c, k) => corner(p, [c[0], c[1] + (phone ? 0 : up), c[2]], n.map((v) => v / len), [uv[k][0], 1 - uv[k][1] - (phone ? 0 : pose / 4)], tint)); p.index.push(first, first + 1, first + 2, first, first + 2, first + 3);
    }
  }
}

// ---- The sky: a dome with one picture, and the same as six faces for Roblox's own Sky
const BALL = 110; let sun;
{
  const { data, width: W, height: H } = buildSky().material.map.image, sky = filmed(data, W, H);
  kit.savePicture('sky', sky, W, H); dome(kit, BALL, H);
  sun = way(690 / W, 78 / H);
  const S = 512, faces = { Ft: [[0, 0, -1], [1, 0, 0], [0, 1, 0]], Bk: [[0, 0, 1], [-1, 0, 0], [0, 1, 0]], Rt: [[1, 0, 0], [0, 0, 1], [0, 1, 0]], Lf: [[-1, 0, 0], [0, 0, -1], [0, 1, 0]], Up: [[0, 1, 0], [1, 0, 0], [0, 0, 1]], Dn: [[0, -1, 0], [1, 0, 0], [0, 0, -1]] };
  fs.mkdirSync(path.join(out, 'sky'));
  for (const [name, [f, r, u]] of Object.entries(faces)) { // named by where they look: Ft is -Z, Rt is +X
    const t = Buffer.alloc(S * S * 4, 255);
    for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) { const a = ((x + 0.5) / S) * 2 - 1, b = 1 - ((y + 0.5) / S) * 2, d = [0, 1, 2].map((k) => f[k] + r[k] * a + u[k] * b), l = Math.hypot(...d), px = Math.floor(mod(Math.atan2(d[2], -d[0]) / (Math.PI * 2), 1) * W), py = Math.max(0, Math.min(H - 1, Math.floor((Math.asin(d[1] / l) / (Math.PI / 2)) * H))); sky.copy(t, (y * S + x) * 4, ((H - 1 - py) * W + px) * 4, ((H - 1 - py) * W + px) * 4 + 4); }
    fs.writeFileSync(path.join(out, `sky/${name}.png`), png(t, S, S));
  }
}

// ---- mapLook.luau
const look = {
  lamp: { at: xyz(LAMP.toArray()), to: { x: 0, y: 0, z: 0 }, colour: hex(BIG.colour), strength: BIG.strength, reach: 28, angle: short((BIG.angle * 360) / Math.PI, 1), soft: BIG.soft, shadows: true },
  lamps: LAMPS.map((l) => ({ at: xyz(l.at), colour: bright(l.fire ? FIRE : l.colour), strength: l.power, reach: l.reach, angle: 360, fire: !!l.fire })),
  flicker: { from: 0.85, to: 1.15, perSecond: 12 },
  fighters: { strength: 0.58, colour: rgb([0.95, 0.95, 1]) },
  fill: { above: hex(SKY.colour), below: hex(SKY.ground), strength: SKY.strength },
  cold: { at: xyz(COLD.from), to: { x: 0, y: 0, z: 0 }, colour: hex(COLD.colour), strength: COLD.strength },
  fog: { colour: hex(FOG.colour), density: FOG.density, from: 14, to: 108 },
  sky: { radius: BALL, moon: xyz(sun.map((v) => short(v, 3))), colours: [0, 32, 64, 96, 128, 192, 255].map((y) => { const t = pictures.sky, d = skyRow(y); return { height: short((y / t.h) * 90, 1), colour: d }; }) },
  shafts: [-1.75, 1.75].flatMap((x) => [-1.75, 1.75].map((z) => ({ from: { x, y: 6.66, z }, to: { x, y: 0.9, z }, widthFrom: 0.64, widthTo: 3.8 }))),
  shaft: { colour: bright([1, 0.72, 0.4]), strength: 0.055 },
  fire: { frames: 4, perSecond: 11 },
  cheer: { rest: 0.12, fade: 0.7, down: 1, matchOver: 1, knockdown: 0.9, roundOver: 0.8, slam: 0.8, shieldBreak: 0.7, grab: 0.4 },
  gunLight: 0.72,
  pieces: kit.savePieces(),
};
function skyRow(up) { const { data, width } = buildSky().material.map.image, c = [0, 0, 0], tone = [0, 0, 0]; for (let x = 0; x < width; x++) { const o = (up * width + x) * 4; film(toLight[data[o]], toLight[data[o + 1]], toLight[data[o + 2]], tone); for (let k = 0; k < 3; k++) c[k] += tone[k] / width / 255; } return rgb(c); }
fs.writeFileSync(path.join(root, 'src/shared/mapLook.luau'), `-- Made by tools/exportMap.mjs from the web game, don't edit by hand.
-- How the yard looks. Places and reach in metres, colours 0 to 1 as on a screen, angle in degrees from edge to edge.
-- The pictures in assets/map/ already hold all this light: the lamps are for fighters, guns and the plain pictures.
--   lamp    the floodlights over the mat as one lamp, the only one with shadows
--   lamps   the small ones. fire: flickers between flicker.from and flicker.to
--   fighters the light from everywhere as the fighters, hands and guns get it in Roblox, matched by eye
--   fill    light from everywhere, from above and below
--   cold    the cold edge on the fighters, from the dock; the yard itself ignores it
--   fog     density is the web game's (squared fog); from and to are the nearest straight fog
--   sky     colours by height above the horizon in degrees, for when the picture isn't there; moon is a direction
--   shafts  haze under the floodlights, for Beams that face the camera
--   pieces  the meshes in assets/map/. middle and size are where the mesh goes. clear: has see-through pixels.
--           Show one of fire1 to fire4 at a time, and crowd or crowdCheer. Cheer numbers are the web game's.
return ${luau(look)}
`);
