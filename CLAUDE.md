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
