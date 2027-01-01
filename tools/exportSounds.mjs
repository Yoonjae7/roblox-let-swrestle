// Puts every recording the game needs into a few long files ("sheets") and writes down where each one is,
// and how loud, how high and how far the web game plays it:   node tools/exportSounds.mjs [folder of the web game]
// Writes assets/sounds/ and src/shared/soundList.luau. The id of a sheet is kept as long as the sheet stays the same.
//
// Few files, because Roblox only takes 100 audio uploads a month from an unverified account. Chrome opens the recordings
// and Blender, if it is on this computer, writes .ogg (Vorbis, the kind Roblox takes). Without Blender they stay .wav.
// The numbers are not copied by hand: the web game's own sound code runs here and says what it would play.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.argv[2] ?? path.join(root, "../Let's Wrestle")), out = path.join(root, 'assets/sounds'), listFile = path.join(root, 'src/shared/soundList.luau');
const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href), from = path.join(game, 'public/sounds');
globalThis.location = { search: '?map=club' };
const { GameAudio } = await load('audio/audio.js'), { RECORDINGS } = await load('audio/recordings.js'), { CONFIG } = await load('config.js'), { liftSound } = await load('audio/lift.js'), { Voices } = await load('audio/voices.js');
const short = (v) => Number(v.toFixed(3)), GUNS = Object.keys(CONFIG.weapons);
const MOST_PAN = 0.6; // how far to one side the web game puts a sound that is exactly there

// ---- What plays when something happens
/** An ear that only writes down what it is asked to play. */
const ear = () => { const list = []; return { list, play: (sound, o = {}) => { list.push({ sound, volume: o.gain ?? 1, pitch: o.rate ?? 1, vary: o.vary ?? 0.04, echo: o.echo ?? 0, delay: o.delay ?? 0, pan: o.pan ?? 0, choke: !!o.choke }); } }; };
/** Everything the web game plays for one event. `away`: metres between the ears and where it happens, straight ahead or to the right. */
function heard(event, { away = 1e-9, right = false, theirs = false, gun = 'pistol', ground = 'side', surface = 'asphalt', luck = 0 } = {}) {
  const { list, play } = ear(), audio = Object.assign(Object.create(GameAudio.prototype), { play }), at = right ? { x: away, y: 0, z: 0 } : { x: 0, y: 0, z: -away };
  const player = { pos: { x: 0, y: 0, z: 0 }, yaw: 0, weapon: { id: gun }, surface, grapple: { ground: { at: ground } } }, bot = { pos: at, weapon: { id: gun } };
  const roll = Math.random; Math.random = () => luck; // the web game varies a shell's fall a little
  audio.handle({ id: theirs ? 'bot' : 'player', point: at, ...event }, { player, bot, rounds: { mode: 'match' } }); Math.random = roll;
  return list;
}
const round = (l) => ({ sound: l.sound, volume: short(l.volume), pitch: short(l.pitch), vary: short(l.vary), ...(l.echo && { echo: short(l.echo) }), ...(l.delay && { delay: short(l.delay) }), ...(l.choke && { choke: true }) });
/** One side of an event, with how it changes by distance, by direction and by chance. */
function marked(event, how) {
  const fade = 1 / 1.6, near = heard(event, how), far = heard(event, { ...how, away: 10 }), right = heard(event, { ...how, away: 10, right: true }), late = heard(event, { ...how, luck: 1 }), mud = heard(event, { ...how, surface: 'mud' }).map((l) => l.sound);
  return near.map((l, i) => {
    const k = far[i].volume / l.volume, keep = (k - fade) / (1 - fade), side = (right[i].pan - far[i].pan) / MOST_PAN, more = late[i].delay - l.delay;
    return { ...round(l), fades: k < 0.999, ...(keep > 0.001 && keep < 0.999 && { keep: short(keep) }), ...(Math.abs(side) > 0.001 && { side: short(side) }), ...(Math.abs(l.pan) > 0.001 && { pan: short(l.pan) }), ...(more > 0.001 && { more: short(more) }), ...(!mud.includes(l.sound) && { dry: true }) };
  });
}
const both = (own, theirs, rest = {}) => (JSON.stringify(own) === JSON.stringify(theirs) ? { ...rest, own } : { ...rest, own, theirs });
function plain(event, how = {}) {
  const own = marked(event, how), theirs = marked(event, { ...how, theirs: true });
  if (!own.length) throw new Error(`The web game plays nothing for ${JSON.stringify(event)}`);
  return both(own, theirs);
}
/** An event whose volume or pitch follows a number of its own: volume = (base + each x number) up to most, times `times`. Checked against the web game. */
function follows(event, by, points, layers, { missing, ...how } = {}) {
  const side = (theirs) => {
    const rows = layers(theirs);
    const num = (n, value) => (typeof n === 'object' ? Math.min(n.most ?? 1e9, n.base + n.each * Math.min(n.limit ?? 1e9, value)) * (n.times ?? 1) : n);
    for (const value of points) {
      const want = heard({ ...event, [by]: value }, { ...how, theirs }), got = rows.filter((r) => value > (r.over ?? -1e9) && value < (r.under ?? 1e9));
      if (want.length !== got.length) throw new Error(`${event.type}: ${want.length} sounds in the web game, ${got.length} here`);
      got.forEach((r, i) => { if (want[i].sound !== r.sound || Math.abs(num(r.volume, value) - want[i].volume) > 1e-6 || Math.abs(num(r.pitch ?? 1, value) - want[i].pitch) > 1e-6) throw new Error(`${event.type} at ${by} ${value}: the web game changed, ${JSON.stringify(want[i])} is not ${JSON.stringify(r)}`); });
    }
    // The rest is read at a number where all of them play.
    const all = points.find((v) => rows.every((r) => v > (r.over ?? -1e9) && v < (r.under ?? 1e9))), like = marked({ ...event, [by]: all }, { ...how, theirs });
    return rows.map((r, i) => ({ ...like[i], ...r }));
  };
  return both(side(false), side(true), { by, ...(missing !== undefined && { missing }) });
}
const step = (surface) => follows({ type: 'footstep', surface }, 'speed', [0, 3, 6, 12], (theirs) => [{ sound: surface === 'mud' ? 'stepMud' : 'stepHard', volume: { base: theirs ? 0.45 : 0.4, each: 0.07, most: 1, ...(surface === 'concrete' && !theirs && { times: 1.1 }) } }]);
const landing = (surface) => follows({ type: 'land', surface }, 'impact', [0, 4, 7, 20], (theirs) => [{ sound: surface === 'mud' ? 'stepMud' : 'land', volume: { base: 0.25, each: theirs ? 0.1 : 0.11, most: theirs ? 1 : 1.1 } }]);
const fist = (type, part) => follows({ type, part, punch: true }, 'weight', [0.35, 0.7, 0.95, 1.05, 1.35, 2], () => {
  const smack = { sound: 'punchHit', volume: { base: type === 'healthHit' ? 0.7 : 0.5, each: 0.35, limit: 1.6 }, pitch: { base: part === 'body' ? 1.06 : 1.14, each: -0.2, limit: 1.6 } }, thud = { sound: 'bodyHit', over: 0.95, volume: { base: 0, each: 0.35, limit: 1.6 }, pitch: 0.85 };
  return [thud, smack, ...(type === 'shieldHit' ? [{ sound: 'shieldHit', volume: 0.4 }] : type === 'shieldBreak' ? [{ sound: 'shieldBreak', volume: 1.25 }] : [])];
}, { missing: 0.7 });
const punch = (name, pitch) => follows({ type: 'punch', name }, 'power', [0, 0.5, 1], (theirs) => [{ sound: 'swing', volume: theirs ? { base: 0.32, each: 0.16 } : { base: 0.45, each: 0.225 }, pitch }]);
const slap = { sound: 'floorSlap', over: 0.14, volume: { base: 0.3, each: 0.5 } }, tight = { sound: 'squeeze', volume: 0.6 }, strains = [0, 0.1, 0.2, 0.5, 0.84, 0.9, 1];

const events = {
  impactHard: plain({ type: 'impact', material: 'concrete' }), impactMetal: plain({ type: 'impact', material: 'metal' }), impactSoft: plain({ type: 'impact', material: 'wood' }),
  // shield and health
  shieldHit: plain({ type: 'shieldHit' }), shieldBreak: plain({ type: 'shieldBreak' }), bodyHit: plain({ type: 'healthHit' }), headshot: plain({ type: 'healthHit', headshot: true }), down: plain({ type: 'down' }),
  // punches
  jab: punch('jab', 1.15), cross: punch('cross', 1.05), hook: punch('hook', 0.95),
  fistOnShield: fist('shieldHit', 'head'), fistOnShieldBody: fist('shieldHit', 'body'), fistBreaksShield: fist('shieldBreak', 'head'), fistBreaksShieldBody: fist('shieldBreak', 'body'), fistOnHealth: fist('healthHit', 'head'), fistOnHealthBody: fist('healthHit', 'body'),
  // wrestling and the ground
  slam: plain({ type: 'slam', surface: 'asphalt' }), slamMud: plain({ type: 'slam', surface: 'mud' }), slamHigh: plain({ type: 'slam', surface: 'asphalt', move: 'suplex' }), slamHighMud: plain({ type: 'slam', surface: 'mud', move: 'suplex' }),
  gunLand: plain({ type: 'gunLand', hard: true }), gunBounce: plain({ type: 'gunLand', hard: false }),
  squeezeArm: follows({ type: 'squeeze' }, 'strain', strains, () => [{ sound: 'creak', volume: { base: 0.35, each: 0.75 } }, slap, tight], { ground: 'side' }),
  squeezeNeck: follows({ type: 'squeeze' }, 'strain', strains, () => [{ ...slap, under: 0.85 }, tight], { ground: 'back' }),
  breakArm: plain({ type: 'break', breaks: 'arm' }), breakOut: plain({ type: 'break', breaks: 'out' }),
  // feet
  stepHard: step('asphalt'), stepConcrete: step('concrete'), stepMud: step('mud'), stepQuiet: plain({ type: 'footstep', surface: 'asphalt', speed: 2, quiet: true }), stepQuietConcrete: plain({ type: 'footstep', surface: 'concrete', speed: 2, quiet: true }), stepQuietMud: plain({ type: 'footstep', surface: 'mud', speed: 2, quiet: true }),
  land: landing('asphalt'), landMud: landing('mud'),
};
// Everything else the web game's rules can say: the ones with a sound go in by their own name, the others are written down as silent.
const SORTED = new Set(['impact', 'shieldHit', 'shieldBreak', 'healthHit', 'down', 'punch', 'slam', 'gunLand', 'squeeze', 'break', 'footstep', 'land']); // above, by pick.event
const GUN_EVENTS = ['shot', 'dryFire', 'magOut', 'magIn', 'slideBack', 'slideForward', 'boltLift', 'boltPull', 'boltPush', 'boltLock', 'shellOut', 'modeSwitch', 'pickUpGun'], silent = [];
const rules = fs.readdirSync(path.join(game, 'src/sim'), { recursive: true }).filter((f) => f.endsWith('.js')).map((f) => fs.readFileSync(path.join(game, 'src/sim', f), 'utf8')).join('\n');
for (const type of [...new Set([...rules.matchAll(/\btype: (?:[\w.]+ \? )?'(\w+)'(?: : '(\w+)')?/g)].flatMap((m) => [m[1], m[2]]).filter(Boolean))].sort()) {
  if (SORTED.has(type) || GUN_EVENTS.includes(type) || type in CONFIG.ammo || ['mud', 'concrete'].includes(type)) continue; // the last ones are not events
  if (type === 'talkBump') { const e = ear(); Voices.prototype.handle.call({ audio: e }, { type }); events[type] = { own: e.list.map((l) => ({ ...round(l), fades: false })) }; continue; }
  if (heard({ type }).length || heard({ type }, { theirs: true }).length) events[type] = plain({ type }); else silent.push(type);
}
// What a gun does is in the list once for each gun that can do it: 'rifle.magIn'.
for (const gun of GUNS) for (const type of GUN_EVENTS) if (type === 'pickUpGun' || RECORDINGS[`${gun}.${type}`]) events[`${gun}.${type}`] = plain({ type, weapon: gun }, { gun });

// Looking the guns over, and the sniper's own way on and off the back. Played like any other part of the gun.
const inspect = [], holster = [], partOf = (gun, name) => { const e = ear(); GameAudio.prototype.gunPart.call(e, name, { player: { weapon: { id: gun } } }); return round(e.list[0]); };
for (const gun of GUNS) {
  const moves = await load(`guns/${gun}/animations.js`), part = (name) => partOf(gun, name);
  for (const [at, name] of moves.inspectSounds) inspect.push({ gun, at, ...part(name) });
  for (const [at, name, way] of moves.holsterSounds ?? []) holster.push({ gun, at, ...(way < 0 && { back: true }), ...part(name) });
}
const lift = Object.fromEntries(['jolt', 'start'].map((what) => { const e = ear(); liftSound(e, what); return [what, e.list.map(round)]; }));
// The web game's menu is silent. These are ours: small, real gun sounds, quiet.
const clicks = { press: { sound: 'pistol.modeSwitch', volume: 0.35, pitch: 1, vary: 0.03 }, back: { sound: 'pistol.dryFire', volume: 0.3, pitch: 0.9, vary: 0.03 }, start: { sound: 'pistol.slideForward', volume: 0.5, pitch: 1, vary: 0.02, echo: 0.1 } };
// The web game has one echo, a narrow brick alley, and no surroundings. The yard keeps it; the other two are ours.
const places = { club: { decay: 1.3, density: 0.8, diffusion: 0.9, level: 1 }, elevator: { decay: 0.45, density: 1, diffusion: 1, level: 0.7 }, street: { decay: 1.7, density: 0.6, diffusion: 0.7, level: 0.8 } };

// ---- Which recordings, and where from
const used = [...new Set([...Object.values(events).flatMap((e) => [...e.own, ...(e.theirs ?? [])]), ...inspect, ...holster, ...Object.values(lift).flat(), ...Object.values(clicks)].map((l) => l.sound))];
const credits = fs.readFileSync(path.join(from, 'CREDITS.md'), 'utf8'), rows = credits.split('\n').filter((l) => l.startsWith('|')).map((l) => l.split('|').slice(1, -1).map((c) => c.trim()));
const licence = Object.fromEntries(rows.filter((r) => r.length === 4).map((r) => [r[0], r[3]])), madeOf = Object.fromEntries(rows.filter((r) => r.length === 3).map((r) => [r[0].replaceAll('`', ''), r[2]]));
for (const name of used) {
  const sources = [...new Set((madeOf[name] ?? '').split(', ').map((s) => s.split(':')[0]))]; if (!RECORDINGS[name]) throw new Error(`${name}: no recording`);
  for (const s of sources) if (licence[s] !== 'CC0 1.0') throw new Error(`${name}: ${s || 'its source'} is not listed as CC0 in CREDITS.md`);
}
const WORLD = ['step', 'land', 'slide', 'impact', 'gunLand', 'ammoBox'], sheetOf = (name) => (GUNS.includes(name.split('.')[0]) ? 'guns' : WORLD.some((w) => name.startsWith(w)) ? 'world' : 'body');
const unused = Object.keys(RECORDINGS).filter((n) => !used.includes(n));

// ---- The sheets
const LEVEL = 0.8; // some recordings go over full, which a browser can play and a file can't hold: all a bit softer, and `master` makes up for it
const RATE = 44100, GRID = 441, GAP = 0.4, START = 0.5; // each sound begins on a hundredth of a second, with at least this much silence after it
const blender = [process.env.BLENDER, ...['C:/Program Files/Blender Foundation'].flatMap((d) => (fs.existsSync(d) ? fs.readdirSync(d).sort().reverse().map((v) => `${d}/${v}/blender.exe`) : []))].find((f) => f && fs.existsSync(f));
const old = Object.fromEntries([...(fs.existsSync(listFile) ? fs.readFileSync(listFile, 'utf8') : '').matchAll(/hash = "(\w+)",\s*id = "([^"]*)"/g)].map((m) => [m[1], m[2]])); // what was filled in after uploading
const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'sheets-')), files = {}, sheets = {}, about = [];
const { chromium } = createRequire(path.join(game, 'package.json'))('playwright-core'), browser = await chromium.launch({ channel: 'chrome', args: ['--mute-audio'] });
const page = await browser.newPage();
const open = async (data) => { // any sound file -> one channel at RATE
  const text = await page.evaluate(async ([text, rate]) => {
    const b = await new OfflineAudioContext(1, 1, rate).decodeAudioData(Uint8Array.from(atob(text), (c) => c.charCodeAt(0)).buffer), bytes = new Uint8Array(b.getChannelData(0).slice().buffer);
    let s = ''; for (let k = 0; k < bytes.length; k += 8192) s += String.fromCharCode(...bytes.subarray(k, k + 8192)); return btoa(s);
  }, [data.toString('base64'), RATE]), b = Buffer.from(text, 'base64');
  return new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
};
function wav(samples) {
  const b = Buffer.alloc(44 + samples.length * 2); b.write('RIFF', 0); b.writeUInt32LE(b.length - 8, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(RATE, 24); b.writeUInt32LE(RATE * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(samples.length * 2, 40);
  samples.forEach((v, i) => b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), 44 + i * 2)); return b;
}
const loudest = (d, a, b) => { let m = 0; for (let i = Math.max(0, a); i < Math.min(d.length, b); i++) m = Math.max(m, Math.abs(d[i])); return m; };
try {
  for (const sheet of ['guns', 'body', 'world']) {
    const parts = [], hash = createHash('sha256').update(`${LEVEL} `); let at = Math.round((START * RATE) / GRID) * GRID;
    for (const name of used.filter((n) => sheetOf(n) === sheet).sort()) for (let i = 1; i <= RECORDINGS[name]; i++) {
      const data = fs.readFileSync(path.join(from, `${name}.${i}.ogg`)), d = (await open(data)).map((v) => v * LEVEL), place = { sheet, from: short(at / RATE), seconds: short(d.length / RATE) };
      (files[name] ??= []).push(place); parts.push({ name: `${name}.${i}`, at, d }); hash.update(`${name}.${i} ${place.from} ${place.seconds} `).update(data);
      at = Math.ceil((at + d.length + GAP * RATE) / GRID) * GRID;
    }
    const whole = new Float32Array(at); for (const p of parts) whole.set(p.d, p.at);
    let file = path.join(temp, `${sheet}.wav`), said = ''; fs.writeFileSync(file, wav(whole));
    if (blender) {
      const ogg = path.join(temp, `${sheet}.ogg`), script = `import aud; aud.Sound.file(${JSON.stringify(file)}).write(${JSON.stringify(ogg)}, ${RATE}, 1, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 224000)`;
      said = execFileSync(blender, ['-b', '--factory-startup', '--python-exit-code', '1', '--python-expr', script], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
      if (!fs.existsSync(ogg)) throw new Error(`Blender made no ${sheet}.ogg: ${said}`); file = ogg;
    }
    // Opened again and compared: everything still in its place, and silence in between.
    const again = await open(fs.readFileSync(file)); let worst = 0, noise = 0, error = 0, power = 0; whole.forEach((v, i) => { power += v * v; error += (v - (again[i] ?? 0)) ** 2; }); const clean = 10 * Math.log10(power / (error + 1e-12)); // dB of sound over what the packing spoils
    for (const [k, p] of parts.entries()) {
      const best = { off: 0, score: -1 }, n = Math.min(p.d.length, 8000);
      for (let off = -600; off <= 600; off++) { let sum = 0, a = 0; for (let i = 0; i < n; i += 3) { const v = again[p.at + off + i] ?? 0; sum += v * p.d[i]; a += v * v; } const score = sum / Math.sqrt(a + 1e-9); if (score > best.score) Object.assign(best, { off, score }); }
      worst = Math.max(worst, Math.abs(best.off)); noise = Math.max(noise, loudest(again, p.at + p.d.length + 0.1 * RATE, (parts[k + 1]?.at ?? again.length) - 0.02 * RATE));
    }
    if (clean < 15 || worst > RATE * 0.002 || noise > 0.003 || Math.abs(again.length - at) > RATE * 0.1) throw new Error(`${path.basename(file)}: only ${clean.toFixed(0)} dB clean, sounds moved by ${worst} samples, ${noise.toFixed(4)} loud in the silence, ${again.length} samples instead of ${at}`);
    const mark = hash.digest('hex').slice(0, 16), name = `${sheet}${path.extname(file)}`, size = fs.statSync(file).size, seconds = short(at / RATE);
    if (size > 20e6 || seconds > 420) throw new Error(`${name} is too long or too big for Roblox`);
    sheets[sheet] = { file: `assets/sounds/sheets/${name}`, seconds, hash: mark, id: old[mark] ?? '' };
    about.push({ name, file, sounds: parts.length, text: `${name}: ${parts.length} recordings, ${Math.round(seconds)} s, ${(size / 1e6).toFixed(1)} MB, moved ${worst} samples, ${clean.toFixed(0)} dB clean, silence ${(20 * Math.log10(noise + 1e-9)).toFixed(0)} dB, loudest ${loudest(whole, 0, at).toFixed(2)} then ${loudest(again, 0, again.length).toFixed(2)}${old[mark] ? ', id kept' : ''}` });
  }
  // Only now, when all went well, the old files make room.
  fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(path.join(out, 'sheets'), { recursive: true });
  for (const a of about) fs.copyFileSync(a.file, path.join(out, 'sheets', a.name));
} finally { await browser.close(); fs.rmSync(temp, { recursive: true, force: true }); }

fs.writeFileSync(path.join(out, 'CREDITS.md'), `${credits.trimEnd()}

## On Roblox
This part is written by \`tools/exportSounds.mjs\`, everything above is copied from the web game. The recordings are only put one after
the other in \`sheets/\`, a little softer, with silence in between. \`src/shared/soundList.luau\` says where each one starts.

| File | Recordings | Licence of everything in it |
|---|---|---|
${about.map((a) => `| \`sheets/${a.name}\` | ${a.sounds} | CC0 1.0 |`).join('\n')}
`);
fs.writeFileSync(listFile, `-- Made by tools/exportSounds.mjs from the web game, don't edit by hand. Ids go in with:   node tools/soundIds.mjs guns=123 body=456 world=789
-- sheets: the long files to upload. hash: changes when the sheet does, then it has to be uploaded again.
-- files: where each recording is, in seconds of its sheet, with its versions. Play any of them, never the same twice in a row.
-- events: what is heard when something happens, see soundPick. own: when you do it. theirs: when the other fighter does; missing means the same.
--   volume  1 is as recorded, then everything times \`master\`. pitch: playback speed. vary: pitch goes this much up or down by chance.
--   volume or pitch as a table follows the event's own number (\`by\`, or \`missing\` without one): min(most, base + each * min(limit, number)) * times.
--   over, under   only when that number is higher, lower than this. dry: not when you stand in mud.
--   delay   seconds later, and up to \`more\` on top by chance. echo: how much of it goes into the echo. choke: a new one fades the last one out.
--   fades   quieter with distance: times 1 / (1 + perMetre * metres). keep: this part never fades.
--   side    1: heard from where it happens. pan: always this much to the right.
-- silent: events that make no sound in the web game either.
-- inspect, holster: moments from 0 to 1 of looking a gun over and of putting it away (back: while it comes out again).
-- lift, places: the elevator's own sounds, and the echo of each map. clicks: for menus. part: how any single part of a gun is played.
return ${luau({ master: short(CONFIG.audio.volume / LEVEL), perMetre: 0.06, volumeVary: 0.1, sheets, files, events, silent, inspect, holster, lift, places, clicks, part: { ...partOf('pistol', 'magIn'), sound: undefined } })}
`);
console.log(`${used.length} sounds, all CC0; ${Object.keys(events).length} events\n${about.map((a) => a.text).join('\n')}\nno sound: ${silent.join(' ')}${unused.length ? `\nnot used: ${unused.join(' ')}` : ''}`);
