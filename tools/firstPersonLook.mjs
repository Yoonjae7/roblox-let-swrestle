// The web game's own first-person view (left) beside the one put back together from the saved files
// (middle), and that through Roblox's own lens as src/client/look/firstPerson.luau moves it, without what
// is too near for its camera (right):   node tools/firstPersonLook.mjs [pistol|smg|rifle|sniper]   -> shots/firstPerson-<gun>.png
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.env.WEB_GAME ?? path.join(root, "../Let's Wrestle")), GUN = process.argv[2] ?? 'pistol';
const { chromium } = createRequire(path.join(game, 'package.json'))('playwright-core');
const { gunSpec } = await import(pathToFileURL(path.join(game, 'src/sim/combat/gunSpec.js')).href), spec = gunSpec(GUN), FULL = spec.magazine;
const weapon = { id: GUN, mode: 0, ammo: FULL, reloading: 0, reloadLength: 1, reloadFromEmpty: false, inspecting: 0, bolting: 0, sinceShot: 99 }, still = { aim: 0, sprinting: false, sliding: false, grounded: true, holsterBlend: 0, swap: 0 };
const reload = (t, empty) => ({ ...still, weapon: { ...weapon, ammo: empty ? 0 : FULL - 1, reloadFromEmpty: empty, reloading: 1 - t } }), inspect = (t) => ({ ...still, weapon: { ...weapon, inspecting: spec.inspectTime * (1 - t) } });
const MOMENTS = [['hip', { ...still, weapon }], ['aimed', { ...still, aim: 1, weapon }], ['just shot', { ...still, weapon }, 2], ['empty', { ...still, weapon: { ...weapon, ammo: 0 } }], ['reload 0.3', reload(0.3, false)], ['reload 0.6', reload(0.6, false)], ['from empty 0.3', reload(0.3, true)], ['from empty 0.8', reload(0.8, true)], ['from empty 0.92', reload(0.92, true)],
  ['inspect 0.25', inspect(0.25)], ['inspect 0.56', inspect(0.56)], ['inspect 0.77', inspect(0.77)], ['half away', { ...still, swap: 0.5, weapon }], ['holster half', { ...still, holsterBlend: 0.5 * (spec.holsterHold ?? 1), weapon }],
  ...(spec.bolt ? [0.3, 0.55].map((t) => [`bolt ${t}`, { ...still, weapon: { ...weapon, ammo: FULL - 1, sinceShot: spec.bolt.time * t, bolting: spec.bolt.time * (1 - t) } }]) : [])].map(([name, me, after]) => ({ name, me, after: after ?? 0 }));

// The saved files are read by the very script Roblox runs.
const script = path.join(root, 'shots/firstPersonLook.tmp.luau'); fs.mkdirSync(path.dirname(script), { recursive: true });
fs.writeFileSync(script, `local read, live, data = require("../src/shared/firstPerson/read"), require("../src/shared/firstPerson/live"), require("../src/shared/firstPerson/${GUN}")
local function text(v: any): string
	if type(v) == "string" then return '"' .. v .. '"' end
	if type(v) ~= "table" then return tostring(v) end
	local list = {}
	if #v > 0 then for _, x in v do table.insert(list, text(x)) end return "[" .. table.concat(list, ",") .. "]" end
	for k, x in v do table.insert(list, '"' .. k .. '":' .. text(x)) end
	return "{" .. table.concat(list, ",") .. "}"
end
for _, m in ${luau(MOMENTS)} do
	local s, out = live.new(data, "${GUN}"), read.new()
	for _ = 1, 30 do live.step(s, 1 / 60, m.me, 0, 0, 0, 0, 0) end
	if m.after > 0 then
		live.shot(s, function() return 0.5 end)
		for i = 1, m.after do m.me.weapon.sinceShot = i / 60; live.step(s, 1 / 60, m.me, 0, 0, 0, 0, 0) end
	end
	read.pose(read.open(data, s.clip), s.at, out, s)
	print(text({ out = out, round = s.roundShown, rounds = s.roundsShown, empty = s.emptyShown == true, heldRound = s.heldRoundShown == true, heldCase = s.heldCaseShown == true, gun = s.gunShown ~= false, nodes = data.about.nodes, bones = data.about.bones }))
end
`);
const ran = spawnSync(path.join(root, 'tools/luau/luau.exe'), ['shots/firstPersonLook.tmp.luau'], { cwd: root, encoding: 'utf8' }); fs.rmSync(script);
if (ran.status) throw new Error(ran.stdout + ran.stderr);
const poses = ran.stdout.trim().split('\n').map((l) => JSON.parse(l));

const used = fs.readFileSync(path.join(root, 'src/client/look/firstPerson.luau'), 'utf8'), number = (name) => Number(used.match(new RegExp(`local ${name} = ([\\d.]+)`))[1]);
const FOV = 80, ZOOM = 1.25, DEPTH = number('DEPTH'), NEAR = (0.5 * 0.28) / number('SIZE'); // in metres: Roblox's camera is taken to see nothing nearer than half a stud
const W = 480, H = 270, page = `<!doctype html><body style="margin:0;background:#222"><script type="importmap">{"imports":{"three":"/game/node_modules/three/build/three.module.js","three/addons/":"/game/node_modules/three/examples/jsm/"}}</script><script type="module">
import * as THREE from 'three'; import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js'; import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { ViewModel } from '/game/src/view/firstPerson/viewModel.js'; import { setGunReflections } from '/game/src/guns/shared/gunParts.js';
const r = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.setSize(${W}, ${H}); r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = 1.05;
const env = new THREE.PMREMGenerator(r).fromScene(new RoomEnvironment(), 0.03).texture; setGunReflections(env);
const files = Object.fromEntries(await Promise.all(['guns/${GUN}', 'firstPerson/rightArm', 'firstPerson/leftArm'].map(async (f) => [f, (await new GLTFLoader().loadAsync('/assets/' + f + '.glb')).scene])));
const scene = new THREE.Scene(), by = {}; scene.background = new THREE.Color(0x56606c);
for (const [f, s] of Object.entries(files)) { scene.add(s); by[f] = {}; s.traverse((o) => { o.frustumCulled = false; (by[f][o.name] ??= o); if (o.isMesh) { o.material.envMap = env; o.material.envMapIntensity = 0.9; } }); }
const shots = [], take = () => { const c = document.createElement('canvas'); c.width = ${W}; c.height = ${H}; const x = c.getContext('2d', { willReadFrequently: true }); x.drawImage(r.domElement, 0, 0); return c; };
const put = (o, p) => { const m = new THREE.Matrix4().compose(new THREE.Vector3(p.x, p.y, p.z), new THREE.Quaternion(p.qx, p.qy, p.qz, p.qw), new THREE.Vector3(1, 1, 1)); o.parent.updateWorldMatrix(true, false); m.premultiply(o.parent.matrixWorld.clone().invert()); m.decompose(o.position, o.quaternion, o.scale); o.updateMatrixWorld(true); };
window.show = (moment, pose) => {
  const v = new ViewModel(['${GUN}']), me = structuredClone(moment.me); v.scene.background = scene.background; v.camera.aspect = ${W} / ${H}; v.camera.updateProjectionMatrix();
  for (let i = 0; i < 30; i++) v.update(1 / 60, me, 0, 0, 0, 0, 0);
  if (moment.after) { const real = Math.random; Math.random = () => 0.5; v.onShot(); Math.random = real; // never while loading: three.js makes its ids with it
    for (let i = 1; i <= moment.after; i++) { me.weapon.sinceShot = i / 60; v.update(1 / 60, me, 0, 0, 0, 0, 0); } }
  for (const o of [v.rig.oldMagazine, ...v.shells]) o.mesh.visible = false; v.flash.shape.visible = false; // loose things are checked by the test
  r.render(v.scene, v.camera); const real = take();
  const g = by['guns/${GUN}'], { nodes, out } = pose; for (const k of ['gun', 'slide', 'trigger', 'magazine']) put(g[nodes[k]], out[k]); g[nodes.round].visible = pose.round; for (const n of nodes.rounds) g[n].visible = pose.rounds;
  if (nodes.held) { put(g[nodes.round], out.round); put(g[nodes.held], out.taken); g[nodes.empty].visible = pose.empty; g[nodes.heldRound].visible = pose.heldRound; g[nodes.heldCase].visible = pose.heldCase; }
  for (const side of ['right', 'left']) { const b = by['firstPerson/' + side + 'Arm'], a = out[side]; for (const k of ['hand', 'fore', 'upper', 'shoulder']) put(b[k], a[k]); pose.bones.slice(2, 17).forEach((n, i) => { const q = a.fingers[i]; b[n].quaternion.set(q.qx, q.qy, q.qz, q.qw); }); }
  const lights = v.scene.children.filter((o) => o.isLight); scene.add(...lights); r.render(scene, v.camera); const ours = take();
  const wide = Math.tan(${FOV} * Math.PI / 360) / (1 + (${ZOOM} - 1) * me.aim), shift = ${DEPTH} * (1 - Math.tan(26 * Math.PI / 180) / wide), cam = new THREE.PerspectiveCamera(Math.atan(wide) * 360 / Math.PI, ${W} / ${H}, 0.001, 50);
  cam.position.z = -shift; r.render(scene, cam); const whole = take(); cam.near = ${NEAR}; cam.updateProjectionMatrix(); r.render(scene, cam); const roblox = take(); scene.remove(...lights);
  const c = document.createElement('canvas'); c.width = ${W * 3}; c.height = ${H}; c.style.cssText = 'display:block;float:left;border:2px solid #222'; const x = c.getContext('2d'); x.drawImage(real, 0, 0); x.drawImage(ours, ${W}, 0); x.drawImage(roblox, ${W * 2}, 0); x.fillStyle = '#fff'; x.font = '16px sans-serif'; x.fillText(moment.name + ': web game', 8, 20); x.fillText('from the saved files', ${W + 8}, 20); x.fillText('in Roblox', ${W * 2 + 8}, 20); document.body.append(c);
  // Same outline? Share of the gun and hands that is there in only one of the two.
  const A = real.getContext('2d').getImageData(0, 0, ${W}, ${H}).data, B = ours.getContext('2d').getImageData(0, 0, ${W}, ${H}).data, bare = [A[0], A[1], A[2]], on = (D, i) => Math.abs(D[i] - bare[0]) + Math.abs(D[i + 1] - bare[1]) + Math.abs(D[i + 2] - bare[2]) > 6; let either = 0, one = 0;
  for (let i = 0; i < A.length; i += 4) { const a = on(A, i), b = on(B, i); if (a || b) either++; if (a !== b) one++; }
  const C = whole.getContext('2d').getImageData(0, 0, ${W}, ${H}).data, D = roblox.getContext('2d').getImageData(0, 0, ${W}, ${H}).data; let all = 0, cut = 0;
  for (let i = 0; i < C.length; i += 4) { if (on(C, i)) all++; if (Math.abs(C[i] - D[i]) + Math.abs(C[i + 1] - D[i + 1]) + Math.abs(C[i + 2] - D[i + 2]) > 6) cut++; }
  return [moment.name, either, one, all, cut];
};
window.ready = true;</script>`;
const server = http.createServer((q, a) => {
  const url = decodeURIComponent(new URL(q.url, 'http://x').pathname); if (url === '/') return a.setHeader('content-type', 'text/html').end(page);
  const file = url.startsWith('/game/') ? path.join(game, url.slice(6)) : path.join(root, url); if (!fs.existsSync(file)) return a.writeHead(404).end();
  a.setHeader('content-type', file.endsWith('.js') ? 'text/javascript' : 'application/octet-stream').end(fs.readFileSync(file));
}).listen(0, '127.0.0.1');
await new Promise((ok) => server.once('listening', ok));
const browser = await chromium.launch({ channel: 'chrome', args: ['--enable-gpu', '--use-angle=d3d11'] });
try {
  const tab = await browser.newPage({ viewport: { width: (W * 3 + 4) * 2, height: (H + 4) * Math.ceil(MOMENTS.length / 2) } });
  tab.on('pageerror', (e) => console.log('ERROR', e.message)); tab.on('console', (m) => m.type() === 'error' && console.log(m.text()));
  await tab.goto(`http://127.0.0.1:${server.address().port}/`); await tab.waitForFunction('window.ready', null, { timeout: 40000 });
  for (const [i, m] of MOMENTS.entries()) { const [name, either, one, all, cut] = await tab.evaluate(([a, b]) => window.show(a, b), [m, poses[i]]); console.log(`${name}: ${either} pixels, ${one} in only one of the two (${((one / either) * 100).toFixed(2)}%); in Roblox ${all} pixels, ${cut} changed by the near cut`); }
  await tab.screenshot({ path: path.join(root, `shots/firstPerson-${GUN}.png`) });
} finally { await browser.close(); server.close(); }
console.log(`shots/firstPerson-${GUN}.png`);
