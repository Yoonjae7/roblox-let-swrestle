// How much of Roblox's memory for home-made pictures the game takes:   node tools/memory.mjs [map]
// A published game gives each player only so much (4 bytes a pixel), and a picture that doesn't fit isn't made.
// Roblox doesn't write the number down, it depends on the device. Players report trouble from about
// 20 MB on (devforum.roblox.com/t/3490799, not official), so this stops with an error above LIMIT.
// Studio has no limit: set build.LIMIT in src/client/look/build.luau there to see what happens when it runs out.
// Meshes don't count: build.luau turns each one into its small form as soon as it is made.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), models = path.join(root, 'src/shared/models'), LIMIT = 20, only = process.argv[2];
const sizes = new Map(); // of every picture as it is packed
for (const f of fs.readdirSync(models)) { const head = fs.readFileSync(path.join(models, f), 'latin1').slice(0, 300), m = head.match(/width = (\d+), height = (\d+)/); if (m) sizes.set(f.replace('.luau', ''), [Number(m[1]), Number(m[2])]); }
const MB = (n) => n / 1e6, size = (name, k = 1) => { const s = sizes.get(name); return s ? Math.max(1, Math.floor(s[0] / k)) * Math.max(1, Math.floor(s[1] / k)) * 4 : 0; };
const skin = (n) => size(`${n}-colour`) + size(`${n}-rough`, 2); // build.skin makes the roughness half as wide and high

const fighters = ['player', 'flint', 'reed', 'slab', 'dummy'], guns = ['pistol', 'smg', 'rifle', 'sniper'], rows = [
  ['fighters (everybody you met)', fighters.reduce((n, f) => n + skin(f), 0)], ['guns', guns.reduce((n, g) => n + skin(g), 0)], ['bullets on the table', skin('ammo')], ['hands and arms', skin('leftArm') + skin('rightArm')],
  ['words, pictures on the screen, film (a guess)', 2e6],
];
const MAPS = { club: ['yard', 'src/shared/mapLook.luau'], elevator: ['elevator', 'src/shared/mapLooks/elevator.luau'], street: ['street', 'src/shared/mapLooks/street.luau'] }, fixed = rows.reduce((n, r) => n + r[1], 0);
for (const [name, n] of rows) console.log(`${MB(n).toFixed(2).padStart(7)} MB  ${name}`);
console.log(`${MB(fixed).toFixed(2).padStart(7)} MB  always there\n`);
let bad = false;
for (const [map, [start, file]] of Object.entries(MAPS)) {
  if (only && only !== map) continue;
  const text = fs.readFileSync(path.join(root, file), 'utf8'), used = new Set();
  for (const m of text.matchAll(/picture = "(\w+)"/g)) used.add(m[1]);
  let sum = 0; const parts = [...used].map((p) => { const n = size(`${start}-${p}`); sum += n; return `${p} ${MB(n).toFixed(2)}`; });
  bad ||= MB(fixed + sum) > LIMIT;
  console.log(`${map}: ${MB(sum).toFixed(2)} MB, all together ${MB(fixed + sum).toFixed(2)} MB of ${LIMIT}${MB(fixed + sum) > LIMIT ? '   TOO MUCH' : ''}\n         ${parts.join(', ')}`);
}
if (bad) process.exit(1);
