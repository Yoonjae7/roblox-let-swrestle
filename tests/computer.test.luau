-- The computer opponent. First it fights the web game's own recorded fights again: with the same
-- random numbers it has to press the same keys in the same step. Then it fights itself.
local kit = require("./kit")
local want = require("./traces/computer") :: any
local Config = require("../src/shared/Config")
local arena = require("../src/shared/sim/world/arena")
local clinch = require("../src/shared/sim/grapple/clinch")
local closeCombat = require("../src/shared/sim/closeCombat") :: any
local computer = require("../src/shared/sim/computer")
local match = require("../src/shared/sim/match")
local measure = require("../src/shared/sim/fighter/measure")
local opponent = require("../src/shared/sim/opponent/opponent")
local paths = require("../src/shared/sim/opponent/paths")
local tackle = require("../src/shared/sim/grapple/tackle")
local thrownGun = require("../src/shared/sim/grapple/thrownGun")
local weaponState = require("../src/shared/sim/combat/weaponState")

local SLACK = 1e-5
local SIDES = { "player", "bot" }

-- ---- Wrestling and thrown guns, switched on for these tests whether or not the game has them yet
local function inReach(items, f)
	local c, best, closest = math.cos(f.pitch), nil, 1
	local dir = { x = -math.sin(f.yaw) * c, y = math.sin(f.pitch), z = -math.cos(f.yaw) * c }
	for _, item in items do
		if item.flying or (item.wait or 0) > 0 then continue end
		local x, y, z = item.pos.x - f.pos.x, item.pos.y + 0.06 - f.pos.y - measure.eyeHeight(f), item.pos.z - f.pos.z
		local far = math.sqrt(x * x + y * y + z * z)
		if far > Config.items.reach then continue end
		local off = math.acos(math.min(1, (x * dir.x + y * dir.y + z * dir.z) / far)) / math.rad(if item.loose then Config.thrownGun.reachAngle else Config.items.aimAngle)
		if off < closest then closest, best = off, item end
	end
	return best
end

-- The web game's pickUp, in short.
local function pickUp(m, f, cmd)
	f.near = if f.down or f.tackle or f.grapple or f.rising > 0 then nil else inReach(m.items, f)
	local item = f.near
	if not cmd.pickUp or not item then return end
	if item.kind == "ammo" then
		local amount = math.min(Config.carry.maxSpare[item.type] - f.spare[item.type], Config.items.ammoBox[item.type])
		if amount <= 0 then
			m.emit({ type = "ammoFull", id = f.id, ammo = item.type })
			return
		end
		f.spare[item.type] += amount
		item.wait, f.near = math.huge, nil
		m.emit({ type = "pickUpAmmo", id = f.id, ammo = item.type, amount = amount })
		return
	end
	local taken = item.weapon
	if f.weapon then f.weapon.reloading, f.weapon.inspecting = 0, 0 end
	if #f.guns < Config.carry.slots then
		table.insert(f.guns, taken)
		item.weapon = nil
		if f.weapon and not f.holstered then f.swapTo = #f.guns - 1 else f.weapon = taken end
	else
		item.weapon = f.weapon
		f.guns[table.find(f.guns, f.weapon)] = taken
		f.weapon, f.swapTo = taken, -1
		if not f.holstered then f.swap = 1 end
	end
	f.aim = 0
	taken.cooldown, taken.click, taken.sinceShot, taken.triggerHeld, taken.bolting, taken.reloadNext = 0, 0, 99, true, 0, false
	if f.holstered then
		f.holstered = false
		m.emit({ type = "draw", id = f.id })
	end
	m.emit({ type = "pickUpGun", id = f.id, weapon = taken.id })
	if not item.weapon then
		f.near = nil
		table.remove(m.items, table.find(m.items, item))
	end
end

local usual = table.clone(closeCombat)
local function wrestling(on: boolean)
	for k, v in usual do closeCombat[k] = v end
	if not on then return end
	closeCombat.stepTackle, closeCombat.answerTackle, closeCombat.stepGrapples, closeCombat.stepReach = tackle.stepTackle, tackle.answerTackle, tackle.stepGrapples, clinch.stepReach
	closeCombat.stepItems = function(m, wishes, dt)
		for _, item in m.items do if item.flying then thrownGun.stepFlyingGun(item, dt, m.emit) end end
		for _, f in m.fighters do pickUp(m, f, wishes[f.id]) end
	end
end

-- ---- The web game's fights again
local function pressed(cmd): string
	local out = {}
	for k, v in cmd do
		if k == "yaw" or k == "pitch" or not v or v == 0 or v == "" or v == -1 and (k == "slot" or k == "pick") then continue end
		table.insert(out, if v == true then k else `{k}={v}`)
	end
	table.sort(out)
	return table.concat(out, " ")
end

local function replay(run)
	wrestling(true)
	arena.useMap(run.map)
	local m = match.create(run.seed, run.loadout, { mode = "match", bare = true })
	m.rounds.phase = "fight"
	for path, v in run.setup do
		local names = string.split(path, ".")
		local last, at = table.remove(names) :: string, m :: any
		for _, name in names do at = at[name] end
		at[last] = v
	end
	for _, one in run.lying do
		local id, pos = one[1], { x = one[2], y = 0, z = one[3] }
		table.insert(m.items, if Config.ammo[id] then { kind = "ammo", type = id, pos = pos, wait = 0 }
			else { kind = "gun", loose = true, flying = false, pos = pos, weapon = weaponState(id) })
	end
	table.clear(m.events)
	local minds, lines, nextLine, keys = {}, {}, {}, { player = "", bot = "" }
	for _, id in SIDES do lines[id], nextLine[id] = string.split(run.keys[id], "\n"), 1 end
	local tell, seen, step, row = m.emit, {}, 0, 0
	m.emit = function(e)
		tell(e)
		seen[e.type] = (seen[e.type] or 0) + 1
		for _, id in SIDES do
			if minds[id] then opponent.hear(minds[id], m[id], m, e) end
		end
	end
	-- The web game asks each one just before they move, so the second one already sees what the first one did.
	local commands = setmetatable({}, { __index = function(_, id)
		local f, cmd = m[id], measure.emptyCommand() :: any
		if run.levels[id] then
			if not minds[id] then minds[id] = opponent.createMind(f, m, run.levels[id], m.rng) end
			cmd = opponent.command(minds[id], f, m)
		else
			cmd.yaw = f.yaw
		end
		local line = lines[id][nextLine[id]]
		local at, rest = string.match(line or "", "^(%d+) ?(.*)$")
		if tonumber(at) == step then
			keys[id] = rest :: string
			nextLine[id] += 1
		end
		local got = pressed(cmd)
		if got ~= keys[id] then error(`step {step}, {id} presses "{got}", wanted "{keys[id]}"`) end
		if step % run.every == 0 then
			row += 1
			local now = { cmd.yaw, cmd.pitch, f.pos.x, f.pos.z, f.shield + f.health, f.stamina }
			for n, v in string.split(run.rows[row], " ") do
				if math.abs(now[n] - tonumber(v) :: number) > SLACK then error(`step {step}, {id}, number {n}: {now[n]}, wanted {v}`) end
			end
		end
		return cmd
	end })
	for i = 1, run.steps do
		step = i
		match.step(m, commands)
		table.clear(m.events)
	end
	for _, id in SIDES do assert(nextLine[id] == #lines[id] + 1 or run.keys[id] == "", `{id} pressed less than in the web game`) end
	kit.same(seen, run.events, 0, "events")
end

local names, steps = {}, 0
for name, run in want.runs do
	table.insert(names, name)
	steps += run.steps
end
table.sort(names)
for _, name in names do
	kit.test(`{name}: every key as in the web game`, function() replay(want.runs[name]) end)
end
print(`      {steps} steps compared`)

-- ---- Keeping its memory to itself
local function newMatch(seed: number, loadout, options)
	local m = match.create(seed, loadout, options)
	m.seed = seed
	return m
end

local function keysOf(t): string
	local out = {}
	for k in t do table.insert(out, tostring(k)) end
	table.sort(out)
	return table.concat(out, " ")
end

kit.test("nothing it thinks is in the match, and the match keeps its random numbers", function()
	wrestling(false)
	arena.useMap("club")
	local m = newMatch(1, { "pistol" }, { mode = "practice" })
	local before = { keysOf(m), keysOf(m.player), keysOf(m.bot) }
	local draw = m.rng
	for _ = 1, 600 do
		m.rng = function() error("the computer took one of the match's random numbers") end
		local wishes = { player = computer.command(m.player, m), bot = computer.command(m.bot, m) }
		m.rng = draw
		for id, cmd in wishes do
			for k in measure.emptyCommand() do assert(cmd[k] ~= nil, `{id}: no {k} in the command`) end
		end
		match.step(m, wishes)
		table.clear(m.events)
	end
	for i, t in { m, m.player, m.bot } do
		for _, k in string.split(keysOf(t), " ") do
			assert(table.find(string.split(before[i], " "), k) or k == "blockHeld" or k == "brace", `{k} is new`)
		end
	end
end)

kit.test("it starts fresh every round, for each side, and again in a new match", function()
	wrestling(false)
	local create, made = opponent.createMind, {}
	opponent.createMind = function(f, m, level, rng)
		table.insert(made, `{f.id} {level}`)
		return create(f, m, level, rng)
	end
	local m = newMatch(3, { "pistol" })
	local hard = computer.forLevel("hard")
	local function run(seconds)
		for _ = 1, seconds * 120 do
			match.step(m, { player = hard(m.player, m), bot = computer.command(m.bot, m) })
			table.clear(m.events)
		end
	end
	run(3)
	kit.same(#made, 0, 0, "minds before the bell")
	run(3)
	kit.same(made, { "player hard", "bot normal" })
	m.player.health, m.player.down = 0, true
	run(8)
	assert(m.rounds.round == 2 and m.rounds.phase == "fight", "the second round has not started")
	kit.same(#made, 4, 0, "minds in the second round")
	match.start(m, 4, { "pistol" })
	run(5)
	kit.same(#made, 6, 0, "minds after a new start")
	opponent.createMind = create
end)

kit.test("it hears a shot once, and also when the match gets a new emit", function()
	local hear, heard = opponent.hear, 0
	opponent.hear = function(mind, me, m, e) if e.type == "shot" then heard += 1 end end
	local m = newMatch(3, {}, { mode = "practice" })
	computer.command(m.bot, m)
	m.emit({ type = "shot", id = "player" })
	local inner = m.emit
	m.emit = function(e) inner(e) end
	computer.command(m.bot, m)
	m.emit({ type = "shot", id = "player" })
	m.emit = function() end
	computer.command(m.bot, m)
	m.emit({ type = "shot", id = "player" })
	opponent.hear = hear
	kit.same(heard, 3)
end)

kit.test("the same seed gives the same fight, and levels are different", function()
	wrestling(false)
	arena.useMap("club")
	local function fight(level, seed)
		local think, m = computer.forLevel(level, seed), newMatch(5, { "pistol" }, { mode = "practice" })
		for _ = 1, 1200 do match.step(m, { player = think(m.player, m), bot = think(m.bot, m) }) end
		return `{m.player.pos.x} {m.player.pos.z} {m.bot.yaw}`
	end
	local normal = fight("normal")
	assert(normal == fight("normal") and normal == fight("whatever"), "not the same")
	assert(normal ~= fight("normal", 99) and normal ~= fight("easy") and normal ~= fight("hard"), "the same")
end)

-- ---- Against itself
local function finite(what, t)
	for k, v in t do
		if type(v) == "number" and (v ~= v or v == math.huge or v == -math.huge) then error(`{what}.{k} is {v}`) end
	end
end

local MAPS, LOADOUTS, LEVELS = { "club", "alley", "street", "elevator", "empty" }, { { "pistol" }, {}, { "smg", "pistol" }, { "rifle" }, { "sniper", "pistol" } }, { "normal", "easy", "hard" }
local function tournament(on: boolean)
	wrestling(on)
	local time, calls, worst, rounds, silent = 0, 0, 0, 0, 0
	local did = { player = {}, bot = {} } :: any
	for n = 1, 20 do
		arena.useMap(MAPS[n % #MAPS + 1])
		local m = newMatch(n * 31, LOADOUTS[n % 4 + (if n > 10 then 1 else 0) + 1] or LOADOUTS[1])
		local think = { player = computer.forLevel(LEVELS[n % 3 + 1]), bot = computer.forLevel(LEVELS[n // 3 % 3 + 1]) }
		local went, over = { player = 0, bot = 0 }, 0
		for _ = 1, 60 * 120 do
			local wishes = {}
			for _, f in m.fighters do
				local from = os.clock()
				wishes[f.id] = think[f.id](f, m)
				local took = os.clock() - from
				if m.rounds.phase == "fight" then
					time, calls, worst = time + took, calls + 1, math.max(worst, took)
				end
				finite("command", wishes[f.id])
			end
			table.clear(m.events)
			match.step(m, wishes)
			for _, e in m.events do
				if e.type == "roundOver" then over += 1 end
				local who = did[e.by or e.id]
				if who then who[e.type] = (who[e.type] or 0) + 1 end
			end
			for _, f in m.fighters do
				finite(f.id, f)
				finite(f.id, f.pos)
				finite(f.id, f.vel)
				finite(f.id, f.fists)
				local dx, dz = f.pos.x - f.prevPos.x, f.pos.z - f.prevPos.z
				went[f.id] += math.sqrt(dx * dx + dz * dz)
			end
		end
		assert(went.player > 10 and went.bot > 10, `match {n}: they walked {went.player} and {went.bot} m`)
		rounds += over
		if over == 0 then silent += 1 end
	end
	for id, all in did do
		for _, what in { "shot", "punch", "kick", "slip", "reload", "holster" } do assert(all[what], `{id}: no {what}`) end
		if on then
			for _, what in { "tackle", "slam", "moveUp", "reach" } do assert(all[what], `{id}: no {what}`) end
		end
	end
	print(`      {rounds} rounds ended, {silent} of 20 matches without one; shots {did.player.shot} and {did.bot.shot}, punches {did.player.punch} and {did.bot.punch}`)
	print(string.format("      one call: %.1f us on average, %.2f ms at worst", time / calls * 1e6, worst * 1e3))
	assert(silent <= 4, `{silent} matches without an end of a round`)
end

kit.test("every map can be walked from one corner to the other", function()
	local longest = 0
	for _, name in MAPS do
		arena.current = table.clone(arena.maps[name]) -- a table it has not seen yet
		local from = os.clock()
		local plan = paths.floorPlan()
		longest = math.max(longest, os.clock() - from)
		assert(#plan.cells > 20, `{name}: only {#plan.cells} squares`)
		local a, b = arena.current.spawns.player, arena.current.spawns.bot
		local path = paths.findPath(a, b)
		kit.same(path[#path], { x = b.x, z = b.z }, 1e-9, name)
		for i, p in path do assert(paths.straight(path[i - 1] or a, p), `{name}: corner {i} is behind something`) end
	end
	arena.useMap("club")
	print(string.format("      the first look at a map takes %.1f ms at most", longest * 1e3))
end)

kit.test("20 matches of 60 s against itself, with the game as it is", function() tournament(false) end)
kit.test("20 matches of 60 s against itself, with wrestling and thrown guns", function() tournament(true) end)

kit.finish()
