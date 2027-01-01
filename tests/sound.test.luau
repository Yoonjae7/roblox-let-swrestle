local kit = require("./kit")
local pick = require("../src/shared/soundPick")
local LIST = require("../src/shared/soundList") :: any

kit.test("every event that should be heard has an entry in the list", function()
	local heard = {
		{ type = "shot" }, { type = "dryFire" }, { type = "magOut" }, { type = "punch", name = "jab" }, { type = "punch", name = "uppercut" }, { type = "kick" },
		{ type = "shieldHit" }, { type = "healthHit" }, { type = "healthHit", headshot = true }, { type = "healthHit", punch = "jab", part = "body" }, { type = "shieldBreak", punch = true },
		{ type = "footstep", surface = "concrete" }, { type = "footstep", surface = "mud", quiet = true }, { type = "footstep", surface = "canvas" }, { type = "land", surface = "mud" },
		{ type = "slam" }, { type = "gunLand", hard = true }, { type = "gunLand", hard = false }, { type = "impact", material = "metal" }, { type = "impact", material = "wood" }, { type = "impact", material = "brick" },
	}
	for _, t in { "clinch", "headlock", "caught", "roll", "throwLoad", "kneeBlock", "suplex", "throw", "lostPosition", "bellyFlop", "tackle", "sprawl", "blocked", "parry", "slide", "draw", "holster" } do table.insert(heard, { type = t }) end
	for _, e in heard do
		local name = pick.event(e)
		assert(name and LIST.events[name], `{e.type} {e.name or e.surface or e.material or ""}: {name}`)
	end
	assert(pick.event({ type = "healthHit", slam = true }) == nil)
end)

kit.test("every sound an event asks for is there, with sensible numbers", function()
	for name, event in LIST.events do
		for _, side in { "own", "theirs" } do
			for _, layer in event[side] or {} do
				assert(LIST.files[layer.sound], `{name}: {layer.sound}`)
				local v, p = pick.amount(layer.volume, 3), pick.amount(layer.pitch, 3)
				assert(v > 0 and v < 4 and p > 0.3 and p < 3, `{name}: {v} {p}`)
			end
		end
	end
end)

kit.finish()
