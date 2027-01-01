local kit = require("./kit")
local look = require("../src/shared/mapLook")
local sounds = require("../src/shared/soundList")
local maps = require("../src/shared/sim/world/maps")

kit.test("every piece of the yard has a place and a picture", function()
	local seen = {}
	for _, p in look.pieces do
		assert(not seen[p.name], `{p.name} is there twice`)
		seen[p.name] = true
		assert(p.picture ~= "" and p.size.x >= 0 and p.size.y >= 0 and p.size.z >= 0, p.name)
	end
	for _, name in { "ground", "mat", "warehouse", "dock", "van", "container", "flyover", "fence", "crowd", "sky", "fire1", "fire4" } do assert(seen[name], `{name} is missing`) end
end)

kit.test("what is seen stands where the boxes are", function()
	local function piece(name) for _, p in look.pieces do if p.name == name then return p end end error(name) end
	for kind, name in { mat = "mat", table = "table" } do
		for _, b in maps.club.boxes do
			if b.kind ~= kind then continue end
			local p = piece(name)
			for _, k in { "x", "y", "z" } do kit.same(p.middle[k], (b.min[k] + b.max[k]) / 2, 0.01, `{name} middle {k}`); kit.same(p.size[k], b.max[k] - b.min[k], 0.01, `{name} size {k}`) end
		end
	end
end)

kit.test("every sound that is played has files", function()
	local function check(name, where) assert(sounds.files[name] and #sounds.files[name] > 0, `{where}: no files for {name}`) end
	for event, e in sounds.events do
		for _, side in { e.own, e.theirs or {} } do for _, s in side do check(s.sound, event) end end
	end
	for _, s in sounds.inspect do check(s.sound, "inspect") end
end)

kit.finish()
