-- Plays a run written down by tools/play.mjs in the Luau rules, and compares every step.
local kit = require("./kit")
local arena = require("../src/shared/sim/world/arena")
local match = require("../src/shared/sim/match")
local measure = require("../src/shared/sim/fighter/measure")

local SLACK = 1e-6

-- Lists count from 0 in a path, as in the web game.
local function at(from: any, names: { string }): any
	local v = from
	for _, name in names do
		if type(v) ~= "table" then return nil end
		local n = tonumber(name)
		v = if n then v[n + 1] else v[name]
	end
	return v
end

local function matches(got: any, want: string): boolean
	if type(got) == "table" then got = #got end
	local n = tonumber(want)
	if n and type(got) == "number" then return math.abs(got - n) <= SLACK end
	return tostring(got) == want
end

-- options.skip: kinds of events to leave out, as a set. Returns the match at the end.
return function(run: any, options: any?): any
	arena.useMap(run.map)
	local m = match.create(run.seed, run.loadout, { mode = run.mode, bare = true })
	for path, v in run.setup do
		local names = string.split(path, ".")
		local last = table.remove(names) :: string
		at(m, names)[last] = v
	end
	table.clear(m.events)

	local look = { player = { yaw = m.player.yaw, pitch = 0 }, bot = { yaw = m.bot.yaw, pitch = 0 } }
	local watch, want = {}, {}
	for i, path in run.watch do watch[i] = string.split(path, ".") end
	local step, nextEvent = 0, 1
	for _, line in run.script do
		for i = 1, line[1] do
			step += 1
			local commands = {}
			for n, id in { "player", "bot" } do
				local keys, l, cmd = line[n + 1] or {}, look[id], measure.emptyCommand() :: any
				for k, v in keys do cmd[k] = v end
				cmd.turn, cmd.tilt = nil, nil
				if i == 1 then l.yaw, l.pitch = keys.yaw or l.yaw, keys.pitch or l.pitch end
				l.yaw += keys.turn or 0
				l.pitch += keys.tilt or 0
				cmd.yaw, cmd.pitch = l.yaw, l.pitch
				commands[id] = cmd
			end
			match.step(m, commands)

			for _, e in m.events do
				if options and options.skip and options.skip[e.type] then continue end
				local w = run.events[nextEvent]
				if not w or w.at ~= step then error(`step {step}: {e.type} by {e.id}, which the web game did not have`) end
				local wanted = table.clone(w)
				wanted.at = nil
				kit.same(e, wanted, SLACK, `step {step}, {w.type}`)
				nextEvent += 1
			end
			table.clear(m.events)
			local w = run.events[nextEvent]
			if w and w.at <= step then error(`step {step}: no {w.type}`) end

			if step % run.every ~= 0 then continue end
			local row = run.rows[step // run.every]
			if row ~= "" then
				for n, v in string.split(row, ",") do
					if v ~= "" then want[n] = v end
				end
			end
			for n, names in watch do
				local got = at(m, names)
				if not matches(got, want[n]) then error(`step {step}, {run.watch[n]}: {got}, wanted {want[n]}`) end
			end
		end
	end
	assert(step > 0 and #run.rows == step // run.every, "the recording is not complete")
	kit.same({ player = m.player, bot = m.bot }, run.last, SLACK, "the end")
	return m
end
