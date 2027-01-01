local kit = require("./kit")
local want = require("./traces/base")
local arena = require("../src/shared/sim/world/arena")
local collision = require("../src/shared/sim/world/collision")
local hitboxes = require("../src/shared/sim/fighter/hitboxes")
local gunSpec = require("../src/shared/sim/combat/gunSpec")

arena.useMap("club")
local boxes = arena.current.boxes

kit.test("random numbers are the web game's", function()
	local random = require("../src/shared/sim/rng")(7)
	for i, v in want.random do kit.same(random(), v, 0, `number {i}`) end
end)

kit.test("bodies are pushed and stand as in the web game", function()
	for i, w in want.push do
		local pos, vel = table.clone(w.before.pos), table.clone(w.before.vel)
		local ground = collision.findGround(pos, 0.28, boxes, 0.32)
		kit.same({ height = ground.height, on = if ground.box then ground.box.kind else "floor", surface = arena.surfaceAt(pos.x, pos.z) }, { height = w.height, on = w.on, surface = w.surface }, 1e-9, `push {i}`)
		collision.resolveCircle(pos, vel, 0.35, boxes, 0.32)
		kit.same({ pos = pos, vel = vel }, { pos = w.pos, vel = w.vel }, 1e-9, `push {i}`)
	end
end)

kit.test("rays hit the same spots", function()
	for i, w in want.rays do kit.same(collision.rayWorld(w.o, w.d, boxes, 60) or false, w.hit, 1e-9, `ray {i}`) end
	local hits = 0
	for i, w in want.bodies do
		kit.same(hitboxes.rayFighter(w.o, w.d, w.f, 60) or false, w.hit, 1e-9, `body {i}`)
		if w.hit then hits += 1 end
	end
	assert(hits > 20, "too few rays hit a body to say anything")
end)

kit.test("guns have the same numbers", function()
	for id, w in want.guns do kit.same(gunSpec(id), w, 0, id) end
	kit.same(gunSpec("pistol", 1), want.auto, 0, "auto")
end)

kit.test("damage goes through the shield first, and a fighter gets back up whole", function()
	local damage, hands = require("../src/shared/sim/combat/damage"), require("../src/shared/sim/combat/hands")
	local events, f = {}, { id = "a", shield = 10, health = 100, down = false, spawn = { x = 1, z = 2 }, fists = hands.createFists() }
	local function emit(e) table.insert(events, e.type) end
	damage.applyDamage(f, 30, {}, emit)
	damage.applyDamage(f, 200, {}, emit)
	kit.same(events, { "shieldBreak", "healthHit", "healthHit", "down" })
	f.fists.strike = "jab"
	damage.revive(f)
	kit.same(f, { health = 100, shield = 100, down = false, pos = { x = 1, y = 0, z = 2 } })
	assert(f.fists.strike == nil, "the fists were not reset")
end)

kit.finish()
