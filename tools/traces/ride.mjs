// Ten minutes of the lift's ride with fixed dice, and a few numbers over its doors.
import { save } from '../trace.mjs';
import { load } from '../mapKit.mjs';

const { Ride } = await load('view/world/lift/ride.js'), { counter } = await load('view/world/lift/lift.js'), { RAMPS: R } = await load('view/pixels/palette.js');
let seed = 77; const r = new Ride(() => (seed = (seed * 16807) % 2147483647) / 2147483647), rows = [], heard = [], STEPS = 36000;
for (let i = 1; i <= STEPS; i++) {
  r.update([1 / 60, 1 / 48, 1 / 75][i % 3]);
  for (const h of r.heard.splice(0)) heard.push(`${i} ${h}`);
  if (i % 60 === 0) rows.push([r.at, r.speed, r.power, r.bad, r.dip, r.shake].map((v) => +v.toFixed(5)).concat(r.name).join(','));
}
const sign = new Map([[0x140a0e, '.'], [0x1c0c10, ','], [R.blood[4], '#'], [R.sodium[2], 'a'], [R.sodium[3], 'b']]), t = counter(), { data, width, height } = t.image;
const numbers = [['4', true, 0], ['G', false, 1], ['B2', false, 0], ['37', true, 1]].map(([text, up, step]) => { t.userData.show(text, up, step); const dots = []; for (let y = height - 1; y >= 0; y--) { let row = ''; for (let x = 0; x < width; x++) { const o = (y * width + x) * 4; row += sign.get((data[o] << 16) | (data[o + 1] << 8) | data[o + 2]); } dots.push(row); } return { text, up, step, dots }; });
save('ride', { seed: 77, steps: STEPS, rows, heard, numbers });
