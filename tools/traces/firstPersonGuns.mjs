// The same as firstPerson.mjs for the other guns: single moments of every move, and two rounds of play
// with two guns each, changing between them.   -> tests/traces/firstPersonGuns.luau
import fs from 'node:fs';
import { load, save } from '../trace.mjs';

const arena = await load('sim/world/arena.js'); arena.useMap('club');
const THREE = await load('../node_modules/three/build/three.module.js'), { ViewModel } = await load('view/firstPerson/viewModel.js'), { createMatch, stepMatch, STEP } = await load('sim/match.js'), { emptyCommand } = await load('sim/fighter/fighter.js'), { gunSpec } = await load('sim/combat/gunSpec.js');
const random = (() => { let a = 20270102; return () => { a = (a * 48271) % 2147483647; return a / 2147483647; }; })();
const thrown = []; Math.random = () => { const v = Number(random().toFixed(6)); thrown.push(v); return v; };
const view = new ViewModel(['pistol', 'smg', 'rifle', 'sniper']), P = new THREE.Vector3(), Q = new THREE.Quaternion(), S = new THREE.Vector3();
const tidy = (v) => Number(v.toFixed(6)) + 0, short = (v) => Number(v.toFixed(4)) + 0, place = (o) => { o.matrixWorld.decompose(P, Q, S); Q.normalize(); return [...P.toArray(), ...Q.toArray()].map(short); };
const places = () => { view.scene.updateMatrixWorld(true); const { rig: { gun }, root, hands } = view; return [root, gun.root, gun.slide, gun.trigger, gun.magazine, ...[hands.right, hands.left].flatMap((a) => [a.mesh, a.fore, a.upper])].map(place); };
const fingers = () => [view.hands.right, view.hands.left].map((a) => [...a.fingers.map((b) => b[2]), a.thumb[2]].map(place));
const see = (o) => { for (; o; o = o.parent) { if (!o.visible) return 0; if (o === view.rig.gun.root) break; } return 1; };
/** Round in the chamber, rounds in the magazine; for the bolt rifle also the empty case, and what the fingers hold. */
const shown = () => { const { gun, rounds } = view.rig, own = gun.loose; return [see(gun.round), see(rounds[0]), ...(own ? [see(gun.slide.children.at(-1)), see(own.children[0]), see(own.children[1])] : [])]; };
const bolt = () => { const { gun } = view.rig; return gun.loose && { round: place(gun.round), taken: place(gun.loose) }; };
const sling = () => { const o = view.rig.gun.root.getObjectByName('sling'); if (!o) return undefined; const p = o.geometry.attributes.position.array; return [3, 9, 13, 17, 22].map((i) => [0, 1, 2].map((a) => short((p[i * 12 + a] + p[i * 12 + 3 + a] + p[i * 12 + 6 + a] + p[i * 12 + 9 + a]) / 4))); };

// ---- Moments ----
const moments = [], still = { aim: 0, sprinting: false, sliding: false, grounded: true, holsterBlend: 0, swap: 0 };
for (const id of ['smg', 'rifle', 'sniper']) {
  const spec = gunSpec(id), weapon = { id, mode: 0, ammo: spec.magazine, reloading: 0, reloadLength: 1, reloadFromEmpty: false, inspecting: 0, bolting: 0, spent: false, sinceShot: 99 };
  const look = (name, me, time = 0) => { view.use(id); Object.assign(view, { trigger: 0, slideTime: 1, inspectTime: 9, wasDropped: true, lowered: 0, goingDown: 0, awayView: null }); for (const s of view.springs) s.x = s.v = 0; view.update(0, me, 0, 0, 0, 0, time); moments.push({ name, me, time, at: places(), tips: fingers(), shown: shown(), bolt: bolt() }); };
  const at = (length) => tidy(random() * length) || 0.001;
  look('hip', { ...still, weapon }); look('aimed', { ...still, aim: 1, weapon }); look('half aimed', { ...still, aim: 0.4, weapon }, 3);
  for (let i = 0; i < 8; i++) look('away', { ...still, swap: tidy(random()), weapon }, tidy(random() * 20));
  for (const [name, length, n, more] of [['reload', spec.reloadTime, 16, {}], ['reloadEmpty', spec.reloadEmptyTime, 22, { ammo: 0, reloadFromEmpty: true }]]) for (let i = 0; i < n; i++) look(name, { ...still, weapon: { ...weapon, ...more, reloading: tidy((1 - (i + random()) / n) * length) || 0.001, reloadLength: length } }, tidy(random() * 20));
  for (let i = 0; i < 30; i++) look('inspect', { ...still, weapon: { ...weapon, inspecting: tidy((1 - (i + random()) / 30) * spec.inspectTime) || 0.001 } }, tidy(random() * 20));
  for (let i = 0; i < 12; i++) look('inspect dry', { ...still, weapon: { ...weapon, ammo: 0, inspecting: tidy((1 - (i + random()) / 12) * spec.inspectTime) || 0.001 } }, at(20));
  if (!spec.bolt) continue;
  for (let i = 0; i < 24; i++) look('bolt', { ...still, weapon: { ...weapon, ammo: 3, spent: i < 9, bolting: tidy((1 - (i + random()) / 24) * spec.bolt.time) || 0.001 } }, tidy(random() * 20));
  for (let i = 0; i < 8; i++) look('inspect spent', { ...still, weapon: { ...weapon, ammo: 2, spent: true, inspecting: tidy((1 - (i + random()) / 8) * spec.inspectTime) || 0.001 } }, at(20));
}

// ---- Play ----
const near = (t, at) => Math.abs(t - at) < 0.0045, within = (t, a, b) => t > a && t < b;
const plays = [
  { guns: ['smg', 'rifle'], seconds: 15, script: (t) => ({
    forward: within(t, 0.5, 2) ? 1 : 0, sprint: within(t, 1.2, 2), aim: within(t, 2.2, 3.4) || within(t, 8, 9), jump: near(t, 1), fire: within(t, 2.6, 3.1) || within(t, 8.2, 9.3), reload: near(t, 3.5) || near(t, 9.5),
    slot: near(t, 5.6) ? 1 : near(t, 7) ? 0 : near(t, 7.1) ? 1 : -1, toggleHolster: near(t, 6.2) || near(t, 6.32) || near(t, 6.6), inspect: near(t, 12.1), }) },
  { guns: ['sniper', 'pistol'], seconds: 23, script: (t) => ({
    forward: within(t, 0.5, 1.6) ? 1 : 0, sprint: within(t, 0.9, 1.6), aim: within(t, 1.9, 7), fire: within(t, 2.5, 2.55) || within(t, 4.6, 4.65) || within(t, 15.8, 15.85) || within(t, 17.3, 17.35), reload: near(t, 7.2),
    slot: near(t, 10.4) ? 1 : near(t, 12) ? 0 : near(t, 16.2) ? 1 : near(t, 16.4) ? 0 : -1, toggleHolster: near(t, 13) || near(t, 13.35) || near(t, 13.9) || near(t, 14.8), inspect: near(t, 19), }) },
];
for (const play of plays) {
  const match = createMatch(3, play.guns, { mode: 'practice' }), me = match.player, frames = [], sounds = []; thrown.length = 0;
  for (const s of view.springs) s.x = s.v = 0; Object.assign(view, { trigger: 1, wasDropped: false, sprint: 0, move: 0, slide: 0, lowered: 0, goingDown: 0, awayView: null, playSound: (n) => sounds.push(n) }); view.use(play.guns[0]); view.slideTime = 1;
  for (const o of view.shells) o.life = 0; for (const r of Object.values(view.rigs)) { r.oldMagazine.life = 0; for (const s of r.shells ?? []) s.life = 0; }
  let phase = 0, yaw = me.yaw, pitch = 0; const seen = new Set();
  for (let n = 0; n < 60 * play.seconds; n++) {
    const t = n / 60, dx = Math.round((random() - 0.5) * (Math.sin(t * 3) > 0 ? 60 : 4)), dy = Math.round((random() - 0.5) * 20), events = []; yaw -= dx * 0.0022; pitch = Math.max(-1, Math.min(1, pitch - dy * 0.0022));
    for (let i = 0; i < 2; i++) {
      stepMatch(match, { ...emptyCommand(), yaw, pitch, ...play.script(t + i * STEP) });
      for (const e of match.events) { // as in gameView.js
        if (e.id !== 'player') continue; const from = thrown.length;
        if (e.type === 'shot') view.onShot(); else if (e.type === 'land') view.onLand(e.impact); else if (e.type === 'jump') view.onJump(); else if (['magOut', 'magIn', 'slideBack', 'slideForward', 'boltLift', 'boltPull', 'shellOut', 'boltPush', 'boltLock'].includes(e.type)) view.onReloadBeat(e.type); else continue;
        const bolted = gunSpec(me.weapon.id).bolt; seen.add(e.type);
        events.push({ type: e.type, impact: e.impact, random: e.type === 'shot' ? [thrown[from], ...(bolted ? [] : thrown.slice(-6))] : e.type === 'shellOut' ? thrown.slice(-6) : undefined });
      }
      match.events.length = 0;
    }
    const speed = Math.hypot(me.vel.x, me.vel.z), w = me.weapon; phase += (me.stride * Math.PI - phase) * (1 - Math.exp(-30 / 60)); sounds.length = 0;
    view.update(1 / 60, me, speed, dx, dy, phase, match.time); seen.add(w.id); if (w.inspecting) seen.add('inspect'); if (me.holsterBlend > 0.9) seen.add('away');
    const cases = [...view.shells, ...Object.values(view.rigs).flatMap((r) => r.shells ?? [])].filter((o) => o.life > 0), old = Object.values(view.rigs).map((r) => r.oldMagazine).find((o) => o.life > 0);
    for (const o of [...cases, ...(old ? [old] : [])]) o.mesh.updateMatrixWorld(true);
    const full = (n % 45 === 0 || (events.length > 0 && events[0].type !== 'shot')) && view.root.visible, exact = (v) => Number(v.toPrecision(6));
    frames.push({ gun: w.id, me: [me.aim, me.sprinting ? 1 : 0, me.sliding ? 1 : 0, me.grounded ? 1 : 0, me.holsterBlend, me.swap, w.mode, w.ammo, w.reloading, w.reloadLength, w.reloadFromEmpty ? 1 : 0, w.sinceShot, w.bolting, w.spent ? 1 : 0].map((v) => exact(v ?? 0)), look: w.inspecting || undefined, view: [speed, dx, dy, phase, match.time].map(exact), events: events.length ? events : undefined, sounds: sounds.length ? [...sounds] : undefined,
      root: n % 6 ? undefined : [...view.root.position.toArray(), view.root.rotation.x, view.root.rotation.y, view.root.rotation.z].map(tidy), shown: [view.root.visible ? 1 : 0, view.rig.root.visible ? 1 : 0, ...shown()], at: full ? places() : undefined, sling: full ? sling() : undefined,
      cases: cases.length, shells: cases.length && n % 20 === 0 ? cases.map((o) => place(o.mesh)) : undefined, old: old ? (n % 10 === 0 ? place(old.mesh) : true) : undefined });
  }
  for (const what of [...play.guns, 'shot', 'magIn', 'inspect', 'away', ...(play.guns[0] === 'sniper' ? ['shellOut', 'boltLock'] : [])]) if (!seen.has(what)) throw new Error(`${play.guns}: the script never comes to ${what}`);
  play.frames = frames; delete play.script;
}
save('firstPersonGuns', { moments, plays });
const file = new URL('../../tests/traces/firstPersonGuns.luau', import.meta.url); fs.writeFileSync(file, fs.readFileSync(file, 'utf8').replace(/\n\t+/g, '\n')); // a third smaller
