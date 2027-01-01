// Writes the ids Roblox gave the uploaded sheets into src/shared/soundList.luau:
//   node tools/soundIds.mjs guns=123 body=456 world=789
// Any of them alone is fine too. Without any it shows what is there.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const file = process.env.SOUND_LIST ?? path.join(path.dirname(fileURLToPath(import.meta.url)), '../src/shared/soundList.luau'); // the other name is for tests
let text = fs.readFileSync(file, 'utf8');
const row = (name) => new RegExp(`(\\n\\t\\t${name} = \\{[^}]*?\\bid = ")([^"]*)(")`);
const sheets = [...text.matchAll(/\n\t\t(\w+) = \{[^}]*?file = "([^"]+)"[^}]*?\bid = "/g)].map((m) => ({ name: m[1], file: m[2] }));
for (const word of process.argv.slice(2)) {
  const [name, value = ''] = word.split('='), id = value.replace(/^rbxassetid:\/\//, '');
  if (!sheets.some((s) => s.name === name)) throw new Error(`There is no sheet "${name}", only ${sheets.map((s) => s.name).join(', ')}`);
  if (!/^\d+$/.test(id)) throw new Error(`${word}: an id is a number, as in ${name}=1234567890`);
  text = text.replace(row(name), (_, a, was, b) => a + id + b);
}
if (process.argv.length > 2) fs.writeFileSync(file, text);
for (const s of sheets) console.log(`${s.name.padEnd(6)} ${text.match(row(s.name))[2] || '(no id yet)'}   ${s.file}`);
