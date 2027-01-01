// What the web game's own first-person view does with the pistol: single moments of every move, and
// fourteen seconds of play frame by frame.
import path from 'node:path';
import { load, save } from '../trace.mjs';

const arena = await load('sim/world/arena.js'); arena.useMap('club');
const THREE = await load('../node_modules/three/build/three.module.js'), { ViewModel } = await load('view/firstPerson/viewModel.js'), { createMatch, stepMatch, STEP } = await load('sim/match.js'), { emptyCommand } = await load('sim/fighter/fighter.js');
const random = (() => { let a = 20270101; return () => { a = (a * 48271) % 2147483647; return a / 2147483647; }; })();
const thrown = []; Math.random = () => { const v = Number(random().toFixed(6)); thrown.push(v); return v; };
const tidy = (v) => Number(v.toFixed(6)) + 0; let view = new ViewModel(['pistol']);
const P = new THREE.Vector3(), Q = new THREE.Quaternion(), S = new THREE.Vector3();
const short = (v) => Number(v.toFixed(5)) + 0, place = (o) => { o.matrixWorld.decompose(P, Q, S); Q.normalize(); return [...P.toArray(), ...Q.toArray()].map(short); };
const places = () => { view.scene.updateMatrixWorld(true); const { rig: { gun }, root, hands } = view; return [root, gun.root, gun.slide, gun.trigger, gun.magazine, ...[hands.right, hands.left].flatMap((a) => [a.mesh, a.fore, a.upper])].map(place); };
const shoulders = () => [view.hands.right, view.hands.left].map((a) => new THREE.Vector3(0, 0, 0.3).applyMatrix4(a.upper.matrixWorld).toArray().map(tidy));
// The tip of every finger as it ends up, seen from the camera: wrong anywhere along the way shows there.
const fingers = () => [view.hands.right, view.hands.left].map((a) => [...a.fingers.map((b) => b[2]), a.thumb[2]].map(place));

// ---- Moments ----
const moments = [], weapon = { id: 'pistol', mode: 0, ammo: 10, reloading: 0, reloadLength: 1, reloadFromEmpty: false, inspecting: 0, sinceShot: 99 }, still = { aim: 0, sprinting: false, sliding: false, grounded: true, holsterBlend: 0, swap: 0 };
const look = (name, me, time = 0) => { Object.assign(view, { trigger: 0, slideTime: 1, inspectTime: 9, wasDropped: true }); for (const s of view.springs) s.x = s.v = 0; view.update(0, me, 0, 0, 0, 0, time); moments.push({ name, me, time, at: places(), shoulders: shoulders(), tips: fingers() }); };
look('hip', { ...still, weapon }); look('aimed', { ...still, aim: 1, weapon }); look('slideBack', { ...still, weapon: { ...weapon, ammo: 0 } });
for (let i = 0; i < 6; i++) look('lowered', { ...still, swap: tidy(random()), weapon });
for (const [name, length, n] of [['reload', 1.5, 28], ['reloadEmpty', 2, 36], ['inspect', 7, 44]]) for (let i = 0; i < n; i++) {
  const left = tidy((1 - (i + random()) / n) * length) || 0.001;
  look(name, { ...still, weapon: { ...weapon, ...(name === 'inspect' ? { inspecting: left } : { reloading: left, reloadLength: length, reloadFromEmpty: name === 'reloadEmpty', ammo: name === 'reloadEmpty' ? 0 : 10 }) } }, tidy(random() * 20));
}

// ---- Play ----
const match = createMatch(3, ['pistol'], { mode: 'practice' }), me = match.player, frames = []; view = new ViewModel(['pistol']); thrown.length = 0;
let phase = 0, yaw = me.yaw, pitch = 0; const sounds = []; view.playSound = (n) => sounds.push(n);
const script = (t) => ({
  forward: (t > 1 && t < 2.6) || (t > 4.9 && t < 6.5) ? 1 : 0, right: t > 2 && t < 2.5 ? 1 : 0, sprint: t > 5 && t < 6.3, jump: Math.abs(t - 2.2) < 0.02, crouch: t > 5.9 && t < 6.2, aim: t > 0.5 && t < 1.6,
  fire: (t > 0.9 && t < 0.95) || (t > 1.2 && t < 1.25) || (t > 1.7 && t < 1.75) || (t > 9.2 && t < 11.2), reload: Math.abs(t - 3) < 0.02, switchMode: Math.abs(t - 8.9) < 0.005, toggleHolster: Math.abs(t - 6.8) < 0.0045 || Math.abs(t - 7.5) < 0.0045, inspect: Math.abs(t - 13.4) < 0.02,
});
const FRAME = 2; let inspected = 0;
for (let n = 0; n < 60 * 16; n++) {
  const t = n / 60, dx = Math.round((random() - 0.5) * (Math.sin(t * 3) > 0 ? 60 : 4)), dy = Math.round((random() - 0.5) * 20), events = []; yaw -= dx * 0.0022; pitch = Math.max(-1, Math.min(1, pitch - dy * 0.0022));
  for (let i = 0; i < FRAME; i++) {
    stepMatch(match, { ...emptyCommand(), yaw, pitch, ...script(t + i * STEP) });
    for (const e of match.events) { // as in gameView.js
      if (e.id !== 'player') continue; const from = thrown.length;
      if (e.type === 'shot') view.onShot(); else if (e.type === 'land') view.onLand(e.impact); else if (e.type === 'jump') view.onJump(); else if (e.type === 'modeSwitch') view.onModeSwitch(); else if (['magOut', 'magIn', 'slideBack', 'slideForward'].includes(e.type)) view.onReloadBeat(e.type); else continue;
      events.push({ type: e.type, impact: e.impact, random: e.type === 'shot' ? [thrown[from], ...thrown.slice(-6)] : undefined /* the flash takes some in between */ });
    }
    match.events.length = 0;
  }
  const speed = Math.hypot(me.vel.x, me.vel.z), w = me.weapon; phase += (me.stride * Math.PI - phase) * (1 - Math.exp(-30 / 60)); sounds.length = 0;
  view.update(1 / 60, me, speed, dx, dy, phase, match.time); if (w.inspecting) inspected++;
  const shells = view.shells.filter((o) => o.life > 0).map((o) => { o.mesh.updateMatrixWorld(true); return place(o.mesh); }), old = view.rig.oldMagazine; if (old.life > 0) old.mesh.updateMatrixWorld(true);
  const full = n % 20 === 0 || events.length > 0;
  frames.push({ me: [me.aim, me.sprinting ? 1 : 0, me.sliding ? 1 : 0, me.grounded ? 1 : 0, me.holsterBlend, me.swap, w.mode, w.ammo, w.reloading, w.reloadLength, w.reloadFromEmpty ? 1 : 0, w.sinceShot].map((v) => Number(v.toFixed(7))), look: w.inspecting || undefined /* to the last digit: it decides which frame a sound falls in */, view: [speed, dx, dy, phase, match.time].map((v) => Number(v.toFixed(7))), events: events.length ? events : undefined, sounds: sounds.length ? [...sounds] : undefined,
    root: n % 2 ? undefined : [...view.root.position.toArray(), view.root.rotation.x, view.root.rotation.y, view.root.rotation.z].map(tidy), shown: [view.root.visible, view.rig.gun.round.visible, view.rig.rounds[0].visible].map((v) => (v ? 1 : 0)), at: full && view.root.visible ? places() : undefined,
    shells: shells.length && n % 5 === 0 ? shells : undefined, old: old.life > 0 ? (n % 5 === 0 ? place(old.mesh) : true) : undefined });
}
{ const c = (k) => frames.filter((f) => f.me[k] > 0).length; for (const [k, what] of [[0, 'aims'], [1, 'sprints'], [2, 'slides'], [4, 'holsters'], [6, 'goes automatic']]) if (!c(k)) throw new Error(`the script never ${what}`); if (!frames.some((f) => f.events?.some((e) => e.type === 'land'))) throw new Error('the script never lands'); }
if (!inspected) throw new Error('the script never inspects');
const camera = new THREE.PerspectiveCamera(80, 1); camera.updateMatrixWorld(true);
save('firstPerson', { moments, frames, muzzle: view.muzzleInWorld(camera, new THREE.Vector3()).toArray() });
