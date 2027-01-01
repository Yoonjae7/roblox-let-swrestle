// Plays fights with the web game's own wrestling rules and writes down, for every call, what
// changed from outside before it, what the rules changed, and the events. tests/wrestling.test.luau
// reads it back. Used by wrestling.mjs, wrestlingGround.mjs, wrestlingRolls.mjs and wrestlingClinch.mjs.
//
// One piece of `lines` is one call: `who|outside|rules`. who: T tackle, R reach, A answer
// (small letters for the second fighter), G grapples, I flying guns.
// Changes are `field=value`, fields by number. Values: a number, s text, T, F, { a new table, ~ gone.
// Every number is first guessed to change by as much as in the last such call. `field:n` is how far off
// that is, in units of 1e-10 before a call and 1e-6 after it; nothing is written where the guess is right,
// and `field!` is a number that stopped changing.
import { load } from '../trace.mjs';
const { createMatch, STEP } = await load('sim/match.js'), { CONFIG } = await load('config.js'), arena = await load('sim/world/arena.js'), { resolveCircle, findGround } = await load('sim/world/collision.js');
const { stepFighter, blendHolster, emptyCommand } = await load('sim/fighter/fighter.js'), { stepWeapon } = await load('sim/combat/weapon.js'), { stepFists } = await load('sim/combat/fists.js');
const { stepTackle, answerTackle, stepGrapples } = await load('sim/grapple/tackle.js'), { stepReach } = await load('sim/grapple/clinch.js'), { stepFlyingGun } = await load('sim/grapple/thrownGun.js');
export { CONFIG, STEP, arena };

const FIGHTER = 'id pos vel grounded airSpeed crouch momentum sliding yaw pitch bodyYaw recoil aim shield health down downTime broken stamina staminaDelay exhausted sprinting swap swapTo holstered holsterBlend bare fists tackle root from rising surface brace braceHead'.split(' ');
const WEAPON = 'id ammo reloading inspecting click'.split(' '), ITEM = 'kind loose flying pos vel turn spin tumble bounces'.split(' ');

function flat(out, path, v) {
  if (v === null || v === undefined) return;
  if (typeof v !== 'object') { out.set(path, v); return; }
  out.set(path, '{'); const list = Array.isArray(v);
  for (const k of Object.keys(v)) flat(out, `${path}.${list ? +k + 1 : k}`, v[k]);
}
function picture(match, cmds, own) {
  const out = new Map();
  match.fighters.forEach((f, i) => {
    const at = `f${i + 1}`; for (const k of FIGHTER) flat(out, `${at}.${k}`, f[k]);
    f.guns.forEach((w, n) => { for (const k of WEAPON) flat(out, `${at}.guns.${n + 1}.${k}`, w[k]); });
    if (f.weapon) out.set(`${at}.weapon`, f.guns.indexOf(f.weapon) + 1);
    if (f.near) out.set(`${at}.near`, true); if (f.grapple) out.set(`${at}.grapple`, match.grapples.indexOf(f.grapple) + 1);
    flat(out, `c${i + 1}`, cmds[i]); flat(out, `o${i + 1}`, own[i]);
  });
  match.grapples.forEach((g, i) => { for (const k of Object.keys(g)) { const at = `g${i + 1}.${k}`; if (k === 'a' || k === 'b') out.set(at, g[k].id); else if (k === 'wish') for (const w of Object.keys(g.wish)) out.set(`${at}.${w}`, true); else flat(out, at, g[k]); } out.delete(`g${i + 1}.ground.back`); for (const k of ['', '.1', '.2']) out.delete(`g${i + 1}.ground.spot${k}`); }); // where they are shows these two
  match.items.forEach((item, i) => { for (const k of ITEM) flat(out, `i${i + 1}.${k}`, item[k]); out.set(`i${i + 1}.weapon`, item.weapon.id); });
  return out;
}

/** The fields of all recordings of one file. Those that change most come first: short numbers keep the file small. */
export const NAMES = ['f1.pos.x', 'f1.pos.z', 'f2.pos.x', 'f2.pos.z', 'f1.yaw', 'f2.yaw', 'f1.root.x', 'f1.root.z', 'f2.root.x'];

/** setUp(match, [a, b]) places them; play(match, fighters, t, cmds) fills in both commands each step. */
export function record({ name, map = 'club', seconds, guns = [], setUp, play, until }, names = NAMES) {
  arena.useMap(map); const match = createMatch(1, guns, {}), { fighters } = match, lines = [], events = [], draws = [], seen = new Map(), truth = new Map(), slopes = new Map();
  match.brains = {}; match.items = []; match.events.length = 0; let inside = null; const more = createMatch(77).rng;
  match.emit = (e) => { if (inside) { inside.push(structuredClone(e)); if (e.counter || e.dive) throw new Error(`${name}: a knee stopped a dive`); } match.events.push(e); };
  match.rng = () => { const v = more(); if (inside) draws.push(v); return v; };
  const cmds = [emptyCommand(), emptyCommand()], own = [null, null]; setUp(match, fighters);
  const field = (k) => { let n = names.indexOf(k) + 1; if (!n) { names.push(k); n = names.length; } return n; };
  const code = (v) => (v === '{' ? '{' : typeof v === 'number' ? String(v) : typeof v === 'string' ? `s${v}` : v ? 'T' : 'F');
  /** unit: what the last digit is worth. Before a call it is fine, after one it only has to be good enough to compare. */
  function changes(phase, unit) {
    const now = picture(match, cmds, own), out = []; let slope = slopes.get(phase); if (!slope) slopes.set(phase, slope = new Map());
    for (const k of [...seen.keys()]) if (!now.has(k)) { seen.delete(k); truth.delete(k); for (const s of slopes.values()) s.delete(k); out.push(`${field(k)}=~`); }
    for (const [k, v] of now) {
      const was = seen.get(k), number = typeof v === 'number' && typeof was === 'number', before = truth.get(k); truth.set(k, v);
      if (!number) { if (was !== v) { seen.set(k, v); out.push(`${field(k)}=${code(v)}`); } continue; }
      const d = slope.get(k) ?? [0, 0]; if (before === v) { if (d[0] !== 0) { slope.set(k, [0, 0]); out.push(`${field(k)}!`); } continue; } // nobody touched it: a rounded value is never put right from outside
      const guess = was + d[0], off = Math.round((v - guess) * unit), steady = Math.abs(v - before - d[1]) < 1e-11 || Number.isInteger(v) || Math.abs(off) > 1e6;
      if (Math.abs(v - guess) * unit <= 0.6 && (!steady || Math.abs(v - guess) < 1e-12)) { seen.set(k, guess); d[1] = v - before; continue; }
      const say = steady ? v : guess + off / unit; seen.set(k, say); slope.set(k, [say - was, v - before]); out.push(steady ? `${field(k)}=${v}` : `${field(k)}:${off}`);
    }
    return out.join(' ');
  }
  const call = (who, run) => { const before = changes(`${who}<`, 1e10), mark = []; inside = mark; run(); inside = null; const after = changes(`${who}>`, 1e6); lines.push(who + (before || after ? `|${before}|${after}` : '')); for (const e of mark) events.push([lines.length, e]); };

  const steps = Math.round(seconds / STEP), held = [false, false];
  for (let n = 0; n < steps; n++) {
    match.time += STEP; cmds[0] = emptyCommand(); cmds[1] = emptyCommand(); for (const i of [0, 1]) { cmds[i].yaw = fighters[i].yaw; cmds[i].pitch = fighters[i].pitch; } play(match, fighters, n * STEP, cmds);
    for (const i of [0, 1]) { const c = cmds[i]; c.defend = !!(c.defend || (c.block && !held[i])); held[i] = !!c.block; }
    fighters.forEach((f, i) => { // the same order as stepMatch in the web game
      const wish = cmds[i], who = (k) => (i ? k.toLowerCase() : k);
      if (f.grapple) { Object.assign(f.prevPos, f.pos); f.yaw = wish.yaw; f.pitch = wish.pitch; blendHolster(f, STEP); call(who('A'), () => answerTackle(f, wish)); return; }
      let cmd; call(who('T'), () => { cmd = stepTackle(f, wish, STEP, match); own[i] = cmd === wish ? null : cmd; });
      if (f.grapple) return;
      stepFighter(f, cmd, STEP, fighters, match.emit); if (f.rising > 0) return;
      stepFists(f, cmd, STEP, match); const wished = cmds[i]; cmds[i] = cmd; call(who('R'), () => stepReach(f, cmd, STEP, match)); cmds[i] = wished; if (f.grapple) return;
      stepWeapon(f, cmd, STEP, match);
    });
    call('G', () => stepGrapples(match, STEP));
    if (match.items.some((i) => i.flying)) call('I', () => { for (const item of match.items) if (item.flying) stepFlyingGun(item, STEP, match.emit); });
    if (until?.(match, fighters, n * STEP)) break;
  }
  return { name, map, draws, events, lines: lines.join(';') };
}

/** What happened in a recording, to see that everything was met. */
export function count(all) { const n = {}; for (const r of all) for (const [, e] of r.events) { const k = e.type + (e.move || e.name || e.at || e.to ? `:${e.move ?? e.name ?? e.at ?? e.to}` : ''); n[k] = (n[k] ?? 0) + 1; } return Object.entries(n).sort().map(([k, v]) => `${k} ${v}`).join(', '); }

const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
export const toward = (f, o) => f.yaw + wrap(Math.atan2(-(o.pos.x - f.pos.x), -(o.pos.z - f.pos.z)) - f.yaw);
/** Two free spots `far` apart, on whatever is there to stand on. Near something solid when `tight`, nothing in between when `clear`. */
export function spots(rng, far, tight, clear) {
  const { boxes } = arena.ARENA, half = (arena.ARENA.halfSize ?? 9) - 0.6, r = CONFIG.movement.radius;
  const stand = (x, z) => { const p = { x, y: 0, z }; p.y = findGround({ x, y: 1, z }, r, boxes, 0.1).height; if (p.y > 0.6) return null; const q = { ...p }; resolveCircle(q, { x: 0, y: 0, z: 0 }, r, boxes, 0); return Math.hypot(q.x - x, q.z - z) < 1e-9 ? p : null; };
  const near = (p) => { const q = { ...p }; resolveCircle(q, { x: 0, y: 0, z: 0 }, 1.1, boxes, 0); return Math.hypot(q.x - p.x, q.z - p.z) > 1e-6; };
  for (let n = 0; n < 20000; n++) {
    const a = stand((rng() * 2 - 1) * half, (rng() * 2 - 1) * half), way = rng() * 6.283, b = a && stand(a.x + Math.cos(way) * far, a.z + Math.sin(way) * far);
    if (a && b && Math.abs(a.x + Math.cos(way) * far / 2) < half && Math.abs(a.y - b.y) < 0.5 && (!tight || near(a) || near(b)) && (!clear || [0.2, 0.4, 0.6, 0.8].every((u) => stand(a.x + (b.x - a.x) * u, a.z + (b.z - a.z) * u)))) return [a, b];
  }
  throw new Error('no room');
}
export function put(match, [a, b], [pa, pb]) { for (const [f, p] of [[a, pa], [b, pb]]) { Object.assign(f.pos, p); Object.assign(f.prevPos, p); } for (const [f, o] of [[a, b], [b, a]]) f.yaw = f.bodyYaw = toward(f, o); }
export const random = (seed) => createMatch(seed).rng;

/** Once every step while held: true only on the step it goes down. */
export const pulse = (every = 0.1) => { let wait = 0; return (on) => { wait -= STEP; if (!on || wait > 0) return false; wait = every; return true; }; };

/** Presses the keys that make sense now and then, well or badly: meets most of what can happen. `likes` bends it one way. */
export function wild(seed, likes = {}) {
  const rng = random(seed), mind = [{}, {}], L = { dive: 0.5, clinch: 0.3, climb: 0.5, hold: 0.5, out: 0.5, read: 0.6, leave: 0.03, ...likes };
  const now = (perSecond) => rng() < perSecond * STEP;
  return (match, fighters, t, cmds) => fighters.forEach((f, i) => {
    const m = mind[i], c = cmds[i], o = fighters[1 - i], g = f.grapple, top = g?.a === f, far = Math.hypot(o.pos.x - f.pos.x, o.pos.z - f.pos.z);
    if (now(2)) m.turn = (rng() - 0.5) * 4; if (now(1.5)) m.side = [-1, 0, 0, 1][Math.floor(rng() * 4)]; if (now(3)) m.block = rng() < 0.4; if (now(2)) m.aim = rng() < L.hold; if (now(0.7)) m.bot = rng() < 0.3;
    if (!g) {
      c.yaw = toward(f, o) + (m.turn ?? 0) * 0.05; if (now(2) || !m.plan) m.plan = rng() < L.dive ? 'dive' : rng() < L.clinch ? 'clinch' : 'wait';
      if (far > 1.4 && !f.down) { c.forward = 1; c.sprint = far > 4; }
      if (o.tackle) { if (now(6)) { c.defend = true; c.aim = rng() < 0.4; } return; }
      if (m.plan === 'dive') c.tackle = far < 4 && now(4); if (m.plan === 'clinch' && far < 1.7) c.aim = true; return;
    }
    c.yaw = f.yaw + (m.turn ?? 0) * STEP;
    if (g.clinch) {
      const k = g.clinch, e = k.escape;
      if (top) { c.aim = !now(0.25) && !(m.letGo && k.t > 0.5); if (now(0.3)) m.letGo = rng() < 0.3; if (e) { if (now(5)) c.right = rng() < L.read ? e.key : -e.key; return; } c.right = m.side === 1 && now(20) ? 1 : 0; c.fire = now(2); c.kick = now(1); c.tackle = now(0.35); if (now(1.2)) { c.defend = true; c.wheel = ['osoto', 'uchi', 'suplex', 'seoi', ''][Math.floor(rng() * 5)]; } return; }
      c.block = !!m.block; if (now(k.act.kind === 'throw' ? 2.5 : 0.5)) c.defend = true; c.fire = now(2); if (now(1)) { if (m.bot) c.push = rng() < 0.5 ? -1 : 1; else c.right = rng() < 0.5 ? -1 : 1; } return;
    }
    const s = g.ground;
    if (!s) { if (!top) { c.aim = !!m.aim; if (now(3)) c.defend = true; if (g.sprawled && now(4)) c.tackle = true; } return; }
    const e = s.escape, mine = e && (e.by === 'a') !== top; c.aim = !!m.aim; if (now(L.leave)) c.jump = true;
    if (e) { if (mine && now(4)) c.right = rng() < L.read ? e.key : -e.key; return; }
    if (top) { c.right = m.side ?? 0; c.fire = now(2.5); c.crouch = now(0.3); c.tackle = s.act.kind === 'block' ? now(4) : now(L.climb * 3); if (s.at === 'guillotine' && !now(2)) c.right = 0; return; }
    c.block = !!m.block; c.defend = now(s.act.to === 'mount' ? 6 : 1.5); if (s.at === 'guillotine') c.aim = s.act.kind !== 'choke' || rng() > 0.001; c.jump ||= s.loose > 0 && now(0.8); c.tackle = s.loose > 0 ? now(3) : now(0.4);
    if (now(L.out * 2)) { if (m.bot) c.push = rng() < 0.5 ? -1 : 1; else c.right = rng() < 0.5 ? -1 : 1; }
  });
}
