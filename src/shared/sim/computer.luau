-- The computer opponent, for a side nobody plays. Server only: what it thinks is kept here,
-- never in the match, which is sent to the players. How it thinks is in opponent/.
--   computer.command(f, m)     the keys fighter f presses in this step, for the "normal" one
--   computer.forLevel(level)   the same for "easy", "normal" or "hard"
-- Call it once a step, before match.step, for either side or both.
local Config = require("../Config")
local measure = require("./fighter/measure")
local opponent = require("./opponent/opponent")
local paths = require("./opponent/paths")
local random = require("./rng")
local waiting = require("./rounds").waiting

local SIDES = { "player", "bot" }

-- By match: { minds = { player, bot }, rounds, round, time, count, heard }. Nothing in it may
-- lead back to the match itself, or it would never be forgotten.
local memories = setmetatable({}, { __mode = "k" }) :: any
local ears = setmetatable({}, { __mode = "k" }) :: any -- every m.emit made here

local computer = {}

-- It hears what happens in the match, like a player would: through m.emit, as nothing is left of the
-- events by the time it is asked for a command.
local function listen(m, memory)
	local tell = m.emit
	m.emit = function(e)
		tell(e)
		if e == memory.heard then return end
		memory.heard = e
		for _, side in SIDES do
			local mind = memory.minds[side]
			if mind then opponent.hear(mind, m[side], m, e) end
		end
	end
	ears[m.emit] = true
end

local function remember(m)
	local memory, r = memories[m], m.rounds
	if not memory then
		memory = { minds = {}, count = 0, time = 0 }
		memories[m] = memory
	end
	if not ears[m.emit] then listen(m, memory) end
	if memory.rounds ~= r or memory.round ~= r.round or m.time < memory.time then memory.minds = {} end -- a new round: a fresh start
	memory.rounds, memory.round, memory.time = r, r.round, m.time
	return memory
end

-- seed: for its random numbers. Without one they follow from the match's own seed.
-- Second result: wakes it up while the two still talk, so that it doesn't start with a blink.
function computer.forLevel(level: string, seed: number?)
	local name = if Config.opponents[level] then level else "normal"
	local function mindOf(f, m, memory)
		local mind = memory.minds[f.id]
		if not mind or mind.level ~= name then
			memory.count += 1
			local own = (seed or m.seed or 1) * 7919 + memory.count * 104729 + (if f.id == "bot" then 1 else 2)
			mind = opponent.createMind(f, m, name, random(own % 4294967296))
			memory.minds[f.id] = mind
		end
		return mind
	end
	local function wake(f, m)
		local mind = mindOf(f, m, remember(m))
		opponent.command(mind, f, m)
		mind.aim.yaw, mind.aim.pitch = f.yaw, f.pitch
	end
	return function(f, m)
		local memory = remember(m)
		if waiting(m.rounds) then -- before the bell and after the last hit: look straight ahead
			paths.floorPlan() -- learns its way round a new map now, which takes a moment the first time
			local cmd = measure.emptyCommand()
			cmd.yaw, cmd.pitch = f.yaw, f.pitch * 0.96
			return cmd
		end
		return opponent.command(mindOf(f, m, memory), f, m)
	end, wake
end

computer.command = (computer.forLevel("normal"))

return computer
