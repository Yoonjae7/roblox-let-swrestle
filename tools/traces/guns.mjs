// All four guns: shooting, aiming, reloading, the bolt, swapping, putting away. And bullets over long distances.
import { load, save } from '../trace.mjs';
import { play, plain } from '../play.mjs';

const watch = ['aim', 'recoil.pitch', 'recoil.yaw', 'swap', 'swapTo', 'holstered', 'holsterBlend', 'sprinting', 'weapon.id', 'weapon.ammo', 'weapon.mode', 'weapon.cooldown', 'weapon.reloading', 'weapon.inspecting', 'weapon.bolting', 'weapon.needsBolt', 'weapon.spent', 'weapon.reloadNext', 'spare.light', 'spare.heavy', 'spare.sniper'].map((k) => `player.${k}`).concat(['pos.x', 'shield', 'health', 'down'].map((k) => `bot.${k}`), 'bullets'), bullet = ['pos.x', 'pos.y', 'pos.z', 'distance'].map((k) => `bullets.0.${k}`);
const go = (loadout, script, more = {}) => play({ loadout, script, watch, every: 3, ...more, setup: { 'rounds.phase': 'fight', ...more.setup } });
const fire = { fire: true }, aim = { aim: true }, R = { reload: true }, B = { switchMode: true }, X = { toggleHolster: true }, N = { inspect: true }, walk = { right: 1 }, run = { forward: 1, sprint: true };
const clicks = (n, keys, gap = 30, bot) => Array.from({ length: n }, () => [[3, { ...keys, ...fire }, bot], [gap, keys, bot]]).flat();
const left = (n, id = 0) => ({ [`player.guns.${id}.ammo`]: n });

const runs = {
  pistolHip: go(['pistol'], [...clicks(4, {}), ...clicks(6, {}, 6), ...clicks(3, walk, 27, walk), [40]], { every: 1, watch: [...watch, ...bullet] }),
  pistolAimed: go(['pistol'], [[25, aim], ...clicks(10, aim, 28), ...clicks(3, { ...aim, crouch: true }, 28, { crouch: true }), ...clicks(6, aim, 28), [20]], { seed: 2 }),
  pistolAuto: go(['pistol'], [[1, B], [60, { ...fire, tilt: -0.0008 }], [30], [1, { ...B, ...aim }], ...clicks(2, aim), [1, B], [90, { ...aim, ...fire, tilt: -0.001 }], [30, { ...aim, ...fire }], [260]], { seed: 3 }),
  smg: go(['smg'], [[90, { ...fire, tilt: -0.0005 }], [30], [25, aim], [100, { ...aim, ...fire, tilt: -0.0008 }, walk], [150, fire], [290, fire]], { seed: 4 }),
  rifle: go(['rifle'], [[90, { ...fire, tilt: -0.0015 }], [40, aim], [200, { ...aim, ...fire, tilt: -0.0022 }, { right: -1 }], [30]], { seed: 5, watch: [...watch, ...bullet] }),
  sniper: go(['sniper'], [[3, fire], [250], [50, aim], [3, { ...aim, ...fire }], [260, aim], [50, aim, { crouch: true }], [3, { ...aim, ...fire }], [60, aim], [1, { ...aim, ...R }], [30, aim], [1, X], [40], [1, X], [500]], { seed: 6 }),
  ...Object.fromEntries(['pistol', 'smg', 'rifle', 'sniper'].flatMap((id) => [
    [`${id}Reload`, go([id], [[5], [1, R], [380, walk]], { setup: left(3) })],
    [`${id}Empty`, go([id], [[3, fire], [60], [3, fire], [20], [3, fire], [500]], { setup: { ...left(1), 'player.spare.light': 9, 'player.spare.heavy': 9, 'player.spare.sniper': 2 } })],
  ])),
  nothingLeft: go(['pistol'], [[1, R], ...clicks(3, {}), [1, R], [30]], { setup: { ...left(1), 'player.spare.light': 0 } }),
  stopReload: go(['rifle', 'pistol'], [[1, R], [60], [1, X], [70], [1, { slot: 1 }], [40], [1, R], [60], [1, { slot: 0 }], [90], [1, R], [300, run]], { setup: { ...left(4), ...left(4, 1) } }),
  swap: go(['sniper', 'smg'], [[3, fire], [20], [1, { slot: 1 }], [130, fire], [1, { slot: 0 }], [30], [1, { slot: 1 }], [70], [1, { slot: 0 }], [330], [1, { slot: 0 }], [3, fire], [30]], { seed: 7, every: 2 }),
  holster: go(['rifle', 'pistol'], [[1, X], [70], [1, X], [30, fire], [60, fire], [1, X], [60], [1, { slot: 1 }], [60, fire], [20, aim], [1, X], [10], [1, X], [40]], { seed: 8 }),
  inspect: go(['smg', 'pistol'], [[1, N], [60], [3, fire], [30], [1, N], [30, aim], [20], [1, N], [820], [1, N], [20], [1, B], [1, { slot: 1 }], [70], [1, N], [30], [1, B], [30, run]], {}),
  sprint: go(['rifle'], [[60, run], [30, { ...run, ...fire }], [60, run], [1, fire], [40], [50, run], [20, { ...run, ...aim }], [40, run]], { seed: 9 }),
  both: go(['smg'], [[40, { ...fire, right: 1 }, { ...fire, right: 1 }], [150, { ...fire, right: -1 }, { ...fire, ...aim, right: 1 }], [200, { ...aim, ...fire }, { ...fire, ...aim, crouch: true }]], { seed: 10 }),
};

// Anything goes: both walk about and use their guns as they like. Empty hands never fire, aim or guard: that is a punch or a hold, which have their own tests.
const some = (seed) => () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
for (const seed of [21, 22, 23]) {
  const r = some(seed), pick = (chance) => r() < chance; let lines = 32;
  const keys = (f) => {
    const own = { forward: [1, 0, 0, -1][Math.floor(r() * 4)], right: [0, 1, -1][Math.floor(r() * 3)], sprint: pick(0.25), crouch: pick(0.15), jump: pick(0.05), turn: +((r() - 0.5) * 0.002).toFixed(5) }, hands = f.holstered;
    const once = hands ? { toggleHolster: pick(0.4), slot: pick(0.3) ? Math.floor(r() * 2) : -1 } : { toggleHolster: pick(0.04), slot: pick(0.12) ? Math.floor(r() * 2) : -1, reload: pick(0.15), switchMode: pick(0.12), inspect: pick(0.1) };
    return [{ ...own, ...once }, hands || once.toggleHolster ? own : { ...own, fire: pick(0.5), aim: pick(0.4) }];
  };
  let held = null; // each pair of lines: a press of one step, then keys held for a while
  const script = (m) => { if (held) { const line = held; held = null; return line; } if (!lines--) return null; const [a, a2] = keys(m.player), [b, b2] = keys(m.bot); held = [3 + Math.floor(r() * 35), m.player.down ? {} : a2, m.bot.down ? {} : b2]; return [1, a, b]; };
  runs[`any${seed}`] = go([['pistol', 'smg'], ['sniper', 'pistol'], ['rifle', 'sniper']][seed % 3], script, { seed, plain: true, every: 15, setup: { 'player.health': 900, 'bot.health': 900 }, watch: watch.slice(0, -5).flatMap((k) => [k, k.replace('player', 'bot')]).concat('bullets', ...['player', 'bot'].flatMap((id) => ['pos.x', 'pos.y', 'pos.z', 'shield', 'health'].map((k) => `${id}.${k}`))) });
}

// Shot at someone 10 to 350 m away, over the wall of the empty map: drop, drag and falloff.
const { spawnBullet, stepBullets, damageAt } = await load('sim/combat/projectiles.js'), { directionFrom } = await load('sim/combat/shooting.js'), { scopeBlend } = await load('sim/combat/aiming.js');
const { gunSpec } = await load('sim/combat/gunSpec.js'), { createFighter } = await load('sim/fighter/fighter.js'), { useMap } = await load('sim/world/arena.js');
useMap('empty');
const range = [];
for (const gun of ['pistol', 'smg', 'rifle', 'sniper']) for (const far of [10, 30, 60, 120, 350]) for (const up of [0, 0.01]) {
  const spec = gunSpec(gun), events = [], a = createFighter('player', { x: 0, y: 40, z: 0, yaw: 0 }), b = createFighter('bot', { x: 0, y: 40, z: -far, yaw: 0 }), match = { fighters: [a, b], bullets: [], emit: (e) => events.push(e) };
  const pitch = up + (spec.bulletDrop * far) / (2 * spec.bulletSpeed ** 2), path = []; let steps = 0; const flying = spawnBullet(match, a, spec, { x: 0, y: 41.2, z: 0 }, directionFrom(0, pitch));
  while (match.bullets.length) { stepBullets(match, 1 / 120); if (++steps % 20 === 1 || flying.done) path.push({ step: steps, ...plain({ pos: flying.pos, vel: flying.vel, distance: flying.distance }) }); }
  range.push({ gun, far, pitch, steps, path, events: events.map(plain), shield: b.shield, health: b.health });
}
const numbers = { damage: ['pistol', 'smg', 'rifle', 'sniper'].flatMap((gun) => [0, 18, 25, 45, 70, 200, 400].map((far) => ({ gun, far, damage: damageAt(gunSpec(gun), far) }))), scope: [0, 0.5, 0.62, 0.7, 0.85, 1].map((aim) => ({ aim, blend: scopeBlend(aim) })) };
save('guns', { runs, range, numbers });
