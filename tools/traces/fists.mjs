// Plays fights in the web game itself (stepMatch) and writes down every call of stepFists and meetDive.
// Each call is saved as what others changed on the two fighters since the last call (`in`), what it
// changed itself (`out`) and its events. Timers that just tick on are left out; both sides know how they go.
//   FUZZ=40 node tools/traces/fists.mjs   adds more random fights, to check once; don't commit that one
import { registerHooks } from 'node:module';
import { load, save } from '../trace.mjs';

// The game's own files, with a listener around these calls and the second player in place of the dummy.
const swaps = {
  'sim/match.js': [["import { stepFists } from", "import { stepFists as realFists } from"], ["import { practiceBotCommand } from './practiceBot.js';", "const practiceBotCommand = () => globalThis.trace.other();"], ['', '\nconst stepFists = (f, cmd, dt, match) => globalThis.trace.call(f, null, cmd, match, () => realFists(f, cmd, dt, match));']],
  'sim/grapple/tackle.js': [['tire, meetDive }', 'tire, meetDive as realDive }'], ['', '\nconst meetDive = (match, diver, f) => globalThis.trace.call(f, diver, null, match, () => realDive(match, diver, f));']],
};
registerHooks({ load(url, context, next) {
  const out = next(url, context), list = Object.entries(swaps).find(([file]) => url.endsWith(`/src/${file}`))?.[1];
  if (!list) return out;
  let source = String(out.source);
  for (const [from, to] of list) { if (!source.includes(from)) throw new Error(`${url} changed: ${from}`); source = from ? source.replace(from, to) : source + to; }
  return { ...out, source };
} });

const arena = await load('sim/world/arena.js'); arena.useMap('club');
const { createMatch, stepMatch, STEP } = await load('sim/match.js'), { emptyCommand } = await load('sim/fighter/fighter.js'), { createFists, STRIKE_NAMES, SPECIALS } = await load('sim/combat/fists.js'), { CONFIG } = await load('config.js');
const S = CONFIG.strikes, F = CONFIG.fists, EMPTY = emptyCommand();

// ---- Writing down
const paths = [], numberOf = new Map(), place = (p) => { if (!numberOf.has(p)) { paths.push(p); numberOf.set(p, paths.length); } return numberOf.get(p); };
const PLAIN = ['yaw', 'crouch', 'grounded', 'stamina', 'staminaDelay', 'exhausted', 'shield', 'health', 'down', 'downTime', 'holstered', 'holsterBlend', 'aim', 'sliding', 'rising', 'riseTime'];
const spread = (out, path, v) => { if (v === null || v === undefined) return out; if (typeof v === 'object') for (const k of Object.keys(v)) spread(out, path ? `${path}.${k}` : k, v[k]); else out.set(path, v); return out; };
/** Everything the punches read or write on a fighter, as path -> value. Nothing there = not in it. */
function flat(f) {
  const out = new Map(), put = (path, v) => spread(out, path, v);
  for (const k of PLAIN) put(k, f[k]);
  if (f.rising > 0) put('bodyYaw', f.bodyYaw); // only a knockdown sets it
  put('pos', f.pos); put('vel.x', f.vel.x); put('vel.z', f.vel.z); put('tackle.missed', f.tackle ? !!f.tackle.missed : null); put('grapple', f.grapple ? true : null);
  if (f.weapon) { put('weapon.reloading', f.weapon.reloading); put('weapon.inspecting', f.weapon.inspecting); }
  // Left over from before a reset, and nobody reads them then.
  const { weak, fell, ...s } = f.fists; put('fists', s); if (s.punch >= 0) put('fists.weak', weak); if (s.floored) put('fists.fell', fell);
  return out;
}
const round = (v, n) => (typeof v === 'number' ? Number(v.toFixed(n)) + 0 : v);
const FUZZ = Number(process.env.FUZZ ?? 0), [CLOSE, DIGITS] = FUZZ ? [2e-10, 11] : [2e-7, 7]; // the test itself allows a little less than 1e-6
const RATES = [1, F.legsFade, F.dazeFade, 1 / F.blockTime, F.legsSlow * F.legsFade].map((r) => r * STEP); // what ticks on by itself
/** What the test knows about a fighter. ticks: path -> what it goes on by each step. */
class Mirror {
  constructor() { this.now = new Map(start); this.ticks = new Map(); this.before = new Map(); }
  tick(own) { for (const [p, d] of this.ticks) if (p.startsWith('fists.') === own) { const v = this.now.get(p); this.before.set(p, v); this.now.set(p, v + d); } }
  /** The changes that make this the same as `want`. */
  learn(want, digits) {
    const list = [];
    for (const [p, v] of want) {
      const was = this.now.get(p); if (was === v || (typeof v === 'number' && typeof was === 'number' && Math.abs(v - was) < CLOSE)) continue;
      const to = digits ? round(v, digits) : v, step = typeof was === 'number' && typeof to === 'number' ? to - (this.before.get(p) ?? was) : 0;
      list.push(place(p), to); this.now.set(p, to);
      const rate = p.startsWith('fists.') || p === 'staminaDelay' ? RATES.find((r) => Math.abs(Math.abs(step) - r) < 1.5e-7) : 0;
      if (rate) this.ticks.set(p, Math.sign(step) * rate); else this.ticks.delete(p);
    }
    for (const p of [...this.now.keys()]) if (!want.has(p)) { list.push(place(p), 'nil'); this.now.delete(p); this.ticks.delete(p); }
    this.before.clear(); return list;
  }
}
const OUTSIDE = /^fists\.(punch|block|slip|reach|reachWait|reaching|target|moveSpeed|up|open)\b/; // what diving and reaching for the neck change

let calls, events, mirrors, commands, other, first;
globalThis.trace = {
  other: () => other,
  call(f, diver, cmd, match, run) {
    const who = match.fighters.indexOf(f), { fighters } = match, call = { who: diver ? -1 - who : 1 + who };
    if (!diver) mirrors[who].tick(false); // between the calls these count down by themselves
    call.in = fighters.map((x, i) => {
      // Rounded in the web game too, so both play on with exactly the same.
      const known = mirrors[i].now, now = flat(x);
      for (const [path, v] of now) {
        if (typeof v !== 'number' || path === 'staminaDelay' || path.startsWith('fists.') || Math.abs(v - (known.get(path) ?? 1e9)) < CLOSE) continue;
        const [a, b] = path.split('.'), to = round(v, 6); if (b) x[a][b] = to; else x[a] = to; now.set(path, to);
      }
      if (now.has('staminaDelay')) now.set('staminaDelay', round(now.get('staminaDelay'), DIGITS)); // only written here
      const list = mirrors[i].learn(now, 0);
      if (!first) for (let k = 0; k < list.length; k += 2) { const p = paths[list[k] - 1]; if (p.startsWith('fists.') && !OUTSIDE.test(p)) throw new Error(`someone else changed ${p}`); }
      return list;
    });
    first = false;
    if (cmd) { const was = commands[who], c = commands[who] = Object.fromEntries(Object.keys(EMPTY).map((k) => [k, cmd[k] ?? EMPTY[k]])); const changed = Object.entries(c).filter(([k, v]) => v !== was[k]); call.cmd = changed.flat(); }
    const from = match.events.length, result = run();
    if (!diver) mirrors[who].tick(true); else { const k = result ? 'dive caught' : 'dive not caught'; seen[k] = (seen[k] ?? 0) + 1; }
    call.out = fighters.map((x, i) => mirrors[i].learn(flat(x), DIGITS));
    const fresh = match.events.slice(from); events.push(...fresh);
    // One line a call:   who|command|in, you|in, other|out, you|out, other|events|met     e.g. 1|fire true||6 0.5
    calls.push([call.who, call.cmd ?? [], ...call.in, ...call.out, fresh.length || '', diver ? result : ''].map((x) => [x].flat().join(' ')).join('|').replace(/\|+$/, ''));
    return result;
  },
};

// ---- The fights
/** You at z = far, the other at 0, facing each other, hands empty. */
function ring(far, set) {
  const m = createMatch(1, ['pistol']), { player: p, bot: b } = m;
  for (const f of [p, b]) Object.assign(f, { holstered: true, holsterBlend: 1, health: 1000, shield: 0 });
  Object.assign(p.pos, { x: 0, y: 0.125, z: far }); Object.assign(b.pos, { x: 0, y: 0.125, z: 0 }); p.yaw = p.bodyYaw = 0; b.yaw = b.bodyYaw = Math.PI; m.bot.guns = []; m.events.length = 0;
  set?.(p, b, m); return m;
}
const cases = [], seen = {}, start = flat(ring(0).bot);
/** a, b: (t, i) => keys held then. set: changes before it starts. */
function fight(name, seconds, a, b = () => ({}), { far = 1.1, set } = {}) {
  const m = ring(far, set); calls = []; events = []; mirrors = [new Mirror(), new Mirror()]; commands = [EMPTY, EMPTY]; first = true;
  for (let i = 0, n = Math.round(seconds / STEP); i < n && !m.player.grapple && !m.bot.grapple; i++) {
    const t = i * STEP; other = { ...EMPTY, yaw: m.bot.yaw, ...b(t, i, m) };
    stepMatch(m, { ...EMPTY, yaw: m.player.yaw, ...a(t, i, m) });
    m.events.length = 0;
  }
  for (const e of events) { const k = `${e.type}${['punch', 'kick', 'evade', 'healthHit', 'parry'].includes(e.type) ? ` ${e.name}` : ''}`; seen[k] = (seen[k] ?? 0) + 1; }
  cases.push({ name, calls: calls.join('\n'), events: events.map((e) => [...spread(new Map(), '', e)].map(([k, v]) => `${k} ${round(v, DIGITS)}`).join(' ')).join('\n') });
}
const at = (from, keys, long = 2 * STEP) => (t) => (t > from - 1e-9 && t < from + long - 1e-9 ? keys : {});
const all = (...list) => (t, i, m) => Object.assign({}, ...list.map((x) => x(t, i, m)));
const hold = (keys) => () => keys;
const due = (name) => S[name].load + S[name].drive;

// Every strike: clean, into a guard, out of reach.
const WAYS = { jab: { fire: true }, hookRight: { fire: true, right: 1 }, hookLeft: { fire: true, right: -1 }, uppercut: { fire: true, forward: -1 }, overhand: { fire: true, forward: 1 }, bodyJab: { fire: true, pitch: -0.5 }, bodyHook: { fire: true, right: 1, pitch: -0.5 }, middle: { kick: true }, middleLeft: { kick: true, right: -1 }, low: { kick: true, pitch: -0.5 }, push: { kick: true, forward: 1 } };
for (const [name, keys] of Object.entries(WAYS)) {
  fight(name, 0.72, at(0.02, keys));
  if (!/Left|bodyJab/.test(name)) fight(`${name} into a guard`, 0.7, at(0.2, keys), hold({ block: true }));
}
fight('knee from close', 0.8, at(0.02, { kick: true }), undefined, { far: 0.78 });
fight('knee into a guard', 0.75, at(0.2, { kick: true }), hold({ block: true }), { far: 0.78 });
fight('heavy into the air leaves them open', 1.6, at(0, { fire: true, forward: 1 }), at(0.55, { fire: true }), { far: 1.9, set: (p) => { p.yaw = p.bodyYaw = 1.1; } });
fight('shield first', 1.2, at(0, { fire: true, right: 1 }, 0.5), undefined, { set: (p, b) => { b.shield = 20; } });

// Rhythm.
const beat = (early) => (t, i, m) => { const s = m.player.fists, p = s.punch >= 0 && S[s.strike], left = p ? (s.stage === 'back' ? p.back + s.late - s.t : 9) : 0; return { fire: left < early && i % 2 === 0 }; };
fight('on the beat', 1.9, beat(0.07));
fight('a little late', 1.3, (t, i) => ({ fire: i % 48 === 0 }));
fight('mashing', 1.3, (t, i) => ({ fire: i % 10 < 3 }));
fight('punches and kicks mixed', 1.9, (t, i) => ({ fire: i % 44 === 0, kick: i % 88 === 22, right: i % 132 < 30 ? 1 : 0 }));

// Loaded ones.
for (const [name, keys, long] of [['jab', { fire: true }, 0.45], ['hook', { fire: true, right: 1 }, 0.7], ['body', { fire: true, pitch: -0.5 }, 0.6], ['high kick', { kick: true }, 0.4], ['push', { kick: true, forward: 1 }, 0.4], ['until it goes by itself', { fire: true }, 2.2]]) fight(`loaded: ${name}`, long + 0.7, at(0, keys, long));
fight('loaded, into a guard', 1.3, at(0, { fire: true }, 0.7), hold({ block: true }));
fight('feint', 0.9, all(at(0, { fire: true }, 0.6), at(0.4, { block: true }, 0.2)));

// The wheel.
for (const name of SPECIALS) {
  fight(name, 1.3, at(0, { special: name }, STEP), undefined, { far: S[name].from ? S[name].from - 0.15 : 1.2 });
  fight(`${name} into a guard`, 1.3, at(0, { special: name }, STEP), hold({ block: true }));
}
fight('the wheel after a jab, a wrong name, and out of breath', 1.3, all(at(0, { fire: true }), at(0.15, { special: 'backfist' }, STEP), at(0.9, { special: 'nothing' }, STEP), at(0.95, { special: 'flyknee' }, STEP)), undefined, { set: (p) => { p.stamina = 20; } });

// Getting out of the way, and the answer.
const MOVES = { left: { right: -1 }, right: { right: 1 }, back: { forward: -1 }, duck: { crouch: true } };
const THROWN = { jab: [{ fire: true }, 'jab'], hookRight: [{ fire: true, right: 1 }, 'hook'], hookLeft: [{ fire: true, right: -1 }, 'hook'], uppercut: [{ fire: true, forward: -1 }, 'uppercut'], push: [{ kick: true, forward: 1 }, 'push'], bodyJab: [{ fire: true, pitch: -0.5 }, 'jab'], backfist: [{ special: 'backfist' }, 'backfist'] };
for (const [what, keys] of Object.entries(MOVES)) for (const [strike, [press, name]] of Object.entries(THROWN)) {
  const begin = 0.16; fight(`${what} against ${strike}`, begin + due(name) + 0.12, at(begin, press, STEP), all(hold({ block: true }), at(begin + due(name) - 0.12, keys, 0.06)));
}
fight('slip, then the counter', 1.3, at(0.3, { fire: true }), all((t) => ({ block: t < 0.5 }), at(0.3, { right: 1 }, 0.05), at(0.5, { fire: true, right: 1 })));
fight('slips back to back until out of breath', 1.6, () => ({}), (t, i) => ({ block: true, right: i % 60 < 8 ? 1 : i % 60 > 50 ? -1 : 0 }), { set: (p, b) => { b.stamina = 10; } });
fight('parry, then the counter', 1.5, at(0.4, { fire: true }), all((t) => ({ block: t > 0.4 && t < 0.55 }), at(0.6, { fire: true })));
fight('parry a kick', 1.2, at(0.3, { kick: true }), (t) => ({ block: t > 0.45 && t < 0.8 }));
fight('flicking the guard is no parry', 1.1, at(0.6, { fire: true }), (t) => ({ block: t > 0.1 && Math.floor(t / 0.12) % 2 === 0 }));
fight('a guard only covers the front', 1.0, at(0.35, { fire: true }), hold({ block: true }), { set: (p, b) => { b.yaw = b.bodyYaw = 0.4; } });

// What adds up.
fight('dazed, then down, then up again', 4.2, (t, i) => ({ fire: t < 0.7 && i % 50 < 2, right: i % 100 < 50 ? 1 : -1 }), undefined, { set: (p, b) => { b.fists.daze = 75; b.fists.dazeWait = 1; } });
fight('straight down', 1.1, at(0, { fire: true, forward: 1 }, 0.75), undefined, { set: (p, b) => { b.fists.daze = 90; } });
fight('dazed: slow, soft, and no way out', 1.6, at(0.5, { fire: true }), all((t, i) => ({ forward: 1, fire: i % 40 === 0 })), { set: (p, b) => { b.fists.stun = 1.2; } });
fight('low kicks slow them', 2, (t, i) => ({ kick: i % 84 < 2 && t < 1.3, pitch: -0.5 }), (t) => ({ forward: t > 1.6 ? -1 : 0 }));
fight('a clean hit stops theirs', 1.2, at(0, { fire: true }), at(0.03, { fire: true, forward: 1 }));
fight('hard hits stop theirs on the way back', 1.2, at(0.14, { fire: true, right: 1 }), at(0, { fire: true }));
fight('out of breath', 1.5, (t, i) => ({ fire: i % 60 < 2, right: 1 }), undefined, { set: (p) => { p.stamina = 6; } });
fight('their guard is out of breath', 1.0, at(0.35, { kick: true }), hold({ block: true }), { set: (p, b) => { b.stamina = 3; b.exhausted = true; } });
fight('guard up again right after a punch', 0.6, all(at(0, { fire: true }), at(0.1, { block: true }, 0.4)));
fight('the last one', 1.6, at(0, { fire: true, right: 1 }), undefined, { set: (p, b) => { b.health = 15; } });

// Walls, and things in the way of a punch.
const wall = (p, b) => { b.pos.x = p.pos.x = -1; b.pos.z = -14.6; p.pos.z = -13.5; };
fight('pushed into a wall', 1.0, at(0, { kick: true, forward: 1 }), undefined, { set: wall });
fight('pushed past a corner', 1.0, at(0, { kick: true, forward: 1 }), undefined, { set: (p, b) => { b.pos.x = -4; p.pos.x = -3.3; b.pos.z = 7.9; p.pos.z = 8.75; b.pos.y = p.pos.y = 0; p.yaw = p.bodyYaw = 0.69; b.yaw = b.bodyYaw = 0.69 + Math.PI; } });
fight('a gun in hand', 1.4, all(at(0.1, { fire: true }), at(0.4, { toggleHolster: true }, STEP), at(0.9, { fire: true })), at(0.6, { fire: true }), { set: (p) => { p.holstered = false; p.holsterBlend = 0; } });
fight('knocked down while reloading', 0.6, hold({}), at(0, { fire: true, right: 1 }), { set: (p) => { p.holstered = false; p.holsterBlend = 0; p.weapon.reloading = 1; p.fists.stun = 3; } });
fight('sliding and jumping', 1.8, (t) => ({ forward: 1, sprint: true, crouch: t > 0.6 && t < 1, fire: t > 0.7 && t < 0.72, block: t > 1, jump: t > 1.2 && t < 1.3, right: t > 1.32 && t < 1.4 ? 1 : 0, kick: t > 1.45 && t < 1.5 }), undefined, { far: 5.5, set: (p) => { p.pos.x = 2; } });
fight('reaching for the neck, then punching', 1.4, all(at(0.1, { aim: true }, 0.05), at(0.3, { fire: true }), at(0.9, { block: true }, 0.3)), undefined, { far: 2.6 });

// Diving onto a knee.
for (const [name, press, wait] of [['knee', { kick: true }, 0.12], ['uppercut', { fire: true, forward: -1 }, 0.16], ['flying knee', { special: 'flyknee' }, 0], ['a knee too early', { kick: true }, 0], ['a jab', { fire: true }, 0.16]]) fight(`a dive meets ${name}`, 1.2, at(wait, press, STEP), at(0, { tackle: true }, STEP), { far: 2.2 });
fight('a dive, shielded', 1.2, at(0.12, { kick: true }, STEP), at(0, { tackle: true }, STEP), { far: 2.2, set: (p, b) => { b.shield = 100; } });

// Two people pressing whatever comes to mind.
const random = createMatch(77).rng;
function masher() {
  const left = {}, now = {}, pick = (key, chance, values, least, most) => { if ((left[key] = (left[key] ?? 0) - 1) > 0) return; const on = random() < chance; now[key] = on ? values[Math.floor(random() * values.length)] : EMPTY[key]; left[key] = Math.round((on ? least + random() * (most - least) : 0.04 + random() * 0.5) / STEP); };
  return (t, i, m) => {
    pick('fire', 0.6, [true], 0.02, random() < 0.2 ? 0.9 : 0.1); pick('kick', 0.35, [true], 0.02, random() < 0.2 ? 0.6 : 0.1); pick('block', 0.45, [true], 0.1, 0.7);
    pick('right', 0.5, [-1, 1], 0.03, 0.3); pick('forward', 0.6, [-1, 1, 1], 0.03, 0.4); pick('crouch', 0.1, [true], 0.05, 0.3); pick('pitch', 0.3, [-0.5], 0.1, 0.6); pick('special', 0.08, SPECIALS, STEP, STEP); pick('jump', 0.03, [true], 0.02, 0.05);
    const { player: p, bot: b } = m, me = now.me ??= globalThis.trace.turn ?? p, o = me === p ? b : p;
    const { me: _, ...keys } = now; return { ...keys, yaw: Math.atan2(-(o.pos.x - me.pos.x), -(o.pos.z - me.pos.z)) };
  };
}
for (let i = 0; i < 1 + FUZZ; i++) {
  fight(`random ${i + 1}`, FUZZ ? 12 : 1.5, masher(), (() => { const go = masher(); return (t, k, match) => { globalThis.trace.turn = match.bot; const keys = go(t, k, match); globalThis.trace.turn = null; return keys; }; })(), { set: (p, b) => { if (i % 2 === 0) p.shield = b.shield = 100; } });
}

save('fists', { strikes: STRIKE_NAMES, specials: SPECIALS, rates: RATES, start: Object.fromEntries(start), paths: paths.join(' '), seen, cases });
console.log(seen);
