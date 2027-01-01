// The clinch, the throws on the wheel, and the guillotine.
import { save } from '../trace.mjs';
import { NAMES, record, count, spots, put, toward, random, wild } from './wrestlingKit.mjs';
const out = [], then = (...all) => (...x) => all.forEach((f) => f(...x));
/** a takes b by the neck and holds on. hold(k, cmd, g, t), held(...): keys of each; t counts from taking hold. */
function clinch(name, { seed = 1, far = 1.2, tight = false, map, seconds = 3, guns = [], before, hold = () => {}, held = () => {}, after = () => {} } = {}) {
  let t0 = -1;
  out.push(record({ name, map, seconds, guns, setUp: (match, f) => { put(match, f, spots(random(seed), far, tight)); before?.(f[0], f[1], match); },
    play: (match, [a, b], t, [ca, cb]) => {
      const g = a.grapple; if (!g) { ca.yaw = toward(a, b); ca.aim = t > 0.1 && t0 < 0; return; }
      if (t0 < 0) t0 = t; if (g.clinch) { ca.aim = true; hold(g.clinch, ca, g, t - t0); held(g.clinch, cb, g, t - t0); } else after(g, ca, cb, t - t0);
    }, until: (match, [a], t) => t0 >= 0 && !a.grapple && !a.rising && (match.over = (match.over ?? 0) + 1) > 5 }));
}
const at = (when, keys) => (k, c, g, t) => { if (Math.abs(t - when) < 0.0042) Object.assign(c, typeof keys === 'function' ? keys(k, g) : keys); };
const wheel = (name, when = 0.3) => at(when, { defend: true, wheel: name });
const stop = (k, c) => { c.defend = k.act.kind === 'throw' && Math.abs(k.act.t - 0.2) < 0.0042; };
const standUp = (when) => (g, a, b, t) => { if (t > when && g.ground) (g.a.id === 'player' ? a : b).jump = true; };

clinch('hits from both sides, then lets go', { hold: then(at(0.3, { fire: true }), at(0.9, { kick: true }), (k, c, g, t) => { if (t > 2.4) c.aim = false; }), held: at(1.7, { fire: true }), seconds: 4 });
clinch('covered hits', { seed: 2, hold: then(at(0.4, { fire: true }), at(1, { kick: true }), at(1.8, { fire: true })), held: (k, c) => { c.block = true; }, seconds: 3 });
clinch('nobody there', { seed: 3, far: 3, seconds: 1.5 });
clinch('steps in to take hold', { seed: 4, far: 1.7, seconds: 1.5 });
clinch('breaks out', { seed: 5, held: at(0.5, { right: 1 }), hold: (k, c) => { if (k.escape?.t > 0.2) c.right = -k.escape.key; } });
clinch('breaks out, too slow to follow', { seed: 6, held: at(0.5, { push: -1 }) });
clinch('followed, and hit while open', { seed: 7, held: at(0.5, { right: -1 }), hold: then((k, c) => { if (k.escape?.t > 0.2) c.right = k.escape.key; }, at(0.9, { kick: true })), seconds: 2.5 });
clinch('runs out of breath', { seed: 8, before: (a) => { a.stamina = 12; }, seconds: 3 });
clinch('down to the legs', { seed: 9, hold: at(0.5, { tackle: true }), after: standUp(2.6), seconds: 5.5 });
clinch('down to the legs, sprawled', { seed: 10, hold: at(0.5, { tackle: true }), after: (g, a, b, t) => { b.defend = g.move === 'takedown' && g.clock > 0.15; }, seconds: 4 });
clinch('down to the legs during a knee, neck caught', { seed: 11, hold: then(at(0.4, { kick: true }), at(0.6, { tackle: true })), after: (g, a, b) => { b.aim = true; b.defend = g.move === 'takedown' && g.clock > 0.12; }, seconds: 8 });
clinch('the last hit', { seed: 12, before: (a, b) => { b.shield = 0; b.health = 10; }, hold: at(0.3, { kick: true }), seconds: 2 });
['osoto', 'uchi', 'suplex', 'seoi'].forEach((name, i) => {
  clinch(`throw: ${name}`, { seed: 13 + i, hold: wheel(name), after: standUp(name === 'seoi' ? 3.2 : 2.2), seconds: 4.6 });
  clinch(`throw stopped: ${name}`, { seed: 20 + i, hold: wheel(name), held: stop, seconds: 2.2 });
  clinch(`tired throw: ${name}`, { seed: 25 + i, before: (a) => { a.stamina = 45; }, hold: wheel(name), held: at(0.35, { block: true }), seconds: 1.9 });
  // Picked so that they are moved sideways, forward and back, with the floor on either side.
  const walls = { osoto: [['alley', 600], ['street', 610], ['elevator', 604]], uchi: [['club', 614], ['alley', 610], ['elevator', 605]], suplex: [['club', 607], ['alley', 603], ['elevator', 605]], seoi: [['club', 606], ['elevator', 604]] }[name];
  walls.forEach(([map, seed], n) => clinch(`throw near something solid: ${name}, ${map}`, { seed, far: 1, tight: true, map, hold: wheel(name, 0.1), after: standUp(1.9), seconds: n ? 2 : 3.6 }));
});
const choke = (g, a, b, t) => { if (g.ground?.at === 'darce') a.aim = Math.floor(t * 20) % 2 === 0 || g.ground.act.kind === 'hold'; };
for (const seed of [706, 700]) clinch(`front headlock, rolls ${seed === 706 ? 'a little way' : 'the other way'} beside a wall`, { seed, far: 1, tight: true, hold: wheel('suplex', 0.1), after: choke, seconds: 4.8 });
/** b catches a's neck on the way in. */
function neck(name, { seed = 1, tight, map, seconds = 7, before, top = () => {}, under = () => {} } = {}) {
  let t0 = -1;
  out.push(record({ name, map, seconds, setUp: (match, f) => { put(match, f, spots(random(seed), 1.6, tight)); before?.(f[0], f[1]); }, play: (match, [a, b], t, [ca, cb]) => {
    const g = a.grapple; if (!g) { ca.yaw = toward(a, b); ca.tackle = t > 0.05 && t < 0.3 && t0 < 0; return; }
    if (t0 < 0) t0 = t; cb.aim = true; if (!g.ground) { cb.defend = Math.abs(t - t0 - 0.1) < 0.0042; return; }
    const s = g.ground, on = g.a === a; top(s, on ? ca : cb, g, t - t0); under(s, on ? cb : ca, g, t - t0);
  }, until: (match, [a], t) => t0 >= 0 && !a.grapple && !a.rising && (match.over = (match.over ?? 0) + 1) > 5 }));
}
neck('guillotine to the end', { seed: 31, before: (a) => { a.health = 25; }, seconds: 7 });
neck('guillotine: postures out', { seed: 32, top: (s, c, g, t) => { if (s.at === 'guillotine' && t > 2.8) c.right = 1; if (t > 4.3) c.jump = true; }, seconds: 6 });
neck('guillotine: postures and is followed', { seed: 33, top: (s, c, g, t) => { if (s.at === 'guillotine' && t > 2.8 && t < 3) c.right = -1; }, under: (s, c, g, t) => { if (s.escape?.t > 0.3) c.right = s.escape.key; c.aim = t < 4; }, seconds: 6 });
neck('guillotine: rolled over into the mount', { seed: 34, under: (s, c, g, t) => { if (!g.turned) c.tackle = t > 3; }, top: (s, c, g, t) => { if (g.turned && t > 5) c.jump = true; }, seconds: 6.5 });
neck('guillotine: rolled over beside a wall', { seed: 35, tight: true, map: 'alley', under: (s, c, g, t) => { if (!g.turned) { c.tackle = t > 3; c.right = -1; } }, seconds: 5 });
for (let i = 0; i < 1; i++) out.push(record({ name: `anything ${i + 1}`, map: ['club', 'alley'][i], seconds: 5, setUp: (match, f) => put(match, f, spots(random(80 + i), 1.4, true)), play: wild(90 + i, { dive: 0.15, clinch: 0.95 }) }));
console.log(count(out)); save('wrestlingClinch', { names: NAMES, fights: out });
