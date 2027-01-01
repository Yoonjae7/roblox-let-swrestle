// The web game's own opponents fighting each other: what they press in every step, where they look, and how they are doing.
// tests/computer.test.luau lets the Luau ones fight the same fights, with the same random numbers.
// There is no gun table, no hidden gun and no trash talk: Roblox doesn't have those yet. Some fights have things lying on the floor instead.
import { load, save } from '../trace.mjs';

Math.hypot = (...v) => Math.sqrt(v.reduce((sum, x) => sum + x * x, 0)); // as Luau does it: see `plain` in play.mjs
const { createMatch, STEP } = await load('sim/match.js'), { useMap } = await load('sim/world/arena.js'), { opponentCommand } = await load('sim/opponent/opponent.js');
const { stepFighter, blendHolster, emptyCommand } = await load('sim/fighter/fighter.js'), { stepWeapon, createWeaponState } = await load('sim/combat/weapon.js'), { CONFIG } = await load('config.js'), { stepFists } = await load('sim/combat/fists.js'), { stepBullets } = await load('sim/combat/projectiles.js');
const { stepTackle, answerTackle, stepGrapples } = await load('sim/grapple/tackle.js'), { stepReach } = await load('sim/grapple/clinch.js'), { stepItems, pickUp } = await load('sim/world/items.js'), { stepRounds } = await load('sim/rounds.js');
const EVERY = 15, SIDES = ['player', 'bot'], tidy = (v) => String(+v.toFixed(6) + 0);

/** Only what is pressed, always in the same order. */
const pressed = (cmd) => Object.keys(cmd).sort().filter((k) => k !== 'yaw' && k !== 'pitch' && cmd[k] && !((k === 'slot' || k === 'pick') && cmd[k] === -1)).map((k) => (cmd[k] === true ? k : `${k}=${cmd[k]}`)).join(' ');

/** One round, or `seconds` of it. levels: who is played by the computer; the other one stands there. lying: [gun or kind of bullets, x, z]. */
function fight({ map = 'club', seed = 1, loadout = ['pistol'], levels, seconds = 25, setup = {}, lying = [] }) {
  useMap(map);
  const m = createMatch(seed, loadout, { mode: 'match' }), keys = { player: [], bot: [] }, last = {}, rows = [], seen = {}; let step = 0;
  m.brains = levels; m.items = lying.map(([id, x, z]) => ({ pos: { x, y: 0, z }, ...(CONFIG.ammo[id] ? { kind: 'ammo', type: id, wait: 0 } : { kind: 'gun', loose: true, flying: false, weapon: createWeaponState(id) }) })); m.rounds.phase = 'fight'; m.events.length = 0;
  for (const [path, v] of Object.entries(setup)) { const names = path.split('.'), end = names.pop(); names.reduce((o, k) => o[k], m)[end] = v; }
  while (step < seconds * 120 && m.rounds.phase === 'fight') {
    step++; m.time += STEP; const wishes = {};
    for (const f of m.fighters) { // the same as stepMatch, which keeps the commands to itself
      const raw = levels[f.id] ? opponentCommand(f, m) : { ...emptyCommand(), yaw: f.yaw }, now = pressed(raw);
      if (now !== (last[f.id] ?? '')) { last[f.id] = now; keys[f.id].push(`${step} ${now}`.trim()); }
      if (step % EVERY === 0) rows.push([raw.yaw, raw.pitch, f.pos.x, f.pos.z, f.shield + f.health, f.stamina].map(tidy).join(' '));
      const wish = wishes[f.id] = { ...raw, defend: !!(raw.defend || (raw.block && !f.blockHeld)) }; f.blockHeld = !!raw.block;
      if (f.grapple) { Object.assign(f.prevPos, f.pos); f.yaw = wish.yaw; f.pitch = wish.pitch; blendHolster(f, STEP); answerTackle(f, wish); continue; }
      const cmd = stepTackle(f, wish, STEP, m);
      if (f.grapple) continue;
      stepFighter(f, cmd, STEP, m.fighters, m.emit);
      if (f.rising > 0) continue;
      stepFists(f, cmd, STEP, m); stepReach(f, cmd, STEP, m);
      if (!f.grapple) stepWeapon(f, cmd, STEP, m);
    }
    stepGrapples(m, STEP); stepItems(m, m.player, wishes.player, STEP); pickUp(m, m.bot, wishes.bot); stepBullets(m, STEP);
    stepRounds(m, STEP, () => {}, emptyCommand());
    for (const e of m.events) seen[e.type] = (seen[e.type] ?? 0) + 1;
    m.events.length = 0;
  }
  return { map, seed, loadout, levels, setup, lying, steps: step, every: EVERY, keys: Object.fromEntries(SIDES.map((id) => [id, keys[id].join('\n')])), rows, events: seen };
}

// Nobody tries a hold on someone with that much health, so the wrestling runs have the usual health behind a thick shield.
const shield = (n = 3000) => ({ 'player.shield': n, 'bot.shield': n }), long = (n = 900) => ({ 'player.health': n, 'bot.health': n }), few = { 'player.spare.light': 0, 'bot.spare.light': 0 }, both = (a, b = a) => ({ player: a, bot: b });
const runs = {
  pistols: fight({ seed: 1, levels: both('normal'), setup: long() }),
  smgAndPistol: fight({ seed: 2, map: 'alley', loadout: ['smg', 'pistol'], levels: both('hard', 'easy'), setup: long() }),
  rifle: fight({ seed: 3, map: 'street', loadout: ['rifle'], levels: both('easy', 'hard'), setup: long() }),
  sniper: fight({ seed: 4, loadout: ['sniper', 'pistol'], levels: both('hard', 'normal'), setup: long() }),
  lastBullets: fight({ seed: 5, levels: both('normal', 'hard'), setup: { ...long(), ...few } }),
  fistsElevator: fight({ seed: 6, map: 'elevator', loadout: [], levels: both('normal'), setup: shield(), seconds: 30 }),
  fistsStreet: fight({ seed: 7, map: 'street', loadout: [], levels: both('hard'), setup: long() }),
  fistsClub: fight({ seed: 8, loadout: [], levels: both('easy', 'hard'), setup: shield(), seconds: 40 }),
  alone: fight({ seed: 9, levels: { player: 'normal' }, setup: long() }),
  gunsOnTheFloor: fight({ seed: 11, loadout: [], levels: both('normal', 'hard'), setup: long(), lying: [['smg', 3, 2], ['rifle', -3, -2], ['light', 2, 5], ['heavy', -2, -6]] }),
  betterGun: fight({ seed: 12, map: 'street', levels: both('hard', 'normal'), setup: { ...long(), ...few, 'player.weapon.ammo': 5 }, lying: [['rifle', -1, 2], ['smg', -3, -3], ['light', -2, 0]] }),
  knockdowns: fight({ seed: 13, map: 'empty', loadout: [], levels: both('hard'), seconds: 60, setup: { 'bot.pos.z': 5, ...shield() } }),
  lookingForThem: fight({ seed: 14, loadout: [], levels: { bot: 'hard' }, seconds: 30, setup: { 'player.pos.x': 9, 'player.pos.z': -9, ...long() } }),
  wrestling: fight({ seed: 15, map: 'street', loadout: [], levels: both('hard', 'normal'), seconds: 60, setup: { 'bot.pos.z': 1, ...shield() } }),
  toTheEnd: fight({ seed: 10, levels: both('hard', 'normal'), seconds: 60 }),
};
if (process.env.TRY) console.log(Object.entries(runs).map(([k, r]) => `${k}: ${r.steps} steps, ${r.keys.player.length + r.keys.bot.length + r.rows.join().length} bytes, ${JSON.stringify(r.events)}`).join('\n'));
save('computer', { runs });
