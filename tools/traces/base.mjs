import { load, save } from '../trace.mjs';
const arena = await load('sim/world/arena.js'), C = await load('sim/world/collision.js'), { rayFighter } = await load('sim/fighter/hitboxes.js'), { gunSpec } = await load('sim/combat/gunSpec.js'), { createMatch } = await load('sim/match.js');
const rng = createMatch(7).rng, r = (a, b) => a + (b - a) * rng(), out = { random: [], ground: [], push: [], rays: [], bodies: [], guns: {} };
const fresh = createMatch(7).rng; for (let i = 0; i < 20; i++) out.random.push(fresh());
arena.useMap('club'); const { boxes } = arena.ARENA;
for (let i = 0; i < 300; i++) {
  const pos = { x: r(-15, 15), y: r(0, 1.5), z: r(-15, 15) }, vel = { x: r(-6, 6), y: 0, z: r(-6, 6) }, before = { pos: { ...pos }, vel: { ...vel } }, g = C.findGround(pos, 0.28, boxes, 0.32);
  C.resolveCircle(pos, vel, 0.35, boxes, 0.32); out.push.push({ before, pos, vel, height: g.height, on: g.box?.kind ?? 'floor', surface: arena.surfaceAt(before.pos.x, before.pos.z) });
  const d = { x: r(-1, 1), y: r(-0.5, 0.3), z: r(-1, 1) }, n = Math.hypot(d.x, d.y, d.z); d.x /= n; d.y /= n; d.z /= n;
  const o = { x: r(-3, 3), y: 1.6, z: r(-14, 14) }, h = C.rayWorld(o, d, boxes, 60), f = { pos: { x: o.x + d.x * 4, y: 0, z: o.z + d.z * 4 }, bodyYaw: r(-3, 3), crouch: rng(), down: false }, b = rayFighter(o, d, f, 60);
  out.rays.push({ o, d, hit: h ? { dist: h.dist, normal: h.normal } : false }); out.bodies.push({ o, d, f, hit: b ? { dist: b.dist, normal: b.normal, part: b.part } : false });
}
for (const id of ['pistol', 'smg', 'rifle', 'sniper']) out.guns[id] = gunSpec(id); out.auto = gunSpec('pistol', 1);
save('base', out);
