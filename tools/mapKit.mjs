// What exportMap.mjs needs for every map: opens the web game without a browser, lights its painted
// pixels with the same sums its shader does, and writes meshes and pictures.
import fs from 'node:fs';
import path from 'node:path';
import { registerHooks } from 'node:module';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { Glb, png } from './glb.mjs';
export { png };
import { luau } from './luau.mjs';

export const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.env.WEB_GAME ?? path.join(root, "../Let's Wrestle"));
export const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href);
export const PX = 32; // pixels a metre
const GUTTER = 2, MOST = { triangles: 20000, points: 60000, side: 1024 }; // empty edge round each patch

// ---- Opening the web game without a browser
const INSIDE = { // what these files keep to themselves
  '/world/club/club.js': 'ground, overhead, beyond, crowdRows, LAMP', '/world/club/letters.js': 'GLYPHS',
  '/world/lift/lift.js': 'DRAW, WALLS, LIGHTS, GLASS, LAMPS, LOOK, BIG, H, W, TOP, floorAndCeiling, shaft, spot, passing, counter',
  '/world/street/street.js': 'DRAW, SHOPS, LAMPS, LOOK, BIG, ground, overhead',
};
registerHooks({ load(url, context, next) { const r = next(url, context), k = Object.keys(INSIDE).find((f) => url.endsWith(f)); if (k) r.source = `${r.source}\nexport { ${INSIDE[k]} };`; return r; } });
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
const { Mesher } = await load('view/world/club/mesher.js'), { LAYER, paintSurfaces } = await load('view/world/club/surfaces.js');
const SHEETS = paintSurfaces().image.data;
/** These numbers sit inside functions in the web game, so check that they are still the same. */
export function unchanged(file, list) { const source = fs.readFileSync(path.join(game, 'src', file), 'utf8'); for (const s of list) if (!source.includes(s)) throw new Error(`${file} changed (${s}): change it here too`); }

// ---- Colour, as the web game's screen does it
export const toLight = Float64Array.from({ length: 256 }, (_, i) => { const c = i / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; });
export const toScreen = (c) => 255 * (c <= 0.0031308 ? c * 12.92 : 1.055 * Math.min(1, c) ** (1 / 2.4) - 0.055);
export const linear = (hex) => new Color(hex).toArray();
const fit = (v) => (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.4329510) + 0.238081);
/** Light to screen, 0 to 255: three.js's film look (ACES) at the game's exposure. */
export function film(r, g, b, to) {
  const k = 1.05 / 0.6; r *= k; g *= k; b *= k;
  const x = fit(0.59719 * r + 0.35458 * g + 0.04823 * b), y = fit(0.076 * r + 0.90834 * g + 0.01566 * b), z = fit(0.0284 * r + 0.13383 * g + 0.83777 * b), s = (v) => toScreen(Math.max(0, Math.min(1, v)));
  to[0] = s(1.60475 * x - 0.53108 * y - 0.07367 * z); to[1] = s(-0.10208 * x + 1.10813 * y - 0.00605 * z); to[2] = s(-0.00327 * x - 0.07276 * y + 1.07602 * z);
}


export const mod = (n, m) => ((n % m) + m) % m;
function pattern(x, y) { const a = mod(x, 2), b = mod(y, 2), c = mod(Math.floor(x / 2), 2), d = mod(Math.floor(y / 2), 2); return (4 * (2 * a + 3 * b - 4 * a * b) + 2 * c + 3 * d - 4 * c * d + 0.5) / 16; }


// ---- Writing down what the web game draws
export class Recorder extends Mesher {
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
  /** Pieces that are no rectangles (cars) go straight into the lists: every four corners are one. */
  loose() {
    const list = []; for (let i = 0; i < this.pos.length / 3; i += 4) {
      const at = (a, n, k) => a.slice((i + k) * n, (i + k) * n + n), four = [0, 1, 2, 3], p = four.map((k) => at(this.pos, 3, k)), uv = four.map((k) => at(this.uv, 2, k)), long = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]), lu = Math.max(1 / 32, long(uv[0], uv[1]), long(uv[3], uv[2])), lv = Math.max(1 / 32, long(uv[0], uv[3]), long(uv[1], uv[2]));
      list.push({ loose: true, p, uv, n: at(this.nor, 3, 0), layer: this.kind[i * 4], tint: at(this.tint, 4, 0).slice(0, 3).map((c) => Math.trunc(Math.min(255, c)) / 255), glow: 0, nu: 1, nv: 1, frames: 0, mirror: false, start: [0, 0], flat: true, lu, lv, su: lu, sv: lv });
    }
    this.pos = []; this.nor = []; this.uv = []; this.kind = []; this.tint = []; this.index = []; return list;
  }
}

export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], minus = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
/** Where a point in the world falls on a piece, 0 to 1 both ways. */
const onto = (q, p) => { const d = minus(p, q.o); return [dot(d, q.u) / (q.lu * q.lu), dot(d, q.v) / (q.lv * q.lv)]; };
const point = (q, a, b) => [0, 1, 2].map((k) => q.o[k] + q.u[k] * a + q.v[k] * b);
/** Is mark m painted on solid q? It lies flat, at most 3.5 cm in front. */
const liesOn = (m, q) => { if (dot(m.n, q.n) < 0.999) return false; const gap = dot(minus(m.o, q.o), q.n); return gap > 0 && gap < 0.035; };


/** One map being exported.
 *  sky: { colour, ground, strength }, big: { at, colour, strength, angle, soft }, casts: boxes that throw its shadow,
 *  lampsAt: the small lamps. look: the web game's LOOK for its shader (colour of fire, what lies in wet ground).
 *  eyes: where somebody may stand; what shines in wet ground and bare steel is the mean of what they see, times gleam.
 *  haze: { colour, density }, painted in for what is further away than `from` metres. mood: lamps that can go out. */
export function mapKit({ folder, sky, big: BIG, casts: boxes, lampsAt, look = {}, eyes = [], gleam = 1, haze }) {
  const out = path.join(root, folder), FIRE = look.fire ?? [1, 0.42, 0.12], WET = look.sky ?? [0.035, 0.032, 0.06], mood = { power: 1, bad: 1 };
  const over = linear(sky.colour).map((v) => v * sky.strength), under = linear(sky.ground).map((v) => v * sky.strength), big = linear(BIG.colour).map((v) => v * BIG.strength), LAMP = BIG.at, aim = LAMP.map((v) => v / Math.hypot(...LAMP));
  const coneOut = Math.cos(BIG.angle), coneIn = Math.cos(BIG.angle * (1 - BIG.soft)), casts = boxes.map((b) => [b.min.x, b.min.y, b.min.z, b.max.x, b.max.y, b.max.z]);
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
    const dx = LAMP[0] - x, dy = LAMP[1] - y, dz = LAMP[2] - z, far = Math.hypot(dx, dy, dz), face = (dx * n[0] + dy * n[1] + dz * n[2]) / far; if (face <= 0) return;
    const t = Math.max(0, Math.min(1, ((dx * aim[0] + dy * aim[1] + dz * aim[2]) / far - coneOut) / (coneIn - coneOut))), cone = t * t * (3 - 2 * t) * face;
    if (cone > 0 && !shadowed(x, y, z, dx, dy, dz)) for (let k = 0; k < 3; k++) to[k] += (big[k] * cone) / far;
  }
  /** The place in the world, and the place on the sheet in pixels. Loose pieces are two triangles, like on the screen. */
  const mixed = (list, a, b, k) => (a >= b ? list[0][k] + (list[1][k] - list[0][k]) * a + (list[2][k] - list[1][k]) * b : list[0][k] + (list[3][k] - list[0][k]) * b + (list[2][k] - list[3][k]) * a);
  const point = (q, a, b) => [0, 1, 2].map((k) => (q.loose ? mixed(q.p, a, b, k) : q.o[k] + q.u[k] * a + q.v[k] * b));
  /** The small lamps are worked out at the corners of a grid and blended between them. */
  function small(q) {
    q.grid ??= Array.from({ length: (q.nu + 1) * (q.nv + 1) }, (_, i) => {
      const a = (i % (q.nu + 1)) / q.nu, b = Math.floor(i / (q.nu + 1)) / q.nv, l = (q.lampsAt ?? lampsAt)(...point(q, a, b), ...q.n);
      return l.map((v, k) => (k === 4 ? Math.trunc(v * 255) : Math.trunc(Math.min(255, Math.sqrt(Math.max(0, v) / 2) * 255))) / 255);
    });
    return q.grid;
  }
  /** What wet ground and bare steel throw back to somebody standing about. */
  function glint(x, y, z, n, cx, cy, to) {
    to[0] = to[1] = to[2] = 0; let seen = 0; const ripple = (pattern(cy, cx) - 0.5) * 0.05;
    for (const e of eyes) {
      const d = [x - e[0], y - e[1], z - e[2]], l = Math.hypot(...d), into = dot(d, n); if (into >= 0) continue; seen++;
      const back = d.map((v, k) => (v - 2 * into * n[k]) / l);
      for (const { at, colour, tight = 60, power = 1, wide = 0 } of look.shine) { const w = [at[0] - x, at[1] - y, at[2] - z], lit = Math.max(0, dot(back, w) / Math.hypot(...w) + ripple), v = Math.floor((lit ** tight * power + lit ** 9 * wide) * 5 + 0.5) / 5; for (let k = 0; k < 3; k++) to[k] += v * colour[k]; }
    }
    if (seen) for (let k = 0; k < 3; k++) to[k] *= gleam / seen;
  }

  const light = [0, 0, 0], done = [0, 0, 0], bright = [0, 0, 0];
  /** One pixel: a, b run 0 to 1 over the piece. Fills `to` with finished colour (3), paint (3), glow, see-through, wet. */
  function shade(q, a, b, clear, to, frame = 0) {
    const mx = q.loose ? mixed(q.uv, a, b, 0) : q.start[0] + (q.mirror ? 1 - a : a) * q.su + frame * 0.5, my = q.loose ? mixed(q.uv, a, b, 1) : q.start[1] + b * q.sv, cx = Math.floor(mx * PX), cy = Math.floor(my * PX);
    const s = (q.layer * 128 * 128 + mod(cy, 128) * 128 + mod(cx, 128)) * 4, alpha = SHEETS[s + 3] / 255, grid = small(q);
    const gx = Math.min(q.nu - 1, Math.floor(a * q.nu)), gy = Math.min(q.nv - 1, Math.floor(b * q.nv)), fx = a * q.nu - gx, fy = b * q.nv - gy, g = gy * (q.nu + 1) + gx, p = grid[g], r = grid[g + 1], t = grid[g + q.nu + 1], w = grid[g + q.nu + 2];
    const mix = (k) => (p[k] * (1 - fx) + r[k] * fx) * (1 - fy) + (t[k] * (1 - fx) + w[k] * fx) * fy;
    const [x, y, z] = q.loose ? point(q, a, b) : [q.o[0] + q.u[0] * a + q.v[0] * b, q.o[1] + q.u[1] * a + q.v[1] * b, q.o[2] + q.u[2] * a + q.v[2] * b];
    bigLight(x, y, z, q.n, light);
    const live = mood.power * (0.72 + 0.28 * mood.bad), fire = mix(3) ** 2 * 2 * mood.bad, open = mix(4); for (let k = 0; k < 3; k++) light[k] = ((mood.bad === 1 && mood.power === 1 ? light[k] : light[k] * live) / Math.PI + mix(k) ** 2 * 2 + fire * FIRE[k]) * open * mood.power;
    const level = Math.max(...light, 1e-4), stepped = Math.floor(Math.sqrt(level) * 9 + (pattern(cx, cy) - 0.5) * 0.75 + 0.5) / 9, bands = (stepped * stepped) / level;
    const shine = q.glow * (clear ? 1 : 1 - alpha), wet = clear || q.glow >= 0.01 ? 0 : 1 - alpha, still = wet > 0.05 ? WET : [0, 0, 0]; // puddles: the sky in them stands still
    if (wet > 0.05 && eyes.length) glint(x, y, z, q.n, cx, cy, bright); else bright[0] = bright[1] = bright[2] = 0;
    const c = [0, 1, 2].map((k) => toLight[SHEETS[s + k]] * q.tint[k]);
    film(...c.map((v, k) => v * (light[k] * bands * (1 - shine) + shine * (clear ? 1.1 : 1.5) * mood.power) + wet * (still[k] + bright[k])), done);
    if (haze) { const far = Math.hypot(x, y - 1.6, z); if (far > haze.from) { const t = Math.exp(-((far * haze.density) ** 2)); for (let k = 0; k < 3; k++) done[k] = haze.colour[k] + (done[k] - haze.colour[k]) * t; } }
    for (let k = 0; k < 3; k++) { to[k] = done[k]; to[k + 3] = toScreen(c[k]); }
    to[6] = shine * 255; to[7] = clear ? (alpha < 0.04 ? 0 : alpha) : 1; to[8] = wet;
  }

  /** Paints part of a piece. `scale` under 1 makes fewer, bigger pixels for far away. Row 0 is the top. */
  function paint(q, { a0 = 0, a1 = 1, b0 = 0, b1 = 1, scale = 1, clear = false, frame = 0 } = {}) {
    const marks = q.marks ?? [], lu = (a1 - a0) * (q.flat && !marks.length ? Math.min(q.su, q.lu) : marks.length ? q.lu : q.su), lv = (b1 - b0) * (q.flat && !marks.length ? Math.min(q.sv, q.lv) : marks.length ? q.lv : q.sv);
    const W = Math.max(1, Math.round(lu * PX)), H = Math.max(1, Math.round(lv * PX)), k = Math.min(Math.round(1 / scale), W, H), w = Math.ceil(W / k), h = Math.ceil(H / k), sum = new Float64Array(w * h * 9), px = new Float64Array(9), over = new Float64Array(9);
    for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) {
      const a = a0 + ((i + 0.5) / W) * (a1 - a0), b = b1 - ((j + 0.5) / H) * (b1 - b0); shade(q, a, b, clear, px, frame);
      if (marks.length) { const p = point(q, a, b); for (const m of marks) { const [x, y] = onto(m, p); if (x < 0 || y < 0 || x >= 1 || y >= 1) continue; shade(m, x, y, true, over); for (let c = 0; c < 7; c++) px[c] += (over[c] - px[c]) * over[7]; } }
      const at = (Math.floor(j / k) * w + Math.floor(i / k)) * 9, part = clear && k > 1 ? px[7] : 1; for (let c = 0; c < 9; c++) sum[at + c] += px[c] * (c === 7 ? 1 : part);
    }
    const n = (x, y) => Math.min(k, W - x * k) * Math.min(k, H - y * k), patch = { w, h, lit: Buffer.alloc(w * h * 4), plain: Buffer.alloc(w * h * 4), glow: Buffer.alloc(w * h * 4), wet: Buffer.alloc(w * h * 4, 255) };
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const o = y * w + x, whole = n(x, y), thin = clear && k > 1, d = thin ? Math.max(1e-6, sum[o * 9 + 7]) : whole; if (thin) sum[o * 9 + 7] = sum[o * 9 + 7] / whole > 0.35 ? d : 0; for (let c = 0; c < 3; c++) { patch.lit[o * 4 + c] = Math.round(sum[o * 9 + c] / d); patch.plain[o * 4 + c] = Math.round(sum[o * 9 + 3 + c] / d); patch.glow[o * 4 + c] = Math.round(sum[o * 9 + 6] / d); patch.wet[o * 4 + c] = Math.round(235 - (sum[o * 9 + 8] / d) * 190); } patch.lit[o * 4 + 3] = patch.plain[o * 4 + 3] = Math.round((sum[o * 9 + 7] / d) * 255); patch.glow[o * 4 + 3] = 255; }
    return patch;
  }
  /** How bright a few pieces are on the screen when the lamps do this, against how bright they normally are. */
  function dimmed(quads, { power = 1, bad = 1 }) {
    const px = new Float64Array(9), mean = () => { let sum = 0; for (const q of quads) for (let j = 0; j < 12; j++) for (let i = 0; i < 12; i++) { shade(q, (i + 0.37) / 12, (j + 0.41) / 12, false, px); sum += px[0] + px[1] + px[2]; } return sum; };
    const full = mean(); Object.assign(mood, { power, bad }); const less = mean(); Object.assign(mood, { power: 1, bad: 1 }); return Number((less / full).toFixed(3));
  }

  // ---- Pictures
  class Picture {
    constructor(name, { clear = false } = {}) { this.name = name; this.clear = clear; this.patches = new Map(); }
    /** The same patch twice is kept once. */
    add(patch) { const key = `${patch.w} ${patch.lit.toString('latin1')} ${patch.glow.toString('latin1')}`; if (!this.patches.has(key)) this.patches.set(key, patch); return this.patches.get(key); }
    /** Lays the patches out in a picture of this width. Gives the height, or nothing when it gets too high. */
    lay(list, W) {
      const top = new Int32Array(W), G = GUTTER * 2; // how high each column is filled
      for (const p of list) {
        let best = null; const w = p.w + G, h = p.h + G;
        for (let x = 0; x + w <= W; x++) { let y = 0; for (let i = x; i < x + w; i++) if (top[i] > y) y = top[i]; if (y + h <= MOST.side && (!best || y < best.y)) best = { x, y }; }
        if (!best) return null;
        p.x = best.x + GUTTER; p.y = best.y + GUTTER; top.fill(best.y + h, best.x, best.x + w);
      }
      return Math.ceil(Math.max(...top) / 4) * 4;
    }
    /** The smallest picture that holds everything: memory for pictures is short in Roblox. */
    pack() {
      const list = [...this.patches.values()].sort((a, b) => b.h - a.h || b.w - a.w); let best = null;
      for (let W = 64; W <= MOST.side; W += 32) { const H = this.lay(list, W); if (H && (!best || W * H < best.W * best.H)) best = { W, H }; }
      if (!best) throw new Error(`${this.name}: does not fit in one ${MOST.side} by ${MOST.side} picture`);
      this.w = best.W; this.h = this.lay(list, best.W); return this;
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
  const pictures = {}, picture = (name, o) => (pictures[name] = new Picture(name, o));
  const savePicture = (name, rgba, w, h, clear = false) => { fs.writeFileSync(path.join(out, `${name}.png`), png(rgba, w, h)); pictures[name] = { name, w, h, clear }; };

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

  /** Marks that lie flat on something are painted into it; gives back the rest (wire, signs, flames), which stay cards. */
  function settle(groups) {
    const solids = [...groups.values()].flatMap((g) => g.solid).filter((q) => !q.loose), cards = [];
    for (const [name, g] of groups) for (const m of g.flat) {
      const under = solids.filter((q) => liesOn(m, q)); let on = 0;
      if (!m.frames) for (let j = 0; j < 16; j++) for (let i = 0; i < 16; i++) { const p = point(m, (i + 0.5) / 16, (j + 0.5) / 16); on += under.some((q) => { const [x, y] = onto(q, p); return x >= -1e-6 && y >= -1e-6 && x <= 1 + 1e-6 && y <= 1 + 1e-6; }); }
      if (on > 250) for (const q of under) (q.marks ??= []).push(m); else cards.push({ name, q: m });
    }
    for (const q of solids) if (q.marks) q.marks = q.marks.filter((m) => { const c = [[0, 0], [1, 0], [1, 1], [0, 1]].map(([a, b]) => onto(q, point(m, a, b))); return [0, 1].every((k) => Math.max(...c.map((v) => v[k])) > 0 && Math.min(...c.map((v) => v[k])) < 1); });
    return cards;
  }
  const empty = () => { fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(path.join(out, 'plain'), { recursive: true }); };
  /** Packs and saves the painted pictures, and tells the pieces where their paint went. */
  function savePictures() {
    for (const p of Object.values(pictures)) if (p.pack) { p.pack(); p.save(); }
    for (const p of pieces) { const pic = pictures[p.picture]; for (const [k, patch, i, j] of p.later) { p.uv[k * 2] = (patch.x + i * patch.w) / pic.w; p.uv[k * 2 + 1] = (patch.y + (1 - j) * patch.h) / pic.h; } p.later = []; }
  }
  /** The meshes. Gives the list for the look file. */
  function savePieces() {
    const all = new Glb(), seen = new Map(), list = []; let total = 0;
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
      list.push({ name: p.name, picture: p.picture, clear: p.clear, middle: xyz(middle), size: xyz(size), ...(p.frame && { frame: p.frame }), ...p.extra }); total += triangles;
      console.log(`${p.name}: ${triangles} triangles, ${points} points, picture ${p.picture}`);
    }
    fs.writeFileSync(path.join(out, 'map.glb'), all.file());
    for (const p of Object.values(pictures)) console.log(`${p.name}.png ${p.w}x${p.h}, ${Math.round(fs.statSync(path.join(out, `${p.name}.png`)).size / 1024)} KB`);
    console.log(`${pieces.length} pieces, ${total} triangles together`);
    return list;
  }
  return { out, shade, paint, point, dimmed, pictures, picture, savePicture, pieces, piece, corner, put, cuts, settle, empty, savePictures, savePieces };
}

// ---- Numbers for the look files
export const short = (v, n) => Number(v.toFixed(n)), xyz = ([x, y, z]) => ({ x, y, z }), rgb = (c) => ({ r: short(c[0], 3), g: short(c[1], 3), b: short(c[2], 3) }), hex = (h) => rgb([h >> 16, (h >> 8) & 255, h & 255].map((v) => v / 255)), bright = (c) => rgb(c.map((v) => toScreen(v) / 255));
/** Turns a picture over: row 0 on top. */
export const flip = (d, w, h) => { const t = Buffer.alloc(w * h * 4); for (let y = 0; y < h; y++) Buffer.from(d.buffer, d.byteOffset + (h - 1 - y) * w * 4, w * 4).copy(t, y * w * 4); return t; };
/** A dome with one picture on it. Picture to direction, as a three.js ball: u = 0 looks to -X and runs over +Z. */
export const way = (u, v) => { const h = Math.cos(v * Math.PI / 2); return [-Math.cos(u * Math.PI * 2) * h, Math.sin(v * Math.PI / 2), Math.sin(u * Math.PI * 2) * h]; };
export function dome(kit, ball, H, rows = [-0.08, 0.08, 0.2, 0.35, 0.55, 0.8, 1]) {
  const p = kit.piece('sky', 'sky'), NU = 32;
  for (const v of rows) for (let i = 0; i <= NU; i++) { const d = way(i / NU, v); kit.corner(p, d.map((k) => k * ball), d.map((k) => -k), [i / NU, 1 - Math.max(0.5 / H, Math.min(1 - 0.5 / H, v))]); }
  for (let j = 0; j < rows.length - 1; j++) for (let i = 0; i < NU; i++) { const a = j * (NU + 1) + i, b = a + NU + 1; p.index.push(a, b + 1, a + 1); if (j < rows.length - 2) p.index.push(a, b, b + 1); } // seen from inside; the top is one point
}
/** A sky as it looks on the screen. */
export function filmed(data, W, H) { const sky = flip(data, W, H), tone = [0, 0, 0]; for (let i = 0; i < sky.length; i += 4) { film(toLight[sky[i]], toLight[sky[i + 1]], toLight[sky[i + 2]], tone); for (let k = 0; k < 3; k++) sky[i + k] = Math.round(tone[k]); } return sky; }
/** The light Roblox gives the fighters. The yard was matched with the web game by eye in Studio; the others are counted from it:
 *  fill is the light from everywhere, power is how strong a lamp is next to the yard's, at the chest of somebody in the middle. */
const YARD = { sky: [0x8592cc, 0x6a5148, 3], fill: 0.58, colour: [0.95, 0.95, 1], lamp: 165, high: 12, reach: 28, side: 2.6 };
export function fighterLight({ sky, big, side }) {
  const mean = (a, b, s) => linear(a).map((v, k) => ((v + linear(b)[k]) / 2) * s), here = mean(sky.colour, sky.ground, sky.strength), yard = mean(...YARD.sky), grey = (c) => 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2], tone = YARD.colour.map((v, k) => v * toScreen(here[k] / yard[k] / 4)), top = Math.max(...tone);
  const near = (big.at[1] - 1) / (YARD.high - 1);
  return { fill: { strength: short((YARD.fill * grey(here)) / grey(yard), 3), colour: rgb(tone.map((v) => v / top)) }, lamp: { power: short(big.strength / YARD.lamp / near, 3), reach: short(YARD.reach * near, 1) }, side: { power: short(side.strength / YARD.side, 3) } };
}
export const saveLook = (name, about, look) => { const dir = path.join(root, 'src/shared/mapLooks'); fs.mkdirSync(dir, { recursive: true }); fs.writeFileSync(path.join(dir, `${name}.luau`), `-- Made by tools/exportMap.mjs from the web game, don't edit by hand. See mapLook.luau for what the words mean.\n${about.split('\n').map((l) => `-- ${l}\n`).join('')}return ${luau(look)}\n`); };
