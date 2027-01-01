// Takes the boxes of bullets on the table out of the web game:   node tools/exportItems.mjs [folder of the web game]
//   -> assets/items/ammo.glb (light, heavy, sniper: one picture for all three) and items-{colour,rough}.png. Then:   node tools/pack.mjs items
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { Glb, png } from './glb.mjs';

const here = path.dirname(fileURLToPath(import.meta.url)), game = path.resolve(process.argv[2] ?? path.join(here, "../../Let's Wrestle")), out = path.join(here, '../assets/items');
const { ItemsView } = await import(pathToFileURL(path.join(game, 'src/view/items/itemsView.js')).href);
const items = ['light', 'heavy', 'sniper'].map((type) => ({ kind: 'ammo', type, pos: { x: 0, y: 0, z: 0 }, wait: 0 })), { boxes } = new ItemsView({ add() {} }, items);

const sheet = boxes.get(items[0]).material.map.image, colour = Buffer.from(sheet.data), rough = Buffer.alloc(colour.length, 255);
for (let i = 0; i < colour.length; i += 4) { const r = colour[i + 3]; colour[i + 3] = r < 31 ? 0 : 255; rough[i] = rough[i + 1] = rough[i + 2] = r; } // the web game keeps roughness where see-through belongs
const skin = png(colour, sheet.width, sheet.height); fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(path.join(out, 'items-colour.png'), skin); fs.writeFileSync(path.join(out, 'items-rough.png'), png(rough, sheet.width, sheet.height));
const glb = new Glb(), texture = glb.picture('items', skin), material = glb.material({ name: 'paint', pbrMetallicRoughness: { baseColorTexture: { index: texture }, baseColorFactor: [1, 1, 1, 1], metallicFactor: 0.5, roughnessFactor: 0.5 } });
for (const item of items) {
  const mesh = boxes.get(item), g = mesh.geometry.clone().scale(mesh.scale.x, mesh.scale.y, mesh.scale.z), n = (g.index?.count ?? g.attributes.position.count) / 3; if (n > 20000) throw new Error(`${item.type}: ${n} triangles, Roblox takes 20000`);
  glb.node({ name: item.type, mesh: glb.mesh(item.type, g, material) }); g.computeBoundingBox();
  console.log(`${item.type}: ${n} triangles, ${g.boundingBox.min.toArray().map((v) => v.toFixed(3))} to ${g.boundingBox.max.toArray().map((v) => v.toFixed(3))}`);
}
const file = glb.file(); fs.writeFileSync(path.join(out, 'ammo.glb'), file); console.log(`assets/items/ammo.glb ${Math.round(file.length / 1024)} KB`);
