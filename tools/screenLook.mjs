// The menus without Studio: runs the real files of src/client against a small fake Roblox (tools/fake), presses
// every key and button, and paints what would be on the screen into shots/screens/*.png.
//   node tools/screenLook.mjs [part of a name] [picture to put behind]
// It is not Roblox: fonts, memory and the real mouse can only be seen in Studio.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url)), root = path.join(here, '..'), want = process.argv[2] ?? '', out = path.join(root, 'shots/screens');
const files = []; const walk = (dir, to) => { for (const f of fs.readdirSync(dir, { withFileTypes: true })) { if (f.isDirectory()) { if (!/^(models|look|moves|sounds)$/.test(f.name)) walk(path.join(dir, f.name), `${to}/${f.name}`); } else if (/^[^.]+\.luau$/.test(f.name)) files.push([`${to}/${f.name.replace('.luau', '')}`, fs.readFileSync(path.join(dir, f.name), 'utf8')]); } };
walk(path.join(root, 'src/shared'), 'shared'); walk(path.join(root, 'src/client'), 'client');
const source = (s) => s.replace(/^--!.*$/gm, '').replace(/^export type/gm, 'type');
const names = ['game', 'Instance', 'Vector2', 'Vector3', 'CFrame', 'UDim2', 'Color3', 'Font', 'Content', 'Enum', 'task', 'os', 'Workspace', 'workspace'];
const code = `local env, fake = (function()\n${fs.readFileSync(path.join(here, 'fake/roblox.luau'), 'utf8')}\nend)()
local files, done = {}, {}
${files.map(([name, s]) => `files["${name}"] = function(script, require, ${names.join(', ')})\n${source(s)}\nend`).join('\n')}
local need
local function at(name) return setmetatable({ path = name }, { __index = function(t, k) if k == "Parent" then return at(string.match(t.path, "^(.*)/[^/]*$") or "") end return at(if t.path == "" then k else t.path .. "/" .. k) end }) end
fake.folders = { Shared = at("shared") }
function need(name)
  if done[name] == nil then
    local function require(what)
      if type(what) == "table" then return need(what.path) end
      local parts = string.split(string.match(name, "^(.*)/[^/]*$"), "/")
      for _, p in string.split(what, "/") do if p == ".." then table.remove(parts) elseif p ~= "." then table.insert(parts, p) end end
      return need(table.concat(parts, "/"))
    end
    done[name] = assert(files[name], name .. " is not here")(at(name), require, ${names.map((n) => `env.${n}`).join(', ')})
  end
  return done[name]
end
local play = (function()\n${fs.readFileSync(path.join(here, 'fake/screens.luau'), 'utf8')}\nend)()
play(need, fake, env, ${want ? JSON.stringify(want) : 'nil'})
print("ALL GOOD")
`;
const temp = path.join(os.tmpdir(), `screens-${process.pid}.luau`); fs.writeFileSync(temp, code);
const ran = spawnSync(path.join(here, 'luau/luau.exe'), [temp], { encoding: 'utf8', maxBuffer: 1 << 30 });
const where = (text) => text.replace(/[^\s:]*screens-\d+(?:\.luau)?[":\]]*:?(\d+)/g, (all, n) => { const before = code.split('\n').slice(0, n); for (let i = before.length - 1; i >= 0; i--) { const m = /^files\["(.*?)"\]/.exec(before[i]); if (m) return `${m[1]}:${n - i - 1}`; } return all; });
if (process.env.KEEP) console.log(temp); else fs.unlinkSync(temp);

const crcs = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const chunk = (type, data) => { const b = Buffer.concat([Buffer.from(type), data]); let c = 0xffffffff; for (const x of b) c = crcs[(c ^ x) & 255] ^ (c >>> 8); const all = Buffer.alloc(b.length + 8); all.writeUInt32BE(data.length); b.copy(all, 4); all.writeUInt32BE((c ^ 0xffffffff) >>> 0, b.length + 4); return all; };
const png = (w, h, px) => { const raw = Buffer.alloc((w * 4 + 1) * h); for (let y = 0; y < h; y++) px.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4); const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 6; return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(raw, { level: 3 })), chunk('IEND', Buffer.alloc(0))]); };

fs.mkdirSync(out, { recursive: true });
const images = {}; let px, W, H, name, plain = new Set(), outside = new Set(), count = 0;
const dot = (x, y, r, g, b, a) => { if (x < 0 || y < 0 || x >= W || y >= H || a <= 0) return; const k = (y * W + x) * 4; px[k] += (r - px[k]) * a; px[k + 1] += (g - px[k + 1]) * a; px[k + 2] += (b - px[k + 2]) * a; };
for (const line of ran.stdout.split('\n')) {
  const [what, ...v] = line.trimEnd().split(' '), n = v.map(Number);
  if (what === 'LOOK') { [name] = v; [, W, H] = n; px = Buffer.alloc(W * H * 4, 255); for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const k = (y * W + x) * 4, c = ((x >> 5) + (y >> 5)) & 1 ? 96 : 84; px[k] = c + 30; px[k + 1] = c + 8; px[k + 2] = c; } }
  else if (what === 'IMAGE') { const [id, w, h] = n, b = Buffer.alloc(w * h * 4); for (let i = 0; i < w * h; i++) b.writeUInt32LE(parseInt(v[3].slice(i * 8, i * 8 + 8), 16), i * 4); images[id] = { w, h, b }; }
  else if (what === 'BOX') { const [x, y, w, h, r, g, b, a] = n; for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) dot(i, j, r, g, b, a); }
  else if (what === 'PICTURE') {
    const [id, x, y, w, h, r, g, b, a, turn] = n, im = images[id], s = Math.sin(turn * Math.PI / 180), c = Math.cos(turn * Math.PI / 180); if (x < -1 || y < -1 || x + w > W + 2 || y + h > H + 2) outside.add(name);
    const R = turn ? Math.ceil(Math.hypot(w, h) / 2) : 0, x0 = turn ? x + w / 2 - R : x, y0 = turn ? y + h / 2 - R : y, w0 = turn ? R * 2 : w, h0 = turn ? R * 2 : h;
    for (let j = 0; j < h0; j++) for (let i = 0; i < w0; i++) { let u = i + .5, t = j + .5; if (turn) { const dx = u - R, dy = t - R; u = dx * c + dy * s + w / 2; t = -dx * s + dy * c + h / 2; } const sx = Math.floor(u * im.w / w), sy = Math.floor(t * im.h / h); if (sx < 0 || sy < 0 || sx >= im.w || sy >= im.h) continue; const k = (sy * im.w + sx) * 4; dot(Math.round(x0 + i), Math.round(y0 + j), im.b[k] * r / 255, im.b[k + 1] * g / 255, im.b[k + 2] * b / 255, im.b[k + 3] / 255 * a); }
  } else if (what === 'TEXT') { const [x, y, w, h] = n; plain.add(`${name}: ${v.slice(4).join(' ')}`); for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) dot(i, j, 255, 0, 255, .5); }
  else if (what === 'END') { fs.writeFileSync(path.join(out, `${name}.png`), png(W, H, px)); count++; }
  else if (line.trim()) console.log(line.trimEnd());
}
console.log(`${count} pictures in shots/screens`);
if (plain.size) console.log(`in Roblox's own letters (pink): ${[...plain].join('; ')}`);
if (outside.size) console.log(`something goes over the edge in: ${[...outside].join(', ')}`);
if (ran.status !== 0) { console.log(where(ran.stderr)); process.exit(1); }
