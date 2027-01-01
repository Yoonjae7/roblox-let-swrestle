// Runs the looks (src/client/look: bodies, hands, items, effects, scope) without Studio, against a make-believe
// Roblox (tools/fake/space.luau):   node tools/lookRun.mjs
// Finds mistakes in the scripts. It draws nothing: how it looks can only be seen in Studio.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url)), root = path.join(here, '..'), files = [];
const walk = (dir, to) => { for (const f of fs.readdirSync(dir, { withFileTypes: true })) { const from = path.join(dir, f.name); if (f.isDirectory()) { if (!/^(models|sounds)$/.test(f.name)) walk(from, `${to}/${f.name}`); } else if (f.name.endsWith('.luau')) files.push([`${to}/${f.name.slice(0, -5)}`, from]); } };
walk(path.join(root, 'src/shared'), 'shared');
for (const f of ['fighters', 'firstPerson', 'items', 'effects', 'scope', 'worldGun']) files.push([`client/look/${f}`, path.join(root, `src/client/look/${f}.luau`)]);
const names = ['game', 'Instance', 'Vector2', 'Vector3', 'CFrame', 'UDim', 'UDim2', 'Color3', 'ColorSequence', 'Content', 'Enum', 'task', 'warn'];
// Every script becomes a file of its own in a temporary folder, as the big ones don't fit in one.
const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'looks-')), put = (name, text) => { const to = path.join(temp, `${name}.luau`); fs.mkdirSync(path.dirname(to), { recursive: true }); fs.writeFileSync(to, text); };
const plain = (s) => s.replace(/^--!.*$/gm, '').replace(/^export type/gm, 'type');
for (const [name, from] of files) put(name, `return function(script, require, ${names.join(', ')})${plain(fs.readFileSync(from, 'utf8'))}\nend\n`);
const models = path.join(root, 'src/shared/models'), heads = {};
for (const f of fs.readdirSync(models)) { const m = /return \{ about = ([\s\S]*), data = "/.exec(fs.readFileSync(path.join(models, f), 'latin1')); if (m && !/^(map|yard|street|elevator)/.test(f)) heads[f.slice(0, -5)] = m[1]; }
put('heads', `return {\n${Object.entries(heads).map(([k, v]) => `["${k}"] = ${v},`).join('\n')}\n}\n`);
put('space', fs.readFileSync(path.join(here, 'fake/space.luau'), 'utf8').replace(/return env, fake\s*$/, 'return { env = env, fake = fake }\n'));
put('looks', fs.readFileSync(path.join(here, 'fake/looks.luau'), 'utf8'));
put('main', `local space, heads, looks = require("./space"), require("./heads"), require("./looks")
local env, fake = space.env, space.fake
local files, done = { ${files.map(([n]) => `["${n}"] = require("./${n}")`).join(', ')} }, {}
local need
local function at(name) return setmetatable({ path = name }, { __index = function(t, k) if k == "Parent" then return at(string.match(t.path, "^(.*)/[^/]*$") or "") elseif k == "WaitForChild" then return function(_, n) return at(t.path .. "/" .. n) end end return at(t.path .. "/" .. k) end }) end
fake.folders = { Shared = at("shared") }
function need(name)
	if done[name] == nil then
		local function req(what)
			if type(what) == "table" then return need(what.path) end
			local parts = string.split(string.match(name, "^(.*)/[^/]*$"), "/")
			for _, p in string.split(what, "/") do if p == ".." then table.remove(parts) elseif p ~= "." then table.insert(parts, p) end end
			return need(table.concat(parts, "/"))
		end
		done[name] = assert(files[name], name .. " is not here")(at(name), req, ${names.map((n) => `env.${n}`).join(', ')})
	end
	return done[name]
end
done["client/look/build"] = fake.builder(function(name) return assert(heads[name], "no model " .. name) end, need("shared/units").STUDS)
looks(need, fake, env)
print("ALL GOOD")
`);
const ran = spawnSync(path.join(here, 'luau/luau.exe'), ['main.luau'], { cwd: temp, encoding: 'utf8', maxBuffer: 1 << 28 });
fs.rmSync(temp, { recursive: true });
const lines = ran.stdout.split(/\r?\n/), scope = lines.filter((l) => /^(SCOPE|PIXELS)/.test(l)); console.log(lines.filter((l) => !scope.includes(l)).join('\n') + ran.stderr);
if (process.env.SCOPE) fs.writeFileSync(process.env.SCOPE, scope.join('\n')); // what the scope draws, piece by piece
if (ran.status || !ran.stdout.includes('ALL GOOD')) process.exit(1);
