// Runs every tests/*.test.luau, or the ones named:   node tools/test.mjs [movement]
// Needs the official Luau program (github.com/luau-lang/luau) in tools/luau/ of the main folder.
import fs from 'node:fs';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), only = process.argv.slice(2);
const luau = [process.env.LUAU, path.join(root, 'tools/luau/luau.exe'), 'C:/Projects/Games/Lets Wrestle Roblox/tools/luau/luau.exe'].find((f) => f && fs.existsSync(f));
if (!luau) throw new Error('luau.exe is missing, see the top of this file');
// Side by side, a few at a time, and printed in order.
const files = fs.readdirSync(path.join(root, 'tests')).filter((f) => f.endsWith('.test.luau') && (!only.length || only.some((o) => f.startsWith(o))));
const run = (file) => new Promise((done) => execFile(luau, [`tests/${file}`], { cwd: root, maxBuffer: 1 << 26 }, (error, out, err) => done({ file, ok: !error, text: out + err })));
const results = [], todo = files.map((f, i) => [f, i]);
await Promise.all(Array.from({ length: 8 }).map(async () => { for (let next; (next = todo.shift());) results[next[1]] = await run(next[0]); }));
for (const { file, text } of results) console.log(`\n${file}\n${text.trimEnd()}`);
const bad = results.filter((r) => !r.ok);
if (bad.length) { console.log(`\n${bad.length} test file(s) failed: ${bad.map((r) => r.file).join(', ')}`); process.exit(1); }
