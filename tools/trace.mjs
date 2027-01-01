// Writes down what the web game's own rules do, for the Luau tests to compare with.
// A test's recorder imports `load` and `save`; see tools/traces/base.mjs.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = process.env.WEB_GAME ?? "C:/Projects/Games/Let's Wrestle";
/** load('sim/fighter/movement.js') gives that file of the web game. */
export const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href);
/** Plain data only. Goes to tests/traces/<name>.luau. */
export function save(name, data) { fs.writeFileSync(path.join(root, 'tests/traces', `${name}.luau`), `-- Made by tools/traces/${name}.mjs, don't edit by hand.\nreturn ${luau(data)}\n`); console.log(`tests/traces/${name}.luau`); }
