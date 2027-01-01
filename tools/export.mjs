// Takes fighters, guns and wrestling moves out of the web game and writes them as files
// Roblox Studio can import:   node tools/export.mjs [folder of the web game]
// Run it again whenever the web game's models or moves change.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { Glb, png } from './glb.mjs';

const here = path.dirname(fileURLToPath(import.meta.url)), game = path.resolve(process.argv[2] ?? path.join(here, "../../Let's Wrestle")), out = path.join(here, '../assets');
const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href);
const RATE = 30, MOST = 20000; // pictures a second of a move; most triangles Roblox takes in one mesh

const { PLAYER_LOOK, DUMMY_LOOK, OPPONENT_LOOKS } = await load('view/characters/looks.js');
const { CharacterModel } = await load('view/characters/characterModel.js');
const { bodySheet } = await load('view/characters/body.js');
const { skinPixels } = await load('view/characters/skin/skin.js');
const { Pair } = await load('view/characters/wrestling/pair.js');
const { MOVES, GAP } = await load('view/characters/wrestling/takedown.js');
const { SEOI } = await load('view/characters/wrestling/seoi.js');
const { TIMELINE } = await load('sim/grapple/timeline.js');
const { GUN_VIEWS } = await load('guns/models.js');

const write = (name, data) => { const file = path.join(out, name); fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, data); return `${Math.round(data.length / 1024)} KB`; };
const triangles = (g) => (g.index?.count ?? g.attributes.position.count) / 3;
function fits(name, n) { if (n > MOST) throw new Error(`${name}: ${n} triangles, Roblox takes ${MOST}`); return n; }

/** The web game keeps roughness where see-through belongs. This splits them. */
function split(rgba) {
  const colour = Buffer.from(rgba), rough = Buffer.alloc(rgba.length, 255);
  for (let i = 0; i < rgba.length; i += 4) { const r = rgba[i + 3]; colour[i + 3] = r < 31 ? 0 : 255; rough[i] = rough[i + 1] = rough[i + 2] = r; }
  return { colour, rough };
}

// ---- Fighters, each with the moves of both sides ----
const looks = { player: PLAYER_LOOK, dummy: DUMMY_LOOK, reed: OPPONENT_LOOKS.easy, flint: OPPONENT_LOOKS.normal, slab: OPPONENT_LOOKS.hard };
const moves = { takedown: MOVES.takedown, sprawl: MOVES.sprawl, seoi: { ...SEOI, length: TIMELINE.seoi.end } };

/** Every bone at every moment. Only the hips also move; the rest just turn. */
function bake(move) {
  const two = [new CharacterModel(PLAYER_LOOK), new CharacterModel(PLAYER_LOOK)], pair = new Pair(two[0].animator, two[1].animator, GAP);
  const from = move.from ?? 0, count = Math.ceil((move.length - from) * RATE) + 1, sides = two.map(({ animator: { rig } }) => ({ rig, hips: [], turns: rig.list.map(() => []) })), times = [];
  for (let i = 0; i < count; i++) {
    times.push(i / RATE); pair.pose(move, Math.min(move.length, from + i / RATE));
    for (const s of sides) { s.hips.push(...s.rig.list[0].position.toArray()); s.rig.list.forEach((b, k) => s.turns[k].push(...b.quaternion.toArray())); }
  }
  return { times: new Float32Array(times), sides };
}
const baked = {};
for (const [name, move] of Object.entries(moves)) {
  if (!move || !(move.length > 0)) throw new Error(`${name}: no such move in the web game`);
  const { times, sides } = bake(move); baked[`${name}_a`] = { times, ...sides[0] }; baked[`${name}_b`] = { times, ...sides[1] };
}

for (const [name, look] of Object.entries(looks)) {
  const model = new CharacterModel(look), g = model.mesh.geometry, { width, height } = bodySheet(look), { colour, rough } = split(skinPixels(look, 0, 4)), n = fits(name, triangles(g));
  const glb = new Glb(), skin = png(colour, width, height);
  const material = glb.material({ name: 'skin', alphaMode: 'MASK', pbrMetallicRoughness: { baseColorTexture: { index: glb.picture(name, skin) }, metallicFactor: 0, roughnessFactor: 0.85 } });
  const { rig } = model.animator, mesh = glb.mesh(name, g, material), ids = new Map(); glb.node({ name, mesh, skin: 0 });
  for (const b of new CharacterModel(look).animator.rig.list) ids.set(b.name, glb.node({ name: b.name, translation: b.position.toArray() }, b.parent?.isBone ? ids.get(b.parent.name) : null));
  const inverse = new Float32Array(rig.list.flatMap((b, i) => model.skeleton.boneInverses[i].toArray()));
  glb.json.skins = [{ joints: rig.list.map((b) => ids.get(b.name)), inverseBindMatrices: glb.accessor(inverse, 16), skeleton: ids.get(rig.list[0].name) }];
  glb.json.animations = Object.entries(baked).map(([title, { times, hips, turns }]) => {
    const input = glb.accessor(times, 1, { min: [0], max: [times.at(-1)] }), samplers = [], channels = [];
    const add = (node, key, data, size) => { samplers.push({ input, output: glb.accessor(new Float32Array(data), size) }); channels.push({ sampler: samplers.length - 1, target: { node, path: key } }); };
    add(ids.get(rig.list[0].name), 'translation', hips, 3);
    rig.list.forEach((b, i) => add(ids.get(b.name), 'rotation', turns[i], 4));
    return { name: title, samplers, channels };
  });
  write(`fighters/${name}-colour.png`, skin); write(`fighters/${name}-rough.png`, png(rough, width, height));
  console.log(`${name}: ${n} triangles, ${rig.list.length} bones, ${width}x${height} picture, ${write(`fighters/${name}.glb`, glb.file())}`);
}

// ---- Guns: moving parts stay apart, all four share one picture ----
const guns = Object.entries(GUN_VIEWS).map(([name, view]) => { const made = view.build(); return { name, root: made.isObject3D ? made : made.root ?? made.group }; });
let sheet = null;
for (const { root } of guns) root.traverse((o) => { sheet ??= o.isMesh && o.material.map?.image; });
const gunPaint = split(sheet.data), gunSkin = png(gunPaint.colour, sheet.width, sheet.height);
write('guns/guns-colour.png', gunSkin); write('guns/guns-rough.png', png(gunPaint.rough, sheet.width, sheet.height));
/** Pieces small enough for Roblox. Each keeps only the points it uses. */
function cut(g) {
  const all = triangles(g); if (all <= MOST) return [g];
  const count = Math.ceil(all / MOST), each = Math.ceil(all / count) * 3, index = g.index?.array ?? Uint32Array.from({ length: all * 3 }, (_, i) => i);
  return Array.from({ length: count }, (_, k) => {
    const used = new Map(), now = Array.from(index.slice(k * each, (k + 1) * each), (v) => { if (!used.has(v)) used.set(v, used.size); return used.get(v); }), attributes = {};
    for (const [key, a] of Object.entries(g.attributes)) { const array = new Float32Array(used.size * a.itemSize); for (const [from, to] of used) for (let j = 0; j < a.itemSize; j++) array[to * a.itemSize + j] = a.array[from * a.itemSize + j]; attributes[key] = { array, count: used.size, itemSize: a.itemSize }; }
    return { attributes, index: { array: Uint32Array.from(now), count: now.length } };
  });
}
for (const { name, root } of guns) {
  const glb = new Glb(), texture = glb.picture('guns', gunSkin), mats = new Map(); let n = 0, parts = 0;
  const material = (m) => {
    if (!mats.has(m)) mats.set(m, glb.material({ name: m.name || (m.map ? 'paint' : 'plain'), pbrMetallicRoughness: { ...(m.map ? { baseColorTexture: { index: texture } } : {}), baseColorFactor: [...m.color.toArray(), 1], metallicFactor: m.map ? 0.5 : 0, roughnessFactor: 0.5 } }));
    return mats.get(m);
  };
  const walk = (o, parent) => {
    const node = { name: o.name || `part${parts++}`, translation: o.position.toArray(), rotation: o.quaternion.toArray(), scale: o.scale.toArray() };
    const pieces = o.isMesh ? cut(o.geometry) : [];
    if (pieces.length) { n += triangles(o.geometry); node.mesh = glb.mesh(node.name, pieces[0], material(o.material)); }
    const id = glb.node(node, parent); pieces.slice(1).forEach((g, i) => glb.node({ name: `${node.name}_${i + 2}`, mesh: glb.mesh(`${node.name}_${i + 2}`, g, material(o.material)) }, id)); for (const c of o.children) walk(c, id);
  };
  root.name = name; walk(root, null);
  console.log(`${name}: ${n} triangles, ${write(`guns/${name}.glb`, glb.file())}`);
}
