-- Plays back what tools/traces/fists.mjs wrote down in the web game: others' changes go in, our own
-- punches run, and both fighters and the events must be the web game's after every single call.
local kit = require("./kit")
local want = require("./traces/fists")
local Config = require("../src/shared/Config")
local arena = require("../src/shared/sim/world/arena")
local hands = require("../src/shared/sim/combat/hands")
local measure = require("../src/shared/sim/fighter/measure")
local fists = require("../src/shared/sim/combat/fists")

local STEP, SLACK = 1 / 120, 8e-7 -- the recording itself is rounded to 2e-7
local paths = string.split(want.paths, " ")
arena.useMap("club")

-- ---- A fighter as path -> value, and back
local function spread(out, path: string, v)
	if type(v) ~= "table" then
		out[path] = v
	else
		for k, x in v do spread(out, if path == "" then k else `{path}.{k}`, x) end
	end
end

local KNOWN = {} -- the plain fields that are compared
for _, p in paths do if not string.find(p, "%.") then KNOWN[p] = true end end

local function flat(f)
	local out = {}
	for k in KNOWN do out[k] = f[k] end
	if not (f.rising > 0) then out.bodyYaw = nil end
	spread(out, "pos", f.pos)
	out["vel.x"], out["vel.z"] = f.vel.x, f.vel.z
	if f.tackle then out["tackle.missed"] = f.tackle.missed end
	if f.weapon then spread(out, "weapon", f.weapon) end
	local s = table.clone(f.fists)
	if s.punch < 0 then s.weak = nil end -- left over, nobody reads them then
	if not s.floored then s.fell = nil end
	spread(out, "fists", s)
	return out
end

local function put(f, path: string, v)
	local keys = string.split(path, ".")
	local at, above = f, nil
	for i = 1, #keys - 1 do
		if at[keys[i]] == nil then at[keys[i]] = {} end
		at, above = at[keys[i]], at
	end
	at[keys[#keys]] = v
	if above and next(at) == nil then above[keys[#keys - 1]] = nil end -- a slip or dive that is over
end

local function value(word: string): any
	if word == "nil" then return nil end
	if word == "true" or word == "false" then return word == "true" end
	return tonumber(word) or word
end

-- "a 1 b 2" as a list of { "a", 1 }.
local function pairsOf(text: string?): { any }
	local list = {}
	if text and text ~= "" then
		local words = string.split(text, " ")
		for i = 1, #words, 2 do table.insert(list, { words[i], value(words[i + 1]) }) end
	end
	return list
end

-- What the recording says a fighter is like. Timers go on by themselves until it says otherwise.
local function newMirror(f)
	return { now = flat(f), ticks = {}, before = {} }
end
local function tick(m, own: boolean)
	for p, d in m.ticks do
		if (string.sub(p, 1, 6) == "fists.") ~= own then continue end
		m.before[p] = m.now[p]
		m.now[p] += d
	end
end
local function learn(m, text: string?, apply: any?)
	for _, pair in pairsOf(text) do
		local p, v = paths[tonumber(pair[1]) :: number], pair[2]
		local was = m.before[p] or m.now[p]
		m.now[p], m.ticks[p] = v, nil
		if type(was) == "number" and type(v) == "number" and (string.sub(p, 1, 6) == "fists." or p == "staminaDelay") then
			for _, rate in want.rates do
				if math.abs(math.abs(v - was) - rate) < 1.5e-7 then
					m.ticks[p] = math.sign(v - was) * rate
					break
				end
			end
		end
		if apply then put(apply, p, v) end
	end
	table.clear(m.before)
end

-- Both ways: nothing missing, nothing extra.
local function compare(got, expected, what: string)
	kit.same(got, expected, SLACK, what)
	for p, v in got do if expected[p] == nil then error(`{what}.{p}: {v}, wanted nothing`, 2) end end
end

local function newFighter(id)
	local f = { id = id, rising = 0, pos = {}, vel = { y = 0 }, fists = hands.createFists() } :: any
	for p, v in want.start do if string.sub(p, 1, 6) ~= "fists." then put(f, p, v) end end
	return f
end

local calls, compared = 0, 0
local function play(case)
	local emitted, sent = {}, if case.events == "" then {} else string.split(case.events, "\n")
	local done = 0
	local fighters = { newFighter("player"), newFighter("bot") }
	local match = { fighters = fighters, emit = function(e) table.insert(emitted, e) end }
	local mirrors = { newMirror(fighters[1]), newMirror(fighters[2]) }
	local commands = { measure.emptyCommand(), measure.emptyCommand() } :: { any }
	for n, line in string.split(case.calls, "\n") do
		local part = string.split(line, "|")
		local who = tonumber(part[1]) :: number
		local dive, what = who < 0, `{case.name}, call {n}`
		who = math.abs(who)
		local f, o = fighters[who], fighters[3 - who]
		if not dive then tick(mirrors[who], false) end
		for i, x in fighters do
			-- Written by the punches, never read: others count it down between the calls.
			if i == who and not dive then x.staminaDelay = mirrors[i].now.staminaDelay end
			learn(mirrors[i], part[2 + i], x)
		end
		for _, pair in pairsOf(part[2]) do commands[who][pair[1]] = pair[2] end
		if dive then
			kit.same(fists.meetDive(match, o, f), part[8] == "true", 0, `{what}, caught`)
		else
			tick(mirrors[who], true)
			fists.stepFists(f, commands[who], STEP, match)
		end
		for i, x in fighters do
			learn(mirrors[i], part[4 + i])
			compare(flat(x), mirrors[i].now, `{what}, {x.id}`)
		end
		kit.same(#emitted, tonumber(part[7]) or 0, 0, `{what}, events`)
		for _, e in emitted do
			done += 1
			local got, expected = {}, {}
			spread(got, "", e)
			for _, pair in pairsOf(sent[done]) do expected[pair[1]] = pair[2] end
			compare(got, expected, `{what}, event {done}`)
			compared += 1
		end
		table.clear(emitted)
		calls += 1
	end
	kit.same(done, #sent, 0, `{case.name}: events`)
end

kit.test("the strikes and the wheel are in the web game's order", function()
	kit.same(fists.STRIKE_NAMES, want.strikes)
	kit.same(fists.SPECIALS, want.specials)
	local n = 0
	for _ in Config.strikes do n += 1 end
	kit.same(#fists.STRIKE_NAMES, n, 0, "strikes in Config")
end)

for _, case in want.cases do kit.test(case.name, function() play(case) end) end

kit.test("the recording has every strike, every way out and every event in it", function()
	local function has(what) assert(want.seen[what], `nothing recorded: {what}`) end
	for _, name in want.strikes do
		has(`{if Config.strikes[name].kick then "kick" else "punch"} {name}`)
		has(`healthHit {name}`)
	end
	for _, name in { "left", "right", "back", "duck" } do has(`evade {name}`) end
	for _, name in { "blocked", "missed", "slip", "counter", "stunned", "knockdown", "special", "tooTired", "shieldHit", "down", "dive caught", "dive not caught" } do has(name) end
	print(`      {calls} calls and {compared} events compared`)
end)

kit.test("diving and canSpecial", function()
	local a, b = newFighter("player"), newFighter("bot")
	a.pos.z, a.yaw, b.yaw = 2, 0, math.pi
	local match = { fighters = { a, b } }
	assert(fists.diving(match, a) == nil)
	b.tackle = { missed = false }
	assert(fists.diving(match, a) == b and fists.diving(match, b) == nil)
	b.tackle.missed = true
	assert(fists.diving(match, a) == nil)
	a.stamina = Config.strikes.flyknee.stamina
	assert(fists.canSpecial(a, "flyknee"))
	a.stamina -= 1
	assert(not fists.canSpecial(a, "flyknee"))
end)

kit.finish()
