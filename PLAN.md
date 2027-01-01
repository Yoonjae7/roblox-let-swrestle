# Let's Wrestle on Roblox: the plan

The web game next door (`../Let's Wrestle`) stays as it is. Its `DESIGN.md` holds the design; this file only says what is different here.

## First version
The yard, the pistol (Rook), all punches, kicks and blocks, and the wrestling. Two real players online, 1v1, best of five; a side nobody plays is taken by the computer. PC first.

## How it is built
| Part | Where | How |
|---|---|---|
| Rules | `src/shared/sim/` | The web game's rules in Luau, file by file. `tests/` compares them with recordings of the real web game |
| Online | `src/shared/net/`, `src/server/` | The server plays the real match 120 times a second. Each player's own game plays ahead with the same rules, and every 1/30 s starts again from the server's word (`predict.luau`) |
| Models and pictures | `assets/` to `src/shared/models/` with `tools/pack.mjs` | Packed as text in scripts and built when the game starts (`look/build.luau`), so nothing has to be uploaded |
| Body moves | `src/shared/moves/` with `tools/exportMoves.mjs` | Recorded from the web game, put on the bones each frame (`look/fighters.luau`) |
| Your own hands | `src/shared/firstPerson/` with `tools/exportFirstPerson.mjs` | The same way |
| The yard | `assets/map/`, `src/shared/mapLook.luau` | The web game's light is painted into the pictures, which shine by themselves |
| Sounds | `assets/sounds/`, `src/shared/soundList.luau` | Have to be uploaded to Roblox first (the .wav files). Then put each id in the list; until then the game is silent |

Why not Roblox's own server authority: it wants the whole state of the match in attributes, and a wrestling match is far too big for that.

`node tools/place.mjs` puts everything into `LetsWrestle.rbxlx`, the file to open in Studio. The files here are the real ones: changes made in Studio are lost the next time it is built.

## What will differ
- **Light.** The web game lights every painted pixel by itself with its own shaders. Roblox doesn't allow own shaders, so its light is smoother.
- **Far away**, sharp pixels blend a little.
- **Online delay.** Each player sees the other a moment late. Punches, parries and sprawls need wider timing than against a computer opponent.
- **Strong swearing** is only allowed in 18+ games there, so the talk lines need clean versions.

## Next (stopped here on 2027-01-01, in the middle of "add it all")
Everything is written and joined in `src/client/main.client.luau` and `src/server/main.server.luau`, but the new version has **never run in Roblox**. `LetsWrestle.rbxlx` is still the old one (yard and pistol).

1. The guns helper was stopped before its last check of the pictures, and nobody has read its files yet (`look/firstPerson`, `items`, `scope`, `worldGun`, `fighters`, `effects`, `shared/carry`). Read them, look at all four guns (`tools/firstPersonLook.mjs`), then run all tests.
2. `node tools/place.mjs`, open it in a second Studio, and test everything: menu, all three places, all guns, talk, winner screen, 60 fps. Check the fence, crowd and tree edges (`map.MASKS`), the light in the lift and the street, and the hand colour (a little too orange).
3. Sounds: the user shares `assets/sounds/sheets` in Studio (Assistant settings, MCP Permissions, Local file access). Upload the three files while the published place is open, then `node tools/soundIds.mjs guns=<id> body=<id> world=<id>`. `sound.report()` must say loaded and right.
4. Picture memory: the yard needs 19.4 MB (`tools/memory.mjs`), and Roblox doesn't say the limit. Try `build.SOLID = true`, or upload the pictures as images.
5. The user publishes the new file over the private game "Let's Wrestle" (place 111323375921837, universe 10798526236), turns on "Allow Mesh / Image APIs", tests it there, and only then releases it to everyone.
6. Later: phones, and wider timing for parries and sprawls if they feel unfair with delay.

## Only the user can do
Sign in to Roblox Studio, the age check, turning on "Allow Mesh / Image APIs" (Experience Settings, Security; without it a published game shows no models), and pressing Publish.
