// Takes the yard (the club map) out of the web game:   node tools/exportMap.mjs [folder of the web game]
// Writes assets/map/ and src/shared/mapLook.luau. Run it again when the yard changes.
//
// The web game lights every painted pixel with its own shader. Roblox has no shaders, so here the
// same sums are done once for every pixel and saved in the picture: shadows, lamp pools, dither
// bands and all. Flat marks (posters, paint on the ground) are painted into what they lie on.
//   <picture>.png         the finished look, light included
//   plain/<picture>.png   the same places with only the paint, and -glow.png: what shines by itself
import fs from 'node:fs';
import path from 'node:path';
import { registerHooks } from 'node:module';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { Glb, png } from './glb.mjs';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.argv[2] ?? path.join(root, "../Let's Wrestle")), out = path.join(root, 'assets/map');
const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href);
const PX = 32, GUTTER = 2, MOST = { triangles: 20000, points: 60000, side: 1024 }; // pixels a metre; empty edge round each patch

// ---- Opening the web game without a browser
registerHooks({ load(url, context, next) { // club.js keeps some of its drawing to itself
  const r = next(url, context); if (url.endsWith('/world/club/club.js')) r.source = `${r.source}\nexport { ground, overhead, beyond, crowdRows, LAMP };`;
  return r;
} });
globalThis.location = { search: '?map=club' };
globalThis.Path2D = class { constructor(d) { this.d = d; } };
globalThis.document = { createElement: () => { // just enough canvas to draw the logo
  const c = { getContext: () => { let scale = 1, data; return {
    scale: (s) => { scale = s; },
    fill: ({ d }) => {
      const shapes = []; let x = 0, y = 0, shape;
      for (const [, k, rest] of d.matchAll(/([MLHVZlhv])([^A-Za-z]*)/g)) {
        const n = (rest.match(/-?\d*\.?\d+/g) ?? []).map(Number);
        if (k === 'Z') continue; if (k === 'M') shapes.push(shape = []);
        for (let i = 0; i < n.length; i += 'MLl'.includes(k) ? 2 : 1) { if (k === 'H') x = n[i]; else if (k === 'V') y = n[i]; else if (k === 'h') x += n[i]; else if (k === 'v') y += n[i]; else if (k === 'l') { x += n[i]; y += n[i + 1]; } else { x = n[i]; y = n[i + 1]; } shape.push([x, y]); }
      }
      const inside = (px, py) => { let odd = false; for (const s of shapes) for (let i = 0, j = s.length - 1; i < s.length; j = i++) { const [ax, ay] = s[i], [bx, by] = s[j]; if (ay > py !== by > py && px < ((bx - ax) * (py - ay)) / (by - ay) + ax) odd = !odd; } return odd; };
      data = new Uint8Array(c.width * c.height * 4);
      for (let j = 0; j < c.height; j++) for (let i = 0; i < c.width; i++) { let hit = 0; for (let k = 0; k < 64; k++) hit += inside((i + ((k & 7) + 0.5) / 8) / scale, (j + ((k >> 3) + 0.5) / 8) / scale); data[(j * c.width + i) * 4 + 3] = hit * 3.98; }
    },
    getImageData: () => ({ data }),
  }; } };
  return c;
} };
const { Color } = await import(pathToFileURL(path.join(game, 'node_modules/three/build/three.module.js')).href);
const { ARENA } = await load('sim/world/arena.js'), { KINDS, ground, overhead, beyond, crowdRows, LAMP } = await load('view/world/club/club.js');
const { Mesher } = await load('view/world/club/mesher.js'), { LAMPS, lampLight } = await load('view/world/club/lamps.js'), { LAYER, paintSurfaces } = await load('view/world/club/surfaces.js');
const { buildSky } = await load('view/world/club/sky.js'), { buildCrowd } = await load('view/world/club/crowd.js');
const SHEETS = paintSurfaces().image.data, lampsAt = lampLight(ARENA.boxes);

// ---- Colour, as the web game's screen does it
const toLight = Float64Array.from({ length: 256 }, (_, i) => { const c = i / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; });
const toScreen = (c) => 255 * (c <= 0.0031308 ? c * 12.92 : 1.055 * Math.min(1, c) ** (1 / 2.4) - 0.055), linear = (hex) => new Color(hex).toArray();
const fit = (v) => (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.4329510) + 0.238081);
/** Light to screen, 0 to 255: three.js's film look (ACES) at the game's exposure. */
function film(r, g, b, to) {
  const k = 1.05 / 0.6; r *= k; g *= k; b *= k;
  const x = fit(0.59719 * r + 0.35458 * g + 0.04823 * b), y = fit(0.076 * r + 0.90834 * g + 0.01566 * b), z = fit(0.0284 * r + 0.13383 * g + 0.83777 * b), s = (v) => toScreen(Math.max(0, Math.min(1, v)));
  to[0] = s(1.60475 * x - 0.53108 * y - 0.07367 * z); to[1] = s(-0.10208 * x + 1.10813 * y - 0.00605 * z); to[2] = s(-0.00327 * x - 0.07276 * y + 1.07602 * z);
}

// ---- Light, the same sums as material.js
const SKY = { colour: 0x8592cc, ground: 0x6a5148, strength: 3 }, BIG = { colour: 0xffc894, strength: 165, angle: 0.98, soft: 0.25 }, COLD = { colour: 0x7fcfd6, strength: 2.6, from: [-10, 7, 0] }, FIRE = [1, 0.42, 0.12], FOG = { colour: 0x33283a, density: 0.0135 };
const source = fs.readFileSync(path.join(game, 'src/view/world/club/club.js'), 'utf8'); // these numbers sit inside a function there, so check that they are still the same
for (const s of ['0x33283a, 0.0135', '0x8592cc, 0x6a5148, 3.0', '0xffc894, 165, 0, 0.98, 0.25, 1.0', '0x7fcfd6, 2.6']) if (!source.includes(s)) throw new Error(`The light in club.js changed (${s}): change it here too`);
const over = linear(SKY.colour).map((v) => v * SKY.strength), under = linear(SKY.ground).map((v) => v * SKY.strength), big = linear(BIG.colour).map((v) => v * BIG.strength), aim = LAMP.clone().normalize();
const coneOut = Math.cos(BIG.angle), coneIn = Math.cos(BIG.angle * (1 - BIG.soft)), casts = ARENA.boxes.filter((b) => !['mat', 'warehouse', 'retaining', 'fence', 'sheets', 'deck', 'canopy'].includes(b.kind)).map((b) => [b.min.x, b.min.y, b.min.z, b.max.x, b.max.y, b.max.z]);
function shadowed(x, y, z, dx, dy, dz) {
  for (const b of casts) {
    let near = -1e9, far = 1e9;
    for (let k = 0; k < 3; k++) { const o = k ? (k === 1 ? y : z) : x, d = (k ? (k === 1 ? dy : dz) : dx) || 1e-9, p = (b[k] - o) / d, q = (b[k + 3] - o) / d; near = Math.max(near, Math.min(p, q)); far = Math.min(far, Math.max(p, q)); }
    if (near < far && near > 1e-3 && near < 1) return true; // from inside a box you see out, as in the web game
  }
  return false;
}
/** Sky and big lamp at a spot, before the small lamps. */
function bigLight(x, y, z, n, to) {
  const up = 0.5 * n[1] + 0.5; for (let k = 0; k < 3; k++) to[k] = under[k] + (over[k] - under[k]) * up;
  x += n[0] * 0.03; y += n[1] * 0.03; z += n[2] * 0.03;
  const dx = LAMP.x - x, dy = LAMP.y - y, dz = LAMP.z - z, far = Math.hypot(dx, dy, dz), face = (dx * n[0] + dy * n[1] + dz * n[2]) / far; if (face <= 0) return;
  const t = Math.max(0, Math.min(1, ((dx * aim.x + dy * aim.y + dz * aim.z) / far - coneOut) / (coneIn - coneOut))), cone = t * t * (3 - 2 * t) * face;
  if (cone > 0 && !shadowed(x, y, z, dx, dy, dz)) for (let k = 0; k < 3; k++) to[k] += (big[k] * cone) / far;
}
const mod = (n, m) => ((n % m) + m) % m;
function pattern(x, y) { const a = mod(x, 2), b = mod(y, 2), c = mod(Math.floor(x / 2), 2), d = mod(Math.floor(y / 2), 2); return (4 * (2 * a + 3 * b - 4 * a * b) + 2 * c + 3 * d - 4 * c * d + 0.5) / 16; }

// ---- Writing down what the web game draws
class Recorder extends Mesher {
  constructor() { super(); this.quads = []; }
  quad(o, u, v, { layer, at = [0, 0], tint = 0xffffff, shade = 1, glow = 0, frames = 0, cell = 1, mirror = false, size } = {}) {
    const lu = Math.hypot(...u), lv = Math.hypot(...v), n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]], len = Math.hypot(...n), [su, sv] = size ?? [lu, lv];
    const q = { o, u, v, lu, lv, n: n.map((k) => k / len), layer: LAYER[layer], start: [mod(at[0], 4), mod(at[1], 4)], su, sv, mirror, frames, glow: Math.trunc(glow * 255) / 255, flat: layer === 'drum' && !!size, nu: Math.max(1, Math.ceil(lu / cell - 0.01)), nv: Math.max(1, Math.ceil(lv / cell - 0.01)) };
    q.tint = linear(tint).map((c) => Math.trunc(Math.min(255, c * shade * 255)) / 255);
    this.quads.push(q); return q;
  }
  tube(x, y, z, r, h, sides, look, more = {}) {
    super.tube(x, y, z, r, h, sides, look, { ...more, top: null }); if (!more.top) return;
    const R = more.rTop ?? r, q = this.quad([x - R, y + h, z + R], [2 * R, 0, 0], [0, 0, -2 * R], { ...more.top, cell: 9 }); // the lid: a round cut-out of a square
    q.round = Array.from({ length: sides }, (_, i) => [0.5 + Math.cos((i / sides) * Math.PI * 2) / 2, 0.5 + Math.sin((i / sides) * Math.PI * 2) / 2]);
  }
}
/** The small lamps are worked out at the corners of a grid and blended between them. */
function small(q) {
  q.grid ??= Array.from({ length: (q.nu + 1) * (q.nv + 1) }, (_, i) => {
    const a = (i % (q.nu + 1)) / q.nu, b = Math.floor(i / (q.nu + 1)) / q.nv, l = lampsAt(...[0, 1, 2].map((k) => q.o[k] + q.u[k] * a + q.v[k] * b), ...q.n);
    return l.map((v, k) => (k === 4 ? Math.trunc(v * 255) : Math.trunc(Math.min(255, Math.sqrt(Math.max(0, v) / 2) * 255))) / 255);
  });
  return q.grid;
}

const light = [0, 0, 0], done = [0, 0, 0];
/** One pixel: a, b run 0 to 1 over the piece. Fills `to` with finished colour (3), paint (3), glow, see-through. */
function shade(q, a, b, clear, to, frame = 0) {
  const mx = q.start[0] + (q.mirror ? 1 - a : a) * q.su + frame * 0.5, my = q.start[1] + b * q.sv, cx = Math.floor(mx * PX), cy = Math.floor(my * PX);
  const s = (q.layer * 128 * 128 + mod(cy, 128) * 128 + mod(cx, 128)) * 4, alpha = SHEETS[s + 3] / 255, grid = small(q);
  const gx = Math.min(q.nu - 1, Math.floor(a * q.nu)), gy = Math.min(q.nv - 1, Math.floor(b * q.nv)), fx = a * q.nu - gx, fy = b * q.nv - gy, g = gy * (q.nu + 1) + gx, p = grid[g], r = grid[g + 1], t = grid[g + q.nu + 1], w = grid[g + q.nu + 2];
  const mix = (k) => (p[k] * (1 - fx) + r[k] * fx) * (1 - fy) + (t[k] * (1 - fx) + w[k] * fx) * fy;
  bigLight(q.o[0] + q.u[0] * a + q.v[0] * b, q.o[1] + q.u[1] * a + q.v[1] * b, q.o[2] + q.u[2] * a + q.v[2] * b, q.n, light);
  const fire = mix(3) ** 2 * 2, open = mix(4); for (let k = 0; k < 3; k++) light[k] = (light[k] / Math.PI + mix(k) ** 2 * 2 + fire * FIRE[k]) * open;
  const level = Math.max(...light, 1e-4), stepped = Math.floor(Math.sqrt(level) * 9 + (pattern(cx, cy) - 0.5) * 0.75 + 0.5) / 9, bands = (stepped * stepped) / level;
  const shine = q.glow * (clear ? 1 : 1 - alpha), wet = clear || q.glow >= 0.01 ? 0 : 1 - alpha, still = wet > 0.05 ? [0.035, 0.032, 0.06] : [0, 0, 0]; // puddles: only the sky in them stands still
  const c = [0, 1, 2].map((k) => toLight[SHEETS[s + k]] * q.tint[k]);
  film(...c.map((v, k) => v * (light[k] * bands * (1 - shine) + shine * (clear ? 1.1 : 1.5)) + wet * still[k]), done);
  for (let k = 0; k < 3; k++) { to[k] = done[k]; to[k + 3] = toScreen(c[k]); }
  to[6] = shine * 255; to[7] = clear ? (alpha < 0.04 ? 0 : alpha) : 1; to[8] = wet;
}

const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], minus = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
/** Where a point in the world falls on a piece, 0 to 1 both ways. */
const onto = (q, p) => { const d = minus(p, q.o); return [dot(d, q.u) / (q.lu * q.lu), dot(d, q.v) / (q.lv * q.lv)]; };
const point = (q, a, b) => [0, 1, 2].map((k) => q.o[k] + q.u[k] * a + q.v[k] * b);
/** Is mark m painted on solid q? It lies flat, at most 3.5 cm in front. */
const liesOn = (m, q) => { if (dot(m.n, q.n) < 0.999) return false; const gap = dot(minus(m.o, q.o), q.n); return gap > 0 && gap < 0.035; };

/** Paints part of a piece. `scale` under 1 makes fewer, bigger pixels for far away. Row 0 is the top. */
function paint(q, { a0 = 0, a1 = 1, b0 = 0, b1 = 1, scale = 1, clear = false, frame = 0 } = {}) {
  const marks = q.marks ?? [], lu = (a1 - a0) * (q.flat && !marks.length ? Math.min(q.su, q.lu) : marks.length ? q.lu : q.su), lv = (b1 - b0) * (q.flat && !marks.length ? Math.min(q.sv, q.lv) : marks.length ? q.lv : q.sv);
  const W = Math.max(1, Math.round(lu * PX)), H = Math.max(1, Math.round(lv * PX)), k = Math.min(Math.round(1 / scale), W, H), w = Math.ceil(W / k), h = Math.ceil(H / k), sum = new Float64Array(w * h * 9), px = new Float64Array(9), over = new Float64Array(9);
  for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) {
    const a = a0 + ((i + 0.5) / W) * (a1 - a0), b = b1 - ((j + 0.5) / H) * (b1 - b0); shade(q, a, b, clear, px, frame);
    if (marks.length) { const p = point(q, a, b); for (const m of marks) { const [x, y] = onto(m, p); if (x < 0 || y < 0 || x >= 1 || y >= 1) continue; shade(m, x, y, true, over); for (let c = 0; c < 7; c++) px[c] += (over[c] - px[c]) * over[7]; } }
    const at = (Math.floor(j / k) * w + Math.floor(i / k)) * 9; for (let c = 0; c < 9; c++) sum[at + c] += px[c];
  }
  const n = (x, y) => Math.min(k, W - x * k) * Math.min(k, H - y * k), patch = { w, h, lit: Buffer.alloc(w * h * 4), plain: Buffer.alloc(w * h * 4), glow: Buffer.alloc(w * h * 4), wet: Buffer.alloc(w * h * 4, 255) };
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const o = y * w + x, d = n(x, y); for (let c = 0; c < 3; c++) { patch.lit[o * 4 + c] = Math.round(sum[o * 9 + c] / d); patch.plain[o * 4 + c] = Math.round(sum[o * 9 + 3 + c] / d); patch.glow[o * 4 + c] = Math.round(sum[o * 9 + 6] / d); patch.wet[o * 4 + c] = Math.round(235 - (sum[o * 9 + 8] / d) * 190); } patch.lit[o * 4 + 3] = patch.plain[o * 4 + 3] = Math.round((sum[o * 9 + 7] / d) * 255); patch.glow[o * 4 + 3] = 255; }
  return patch;
}

// ---- Pictures
class Picture {
  constructor(name, { clear = false } = {}) { this.name = name; this.clear = clear; this.patches = new Map(); }
  /** The same patch twice is kept once. */
  add(patch) { const key = `${patch.w} ${patch.lit.toString('latin1')} ${patch.glow.toString('latin1')}`; if (!this.patches.has(key)) this.patches.set(key, patch); return this.patches.get(key); }
  pack() {
    const list = [...this.patches.values()].sort((a, b) => b.h - a.h || b.w - a.w), G = GUTTER * 2;
    sizes: for (const [W, H] of [[128, 64], [128, 128], [256, 128], [256, 256], [512, 256], [512, 512], [1024, 512], [1024, 1024]]) {
      const top = new Int32Array(W); // how high each column is filled
      for (const p of list) {
        let best = null; const w = p.w + G, h = p.h + G;
        for (let x = 0; x + w <= W; x++) { let y = 0; for (let i = x; i < x + w; i++) if (top[i] > y) y = top[i]; if (y + h <= H && (!best || y < best.y)) best = { x, y }; }
        if (!best) continue sizes;
        p.x = best.x + GUTTER; p.y = best.y + GUTTER; top.fill(best.y + h, best.x, best.x + w);
      }
      this.w = W; this.h = H; return this;
    }
    throw new Error(`${this.name}: does not fit in one ${MOST.side} by ${MOST.side} picture`);
  }
  draw(kind) {
    const to = Buffer.alloc(this.w * this.h * 4); if (!this.clear) for (let i = 3; i < to.length; i += 4) to[i] = 255;
    for (const p of this.patches.values()) for (let y = -GUTTER; y < p.h + GUTTER; y++) for (let x = -GUTTER; x < p.w + GUTTER; x++) { // the edge is repeated outwards, so nothing bleeds in
      const from = (Math.max(0, Math.min(p.h - 1, y)) * p.w + Math.max(0, Math.min(p.w - 1, x))) * 4; p[kind].copy(to, ((p.y + y) * this.w + p.x + x) * 4, from, from + 4);
    }
    return to;
  }
  save() {
    fs.writeFileSync(path.join(out, `${this.name}.png`), png(this.draw('lit'), this.w, this.h)); fs.writeFileSync(path.join(out, `plain/${this.name}.png`), png(this.draw('plain'), this.w, this.h));
    const glow = this.draw('glow'); if (glow.some((v, i) => i % 4 !== 3 && v)) fs.writeFileSync(path.join(out, `plain/${this.name}-glow.png`), png(glow, this.w, this.h));
    if (this.rough) fs.writeFileSync(path.join(out, `${this.name}-rough.png`), png(this.draw('wet'), this.w, this.h));
  }
}
const pictures = Object.fromEntries([['ground'], ['mud'], ['walls'], ['props'], ['far'], ['marks', { clear: true }]].map(([name, o]) => [name, new Picture(name, o)])); pictures.mud.rough = true;

// ---- Pieces
const pieces = [];
const piece = (name, picture, more = {}) => { const p = { name, picture, clear: !!pictures[picture]?.clear, pos: [], nor: [], uv: [], col: [], index: [], later: [], ...more }; pieces.push(p); return p; };
function corner(p, at, n, uv, colour = [1, 1, 1]) { p.pos.push(...at); p.nor.push(...n); p.uv.push(...uv); p.col.push(...colour); return p.pos.length / 3 - 1; }
/** Puts part of a flat piece into a mesh. Texture places are known only after packing, so they are filled in then. */
function put(p, q, patch, { a0 = 0, a1 = 1, b0 = 0, b1 = 1 } = {}, back = false) {
  const ring = q.round ?? [[0, 0], [1, 0], [1, 1], [0, 1]];
  for (const side of back ? [1, -1] : [1]) {
    const first = p.pos.length / 3; ring.forEach(([i, j]) => { const k = corner(p, point(q, a0 + (a1 - a0) * i, b0 + (b1 - b0) * j), q.n.map((v) => v * side), [0, 0]); p.later.push([k, patch, i, j]); });
    for (let i = 1; i < ring.length - 1; i++) p.index.push(first, first + (side > 0 ? i : i + 1), first + (side > 0 ? i + 1 : i));
  }
}
/** Long pieces are cut, so their patches fit in a picture and equal ones are found. */
function* cuts(q, most) { const nu = q.flat ? 1 : Math.max(1, Math.ceil(q.lu / most - 0.001)), nv = q.flat ? 1 : Math.max(1, Math.ceil(q.lv / most - 0.001)), su = most / q.lu, sv = most / q.lv; for (let j = 0; j < nv; j++) for (let i = 0; i < nu; i++) yield { a0: nu > 1 ? i * su : 0, a1: i < nu - 1 ? (i + 1) * su : 1, b0: nv > 1 ? j * sv : 0, b1: j < nv - 1 ? (j + 1) * sv : 1 }; }

// Which box belongs to which piece and picture.
const HOME = { mat: ['mat', 'props'], table: ['table', 'props'], dock: ['dock', 'props'], step: ['dock', 'props'], pallets: ['dock', 'props'], jersey: ['barriers', 'props'], crate: ['crates', 'props'], drum: ['drums', 'props'], pillar: ['pillars', 'props'], van: ['van', 'props'], bonnet: ['van', 'props'], container: ['container', 'props'], generator: ['container', 'props'],
  warehouse: ['warehouse', 'walls'], canopy: ['warehouse', 'walls'], retaining: ['streetWall', 'walls'], fence: ['fence', 'walls'], sheets: ['sheets', 'walls'], deck: ['flyover', 'far'] };
const groups = new Map(), group = (name, picture) => { if (!groups.has(name)) groups.set(name, { picture, solid: [], flat: [] }); return groups.get(name); };
const record = (name, picture, run) => { const m = new Recorder(), d = new Recorder(), g = group(name, picture); run(m, d); g.solid.push(...m.quads); g.flat.push(...d.quads); };
ARENA.boxes.forEach((b, i) => record(...HOME[b.kind], (m, d) => KINDS[b.kind](m, d, b, i)));
record('rig', 'far', (m) => overhead(m)); record('city', 'far', (m, d) => beyond(m, d)); record('ground', 'ground', (m, d) => ground(m, d));

// Marks that lie flat on something are painted into it; the rest (wire, signs, flames) stay cards.
const solids = [...groups.values()].flatMap((g) => g.solid), cards = [];
for (const [name, g] of groups) for (const m of g.flat) {
  const under = solids.filter((q) => liesOn(m, q)); let on = 0;
  if (!m.frames) for (let j = 0; j < 16; j++) for (let i = 0; i < 16; i++) { const p = point(m, (i + 0.5) / 16, (j + 0.5) / 16); on += under.some((q) => { const [x, y] = onto(q, p); return x >= -1e-6 && y >= -1e-6 && x <= 1 + 1e-6 && y <= 1 + 1e-6; }); }
  if (on > 250) for (const q of under) (q.marks ??= []).push(m); else cards.push({ name, q: m });
}
for (const q of solids) if (q.marks) q.marks = q.marks.filter((m) => { const c = [[0, 0], [1, 0], [1, 1], [0, 1]].map(([a, b]) => onto(q, point(m, a, b))); return [0, 1].every((k) => Math.max(...c.map((v) => v[k])) > 0 && Math.min(...c.map((v) => v[k])) < 1); });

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
for (const [name, patch] of [['ground', yard], ['mud', mudPatch]]) { Object.assign(pictures[name], { w: patch.w, h: patch.h, pack() { return this; } }); pictures[name].patches.set('all', Object.assign(patch, { x: 0, y: 0 })); pictures[name].draw = (k) => patch[k]; }
const floor = (p, x, z, w, d, uv) => { const k = [[x, z + d], [x + w, z + d], [x + w, z], [x, z]].map(([X, Z]) => corner(p, [X, 0, Z], [0, 1, 0], uv(X, Z))); p.index.push(k[0], k[1], k[2], k[0], k[2], k[3]); };
const inYard = (x, z) => [(x + 16) / 32, (z + 16) / 32], yardPiece = piece('ground', 'ground'), R = MUD.x + MUD.w, B = MUD.z + MUD.d;
for (const [x, z, w, d] of [[-15, -15, 30, MUD.z + 15], [-15, MUD.z, MUD.x + 15, MUD.d], [R, MUD.z, 15 - R, MUD.d], [-15, B, 30, 15 - B]]) floor(yardPiece, x, z, w, d, inYard);
floor(piece('mud', 'mud'), MUD.x, MUD.z, MUD.w, MUD.d, (x, z) => [(x - MUD.x) / MUD.w, (z - MUD.z) / MUD.d]);
groups.delete('ground'); groups.get('city').solid.push(...outside);

/** How sharp: full inside the yard, less for what is only seen from far. */
function sharpness(name, q, cut) {
  const c = point(q, (cut.a0 + cut.a1) / 2, (cut.b0 + cut.b1) / 2), away = Math.max(Math.abs(c[0]) - 16, Math.abs(c[2]) - 16, 0);
  if (name === 'city') return q.n[1] > 0.9 && !q.flat ? (c[2] > 0 || away > 10 ? 0.125 : 0.5) : 0.5;
  return away > 3 ? 0.25 : name === 'flyover' && q.n[1] < -0.9 ? 0.5 : name === 'streetWall' && c[0] > 16.5 ? 0.25 : 1;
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
fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(path.join(out, 'plain'), { recursive: true });
for (const p of Object.values(pictures)) { p.pack(); p.save(); }
for (const p of pieces) { const pic = pictures[p.picture]; for (const [k, patch, i, j] of p.later) { p.uv[k * 2] = (patch.x + i * patch.w) / pic.w; p.uv[k * 2 + 1] = (patch.y + (1 - j) * patch.h) / pic.h; } }

// ---- The crowd: flat cards. Two meshes, standing about and going wild; show one of them.
const flip = (d, w, h) => { const t = Buffer.alloc(w * h * 4); for (let y = 0; y < h; y++) Buffer.from(d.buffer, d.byteOffset + (h - 1 - y) * w * 4, w * 4).copy(t, y * w * 4); return t; };
const savePicture = (name, rgba, w, h) => { fs.writeFileSync(path.join(out, `${name}.png`), png(rgba, w, h)); pictures[name] = { name, w, h, clear: name === 'crowd' }; };
{
  const mesh = buildCrowd(crowdRows(), { time: { value: 0 }, cheer: { value: 0 } }), g = mesh.geometry.attributes, { data, width, height } = mesh.material.map.image, people = flip(data, width, height); savePicture('crowd', people, width, height);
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
  const { data, width: W, height: H } = buildSky().material.map.image, sky = flip(data, W, H), tone = [0, 0, 0];
  for (let i = 0; i < sky.length; i += 4) { film(toLight[sky[i]], toLight[sky[i + 1]], toLight[sky[i + 2]], tone); for (let k = 0; k < 3; k++) sky[i + k] = Math.round(tone[k]); }
  savePicture('sky', sky, W, H);
  // Picture to direction, as a three.js ball: u = 0 looks to -X and runs over +Z.
  const way = (u, v) => { const h = Math.cos(v * Math.PI / 2); return [-Math.cos(u * Math.PI * 2) * h, Math.sin(v * Math.PI / 2), Math.sin(u * Math.PI * 2) * h]; }, p = piece('sky', 'sky'), NU = 32, rows = [-0.08, 0.08, 0.2, 0.35, 0.55, 0.8, 1];
  for (const v of rows) for (let i = 0; i <= NU; i++) { const d = way(i / NU, v); corner(p, d.map((k) => k * BALL), d.map((k) => -k), [i / NU, 1 - Math.max(0.5 / H, Math.min(1 - 0.5 / H, v))]); }
  for (let j = 0; j < rows.length - 1; j++) for (let i = 0; i < NU; i++) { const a = j * (NU + 1) + i, b = a + NU + 1; p.index.push(a, b + 1, a + 1); if (j < rows.length - 2) p.index.push(a, b, b + 1); } // seen from inside; the top is one point
  sun = way(690 / W, 78 / H);
  const S = 512, faces = { Ft: [[0, 0, -1], [1, 0, 0], [0, 1, 0]], Bk: [[0, 0, 1], [-1, 0, 0], [0, 1, 0]], Rt: [[1, 0, 0], [0, 0, 1], [0, 1, 0]], Lf: [[-1, 0, 0], [0, 0, -1], [0, 1, 0]], Up: [[0, 1, 0], [1, 0, 0], [0, 0, 1]], Dn: [[0, -1, 0], [1, 0, 0], [0, 0, -1]] };
  fs.mkdirSync(path.join(out, 'sky'));
  for (const [name, [f, r, u]] of Object.entries(faces)) { // named by where they look: Ft is -Z, Rt is +X
    const t = Buffer.alloc(S * S * 4, 255);
    for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) { const a = ((x + 0.5) / S) * 2 - 1, b = 1 - ((y + 0.5) / S) * 2, d = [0, 1, 2].map((k) => f[k] + r[k] * a + u[k] * b), l = Math.hypot(...d), px = Math.floor(mod(Math.atan2(d[2], -d[0]) / (Math.PI * 2), 1) * W), py = Math.max(0, Math.min(H - 1, Math.floor((Math.asin(d[1] / l) / (Math.PI / 2)) * H))); sky.copy(t, (y * S + x) * 4, ((H - 1 - py) * W + px) * 4, ((H - 1 - py) * W + px) * 4 + 4); }
    fs.writeFileSync(path.join(out, `sky/${name}.png`), png(t, S, S));
  }
}

// ---- Files
const short = (v, n) => Number(v.toFixed(n)), all = new Glb(), seen = new Map(), list = []; let total = 0;
for (const p of pieces) {
  const points = p.pos.length / 3, triangles = p.index.length / 3, lo = [0, 1, 2].map((k) => p.pos.reduce((m, v, i) => (i % 3 === k ? Math.min(m, v) : m), 1e9)), hi = [0, 1, 2].map((k) => p.pos.reduce((m, v, i) => (i % 3 === k ? Math.max(m, v) : m), -1e9)), tinted = p.col.some((v) => v !== 1);
  if (triangles > MOST.triangles || points > MOST.points) throw new Error(`${p.name}: ${triangles} triangles, ${points} points, too many for one mesh`);
  const g = { index: { array: p.index }, attributes: { position: { array: p.pos, count: points }, normal: { array: p.nor }, uv: { array: p.uv }, ...(tinted && { color: { array: p.col.map((v) => toLight[Math.round(v * 255)]) } }) } }; // .glb wants tints as light, the .json has them as screen colours
  const paper = { name: p.picture, pbrMetallicRoughness: { metallicFactor: 0, roughnessFactor: 1 }, ...(p.clear && { alphaMode: 'MASK', alphaCutoff: 0.5 }) };
  const own = new Glb(); own.node({ name: p.name, mesh: own.mesh(p.name, g, own.material(paper)) }); fs.writeFileSync(path.join(out, `${p.name}.glb`), own.file());
  if (!seen.has(p.picture)) seen.set(p.picture, all.material({ ...paper, pbrMetallicRoughness: { ...paper.pbrMetallicRoughness, baseColorTexture: { index: all.picture(p.picture, fs.readFileSync(path.join(out, `${p.picture}.png`))) } } }));
  all.node({ name: p.name, mesh: all.mesh(p.name, g, seen.get(p.picture)) });
  const middle = lo.map((v, k) => short((v + hi[k]) / 2, 4)), size = lo.map((v, k) => short(hi[k] - v, 4));
  fs.writeFileSync(path.join(out, `${p.name}.json`), JSON.stringify({ name: p.name, picture: p.picture, clear: p.clear, middle, size, positions: p.pos.map((v) => short(v, 4)), normals: p.nor.map((v) => short(v, 4)), uvs: p.uv.map((v) => short(v, 6)), colours: p.col.map((v) => short(v, 3)), triangles: p.index }));
  list.push({ name: p.name, picture: p.picture, clear: p.clear, middle: { x: middle[0], y: middle[1], z: middle[2] }, size: { x: size[0], y: size[1], z: size[2] }, ...(p.frame && { frame: p.frame }) }); total += triangles;
  console.log(`${p.name}: ${triangles} triangles, ${points} points, picture ${p.picture}`);
}
fs.writeFileSync(path.join(out, 'map.glb'), all.file());
for (const p of Object.values(pictures)) console.log(`${p.name}.png ${p.w}x${p.h}, ${Math.round(fs.statSync(path.join(out, `${p.name}.png`)).size / 1024)} KB`);
console.log(`${pieces.length} pieces, ${total} triangles together`);

// ---- mapLook.luau
const xyz = ([x, y, z]) => ({ x, y, z }), rgb = (c) => ({ r: short(c[0], 3), g: short(c[1], 3), b: short(c[2], 3) }), hex = (h) => rgb([h >> 16, (h >> 8) & 255, h & 255].map((v) => v / 255)), bright = (c) => rgb(c.map((v) => toScreen(v) / 255));
const look = {
  lamp: { at: xyz(LAMP.toArray()), to: { x: 0, y: 0, z: 0 }, colour: hex(BIG.colour), strength: BIG.strength, reach: 28, angle: short((BIG.angle * 360) / Math.PI, 1), soft: BIG.soft, shadows: true },
  lamps: LAMPS.map((l) => ({ at: xyz(l.at), colour: bright(l.fire ? FIRE : l.colour), strength: l.power, reach: l.reach, angle: 360, fire: !!l.fire })),
  flicker: { from: 0.85, to: 1.15, perSecond: 12 },
  fill: { above: hex(SKY.colour), below: hex(SKY.ground), strength: SKY.strength },
  cold: { at: xyz(COLD.from), to: { x: 0, y: 0, z: 0 }, colour: hex(COLD.colour), strength: COLD.strength },
  fog: { colour: hex(FOG.colour), density: FOG.density, from: 14, to: 108 },
  sky: { radius: BALL, moon: xyz(sun.map((v) => short(v, 3))), colours: [0, 32, 64, 96, 128, 192, 255].map((y) => { const t = pictures.sky, d = skyRow(y); return { height: short((y / t.h) * 90, 1), colour: d }; }) },
  shafts: [-1.75, 1.75].flatMap((x) => [-1.75, 1.75].map((z) => ({ from: { x, y: 6.66, z }, to: { x, y: 0.9, z }, widthFrom: 0.64, widthTo: 3.8 }))),
  shaft: { colour: bright([1, 0.72, 0.4]), strength: 0.055 },
  fire: { frames: 4, perSecond: 11 },
  cheer: { rest: 0.12, fade: 0.7, down: 1, matchOver: 1, knockdown: 0.9, roundOver: 0.8, slam: 0.8, shieldBreak: 0.7, grab: 0.4 },
  gunLight: 0.72,
  pieces: list,
};
function skyRow(up) { const { data, width } = buildSky().material.map.image, c = [0, 0, 0], tone = [0, 0, 0]; for (let x = 0; x < width; x++) { const o = (up * width + x) * 4; film(toLight[data[o]], toLight[data[o + 1]], toLight[data[o + 2]], tone); for (let k = 0; k < 3; k++) c[k] += tone[k] / width / 255; } return rgb(c); }
fs.writeFileSync(path.join(root, 'src/shared/mapLook.luau'), `-- Made by tools/exportMap.mjs from the web game, don't edit by hand.
-- How the yard looks. Places and reach in metres, colours 0 to 1 as on a screen, angle in degrees from edge to edge.
-- The pictures in assets/map/ already hold all this light: the lamps are for fighters, guns and the plain pictures.
--   lamp    the floodlights over the mat as one lamp, the only one with shadows
--   lamps   the small ones. fire: flickers between flicker.from and flicker.to
--   fill    light from everywhere, from above and below
--   cold    the cold edge on the fighters, from the dock; the yard itself ignores it
--   fog     density is the web game's (squared fog); from and to are the nearest straight fog
--   sky     colours by height above the horizon in degrees, for when the picture isn't there; moon is a direction
--   shafts  haze under the floodlights, for Beams that face the camera
--   pieces  the meshes in assets/map/. middle and size are where the mesh goes. clear: has see-through pixels.
--           Show one of fire1 to fire4 at a time, and crowd or crowdCheer. Cheer numbers are the web game's.
return ${luau(look)}
`);
