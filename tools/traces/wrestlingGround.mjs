// The ground from above: positions, strikes, holds, the suplex, jumping on someone.
import { save } from '../trace.mjs';
import { NAMES, count } from './wrestlingKit.mjs';
import { out, floor, climb, then, strikes, hold, leave } from './wrestlingFloor.mjs';

floor('from the feet, into the guard, body shots, up again', { top: then(strikes, leave(2)), seconds: 4 });
floor('from the left side', { seed: 2, round: 1.5, top: then(strikes, leave(1.8)), seconds: 3.5 });
floor('from the right side, with a gun in hand', { seed: 3, round: -1.5, guns: ['pistol'], top: leave(1), seconds: 2.5 });
floor('up to the back, suplex, into the front headlock, choke', { seed: 4, top: then(climb('darce'), (s, c, g, t) => { c.aim = s.at === 'darce' && t > 5; }), seconds: 11, before: (a, b) => { b.health = 40; } });
floor('armbar from the side', { seed: 5, top: hold('side'), seconds: 7 });
floor('armbar with the knee on the belly, other side', { seed: 6, round: 1.5, top: hold('knee'), seconds: 7.5, before: (a, b) => { b.health = 40; } });
floor('americana from the mount', { seed: 7, top: hold('mount'), seconds: 8, before: (a, b) => { b.health = 60; } });
floor('choke from the back', { seed: 8, top: hold('back'), seconds: 9, before: (a, b) => { b.health = 50; } });
floor('knee on belly and back down with C', { seed: 9, top: (s, c, g, t) => { climb('knee')(s, c); if (s.at === 'knee' && t > 2.6) { c.crouch = true; c.tackle = false; } if (t > 3.6) c.jump = true; }, seconds: 5.5 });
floor('covers up', { seed: 14, top: strikes, bottom: (s, c) => { c.block = true; }, seconds: 3.5 });
floor('hits until it is over', { seed: 20, round: 1.5, before: (a, b) => { b.shield = 0; b.health = 30; }, top: strikes, seconds: 4.5 });
floor('tired on top', { seed: 21, before: (a) => { a.stamina = 12; }, top: then(strikes, climb('mount')), seconds: 4 });
console.log(count(out)); save('wrestlingGround', { names: NAMES, fights: out });
