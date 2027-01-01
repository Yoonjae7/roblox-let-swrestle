// How a body holds and carries each gun, out of the web game:   node tools/exportCarry.mjs [folder of the web game]
//   src/shared/carry/guns.luau   where each hangs, how the hands hold it, and its reloads. Read by hold.luau beside it.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.argv[2] ?? path.join(root, "../Let's Wrestle"));
const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href);
const { CharacterModel } = await load('view/characters/characterModel.js'), { PLAYER_LOOK } = await load('view/characters/looks.js'), { BONES, REST } = await load('view/characters/skeleton.js'), { gunSpec } = await load('sim/combat/gunSpec.js');
const RATE = 30, IDS = ['pistol', 'smg', 'rifle', 'sniper'];
const tidy = (v) => Number(v.toFixed(5)) + 0, list = (v) => v.toArray().map(tidy);

const first = new CharacterModel(PLAYER_LOOK, { guns: ['rifle', 'sniper', 'smg', 'pistol'] }), other = new CharacterModel(PLAYER_LOOK, { guns: ['sniper', 'rifle'] }), { animator } = first, { rig } = animator;
const mount = (r) => ({ at: list(r.pos), turn: list(r.quat), level: r.level && { at: list(r.level.pos), turn: list(r.level.quat) } });
const spot = (gun, tag, weapon) => { gun.pos.set(0, 0, 0); gun.quat.identity(); animator.gripTarget(tag, { weapon }, gun); const h = animator.hands[tag]; return [...list(h.gun), ...list(h.gunQ), tidy(h.gripCurl), tidy(h.gripTip)]; };

const guns = {};
for (const id of IDS) {
  const gun = first.guns.find((g) => g.id === id), { info } = gun, spec = gunSpec(id), still = { id, reloading: 0, reloadLength: 1, reloadFromEmpty: false };
  const rests = [gun.rest]; if (info.place === 'back') { const two = other.guns.find((g) => g.id === id).rest; rests.splice(0, 1, ...(first.guns.indexOf(gun) === 0 ? [gun.rest, two] : [two, gun.rest])); }
  const reload = (empty, length) => {
    const n = Math.ceil(length * RATE), rows = [];
    for (let i = 0; i <= n; i++) { const t = Math.min(i / n, 1 - 1e-6), r = info.view.reload(t, empty); rows.push(...r.position.map(tidy), ...r.rotation.map(tidy), tidy(r.magazine ?? 0), ...spot(gun, 'L', { ...still, reloading: 1 - t, reloadFromEmpty: empty })); }
    return rows;
  };
  guns[id] = { place: info.place, bone: gun.rest.bone, rests: rests.map(mount), via: list(gun.rest.via.clone().sub(REST.chest)), elbow: list(gun.rest.elbow), sight: tidy(info.sight), stock: tidy(Math.max(0, info.box.max.z)), aimDistance: info.view.aimDistance ?? 0.36, right: spot(gun, 'R', still), left: spot(gun, 'L', still), reload: reload(false, spec.reloadTime), reloadEmpty: reload(true, spec.reloadEmptyTime) };
}
const arms = Object.fromEntries(['R', 'L'].map((t) => { const a = rig.arms[t]; return [t, { upper: tidy(a.la), lower: tidy(a.lb), restA: list(a.restA), restB: list(a.restB), axis: list(a.axisB), hand: list(rig.handRest[t]), handX: list(rig.handX[t]) }]; }));
const bones = Object.fromEntries(BONES.map(({ name, parent }) => [name, { parent: parent ?? undefined, at: list(parent ? REST[name].clone().sub(REST[parent]) : REST[name]) }]));
const text = `-- Made by tools/exportCarry.mjs from the web game, don't edit by hand.\n-- Metres; turns x, y, z, w. rests: how it hangs, seen from \`bone\` (2: behind another long gun).\n-- right, left: a hand on the gun: place, turn, how the fingers and their tips close.\n-- reload, reloadEmpty: ${16} numbers a moment: the gun's place and angles, how far the magazine is out, the left hand.\nreturn ${luau({ scale: 1.16, wide: 16, arms, bones, guns })}\n`;
const file = path.join(root, 'src/shared/carry/guns.luau'); fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, text); console.log(`src/shared/carry/guns.luau ${Math.round(text.length / 1024)} KB`);
