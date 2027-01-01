// Takes the maps out of the web game:   node tools/exportMap.mjs [club] [elevator] [street]
// Writes assets/map/ and src/shared/mapLook.luau for the yard (club), and assets/maps/<name>/ and
// src/shared/mapLooks/<name>.luau for the others. Run it again when a map changes, then tools/pack.mjs maps.
//
// The web game lights every painted pixel with its own shader. Roblox has no shaders, so here the
// same sums are done once for every pixel and saved in the picture: shadows, lamp pools, dither
// bands and all. Flat marks (posters, paint on the ground) are painted into what they lie on.
//   <picture>.png         the finished look, light included
//   plain/<picture>.png   the same places with only the paint, and -glow.png: what shines by itself
// The sums are in mapKit.mjs, what stands where in maps/<name>.mjs. WEB_GAME: another folder of the web game.
const MAPS = ['club', 'elevator', 'street'], names = process.argv.slice(2).length ? process.argv.slice(2) : MAPS;
for (const name of names) { if (!MAPS.includes(name)) throw new Error(`No map ${name}, only ${MAPS.join(', ')}`); console.log(`\n${name}`); await import(`./maps/${name}.mjs`); }
