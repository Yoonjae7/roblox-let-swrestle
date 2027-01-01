// Takes what you see of yourself with a gun out of the web game:   node tools/exportFirstPerson.mjs [folder of the web game]
//   assets/firstPerson/{rightArm,leftArm}.glb + hands-{colour,rough}.png   hand, sleeve and fingers over 20 bones
//   src/shared/firstPerson/{pistol,smg,rifle,sniper}.luau                  every move, read by read.luau (the longest may go on in <gun>_2.luau)
// Saved 30 times a second, and more often where something snaps, so that in between it is never off by more than TOLERANCE.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { Glb, png } from './glb.mjs';
import { luau } from './luau.mjs';

const here = path.dirname(fileURLToPath(import.meta.url)), game = path.resolve(process.argv[2] ?? path.join(here, "../../Let's Wrestle")), root = path.join(here, '..');
const load = (file) => import(pathToFileURL(path.join(game, file)).href);
const RATE = 30, TOLERANCE = { metres: 0.0006, degrees: 0.3 }, MOST = 180000, { GUN } = process.env;

const THREE = await load('node_modules/three/build/three.module.js');
const { Hands } = await load('src/view/firstPerson/hands/hands.js');
const write = (name, data) => { if (GUN && name.startsWith('assets/')) return ''; const file = path.join(root, name); fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, data); return `${name} ${Math.round(data.length / 1024)} KB`; };

// ---- The arms: straight from shoulder to fingertips, every bone unturned ----
const { skinSpace } = await load('src/guns/shared/pixelSkins.js');
const painted = new Hands(new THREE.Scene()); // before any gun, so their pictures lie at the top of the sheet
const sheet = painted.right.mesh.material.map.image, rows = Math.ceil(skinSpace() * sheet.height), FORE = 0.27, UPPER = 0.3, WRIST = 0.026;
const colour = Buffer.from(sheet.data.subarray(0, sheet.width * rows * 4)), rough = Buffer.alloc(colour.length, 255);
for (let i = 0; i < colour.length; i += 4) { rough[i] = rough[i + 1] = rough[i + 2] = colour[i + 3]; colour[i + 3] = 255; }
const skin = png(colour, sheet.width, rows);
if (!GUN) console.log(write('assets/firstPerson/hands-colour.png', skin), write('assets/firstPerson/hands-rough.png', png(rough, sheet.width, rows)), `${sheet.width}x${rows}`);

const NAMES = ['arm', 'hand', ...['index', 'middle', 'ring', 'little', 'thumb'].flatMap((f) => [1, 2, 3].map((n) => f + n)), 'fore', 'upper', 'shoulder'];
const AT = Object.fromEntries(NAMES.map((n, i) => [n, i]));
const rest = {}; // where each bone rests, from its parent
for (const [name, arm] of [['rightArm', painted.right], ['leftArm', painted.left]]) {
  const glb = new Glb(), g = { position: [], normal: [], uv: [], skinIndex: [], skinWeight: [] }, index = [], seen = new Map();
  const point = (p, n, uv, bones, weights) => {
    const key = [...p, ...n, ...uv, ...bones, ...weights].map((v) => v.toFixed(6)).join();
    if (!seen.has(key)) { seen.set(key, seen.size); g.position.push(...p); g.normal.push(...n); g.uv.push(...uv); g.skinIndex.push(...bones); g.skinWeight.push(...weights); }
    index.push(seen.get(key));
  };
  const take = (mesh, z, bonesOf) => {
    const { position: p, normal: n, uv } = mesh.geometry.attributes, list = mesh.geometry.index?.array, count = list?.length ?? p.count;
    for (let k = 0; k < count; k++) { const i = list ? list[k] : k; point([p.getX(i), p.getY(i), p.getZ(i) + z], [n.getX(i), n.getY(i), n.getZ(i)], [uv.getX(i), (uv.getY(i) * sheet.height) / rows], ...bonesOf(i, p.getZ(i))); }
  };
  const { skinIndex, skinWeight } = arm.mesh.geometry.attributes;
  take(arm.mesh, 0, (i) => [[AT.hand + skinIndex.getX(i), skinWeight.getY(i) ? AT.hand + skinIndex.getY(i) : 0, 0, 0], [skinWeight.getX(i), skinWeight.getY(i), 0, 0]]);
  take(arm.fore, WRIST, () => [[AT.fore, 0, 0, 0], [1, 0, 0, 0]]);
  // The web game stretches the upper arm to reach the shoulder. Two bones pulled apart do the same.
  take(arm.upper, WRIST + FORE, (i, z) => { const k = Math.max(0, Math.min(1, z / UPPER)); return [[AT.upper, AT.shoulder, 0, 0], [1 - k, k, 0, 0]]; });
  const size = { position: 3, normal: 3, uv: 2, skinIndex: 4, skinWeight: 4 }, geometry = { attributes: Object.fromEntries(Object.entries(g).map(([k, a]) => [k, { array: Float32Array.from(a), count: a.length / size[k], itemSize: size[k] }])), index: { array: Uint32Array.from(index), count: index.length } };
  const material = glb.material({ name: 'cloth', doubleSided: true, pbrMetallicRoughness: { baseColorTexture: { index: glb.picture('hands', skin) }, metallicFactor: 0, roughnessFactor: 0.85 } });
  const mesh = glb.mesh(name, geometry, material); glb.node({ name, mesh, skin: 0 });
  const ids = [], bone = (n, at, parent) => { ids[AT[n]] = glb.node({ name: n, translation: at }, parent === null ? null : ids[AT[parent]]); (rest[name] ??= {})[n] = at; };
  bone('arm', [0, 0, 0], null); bone('hand', [0, 0, 0], 'arm');
  [...arm.fingers, arm.thumb].forEach((bones, f) => bones.forEach((b, j) => bone(NAMES[AT.hand + 1 + f * 3 + j], b.position.toArray(), j ? NAMES[AT.hand + f * 3 + j] : 'hand')));
  bone('fore', [0, 0, WRIST], 'arm'); bone('upper', [0, 0, WRIST + FORE], 'arm'); bone('shoulder', [0, 0, WRIST + FORE + UPPER], 'arm');
  const spot = NAMES.map((n) => { let p = new THREE.Vector3(...rest[name][n]); if (AT[n] >= 2 && AT[n] < AT.fore) for (let i = AT[n]; (i - 2) % 3; i--) p.add(new THREE.Vector3(...rest[name][NAMES[i - 1]])); return p; });
  const inverse = new Float32Array(spot.flatMap((p) => new THREE.Matrix4().makeTranslation(-p.x, -p.y, -p.z).toArray()));
  glb.json.skins = [{ joints: ids, inverseBindMatrices: glb.accessor(inverse, 16), skeleton: ids[0] }];
  if (!GUN) console.log(`${name}: ${index.length / 3} triangles, ${seen.size} points, ${NAMES.length} bones,`, write(`assets/firstPerson/${name}.glb`, glb.file()));
}

// ---- The moves, straight from the web game's own view ----
const { ViewModel } = await load('src/view/firstPerson/viewModel.js'), { gunSpec } = await load('src/sim/combat/gunSpec.js'), { CONFIG } = await load('src/config.js'), { RELOAD_BEATS } = await load('src/sim/combat/reloading.js');
const UP = new THREE.Vector3(0, 1, 0), X = new THREE.Vector3(1, 0, 0), smooth = (t) => t * t * (3 - 2 * t), DRIFT = Math.sin(1) * 0.0045; // at time 0 the web game already sways a little
const bentBy = (q) => -2 * Math.atan2(q.x, q.w), sway = (f, j) => Math.sin(f * 0.9 + j * 0.4) * 0.012;
const keyAt = (keys, t) => { let i = 0; while (i < keys.length - 2 && t > keys[i + 1][0]) i++; const [t0, from] = keys[i], [t1, to, opts] = keys[i + 1] ?? keys[i]; return { raw: t1 > t0 ? Math.max(0, Math.min(1, (t - t0) / (t1 - t0))) : 1, from, to, opts }; };
/** Degrees between two turns; exact for tiny ones too. */
const apart = (a, b) => { const s = a.dot(b) < 0 ? -1 : 1; return (4 * Math.asin(Math.min(1, Math.hypot(a.x - s * b.x, a.y - s * b.y, a.z - s * b.z, a.w - s * b.w) / 2)) * 180) / Math.PI; };
const between = (a, b, k) => a.map((v, i) => v + (b[i] - v) * k), tidy = (v) => Number(v.toPrecision(9));

function exportGun(id) {
  const view = new ViewModel([id]), copy = new ViewModel([id]), spec = gunSpec(id), { rig } = view, gunView = rig.view, { gun } = rig, full = spec.magazine, SPIN = gunView.inspect(0.8).spin?.pivot ?? [0, 0, 0];
  const fighter = (weapon = {}, more = {}) => ({ weapon: { id, mode: 0, ammo: id === 'pistol' ? 10 : full, reloading: 0, reloadLength: 1, reloadFromEmpty: false, inspecting: 0, bolting: 0, sinceShot: 99, ...weapon }, aim: 0, sprinting: false, sliding: false, grounded: true, holsterBlend: 0, swap: 0, ...more });
  const reload = (empty) => (t) => fighter({ ...(empty ? { ammo: 0 } : {}), reloadFromEmpty: empty, reloading: Math.max(1e-9, 1 - t) });
  const beats = (list, length) => list.map(([at, name]) => ({ at: at * length, name })), reloadBeats = spec.reloadBeats ?? RELOAD_BEATS;
  const switchTime = spec.holsterTime ?? CONFIG.camera.switchTime, lower = gunView.lower ?? ((t) => ({ position: [0, -0.26 * smooth(t), 0], rotation: [-0.5 * smooth(t), 0, 0] }));
  const looking = (weapon) => ({ length: spec.inspectTime, at: (t) => fighter({ inspecting: Math.max(1e-9, spec.inspectTime * (1 - t)), ...weapon }), move: (t) => gunView.inspect(t, { ammo: full, ...weapon }), events: beats(gunView.inspectSounds, spec.inspectTime) });
  const CLIPS = {
    hip: { length: 0, at: () => fighter() },
    aimed: { length: 0, aim: 1, at: () => fighter({}, { aim: 1 }) },
    ...(!spec.bolt && { slideBack: { length: 0, at: () => fighter({ ammo: 0 }) } }),
    reload: { length: spec.reloadTime, at: reload(false), move: (t) => gunView.reload(t, false), events: beats(reloadBeats.partial, spec.reloadTime) },
    reloadEmpty: { length: spec.reloadEmptyTime, at: reload(true), move: (t) => gunView.reload(t, true), events: beats(reloadBeats.empty, spec.reloadEmptyTime) },
    ...(gunView.holster ? { holster: { length: switchTime, at: (t) => fighter({}, { swap: t }), move: (t) => (t > 0 ? gunView.holster(t) : null) } } : {
      draw: { length: switchTime, lowers: true, at: (t) => fighter({}, { swap: 1 - t }), down: (t) => lower(1 - t, false) },
      putAway: { length: switchTime, lowers: true, goingDown: 1, at: (t) => fighter({}, { swap: t }), down: (t) => lower(t, true) },
    }),
    inspect: looking({}),
    ...(spec.bolt && { inspectEmpty: looking({ ammo: 0, spent: false }), bolt: { length: spec.bolt.time, at: (t) => fighter({ bolting: Math.max(1e-9, spec.bolt.time * (1 - t)) }), move: (t) => gunView.bolt(t), events: beats(spec.bolt.beats, spec.bolt.time) } }),
  };
  // What is saved of each moment, in this order. Hands are kept from where the gun is held, so recoil and sway move them along.
  // Only some guns: onSlide (how far a hand is on the slide, which may be further open than saved), and for a bolt
  // lift (its turn), rise (the next round coming up), held (what the fingers take out), sling (drawn tight),
  // body (how far a hand has let go of the gun and stays where it is before the eye).
  const HAND = ['at', 3, 'turn', 4, 'arc', 3, 'curl', 12, 'splay', 4, 'thumb', 4, 'flex', 2], own = id === 'pistol' ? [] : spec.bolt ? ['lift', 1, 'rise', 1, 'held', 3, 'heldTurn', 4, 'sling', 1, 'left.body', 1] : ['left.onSlide', 1];
  const LAYOUT = ['at', 3, 'angles', 3, 'spin', 1, 'slide', 1, 'magazine', 3, 'magazineTurn', 4, ...['right', 'left'].flatMap((s) => HAND.map((v) => (typeof v === 'number' ? v : `${s}.${v}`))), 'rightAlive', 1, ...own];
  const START = {}, TURNS = []; let WIDE = 0;
  for (let i = 0; i < LAYOUT.length; i += 2) { START[LAYOUT[i]] = WIDE; if (LAYOUT[i + 1] === 4 && !LAYOUT[i].endsWith('splay')) TURNS.push(WIDE); WIDE += LAYOUT[i + 1]; }

  function put(v, clip, t) { const p = clip.at(t); v.bump.v = v.back.v = v.flip.v = v.twist.v = 0; for (const s of v.springs) s.x = s.v = 0; v.slideTime = 1; v.trigger = 0; v.inspectTime = 9; v.goingDown = clip.goingDown ?? 0; v.update(0, p, 0, 0, 0, 0, 0); return p; }
  function moment(clip, t) {
    put(view, clip, t); view.scene.updateMatrixWorld(true);
    const r = clip.move?.(t) ?? null, out = new Array(WIDE).fill(0), set = (name, a) => a.forEach((v, i) => { out[START[name] + i] = v; }), down = clip.down?.(t);
    set('at', r?.position ?? down?.position ?? [0, 0, 0]); set('angles', r?.rotation ?? down?.rotation ?? [0, 0, 0]); set('spin', [r?.spin?.angle ?? 0]); set('slide', [gun.slide.position.z]);
    set('magazine', gun.magazine.position.toArray()); set('magazineTurn', gun.magazine.quaternion.toArray());
    if (spec.bolt) { set('lift', [gun.slide.rotation.z]); set('rise', [r?.rise ?? 1]); set('held', gun.loose.position.toArray()); set('heldTurn', gun.loose.quaternion.toArray()); set('sling', [r?.sling ?? 0]); }
    const held = view.root, back = held.quaternion.clone().invert();
    for (const [side, arm, keys] of [['right', view.hands.right, r?.right ?? gunView.rightHand], ['left', view.hands.left, r?.left ?? gunView.leftHand.hold]]) {
      const { raw, from, to, opts } = keyAt(keys, t), arc = new THREE.Vector3(...(opts?.arc ?? [0, 0, 0])).multiplyScalar(Math.sin(raw * Math.PI)), alive = !arm.solved(to).press; // the arc is the camera's own, it doesn't turn with the gun
      const share = (on) => (arm.solved(from).on === on ? 1 - smooth(raw) : 0) + (arm.solved(to).on === on ? smooth(raw) : 0);
      for (const on of ['body', 'onSlide']) { const k = share(on === 'body' ? on : 'slide'); if (START[`${side}.${on}`] !== undefined) set(`${side}.${on}`, [k]); else if (on === 'body' && k) throw new Error(`${id}: a ${side} hand that leaves the gun altogether, save ${side}.body`); }
      set(`${side}.at`, arm.mesh.position.clone().sub(arc).sub(held.position).applyQuaternion(back).toArray()); set(`${side}.turn`, back.clone().multiply(arm.mesh.quaternion).toArray()); set(`${side}.arc`, arc.toArray());
      set(`${side}.curl`, arm.fingers.flatMap((bones, f) => bones.map((b, j) => bentBy(b.quaternion) - (alive ? sway(f, j) : 0)))); set(`${side}.splay`, arm.fingers.map(([b]) => 2 * Math.atan2(b.quaternion.y, b.quaternion.w)));
      set(`${side}.thumb`, arm.thumb[0].quaternion.toArray()); set(`${side}.flex`, [1, 2].map((j) => bentBy(arm.thumb[j].quaternion)));
      if (side === 'right') set('rightAlive', [alive ? 1 : 0]);
    }
    return out;
  }

  // ---- How far off is it? Everything is put back together from the saved numbers and compared ----
  const parts = (v) => [v.root, v.rig.gun.root, v.rig.gun.slide, v.rig.gun.magazine, ...(spec.bolt ? [v.rig.gun.round, v.rig.gun.loose] : []), ...[v.hands.right, v.hands.left].flatMap((a) => [a.mesh, ...a.fingers.flat(), ...a.thumb, a.fore, a.upper])];
  const places = (v) => { v.scene.updateMatrixWorld(true); return parts(v).map((o) => { const p = new THREE.Vector3(), q = new THREE.Quaternion(), s = new THREE.Vector3(); o.matrixWorld.decompose(p, q, s); return { p, q: q.normalize() }; }); };
  function rebuild(c, clip) {
    const get = (name, n) => c.slice(START[name], START[name] + n), v = copy, { gun } = v.rig, aim = clip.aim ?? 0, hip = 1 - aim, [hx, hy, hz] = gunView.hip, at = get('at', 3), angles = get('angles', 3);
    v.root.position.set(hx * hip + at[0], hy * hip - gun.sightHeight * aim + at[1], hz * hip - gunView.aimDistance * aim + at[2]); v.root.rotation.set(angles[0], 0.07 * hip + DRIFT * (0.15 + hip * 0.85) + angles[1], angles[2]);
    const [a] = get('spin', 1), cos = Math.cos(a), sin = Math.sin(a), [, py, pz] = SPIN; v.rig.root.rotation.x = a; v.rig.root.position.set(0, py - py * cos + pz * sin, pz - py * sin - pz * cos);
    [gun.slide.position.z] = get('slide', 1); gun.magazine.position.set(...get('magazine', 3)); gun.magazine.quaternion.set(...get('magazineTurn', 4)).normalize();
    if (spec.bolt) { [gun.slide.rotation.z] = get('lift', 1); const [rise] = get('rise', 1); gun.round.position.y = (rise - 1) * 0.008; gun.round.rotation.x = (1 - rise) * 0.05; gun.loose.position.set(...get('held', 3)); gun.loose.quaternion.set(...get('heldTurn', 4)).normalize(); }
    for (const [side, arm] of [['right', v.hands.right], ['left', v.hands.left]]) {
      arm.mesh.position.set(...get(`${side}.at`, 3)).applyQuaternion(v.root.quaternion).add(v.root.position).add(new THREE.Vector3(...get(`${side}.arc`, 3))); arm.mesh.quaternion.set(...get(`${side}.turn`, 4)).normalize().premultiply(v.root.quaternion);
      const curl = get(`${side}.curl`, 12), splay = get(`${side}.splay`, 4), flex = get(`${side}.flex`, 2), alive = side === 'left' || get('rightAlive', 1)[0] > 0.5;
      arm.fingers.forEach((bones, f) => bones.forEach((b, j) => { b.quaternion.setFromAxisAngle(X, -(curl[f * 3 + j] + (alive ? sway(f, j) : 0))); if (!j) b.quaternion.premultiply(new THREE.Quaternion().setFromAxisAngle(UP, splay[f])); }));
      arm.thumb[0].quaternion.set(...get(`${side}.thumb`, 4)).normalize(); flex.forEach((v2, j) => arm.thumb[j + 1].quaternion.setFromAxisAngle(X, -v2)); arm.bendArm();
    }
    return places(v);
  }
  const evenTurns = (a, b) => { const c = b.slice(); for (const s of TURNS) if (a[s] * c[s] + a[s + 1] * c[s + 1] + a[s + 2] * c[s + 2] + a[s + 3] * c[s + 3] < 0) for (let i = s; i < s + 4; i++) c[i] = -c[i]; return c; };
  function off(clip, t, c) {
    put(view, clip, t); const want = places(view), got = rebuild(c, clip); let worst = 0;
    want.forEach(({ p, q }, i) => { worst = Math.max(worst, p.distanceTo(got[i].p) / TOLERANCE.metres, apart(q, got[i].q) / TOLERANCE.degrees); });
    return worst;
  }
  function record(name, clip) {
    const memo = new Map(), at = (t) => { if (!memo.has(t)) memo.set(t, moment(clip, t)); return memo.get(t); }, frames = Math.ceil(clip.length * RATE - 1e-6), grid = clip.length ? [...Array.from({ length: frames }, (_, i) => i / RATE / clip.length), 1] : [0];
    const good = (a, b) => { const A = at(a), B = evenTurns(A, at(b)); for (let i = 1; i < 6; i++) { const k = i / 6, t = a + (b - a) * k; if (off(clip, t, between(A, B, k)) > 1) return false; } return true; };
    const keys = [grid[0]], fixed = new Set(grid);
    const split = (a, b) => { if ((b - a) * clip.length > 2e-5 && !good(a, b)) { const m = (a + b) / 2; split(a, m); split(m, b); } else keys.push(b); };
    for (let i = 1; i < grid.length; i++) split(grid[i - 1], grid[i]);
    for (let i = 1; i < keys.length - 1;) if (!fixed.has(keys[i]) && good(keys[i - 1], keys[i + 1])) keys.splice(i, 1); else i++; // the ones that turned out not to be needed
    const saved = [at(keys[0])]; for (let i = 1; i < keys.length; i++) saved.push(evenTurns(saved[i - 1], at(keys[i])));
    // 16 bits a number, and nothing for what stands still
    const lo = saved[0].map((_, c) => Math.min(...saved.map((m) => m[c]))), span = lo.map((l, c) => { const d = Math.max(...saved.map((m) => m[c])) - l; return d < 1e-7 ? 0 : d; }), moving = span.flatMap((s, c) => (s ? [c] : []));
    const bytes = Buffer.alloc(keys.length * (4 + moving.length * 2)); let o = 0;
    for (const t of keys) { bytes.writeFloatLE(t * clip.length, o); o += 4; }
    for (const m of saved) for (const c of moving) { bytes.writeUInt16LE(Math.round(((m[c] - lo[c]) / span[c]) * 65535), o); o += 2; }
    console.log(`${id} ${name}: ${clip.length} s, ${keys.length} moments (${grid.length} at ${RATE} a second), ${moving.length} of ${WIDE} numbers move, ${Math.round(bytes.length / 1024)} KB`);
    const events = clip.events?.map((e) => ({ at: tidy(e.at), name: e.name }));
    return { length: clip.length, aim: clip.aim ?? 0, lowers: clip.lowers, trigger: name === 'aimed' ? 1 : 0, events, dropAt: name.startsWith('reload') ? events.find((e) => e.name === 'magOut').at : undefined, steps: spec.bolt && clip.move && name !== 'holster' ? steps(clip) : undefined, moments: keys.length, lo: lo.map(tidy), span: span.map(tidy), moving: moving.map((c) => c + 1), data: bytes.toString('base64') };
  }
  /** What jumps from one state to another: whether the fingers hold a round, and where the next one is. */
  function steps(clip) {
    const at = (t) => { const r = clip.move(t); return { held: !!r.held?.shown, feed: r.feed }; }, same = (a, b) => a.held === b.held && a.feed === b.feed, list = [{ at: 0, ...at(0) }], n = 2000;
    for (let i = 1; i <= n; i++) { let a = (i - 1) / n, b = i / n; if (same(at(a), at(b))) continue; for (let j = 0; j < 40; j++) { const m = (a + b) / 2; if (same(at(a), at(m))) a = m; else b = m; } list.push({ at: tidy(b * clip.length), ...at(b) }); }
    return list;
  }

  // The moving parts by their names in assets/guns/<id>.glb, which numbers them in this order.
  const named = new Map(); { let parts = 0; const walk = (o) => { named.set(o, o === gun.root ? id : o.name || `part${parts++}`); o.children.forEach(walk); }; walk(gun.root); }
  const nodes = { gun: id, trigger: named.get(gun.trigger), slide: named.get(gun.slide), round: named.get(gun.round), magazine: named.get(gun.magazine), rounds: [...new Set(rig.rounds.map((o) => named.get(o.parent.name === 'topRound' ? o.parent : o)))] };
  if (spec.bolt) { const [round, shell] = gun.loose.children; Object.assign(nodes, { held: named.get(gun.loose), heldRound: named.get(round), heldCase: named.get(shell), empty: named.get(gun.slide.children.at(-1)), sling: 'sling' }); }
  { const b = fs.readFileSync(path.join(root, `assets/guns/${id}.glb`)), { nodes: list } = JSON.parse(b.toString('utf8', 20, 20 + b.readUInt32LE(12))), { rig: { gun: fresh } } = copy, again = new Map(); let parts = 0;
    const walk = (o) => { again.set(o === fresh.root ? id : o.name || `part${parts++}`, o); o.children.forEach(walk); }; walk(fresh.root);
    for (const n of Object.values(nodes).flat()) { const at = list.find((o) => o.name === n)?.translation ?? [9, 9, 9], p = again.get(n).position.toArray(); if (n !== nodes.held && Math.hypot(...at.map((v, i) => v - p[i])) > 1e-5) throw new Error(`${id}.glb: ${n} is another part now, run tools/export.mjs`); } }

  const press = view.hands.right.solved(gunView.rightHand[0][1]), about = {
    fov: view.camera.fov, near: view.camera.near, worldFov: CONFIG.camera.fov, hip: gunView.hip, hipTurn: 0.07, aimDistance: gunView.aimDistance, sightHeight: gun.sightHeight, slideTravel: gun.slideTravel, muzzle: gun.muzzle.toArray(), port: gun.port.toArray(), spin: SPIN,
    magazine: { at: rig.magazineHome.toArray(), lean: rig.magazineTurn.x },
    trigger: { at: [0, gun.trigger.position.y, 0], curl: press.press.curl.map((v, j) => v - press.rest.curl[j]), splay: press.press.splay - press.rest.splay }, // what pulling it adds to the index finger
    nodes, bones: NAMES, rest: { right: rest.rightArm, left: rest.leftArm },
  };
  if (gunView.lower) about.settle = gunView.settle ?? 0;
  if (gunView.holsterSounds) about.holsterSounds = gunView.holsterSounds.map(([at, name, way]) => ({ at, name, way }));
  if (spec.bolt) about.slide = gun.slide.position.toArray().map((v, i) => (i === 2 ? 0 : v)), about.round = gun.round.position.toArray();
  if (gunView.shellSize || rig.shells) about.shell = rig.shells ? { length: 0.06, radius: 0.0067 } : { length: 0.018 * gunView.shellSize, radius: 0.0046 * gunView.shellSize };
  if (id !== 'pistol') { // glass you look through (how much of it you see), and what shines by itself
    about.clear = {}; about.shines = []; const near = (o) => (named.has(o) ? named.get(o) : near(o.parent));
    gun.root.traverse((o) => { if (!o.isMesh || !o.material.isMeshBasicMaterial) return; if (o.material.transparent) about.clear[near(o)] = o.material.opacity; else about.shines.push(near(o)); });
  }
  const starts = Object.fromEntries(Object.entries(START).map(([k, v]) => [k, v + 1])), clips = Object.fromEntries(Object.entries(CLIPS).map(([name, clip]) => [name, record(name, clip)]));
  const MARK = "-- Made by tools/exportFirstPerson.mjs, don't edit by hand.\n", more = {}; // a script holds only so much: the longest move goes to a second one when they don't all fit
  const main = () => `${MARK}${Object.keys(more).length ? `local more = require("./${id}_2")\n` : ''}return ${luau({ about, wide: WIDE, starts, clips }).replace(/"@(\w+)"/g, 'more.$1')}\n`;
  for (const [name, c] of Object.entries(clips).sort((a, b) => b[1].data.length - a[1].data.length)) if (main().length > MOST) { more[name] = c.data; c.data = `@${name}`; }
  for (const [name, text] of [[id, main()], ...(Object.keys(more).length ? [[`${id}_2`, `${MARK}return ${luau(more)}\n`]] : [])]) { if (text.length > MOST) throw new Error(`${name}.luau: ${text.length} characters, most is ${MOST}`); console.log(write(`src/shared/firstPerson/${name}.luau`, text)); }
}
// The web game has one picture for all skins, with no room for so many models: each gun in a program of its own.
if (GUN) exportGun(GUN); else for (const id of ['pistol', 'smg', 'rifle', 'sniper']) { const { status } = spawnSync(process.execPath, [fileURLToPath(import.meta.url), game], { env: { ...process.env, GUN: id }, stdio: 'inherit' }); if (status) process.exit(status); }
