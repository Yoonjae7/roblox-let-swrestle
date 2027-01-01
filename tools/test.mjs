// Runs every tests/*.test.luau, or the ones named:   node tools/test.mjs [movement]
// Needs the official Luau program (github.com/luau-lang/luau) in tools/luau/ of the main folder.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), only = process.argv.slice(2);
const luau = [process.env.LUAU, path.join(root, 'tools/luau/luau.exe'), 'C:/Projects/Games/Lets Wrestle Roblox/tools/luau/luau.exe'].find((f) => f && fs.existsSync(f));
if (!luau) throw new Error('luau.exe is missing, see the top of this file');
let bad = 0;
for (const file of fs.readdirSync(path.join(root, 'tests')).filter((f) => f.endsWith('.test.luau') && (!only.length || only.some((o) => f.startsWith(o))))) {
  console.log(`\n${file}`); const { status, error } = spawnSync(luau, [`tests/${file}`], { cwd: root, stdio: 'inherit' });
  if (error) console.log(error.message); if (status !== 0) bad++;
}
if (bad) { console.log(`\n${bad} test file(s) failed`); process.exit(1); }
