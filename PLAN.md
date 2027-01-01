# Let's Wrestle on Roblox: the plan

The web game next door (`../Let's Wrestle`) stays as it is. Its `DESIGN.md` holds the design; this file only says what is different here.

## First version
One small map, the pistol (Rook), punches with a block, and one takedown with its sprawl. Two real players, online, 1v1. If that feels good, the rest follows. PC first.

## What carries over
| Part | How | State |
|---|---|---|
| 5 fighters: shape, paint, bones | `tools/export.mjs` writes files Studio can import | Exported, checked in a plain viewer. Not yet in Roblox |
| 4 guns, moving parts apart | same tool | Exported, checked in a plain viewer. Not yet in Roblox |
| Wrestling moves | same tool, saved as bone movements | Takedown, sprawl and shoulder throw exported. The rest use the same way |
| Numbers (speeds, damage, timing) | copied from `src/config/` and each gun's `settings.js` | To do |
| Rules (`src/sim/`) | rewritten in Luau, one file at a time, checked against the web game | To do |
| Sounds (all CC0) | uploaded to Roblox | To do |
| Maps, menus, effects, first-person hands | rebuilt in Roblox | To do |

## What will differ
- **Light.** The web game lights every painted pixel by itself with its own shaders. Roblox doesn't allow own shaders, so its light is smoother.
- **Far away**, sharp pixels blend a little.
- **Online delay.** Each player sees the other a moment late. Punches, parries and sprawls need wider timing than against a computer opponent.
- **Strong swearing** is only allowed in 18+ games there, so the talk lines need clean versions.

## Build order
1. **Look test:** one fighter and the pistol in Studio, with sharp pixels (`SurfaceAppearance.ResampleMode = Pixelated`). Compare with the web game. Stop and rethink if it looks wrong.
2. **Movement:** run, sprint, jump, slide with the web game's numbers.
3. **Takedown between two players**, with the sprawl. The hardest part, so it comes early. Try Roblox's server authority (the server decides, each player's own screen guesses ahead); if it isn't good enough, the server plays the move and both screens follow.
4. **Pistol:** shoot, reload, aim, shield and health.
5. **Punches and block.**
6. **Round and match:** first to 3, a simple menu, sounds.
7. Play it with a friend, then decide what comes next.

## Only the user can do
Sign in to Roblox Studio, the age check, and pressing Publish.
