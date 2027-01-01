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

## Next

**Published on 2027-01-02:** the new version (lobby, all guns, maps, sounds) is live over the old one, and Roblox approved all three
sound sheets. Not yet seen: the live game itself (picture memory) and two real players. Live server size is 50; the place file asks for 12.
On 2027-01-02 the new version ran in Studio: four guns, three maps, menu, talk, no errors, 60 fps in the lobby and
in a street fight. New: the lobby (`src/shared/lobby.luau`, `src/server/lobby.luau`, `src/client/lobbyView.luau`), the
street once more, 4000 studs away from the fights, for walking around as your own Roblox avatar. Fighters wear the
avatar's hair, hats and skin colour (`src/client/look/avatar.luau`).

1. Sounds: done. The three sheets were uploaded on 2027-01-02 and play in Studio; Roblox was still reviewing them.
   The user hasn't judged them by ear yet.
2. `node tools/place.mjs build/new.rbxlx`, and the user publishes it over the live game "Let's Wrestle"
   (place 111323375921837, universe 10798526236).
3. Not tried yet: two real players (asking for a fight, online play), the picture memory of the published game (the
   yard needs 19.4 MB, see `tools/memory.mjs`; if something stays grey try `build.SOLID = true`), the winner screen,
   taking guns from the table.
4. Later: phones, and wider timing for parries and sprawls if they feel unfair with delay.

## Only the user can do
Sign in to Roblox Studio, the age check, turning on "Allow Mesh / Image APIs" (Experience Settings, Security; without it a published game shows no models), and pressing Publish.
