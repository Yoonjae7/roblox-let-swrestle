-- Two players, a server, and bad internet between them, all in one program.
local kit = require("./kit")
local arena = require("../src/shared/sim/world/arena")
local state = require("../src/shared/net/state")
local commands = require("../src/shared/net/commands")
local host = require("../src/shared/net/host")
local predict = require("../src/shared/net/predict")
local measure = require("../src/shared/sim/fighter/measure")
local random = require("../src/shared/sim/rng")

arena.useMap("club")

kit.test("a match survives being sent", function()
	local h = host.new(5, { "pistol", "smg" }, { mode = "practice" })
	local m = h.match
	m.grapples[1] = { a = m.player, b = m.bot, clock = 0.4 }
	m.player.grapple, m.bot.grapple = m.grapples[1], m.grapples[1]
	local back = state.unpack(state.pack(m))
	assert(back.player.weapon == back.player.guns[1], "the gun in hand is another gun")
	assert(back.player.grapple == back.grapples[1] and back.grapples[1].b == back.bot, "the grapple came apart")
	assert(back.fighters[2] == back.bot)
	kit.same(state.pack(back), state.pack(m), 0)
	local copy = state.clone(m)
	assert(copy.player ~= m.player and copy.bot.grapple.a == copy.player)
	kit.same(state.pack(copy), state.pack(m), 0)
	local old, new = state.pack(m), nil
	m.grapples[1], m.player.grapple, m.bot.grapple, m.player.health = nil, nil, nil, 12
	new = state.pack(m)
	local d = state.diff(old, new)
	state.patch(old, d)
	kit.same(old, new, 0)
	kit.same(new, old, 0)
	assert(state.diff(old, new) == nil)
end)

kit.test("a command survives being sent, and junk does no harm", function()
	local c = measure.emptyCommand() :: any
	c.forward, c.right, c.yaw, c.pitch, c.jump, c.fire, c.tackle, c.slot, c.special = 1, -1, 2.5, -0.25, true, true, true, 1, "flyknee"
	local back = commands.rounded(c)
	for k, v in c do assert(back[k] == v or (type(v) == "number" and math.abs(back[k] - v) < 1e-6), k) end
	local random8 = random(3)
	for _ = 1, 500 do
		local b = buffer.create(commands.SIZE)
		for i = 0, commands.SIZE - 1 do buffer.writeu8(b, i, math.floor(random8() * 256)) end
		local cmd = commands.read(b, 0)
		assert(cmd.yaw == cmd.yaw and math.abs(cmd.pitch) <= 1.56 and math.abs(cmd.forward) <= 1)
	end
end)

-- As the network does it: everyone gets a copy of their own.
local function sent(t: any): any
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in t do out[k] = sent(v) end
	return out
end

-- delay: steps one way; jitter: up to this many more. Returns what each player saw compared with the truth.
local function play(seconds: number, delay: number, jitter: number, seed: number)
	local r = random(seed)
	local h = host.new(seed, { "pistol" }, { mode = "practice" })
	h:join("player")
	h:join("bot")
	local sides, toServer = {}, {}
	for _, side in { "player", "bot" } do
		sides[side] = { predict = predict.new(side, sent(state.pack(h.match))), inbox = {}, wish = measure.emptyCommand(), at = {}, last = 0 }
		toServer[side] = { last = 0, list = {} }
	end
	h:tell()
	local worst, sum, count, late, far, most = 0, 0, 0, 0, 0, 0
	local function push(line, item, step)
		line.last = math.max(line.last, step + delay + math.floor(r() * (jitter + 1))) -- in order, as Roblox sends them
		table.insert(line.list or line.inbox, { at = line.last, item = item })
	end
	for step = 1, seconds * 120 do
		for side, s in sides do
			while s.inbox[1] and s.inbox[1].at <= step do s.predict:receive(table.remove(s.inbox, 1).item) end
			local w = s.wish :: any
			if r() < 0.02 then w.forward = math.floor(r() * 3) - 1 end
			if r() < 0.02 then w.right = math.floor(r() * 3) - 1 end
			if r() < 0.01 then w.sprint = not w.sprint end
			w.yaw += (r() - 0.5) * 0.05
			w.jump, w.fire, w.reload, w.toggleHolster = r() < 0.005, r() < 0.03, r() < 0.002, r() < 0.002
			w.block, w.crouch = r() < 0.1, r() < 0.05
			local cmd, _, id = s.predict:step(w)
			push(toServer[side], { id = id, cmd = cmd }, step)
			local p = s.predict.now[side].pos
			s.at[id] = { x = p.x, z = p.z }
		end
		for side, line in toServer do
			while line.list[1] and line.list[1].at <= step do
				local got = table.remove(line.list, 1).item
				h.queues[side]:add(got.id, got.cmd)
			end
		end
		h:step()
		for side, s in sides do -- where the player saw themself when giving the command the server just did
			local seen, real = s.at[h.queues[side].ack], h.match[side].pos
			if seen and step > 240 then
				local off = math.sqrt((seen.x - real.x) ^ 2 + (seen.z - real.z) ^ 2)
				worst, sum, count = math.max(worst, off), sum + off, count + 1
				if off > 0.05 then late += 1 end
				local v = h.match[side].vel
				far += math.sqrt(v.x * v.x + v.z * v.z) / 120
			end
			most = math.max(most, s.predict.replayed)
		end
		if step % 6 == 0 then
			for side, news in h:tell() do push(sides[side], sent(news), step) end
		end
	end
	assert(far > seconds, `they walked only {far} m`)
	return { worst = worst, mean = sum / count, off = late / count, most = most }
end

kit.test("without delay the player sees exactly the truth", function()
	local r = play(10, 0, 0, 1)
	assert(r.worst < 0.02, `off by {r.worst} m`)
end)

kit.test("with a normal connection (100 ms there and back) the player's own steps are right", function()
	local r = play(20, 6, 2, 2)
	print(`      mean {math.round(r.mean * 1000)} mm, worst {math.round(r.worst * 1000)} mm, off by 5 cm {math.round(r.off * 100)}% of the time, {r.most} steps played again at most`)
	assert(r.mean < 0.05, `off by {r.mean} m on average`)
end)

kit.test("with a bad one (250 ms, uneven) it stays playable", function()
	local r = play(20, 15, 8, 3)
	print(`      mean {math.round(r.mean * 1000)} mm, worst {math.round(r.worst * 1000)} mm, off by 5 cm {math.round(r.off * 100)}% of the time, {r.most} steps played again at most`)
	assert(r.mean < 0.15, `off by {r.mean} m on average`)
end)

kit.finish()
