// Poses the web game's bodies again, at moments of every move, for tests/moves.test.luau.
// Moves for two are posed at moments halfway between the ones the exporter looked at.
//   each pose is a string: 34 turns of 6 characters, then the hips' place, 3 for each number
import { save } from '../trace.mjs';
import { record, otherSide, difference, packTurn, word, HIPS, BONES, GRID, MIDDLE, PARENT, OFFSET } from '../exportMoves.mjs';
const write = (f) => BONES.map((_, b) => packTurn(Array.from(f.subarray(b * 4, b * 4 + 4)))[0]).join('') + [0, 1, 2].map((i) => word(Math.round(f[HIPS + i] / GRID) + MIDDLE, 3)).join('');
const poses = {}, mirrored = [], coarse = new Map(record(2));
for (const [name, { length, people }] of record(4)) {
  const same = (i) => people.length < 2 || people.every((f, p) => [i - 1, i + 1].every((j) => difference(f[j], coarse.get(name).people[p][j / 2]).turn < 0.1));
  const n = people[0].length - 1, rows = poses[name] = [], at = new Set([0, n]);
  for (const share of people.length > 1 ? [0.37, 0.71] : [0.23, 0.5, 0.81]) { const i = Math.floor(share * n); at.add(people.length > 1 ? i | 1 : i); }
  if (people.length > 1) at.delete(n);
  // In a few moves the web game itself jumps from one frame to the next. Nothing lies in between there, so look just beside it.
  // And where a hand can go two ways, it depends on what came before: those moments are no measure either.
  const middle = (a, b) => { const out = a.slice(); for (let k = 0; k < HIPS; k += 4) { let d = 0; for (let j = k; j < k + 4; j++) d += a[j] * b[j]; for (let j = k; j < k + 4; j++) out[j] = a[j] + (d < 0 ? -b[j] : b[j]); const l = Math.hypot(...out.subarray(k, k + 4)); for (let j = k; j < k + 4; j++) out[j] /= l; } return out; };
  const jumps = (i) => people.some((f) => i > 0 && i < n && difference(f[i], middle(f[i - 1], f[i + 1])).turn > 0.25);
  for (let i of at) { while (i > 0 && i < n - 3 && (jumps(i) || !same(i))) i += 2; rows.push([+(i * length / n).toFixed(8), ...people.map((f) => write(f[i]))]); }
}
for (const { name, t, people } of otherSide()) mirrored.push([name, t, ...people.map(write)]);
// Each bone's parent (0: none) and where it rests, seen from that: to find out where hands and feet are.
const bones = BONES.map((_, i) => [PARENT[i] + 1, ...OFFSET[i].map((v) => +v.toFixed(6))]);
save('moves', { poses, mirrored, bones });
