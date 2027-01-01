// Running, sprinting, sliding, jumping and climbing on the real map.
import { save } from '../trace.mjs';
import { play } from '../play.mjs';

const WEST = Math.PI / 2, EAST = -WEST, SOUTH = Math.PI; // yaw 0 looks north, to -Z
const watch = ['pos.x', 'pos.y', 'pos.z', 'vel.x', 'vel.y', 'vel.z', 'bodyYaw', 'crouch', 'stamina', 'stride', 'airSpeed', 'momentum', 'sliding', 'sprinting', 'grounded', 'exhausted', 'surface', 'holsterBlend'].map((k) => `player.${k}`);
const from = (x, z, yaw = 0, y = 0) => ({ 'player.pos.x': x, 'player.pos.y': y, 'player.pos.z': z, 'player.yaw': yaw, 'player.bodyYaw': yaw, 'rounds.phase': 'fight' });
const go = (setup, script, more = {}) => play({ setup, script, watch, ...more });
const W = { forward: 1 }, run = { forward: 1, sprint: true }, jump = { jump: true }, low = { crouch: true }, X = { toggleHolster: true };

const runs = {
  walk: go(from(0, 12), [[50, W], [30, { right: 1 }], [30, { right: -1 }], [12, { right: 1 }], [25, { forward: -1 }], [30, { forward: 1, right: 1, turn: 0.01 }], [30, { forward: -1, right: -1 }], [20, { forward: 0.4, right: 0.2 }], [25], [1, X], [45, { right: 1, turn: 0.15 }], [1, X], [40, W], [30, { ...W, ...low }], [25, low], [20]]),
  sprint: go(from(1, 13), [[70, run], [40, { ...run, ...low }], [30, run], [50, { ...run, ...low, turn: 0.01 }], [60, low], [20]]),
  sideways: go(from(-9, 13, EAST), [[60, { ...run, right: 0.5 }], [20, { sprint: true, right: 1 }], [30, { ...W, ...low }], [30, { ...run, yaw: EAST - 0.4 }], [30, { forward: -1, sprint: true }], [20]]),
  jumps: go(from(1, 13.5), [[60, run], [1, { ...run, ...jump }], [35, { ...run, right: 1 }], [65, { ...run, ...low }], [1, { ...run, ...low, ...jump }], [20, { right: -1 }], [30, { forward: -1 }], [4, jump], [60, { right: 1 }], [1, jump], [70, W]]),
  crates: go(from(-2, 7, WEST), [[20, W], [1, { ...W, ...jump }], [60, W], [1, { ...W, ...jump }], [45, W], [40], [90, W], [30, run]]),
  dock: go(from(-14.1, 7.4), [[90, W], [70, { ...run, yaw: -0.5 }], [10, { ...run, yaw: EAST }], [30, run], [1, { ...run, ...jump }], [80, W], [40, { ...W, yaw: WEST }], [1, { ...W, ...jump }], [80, W]]),
  ledge: go({ ...from(-12, 2, EAST, 1), 'player.grounded': true }, [[15, W], [6, W], [1, { ...W, ...jump }], [70, W], [30]]),
  mud: go(from(-8, 5.5), [[60, run], [30, { right: 1 }], [30], [60, run], [1, { ...run, ...jump }], [70, run], [30, { ...run, ...low }]]),
  tired: go(from(3, 1), [[900, { ...run, turn: 0.02 }], [50, { turn: 0.02 }], [150, { ...W, turn: 0.02 }], [150, { ...run, turn: 0.02 }]], { every: 3 }),
  walls: go(from(4, 11, EAST), [[40, run], [30, { ...run, yaw: EAST - 0.6 }], [1, { ...run, ...jump }], [60, { ...run, right: -1 }], [50, { forward: 1, yaw: SOUTH }], [60, { ...run, yaw: EAST + 0.3 }]]),
  bodies: go({ ...from(0.2, 4), 'bot.pos.x': 0, 'bot.pos.z': 0 }, [[60, run, W], [40, { right: 1 }, { ...W, ...low }], [1, { ...W, ...jump }], [60, W, { right: 1 }], [40, { ...run, yaw: SOUTH }, run]], { watch: [...watch, 'bot.pos.x', 'bot.pos.z', 'bot.vel.x', 'bot.vel.z'] }),
};
// Anything goes: both run around and press keys as they like.
const some = (seed) => () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
for (const seed of [11, 12, 13, 14]) {
  const r = some(seed); let left = 75;
  const keys = (m, f) => ({ forward: [1, 1, 1, 1, 1, 0, -1][Math.floor(r() * 7)], right: [0, 0, 1, -1][Math.floor(r() * 4)], sprint: r() < 0.75, crouch: r() < 0.25, jump: r() < 0.08, toggleHolster: r() < 0.07, ...(r() < 0.3 ? { yaw: +(r() * 6.28).toFixed(3) } : { turn: +((r() - 0.5) * 0.06).toFixed(4) }) });
  runs[`any${seed}`] = go(from(-10 + seed - 11, 8), (m) => { if (!left--) return null; const long = r() < 0.3 ? 1 : 8 + Math.floor(r() * 30), line = [long, keys(m, m.player), keys(m, m.bot)]; if (long > 1) for (const k of [line[1], line[2]]) k.toggleHolster = false; return line; }, { seed, plain: true, every: 5, watch: watch.flatMap((p) => (['airSpeed', 'vel.y', 'stride', 'bodyYaw'].some((k) => p.endsWith(k)) ? [p] : [p, p.replace('player', 'bot')])) });
}
save('movement', runs);
