-- Plays the fights recorded from the web game again with the Luau rules, one call at a time.
-- From the recording comes only what other rules did in between (walking, punches, commands):
-- everything wrestling changes itself carries over, and is compared after every call.
-- How a recording is written down: tools/traces/wrestlingKit.mjs.
local kit = require("./kit")
local Config = require("../src/shared/Config")
local arena = require("../src/shared/sim/world/arena")
local clinch = require("../src/shared/sim/grapple/clinch")
local ground = require("../src/shared/sim/grapple/ground")
local reversal = require("../src/shared/sim/grapple/reversal")
local tackle = require("../src/shared/sim/grapple/tackle")
local throws = require("../src/shared/sim/grapple/throws")
local thrownGun = require("../src/shared/sim/grapple/thrownGun")

local STEP, SLACK = 1 / 120, 1e-6
local FIGHTER = string.split("id pos vel grounded airSpeed crouch momentum sliding yaw pitch bodyYaw recoil aim shield health down downTime broken stamina staminaDelay exhausted sprinting swap swapTo holstered holsterBlend bare fists tackle root from rising surface brace braceHead", " ")
local WEAPON = string.split("id ammo reloading inspecting click", " ")
local ITEM = string.split("kind loose flying pos vel turn spin tumble bounces", " ")
-- What the rest of the game may change while two are tied up: where they look, and putting a gun away.
local WHILE_TIED = { yaw = true, pitch = true, holsterBlend = true }

local function flat(out, path, v)
	if type(v) ~= "table" then
		out[path] = v
		return
	end
	out[path] = "{"
	for k, x in v do flat(out, `{path}.{k}`, x) end
end

-- The live match in the same shape as the recording.
local function picture(match, cmds, own)
	local out = {}
	for i, f in match.fighters do
		local at = `f{i}`
		for _, k in FIGHTER do flat(out, `{at}.{k}`, f[k]) end
		for n, w in f.guns do
			for _, k in WEAPON do flat(out, `{at}.guns.{n}.{k}`, w[k]) end
		end
		if f.weapon then out[`{at}.weapon`] = table.find(f.guns, f.weapon) end
		if f.near then out[`{at}.near`] = true end
		if f.grapple then out[`{at}.grapple`] = table.find(match.grapples, f.grapple) end
		flat(out, `c{i}`, cmds[i])
		flat(out, `o{i}`, own[i])
	end
	for i, g in match.grapples do
		for k, v in g do
			local at = `g{i}.{k}`
			if k == "a" or k == "b" then out[at] = v.id
			elseif k == "wish" then for w in v do out[`{at}.{w}`] = true end
			else flat(out, at, v) end
		end
		for _, k in { "back", "spot", "spot.1", "spot.2" } do out[`g{i}.ground.{k}`] = nil end -- where they are shows these two
	end
	for i, item in match.items do
		for _, k in ITEM do flat(out, `i{i}.{k}`, item[k]) end
		out[`i{i}.weapon`] = item.weapon.id
	end
	return out
end

local function value(text: string): any
	local first = string.sub(text, 1, 1)
	if first == "s" then return string.sub(text, 2) end
	if text == "T" then return true elseif text == "F" then return false elseif text == "~" then return nil end
	return if text == "{" then text else tonumber(text)
end

local function replay(names, fight)
	arena.useMap(fight.map)
	local events, drawn = {}, 0
	local match = { fighters = {}, grapples = {}, items = {} } :: any
	match.emit = function(e) table.insert(events, e) end
	match.rng = function()
		drawn += 1
		return fight.draws[drawn]
	end
	local cmds, own, want, slopes = {} :: any, {} :: any, {} :: any, {} :: any

	-- Sets one field of the live match.
	local function set(field, v)
		local path = string.split(field, ".")
		local kind, i = string.sub(path[1], 1, 1), tonumber(string.sub(path[1], 2)) :: number
		local at
		if kind == "f" then
			if not match.fighters[i] then match.fighters[i] = { guns = {} } end
			at = match.fighters[i]
			assert(not at.grapple or WHILE_TIED[path[2]], `{field} changed from outside while tied up`)
			if path[2] == "weapon" then v = at.guns[v] end
			if path[2] == "guns" and not at.guns[tonumber(path[3])] then at.guns[tonumber(path[3])] = {} end
		elseif kind == "c" then
			if #path == 1 then
				cmds[i] = {}
				return
			end
			at = cmds[i]
		else
			assert(kind == "o", `{field} changed from outside`)
			return
		end
		for n = 2, #path - 1 do
			at = at[tonumber(path[n]) or path[n]]
			if not at then return end -- the whole table is gone already
		end
		at[tonumber(path[#path]) or path[#path]] = if v == "{" then {} else v
	end

	-- Brings `want` up to date. live: the match itself as well.
	local function change(phase, list, unit, live)
		local slope, said = slopes[phase], {}
		if not slope then
			slope = {}
			slopes[phase] = slope
		end
		for _, one in if list and list ~= "" then string.split(list, " ") else {} do
			local sign = string.find(one, "[=:!]") :: number
			local field, text = names[tonumber(string.sub(one, 1, sign - 1)) :: number], string.sub(one, sign + 1)
			if string.sub(one, sign, sign) == "!" then
				slope[field] = nil
				continue
			end
			local was = want[field]
			local v = if string.sub(one, sign, sign) == ":" then was + (slope[field] or 0) + tonumber(text) :: number / unit else value(text)
			if type(v) == "number" and type(was) == "number" then slope[field] = v - was
			elseif v == nil then for _, s in slopes do s[field] = nil end end
			want[field], said[field] = v, true
			if live then set(field, v) end
		end
		for field, by in slope do
			if said[field] or by == 0 then continue end
			want[field] += by
			if live then set(field, want[field]) end
		end
	end

	local nextEvent, calls = 1, 0
	for line in string.gmatch(fight.lines, "[^;]+") do
		calls += 1
		local parts = string.split(line, "|")
		local who = parts[1]
		local kind = string.upper(who)
		local i = if kind == who then 1 else 2
		change(`{who}<`, parts[2], 1e10, true)
		local f = match.fighters[i]
		table.clear(events)
		if kind == "T" then
			local cmd = tackle.stepTackle(f, cmds[i], STEP, match)
			own[i] = if cmd == cmds[i] then nil else cmd
		elseif kind == "R" then clinch.stepReach(f, cmds[i], STEP, match)
		elseif kind == "A" then tackle.answerTackle(f, cmds[i])
		elseif kind == "G" then
			local tied = match.grapples[1]
			for _, o in match.fighters do o.prevPos = {} end
			tackle.stepGrapples(match, STEP)
			if tied and tied.over then
				for _, o in match.fighters do assert(o.prevPos.x == o.pos.x and o.prevPos.z == o.pos.z, "a fighter let go of jumps") end
			end
		else
			for _, item in match.items do
				if item.flying then thrownGun.stepFlyingGun(item, STEP, match.emit) end
			end
		end
		change(`{who}>`, parts[3], 1e6, false)

		local got, at = picture(match, cmds, own), `{fight.name}, call {calls} ({who})`
		for field, v in want do
			local g = got[field]
			if g ~= v and not (type(v) == "number" and type(g) == "number" and math.abs(g - v) <= SLACK) then error(`{at}: {field} is {g}, wanted {v}`) end
		end
		for field, v in got do
			if want[field] == nil then error(`{at}: {field} is {v}, wanted nothing`) end
		end
		local n = 0
		while fight.events[nextEvent] and fight.events[nextEvent][1] == calls do
			n += 1
			kit.same(events[n], fight.events[nextEvent][2], SLACK, `{at}, event {n}`)
			kit.same(fight.events[nextEvent][2], events[n], SLACK, `{at}, event {n} of the web game`)
			nextEvent += 1
		end
		assert(#events == n, `{at}: {#events} events, wanted {n}`)
	end
	assert(nextEvent == #fight.events + 1 and drawn == #fight.draws, `{fight.name}: something was left over`)
	return calls
end

local function all(name, recording)
	local calls = 0
	for _, fight in recording.fights do
		kit.test(`{name}: {fight.name}`, function() calls += replay(recording.names, fight) end)
	end
	print(`      {calls} calls compared`)
end

kit.test("the wheel has every throw", function()
	local n = 0
	for name in Config.throws.list do
		n += 1
		assert(table.find(throws.THROWS, name), name)
	end
	kit.same(#throws.THROWS, n)
end)

kit.test("the last moments to answer are where they look", function()
	local g = { ground = { at = "guard", loose = 0.1, act = { kind = "idle", t = 0 } }, b = { stamina = 18 } } :: any
	assert(reversal.canReverse(g))
	g.b.stamina = 17
	assert(not reversal.canReverse(g))
	g = { ground = { act = { kind = "advance", to = "mount", t = 0.4, window = 0.4 } }, b = { stamina = 10 } } :: any
	assert(ground.canBlock(g))
	g.ground.act.t = 0.41
	assert(not ground.canBlock(g))
end)

all("tackle", require("./traces/wrestling"))

all("ground", require("./traces/wrestlingGround"))
all("rolls", require("./traces/wrestlingRolls"))
all("clinch", require("./traces/wrestlingClinch"))

kit.finish()
