// Records how the web game's bodies move, for Roblox to play back bone by bone:
//   node tools/exportMoves.mjs        -> src/shared/moves/<name>.luau and index.luau   (read by read.luau)
// Run it again whenever the web game's poses change. The web game itself is only read.
//
// A moment is 140 numbers: 34 turns (x y z w, each from its parent bone), then the hips' place
// in metres, then how far the magazine is out of the gun.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url)), game = process.env.WEB_GAME ?? path.join(here, "../../Let's Wrestle"), out = path.join(here, '../src/shared/moves');
const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href);
const { CONFIG } = await load('config.js');
const { PLAYER_LOOK, DUMMY_LOOK } = await load('view/characters/looks.js');
const { CharacterModel } = await load('view/characters/characterModel.js');
const { BONES, REST } = await load('view/characters/skeleton.js');
const { Pair } = await load('view/characters/wrestling/pair.js');
const { SHOT, GAP } = await load('view/characters/wrestling/takedown.js');
const { SEOI } = await load('view/characters/wrestling/seoi.js');
const { PLAYED, SPEAR, IDLE, groundMove, clinchMove, thrownMove } = await load('view/characters/wrestling/ground.js');
const { HIDE } = await load('view/characters/wrestling/clinch.js');
const { TIMELINE } = await load('sim/grapple/timeline.js');
const { createFighter, emptyCommand } = await load('sim/fighter/fighter.js');
const { createMatch, stepMatch, STEP } = await load('sim/match.js');
export { BONES, REST, GAP };

export const WIDE = BONES.length * 4 + 4, HIPS = WIDE - 4, MAGAZINE = WIDE - 1;
const PI = Math.PI, M = CONFIG.movement, clamp = (v, a, b) => Math.max(a, Math.min(b, v)), smooth = (t) => t * t * (3 - 2 * t);
/** About 120 pictures a second, in a number that divides well. */
const pictures = (seconds) => Math.max(24, Math.round(seconds * 120 / 24) * 24);

// ---- Reading a body ----
/** The pose right now, seen from the spot and the way the rules say the fighter stands. */
function look(animator, pos = null, yaw = 0) {
  const { rig, place } = animator, at = new Float64Array(WIDE), h = rig.list[0].position;
  rig.list.forEach((b, k) => b.quaternion.toArray(at, k * 4)); h.toArray(at, HIPS);
  if (pos) { // a strike that spins or leaps turns and lifts the whole body: that goes into the hips
    const a = place.yaw - yaw, c = Math.cos(a / 2), s = Math.sin(a / 2), [x, y, z, w] = at, C = Math.cos(a), S = Math.sin(a);
    at.set([c * x + s * z, c * y + s * w, c * z - s * x, c * w - s * y]);
    at.set([C * h.x + S * h.z, h.y + place.y - pos.y, -S * h.x + C * h.z], HIPS);
  }
  at[MAGAZINE] = animator.held?.magazineOut ?? 0;
  return at;
}

// ---- One fighter on a flat floor, told exactly what the rules would say ----
class Solo {
  constructor({ gun = false, hands = false } = {}) {
    this.model = new CharacterModel(PLAYER_LOOK, { guns: ['pistol'] }); this.time = 0; this.still = true; // still: no breathing, no bouncing
    const f = this.f = createFighter('player', { x: 0, y: 0, z: 0, yaw: 0 }, ['pistol']);
    f.holstered = !gun; f.holsterBlend = gun ? 0 : 1; f.weapon.sinceShot = 9; f.fists.up = hands ? 3 : 0; this.gunSpots = [];
  }
  /** forward and right in metres a second. */
  go(forward, right = 0) { this.f.vel.x = right; this.f.vel.z = -forward; return this; }
  step(dt) {
    const { f } = this, speed = Math.hypot(f.vel.x, f.vel.z);
    f.pos.x += f.vel.x * dt; f.pos.z += f.vel.z * dt; f.pos.y += f.vel.y * dt;
    if (f.grounded && !f.sliding) f.stride += speed * dt / (0.8 + speed * 0.16);
    if (this.still) this.model.animator.striker.bounce = 0; else this.time += dt;
    this.model.update(dt, f, f.pos, f.bodyYaw, this.time);
    return this;
  }
  run(seconds, each) { const n = Math.round(seconds * 120); for (let i = 1; i <= n; i++) { each?.(i / 120, i / n); this.step(1 / 120); } return this; }
  look() { const { f, model } = this; this.gunSpots.push(holding(model)); return look(model.animator, f.pos, f.bodyYaw); }
  /** `each(t, dt)` sets what the rules say at that moment. */
  record(length, each = () => {}, more = {}) {
    const n = pictures(length), dt = length / n, frames = [];
    for (let i = 0; i <= n; i++) { each(i * dt, dt); if (i || more.first) this.step(i ? dt : 1e-9); frames.push(this.look()); }
    return { length, people: [frames], spots: this.gunSpots, ...more };
  }
}
/** Where the pistol is, as seen from the right hand and from the thigh it hangs on. */
function holding({ animator: { rig }, guns: [gun] }) {
  return Object.fromEntries(['handR', 'thighR'].map((b) => { const back = rig.rot[b].clone().invert(); return [b, { at: gun.pos.clone().sub(rig.pos[b]).applyQuaternion(back).toArray(), turn: back.multiply(gun.quat).toArray(), out: gun.out }]; }));
}

/** Two steps, one with each foot, once everything has settled into it. The feet decide the clock, so they never slide. */
function cycle({ forward = 0, right = 0, speed, sprint, sneak, aim = 0, block = 0, ...who }, rule) {
  const s = new Solo(who), { f } = s, far = Math.hypot(forward, right), length = 2 * (0.8 + speed * 0.16) / speed, n = pictures(length), dt = length / n;
  s.go(forward / far * speed, right / far * speed); Object.assign(f, { sprinting: !!sprint, crouch: sneak ? 1 : 0, aim }); f.fists.block = block;
  f.stride = 1e-6; // a foot lands at exactly a quarter of the loop: just after a picture, never on it
  for (let i = 0; i < n * Math.ceil(4 / length); i++) s.step(dt);
  const frames = [look(s.model.animator, f.pos, 0)];
  for (let i = 0; i < n; i++) { s.step(dt); frames.push(s.look()); }
  return { length, loop: true, clock: 'stride', speed, people: [frames], spots: s.gunSpots, rule };
}

/** How different two moments look, in radians and metres together. */
function apart(a, b) {
  let sum = 0; for (let k = 0; k < HIPS; k += 4) sum += Math.acos(Math.min(1, Math.abs(a[k] * b[k] + a[k + 1] * b[k + 1] + a[k + 2] * b[k + 2] + a[k + 3] * b[k + 3]))) * 2;
  return sum + 10 * Math.hypot(a[HIPS] - b[HIPS], a[HIPS + 1] - b[HIPS + 1], a[HIPS + 2] - b[HIPS + 2]);
}
function between(a, b, k) {
  const at = new Float64Array(WIDE);
  for (let i = 0; i < HIPS; i += 4) {
    const way = a[i] * b[i] + a[i + 1] * b[i + 1] + a[i + 2] * b[i + 2] + a[i + 3] * b[i + 3] < 0 ? -1 : 1; let long = 0;
    for (let j = 0; j < 4; j++) { at[i + j] = a[i + j] + (way * b[i + j] - a[i + j]) * k; long += at[i + j] ** 2; }
    for (let j = 0; j < 4; j++) at[i + j] /= Math.sqrt(long);
  }
  for (let i = HIPS; i < WIDE; i++) at[i] = a[i] + (b[i] - a[i]) * k;
  return at;
}
/** Breathing, swaying and looking around never repeat exactly. Finds where they nearly do, and melts the end into the start. */
function endless(s, from, to, melt, rule, more = {}) {
  const rate = 60, n = Math.ceil((to + melt) * rate), x = melt * rate, all = []; s.still = false;
  for (let i = 0; i <= n; i++) { all.push(s.look()); s.step(1 / rate); }
  let best = Infinity, N = 0;
  for (let c = Math.ceil(from * rate / 24) * 24; c <= to * rate; c += 24) { let sum = 0; for (let i = 0; i <= x; i += 6) sum += apart(all[i], all[c + i]); if (sum < best) { best = sum; N = c; } }
  const frames = Array.from({ length: N }, (_, i) => (i < x ? between(all[N + i], all[i], smooth(i / x)) : all[i])); frames.push(frames[0].slice());
  return { length: N / rate, loop: true, people: [frames], spots: s.gunSpots, rule, ...more };
}

const made = new Map();
const add = (name, move) => { if (made.has(name)) throw new Error(`${name} twice`); made.set(name, { name, ...move }); };
const WAYS = { f: [1, 0], fr: [1, 1], r: [0, 1], br: [-1, 1], b: [-1, 0], bl: [-1, -1], l: [0, -1], fl: [1, -1] };

// ---- 1. One person ----
function alone() {
  const loose = M.emptyHandedBonus;
  add('stand', endless(new Solo().run(2), 14, 26, 2, 'grounded, not moving, empty hands down'));
  add('pistol_stand', endless(new Solo({ gun: true }).run(2), 14, 26, 2, 'grounded, not moving, pistol up, aim 0'));
  const breath = 2 * PI / 1.9, breathing = (s, rule) => { s.still = false; return s.record(breath, undefined, { loop: true, rule }); };
  const set = (who, state) => { const s = new Solo(who); Object.assign(s.f, state); return s.run(2); };
  add('sneak', breathing(set({}, { crouch: 1 }), 'crouch 1, not moving, empty hands'));
  add('pistol_sneak', breathing(set({ gun: true }, { crouch: 1 }), 'crouch 1, not moving, pistol up'));
  add('pistol_aim', endless(set({ gun: true }, { aim: 1 }), 14, 26, 2, 'aim 1, not moving'));
  for (const [way, [forward, right]] of Object.entries(WAYS)) {
    const go = { forward, right };
    add(`run_${way}`, cycle({ ...go, speed: M.runSpeed * loose }, 'grounded, running, empty hands down'));
    add(`pistol_run_${way}`, cycle({ ...go, speed: M.runSpeed, gun: true }, 'grounded, running, pistol up'));
    add(`pistol_aim_${way}`, cycle({ ...go, speed: M.aimingSpeed, gun: true, aim: 1 }, 'aim 1, moving'));
    add(`sneak_${way}`, cycle({ ...go, speed: M.crouchSpeed * loose, sneak: true }, 'crouch 1, moving, empty hands'));
    add(`pistol_sneak_${way}`, cycle({ ...go, speed: M.crouchSpeed, sneak: true, gun: true }, 'crouch 1, moving, pistol up'));
    add(`guard_${way}`, cycle({ ...go, speed: M.runSpeed * loose, hands: true }, 'fists.up > 0, moving'));
    add(`block_${way}`, cycle({ ...go, speed: CONFIG.fists.blockSpeed * loose, hands: true, block: 1 }, 'fists.block 1, moving'));
    if (forward > 0) { add(`sprint_${way}`, cycle({ ...go, speed: M.sprintSpeed * loose, sprint: true }, 'sprinting, empty hands')); add(`pistol_sprint_${way}`, cycle({ ...go, speed: M.sprintSpeed, sprint: true, gun: true }, 'sprinting, pistol out')); }
  }
  // In the air. The jump goes on falling after the 0.65 s a jump on flat ground takes.
  const up = Math.sqrt(2 * M.gravity * M.jumpHeight);
  for (const gun of [false, true]) for (const run of [0, M.runSpeed * (gun ? 1 : loose)]) {
    const s = new Solo({ gun }).go(run).run(run ? 4 : 1), { f } = s, name = `${gun ? 'pistol_' : ''}${run ? 'run_' : ''}`; f.stride = 0;
    if (run) { const T = 2 * (0.8 + run * 0.16) / run; for (let i = 0; i < 120; i++) s.step(T / 120); }
    const fly = (t) => { f.grounded = false; f.vel.y = up - M.gravity * t; };
    add(`${name}jump`, s.record(0.8, (t) => t && fly(t), { rule: `not grounded, after a jump${run ? ' while running' : ''}; hold the last moment if it takes longer` }));
    const l = new Solo({ gun }).go(run).run(run ? 4 : 1); for (let t = 0; t < 2 * up / M.gravity; t += 1 / 120) { Object.assign(l.f, { grounded: false }); l.f.vel.y = up - M.gravity * t; l.step(1 / 120); }
    if (!run) add(`${name}land`, l.record(0.6, () => { l.f.grounded = true; l.f.vel.y = 0; }, { rule: 'landed from a jump, not moving' }));
  }
  const hard = new Solo().run(1); for (let t = 0; t < 0.8; t += 1 / 120) { hard.f.grounded = false; hard.f.vel.y = -M.gravity * t; hard.step(1 / 120); }
  add('land_hard', hard.record(0.8, () => { hard.f.grounded = true; hard.f.vel.y = 0; }, { rule: 'landed from 3 m or more, not moving' }));
  for (const gun of [false, true]) { // from the top speed of a slide to where it ends
    const s = new Solo({ gun }).go(M.sprintSpeed), { f } = s; f.sprinting = true; s.run(3); f.sprinting = false; f.sliding = true;
    add(gun ? 'pistol_slide' : 'slide', s.record(1.25, (t) => { f.crouch = clamp(t / M.crouchTime, 0, 1); s.go(Math.max(M.slideEndSpeed, M.slideMaxSpeed - M.slideFriction * t)); }, { rule: 'sliding, seconds since it began' }));
  }

  // Down, and up again. `settle`: back on the feet until everything is still.
  const wait = CONFIG.bot.respawnDelay, up1 = 1.05;
  const fall = new Solo().run(1);
  add('fall', fall.record(1.05, (t) => { Object.assign(fall.f, { down: true, downTime: t }); }, { next: 'lie', rule: 'down, t = downTime' }));
  const lie = new Solo(); Object.assign(lie.f, { down: true, downTime: 1.2 }); lie.run(2); add('lie', breathing(lie, 'down, after fall'));
  const rise = new Solo(); Object.assign(rise.f, { down: true, downTime: 1.2 }); rise.run(2);
  add('get_up', rise.record(1.4, (t) => { Object.assign(rise.f, { down: t < up1, downTime: wait - up1 + t }); }, { next: 'stand', stands: up1, rule: 'down and respawnDelay - downTime < 1.05, t counts from there; on the feet at 1.05' }));
  for (const at of ['elbow', 'shoulder']) for (const arm of ['R', 'L']) {
    const s = new Solo(); Object.assign(s.f, { down: true, downTime: 0, broken: { arm, at } }); s.run(1);
    add(`broken_${at}_${arm}`, s.record(wait - up1, (t) => { s.f.downTime = Math.min(t, wait - up1 - 1e-4); }, { next: 'get_up', rule: `down with broken = { arm = "${arm}", at = "${at}" }, t = downTime` }));
  }

  // A hit from a bullet. They add to any pose: read.add.
  const hits = { front: [{ x: 0, z: 1 }, 0], back: [{ x: 0, z: -1 }, 0], left: [{ x: 1, z: 0 }, 0], right: [{ x: -1, z: 0 }, 0], front_R: [{ x: 0, z: 1 }, 1], front_L: [{ x: 0, z: 1 }, -1] };
  for (const [name, [push, spin]] of Object.entries(hits)) { const s = new Solo().run(1); add(`hit_${name}`, s.record(0.8, (t, dt) => { if (t && t <= dt) s.model.animator.hit(1, push, spin); }, { adds: true, rule: 'healthHit or shieldHit; strength 1 (body shot 0.8, head 1.2, shield 0.35, shield breaks 1.5)' })); }

  // The pistol.
  const pistol = (aim = 0) => { const s = new Solo({ gun: true }); s.f.aim = aim; return s.run(1); }, top = 1.45, tilt = (s, rule) => s.record(2 * top, (t) => { s.f.pitch = t - top; }, { first: true, clock: 'pitch', from: -top, rule });
  const aiming = pistol(); add('pistol_aiming', aiming.record(1, (t) => { aiming.f.aim = t; }, { first: true, clock: 'aim', rule: 'pistol up, t = f.aim' }));
  add('look', tilt(new Solo().run(1), 'empty hands, t = f.pitch + 1.45')); add('guard_look', tilt(new Solo({ hands: true }).run(1), 'hands up, t = f.pitch + 1.45'));
  add('pistol_look', tilt(pistol(), 'pistol up, aim 0, t = f.pitch + 1.45')); add('pistol_aim_look', tilt(pistol(1), 'aim 1, t = f.pitch + 1.45'));
  for (const [name, aim] of [['pistol_shot', 0], ['pistol_aim_shot', 1]]) { const s = pistol(aim); add(name, s.record(0.4, (t) => { s.f.weapon.sinceShot = t; }, { adds: true, first: true, rule: 't = weapon.sinceShot' })); }
  for (const empty of [false, true]) {
    const s = pistol(), w = s.f.weapon, g = CONFIG.guns?.pistol ?? {}, long = empty ? g.reloadEmptyTime ?? 2 : g.reloadTime ?? 1.5; w.reloadLength = long; w.reloadFromEmpty = empty;
    add(empty ? 'pistol_reload_empty' : 'pistol_reload', s.record(long, (t) => { w.reloading = Math.max(1e-6, long - t); }, { first: true, next: 'pistol_stand', rule: `weapon.reloading > 0${empty ? ' and weapon.reloadFromEmpty' : ''}, t = (1 - reloading / reloadLength) * ${long}` }));
  }
  const draw = new Solo().run(1); add('pistol_draw', draw.record(0.6, (t) => { if (t) draw.f.holstered = false; }, { next: 'pistol_stand', rule: 'not holstered, seconds since it began', gun: 'drawn' }));
  const away = pistol(); add('pistol_away', away.record(0.8, (t) => { if (t) away.f.holstered = true; }, { next: 'stand', rule: 'holstered, seconds since it began', gun: 'put away' }));

  // Dives by the real rules, with nobody there.
  const played = (keys, seconds, until, { gun = false, warm = 0.5, before = {} }, more) => {
    const m = createMatch(1, ['pistol']), f = m.player, model = new CharacterModel(PLAYER_LOOK, { guns: ['pistol'] }), frames = [], n = pictures(seconds);
    Object.assign(f.pos, { x: 7.5 }); f.prevPos.x = 7.5; Object.assign(m.bot.pos, { x: -7.5 }); f.holstered = !gun; f.holsterBlend = gun ? 0 : 1; f.yaw = f.bodyYaw = PI / 2;
    const step = (cmd) => { stepMatch(m, { ...emptyCommand(), yaw: PI / 2, ...cmd }); model.setGuns(f.guns.map((g) => g.id)); model.animator.striker.bounce = 0; model.update(STEP, f, f.pos, f.bodyYaw, 0); };
    for (let t = 0; t < warm; t += STEP) step(before);
    for (let i = 0; i < 600 && !until(f); i++) step(keys);
    if (!until(f)) throw new Error(`${more.rule}: never happened`);
    for (let i = 0; i <= n; i++) { frames.push(look(model.animator, f.pos, f.bodyYaw)); step({}); }
    return { length: n * STEP, people: [frames], ...more };
  };
  const T = CONFIG.tackle, J = CONFIG.flyingTackle;
  add('dive', played({ tackle: true }, 1.2, (f) => f.tackle, {}, { rule: 'tackle, not flying, threw = false; t = tackle.t', missed: T.windup + T.time }));
  add('dive_threw', played({ tackle: true }, 1.4, (f) => f.tackle, { gun: true }, { rule: 'tackle, not flying, threw = true; t = tackle.t', missed: T.throwWindup + T.time }));
  const sprint = { forward: 1, sprint: true };
  add('leap', played({ ...sprint, tackle: true }, 0.4, (f) => f.tackle?.diving, { warm: 0.8, before: sprint }, { rule: 'tackle.flying and tackle.diving, t = tackle.flew' }));
  add('flop', played({ ...sprint, tackle: true }, 1.2, (f) => f.tackle?.missed, { warm: 0.8, before: sprint }, { next: 'stand', rule: 'tackle.flying and tackle.missed, t = tackle.t - tackle.landed', stands: J.recover }));
}

// ---- 2. Two people ----
/** The web game works these out from the time alone, so any moment can be asked for. */
function pairs(finer) {
  const two = [new CharacterModel(PLAYER_LOOK), new CharacterModel(PLAYER_LOOK)], pair = new Pair(two[0].animator, two[1].animator, GAP);
  const both = (name, length, ask, more) => {
    const n = (more.clock === 'strain' ? 48 : pictures(length)) * finer, people = [[], []];
    for (let i = 0; i <= n; i++) { 
      const { move, t, roll } = ask(length * (more.loop && i === n ? 0 : i / n)); let now = null;
      // Hands hold on to arms that move too, so pose it again until nothing changes any more.
      for (let k = 0, moved = 1; k < 24 && moved > 0.0005; k++) { pair.pose(move, t, null, null, roll ?? null, more.hide ?? null); const next = two.map((m) => look(m.animator)); moved = k > 1 ? Math.max(...next.map((f, p) => f.reduce((most, v, j) => Math.max(most, Math.abs(v - now[p][j])), 0))) : 1; now = next; }
      now.forEach((f, k) => people[k].push(f));
    }
    add(name, { length, people, ...more });
  };
  const timed = (name, move, line, more) => both(name, line.ground ?? line.end, (t) => ({ move, t: t + (more.shot ?? 0) }), { clock: 'grapple', ...more });
  timed('takedown', PLAYED.takedown, TIMELINE.takedown, { shot: SHOT, melt: 0.2, impact: TIMELINE.takedown.impact, next: 'ground_guard', rule: 'grapple.move = "takedown", t = grapple.clock' });
  timed('sprawl', PLAYED.sprawl, { end: TIMELINE.sprawl.end }, { shot: SHOT, melt: 0.14, impact: TIMELINE.sprawl.impact, rule: 'grapple.move = "sprawl", t = grapple.clock' });
  timed('spear', SPEAR, TIMELINE.spear, { melt: 0.12, impact: TIMELINE.spear.impact, next: 'ground_guard', rule: 'grapple.move = "spear" (flying tackle), t = grapple.clock' });
  timed('seoi', SEOI, TIMELINE.seoi, { melt: 0.24, impact: TIMELINE.seoi.impact, rule: 'grapple.move = "seoi" (shoulder throw; b throws a), t = grapple.clock' });
  timed('guillotine', PLAYED.guillotine, TIMELINE.guillotine, { melt: 0.14, impact: TIMELINE.guillotine.impact, next: 'ground_guillotine_choke', rule: 'grapple.move = "guillotine", t = grapple.clock' });
  for (const name of ['osoto', 'uchi', 'suplex']) both(name, TIMELINE[name].ground, (t) => thrownMove({ move: name, side: 1, clock: t }), { clock: 'grapple', melt: 0.14, impact: TIMELINE[name].impact, rule: `grapple.move = "${name}", t = grapple.clock, mirror when grapple.side < 0` });

  const G = CONFIG.ground, hands = [['R', 1], ['L', 0]], ways = [['R', 1], ['L', -1]], MELT = 0.17;
  const ground = (name, length, at, act, { state = {}, ...more }) => both(`ground_${name}`, length, (t) => groundMove({ at, side: 1, ...state, ...(more.escape && { escape: { dir: more.escape, t } }), act: { ...act, t: more.escape ? 0 : t } }), { melt: MELT, clock: 'act', ...more });
  const say = (kind, at) => `ground.act.kind = "${kind}" from ${at}, t = act.t`;
  for (const at of Object.keys(G.positions)) {
    ground(at, IDLE, at, { kind: 'idle' }, { loop: true, rule: say('idle', at) });
    for (const [tag, hand] of hands) ground(`${at}_hit_${tag}`, G.positions[at].strike.time, at, { kind: 'strike' }, { state: { hand }, impact: G.positions[at].strike.hit, next: `ground_${at}`, rule: `${say('strike', at)}, ground.hand = ${hand}` });
    ground(`${at}_stand`, G.positions[at].standTime ?? G.standTime, at, { kind: 'stand', from: at }, { rule: say('stand', at) });
    if (G.holdSetUp[at]) ground(`${at}_stand_broken`, G.positions[at].standTime ?? G.standTime, at, { kind: 'stand', from: at }, { state: { snapped: true }, rule: `${say('stand', at)}, ground.snapped` });
    for (const [tag, dir] of ways) {
      ground(`${at}_shrimp_${tag}`, 1.2, at, { kind: 'idle' }, { clock: 'escape', rule: `ground.escape (not out of a hold) in ${at}, t = escape.t, escape.dir ${dir}`, escape: dir });
      if (at !== 'guard') ground(`${at}_lose_${tag}`, G.loseTime, at, { kind: 'lose', from: at, dir }, { next: 'ground_guard', rule: `${say('lose', at)}, act.dir ${dir}` });
    }
    if (!G.holdSetUp[at]) continue;
    const setUp = G.holdSetUp[at], most = setUp - 1e-6;
    if (at === 'darce') for (const [tag, travel] of ways) both(`ground_darce_hold_${tag}`, setUp, (t) => groundMove({ at, side: 1, act: { kind: 'hold', t: Math.min(t, most), strain: 0, travel } }), { clock: 'act', melt: MELT, next: 'ground_darce_squeeze', rule: `${say('hold', at)}, act.travel ${travel > 0 ? '> 0' : '< 0'}` });
    else both(`ground_${at}_hold`, setUp, (t) => groundMove({ at, side: 1, act: { kind: 'hold', t: Math.min(t, most), strain: 0 } }), { clock: 'act', melt: MELT, next: `ground_${at}_squeeze`, rule: say('hold', at) });
    both(`ground_${at}_squeeze`, 1, (t) => squeezed(at, t), { clock: 'strain', melt: MELT, rule: `hold in ${at} after its set-up of ${setUp} s; t = strain * 0.94 + 0.06 * (0.5 - 0.5 * cos(beats * 2 pi)), beats = (act.t - ${setUp}) / 0.5` });
    ground(`${at}_snap`, G.snap.time, at, { kind: 'snap', strain: 1 }, { impact: G.snap.hit, next: `ground_${at}_stand_broken`, rule: say('snap', at) });
    for (const [tag, dir] of ways) ground(`${at}_hold_shrimp_${tag}`, 1.2, at, { kind: 'hold' }, { clock: 'escape', escape: dir, rule: `ground.escape out of a hold in ${at}, t = escape.t, escape.dir ${dir}` });
  }
  for (const [from, to] of [['guard', 'side'], ['side', 'knee'], ['knee', 'mount'], ['mount', 'back'], ['north', 'side'], ['darce', 'side']]) ground(`${from}_to_${to}`, G.moveUpTime[to], from, { kind: 'advance', from, to }, { next: `ground_${to}`, rule: say('advance', from) });
  ground('knee_to_side', G.downTime, 'knee', { kind: 'retreat', from: 'knee', to: 'side' }, { next: 'ground_side', rule: say('retreat', 'knee') });
  for (const at of ['guard', 'mount', 'side', 'knee', 'guillotine']) for (const [tag, dir] of ways) {
    if ((at === 'side' || at === 'knee') && dir > 0) continue; // next to them it only goes one way
    ground(`${at}_reverse_${tag}`, G.reversal.time, at, { kind: 'reverse', from: at, dir, time: G.reversal.time }, { swaps: true, rule: `${say('reverse', at)}, act.dir ${dir}; afterwards a and b have changed places` });
  }
  ground('drop', G.moveUpTime.north, 'north', { kind: 'drop', to: 'north' }, { next: 'ground_north', rule: say('drop', 'the shoulder throw') });
  for (const at of ['guard', 'side']) ground(`pounce_${at}`, G.jumpOnTime, at, { kind: 'pounce', to: at }, { melt: 0.2, next: `ground_${at}`, rule: `ground.act.kind = "pounce", ground.at = "${at}", t = act.t` });
  ground('settle', CONFIG.throws.settleTime, 'darce', { kind: 'settle', from: 'suplexed', to: 'darce' }, { next: 'ground_darce', rule: 'ground.act.kind = "settle" and act.from = "suplexed", t = act.t' });
  ground('suplex', G.suplex.time, 'back', { kind: 'suplex' }, { impact: G.suplex.hit, next: 'ground_settle_back', rule: say('suplex', 'back') });
  ground('settle_back', G.moveUpTime.darce, 'darce', { kind: 'settle', to: 'darce' }, { next: 'ground_darce', rule: 'ground.act.kind = "settle" without act.from, t = act.t' });
  ground('block', G.block.sweep, 'knee', { kind: 'block' }, { rule: say('block', 'knee') });
  ground('through', G.block.throughTime, 'knee', { kind: 'through', from: 'knee', to: 'mount' }, { next: 'ground_mount', rule: say('through', 'knee') });
  ground('stuffed', G.block.stuffedTime, 'side', { kind: 'stuffed' }, { next: 'ground_side', rule: say('stuffed', 'side') });
  ground('off', G.throwOffTime, 'guard', { kind: 'off' }, { rule: say('off', 'guard') });
  both('ground_guillotine_choke', 1, (t) => ({ ...groundMove({ at: 'guillotine', side: 1, act: { kind: 'choke', t: 0, strain: 0 } }), t }), { clock: 'strain', melt: MELT, rule: 'ground.act.kind = "choke"; t = strain * 0.9 + (squeezing and 0.1 * (0.5 - 0.5 * cos(held / 0.5 * 2 pi)) or 0), at most 1' });
  ground('guillotine_choked', G.snap.time, 'guillotine', { kind: 'snap', strain: 1 }, { impact: G.snap.hit, rule: say('snap', 'guillotine') });
  for (const [tag, dir] of ways) ground(`guillotine_shrimp_${tag}`, 1.2, 'guillotine', { kind: 'choke', strain: 0 }, { clock: 'escape', escape: dir, rule: `ground.escape in the guillotine, t = escape.t, escape.dir ${dir}` });

  const C = CONFIG.clinch, S = C.strikes, clinch = (name, length, act, more) => both(name, length, (t) => clinchMove({ hand: more.hand ?? 1, act: { ...act, t } }), { clock: 'act', melt: 0.1, ...more }), held = (kind) => `clinch.act.kind = "${kind}", t = act.t`;
  clinch('clinch', 2.2, { kind: 'idle' }, { loop: true, rule: held('idle') });
  for (const [tag, hand] of hands) for (const kind of ['short', 'answer']) clinch(`clinch_${kind}_${tag}`, S[kind].time, { kind }, { hand, impact: S[kind].hit, next: 'clinch', rule: `${held(kind)}, clinch.hand = ${hand}` });
  clinch('clinch_knee', S.knee.time, { kind: 'knee' }, { impact: S.knee.hit, next: 'clinch', rule: held('knee') });
  clinch('clinch_out', C.breakTime, { kind: 'break', thrown: true }, { rule: `${held('break')}, act.thrown` }); clinch('clinch_loose', C.breakTime, { kind: 'break' }, { rule: `${held('break')}, not act.thrown` });
  for (const [name, { load: time }] of Object.entries(CONFIG.throws.list)) {
    clinch(`clinch_load_${name}`, time, { kind: 'throw', name, time }, { next: name, rule: `clinch.act.kind = "throw", act.name = "${name}", t = act.t / act.time * ${time}` });
    clinch(`clinch_stuffed_${name}`, CONFIG.throws.stuffedTime, { kind: 'stuffed', name }, { rule: `clinch.act.kind = "stuffed", act.name = "${name}", t = act.t` });
  }
  // Covering up: only b's head and arms count. read.arms puts them on top of any other move.
  for (const at of ['guard', 'side', 'knee', 'mount', 'back', 'north', 'darce']) both(`cover_${at}`, 0.2, () => groundMove({ at, side: 1, act: { kind: 'idle', t: 0 } }), { clock: 'cover', hide: { k: 1, keys: HIDE }, rule: `b hides: ground.cover in ${at}` });
  both('cover_clinch', 0.2, () => clinchMove({ hand: 1, act: { kind: 'idle', t: 0 } }), { clock: 'cover', hide: { k: 1, keys: HIDE }, rule: 'b hides: clinch.cover' });
}
const squeezed = (at, t) => { const s = groundMove({ at, side: 1, act: { kind: 'hold', t: CONFIG.ground.holdSetUp[at], strain: 0, ...(at === 'darce' && { travel: 1 }) } }); return { ...s, t, roll: null }; };

// ---- 3. Striking ----
function striking() {
  const F = CONFIG.fists, up = () => new Solo({ hands: true }).run(2), beat = 2 / 1.9;
  const bounce = (s, rule) => { const N = pictures(beat), dt = beat / N, { striker } = s.model.animator; for (let i = 0; i < N * 3; i++) { bob(s, striker, dt); } const frames = [s.look()]; for (let i = 0; i < N; i++) { bob(s, striker, dt); frames.push(s.look()); } return { length: beat, loop: true, people: [frames], rule }; };
  const bob = (s, striker, dt) => { striker.bounce = s.b ?? 0; s.model.update(dt, s.f, s.f.pos, 0, 0); s.b = striker.bounce; };
  add('guard', bounce(up(), 'fists.up > 0, not moving'));
  const shut = up(); shut.f.fists.block = 1; shut.run(1); add('block', bounce(shut, 'fists.block 1, not moving'));
  const cover = up(); add('block_up', cover.record(0.4, (t) => { cover.f.fists.block = clamp(t / F.blockTime, 0, 1); }, { next: 'block', rule: 'fists.block going up, seconds since it began' }));
  const lower = up(); lower.f.fists.block = 1; lower.run(1); add('block_down', lower.record(0.4, (t) => { lower.f.fists.block = clamp(1 - t / F.blockTime, 0, 1); }, { next: 'guard', rule: 'fists.block going down' }));
  for (const name of ['left', 'right', 'back', 'duck']) {
    const s = up(), { fists } = s.f; fists.block = 1; s.run(1);
    add(`slip_${name}`, s.record(0.6, (t) => { fists.slip = t < F.slipTime ? { dir: { left: -1, right: 1 }[name] ?? 0, t, name } : null; }, { next: 'block', rule: `fists.slip.name = "${name}", t = slip.t; over at ${F.slipTime}` }));
  }
  const parry = up(); parry.f.fists.block = 1; parry.run(1); add('parry', parry.record(0.5, (t, dt) => { if (t && t <= dt) parry.model.animator.striker.onParry(); }, { adds: true, rule: 'parry event' }));
  const dizzy = up(); dizzy.f.fists.stun = 2; dizzy.run(2); add('dazed', endless(dizzy, 6, 16, 1, 'fists.stun > 0'));
  const tired = up(); tired.f.exhausted = true; tired.run(3); add('tired', endless(tired, 4, 12, 1, 'exhausted, hands up'));
  const reach = up(); add('reach', reach.record(0.8, (t) => { reach.f.fists.reach = t < CONFIG.clinch.time ? t : null; }, { rule: 'fists.reach ~= nil, t = fists.reach' }));
  const drop = new Solo().run(1); add('guard_up', drop.record(0.5, (t) => { drop.f.fists.up = t ? 3 : 0; }, { next: 'guard', rule: 'fists.up just became > 0' }));

  for (const [fell, line, side] of [['straight', 'straight', 1], ['round_R', 'round', 1], ['round_L', 'round', -1]]) {
    const s = up(), { f } = s, all = F.floorTime + 1.05;
    add(`knocked_${fell}`, s.record(all + 0.25, (t) => { if (!t) return; f.fists.up = 0; f.fists.floored = t < all; f.fists.fell = { line, side }; f.riseTime = all; f.rising = Math.max(0, all - t); }, { stands: all, next: 'stand', rule: `rising > 0 and fists.floored, fell.line = "${line}"${line === 'round' ? `, fell.side ${side}` : ''}; t = riseTime - rising` }));
  }
  const hurts = [['head', 'straight'], ['head', 'round'], ['head', 'rising'], ['body', 'straight'], ['body', 'round'], ['body', 'rising'], ['legs', 'round'], ['head', 'straight', true], ['head', 'round', true], ['body', 'round', true]];
  for (const [part, line, blocked] of hurts) for (const [tag, side] of [['R', 1], ['L', -1]]) {
    const s = up(), { fists } = s.f, time = 0.68; if (blocked) { fists.block = 1; s.run(1); }
    add(`hurt_${part}_${line}${blocked ? '_blocked' : ''}_${tag}`, s.record(0.8, (t) => { fists.hurt = t <= time ? { t, time, part, line, side, power: 1, blocked: !!blocked, dir: { x: 0, z: 1 }, stage: 0 } : null; }, { first: true, adds: true, ends: time, rule: `fists.hurt: part ${part}, line ${line}, side ${side}${blocked ? ', blocked' : ''}; t = hurt.t / hurt.time * ${time}, amount = hurt.power` }));
  }

  // Strikes, thrown by the real rules at someone who stands there.
  const COMBO = { rest: 0.25, hand: 'R' }, LOW = -0.36;
  const list = {
    jab_L: { press: { fire: true } }, cross_R: { press: { fire: true }, setup: { rest: 0.25, next: 1, hand: 'L' } },
    hook_L: { press: { fire: true, right: -1 } }, hook_R: { press: { fire: true, right: 1 } },
    uppercut_R: { press: { fire: true, forward: -1 } }, uppercut_L: { press: { fire: true, forward: -1 }, setup: COMBO },
    overhand_R: { press: { fire: true, forward: 1 } }, overhand_L: { press: { fire: true, forward: 1 }, setup: COMBO },
    middle_R: { press: { kick: true } }, middle_L: { press: { kick: true, right: -1 } }, push_R: { press: { kick: true, forward: 1 } }, push_L: { press: { kick: true, forward: 1, right: -1 } },
    low_R: { press: { kick: true }, pitch: LOW }, low_L: { press: { kick: true, right: -1 }, pitch: LOW }, knee_R: { press: { kick: true }, far: 0.8 },
  };
  for (const name of ['jab_L', 'cross_R', 'hook_L', 'hook_R', 'uppercut_R', 'uppercut_L', 'overhand_R', 'overhand_L']) list[`${name}_body`] = { ...list[name], pitch: LOW };
  for (const name of ['cross_R', 'hook_L', 'hook_R', 'uppercut_R', 'uppercut_L', 'overhand_R', 'overhand_L', 'low_R', 'low_L']) list[`${name}_heavy`] = { ...list[name], hold: 0.7 };
  list.high_R_heavy = { ...list.middle_R, hold: 0.7 }; list.high_L_heavy = { ...list.middle_L, hold: 0.7 }; list.high_R = { ...list.middle_R, hold: 0.24 }; list.high_L = { ...list.middle_L, hold: 0.24 };
  for (const [name, far] of [['superman', 2.2], ['flyknee', 2], ['backfist', 1.3], ['backkick', 1.5]]) list[`${name}_R`] = { press: { special: name }, far };
  for (const [name, how] of Object.entries(list)) add(name, bout(name, how));
}
function bout(name, { press, setup = {}, far = 1.15, hold = 0, pitch = -0.04 }) {
  const m = createMatch(1, ['pistol']), { player: p, bot: b } = m, models = { player: new CharacterModel(PLAYER_LOOK), bot: new CharacterModel(DUMMY_LOOK) }, frames = [];
  for (const k in models) models[k].animator.others = (id) => models[id].animator;
  for (const f of [p, b]) { Object.assign(f, { holstered: true, holsterBlend: 1, health: 1000, shield: 0 }); f.fists.up = 3; }
  Object.assign(p.pos, { x: 6, y: 0, z: 6 + far }); Object.assign(b.pos, { x: 6, y: 0, z: 6 }); p.yaw = p.bodyYaw = 0; b.yaw = b.bodyYaw = PI; Object.assign(p.fists, { rest: 9, next: 1, hand: 'L' });
  const draw = () => { for (const f of [p, b]) { const w = models[f.id]; w.animator.striker.bounce = 0; w.update(STEP, f, f.pos, f.bodyYaw, 0); } };
  for (let i = 0; i < 90; i++) { stepMatch(m, { ...emptyCommand(), yaw: 0 }); b.fists.up = p.fists.up = 3; draw(); }
  Object.assign(p.pos, { x: 6, y: 0, z: 6 + far }); Object.assign(p.fists, { rest: 9, next: 1, hand: 'L' }, setup); frames.push(look(models.player.animator, p.pos, p.bodyYaw));
  const at = {}; let done = 0, strike;
  for (let i = 0; i < 600 && !(done && frames.length - 1 >= done + 18 && (frames.length - 1) % 24 === 0); i++) {
    stepMatch(m, { ...emptyCommand(), yaw: p.yaw, pitch, ...(i < 2 || i * STEP < hold ? { ...press, ...(i < 2 ? {} : { forward: 0, right: 0 }) } : {}) }); draw(); frames.push(look(models.player.animator, p.pos, p.bodyYaw));
    const s = p.fists, t = (frames.length - 1) * STEP;
    if (s.punch >= 0) { strike = `${s.strike}_${s.hand}`; at[s.stage] ??= t - s.t; if (s.charge >= 1) at.full ??= t; } else if (at.load !== undefined && !done) { done = frames.length - 1; at.over = t; }
  }
  if (!name.startsWith(strike) || at.back === undefined) throw new Error(`${name}: threw ${strike}`);
  const r = (v) => +v.toFixed(4), kind = CONFIG.strikes[strike.slice(0, -2)], part = name.includes('_body') ? 'body' : kind.aim ?? 'head';
  return { length: (frames.length - 1) * STEP, people: [frames], clock: 'strike', stage: { load: r(at.load), drive: r(at.drive), back: r(at.back), over: r(at.over), ...(at.full ? { full: r(at.full) } : {}) }, next: 'guard',
    rule: `fists.strike = "${strike.slice(0, -2)}", fists.hand = "${strike.slice(-1)}", fists.aim = "${part}"${name.endsWith('heavy') ? ', charge or power > 0.5' : ''}` };
}

/** Every move, fresh from the web game: a map from name to { length, loop, people: [[moments of a], [moments of b]], ... }. */
export function record(finer = 1) { made.clear(); alone(); pairs(finer); striking(); return made; }
/** The same on the other side, straight from the web game: to check that mirroring is right. */
export function otherSide() {
  const two = [new CharacterModel(PLAYER_LOOK), new CharacterModel(PLAYER_LOOK)], pair = new Pair(two[0].animator, two[1].animator, GAP), G = CONFIG.ground, out = [];
  const see = (name, t, { move, t: at, roll }) => { for (let k = 0; k < 8; k++) pair.pose(move, at, null, null, roll ?? null); out.push({ name, t, people: two.map((m) => look(m.animator)) }); };
  for (const at of ['side', 'knee', 'mount', 'back']) { see(`ground_${at}`, 1.1, groundMove({ at, side: -1, act: { kind: 'idle', t: 1.1 } })); see(`ground_${at}_snap`, 0.5, groundMove({ at, side: -1, act: { kind: 'snap', t: 0.5, strain: 1 } })); see(`ground_${at}_lose_R`, 0.7, groundMove({ at, side: -1, act: { kind: 'lose', from: at, t: 0.7, dir: -1 } })); }
  see('ground_side_reverse_L', 0.6, groundMove({ at: 'side', side: -1, act: { kind: 'reverse', from: 'side', dir: 1, t: 0.6, time: G.reversal.time } })); see('ground_mount_hit_R', 0.2, groundMove({ at: 'mount', side: -1, hand: 1, act: { kind: 'strike', t: 0.2 } }));
  for (const name of ['osoto', 'uchi']) see(name, 0.9, thrownMove({ move: name, side: -1, clock: 0.9 }));
  return out;
}

// ---- Packing ----
// Each bone has its own track with as few moments as it needs. Whole numbers are written in
// base 91 with the characters from # to ~, without the backslash.
const BASE = 91, letters = Array.from({ length: BASE }, (_, i) => String.fromCharCode(i + 35 + (i + 35 >= 92 ? 1 : 0)));
export const word = (n, size) => { let s = ''; for (let i = 0; i < size; i++) { s = letters[n % BASE] + s; n = Math.floor(n / BASE); } if (n) throw new Error('number too big'); return s; };
export const LEVELS = 5215, HALF = Math.SQRT1_2, STEPS = 8280, GRID = 1e-5, MIDDLE = 376785;
const TURN = 0, HINGE = 1, HALFWAY = 2, PLACE = 3, AMOUNT = 4;

const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3], angle = (a, b) => 2 * Math.acos(Math.min(1, Math.abs(dot(a, b))));
/** A turn as a number: which of the four is largest, and the other three. */
export function packTurn(q) {
  let big = 0; for (let i = 1; i < 4; i++) if (Math.abs(q[i]) > Math.abs(q[big])) big = i;
  const sign = q[big] < 0 ? -1 : 1; let n = big; const back = [0, 0, 0, 0]; let sum = 0;
  for (let i = 0; i < 4; i++) if (i !== big) { const v = clamp(Math.round((sign * q[i] / HALF + 1) / 2 * (LEVELS - 1)), 0, LEVELS - 1); n = n * LEVELS + v; back[i] = (v / (LEVELS - 1) * 2 - 1) * HALF; sum += back[i] ** 2; }
  back[big] = Math.sqrt(Math.max(0, 1 - sum)); return [word(n, 6), back];
}
const mixTurn = (a, b, k) => { const way = dot(a, b) < 0 ? -1 : 1, q = a.map((v, i) => v + (way * b[i] - v) * k), long = Math.hypot(...q); return q.map((v) => v / long); };
const hinge = (axis, half) => { const s = Math.sin(half); return [axis[0] * s, axis[1] * s, axis[2] * s, Math.cos(half)]; };

/** As few moments as possible from which everything in between is still right. Each is written as how many
 *  pictures after the one before, then its value. */
function thin(count, make, error, allowed) {
  const n = count - 1, keys = new Map(), key = (i) => { if (!keys.has(i)) keys.set(i, make(i)); return keys.get(i); };
  let text = word(0, 1) + key(0)[0], used = 1;
  for (let i = 1; i <= n && used === 1; i++) if (error(key(0)[1], key(0)[1], 0, i) > allowed) used = 0;
  if (used) return { used, text }; // never moves
  used = 1;
  for (let from = 0; from < n;) {
    let to = from + 1;
    for (let next = from + 1, missed = 0; next <= Math.min(n, from + BASE - 1) && missed < 8; next++) {
      let ok = true; for (let i = from + 1; i < next && ok; i++) ok = error(key(from)[1], key(next)[1], (i - from) / (next - from), i) <= allowed;
      if (ok) { to = next; missed = 0; } else missed++;
    }
    text += word(to - from, 1) + key(to)[0]; used++; from = to;
  }
  return { used, text };
}
const RAD = Math.PI / 180;
// How far a turn may be off, in radians. Whatever carries a foot or a hand far away is kept closer.
const ALLOWED = BONES.map(({ name }) => RAD * (/hips|spine|thigh|shin/.test(name) ? 0.13 : /chest|foot|clavicle|upperArm|foreArm/.test(name) ? 0.2 : 0.3)), SAME = 0.02 * RAD;
function packPerson(frames, strict = 1) {
  const count = frames.length; let text = word(count - 1, 2);
  const head = (bone, kind, m) => letters[bone] + letters[kind] + word(m, 2);
  BONES.forEach(({ name }, b) => {
    const q = frames.map((f) => Array.from(f.subarray(b * 4, b * 4 + 4))), allowed = ALLOWED[b] * strict;
    if (q.every((v) => angle(v, [0, 0, 0, 1]) < SAME)) return; // never moves: left out
    if (/elbow|knee/.test(name) && q.every((v, i) => { const p = frames[i].subarray(b * 4 - 4, b * 4), w = p[3] < 0 ? -1 : 1; return angle(v, norm([p[0] * w, p[1] * w, p[2] * w, p[3] * w + 1])) < SAME; })) { text += head(b, HALFWAY, 0); return; }
    let far = q[0]; for (const v of q) if (Math.hypot(v[0], v[1], v[2]) > Math.hypot(far[0], far[1], far[2])) far = v;
    const long = Math.hypot(far[0], far[1], far[2]), nums = [0, 1, 2].map((i) => Math.round((far[i] / long + 1) / 2 * STEPS)), axis = nums.map((v) => v / STEPS * 2 - 1), al = Math.hypot(...axis), unit = axis.map((v) => v / al);
    const halves = q.map((v) => { const h = Math.atan2(v[0] * unit[0] + v[1] * unit[1] + v[2] * unit[2], v[3]); return h > PI / 2 ? h - PI : h < -PI / 2 ? h + PI : h; });
    if (q.every((v, i) => angle(v, hinge(unit, halves[i])) < SAME * 2) && halves.every((h, i) => !i || Math.abs(h - halves[i - 1]) < 1)) {
      const { used, text: t } = thin(count, (i) => { const v = Math.round((halves[i] / PI + 0.5) * STEPS); return [word(v, 2), (v / STEPS - 0.5) * PI]; }, (a, c, k, i) => angle(q[i], hinge(unit, a + (c - a) * k)), allowed);
      text += head(b, HINGE, used) + nums.map((v) => word(v, 2)).join('') + t; return;
    }
    const { used, text: t } = thin(count, (i) => packTurn(q[i]), (a, c, k, i) => angle(q[i], mixTurn(a, c, k)), allowed);
    text += head(b, TURN, used) + t;
  });
  const place = thin(count, (i) => { const v = [0, 1, 2].map((j) => Math.round(frames[i][HIPS + j] / GRID) + MIDDLE); return [v.map((x) => word(x, 3)).join(''), v.map((x) => (x - MIDDLE) * GRID)]; }, (a, c, k, i) => Math.hypot(...a.map((v, j) => v + (c[j] - v) * k - frames[i][HIPS + j])), 0.0008 * strict);
  text += head(0, PLACE, place.used) + place.text;
  if (frames.some((f) => f[MAGAZINE] > 0.001)) { const a = thin(count, (i) => { const v = Math.round(clamp(frames[i][MAGAZINE] / 4, 0, 1) * STEPS); return [word(v, 2), v / STEPS * 4]; }, (x, y, k, i) => Math.abs(x + (y - x) * k - frames[i][MAGAZINE]), 0.01); text += head(0, AMOUNT, a.used) + a.text; }
  return text;
}
const norm = (q) => { const l = Math.hypot(...q); return q.map((v) => v / l); };

/** Reads packed text back at share u, as read.luau does. Used to check the packing here. */
export function unpack(text, u) {
  let at = 0; const take = (size) => { let n = 0; for (let i = 0; i < size; i++) { const c = text.charCodeAt(at++); n = n * BASE + (c > 92 ? c - 36 : c - 35); } return n; };
  const pose = new Float64Array(WIDE), x = u * take(2); for (let i = 3; i < HIPS; i += 4) pose[i] = 1;
  while (at < text.length) {
    const bone = take(1), kind = take(1), used = take(2), axis = kind === HINGE ? norm([take(2), take(2), take(2)].map((v) => v / STEPS * 2 - 1)) : null;
    if (kind === HALFWAY) { const p = pose.subarray(bone * 4 - 4, bone * 4), w = p[3] < 0 ? -1 : 1; pose.set(norm([p[0] * w, p[1] * w, p[2] * w, p[3] * w + 1]), bone * 4); continue; }
    const read = {
      [TURN]: () => { let n = take(6); const v = []; for (let i = 0; i < 3; i++) { v.unshift((n % LEVELS / (LEVELS - 1) * 2 - 1) * HALF); n = Math.floor(n / LEVELS); } v.splice(n, 0, Math.sqrt(Math.max(0, 1 - v[0] ** 2 - v[1] ** 2 - v[2] ** 2))); return v; },
      [HINGE]: () => [(take(2) / STEPS - 0.5) * PI], [PLACE]: () => [take(3), take(3), take(3)].map((v) => (v - MIDDLE) * GRID), [AMOUNT]: () => [take(2) / STEPS * 4],
    }[kind], keys = []; let time = 0;
    for (let i = 0; i < used; i++) { time += take(1); keys.push([time, read()]); }
    let i = 0; while (i < used - 2 && x > keys[i + 1][0]) i++;
    const [t0, a] = keys[i], [t1, c] = keys[i + 1] ?? keys[i], k = t1 > t0 ? clamp((x - t0) / (t1 - t0), 0, 1) : 0, mid = a.map((v, j) => v + (c[j] - v) * k);
    if (kind === TURN) pose.set(mixTurn(a, c, k), bone * 4); else if (kind === HINGE) pose.set(hinge(axis, mid[0]), bone * 4); else pose.set(mid, kind === PLACE ? HIPS : MAGAZINE);
  }
  return pose;
}

export const PARENT = BONES.map((b) => BONES.findIndex((p) => p.name === b.parent)), OFFSET = BONES.map((b) => (b.parent ? REST[b.name].clone().sub(REST[b.parent]).toArray() : [0, 0, 0]));
const times = (a, b) => [a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1], a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0], a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3], a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2]];
const spun = (q, v) => { const t = [2 * (q[1] * v[2] - q[2] * v[1]), 2 * (q[2] * v[0] - q[0] * v[2]), 2 * (q[0] * v[1] - q[1] * v[0])]; return [v[0] + q[3] * t[0] + q[1] * t[2] - q[2] * t[1], v[1] + q[3] * t[1] + q[2] * t[0] - q[0] * t[2], v[2] + q[3] * t[2] + q[0] * t[1] - q[1] * t[0]]; };
/** Where every joint is, in the fighter's own space. */
export function joints(pose) {
  const turn = [], at = [];
  for (let b = 0; b < BONES.length; b++) { const q = Array.from(pose.subarray(b * 4, b * 4 + 4)), p = PARENT[b]; if (p < 0) { turn.push(q); at.push(Array.from(pose.subarray(HIPS, HIPS + 3))); } else { turn.push(times(turn[p], q)); at.push(spun(turn[p], OFFSET[b]).map((v, i) => v + at[p][i])); } }
  return { at, turn };
}
/** The worst difference between two poses: turns in degrees, hips and joints in millimetres. */
export function difference(a, b) {
  let turn = 0; for (let k = 0; k < HIPS; k += 4) turn = Math.max(turn, angle(a.subarray(k, k + 4), b.subarray(k, k + 4)));
  const A = joints(a).at, B = joints(b).at, gap = A.map((p, i) => Math.hypot(...p.map((v, j) => v - B[i][j])) * 1000);
  return { turn: turn / RAD, hips: gap[0], joint: Math.max(...gap) };
}

const REACH = 4; // millimetres any joint may be off, feet and hands too
export function pack(frames) {
  for (let strict = 1; ; strict *= 0.6) {
    const text = packPerson(frames, strict), n = frames.length - 1, worst = { turn: 0, hips: 0, joint: 0 };
    frames.forEach((f, i) => { const d = difference(f, unpack(text, i / n)); for (const k in d) worst[k] = Math.max(worst[k], d[k]); });
    if (worst.joint <= REACH || strict < 0.3) return { text, worst };
  }
}

// ---- Writing ----
const MARK = "-- Made by tools/exportMoves.mjs from the web game, don't edit by hand.\n";
function plain(v) { return typeof v === 'string' ? JSON.stringify(v) : Array.isArray(v) ? `{ ${v.map(plain).join(', ')} }` : typeof v === 'object' ? `{ ${Object.entries(v).map(([k, x]) => `${k} = ${plain(x)}`).join(', ')} }` : typeof v === 'number' ? String(+v.toFixed(6)) : String(v); }

/** The gun sits still in the hand, and still on the thigh: one place for each, and when it changes hands. */
function gunPlaces(moves) {
  const spot = (s) => ({ at: s.at, turn: norm(s.turn) }), hold = moves.get('pistol_stand').spots[0].handR, hang = moves.get('stand').spots[0].thighR, far = { hand: 0, thigh: 0 };
  const off = (a, b) => Math.hypot(...a.at.map((v, i) => v - b.at[i])) * 1000 + angle(a.turn, b.turn) / RAD;
  const report = {};
  for (const [name, m] of moves) for (const [i, s] of (m.spots ?? []).entries()) {
    if (s.handR.out >= 0.33) { const d = off(s.handR, hold); far.hand = Math.max(far.hand, d); if (d > 1) report[name] = Math.max(report[name] ?? 0, +d.toFixed(1)); } else if (s.handR.out < 0.3) far.thigh = Math.max(far.thigh, off(s.thighR, hang));
  }
  return { gun: { hand: { bone: 'handR', ...spot(hold) }, thigh: { bone: 'thighR', ...spot(hang) } }, far, report };
}

function write() {
  const moves = record(2), { gun, far, report } = gunPlaces(moves);
  fs.mkdirSync(out, { recursive: true });
  for (const f of fs.readdirSync(out)) if (fs.readFileSync(path.join(out, f), 'utf8').startsWith(MARK)) fs.unlinkSync(path.join(out, f));
  let total = 0, lines = ''; const worst = { turn: 0, hips: 0, joint: 0, loop: 0 };
  for (const [name, { people, spots, hide, name: _, length, loop, ...about }] of moves) {
    const packed = people.map(pack), text = `${MARK}return { ${packed.map((p) => `"${p.text}"`).join(', ')} }\n`;
    if (text.length > 180000) throw new Error(`${name}: ${text.length} characters`);
    if (process.env.LOG) { let top = 0, when; for (const f of people) for (let i = 1; i < f.length; i++) { const d = difference(f[i], f[i - 1]).joint / (length / (f.length - 1)) / 1000; if (d > top) { top = d; when = i * length / (f.length - 1); } } console.log(`${name}: fastest joint ${top.toFixed(1)} m/s at ${when?.toFixed(3)}`); }
    for (const p of packed) { for (const k in p.worst) worst[k] = Math.max(worst[k], p.worst[k]); if (process.env.LOG || p.worst.turn > 0.4 || p.worst.hips > 1.5 || p.worst.joint > REACH) console.log(`${name}: ${p.text.length} characters, off by ${p.worst.turn.toFixed(2)} degrees, hips ${p.worst.hips.toFixed(2)} mm, joints ${p.worst.joint.toFixed(1)} mm`); }
    if (loop) for (const f of people) { const d = difference(f[0], f.at(-1)).joint; worst.loop = Math.max(worst.loop, d); if (d > 2) console.log(`${name}: the loop is ${d.toFixed(1)} mm open`); }
    fs.writeFileSync(path.join(out, `${name}.luau`), text); total += text.length;
    lines += `\t\t${name} = { length = ${+length.toFixed(6)}, people = ${people.length}, loop = ${!!loop}, ${Object.entries(about).filter(([, v]) => v !== undefined).map(([k, v]) => `${k} = ${plain(v)}`).join(', ')}, load = function() return require("./${name}") end },\n`;
  }
  const index = `${MARK}${ABOUT}return {
	gap = ${GAP},
	gun = {
		hand = ${plain(gun.hand)},
		thigh = ${plain(gun.thigh)},
		drawn = 0.13, -- seconds into pistol_draw when the hand has it; before that it hangs on the thigh
		away = 0.375, -- seconds into pistol_away when it is back on the thigh
	},
	moves = {
${lines}	},
}
`;
  fs.writeFileSync(path.join(out, 'index.luau'), index); total += index.length;
  console.log(`${moves.size} moves, ${Math.round(total / 1024)} KB. Worst: ${worst.turn.toFixed(2)} degrees, hips ${worst.hips.toFixed(2)} mm, any joint ${worst.joint.toFixed(1)} mm, loops open by ${worst.loop.toFixed(2)} mm.`);
  console.log(`Pistol: at most ${far.hand.toFixed(1)} mm + degrees off in the hand, ${far.thigh.toFixed(1)} on the thigh.`, report);
}
const ABOUT = `-- Every saved move: how long it is, which state of the rules plays it, and the file with its turns.
--   clock    what t is. Missing: seconds. "stride": (f.stride % 2) / 2 * length. "grapple": grapple.clock.
--            "act": act.t. "escape": escape.t. "strain", "pitch", "aim": not time, see the rule.
--            "strike": stage.load + fists.t while loading, stage.drive + fists.t on its way, stage.back + fists.t after.
--   people   2: [1] is a (grapple.a), [2] is b. Both are seen from their own root, f.root = { x, y, z, yaw } in the rules:
--            when a move begins a stands at 0 facing -Z, and b stands gap metres in front of a, facing a (yaw + pi).
--            mirror = true for ground.side -1 and grapple.side -1.
--   melt     seconds in which the web game melts from the pose before into this one
--   impact   when it lands   next  what follows   stands  when they are on their feet again
--   adds     a push that goes on top of another pose: read.add
`;
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) write();
