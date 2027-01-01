// A body with two guns in the web game, playing: how it stands, where the guns are and what the arms do.   -> tests/traces/carry.luau
import fs from 'node:fs';
import { load, save } from '../trace.mjs';

const arena = await load('sim/world/arena.js'); arena.useMap('club');
const { CharacterModel } = await load('view/characters/characterModel.js'), { PLAYER_LOOK } = await load('view/characters/looks.js'), { createMatch, stepMatch, STEP } = await load('sim/match.js'), { emptyCommand } = await load('sim/fighter/fighter.js');
const near = (t, at) => Math.abs(t - at) < 0.0045, within = (t, a, b) => t > a && t < b, tidy = (v) => Number(v.toFixed(4)) + 0;
const BODY = ['hips', 'spine', 'chest', 'neck', 'head', 'thighR'], ARMS = ['R', 'L'].map((t) => ['clavicle', 'upperArm', 'foreArm', 'elbow', 'foreTwist', 'hand', 'fingers', 'fingerTips', 'thumb'].map((n) => n + t));
const plays = [
  { guns: ['smg', 'rifle'], seconds: 8, script: (t) => ({ forward: within(t, 0.5, 2.4) ? 1 : 0, sprint: within(t, 1.2, 2.4), crouch: within(t, 2, 2.1), aim: within(t, 2.9, 3.6), fire: within(t, 0.2, 0.3) || within(t, 3.3, 3.5), reload: near(t, 3.8), slot: near(t, 0.8) ? 1 : near(t, 1.7) ? 0 : near(t, 6.2) ? 1 : -1, toggleHolster: near(t, 7) }) },
  { guns: ['sniper', 'pistol', 'rifle'], seconds: 8, script: (t) => ({ forward: within(t, 4.5, 5.5) ? 1 : 0, right: within(t, 5, 6) ? 1 : 0, sprint: within(t, 4.6, 5.3), aim: within(t, 0.4, 1.2), fire: within(t, 0.9, 1), slot: near(t, 2.6) ? 1 : near(t, 3.4) ? 0 : -1, toggleHolster: near(t, 5.9) || near(t, 7.1) }) },
];
for (const play of plays) {
  const match = createMatch(5, play.guns, { mode: 'practice' }), me = match.player, model = new CharacterModel(PLAYER_LOOK, { guns: play.guns }), { animator: a } = model, frames = []; me.pos.x += 1; let pitch = 0;
  for (let n = 0; n < 60 * play.seconds; n++) {
    pitch = Math.sin(n / 60) * 0.35;
    for (let i = 0; i < 2; i++) { stepMatch(match, { ...emptyCommand(), yaw: me.yaw, pitch, ...play.script(n / 60 + i * STEP) }); match.events.length = 0; }
    model.setGuns(me.guns.map((g) => g.id)); model.update(1 / 60, me, me.pos, me.bodyYaw, match.time);
    const w = me.weapon, held = a.held;
    frames.push({ f: [me.pitch, me.aim, me.swap, me.swapTo, me.holstered ? 1 : 0, me.sliding ? 1 : 0, me.vel.x, me.vel.z, w.reloading, w.reloadLength, w.reloadFromEmpty ? 1 : 0, Math.min(99, w.sinceShot)].map((v) => Number(v.toPrecision(7))), weapon: w.id,
      p: [a.place.yaw, a.sprint, a.move, a.air, me.stride].map((v) => Number(v.toPrecision(7))), hips: a.hipPos.toArray().map(tidy), body: BODY.flatMap((b) => a.rig.bones[b].quaternion.toArray().map(tidy)),
      guns: Object.fromEntries(model.guns.map((g) => [g.id, [...g.pos.toArray(), ...g.quat.toArray(), g.out, g.magazineOut ?? 0].map(tidy)])),
      arms: ARMS.map((list, i) => (held && (i ? held.out >= 1 : held.out >= 0.32) ? list.flatMap((b) => a.rig.bones[b].quaternion.toArray().map(tidy)) : false)) });
  }
  for (const id of play.guns) if (!frames.some((f) => f.weapon === id) && id !== 'rifle') throw new Error(`${id} is never in hand`);
  play.frames = frames; delete play.script;
}
save('carry', { plays });
const file = new URL('../../tests/traces/carry.luau', import.meta.url); fs.writeFileSync(file, fs.readFileSync(file, 'utf8').replace(/\n\t+/g, '\n'));
