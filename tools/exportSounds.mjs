// Copies the recordings the first version needs out of the web game and writes down how loud,
// how high and how far it plays them:   node tools/exportSounds.mjs [folder of the web game]
// Writes assets/sounds/ and src/shared/soundList.luau. Ids filled in there are kept.
//
// The recordings are Opus inside .ogg, which Roblox may refuse (its .ogg is Vorbis), so each also comes as .wav.
// The numbers are not copied by hand: the web game's own sound code runs here and says what it would play.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { luau } from './luau.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), game = path.resolve(process.argv[2] ?? path.join(root, "../Let's Wrestle")), out = path.join(root, 'assets/sounds'), listFile = path.join(root, 'src/shared/soundList.luau');
const load = (file) => import(pathToFileURL(path.join(game, 'src', file)).href), from = path.join(game, 'public/sounds');
globalThis.location = { search: '?map=club' };
const { GameAudio } = await load('audio/audio.js'), { RECORDINGS } = await load('audio/recordings.js'), { CONFIG } = await load('config.js');
const short = (v) => Number(v.toFixed(3));

// ---- What plays when something happens
/** Everything the web game plays for one event. `away`: metres between the ears and where it happens. */
function heard(event, { away = 1e-9, theirs = false } = {}) {
  const list = [], audio = Object.assign(Object.create(GameAudio.prototype), { play: (sound, o = {}) => { list.push({ sound, volume: o.gain ?? 1, pitch: o.rate ?? 1, vary: o.vary ?? 0.04, echo: o.echo ?? 0, delay: o.delay ?? 0, choke: !!o.choke }); } });
  const player = { pos: { x: 0, y: 0, z: 0 }, yaw: 0, weapon: { id: 'pistol' }, surface: 'asphalt' }, bot = { pos: { x: 0, y: 0, z: -away }, weapon: { id: 'pistol' } };
  const roll = Math.random; Math.random = () => 0.5; // the web game varies a shell's fall a little
  audio.handle({ id: theirs ? 'bot' : 'player', point: { x: 0, y: 0, z: -away }, ...event }, { player, bot, rounds: { mode: 'match' } }); Math.random = roll;
  return list;
}
const round = (l) => ({ sound: l.sound, volume: short(l.volume), pitch: short(l.pitch), vary: short(l.vary), ...(l.echo && { echo: short(l.echo) }), ...(l.delay && { delay: short(l.delay) }), ...(l.choke && { choke: true }) });
/** An event with fixed numbers. fades: it gets quieter with distance in the web game; keep: this much is always left. */
function plain(event) {
  const near = heard(event), far = heard(event, { away: 10 }), other = heard(event, { theirs: true }), otherFar = heard(event, { theirs: true, away: 10 }), fade = 1 / 1.6;
  const mark = (a, b) => a.map((l, i) => { const k = b[i].volume / l.volume, keep = (k - fade) / (1 - fade); return { ...round(l), fades: k < 0.999, ...(keep > 0.001 && keep < 0.999 && { keep: short(keep) }) }; });
  const own = mark(near, far), theirs = mark(other, otherFar); if (!own.length) throw new Error(`The web game plays nothing for ${JSON.stringify(event)}`);
  return JSON.stringify(own) === JSON.stringify(theirs) ? { own } : { own, theirs };
}
/** An event whose volume or pitch follows a number of its own: volume = (base + each x number) up to most, times `times`. Checked against the web game. */
function follows(event, by, points, layers) {
  const side = (theirs) => layers(theirs).map((l) => ({ ...l }));
  const result = {}; for (const [name, theirs] of [['own', false], ['theirs', true]]) {
    const rows = side(theirs); for (const value of points) {
      const want = heard({ ...event, [by]: value }, { theirs }), got = rows.filter((r) => value > (r.over ?? -1e9));
      if (want.length !== got.length) throw new Error(`${event.type}: ${want.length} sounds in the web game, ${got.length} here`);
      got.forEach((r, i) => { const num = (n) => (typeof n === 'object' ? Math.min(n.most ?? 1e9, n.base + n.each * Math.min(n.limit ?? 1e9, value)) * (n.times ?? 1) : n); if (want[i].sound !== r.sound || Math.abs(num(r.volume) - want[i].volume) > 1e-6 || Math.abs(num(r.pitch ?? 1) - want[i].pitch) > 1e-6) throw new Error(`${event.type} at ${by} ${value}: the web game changed, ${JSON.stringify(want[i])} is not ${JSON.stringify(r)}`); });
    }
    const like = heard({ ...event, [by]: points.at(-1) }, { theirs }), far = heard({ ...event, [by]: points.at(-1) }, { theirs, away: 10 });
    result[name] = rows.map((r, i) => ({ ...round(like[i]), ...r, fades: far[i].volume < like[i].volume - 1e-6 }));
  }
  return JSON.stringify(result.own) === JSON.stringify(result.theirs) ? { by, own: result.own } : { by, ...result };
}
const step = (surface) => follows({ type: 'footstep', surface }, 'speed', [0, 3, 6, 12], (theirs) => [{ sound: surface === 'mud' ? 'stepMud' : 'stepHard', volume: { base: theirs ? 0.45 : 0.4, each: 0.07, most: 1, ...(surface === 'concrete' && !theirs && { times: 1.1 }) } }]);
const landing = (surface) => follows({ type: 'land', surface }, 'impact', [0, 4, 7, 20], (theirs) => [{ sound: surface === 'mud' ? 'stepMud' : 'land', volume: { base: 0.25, each: theirs ? 0.1 : 0.11, most: theirs ? 1 : 1.1 } }]);
const fist = (type, part) => follows({ type, part, punch: true }, 'weight', [0.35, 0.7, 0.95, 1.05, 1.35, 2], () => {
  const smack = { sound: 'punchHit', volume: { base: type === 'healthHit' ? 0.7 : 0.5, each: 0.35, limit: 1.6 }, pitch: { base: part === 'body' ? 1.06 : 1.14, each: -0.2, limit: 1.6 } }, thud = { sound: 'bodyHit', over: 0.95, volume: { base: 0, each: 0.35, limit: 1.6 }, pitch: 0.85 };
  return [thud, smack, ...(type === 'shieldHit' ? [{ sound: 'shieldHit', volume: 0.4 }] : type === 'shieldBreak' ? [{ sound: 'shieldBreak', volume: 1.25 }] : [])];
});
const events = {
  // pistol
  shot: plain({ type: 'shot', weapon: 'pistol' }), ...Object.fromEntries(['dryFire', 'magOut', 'magIn', 'slideBack', 'slideForward', 'modeSwitch', 'draw', 'holster'].map((type) => [type, plain({ type })])),
  impactHard: plain({ type: 'impact', material: 'concrete' }), impactMetal: plain({ type: 'impact', material: 'metal' }), impactSoft: plain({ type: 'impact', material: 'wood' }),
  // shield and health
  shieldHit: plain({ type: 'shieldHit' }), shieldBreak: plain({ type: 'shieldBreak' }), bodyHit: plain({ type: 'healthHit' }), headshot: plain({ type: 'healthHit', headshot: true }), down: plain({ type: 'down' }),
  // punches
  jab: plain({ type: 'punch', name: 'jab' }), cross: plain({ type: 'punch', name: 'cross' }), hook: plain({ type: 'punch', name: 'hook' }),
  fistOnShield: fist('shieldHit', 'head'), fistOnShieldBody: fist('shieldHit', 'body'), fistBreaksShield: fist('shieldBreak', 'head'), fistOnHealth: fist('healthHit', 'head'), fistOnHealthBody: fist('healthHit', 'body'),
  ...Object.fromEntries(['blocked', 'parry', 'counter', 'slip', 'evade', 'stunned', 'knockdown'].map((type) => [type, plain({ type })])),
  // wrestling and the ground
  ...Object.fromEntries(['shoot', 'tackle', 'leap', 'grab', 'sprawl', 'stuffed', 'position', 'escape', 'brokeOut', 'thrownOff', 'throwGun'].map((type) => [type, plain({ type })])),
  slam: plain({ type: 'slam', surface: 'asphalt' }), slamMud: plain({ type: 'slam', surface: 'mud' }), gunLand: plain({ type: 'gunLand', hard: true }), gunBounce: plain({ type: 'gunLand', hard: false }),
  // feet
  stepHard: step('asphalt'), stepConcrete: step('concrete'), stepMud: step('mud'), stepQuiet: plain({ type: 'footstep', surface: 'asphalt', speed: 2, quiet: true }), stepQuietMud: plain({ type: 'footstep', surface: 'mud', speed: 2, quiet: true }),
  land: landing('asphalt'), landMud: landing('mud'), slide: plain({ type: 'slide' }),
};

// ---- The files
const used = [...new Set([...Object.values(events).flatMap((e) => [...e.own, ...(e.theirs ?? [])].map((l) => l.sound)), 'pistol.spin', 'pistol.catch'])]; // the last two: looking the pistol over
const credits = fs.readFileSync(path.join(from, 'CREDITS.md'), 'utf8'), rows = credits.split('\n').filter((l) => l.startsWith('|')).map((l) => l.split('|').slice(1, -1).map((c) => c.trim()));
const licence = Object.fromEntries(rows.filter((r) => r.length === 4).map((r) => [r[0], r[3]])), madeOf = Object.fromEntries(rows.filter((r) => r.length === 3).map((r) => [r[0].replaceAll('`', ''), r[2]]));
for (const name of used) {
  const sources = [...new Set((madeOf[name] ?? '').split(', ').map((s) => s.split(':')[0]))]; if (!RECORDINGS[name]) throw new Error(`${name}: no recording`);
  for (const s of sources) if (licence[s] !== 'CC0 1.0') throw new Error(`${name}: ${s || 'its source'} is not listed as CC0 in CREDITS.md`);
}
const ids = Object.fromEntries([...(fs.existsSync(listFile) ? fs.readFileSync(listFile, 'utf8') : '').matchAll(/file = "([^"]+)", id = "([^"]+)"/g)].map((m) => [m[1], m[2]])); // what was filled in after uploading
fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(path.join(out, 'wav'), { recursive: true }); fs.copyFileSync(path.join(from, 'CREDITS.md'), path.join(out, 'CREDITS.md'));
const { chromium } = createRequire(path.join(game, 'package.json'))('playwright-core'), browser = await chromium.launch({ channel: 'chrome', args: ['--mute-audio'] }), files = {}; let count = 0, seconds = 0;
try {
  const page = await browser.newPage();
  for (const name of used) for (let i = 1; i <= RECORDINGS[name]; i++) {
    const file = `${name}.${i}`, data = fs.readFileSync(path.join(from, `${file}.ogg`)); fs.writeFileSync(path.join(out, `${file}.ogg`), data);
    const sound = Buffer.from(await page.evaluate(async (text) => { // Chrome opens it: 16 bit, one channel, 48,000 a second
      const b = await new OfflineAudioContext(1, 1, 48000).decodeAudioData(Uint8Array.from(atob(text), (c) => c.charCodeAt(0)).buffer), d = b.getChannelData(0), to = new Int16Array(d.length); d.forEach((v, k) => { to[k] = Math.round(Math.max(-1, Math.min(1, v)) * 32767); });
      const bytes = new Uint8Array(to.buffer); let s = ''; for (let k = 0; k < bytes.length; k += 8192) s += String.fromCharCode(...bytes.subarray(k, k + 8192)); return btoa(s);
    }, data.toString('base64')), 'base64');
    const head = Buffer.alloc(44); head.write('RIFF', 0); head.writeUInt32LE(36 + sound.length, 4); head.write('WAVEfmt ', 8); head.writeUInt32LE(16, 16); head.writeUInt16LE(1, 20); head.writeUInt16LE(1, 22); head.writeUInt32LE(48000, 24); head.writeUInt32LE(96000, 28); head.writeUInt16LE(2, 32); head.writeUInt16LE(16, 34); head.write('data', 36); head.writeUInt32LE(sound.length, 40);
    fs.writeFileSync(path.join(out, `wav/${file}.wav`), Buffer.concat([head, sound])); count++; seconds += sound.length / 96000;
    (files[name] ??= []).push({ file, id: ids[file] ?? '', seconds: short(sound.length / 96000) });
  }
} finally { await browser.close(); }

fs.writeFileSync(listFile, `-- Made by tools/exportSounds.mjs from the web game, don't edit by hand, except each \`id\`: fill those in after uploading.
-- files: our name for each recording, with its versions. Play any of them, never the same twice in a row.
--   "pistol.shot.1" is assets/sounds/pistol.shot.1.ogg and assets/sounds/wav/pistol.shot.1.wav.
-- events: what is heard when something happens. own: when you do it. theirs: when the other fighter does; missing means the same.
--   volume  1 is as recorded, then everything times \`master\`. pitch: playback speed. vary: pitch goes this much up or down by chance.
--   volume or pitch as a table follows the event's own number (\`by\`): min(most, base + each * min(limit, number)) * times.
--   over    only when that number is higher than this
--   delay   seconds later. echo: how much of it goes into the echo. choke: a new one cuts the last one off within 0.09 s.
--   fades   quieter with distance: times 1 / (1 + perMetre * metres). keep: this part never fades.
-- inspect: for looking the pistol over, moments from 0 to 1 of the move. There are no crowd recordings.
return ${luau({ master: CONFIG.audio.volume, perMetre: 0.06, volumeVary: 0.1, files, events, inspect: (await load('guns/pistol/animations.js')).inspectSounds.map(([at, name]) => ({ at, sound: `pistol.${name}`, volume: 0.6 })) })}
`);
console.log(`${used.length} sounds, ${count} files, ${Math.round(seconds)} seconds, all CC0; ${Object.keys(events).length} events`);
