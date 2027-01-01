local kit = require("./kit")
local replay = require("./replay")
local want = require("./traces/match") :: any
local arena = require("../src/shared/sim/world/arena")
local match = require("../src/shared/sim/match")
local rounds = require("../src/shared/sim/rounds")
local fighter = require("../src/shared/sim/fighter/fighter")

local ABOUT = {
	whole = "a whole match, first to three", both = "going down together is a draw", trade = "going down just after the other one is a draw too",
	timeHealth = "time up: more health wins", timeShield = "time up: then more shield", timeDraw = "time up: almost the same is a draw",
	practice = "practice: whoever goes down gets up again", farFromSpawn = "practice: far from the spawn, getting up back there",
}

for name, run in want.runs do
	kit.test(ABOUT[name], function() replay(run) end)
end

kit.test("the runs really ended that way", function()
	local function last(name) return want.runs[name].events end
	local function find(name, kind)
		local all = {}
		for _, e in last(name) do if e.type == kind then table.insert(all, e) end end
		return all
	end
	local over = find("whole", "roundOver")
	assert(#over >= 4 and #find("whole", "matchOver") == 1, "the whole match was not finished")
	kit.same(find("both", "roundOver")[1], { winner = "draw", how = "both" })
	kit.same(find("trade", "roundOver")[1], { winner = "draw", how = "both" })
	kit.same(find("timeHealth", "roundOver")[1], { winner = "bot", how = "time" })
	kit.same(find("timeShield", "roundOver")[1], { winner = "player", how = "time" })
	kit.same(find("timeDraw", "roundOver")[1], { winner = "draw", how = "time" })
	assert(#find("practice", "respawn") == 1 and #find("farFromSpawn", "respawn") == 1, "nobody got up")
end)

kit.test("maps are picked as in the web game", function()
	for i, w in want.maps do kit.same(rounds.mapFor(w.mode, w.asked, w.scene), w.map, 0, `map {i}`) end
end)

-- What only two real players need.
kit.test("both can look around before the bell, and nothing else", function()
	arena.useMap("club")
	local m = match.create(1, { "pistol" })
	local me, other = fighter.emptyCommand(), fighter.emptyCommand()
	me.yaw, me.pitch, me.fire, me.forward = 0.3, 0.1, true, 1
	other.yaw, other.pitch, other.jump = 2, -0.2, true
	for _ = 1, 100 do match.step(m, { player = me, bot = other }) end
	kit.same(m.player, { yaw = 0.3, pitch = 0.1, pos = { x = 0, y = 0, z = 12.75 }, weapon = { ammo = 18 } })
	kit.same(m.bot, { yaw = 2, pitch = -0.2, pos = { x = 0, y = 0, z = -12.75 }, grounded = true })
end)

kit.test("a missing command means standing still, and commands are never changed", function()
	local m = match.create(1, { "pistol" }, { mode = "practice" })
	local me = fighter.emptyCommand()
	me.forward, me.block = 1, true
	local before = table.clone(me)
	for _ = 1, 30 do match.step(m, { player = me }) end
	kit.same(me, before)
	kit.same(m.bot, { yaw = m.bot.spawn.yaw, vel = { x = 0, z = 0 } })
	assert(m.player.pos.z < m.player.spawn.z - 0.5, "the player did not walk")
end)

kit.test("starting again keeps the same tables, with everything fresh", function()
	local m = match.create(1, { "pistol" })
	local player, bot, events = m.player, m.bot, m.events
	player.health, player.safe, m.rounds.wins.bot = 3, true, 2
	match.start(m, 2, { "smg", "pistol" })
	assert(m.player == player and m.bot == bot and m.events == events, "a table was replaced")
	assert(player.safe == nil, "still safe")
	kit.same({ health = player.health, guns = #player.guns, gun = bot.weapon.id, wins = m.rounds.wins.bot }, { health = 100, guns = 2, gun = "smg", wins = 0 })
	kit.same(events, { { type = "roundStart", round = 1 } })
end)

kit.finish()
