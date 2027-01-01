// The talk before a street or elevator fight, from the first step to the first swing: every line, every step they take.
// The lines here are cleaner than the web game's, and how long one stays depends on its letters: so how many the web game's have goes along.
import { load, save } from '../trace.mjs';
import { plain } from '../play.mjs';

const { createMatch, stepMatch } = await load('sim/match.js'), { useMap } = await load('sim/world/arena.js'), { emptyCommand } = await load('sim/fighter/fighter.js'), { lines, answers } = await load('config/talk.js');
const EVERY = 30, tidy = (v) => (typeof v === 'number' ? +v.toFixed(6) + 0 : v ?? '');
export const WATCH = ['player.pos.x', 'player.pos.y', 'player.pos.z', 'player.yaw', 'player.pitch', 'player.bodyYaw', 'player.stride', 'player.fists.up', 'bot.pos.x', 'bot.pos.z', 'bot.yaw', 'bot.pitch', 'bot.bodyYaw', 'bot.fists.up', 'talk.stage', 'talk.turn', 'talk.temper', 'talk.left', 'talk.clock'];
const at = (o, path) => path.split('.').reduce((v, k) => v?.[k], o);

/** pick: which kind of line to take each turn, or null to say nothing. after: how long to think. keys: held all the time. */
function run(scene, level, kinds, { seed = 5, after = 0.7, keys = {}, jump = null, turn = 0, matches = 1 } = {}) {
  useMap(scene); const out = { scene, level, seed, keys, turn, matches: [] }, options = { mode: 'match', level, scene }; let talked;
  for (let n = 0; n < matches; n++) {
    const m = createMatch(seed + n, [], options); m.rng = createMatch(seed + n, [], { mode: 'practice' }).rng; m.brains = {}; m.talked = talked; m.events.length = 0;
    const picks = {}, events = [], rows = []; let yaw = m.player.yaw, step = 0, turnNow = 0;
    while (m.rounds.phase === 'talk') {
      if (++step > 90 * 120) throw new Error('the talk never ends');
      const t = m.talk; let pick = -1;
      if (t?.choices && t.left < 5.5 - after) { const kind = kinds[turnNow++ % kinds.length]; pick = t.choices.findIndex((c) => c.kind === kind); if (pick < 0) { /* say nothing this time */ turnNow--; } else picks[step] = pick; }
      yaw += turn;
      stepMatch(m, { ...emptyCommand(), ...keys, yaw, pitch: 0, pick, jump: jump !== null && step === jump });
      for (const e of m.events) { if (e.type === 'turned') yaw += e.by; events.push({ at: step, ...plain(e) }); }
      m.events.length = 0;
      if (step % EVERY === 0) rows.push(WATCH.map((p) => tidy(at(m, p))).join(','));
    }
    talked = m.talked; out.jump = jump ?? undefined;
    // Turning makes an event every step: only their sum is kept.
    const turned = events.filter((e) => e.type === 'turned').reduce((sum, e) => sum + e.by, 0);
    out.matches.push({ steps: step, picks: Object.entries(picks).map(([s, p]) => [Number(s), p]), turned, events: events.filter((e) => e.type !== 'turned' && e.type !== 'footstep').map(({ text, ...e }) => e), rows, swing: m.talk.swing ?? undefined, last: { player: plain(m.player), bot: plain(m.bot) } });
  }
  return out;
}

const runs = {};
for (const scene of ['street', 'elevator']) for (const level of Object.keys(answers)) for (const kind of ['hot', 'calm']) runs[`${scene}, ${level}, ${kind}`] = run(scene, level, [kind], { seed: 3 + level.length });
for (const scene of ['street', 'elevator']) {
  runs[`${scene}, a bit of everything`] = run(scene, 'normal', ['dry', 'hot', 'calm', 'dry'], { seed: 11, after: 2.2, turn: 0.0004 });
  runs[`${scene}, saying nothing`] = run(scene, 'easy', ['nothing'], { seed: 2 });
  runs[`${scene}, every key held`] = run(scene, 'hard', ['hot'], { seed: 8, keys: { tackle: true, block: true, aim: true, kick: true, crouch: true, forward: 1, sprint: true } });
  runs[`${scene}, skipped early`] = run(scene, 'hard', ['dry'], { jump: 100 });
  runs[`${scene}, skipped late`] = run(scene, 'easy', ['dry'], { jump: 1300 });
  runs[`${scene}, three in a row`] = run(scene, 'easy', ['hot', 'dry'], { seed: 20, matches: 3 });
}
for (let seed = 1; seed <= 3; seed++) runs[`street, seed ${seed}`] = run('street', 'normal', ['hot'], { seed }); // look, bump and laugh all come by
save('talk', { every: EVERY, watch: WATCH, letters: Object.fromEntries(Object.entries(lines).map(([id, text]) => [id, text.length])), runs });
