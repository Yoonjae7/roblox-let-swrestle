// Starts a fight on the ground, for wrestlingGround.mjs and wrestlingRolls.mjs, and the ways to play it.
import { record, spots, put, toward, random } from './wrestlingKit.mjs';
export const out = [];
/** b lies knocked down, a jumps on. round: where a comes from, 0 the feet. Then top(s, cmd, g, t) and bottom(...) press keys. */
export function floor(name, { seed = 1, tight = false, map, seconds = 6, round = 0, guns = [], before, top = () => {}, bottom = () => {}, yaw = 0 } = {}) {
  let since = 0;
  out.push(record({ name, map, seconds, guns, setUp: (match, f) => {
    const [a, b] = f, rng = random(seed), [p, q] = spots(rng, 1.1, tight); put(match, f, [p, q]); b.bodyYaw = b.yaw = b.yaw + round; b.fists.floored = true; b.rising = b.riseTime = 2.2; before?.(a, b, match);
  }, play: (match, [a, b], t, [ca, cb]) => {
    const g = a.grapple; if (!g?.ground) { ca.yaw = toward(a, b); ca.tackle = !a.grapple && b.fists.floored && t > 0.1; return; }
    const s = g.ground, on = g.a === a; since = s.act.t; const was = g.turned ?? 0;
    top(s, on ? ca : cb, g, t, was, since); bottom(s, on ? cb : ca, g, t, was, since); if (yaw && t < 0.5) { ca.yaw += yaw * 0.02; }
  }, until: (match, [a], t) => t > 1.5 && !a.grapple && (match.over = (match.over ?? 0) + 1) > 5 }));
}
export const climb = (to) => (s, c) => { c.tackle = s.act.kind === 'idle' && s.at !== to; };
export const then = (...all) => (...x) => all.forEach((f) => f(...x));
export const strikes = (s, c, g, t) => { c.fire = s.act.kind === 'idle' && Math.floor(t * 30) % 2 === 0; };
export const hold = (at) => (s, c, g, t) => { climb(at)(s, c); c.aim = s.at === at && !['lose', 'stand'].includes(s.act.kind) && t > 0.9; };
export const follow = (right = 1, when = 0.25) => (s, c) => { if (s.escape && !s.escape.by && s.escape.t > when) c.right = s.escape.key * right; };
export const shrimp = (way, from = 1) => (s, c, g, t) => { if (t > from && !s.escape) c.right = way; };
export const leave = (at) => (s, c, g, t) => { if (t > at) c.jump = true; };
