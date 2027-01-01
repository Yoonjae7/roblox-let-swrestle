// The ground from below: shrimps, the knee that stops the mount, catching the arm, rolling over, walls.
import { save } from '../trace.mjs';
import { NAMES, CONFIG, record, count, spots, put, random, wild } from './wrestlingKit.mjs';
import { out, floor, climb, then, strikes, follow, shrimp, leave } from './wrestlingFloor.mjs';

floor('shrimps kept under control', { seed: 10, top: then(climb('mount'), follow(1)), bottom: shrimp(1), seconds: 6 });
floor('shrimps out of the side, then away with the feet', { seed: 11, top: climb('side'), bottom: (s, c, g, t) => { if (s.at !== 'guard') shrimp(-1)(s, c, g, t); c.jump = s.act.kind === 'lose'; }, seconds: 6 });
floor('shrimps out of the mount and rolls them over', { seed: 12, top: (s, c, g, t, n) => { if (!n) climb('mount')(s, c); }, bottom: (s, c, g, t, n) => { if (n) return; if (s.at === 'mount') shrimp(1)(s, c, g, t); c.tackle = s.act.kind === 'lose'; }, seconds: 8 });
floor('makes room in the guard, and lets it run out', { seed: 13, bottom: shrimp(-1, 0.8), seconds: 4 });
floor('makes room in the guard and sweeps late', { seed: 13, bottom: (s, c, g, t, n) => { if (n) return; shrimp(-1, 0.8)(s, c, g, t); c.tackle = s.act.kind === 'off'; }, seconds: 4.5 });
const catcher = (s, c, g, t, n) => { if (!n && s.act.kind === 'strike' && s.act.t > 0.08) c.block = true; if (!n) c.tackle = s.loose > 0 && s.loose < 0.6; };
floor('catches the arm in the guard and sweeps', { seed: 15, top: strikes, bottom: catcher, seconds: 4 });
floor('catches the arm from under the side and rolls over', { seed: 16, round: 1.5, top: strikes, bottom: catcher, seconds: 4 });
floor('catches the arm from under the mount', { seed: 17, top: (s, c, g, t, n) => { climb('mount')(s, c); if (s.at === 'mount') strikes(s, c, g, t); }, bottom: (s, c, g, t, n) => { if (s.at === 'mount') catcher(s, c, g, t, n); }, seconds: 7 });
const knee = (s, c) => { c.defend = s.act.kind === 'advance' && s.act.to === 'mount' && s.act.t > 0.1; };
floor('a knee stops the mount, and they roll over', { seed: 18, top: climb('mount'), bottom: then(knee, (s, c, g, t, n) => { if (!n) c.tackle = s.act.kind === 'stuffed' && s.act.t > 0.2; }), seconds: 7 });
floor('a knee, but it is forced past', { seed: 19, top: (s, c, g, t) => { climb('mount')(s, c); if (s.act.kind === 'block') c.tackle = s.act.t / CONFIG.ground.block.sweep > (s.act.zone[0] + s.act.zone[1]) / 2; if (t > 5) c.jump = true; }, bottom: knee, seconds: 7 });
for (let i = 0; i < 4; i++) {
  const map = ['club', 'street', 'alley', 'elevator'][i % 4], roll = i % 3;
  floor(`near something solid ${i + 1}, ${map}`, { seed: 300 + i, tight: true, map, round: [0, 1.5, -1.5][i % 3], seconds: 4, yaw: i, top: roll ? then(strikes, leave(3)) : climb('mount'), bottom: roll ? catcher : then(shrimp(i % 2 ? 1 : -1), (s, c) => { c.tackle = s.act.kind === 'lose' && i % 2 === 0; }) });
}
for (let i = 0; i < 2; i++) out.push(record({ name: `anything ${i + 1}`, map: ['club', 'alley'][i], seconds: 7, setUp: (match, f) => put(match, f, spots(random(40 + i), 2, true)), play: wild(60 + i, { clinch: 0 }) }));
console.log(count(out)); save('wrestlingRolls', { names: NAMES, fights: out });
