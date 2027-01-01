# Let's Wrestle on Roblox: working rules

Read `PLAN.md` first, then `DESIGN.md` of the web game in `../Let's Wrestle`. Never change the web game from here.

| Folder | What it holds |
|---|---|
| `src/shared/`, `src/server/`, `src/client/` | Luau. Rules and numbers in `shared` |
| `assets/` | Made by `tools/export.mjs`. Never edit by hand |
| `tools/` | `node tools/export.mjs` takes models and moves from the web game, `node tools/look.mjs` takes pictures of them into `shots/` |

- Scripts live here as files. Studio reads them with its own Script Sync (right-click a folder in Explorer, Script Sync, Sync with Directory). `.server.luau` runs on the server, `.client.luau` for a player, `.luau` is a module. It syncs scripts only, so save the place file too.
- The server decides every hit, takedown and score. Never trust what a player's computer says about damage.
- 1 metre in the web game is 1 / 0.28 studs here. Write numbers in metres and convert in one place.
- Roblox takes at most 20,000 triangles a mesh and 4 bones a point. The export stops if a model is over.
- Test in Studio with two players before calling anything online done.
- Never publish, and never push, unless the user asks.
- Plain code, short comments. No libraries, plugins or models from the Roblox store without asking.

## Rewriting the rules in Luau
- `src/shared/sim/` mirrors the web game's `src/sim/`: one file there is one file here, same names, same functions, same fields on a fighter, same events. Then pieces from different chats fit together.
- Already here, use them: `Config.luau` and `world/maps.luau` (made by `node tools/config.mjs`, never by hand), `world/{arena,collision}`, `fighter/{hitboxes,measure}`, `combat/{gunSpec,damage,hands,weaponState}`, `rng`. `measure` holds `speedOf`, `eyeHeight`, `emptyCommand`; `hands` holds `createFists`, `resetFists`, `inFront`, `closest`, `handsFree`, `tire`. `combat/fists.luau` is a stand-in until the real one is in.
- Lists start at 1. Numbers kept on a fighter that count from 0 in the web game (slot, mode, punch) still count from 0; add 1 only when looking something up. `null` is `nil`, and -1 stays -1.
- `0` is true in Luau: write `x ~= 0` where JavaScript wrote `x`.
- Require with paths, `require("./damage")`, at the top. When two files need each other, require inside the function.
- No Roblox types, services or `task` in `sim/`: plain tables in metres, and `-Z` is forward. `units.luau` converts.
- Time steps are 1/120 s, as in the web game.

## Tests
- `node tools/test.mjs [name]` runs `tests/<name>.test.luau` with the official Luau program. In a worktree it finds the one in the main folder.
- Best test: record the real web game and compare. `tools/traces/<name>.mjs` plays commands in the web game's rules and saves `tests/traces/<name>.luau`; `tests/<name>.test.luau` plays the same in Luau. `base` is the example. Keep a recording under 500 KB.
- `tools/luau/luau-analyze.exe <file>` finds mistakes without running.
- Only one place can be open in Studio, and the main chat uses it. Other chats don't touch Studio.
