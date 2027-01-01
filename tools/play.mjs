// Plays a script of commands in the web game's real match and writes down what happens.
// tests/replay.luau plays the same script in Luau and compares.
//   map, seed, loadout, mode
//   setup    what to change before the first step: { 'player.pos.x': 3 }
//   script   [steps, player's keys, bot's keys]: yaw and pitch stay until changed, turn and tilt are added every step
//            or a function (match) => the next such line, or null at the end
//   plain    true: lengths are worked out with sqrt, as Luau does. Math.hypot rounds the very last digit another way, and when
//            someone turns round that digit can decide whether they speed up one step sooner. Only for long random runs
//   watch    what to write down, every `every` steps: 'player.pos.x'; for a list, its length
import { load } from './trace.mjs';

const { createMatch, stepMatch } = await load('sim/match.js'), { useMap } = await load('sim/world/arena.js'), { emptyCommand } = await load('sim/fighter/fighter.js');
const tidy = (v) => (typeof v === 'number' ? +v.toFixed(7) + 0 : v), at = (o, path) => path.split('.').reduce((v, k) => v?.[k], o);
const text = (v) => (v === null || v === undefined ? 'nil' : Array.isArray(v) ? String(v.length) : String(tidy(v)));
const { hypot } = Math;
const SKIP = new Set(['bullet', 'fists', 'spawn', 'guns', 'near', 'tackle', 'grapple', 'root', 'brace', 'blockHeld', 'mind']); // hands and tackles have their own tests
/** Plain numbers and words only. */
export const plain = (v) => (Array.isArray(v) ? v.map(plain) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).filter(([k, x]) => !SKIP.has(k) && x !== null && x !== undefined).map(([k, x]) => [k, plain(x)])) : tidy(v));
/** Without the keys that are not pressed anyway: a smaller file. */
const pressed = ([steps, ...both]) => [steps, ...both.map((keys) => Object.fromEntries(Object.entries(keys ?? {}).filter(([k, v]) => v !== false && !(k === 'slot' && v === -1) && !(v === 0 && ['forward', 'right', 'turn', 'tilt'].includes(k)))))];

export function play({ map = 'club', seed = 1, loadout = ['pistol'], mode = 'match', setup = {}, script, watch, every = 1, plain: simple = false }) {
  Math.hypot = simple ? (...v) => Math.sqrt(v.reduce((sum, x) => sum + x * x, 0)) : hypot;
  useMap(map);
  const m = createMatch(seed, loadout, { mode }), lines = [], rows = [], events = [], keys = {}; let turnOf = 'player', step = 0, seen = [];
  // Nobody is played by the computer. The match asks for each fighter's brain just before it reads their command, so that tells whose it is.
  m.brains = new Proxy({}, { get: (_, id) => { turnOf = id; } });
  const commands = new Proxy({}, { get: (_, k) => keys[turnOf][k], ownKeys: () => Object.keys(keys[turnOf]), getOwnPropertyDescriptor: (_, k) => ({ value: keys[turnOf][k], enumerable: true, configurable: true }) });
  for (const [path, v] of Object.entries(setup)) { const names = path.split('.'), last = names.pop(); at(m, names.join('.'))[last] = v; }
  const look = { player: { yaw: m.player.yaw, pitch: 0 }, bot: { yaw: m.bot.yaw, pitch: 0 } };
  m.events.length = 0;
  const next = typeof script === 'function' ? () => script(m) : () => script[lines.length];
  for (let line; (line = next());) {
    line = pressed(line); lines.push(line);
    for (let i = 0; i < line[0]; i++) {
      ['player', 'bot'].forEach((id, n) => {
        const { turn = 0, tilt = 0, ...own } = line[n + 1] ?? {}, l = look[id];
        if (i === 0) { l.yaw = own.yaw ?? l.yaw; l.pitch = own.pitch ?? l.pitch; }
        l.yaw += turn; l.pitch += tilt; keys[id] = { ...emptyCommand(), ...own, ...l };
      });
      stepMatch(m, commands); step++;
      for (const e of m.events) events.push({ at: step, ...plain(e) });
      m.events.length = 0;
      if (step % every) continue;
      const now = watch.map((p) => text(at(m, p))); rows.push(now.every((v, n) => v === seen[n]) ? '' : now.map((v, n) => (v === seen[n] ? '' : v)).join(',')); seen = now;
    }
  }
  Math.hypot = hypot;
  return { map, seed, loadout, mode, setup, script: lines, watch, every, rows, events, last: { player: plain(m.player), bot: plain(m.bot) } };
}
