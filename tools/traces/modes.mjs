// What lies on the table, and where the hidden pistol may fall.
import { load, save } from '../trace.mjs';
const { useMap } = await load('sim/world/arena.js'), { createItems } = await load('sim/world/items.js');
const table = (loadout) => { useMap('club'); return createItems(loadout).map((i) => ({ kind: i.kind, type: i.type ?? '', gun: i.weapon?.id ?? '', x: i.pos.x, y: i.pos.y, z: i.pos.z })); };
save('modes', { pistol: table(['pistol']), none: table([]) });
