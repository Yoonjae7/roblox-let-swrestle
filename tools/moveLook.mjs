// Pictures of the saved moves, as read.luau plays them, on the exported fighters:
//   node tools/moveLook.mjs takedown:0.5,1,1.6 run_f ground_side_hold:1:mirror      -> shots/moves-<first name>.png
// One row for each move; without times it shows six moments.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = process.env.WEB_GAME ?? path.join(root, "../Let's Wrestle"), SIZE = 300;
const asked = process.argv.slice(2).map((a) => { const [name, times = '', how = ''] = a.split(':'); return { name, times: times.split(',').filter(Boolean).map(Number), mirror: how === 'mirror' }; });
if (!asked.length) throw new Error('which moves?');

// Luau poses them, so what you see is what Roblox gets.
const script = path.join(root, `tests/.moveLook-${process.pid}.luau`);
fs.writeFileSync(script, `local read, index = require("../src/shared/moves/read"), require("../src/shared/moves/index")
local pose = read.pose()
for row, want in { ${asked.map((a) => `{ "${a.name}", { ${a.times.join(', ')} }, ${a.mirror} }`).join(', ')} } :: any do
	local move, times = read.open(want[1]), want[2]
	if #times == 0 then for i = 0, 5 do table.insert(times, move.length * i / (if move.loop then 6 else 5)) end end
	for _, t in times do
		for person = 1, (index.moves :: any)[want[1]].people do
			read.sample(move, person, t, pose, want[3])
			print(\`{row} {t} {person} {table.concat(pose, " ")}\`)
		end
	end
end
print("gun", table.concat(index.gun.hand.at, " "), table.concat(index.gun.hand.turn, " "), table.concat(index.gun.thigh.at, " "), table.concat(index.gun.thigh.turn, " "))
`);
let lines; try { lines = execFileSync(path.join(root, 'tools/luau/luau.exe'), [path.relative(root, script)], { cwd: root, encoding: 'utf8', maxBuffer: 1 << 26 }).trim().split(/\r?\n/); } finally { fs.unlinkSync(script); }
const gun = lines.pop().split(/\s+/).slice(1).map(Number), rows = asked.map(() => new Map());
for (const l of lines) { const [row, t, , ...pose] = l.split(' ').map(Number), cells = rows[row - 1]; cells.set(t, [...(cells.get(t) ?? []), pose]); }
const names = fs.readFileSync(path.join(root, 'src/shared/moves/read.luau'), 'utf8').match(/read\.BONES = \{([^}]*)\}/)[1].match(/\w+/g);
const shown = rows.map((cells, i) => ({ name: asked[i].name, pistol: /pistol/.test(asked[i].name), cells: [...cells] })), wide = Math.max(...shown.map((r) => r.cells.length)) * SIZE, high = shown.length * SIZE;

const { chromium } = createRequire(path.join(game, 'package.json'))('playwright-core');
const page = `<!doctype html><body style="margin:0;font:13px sans-serif;color:#fff"><script type="importmap">{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script><script type="module">
import * as THREE from 'three'; import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
const S = ${SIZE}, rows = ${JSON.stringify(shown)}, names = ${JSON.stringify(names)}, gun = ${JSON.stringify(gun)};
const r = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.setSize(${wide}, ${high}); r.setScissorTest(true); document.body.append(r.domElement);
const load = async (f) => { const g = (await new GLTFLoader().loadAsync('/assets/' + f)).scene; g.traverse((o) => { o.frustumCulled = false; }); return g; };
const s = new THREE.Scene(); s.background = new THREE.Color(0x3a4048); s.add(new THREE.HemisphereLight(0xffffff, 0x554a44, 2)); const d = new THREE.DirectionalLight(0xffffff, 2.5); d.position.set(-2, 4, -3); s.add(d, new THREE.GridHelper(12, 24, 0x777777, 0x555555));
const both = [await load('fighters/player.glb'), await load('fighters/slab.glb')], pistol = await load('guns/pistol.glb'); both[1].position.z = -0.79; both[1].rotation.y = Math.PI; s.add(...both); pistol.scale.setScalar(1.16);
rows.forEach((row, y) => row.cells.forEach(([t, people], x) => {
  both.forEach((g, i) => { const p = people[i]; g.visible = !!p; if (p) names.forEach((n, k) => { const b = g.getObjectByName(n); b.quaternion.fromArray(p, k * 4); if (!k) b.position.fromArray(p, 136); }); });
  const at = row.name === 'pistol_draw' && t < 0.13 || row.name === 'pistol_away' && t > 0.375 || !row.pistol ? 7 : 0; both[0].getObjectByName(at ? 'thighR' : 'handR').add(pistol); pistol.position.fromArray(gun, at); pistol.quaternion.fromArray(gun, at + 3);
  const two = people.length > 1, c = new THREE.PerspectiveCamera(two ? 38 : 30, 1, 0.01, 50), z = two ? -1.1 : 0; c.position.set(two ? 4.2 : 3.2, two ? 1.9 : 1.5, z - 2.6); c.lookAt(0, two ? 0.6 : 0.85, z);
  r.setViewport(x * S, ${high} - (y + 1) * S, S, S); r.setScissor(x * S, ${high} - (y + 1) * S, S, S); r.render(s, c);
  const l = document.createElement('div'); l.textContent = row.name + ' ' + t.toFixed(2); l.style = 'position:absolute;left:' + (x * S + 6) + 'px;top:' + (y * S + 4) + 'px'; document.body.append(l);
}));
window.ready = true;</script>`;
const server = http.createServer((q, a) => {
  const url = decodeURIComponent(new URL(q.url, 'http://x').pathname); if (url === '/') return a.setHeader('content-type', 'text/html').end(page);
  const file = url.startsWith('/three/') ? path.join(game, 'node_modules', url) : path.join(root, url); if (!fs.existsSync(file)) return a.writeHead(404).end();
  a.setHeader('content-type', file.endsWith('.js') ? 'text/javascript' : 'application/octet-stream').end(fs.readFileSync(file));
}).listen(0, '127.0.0.1');
await new Promise((ok) => server.once('listening', ok));
const browser = await chromium.launch({ channel: 'chrome' });
try {
  const tab = await browser.newPage({ viewport: { width: wide, height: high } });
  tab.on('pageerror', (e) => console.log('ERROR', e.message)); await tab.goto(`http://127.0.0.1:${server.address().port}/`); await tab.waitForFunction('window.ready');
  const file = path.join(root, `shots/moves-${asked[0].name}.png`); fs.mkdirSync(path.dirname(file), { recursive: true }); await tab.screenshot({ path: file }); console.log(file);
} finally { await browser.close(); server.close(); }
