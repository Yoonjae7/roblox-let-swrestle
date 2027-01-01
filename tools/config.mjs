// Copies every number of the web game into src/shared/Config.luau:   node tools/config.mjs
// Change a number in the web game and run this, never edit Config.luau by hand.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.argv[2] ?? path.join(root, "../Let's Wrestle"));
const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href);
const { CONFIG } = await load('config.js'), { MAPS } = await load('sim/world/arena.js'), { TIMELINE, START } = await load('sim/grapple/timeline.js');
for (const o of Object.values(CONFIG.opponents)) o.fetchOrder = Object.keys(o.fetch); // a Luau table forgets which came first
const skip = new Set(['touch', 'graphics']), head = '-- Made by tools/config.mjs from the web game, don\'t edit by hand.\nreturn ';
fs.writeFileSync(path.join(root, 'src/shared/Config.luau'), head + luau(Object.fromEntries(Object.entries(CONFIG).filter(([k]) => !skip.has(k)))) + '\n');
fs.writeFileSync(path.join(root, 'src/shared/sim/world/maps.luau'), head + luau(MAPS) + '\n');
fs.writeFileSync(path.join(root, 'src/shared/sim/grapple/timelineData.luau'), head + luau({ TIMELINE, START }) + '\n');
console.log('Config.luau, maps.luau and timelineData.luau written');
