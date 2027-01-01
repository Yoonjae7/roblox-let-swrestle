// Tackle, flying tackle, sprawl, the throw after it, and a gun thrown down first.
import { save } from '../trace.mjs';
import { NAMES, record, count, spots, put, toward, random } from './wrestlingKit.mjs';
const out = [], since = (g) => (g ? (g.clock - 0.05) / 1.1 : -1);
/** Runs at them and tackles at `at` seconds. answer(t since the hands took hold, cmd, g, diving) is what the other one does. */
function tackle(name, { seed = 1, far = 2.4, tight = false, clear = false, map, seconds = 4, guns = [], sprint = false, at = 0.1, before, answer = () => {}, top = () => {}, away = false, aside = 0 } = {}) {
  let held = -1;
  const r = record({ name, map, seconds, guns, setUp: (match, f) => { put(match, f, spots(random(seed), far, tight, clear)); before?.(f[0], f[1], match); },
    play: (match, [a, b], t, [ca, cb]) => {
      const g = a.grapple; held = g ? held + 1 : -1;
      if (!g) { ca.yaw = toward(a, b) + aside; if (sprint) { ca.forward = 1; ca.sprint = true; } ca.tackle = Math.abs(t - at) < 0.0042; if (away) cb.right = 1; }
      answer(held / 120, cb, g, !!a.tackle?.diving, t); if (g) top(held / 120, ca, g);
    }, until: (match, [a], t) => t > 1.2 && !a.grapple && !a.tackle && !a.rising && !match.items.some((i) => i.flying) && (match.over = (match.over ?? 0) + 1) > 10 });
  out.push(r);
}
const press = (at, more = {}) => (t, c) => { if (Math.abs(t - at) < 0.0042) Object.assign(c, { block: true, ...more }); };
const then = (...all) => (...x) => all.forEach((f) => f(...x));
const up = (at) => (t, c) => { if (Math.abs(t - at) < 0.0042) c.jump = true; };

tackle('takedown, then up again', { top: up(1.8), seconds: 4.4 });
tackle('sprawl', { seed: 2, answer: press(0.15) });
tackle('sprawl, last moment', { seed: 3, answer: press(35 / 120) });
tackle('sprawl, one step too late', { seed: 3, answer: press(38 / 120), seconds: 1.5 });
tackle('F during the dive', { seed: 4, far: 3.2, answer: (t, c, g, diving) => { c.block = diving; } });
tackle('sprawl and throw', { seed: 5, answer: then(press(0.1), press(1.0, { tackle: true })) });
tackle('sprawl, throw and drop on them', { seed: 6, answer: then(press(0.1), press(1.0, { tackle: true }), (t, c, g) => { if (g?.move === 'seoi' && g.landed) c.tackle = true; if (t > 3.6) c.jump = true; }), seconds: 5.2 });
tackle('neck caught', { seed: 7, answer: (t, c) => { c.aim = true; if (Math.abs(t - 0.1) < 0.0042) c.block = true; }, seconds: 3 });
tackle('neck caught during the dive', { seed: 8, far: 3.2, answer: (t, c, g, diving) => { c.block = diving; c.aim = true; if (g?.ground) c.aim = false; }, seconds: 3.6 });
tackle('tired ones have less time', { seed: 9, before: (a, b) => { b.stamina = 20; }, answer: press(0.17), seconds: 1.5 });
tackle('too tired to sprawl late', { seed: 9, before: (a, b) => { b.stamina = 20; }, answer: press(0.2), seconds: 1.5 });
tackle('behind a high guard', { seed: 10, answer: (t, c) => { c.block = t < 0; if (Math.abs(t - 0.1) < 0.0042) c.defend = true; }, seconds: 1.5 });
tackle('dazed', { seed: 11, before: (a, b) => { b.fists.stun = 2; }, answer: press(0.05), seconds: 1.5 });
tackle('the slam is the last hit', { seed: 12, before: (a, b) => { b.health = 5; }, seconds: 5 });
tackle('the throw is the last hit', { seed: 13, before: (a) => { a.health = 5; }, answer: then(press(0.1), press(1.0, { tackle: true })), seconds: 5 });
tackle('too tired to dive', { seed: 14, before: (a) => { a.stamina = 20; }, seconds: 0.5 });
tackle('dive past them', { seed: 15, far: 2.6, aside: 1.2, seconds: 2 });
tackle('dive bends after them', { seed: 16, far: 2.6, away: true, aside: 0.2, seconds: 2 });
tackle('gun thrown down first', { seed: 17, guns: ['pistol'], seconds: 2.2 });
tackle('gun thrown down near a wall, another one kept', { seed: 18, tight: true, guns: ['pistol', 'smg'], answer: press(0.1), seconds: 2.6 });
tackle('flying tackle', { seed: 19, far: 6, sprint: true, clear: true, at: 0.6, seconds: 2.4 });
tackle('flying tackle with a gun in hand', { seed: 20, far: 6.5, sprint: true, clear: true, at: 0.6, guns: ['pistol'], seconds: 2.4 });
tackle('flying tackle into nothing', { seed: 21, far: 6, sprint: true, clear: true, at: 0.5, aside: 0.9, seconds: 3 });
tackle('flying tackle at someone by a wall', { seed: 23, far: 5, sprint: true, clear: true, at: 0.5, tight: true, map: 'street', seconds: 2 });
tackle('no room in front or behind', { seed: 110, far: 1.1, tight: true, top: up(1.7), seconds: 3.6 });
const maps = ['club', 'street', 'alley', 'empty', 'elevator'], rng = random(5);
for (let i = 0; i < 15; i++) {
  const map = maps[i % 5], small = map === 'elevator', kind = i % 4;
  tackle(`near something solid ${i + 1}, ${map}`, { seed: 100 + i, tight: true, map, far: small ? 1.3 : 1.2 + rng() * 1.6, seconds: kind === 1 ? 4 : 2.8, top: kind === 0 ? up(1.7) : undefined,
    answer: kind === 1 ? then(press(0.1), press(1.0, { tackle: true })) : kind === 2 ? press(0.12) : kind === 3 ? press(0.12, { aim: true }) : undefined });
}
console.log(count(out)); save('wrestling', { names: NAMES, fights: out });
