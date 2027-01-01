// Whole rounds: the countdown, winning, drawing, the clock, the next round, the winner. And getting up again in practice.
import { load, save } from '../trace.mjs';
import { play } from '../play.mjs';

const rounds = await load('sim/rounds.js');
const watch = ['phase', 'round', 'wins.player', 'wins.bot', 'winner', 'how', 'why', 'champion', 'history', ...['hits', 'takedowns', 'finishes'].flatMap((k) => [`stats.player.${k}`, `stats.bot.${k}`])].map((k) => `rounds.${k}`)
  .concat(['pos.x', 'pos.y', 'pos.z', 'shield', 'health', 'down', 'safe', 'holsterBlend', 'stamina', 'weapon.ammo'].flatMap((k) => [`player.${k}`, `bot.${k}`]), 'bullets');
const go = (script, more = {}) => play({ script, watch, ...more });
const fire = { fire: true }, aim = { aim: true }, steps = (s) => Math.ceil(s * 120), INTRO = 4.2, NEXT = 3.4 + 3.2, fight = { 'rounds.phase': 'fight' };
const click = (n, me, them) => Array.from({ length: n }, () => [[3, me && { ...me, ...fire }, them && { ...them, ...fire }], [30, me, them]]).flat();

const runs = {
  // Keys pressed before the bell do nothing. Then the whole match, first to three.
  whole: go([[steps(INTRO) - 20, { ...fire, forward: 1, turn: 0.001 }], [40, { yaw: 0 }], ...click(17, aim), [steps(NEXT), { yaw: 0 }], ...click(5, { crouch: true }, aim), ...click(14, null, aim), [steps(NEXT)], ...click(18, aim, { forward: 1 }), [steps(NEXT)], ...click(18, aim), [700]], { loadout: ['pistol'], seed: 5 }),
  both: go([[60, aim, aim], [3, { ...aim, ...fire }, { ...aim, ...fire }], [60], [steps(NEXT) + 60]], { setup: { ...fight, 'player.shield': 0, 'bot.shield': 0, 'player.health': 1, 'bot.health': 1 }, loadout: ['sniper'], seed: 3 }),
  trade: go([[10], [1, { ...aim }, aim], [60, aim, aim], [4, { ...aim, ...fire }, aim], [3, aim, { ...aim, ...fire }], [60], [200]], { setup: { ...fight, 'player.shield': 0, 'bot.shield': 0, 'player.health': 1, 'bot.health': 1 }, loadout: ['sniper'], seed: 4 }),
  timeHealth: go([[60], [60], [steps(NEXT)]], { setup: { ...fight, 'rounds.left': 0.5, 'player.health': 40, 'bot.health': 41.6 } }),
  timeShield: go([[130]], { setup: { ...fight, 'rounds.left': 0.5, 'player.shield': 50, 'bot.shield': 48 } }),
  timeDraw: go([[130], [steps(NEXT)]], { setup: { ...fight, 'rounds.left': 0.5, 'player.health': 50.3, 'bot.health': 50 } }),
  // In the web game the one you shoot at in practice has empty hands, so its gun isn't compared.
  practice: go([[20, aim], ...click(17, aim), [400]], { mode: 'practice', watch: ['pos.x', 'pos.z', 'shield', 'health', 'down', 'downTime'].flatMap((k) => [`player.${k}`, `bot.${k}`]).concat('rounds.phase', 'player.weapon.ammo') }),
  farFromSpawn: go([[20, aim], [3, { ...aim, ...fire }], [400]], { mode: 'practice', setup: { 'bot.pos.z': -2, 'bot.shield': 0, 'bot.health': 5 }, watch: ['bot.pos.x', 'bot.pos.z', 'bot.shield', 'bot.health', 'bot.down', 'bot.downTime'] }),
};
for (const name of ['practice', 'farFromSpawn']) { const { bot } = runs[name].last; for (const k of ['weapon', 'holstered', 'holsterBlend']) delete bot[k]; }
const maps = [['match', null, 'yard'], ['match', 'alley', 'yard'], ['match', 'nowhere', 'elevator'], ['practice', null, 'yard'], ['match', null, 'nowhere']].map(([mode, asked, scene]) => ({ mode, asked, scene, map: rounds.mapFor(mode, asked, scene) }));
save('match', { runs, maps });
