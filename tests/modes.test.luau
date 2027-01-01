-- The table in the yard, the hidden pistol, and the fights that start with words instead of guns.
local kit = require("./kit")
local want = require("./traces/modes") :: any
local arena = require("../src/shared/sim/world/arena")
local computer = require("../src/shared/sim/computer")
local hiddenGun = require("../src/shared/sim/world/hiddenGun")
local host = require("../src/shared/net/host")
local items = require("../src/shared/sim/world/items")
local match = require("../src/shared/sim/match")
local rounds = require("../src/shared/sim/rounds")
local state = require("../src/shared/net/state")

kit.test("the table is laid as in the web game", function()
	arena.useMap("club")
	for name, loadout in { pistol = { "pistol" }, none = {} } do
		local list = {}
		for _, i in items.create(loadout) do
			table.insert(list, { kind = i.kind, type = i.type or "", gun = if i.weapon then i.weapon.id else "", x = i.pos.x, y = i.pos.y, z = i.pos.z })
		end
		kit.same(list, want[name], 1e-9, name)
	end
	arena.useMap("street")
	assert(#items.create({}) == 0, "a table in the street")
end)

-- Two computers, from the first word or the first bell until the match is over.
local function fight(scene: string, seed: number, seconds: number, options: any?)
	local o = options or {}
	o.mode, o.scene, o.map = "match", scene, rounds.mapFor("match", nil, scene)
	local h = host.new(seed, if scene == "yard" then { "pistol" } else {}, o)
	h.think.player, h.wakes.player = computer.forLevel("hard")
	h.think.bot, h.wakes.bot = computer.forLevel(o.level or "normal")
	local seen = {}
	return h, seen, function(n: number)
		for _ = 1, n * 120 do
			h:step()
			for _, e in h.match.events do seen[e.type] = (seen[e.type] or 0) + 1 end
		end
	end
end

for _, scene in { "elevator", "street" } do
	kit.test(`{scene}: one pistol falls between them, once a round`, function()
		local fell, taken = 0, 0
		for seed = 1, 4 do
			local h, seen, go = fight(scene, seed, 60, { talk = false })
			assert(h.match.rounds.phase == "intro", h.match.rounds.phase)
			go(45)
			fell += seen.hiddenGun or 0
			taken += seen.pickUpGun or 0
			assert((seen.hiddenGun or 0) <= h.match.rounds.round, "more than one a round")
			local m = h.match
			local at = hiddenGun.fairSpot(m)
			assert(at.x == at.x and at.y < 0.5, "a strange place to fall")
			kit.same(state.pack(state.unpack(state.pack(m))), state.pack(m))
		end
		print(`      fell {fell} times, taken {taken} times`)
		assert(fell >= 2 and taken >= 1, `fell {fell}, taken {taken}`)
	end)
end

kit.test("trash talk comes once, and ends in a fight", function()
	for _, level in { "easy", "normal", "hard" } do
		local h, seen, go = fight("elevator", 5, 90, { level = level })
		assert(h.match.rounds.phase == "talk", "no talk")
		go(75)
		assert(seen.talkOver == 1 and seen.roundFight and seen.roundFight >= 1, `{level}: talked {seen.talkOver}, fights {seen.roundFight}`)
	end
end)

kit.test("the yard: the computer uses the table too", function()
	local taken = 0
	for seed = 1, 3 do
		local _, seen, go = fight("yard", seed, 60)
		go(40)
		taken += (seen.pickUpGun or 0) + (seen.pickUpAmmo or 0)
	end
	print(`      picked up {taken} things`)
	assert(taken > 0, "nobody touched the table")
end)

kit.test("fights on different maps at once don't disturb each other", function()
	local function alone(scene) local h, _, go = fight(scene, 9, 15, { talk = false }) go(15) return state.pack(h.match) end
	local yard, lift = alone("yard"), alone("elevator")
	local a, _, goA = fight("yard", 9, 15, { talk = false })
	local b, _, goB = fight("elevator", 9, 15, { talk = false })
	for _ = 1, 15 * 10 do goA(0.1) goB(0.1) end
	kit.same(state.pack(a.match), yard)
	kit.same(state.pack(b.match), lift)
	arena.useMap("club")
end)

kit.test("how long a step takes", function()
	local h, _, go = fight("yard", 3, 20)
	local t = os.clock()
	go(20)
	print(`      {math.round((os.clock() - t) / 2400 * 1e6)} millionths of a second a step with two computers`)
	t = os.clock()
	for _ = 1, 300 do h:tell() go(1 / 30) end
	assert(h.match.time > 0)
end)

kit.finish()
