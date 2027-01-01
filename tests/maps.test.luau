-- The looks of the lift and the street against the rules: what you see stands where you bump into it.
local kit = require("./kit")
local maps = require("../src/shared/sim/world/maps")
local looks = { club = require("../src/shared/mapLook"), elevator = require("../src/shared/mapLooks/elevator"), street = require("../src/shared/mapLooks/street") }

local function piece(look, name) for _, p in look.pieces do if p.name == name then return p end end error(`no piece {name}`) end

kit.test("every map has light for the fighters, pieces and pictures", function()
	for name, look in looks do
		local seen = {}
		for _, p in look.pieces do
			assert(not seen[p.name], `{name}: {p.name} is there twice`)
			seen[p.name] = true
			assert(p.picture ~= "" and type(p.clear) == "boolean", `{name}: {p.name}`)
		end
		assert(look.fighters.strength > 0.2 and look.fighters.strength < 1.2, `{name}: fighters' light {look.fighters.strength}`)
		for _, l in { look.lamp, look.cold } do assert(l.at and l.to and l.colour and l.strength > 0, name) end
		assert(name == "club" or #look.lamps <= 12, `{name}: too many lamps for a weak laptop`)
	end
end)

kit.test("the lift's walls stand where the rules have them", function()
	local look, half = looks.elevator, maps.elevator.halfSize
	kit.same(look.half, half, 1e-6, "half")
	local room = piece(look, "room")
	kit.same(room.size.x, half * 2, 0.01)
	kit.same(room.size.z, half * 2, 0.01)
	for side, n in look.sides do
		local here, away = piece(look, side), piece(look, `{side}Away`)
		kit.same(here.side, side)
		assert(away.away, `{side} has no shaft`)
		local across = math.abs(n.x) > 0 and "x" or "z"
		assert(here.middle[across] * n[across] < -half + 0.15, `{side} stands in the room`) -- n points inwards
		assert(away.middle[across] * n[across] < -half - 1, `{side}'s shaft is not behind it`)
	end
	for _, c in string.split("0123456789GB", "") do kit.same(#look.counter.letters[c], 7, 0, `letter {c}`) end
	for _, d in { "bad", "power", "badLight" } do assert(look.dim[d] > 0.1 and look.dim[d] < 1, d) end
end)

kit.test("the street's things stand where the rules have them", function()
	local look = looks.street
	local function around(name, kinds, slack)
		local p = piece(look, name)
		local low, high = { x = 1e9, y = 1e9, z = 1e9 }, { x = -1e9, y = -1e9, z = -1e9 }
		for _, b in maps.street.boxes do
			if not table.find(kinds, b.kind) then continue end
			for _, k in { "x", "y", "z" } do low[k], high[k] = math.min(low[k], b.min[k]), math.max(high[k], b.max[k]) end
		end
		for _, k in { "x", "y", "z" } do
			kit.same(p.middle[k] - p.size[k] / 2, low[k], slack, `{name} low {k}`)
			kit.same(p.middle[k] + p.size[k] / 2, high[k], slack, `{name} high {k}`)
		end
	end
	around("cars", { "car", "cabin" }, 0.25)
	around("machines", { "phone", "vending" }, 0.15)
	around("skip", { "skip" }, 0.2)
	around("sand", { "sand" }, 0.05)
	local ground = piece(look, "ground")
	kit.same(ground.middle.x - ground.size.x / 2, -5, 0.01, "ground")
	kit.same(ground.middle.x + ground.size.x / 2, 7.5, 0.01, "ground")
	kit.same(ground.size.y, 0.125, 1e-3, "the pavement's step")
end)

kit.finish()
