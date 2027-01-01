// Opens the exported files in a plain three.js viewer and takes a picture of them, to check
// them without Roblox:   node tools/look.mjs [folder of the web game]   -> shots/
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.argv[2] ?? path.join(root, "../Let's Wrestle"));
const { chromium } = createRequire(path.join(game, 'package.json'))('playwright-core');
const page = `<!doctype html><body style="margin:0"><script type="importmap">{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script><script type="module">
import * as THREE from 'three'; import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
const r = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.setSize(1500, 800); document.body.append(r.domElement);
const load = (f) => new GLTFLoader().loadAsync('/assets/' + f);
const stage = () => { const s = new THREE.Scene(); s.background = new THREE.Color(0x3a4048); s.add(new THREE.HemisphereLight(0xffffff, 0x554a44, 2)); const d = new THREE.DirectionalLight(0xffffff, 2.5); d.position.set(-2, 4, -3); s.add(d); return s; };
const shoot = (s, from, to, fov = 35) => { const c = new THREE.PerspectiveCamera(fov, 1500 / 800, 0.01, 50); c.position.set(...from); c.lookAt(...to); s.updateMatrixWorld(true); r.render(s, c); };
window.fighters = async () => { const s = stage(); let x = 2; for (const n of ['player', 'dummy', 'reed', 'flint', 'slab']) { const g = await load('fighters/' + n + '.glb'); g.scene.position.x = x; x -= 1; s.add(g.scene); } shoot(s, [0, 1.3, -5], [0, 0.95, 0]); };
window.move = async (name, t) => { const s = stage(); for (const [who, side, z, yaw] of [['player', 'a', 0, 0], ['slab', 'b', -0.79, Math.PI]]) { const g = await load('fighters/' + who + '.glb'), m = new THREE.AnimationMixer(g.scene); g.scene.traverse((o) => { o.frustumCulled = false; }); g.scene.position.z = z; g.scene.rotation.y = yaw; m.clipAction(g.animations.find((a) => a.name === name + '_' + side)).play(); m.setTime(t); s.add(g.scene); } shoot(s, [3.6, 1.5, 0.6], [0, 0.6, -0.8]); };
window.guns = async () => { const s = stage(); let y = 0.5; for (const n of ['pistol', 'smg', 'rifle', 'sniper']) { const g = await load('guns/' + n + '.glb'); g.scene.position.y = y; y -= 0.3; s.add(g.scene); } shoot(s, [2.2, 0.15, -0.1], [0, 0.05, -0.1]); };
window.ready = true;</script>`;
const server = http.createServer((q, a) => {
  const url = decodeURIComponent(new URL(q.url, 'http://x').pathname); if (url === '/') return a.setHeader('content-type', 'text/html').end(page);
  const file = url.startsWith('/three/') ? path.join(game, 'node_modules', url) : path.join(root, url); if (!fs.existsSync(file)) return a.writeHead(404).end();
  a.setHeader('content-type', file.endsWith('.js') ? 'text/javascript' : 'application/octet-stream').end(fs.readFileSync(file));
}).listen(0, '127.0.0.1');
await new Promise((ok) => server.once('listening', ok));
const browser = await chromium.launch({ channel: 'chrome' }), tab = await browser.newPage({ viewport: { width: 1500, height: 800 } });
tab.on('pageerror', (e) => console.log('ERROR', e.message)); tab.on('console', (m) => ['error', 'warning'].includes(m.type()) && console.log(m.text()));
await tab.goto(`http://127.0.0.1:${server.address().port}/`); await tab.waitForFunction('window.ready'); fs.mkdirSync(path.join(root, 'shots'), { recursive: true });
for (const [name, run] of [['fighters', 'fighters()'], ['guns', 'guns()'], ['takedown-1', "move('takedown', 2.6)"], ['takedown-2', "move('takedown', 3.3)"], ['seoi', "move('seoi', 1.0)"]]) { await tab.evaluate(run); await tab.screenshot({ path: path.join(root, `shots/${name}.png`) }); }
await browser.close(); server.close(); console.log('pictures in shots/');
