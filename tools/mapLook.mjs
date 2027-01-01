// Pictures of the exported maps next to the same views in the real web game, to check them without Roblox:
//   node tools/mapLook.mjs [elevator|street] [view view ...]   -> shots/map-<view>.png (the yard) or shots/<map>-<view>.png, web game left, export right
// The web game must be running (GAME_URL, or http://localhost:5173). PLAIN=1 shows the paint without light, GLB=1 reads map.glb instead of the .json files.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.join(root, "../Let's Wrestle"), W = 960, H = 600;
const { chromium } = createRequire(path.join(game, 'package.json'))('playwright-core');
const ALL = { club: { // eye, target, field of view
  spawn: [[0, 1.65, 12.75], [0, 1.6, 0], 80], mat: [[-5.5, 1.7, -5.5], [2, 0.9, 3], 65], dock: [[-3.5, 2.2, 7.5], [-14, 2.2, -0.5], 60], table: [[7.2, 1.9, 3.8], [12.5, 1, -0.6], 65],
  van: [[1.5, 1.7, 5], [8, 1, 9.5], 60], container: [[2, 1.7, -4.5], [8, 1, -9.5], 60], puddle: [[-9.5, 1.65, 4.5], [-6.5, 0, -1.5], 65], corner: [[-14, 6.5, 14], [3, 0, -3], 72], east: [[-6, 1.7, 2], [14, 1.8, -1], 70], up: [[-3, 1.6, 7], [2, 7, -2], 75], above: [[0, 30, 0.1], [0, 0, 0], 62], fence: [[3, 1.7, -8], [-1, 1.8, -16], 75],
}, elevator: {
  doors: [[0, 1.7, 2], [0, 1.5, -2.5], 80], mirror: [[1.9, 1.6, 0.6], [-2.5, 1.5, -0.2], 70], buttons: [[-1.4, 1.6, 0], [2.5, 1.5, -0.4], 80], pads: [[0, 1.6, -1.8], [0, 1.4, 2.5], 85], above: [[2.2, 2.7, 2.2], [-0.8, 0.6, -0.8], 85], floor: [[0.5, 1.7, 1.5], [0, 0, -0.8], 75], behind: [[0.4, 1.9, 3.4], [0, 1, -2], 75], behindWest: [[-3.5, 1.8, 0.6], [1, 1, -0.3], 75],
}, street: {
  start: [[-2.25, 1.75, 7], [-2.25, 1.6, -7], 80], long: [[-1.5, 1.7, 14], [-0.5, 1.6, -8], 65], front: [[4.5, 1.7, -6], [-5, 2, -6], 85], front2: [[4.5, 1.7, 6], [-5, 2, 6], 85], car: [[-1.5, 1.6, 6], [2.4, 0.6, 9.6], 60], car2: [[4.6, 1.6, -6], [1.6, 0.6, -9.6], 60], park: [[-2, 1.7, 2], [8, 1.8, -1], 75], end: [[0, 1.7, -8], [2, 1.6, -16], 75], above: [[6, 9, 13], [-1, 0, -1], 70], up: [[3, 1.6, 6], [-5, 6, -2], 75], close: [[-3.2, 1.7, 0.5], [-5, 1.5, 3], 75], skip: [[3, 1.7, 5], [6.5, 0.8, 9.5], 65], ground: [[-1, 1.7, -2], [0.5, 0, -4.5], 75],
} };
const args = process.argv.slice(2), MAP = args[0] in ALL ? args.shift() : 'club', VIEWS = ALL[MAP], CLUB = MAP === 'club', FOLDER = CLUB ? 'assets/map' : `assets/maps/${MAP}`;
const names = args.length ? args : Object.keys(VIEWS), pieces = fs.readdirSync(path.join(root, FOLDER)).filter((f) => f.endsWith('.json')).map((f) => f.slice(0, -5)).filter((n) => !/^(fire[2-4]|crowdCheer)$/.test(n));
const page = `<!doctype html><body style="margin:0"><script type="importmap">{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script><script type="module">
import * as THREE from 'three'; import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
THREE.ColorManagement.enabled = false; const r = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.outputColorSpace = THREE.LinearSRGBColorSpace; r.setSize(${W}, ${H}); document.body.append(r.domElement);
const scene = new THREE.Scene(), pictures = {}; scene.fog = new THREE.FogExp2(0, ${CLUB ? 0.0135 : 0}); scene.background = new THREE.Color(0x070a0b); scene.fog.color.setRGB(0x33 / 255, 0x28 / 255, 0x3a / 255);
const picture = async (n) => pictures[n] ??= await new THREE.TextureLoader().loadAsync('/${FOLDER}/${process.env.PLAIN ? 'plain/' : ''}' + n + '.png').catch(() => new THREE.TextureLoader().loadAsync('/${FOLDER}/' + n + '.png'));
const paper = async (n, clear) => { const t = await picture(n); t.flipY = false; t.wrapS = t.wrapT = THREE.RepeatWrapping; t.magFilter = THREE.NearestFilter; t.minFilter = THREE.NearestMipmapLinearFilter; t.anisotropy = 4; t.needsUpdate = true; return new THREE.MeshBasicMaterial({ map: t, vertexColors: true, transparent: clear, alphaTest: clear ? 0.04 : 0, fog: n !== 'sky' }); };
if (${!!process.env.GLB}) { const g = await new GLTFLoader().loadAsync('/${FOLDER}/map.glb'), ready = []; g.scene.traverse((o) => { if (o.isMesh && !/^(fire[2-4]|crowdCheer)$/.test(o.name)) ready.push(o); }); for (const o of ready) { const n = o.material.name; o.material = await paper(n, ['marks', 'crowd'].includes(n)); o.material.vertexColors = false; scene.add(o); } }
else for (const n of ${JSON.stringify(pieces)}) { const p = await (await fetch('/${FOLDER}/' + n + '.json')).json(), g = new THREE.BufferGeometry(); for (const [k, v, s] of [['position', p.positions, 3], ['normal', p.normals, 3], ['uv', p.uvs, 2], ['color', p.colours, 3]]) g.setAttribute(k, new THREE.Float32BufferAttribute(v, s)); g.setIndex(p.triangles); scene.add(new THREE.Mesh(g, await paper(p.picture, p.clear))); scene.children.at(-1).name = n; }
${MAP === 'elevator' ? `{ const t = await picture('floors'); t.magFilter = THREE.NearestFilter; for (const x of [-0.3125, 0.3125]) { const o = new THREE.Mesh(new THREE.PlaneGeometry(0.25, 0.9375), new THREE.MeshBasicMaterial({ map: t })); t.repeat.set(1, 0.5); o.position.set(x, 1.53125, -2.612); o.name = 'north'; scene.add(o); } }` : ''}
window.shoot = (eye, to, fov) => { const c = new THREE.PerspectiveCamera(fov, ${W / H}, 0.05, 300); c.position.set(...eye); c.lookAt(...to); const out = { north: eye[2] < -2.5, south: eye[2] > 2.5, west: eye[0] < -2.5, east: eye[0] > 2.5 }; if (${MAP === 'elevator'}) for (const o of scene.children) { const side = o.name.replace('Away', ''); if (side in out) o.visible = out[side] === o.name.endsWith('Away'); } r.render(scene, c); return r.info.render; };
window.ready = true;</script>`;
const server = http.createServer((q, a) => {
  const url = decodeURIComponent(new URL(q.url, 'http://x').pathname); if (url === '/') return a.setHeader('content-type', 'text/html').end(page);
  const file = url.startsWith('/three/') ? path.join(game, 'node_modules', url) : path.join(root, url); if (!fs.existsSync(file)) return a.writeHead(404).end();
  a.setHeader('content-type', file.endsWith('.js') ? 'text/javascript' : 'application/octet-stream').end(fs.readFileSync(file));
}).listen(0, '127.0.0.1');
await new Promise((ok) => server.once('listening', ok));
const browser = await chromium.launch({ channel: 'chrome', args: ['--mute-audio', '--enable-gpu', '--use-angle=d3d11'] }), shots = {}, folder = path.join(root, 'shots'); fs.mkdirSync(folder, { recursive: true });
try {
  const open = async (url) => { const tab = await browser.newPage({ viewport: { width: W, height: H } }); tab.on('pageerror', (e) => console.log('ERROR', e.message)); tab.on('console', (m) => ['error', 'warning'].includes(m.type()) && !m.text().includes('404') && console.log(m.text())); await tab.goto(url); return tab; };
  const mine = await open(`http://127.0.0.1:${server.address().port}/`); await mine.waitForFunction('window.ready', null, { timeout: 60000 });
  for (const n of names) { const info = await mine.evaluate((v) => window.shoot(...v), VIEWS[n]); shots[n] = [null, await mine.screenshot()]; if (n === names[0]) console.log(`${info.calls} draw calls, ${info.triangles} triangles`); }
  await mine.close();
  const web = await open(`${process.env.GAME_URL || 'http://localhost:5173/'}?map=${MAP}&guns=pistol`); await web.waitForFunction(() => window.__game, null, { timeout: 60000 }); await web.click('#start'); await web.waitForTimeout(500);
  await web.evaluate(() => { // the game's own camera, moved; no fighters, guns or menus
    const g = __game, v = g.view; g.input.setActive(false); document.getElementById('hud').style.display = 'none'; document.getElementById('start').hidden = true;
    const update = v.rig.update.bind(v.rig); v.rig.update = (...a) => { update(...a); const s = window.shot; if (!s) return; const cam = v.rig.camera; v.rig.distance = 9; cam.position.set(...s[0]); cam.lookAt(...s[1]); cam.fov = s[2]; cam.updateProjectionMatrix(); for (const m of Object.values(v.models)) m.root.visible = false; };
    const gun = v.viewModel.update.bind(v.viewModel); v.viewModel.update = (...a) => { gun(...a); v.viewModel.root.visible = false; };
  });
  for (const n of names) { await web.evaluate((v) => { window.shot = v; const { player: p, bot } = __game.match; for (const [f, z] of [[p, 40], [bot, 44]]) { Object.assign(f.pos, { x: 0, y: 0, z }); Object.assign(f.prevPos, f.pos); } p.holstered = true; p.holsterBlend = 1; __game.play(0.3, {}); }, VIEWS[n]); shots[n][0] = await web.screenshot(); }
  await web.close();
  const both = await browser.newPage({ viewport: { width: W * 2, height: H } });
  for (const n of names) { await both.setContent(`<body style="margin:0;display:flex">${shots[n].map((s) => `<img src="data:image/png;base64,${s.toString('base64')}">`).join('')}`); await both.waitForTimeout(150); await both.screenshot({ path: path.join(folder, `${CLUB ? 'map' : MAP}-${n}.png`) }); }
  console.log(`shots/${CLUB ? 'map' : MAP}-*.png: ${names.join(' ')}`);
} finally { await browser.close(); server.close(); }
