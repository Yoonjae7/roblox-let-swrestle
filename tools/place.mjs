// Builds the whole game into one file Studio can open:   node tools/place.mjs   -> LetsWrestle.rbxlx
//   src/shared -> ReplicatedStorage.Shared      src/server -> ServerScriptService.Server
//   src/client -> StarterPlayer.StarterPlayerScripts.Client
// --test also puts tests/studio in ServerStorage, to run there.
// name.luau is a module, name.server.luau runs on the server, name.client.luau for each player.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), out = path.join(root, process.argv.slice(2).find((a) => a !== '--test') ?? 'LetsWrestle.rbxlx');
const LIMIT = 199999; // characters in one script
let id = 0, scripts = 0;
const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const item = (cls, name, props = '', kids = '') => `<Item class="${cls}" referent="R${id++}"><Properties><string name="Name">${esc(name)}</string>${props}</Properties>${kids}</Item>\n`;
// Studio doesn't read a CDATA block that is cut in two, and the moves can hold its end mark.
const source = (text) => `<ProtectedString name="Source">${esc(text)}</ProtectedString>`;

function tree(dir) {
  if (!fs.existsSync(dir)) return '';
  return fs.readdirSync(dir, { withFileTypes: true }).map((e) => {
    const at = path.join(dir, e.name);
    if (e.isDirectory()) return item('Folder', e.name, '', tree(at));
    const m = e.name.match(/^(.*?)(\.server|\.client)?\.luau$/); if (!m) return '';
    const text = fs.readFileSync(at, 'utf8').replaceAll('\r\n', '\n'); scripts++;
    if (text.length > LIMIT) throw new Error(`${e.name}: ${text.length} characters, a script takes ${LIMIT}`);
    // RunContext: 0 legacy, 1 server, 2 client
    return m[2] === '.server' ? item('Script', m[1], `${source(text)}<token name="RunContext">0</token>`) : m[2] === '.client' ? item('LocalScript', m[1], source(text)) : item('ModuleScript', m[1], source(text));
  }).join('');
}
const src = (name) => tree(path.join(root, 'src', name));
const bool = (n, v) => `<bool name="${n}">${v}</bool>`, float = (n, v) => `<float name="${n}">${v}</float>`;
fs.writeFileSync(out, `<roblox version="4">
${item('Workspace', 'Workspace', `${bool('StreamingEnabled', false)}${float('FallenPartsDestroyHeight', -500)}`)}
${item('ReplicatedStorage', 'ReplicatedStorage', '', item('Folder', 'Shared', '', src('shared')))}
${item('ServerScriptService', 'ServerScriptService', '', item('Folder', 'Server', '', src('server')))}
${item('StarterPlayer', 'StarterPlayer', '', item('StarterPlayerScripts', 'StarterPlayerScripts', '', item('Folder', 'Client', '', src('client'))))}
${item('Players', 'Players', bool('CharacterAutoLoads', false))}
${process.argv.includes('--test') ? item('ServerStorage', 'ServerStorage', '', tree(path.join(root, 'tests/studio'))) : ''}
${item('Lighting', 'Lighting', `<token name="LightingStyle">0</token>${float('Brightness', 0)}${float('ClockTime', 0)}<Color3 name="Ambient"><R>0</R><G>0</G><B>0</B></Color3><Color3 name="OutdoorAmbient"><R>0</R><G>0</G><B>0</B></Color3>`)}
</roblox>
`);
console.log(`${path.basename(out)}: ${scripts} scripts, ${Math.round(fs.statSync(out).size / 1024)} KB`);
