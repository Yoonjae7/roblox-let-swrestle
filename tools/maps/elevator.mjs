// The lift, drawn by exportMap.mjs into assets/maps/elevator/ and src/shared/mapLooks/elevator.luau.
// One picture for everything. Each wall is a mesh of its own, because the camera may step back through it.
import { PX, Recorder, bright, dot, film, filmed, hex, load, mapKit, minus, png, rgb, saveLook, short, fighterLight, toLight, unchanged, xyz } from '../mapKit.mjs';

const { MAPS } = await load('sim/world/arena.js'), ROOM = MAPS.elevator, lift = await load('view/world/lift/lift.js'), { DRAW, WALLS, LIGHTS, GLASS, LOOK, H, TOP } = lift;
const { LAYER } = await load('view/world/club/surfaces.js'), { lampLight } = await load('view/world/club/lamps.js'), { GLYPHS } = await load('view/world/club/letters.js'), { RAMPS: R } = await load('view/pixels/palette.js');

const SKY = { colour: 0x9fbfb2, ground: 0x6a6652, strength: 1.75 }, BIG = { at: lift.BIG.toArray(), colour: 0xeafbe0, strength: 50, angle: 0.95, soft: 0.35 }, SIDE = { colour: 0xffb469, strength: 1.3, from: [1, 3, -8] };
unchanged('view/world/lift/lift.js', ['0x16201f, 0.012', '0x9fbfb2, 0x6a6652, 1.75', '0xeafbe0, 50, 0, 0.95, 0.35, 1.0', '0xffb469, 1.3', 'position.set(1, 3, -8)', '[0.045, 0.06, 0.055, 0, 1]', 'plate(1.12, 0.39, 0, 2.64, -H + 0.056', 'plate(0.25, 0.9375, x, 34 / 32 + 0.46875, -H - 0.112', '0.35 + 0.65 * ride.power', '0.72 + 0.28 * ride.bad']);
const eyes = [[0, 0], [1.2, 1.2], [-1.2, 1.2], [1.2, -1.2], [-1.2, -1.2]].map(([x, z]) => [x, 1.6, z]);
const kit = mapKit({ folder: 'assets/maps/elevator', sky: SKY, big: BIG, casts: [], lampsAt: lampLight(ROOM.boxes.filter((b) => !b.roof), lift.LAMPS), look: LOOK, eyes });
kit.picture('room');

const groups = new Map(), record = (name, run, more = {}) => { const m = new Recorder(), d = new Recorder(); run(m, d); groups.set(name, { solid: m.quads, flat: d.quads, more }); };
record('room', (m, d) => lift.floorAndCeiling(m, d));
for (const [side, wall] of Object.entries(WALLS)) {
  record(side, (m, d) => DRAW[side](m, d, wall), { side });
  record(`${side}Away`, (m) => lift.shaft(m, wall), { side, away: true }); for (const q of groups.get(`${side}Away`).solid) q.lampsAt = () => [0.045, 0.06, 0.055, 0, 1]; // what is behind a wall: the room goes on, in the dark
}
record('badLight', (m) => m.quad([LIGHTS[1] - 0.25, TOP - 0.062, 1], [0, 0, -2], [0.5, 0, 0], { layer: 'liftCeiling', at: [2, 2], glow: 1 }));
const west = groups.get('west'), glass = west.flat.find((q) => q.layer === LAYER.liftGlass); west.flat = west.flat.filter((q) => q !== glass);
const cards = kit.settle(groups); if (cards.length) throw new Error(`${cards.length} signs hang loose: ${cards.map((c) => c.name)}`);

/** Roblox can't mirror. So this is an old steel mirror gone dull: the room as it lies in it from the middle of the
 *  lift, far too blurred to miss anybody in it, with the web game's own smears on top. */
function dullMirror() {
  const W = Math.round(glass.lu * PX), Hh = Math.round(glass.lv * PX), EYE = [0.9, 1.6, 0], seen = ['room', 'north', 'south', 'east', 'badLight'].flatMap((n) => groups.get(n).solid), px = new Float64Array(9), over = new Float64Array(9), raw = new Float64Array(W * Hh * 3);
  for (let j = 0; j < Hh; j++) for (let i = 0; i < W; i++) {
    const p = kit.point(glass, (i + 0.5) / W, 1 - (j + 0.5) / Hh), d = minus(p, EYE); d[0] = -d[0]; let best = null;
    for (const q of seen) { const into = dot(d, q.n); if (into >= 0) continue; const t = dot(minus(q.o, p), q.n) / into; if (t < 0.02 || (best && t >= best.t)) continue; const at = minus(p.map((v, k) => v + d[k] * t), q.o), a = dot(at, q.u) / (q.lu * q.lu), b = dot(at, q.v) / (q.lv * q.lv); if (a >= 0 && b >= 0 && a < 1 && b < 1) best = { t, q, a, b }; }
    if (best) { kit.shade(best.q, best.a, best.b, false, px); for (let k = 0; k < 3; k++) raw[(j * W + i) * 3 + k] = toLight[Math.round(px[k])]; }
  }
  const blur = (from, r) => { const to = new Float64Array(from.length); for (let j = 0; j < Hh; j++) for (let i = 0; i < W; i++) { let n = 0; const s = [0, 0, 0]; for (let y = -r; y <= r; y++) for (let x = -r; x <= r; x++) { const X = i + x, Y = j + y; if (X < 0 || Y < 0 || X >= W || Y >= Hh) continue; n++; for (let k = 0; k < 3; k++) s[k] += from[(Y * W + X) * 3 + k]; } for (let k = 0; k < 3; k++) to[(j * W + i) * 3 + k] = s[k] / n; } return to; };
  const soft = blur(blur(raw, 4), 3), patch = Object.fromEntries(['lit', 'plain', 'glow', 'wet'].map((k) => [k, Buffer.alloc(W * Hh * 4, 255)])), grain = Array.from({ length: W }, (_, i) => 0.94 + 0.12 * ((Math.sin(i * 12.9898) * 43758.5453) % 1 + 1) % 0.12); patch.w = W; patch.h = Hh; patch.glow.fill(0);
  for (let j = 0; j < Hh; j++) for (let i = 0; i < W; i++) {
    const o = (j * W + i) * 4, step = ((i & 1) * 2 + (j & 1) * 3) / 6 - 0.4; kit.shade(glass, (i + 0.5) / W, 1 - (j + 0.5) / Hh, true, over);
    for (let k = 0; k < 3; k++) { const v = soft[(j * W + i) * 3 + k] * 0.8 * grain[i], s = 255 * (v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055), banded = Math.round(s / 7 + step * 0.7) * 7; patch.lit[o + k] = Math.max(0, Math.min(255, Math.round(banded + (over[k] - banded) * over[7]))); patch.plain[o + k] = patch.lit[o + k]; patch.glow[o + k] = 0; }
    patch.glow[o + 3] = 255;
  }
  return patch;
}

for (const [name, g] of groups) {
  const p = kit.piece(name, 'room', { extra: g.more });
  for (const q of g.solid) for (const cut of kit.cuts(q, 5)) kit.put(p, q, kit.pictures.room.add(kit.paint(q, { ...cut, scale: g.more.away ? 0.25 : 1 })), cut);
  if (name === 'west') kit.put(p, { ...glass, glow: 0 }, kit.pictures.room.add(dullMirror()));
}
kit.empty(); kit.savePictures();

// ---- What moves: the floors behind the slots in the doors, and the number over them (drawn in map.luau)
const floors = lift.passing().image, once = filmed(floors.data, floors.width, floors.height); kit.savePicture('floors', Buffer.concat([once, once]), floors.width, floors.height * 2); // twice, so it can roll past
const shown = (h) => { const to = [0, 0, 0]; film(...[h >> 16, (h >> 8) & 255, h & 255].map((v) => toLight[v]), to); return rgb(to.map((v) => v / 255)); };
const { lamp, side, fill } = fighterLight({ sky: SKY, big: BIG, side: SIDE }), room = ['room', 'north', 'south', 'east', 'west'].flatMap((n) => groups.get(n).solid);

saveLook('elevator', `The lift. Places in metres.
  sides    the walls: when the camera is behind one (further out than half), hide its pieces and show its "away" pieces
  counter  the number over the doors. Letters are 5 by 7 dots, one number a row from the top, the leftmost dot is 16
  slots    the glass in the doors; the picture "floors" rolls past behind it, one floor is "floor" pixels high
  dim      how bright the room is when the bad light is at 0.12, and when all power is at 0.5; 1 is normal`, {
  lamp: { at: xyz(BIG.at), to: { x: 0, y: 0, z: 0 }, colour: hex(BIG.colour), strength: BIG.strength, ...lamp, angle: short((BIG.angle * 360) / Math.PI, 1), soft: BIG.soft, shadows: true },
  lamps: LIGHTS.map((x, i) => ({ at: { x, y: 2.5, z: 0 }, colour: bright([0.8, 1, 0.9]), strength: 0.75, reach: 6.5, angle: 360, fire: false, bad: i === 1 })),
  fighters: fill,
  cold: { at: xyz(SIDE.from), to: { x: 0, y: 1, z: 0 }, colour: hex(SIDE.colour), strength: SIDE.strength, ...side },
  fog: { colour: hex(0x16201f), density: 0.012 }, background: hex(0x070a0b), gunLight: 0.9,
  half: H, sides: Object.fromEntries(Object.entries(WALLS).map(([k, [x, z]]) => [k, { x, z }])),
  counter: { at: { x: 0, y: 2.64, z: -H + 0.056 }, width: 1.12, height: 0.39, across: 40, down: 14, back: [shown(0x140a0e), shown(0x1c0c10)], ink: shown(R.blood[4]), arrows: [shown(R.sodium[2]), shown(R.sodium[3])], perSecond: 2.5, letters: Object.fromEntries([...'0123456789GB'].map((c) => [c, GLYPHS[c]])) },
  slots: { at: [-0.3125, 0.3125].map((x) => ({ x, y: 34 / 32 + 0.46875, z: -H - 0.112 })), width: 0.25, height: 0.9375, picture: 'floors', across: 8, floor: 96 },
  dim: { bad: kit.dimmed(room, { bad: 0.12 }), power: kit.dimmed(room, { power: 0.5 }), badLight: kit.dimmed(groups.get('badLight').solid, { power: 0.12 }), badLightPower: kit.dimmed(groups.get('badLight').solid, { power: 0.5 }) },
  pieces: kit.savePieces(),
});
