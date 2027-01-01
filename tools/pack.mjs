// Turns models (.glb) and their pictures into scripts, so the game can build them itself and
// nothing has to be uploaded:   node tools/pack.mjs [fighters] [guns] [items] [firstPerson] [maps]
// Without a name it makes everything new, with names only those.
//   assets/fighters, assets/guns, assets/firstPerson, assets/map, assets/maps/<map>  ->  src/shared/models/<name>.luau  (read by src/client/look/build.luau)
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), out = path.join(root, 'src/shared/models'), CHARS = 180000, BIGGEST = 1024;
const only = process.argv.slice(2), wants = (what) => !only.length || only.includes(what), at = (...p) => path.join(root, 'assets', ...p), names = (dir, end) => (fs.existsSync(at(dir)) ? fs.readdirSync(at(dir)).filter((f) => f.endsWith(end)).map((f) => f.slice(0, -end.length)) : []);
const MAPS = fs.existsSync(at('maps')) ? fs.readdirSync(at('maps')) : [];
for (const o of only) if (!['fighters', 'guns', 'items', 'firstPerson', 'maps'].includes(o)) throw new Error(`Nothing called ${o}`);
if (!only.length) fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(out, { recursive: true });
if (only.includes('maps')) for (const f of fs.readdirSync(out)) if (['map', 'yard', ...MAPS].some((m) => f.startsWith(`${m}-`))) fs.rmSync(path.join(out, f)); // the old pieces of the maps
const squeeze = (b) => zlib.zstdCompressSync(b, { params: { [zlib.constants.ZSTD_c_compressionLevel]: 19 } }).toString('base64');
let total = 0;
/** A script holds 200,000 characters, so long data goes on in <name>_2, <name>_3 ... */
function save(name, about, bytes) {
  const text = squeeze(bytes), pieces = text.match(new RegExp(`.{1,${CHARS}}`, 'g'));
  pieces.slice(1).forEach((p, i) => fs.writeFileSync(path.join(out, `${name}_${i + 2}.luau`), `return "${p}"\n`));
  fs.writeFileSync(path.join(out, `${name}.luau`), `-- Made by tools/pack.mjs, don't edit by hand.\nreturn ${luau({ ...about, bytes: bytes.length, pieces: pieces.length })}, "${pieces[0]}"\n`.replace(/^(.*\n)return ([\s\S]*), "(.*)"\n$/, (_, a, t, d) => `${a}return { about = ${t}, data = "${d}" }\n`));
  total += text.length; return `${Math.round(text.length / 1024)} KB`;
}

/** PNG to RGBA (8 bits, no interlace). */
export function unpng(file) {
  let at = 8, w, h, type; const parts = [];
  while (at < file.length) { const n = file.readUInt32BE(at), name = file.toString('latin1', at + 4, at + 8), d = file.subarray(at + 8, at + 8 + n); if (name === 'IHDR') { w = d.readUInt32BE(0); h = d.readUInt32BE(4); type = d[9]; if (d[8] !== 8 || d[12]) throw new Error('only plain 8 bit PNG'); } if (name === 'IDAT') parts.push(d); at += n + 12; }
  const size = { 0: 1, 2: 3, 6: 4 }[type]; if (!size) throw new Error(`PNG type ${type}`);
  const raw = zlib.inflateSync(Buffer.concat(parts)), row = w * size, px = Buffer.alloc(row * h), rgba = Buffer.alloc(w * h * 4, 255);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (row + 1)];
    for (let x = 0; x < row; x++) {
      const a = x >= size ? px[y * row + x - size] : 0, b = y ? px[(y - 1) * row + x] : 0, c = y && x >= size ? px[(y - 1) * row + x - size] : 0, p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
      px[y * row + x] = raw[y * (row + 1) + 1 + x] + [0, a, b, (a + b) >> 1, pa <= pb && pa <= pc ? a : pb <= pc ? b : c][f];
    }
  }
  for (let i = 0; i < w * h; i++) for (let k = 0; k < 4; k++) rgba[i * 4 + k] = size === 1 ? (k < 3 ? px[i] : 255) : k < size ? px[i * size + k] : 255;
  return { width: w, height: h, rgba };
}
function picture(name, file, box, { dark = false } = {}) {
  let { width, height, rgba } = unpng(fs.readFileSync(file));
  // The maps shine with their own colours. What is see-through must not: black doesn't, so no second picture is needed to say so.
  if (dark) for (let i = 0; i < rgba.length; i += 4) { const a = rgba[i + 3] / 255; if (a < 1) for (let k = 0; k < 3; k++) { const c = rgba[i + k] / 255, light = (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4) * a; rgba[i + k] = Math.round(screen(light) * 255); } }
  if (box) { // only the patches this model uses, each with its edge pixels repeated around it
    const cut = Buffer.alloc(box.w * box.h * 4);
    for (const r of box.patches) for (let y = -PAD; y < r.h + PAD; y++) for (let x = -PAD; x < r.w + PAD; x++) { const sx = r.x + Math.max(0, Math.min(r.w - 1, x)), sy = r.y + Math.max(0, Math.min(r.h - 1, y)); rgba.copy(cut, ((r.toY + y) * box.w + r.toX + x) * 4, (sy * width + sx) * 4, (sy * width + sx) * 4 + 4); }
    rgba = cut; width = box.w; height = box.h;
  }
  if (width > BIGGEST || height > BIGGEST) throw new Error(`${name}: ${width}x${height}, Roblox draws at most ${BIGGEST}`);
  return save(name, { width, height }, rgba);
}
const sizeOf = (file) => { const b = fs.readFileSync(file); return { width: b.readUInt32BE(16), height: b.readUInt32BE(20) }; };

export function openGlb(file) {
  const b = fs.readFileSync(file), n = b.readUInt32LE(12), json = JSON.parse(b.toString('utf8', 20, 20 + n)), bin = b.subarray(28 + n);
  const read = (i) => {
    const a = json.accessors[i], v = json.bufferViews[a.bufferView], size = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 }[a.type], [get, bytes, top] = { 5121: ['readUInt8', 1, 255], 5123: ['readUInt16LE', 2, 65535], 5125: ['readUInt32LE', 4, 1], 5126: ['readFloatLE', 4, 1] }[a.componentType];
    const from = (v.byteOffset ?? 0) + (a.byteOffset ?? 0), step = v.byteStride ?? size * bytes, list = new Float64Array(a.count * size);
    for (let k = 0; k < a.count; k++) for (let j = 0; j < size; j++) list[k * size + j] = bin[get](from + k * step + j * bytes) / (a.normalized ? top : 1);
    return { list, size, count: a.count };
  };
  return { json, read };
}

/** Numbers as 16 bits between the smallest and the largest. */
function small(a, size, parts) {
  const lo = Array(size).fill(Infinity), hi = Array(size).fill(-Infinity); a.forEach((v, i) => { lo[i % size] = Math.min(lo[i % size], v); hi[i % size] = Math.max(hi[i % size], v); });
  const b = Buffer.alloc(a.length * 2); a.forEach((v, i) => { const k = i % size, span = hi[k] - lo[k]; b.writeUInt16LE(span > 0 ? Math.round(((v - lo[k]) / span) * 65535) : 0, i * 2); });
  parts.push(b); return { lo, span: hi.map((h, k) => h - lo[k]) };
}

const PAD = 2;
/** Finds the patches of a shared picture a model uses and lays them close together. */
function patches(json, read, { width, height }) {
  let list = [];
  const boxOf = (uv, index, k) => { const u = [0, 1, 2].map((j) => uv[index[k + j] * 2] * width), v = [0, 1, 2].map((j) => uv[index[k + j] * 2 + 1] * height), x = Math.floor(Math.min(...u) + 1e-3), y = Math.floor(Math.min(...v) + 1e-3); return { x, y, x2: Math.max(x + 1, Math.ceil(Math.max(...u) - 1e-3)), y2: Math.max(y + 1, Math.ceil(Math.max(...v) - 1e-3)) }; };
  for (const m of json.meshes) for (const p of m.primitives) {
    if (p.attributes.TEXCOORD_0 === undefined || !json.materials[p.material]?.pbrMetallicRoughness?.baseColorTexture) continue;
    const uv = read(p.attributes.TEXCOORD_0).list, index = read(p.indices).list; for (let k = 0; k < index.length; k += 3) { const b = boxOf(uv, index, k); if (!list.some((o) => o.x <= b.x && o.y <= b.y && o.x2 >= b.x2 && o.y2 >= b.y2)) list.push(b); }
  }
  for (let again = true; again;) { // join the ones that touch
    again = false; const next = [];
    for (const b of list) { const o = next.find((n) => n.x <= b.x2 && b.x <= n.x2 && n.y <= b.y2 && b.y <= n.y2); if (o) { o.x = Math.min(o.x, b.x); o.y = Math.min(o.y, b.y); o.x2 = Math.max(o.x2, b.x2); o.y2 = Math.max(o.y2, b.y2); again = true; } else next.push({ ...b }); }
    list = next;
  }
  const rows = list.map((b) => ({ x: b.x, y: b.y, w: b.x2 - b.x, h: b.y2 - b.y })).sort((a, b) => b.h - a.h), area = rows.reduce((n, r) => n + (r.w + PAD * 2) * (r.h + PAD * 2), 0);
  const w = Math.min(BIGGEST, Math.max(...rows.map((r) => r.w + PAD * 2), Math.ceil(Math.sqrt(area) / 32) * 32)); let x = 0, y = 0, tall = 0;
  for (const r of rows) { const fw = r.w + PAD * 2, fh = r.h + PAD * 2; if (x + fw > w) { x = 0; y += tall; tall = 0; } r.toX = x + PAD; r.toY = y + PAD; x += fw; tall = Math.max(tall, fh); }
  const h = y + tall;
  return { patches: rows, w, h, move(uv, index) {
    const done = new Map();
    for (let k = 0; k < index.length; k += 3) {
      const b = boxOf(uv, index, k), r = rows.find((q) => q.x <= b.x && q.y <= b.y && q.x + q.w >= b.x2 && q.y + q.h >= b.y2);
      for (let j = 0; j < 3; j++) { const i = index[k + j]; if (done.has(i)) { if (done.get(i).r !== r) throw new Error('one point in two patches'); continue; } done.set(i, { r, u: uv[i * 2], v: uv[i * 2 + 1] }); }
    }
    for (const [i, { r, u, v }] of done) { uv[i * 2] = (u * width - r.x + r.toX) / w; uv[i * 2 + 1] = (v * height - r.y + r.toY) / h; }
  } };
}
// A .glb stores painted points as amounts of light, Roblox wants them as on a screen.
const screen = (v) => (v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055);

/** pixels: the picture size, and which part of it is used, when it has to be cut. */
function model(name, file, { cutPicture } = {}) {
  const { json, read } = openGlb(file), parts = [], nodes = [], joints = new Set(json.skins?.flatMap((s) => s.joints) ?? []), bones = []; let triangles = 0, box = null;
  if (cutPicture) box = patches(json, read, sizeOf(cutPicture));
  const walk = (i, parent) => {
    const n = json.nodes[i];
    if (joints.has(i)) { bones.push({ name: n.name, parent: joints.has(parent) ? json.nodes[parent].name : undefined, at: n.translation ?? [0, 0, 0] }); if (n.rotation && Math.abs(n.rotation[3]) < 0.99999) throw new Error(`${name}: ${n.name} rests turned`); }
    else {
      const node = { name: n.name, parent: parent === null ? undefined : json.nodes[parent].name, at: n.translation, turn: n.rotation && Math.abs(n.rotation[3]) < 0.9999999 ? n.rotation : undefined, size: n.scale?.some((s) => Math.abs(s - 1) > 1e-6) ? n.scale : undefined, hide: n.extras?.hide, meshes: [] };
      if (n.mesh !== undefined) for (const p of json.meshes[n.mesh].primitives) {
        const g = (k) => (p.attributes[k] === undefined ? null : read(p.attributes[k])), pos = g('POSITION'), index = p.indices === undefined ? Float64Array.from({ length: pos.count }, (_, k) => k) : read(p.indices).list, m = json.materials?.[p.material] ?? {}, look = m.pbrMetallicRoughness ?? {};
        const e = { points: pos.count, triangles: index.length / 3, skinned: p.attributes.JOINTS_0 !== undefined, material: m.name, glow: m.emissiveFactor?.some((v) => v > 0) ? m.emissiveFactor : undefined, clear: m.alphaMode && m.alphaMode !== 'OPAQUE' ? m.alphaMode : undefined, bothSides: m.doubleSided || undefined, colour: look.baseColorFactor?.slice(0, 3), metal: look.metallicFactor ?? 0, rough: look.roughnessFactor ?? 1 };
        const t = look.baseColorTexture; if (t) e.picture = json.images?.[json.textures[t.index].source]?.name ?? json.images?.[json.textures[t.index].source]?.uri?.replace(/^.*\/|\.png$/g, '');
        e.at = small(pos.list, 3, parts);
        const normal = Buffer.alloc(pos.count * 3); g('NORMAL').list.forEach((v, k) => normal.writeInt8(Math.round(Math.max(-1, Math.min(1, v)) * 127), k)); parts.push(normal);
        const uv = g('TEXCOORD_0')?.list ?? new Float64Array(pos.count * 2); if (box && t) box.move(uv, index);
        e.uv = small(uv, 2, parts);
        const c = g('COLOR_0'); e.painted = !!c; if (c) { const b = Buffer.alloc(pos.count * 3); for (let k = 0; k < pos.count; k++) for (let j = 0; j < 3; j++) b[k * 3 + j] = Math.round(screen(Math.max(0, Math.min(1, c.list[k * c.size + j]))) * 255); parts.push(b); }
        if (e.skinned) { const j = g('JOINTS_0').list, w = g('WEIGHTS_0').list, a = Buffer.alloc(pos.count * 4), b = Buffer.alloc(pos.count * 4); for (let k = 0; k < j.length; k++) { a[k] = j[k]; b[k] = Math.round(w[k] * 255); } parts.push(a, b); }
        const ix = Buffer.alloc(index.length * 2); index.forEach((v, k) => { if (v > 65535) throw new Error(`${name}: too many points`); ix.writeUInt16LE(v, k * 2); }); parts.push(ix);
        triangles += e.triangles; node.meshes.push(e);
      }
      nodes.push(node);
    }
    for (const c of n.children ?? []) walk(c, i);
  };
  for (const i of json.scenes[0].nodes) walk(i, null);
  const order = json.skins?.[0]?.joints.map((j) => json.nodes[j].name); // what the joint numbers mean
  return { text: `${name}: ${triangles} triangles, ${save(name, { nodes, bones: bones.length ? bones : undefined, order }, Buffer.concat(parts))}`, box };
}

if (wants('fighters')) for (const f of names('fighters', '.glb')) console.log(model(f, at('fighters', `${f}.glb`)).text, '| picture', picture(`${f}-colour`, at('fighters', `${f}-colour.png`)), picture(`${f}-rough`, at('fighters', `${f}-rough.png`)));
if (wants('guns')) for (const g of names('guns', '.glb')) { const { text, box } = model(g, at('guns', `${g}.glb`), { cutPicture: at('guns/guns-colour.png') }); console.log(text, `| picture ${box.w}x${box.h}`, picture(`${g}-colour`, at('guns/guns-colour.png'), box), picture(`${g}-rough`, at('guns/guns-rough.png'), box)); }
if (wants('items')) for (const g of names('items', '.glb')) { const { text, box } = model(g, at('items', `${g}.glb`), { cutPicture: at('items/items-colour.png') }); console.log(text, `| picture ${box.w}x${box.h}`, picture(`${g}-colour`, at('items/items-colour.png'), box), picture(`${g}-rough`, at('items/items-rough.png'), box)); }
if (wants('firstPerson')) for (const m of names('firstPerson', '.glb')) { const { text, box } = model(m, at('firstPerson', `${m}.glb`), { cutPicture: at('firstPerson/hands-colour.png') }); console.log(text, `| picture ${box.w}x${box.h}`, picture(`${m}-colour`, at('firstPerson/hands-colour.png'), box), picture(`${m}-rough`, at('firstPerson/hands-rough.png'), box)); }
// The yard is the oldest: its meshes are map-<piece>, its pictures yard-<picture>. The others: map-<map>-<piece>, <map>-<picture>.
if (wants('maps')) for (const [dir, mesh, paper] of [['map', 'map', 'yard'], ...MAPS.map((m) => [`maps/${m}`, `map-${m}`, m])]) {
  for (const m of names(dir, '.glb').filter((m) => m !== 'map')) console.log(model(`${mesh}-${m}`, at(dir, `${m}.glb`)).text);
  for (const p of names(dir, '.png').filter((p) => !p.endsWith('-rough'))) console.log(`${paper}-${p}: picture`, picture(`${paper}-${p}`, at(dir, `${p}.png`), null, { dark: true }));
}
console.log(`${Math.round(total / 1024)} KB in all`);
