local kit = require("./kit")
local replay = require("./replay")
local want = require("./traces/guns") :: any
local arena = require("../src/shared/sim/world/arena")
local fighter = require("../src/shared/sim/fighter/fighter")
local gunSpec = require("../src/shared/sim/combat/gunSpec")
local projectiles = require("../src/shared/sim/combat/projectiles")
local shooting = require("../src/shared/sim/combat/shooting")
local aiming = require("../src/shared/sim/combat/aiming")

local names = {}
for name in want.runs do table.insert(names, name) end
table.sort(names)
for _, name in names do
	kit.test(`{name}: every step as in the web game`, function() replay(want.runs[name]) end)
end

kit.test("the runs really did all of that", function()
	local seen = {}
	for _, run in want.runs do
		for _, e in run.events do seen[e.type] = (seen[e.type] or 0) + 1 end
	end
	for _, what in { "shot", "aim", "reload", "magOut", "magIn", "slideBack", "slideForward", "dryFire", "boltLift", "boltPull", "shellOut",
		"boltPush", "boltLock", "modeSwitch", "swap", "holster", "draw", "inspect", "impact", "shieldHit", "shieldBreak", "healthHit", "down" } do
		assert(seen[what], `no {what} in any run`)
	end
end)

kit.test("bullets drop, slow down and get weaker over distance", function()
	arena.useMap("empty")
	local hits = 0
	for _, w in want.range do
		local what, events = `{w.gun} at {w.far} m`, {}
		local a = fighter.createFighter("player", { x = 0, y = 40, z = 0, yaw = 0 })
		local b = fighter.createFighter("bot", { x = 0, y = 40, z = -w.far, yaw = 0 })
		local match = { fighters = { a, b }, bullets = {} :: any, emit = function(e) table.insert(events, e) end }
		local bullet = projectiles.spawnBullet(match, a, gunSpec(w.gun), { x = 0, y = 41.2, z = 0 }, shooting.directionFrom(0, w.pitch))
		local nextLook = 1
		for i = 1, w.steps do
			assert(#match.bullets == 1, `{what}: gone after {i - 1} steps`)
			projectiles.stepBullets(match, 1 / 120)
			local look = w.path[nextLook]
			if look and look.step == i then
				kit.same({ step = i, pos = bullet.pos, vel = bullet.vel, distance = bullet.distance }, look, 1e-6, `{what}, step {i}`)
				nextLook += 1
			end
		end
		assert(nextLook == #w.path + 1, `{what}: not every look was compared`)
		assert(#match.bullets == 0, `{what}: still flying`)
		kit.same(#events, #w.events, 0, `{what}, events`)
		kit.same(events, w.events, 1e-6, what)
		kit.same({ b.shield, b.health }, { w.shield, w.health }, 1e-6, what)
		if w.shield < 100 then hits += 1 end
	end
	assert(hits >= 15, `only {hits} bullets hit`)
	for _, w in want.numbers.damage do kit.same(projectiles.damageAt(gunSpec(w.gun), w.far), w.damage, 1e-9, `{w.gun} at {w.far} m`) end
	for _, w in want.numbers.scope do kit.same(aiming.scopeBlend(w.aim), w.blend, 1e-9, `scope {w.aim}`) end
end)

kit.finish()
