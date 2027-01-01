-- The talk before a street or elevator fight. First against the web game, then our own lines, then over the network.
local kit = require("./kit")
local want = require("./traces/talk") :: any
local Config = require("../src/shared/Config")
local talkLines = require("../src/shared/talkLines")
local state = require("../src/shared/net/state")
local arena = require("../src/shared/sim/world/arena")
local match = require("../src/shared/sim/match")
local measure = require("../src/shared/sim/fighter/measure")
local random = require("../src/shared/sim/rng")
local talk = require("../src/shared/sim/talk")
local letters = require("../src/client/hudParts/letters")
local test, same = kit.test, kit.same

local STEP, SLACK = match.STEP, 2e-6
local OWN = table.clone(talkLines.lines)

local function at(from: any, path: string): any
	local v = from
	for _, k in string.split(path, ".") do v = if type(v) == "table" then v[k] else nil end
	return v
end
local watch = {}
for i, path in want.watch do watch[i] = path end

local function fresh(scene: string, level: string, seed: number, talked: any?)
	arena.useMap(scene)
	local m = match.create(seed, {}, { mode = "match", level = level, scene = scene })
	m.rng, m.talked = random(seed), talked
	table.clear(m.events)
	return m
end

-- One recorded match, step by step.
local function replay(run, w, seed: number, talked)
	local m = fresh(run.scene, run.level, seed, talked)
	local yaw, turned, nextEvent = m.player.yaw, 0, 1
	local picks = {}
	for _, p in w.picks do picks[p[1]] = p[2] end
	for step = 1, w.steps do
		assert(m.rounds.phase == "talk", `step {step}: over too early`)
		yaw += run.turn
		local cmd = measure.emptyCommand() :: any
		for k, v in run.keys do cmd[k] = v end
		cmd.yaw, cmd.pick, cmd.jump = yaw, picks[step] or -1, step == run.jump
		match.step(m, { player = cmd })
		for _, e in m.events do
			if e.type == "turned" then
				yaw += e.by
				turned += e.by
			elseif e.type ~= "footstep" then
				local e2, got = w.events[nextEvent], table.clone(e)
				assert(e2, `step {step}: {e.type}, which the web game did not have`)
				got.at = step
				same(got, e2, SLACK, `step {step}, {e2.type}`)
				nextEvent += 1
			end
		end
		table.clear(m.events)
		if step % want.every == 0 then
			for i, v in string.split(w.rows[step // want.every], ",") do
				local got = at(m, watch[i])
				if got == nil then got = "" end
				local n = tonumber(v)
				if n and type(got) == "number" then
					assert(math.abs(got - n) < SLACK, `step {step}, {watch[i]}: {got}, wanted {v}`)
				else
					assert(tostring(got) == v, `step {step}, {watch[i]}: {got}, wanted {v}`)
				end
			end
		end
	end
	assert(m.rounds.phase ~= "talk", "it should be over")
	assert(w.events[nextEvent] == nil, "events are missing at the end")
	same(turned, w.turned, 1e-5, "how far the view was turned")
	same(m.talk.swing, w.swing, 0, "who swings")
	local last = table.clone(w.last)
	same({ player = m.player, bot = m.bot }, last, SLACK, "the end")
	return m
end

-- As many letters as the web game's lines, so that each stays up as long.
for id, n in want.letters do talkLines.lines[id] = string.rep("x", n) end
for name, run in want.runs do
	test(name, function()
		local talked = nil
		for i, w in run.matches do talked = replay(run, w, run.seed + i - 1, talked).talked end
	end)
end
for id, text in OWN do talkLines.lines[id] = text end

test("every line of the web game is here, and no other", function()
	for id in want.letters do assert(talkLines.lines[id], `{id} is missing`) end
	for id in talkLines.lines do assert(want.letters[id], `{id} is new`) end
end)

test("lines are short, clean, and can be written in pixels", function()
	local BAD = { "fuck", "shit", "prick", "dick", "arse", "bitch", "cunt", "bastard", "damn", "crap", "bloody", "piss", "freak", "%f[%a]ass", "%f[%a]hell%f[%A]", "%*", "#", "kill", "%f[%a]die%f[%A]" }
	for id, text in talkLines.lines do
		assert(#text <= 46, `{id} is long: {text}`)
		assert(letters.width(text), `{id} has a letter that was never drawn: {text}`)
		for _, word in BAD do assert(not string.find(string.lower(text), word), `{id}: {text}`) end
		local time = talk.lineTime(id)
		assert(time >= 1.4 and #text / time < 18.5, `{id} goes too fast`)
	end
end)

-- Plays our own lines to the end. choose(choices): which to press, 0 to 2, or -1.
local function play(scene: string, level: string, seed: number, choose: (any) -> number, each: ((any, number) -> any)?)
	local m = fresh(scene, level, seed)
	local yaw, said, n = m.player.yaw, {}, 0
	while m.rounds.phase == "talk" do
		n += 1
		assert(n < 90 / STEP, "the talk never ends")
		local cmd = measure.emptyCommand() :: any
		cmd.yaw = yaw
		cmd.pick = if m.talk and m.talk.choices and m.talk.left < 5 then choose(m.talk.choices) else -1
		match.step(m, { player = cmd })
		for _, e in m.events do
			if e.type == "turned" then yaw += e.by end
			if e.type == "talkLine" then table.insert(said, e.line) end
		end
		table.clear(m.events)
		if each then m = each(m, n) end
	end
	return m, said, n * STEP
end
local function always(kind: string)
	return function(choices): number
		for i, c in choices do if c.kind == kind then return i - 1 end end
		return -1
	end
end

test("with our own lines: 3 or 4 answers, and the right one swings", function()
	for _, scene in { "street", "elevator" } do
		for _, level in { "easy", "normal", "hard" } do
			for _, kind in { "hot", "dry", "calm", "nothing" } do
				local m, said, seconds = play(scene, level, 4, always(kind))
				local mine = 0
				for _, id in said do if string.sub(id, 1, 4) == "you." then mine += 1 end end
				assert(kind == "nothing" or mine == 3 or mine == 4, `{mine} lines of yours`)
				assert(seconds > 12 and seconds < 55, `{seconds} s`)
				same(m.talk.swing, if kind == "calm" then "player" else "bot", 0, `{scene}, {level}, {kind}`)
			end
		end
	end
end)

local function plainOnly(v: any, path: string)
	local kind = type(v)
	if kind == "number" then
		assert(v == v and math.abs(v) < 1e9, `{path} is {v}`)
	elseif kind == "table" then
		for k, x in v do plainOnly(x, `{path}.{k}`) end
	else
		assert(kind == "string" or kind == "boolean", `{path} is a {kind}`)
	end
end

test("sent over the network and played ahead it stays the same", function()
	for _, scene in { "street", "elevator" } do
		local function run(travel: boolean)
			return play(scene, "easy", 9, always("dry"), function(m, n)
				if n == 1 then -- from here on with the random numbers that can be sent
					m.seed = 77
					state.attach(m)
				end
				if n % 40 ~= 0 then return m end
				plainOnly(m.talk, "talk")
				plainOnly(m.talked, "talked")
				if not travel then return m end
				return if n % 80 == 0 then state.unpack(state.pack(m)) else state.clone(m)
			end)
		end
		local a, said, time = run(false)
		local b, saidToo, timeToo = run(true)
		same(said, saidToo, 0)
		same({ time, a.player.pos.x, a.bot.pos.z, a.bot.yaw }, { timeToo, b.player.pos.x, b.bot.pos.z, b.bot.yaw }, 1e-12)
	end
end)

test("the map's own places are not moved, and the head is woken only near the end", function()
	arena.useMap("street")
	local before = table.clone(arena.current.spawns.bot)
	local stages = {}
	play("street", "hard", 1, always("calm"), function(m)
		m.wake = function(f)
			same(f.id == "player" or f.id == "bot", true)
			stages[if m.talk.handsUp then "handsUp" else m.talk.stage] = true
		end
		return m
	end)
	same(arena.current.spawns.bot, before, 0)
	assert(stages.part and stages.swing and not stages.say and not stages.choose and not stages.arrive, "woken at the wrong time")
end)

test("Space skips it, and then comes the normal count", function()
	local m = fresh("elevator", "normal", 1)
	local jump = measure.emptyCommand() :: any
	for i = 1, 60 do
		jump.jump = i == 60
		match.step(m, { player = jump })
	end
	same({ m.rounds.phase, m.talk.swing == nil }, { "intro", true })
	same(Config.match.scenes.yard.talk, false, 0)
end)

kit.finish()
