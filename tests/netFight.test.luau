-- Two players who really fight, with a server and slow internet between them: punches, tackles,
-- clinches, throws, thrown guns. In the end both must know exactly what the server knows.
local kit = require("./kit")
local arena = require("../src/shared/sim/world/arena")
local state = require("../src/shared/net/state")
local host = require("../src/shared/net/host")
local predict = require("../src/shared/net/predict")
local measure = require("../src/shared/sim/fighter/measure")
local random = require("../src/shared/sim/rng")

arena.useMap("club")
local SIDES = { "player", "bot" }

-- As the network does it: everyone gets a copy of their own.
local function sent(t: any): any
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in t do out[k] = sent(v) end
	return out
end

local function fight(seconds: number, delay: number, jitter: number, seed: number, seen)
	local r = random(seed)
	local h = host.new(seed, { "pistol" }, { mode = "match", bare = true })
	local sides, toServer = {}, {}
	for _, side in SIDES do
		h:join(side)
		h.lag[side] = (delay * 2 + jitter) / 120
	end
	for _, side in SIDES do
		sides[side] = { predict = predict.new(side, sent(state.pack(h.match))), list = {}, last = 0 }
		toServer[side] = { last = 0, list = {} }
	end
	h:tell()
	local jumps, count, worst = 0, 0, 0
	local function push(line, item, step)
		line.last = math.max(line.last, step + delay + math.floor(r() * (jitter + 1)))
		table.insert(line.list, { at = line.last, item = item })
	end
	local quiet = seconds * 120
	for step = 1, quiet + 240 do
		for side, s in sides do
			while s.list[1] and s.list[1].at <= step do
				local was = s.predict.now[side].pos
				local x, z = was.x, was.z
				s.predict:receive(table.remove(s.list, 1).item)
				local is = s.predict.now[side].pos
				local off = math.sqrt((x - is.x) ^ 2 + (z - is.z) ^ 2)
				worst, count = math.max(worst, off), count + 1
				if off > 0.25 then jumps += 1 end
			end
			local w = measure.emptyCommand() :: any
			if step <= quiet then
				local m = s.predict.now
				local f, o = m[side], m[if side == "player" then "bot" else "player"]
				local dx, dz = o.pos.x - f.pos.x, o.pos.z - f.pos.z
				local far = math.sqrt(dx * dx + dz * dz)
				w.yaw, w.pitch = math.atan2(-dx, -dz), if f.near then -0.6 else -0.1
				w.forward, w.sprint = if far > 1.1 then 1 else 0, far > 5
				if not f.holstered then
					w.fire = far < 12 and r() < 0.02
					if far < 3 and r() < 0.02 then w.tackle = true elseif r() < 0.003 then w.toggleHolster = true end -- a tackle throws the gun
				elseif f.grapple then -- all kinds of answers to whatever is happening
					w.forward, w.pick = math.floor(r() * 3) - 1, if r() < 0.03 then math.floor(r() * 4) else -1
					w.fire, w.jump, w.aim, w.pickUp = r() < 0.06, r() < 0.04, r() < 0.05, r() < 0.04
					w.defend, w.crouch, w.reload, w.tackle = r() < 0.04, r() < 0.04, r() < 0.02, r() < 0.02
				else
					w.fire, w.block, w.kick = r() < 0.012, r() < 0.1, r() < 0.002
					w.tackle, w.defend, w.jump = far < 3.5 and r() < 0.006, r() < 0.03, r() < 0.002
					w.aim = far < 2 and step % 240 < 50 and side == SIDES[1 + math.floor(step / 240) % 2]
				end
				-- Without a gun: fetch the one on the floor.
				local lying = m.items[1]
				if #f.guns == 0 and lying and not lying.flying and not f.grapple and step % 1200 < 500 then
					local ix, iz = lying.pos.x - f.pos.x, lying.pos.z - f.pos.z
					local away = math.sqrt(ix * ix + iz * iz)
					w.yaw, w.pitch = math.atan2(-ix, -iz), math.atan2(lying.pos.y + 0.06 - f.pos.y - measure.eyeHeight(f), away)
					w.forward, w.fire, w.aim, w.tackle, w.pickUp = if away > 1 then 1 else 0, false, false, false, away < 2 and r() < 0.1
				end
				w.right = math.floor(r() * 3) - 1
			end
			local cmd, _, id = s.predict:step(w)
			push(toServer[side], { id = id, cmd = cmd }, step)
		end
		for side, line in toServer do
			while line.list[1] and line.list[1].at <= step do
				local got = table.remove(line.list, 1).item
				h.queues[side]:add(got.id, got.cmd)
			end
		end
		h:step()
		if step % 4 == 0 then
			for side, news in h:tell() do
				for _, e in news.events do seen[e.type] = (seen[e.type] or 0) + 1 end
				push(sides[side], sent(news), step)
			end
		end
	end
	return h, sides, { jumps = jumps, count = count, worst = worst }
end

local seen = {}
for _, net in { { "no delay", 0, 0 }, { "100 ms there and back", 6, 2 }, { "250 ms, uneven", 15, 8 } } do
	kit.test(`three fights with {net[1]}`, function()
		for seed = 1, 3 do
			local h, sides, how = fight(40, net[2], net[3], seed * 11, seen)
			for _, side in SIDES do
				local now = sides[side].predict.now
				assert(now.fighters[1].pos.x == now.fighters[1].pos.x, "a place is not a number")
				-- Both stood still for two seconds. What was sent last is at most the delay old.
				local a, b = now[side], h.match[side]
				assert(math.abs(a.health - b.health) < 1e-6 and math.abs(a.shield - b.shield) < 1e-6, `{side} thinks health {a.health} shield {a.shield}, the server {b.health} {b.shield}`)
				assert(#now.grapples == #h.match.grapples, "one is wrestling, the other isn't")
				assert(#now.items == #h.match.items and #a.guns == #b.guns, "a gun got lost")
				local off = math.sqrt((a.pos.x - b.pos.x) ^ 2 + (a.pos.z - b.pos.z) ^ 2)
				assert(off < 0.05, `{side} stands {off} m off`)
			end
			if seed == 1 then print(`      put right {how.count} times, by over 25 cm {how.jumps} times, worst {math.round(how.worst * 100)} cm`) end
		end
	end)
end

kit.test("with a slow connection there is as much more time to stop a tackle", function()
	local tackle = require("../src/shared/sim/grapple/tackle")
	local function late(lag: number?, press: number): boolean
		local h = host.new(4, { "pistol" }, { mode = "practice" })
		local m = h.match
		m.player.pos, m.bot.pos = { x = 0, y = 0, z = 10 }, { x = 0, y = 0, z = 8.5 }
		m.bot.lag = lag
		local g = tackle.tieUp(m, m.player, m.bot, "takedown")
		for step = 1, 120 do
			local cmd = measure.emptyCommand() :: any
			cmd.defend = step == math.floor(press * 120)
			tackle.answerTackle(m.player, measure.emptyCommand())
			tackle.answerTackle(m.bot, cmd)
			tackle.stepGrapples(m, 1 / 120)
			if g.decided then break end
		end
		return g.sprawled
	end
	assert(late(nil, 0.25) and not late(nil, 0.4), "the usual time changed")
	assert(late(0.15, 0.4) and not late(0.15, 0.55), "no extra time")
	assert(not late(5, 0.7), "too much extra time")
end)

kit.test("the fights had everything in them", function()
	local list = {}
	for k, n in seen do table.insert(list, `{k} {n}`) end
	table.sort(list)
	print("      " .. table.concat(list, ", "))
	for _, name in { "shot", "punch", "throwGun", "tackle", "sprawl", "clinch", "grab", "throw", "slam", "pickUpGun" } do
		assert(seen[name], `never saw: {name}`)
	end
end)

kit.finish()
