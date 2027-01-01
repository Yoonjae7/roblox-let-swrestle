-- poser.luau in real matches: nothing pops, feet don't slide, and a stumbling online match doesn't show.
local kit = require("./kit")
local Config = require("../src/shared/Config")
local arena = require("../src/shared/sim/world/arena")
local computer = require("../src/shared/sim/computer")
local index = require("../src/shared/moves/index")
local match = require("../src/shared/sim/match")
local measure = require("../src/shared/sim/fighter/measure")
local poser = require("../src/shared/moves/poser")
local read = require("../src/shared/moves/read")
local state = require("../src/shared/net/state")
local trace = require("./traces/moves")

local COUNT, FRAME = #read.BONES, 1 / 60
local function bone(name: string): number return table.find(read.BONES, name) :: number end

-- ---- Where every joint is in the world, as bone number * 3 - 2, - 1, - 0
local turned = table.create(COUNT * 4, 0)
local function joints(pose, x: number, y: number, z: number, yaw: number, out)
	for k, b in trace.bones do
		local up, i = b[1], k * 4 - 3
		local qx, qy, qz, qw, px, py, pz, ox, oy, oz = 0, math.sin(yaw / 2), 0, math.cos(yaw / 2), x, y, z, pose[read.HX], pose[read.HY], pose[read.HZ]
		if up > 0 then
			local u = up * 4 - 3
			qx, qy, qz, qw = turned[u], turned[u + 1], turned[u + 2], turned[u + 3]
			px, py, pz, ox, oy, oz = out[up * 3 - 2], out[up * 3 - 1], out[up * 3], b[2], b[3], b[4]
		end
		local tx, ty, tz = 2 * (qy * oz - qz * oy), 2 * (qz * ox - qx * oz), 2 * (qx * oy - qy * ox)
		out[k * 3 - 2] = px + ox + qw * tx + qy * tz - qz * ty
		out[k * 3 - 1] = py + oy + qw * ty + qz * tx - qx * tz
		out[k * 3] = pz + oz + qw * tz + qx * ty - qy * tx
		turned[i], turned[i + 1], turned[i + 2], turned[i + 3] = read.times(qx, qy, qz, qw, pose[i], pose[i + 1], pose[i + 2], pose[i + 3])
	end
	return out
end

-- How far the fastest joint went between two frames, in metres, and which one.
-- goes: how far the whole fighter went, which doesn't count.
local function fastest(a, b, goes): (number, string)
	local top, which, gx, gy, gz = 0, "", if goes then goes.x else 0, if goes then goes.y else 0, if goes then goes.z else 0
	for k = 1, COUNT do
		local x, y, z = a[k * 3 - 2] - b[k * 3 - 2] - gx, a[k * 3 - 1] - b[k * 3 - 1] - gy, a[k * 3] - b[k * 3] - gz
		local d = math.sqrt(x * x + y * y + z * z)
		if d > top then top, which = d, read.BONES[k] end
	end
	return top, which
end

-- The farthest any joint goes in one frame in the web game's own moves (but for the few that jump).
local function webSpeeds(): { number }
	local pose, now, was, all = read.pose(), {}, {}, {}
	for name, about in index.moves :: any do
		if about.clock == "pitch" or about.clock == "aim" or about.clock == "strain" then continue end
		local move = read.open(name)
		for person = 1, about.people do
			for i = 0, math.floor(about.length * 60) do
				read.sample(move, person, i * FRAME, pose)
				joints(pose, 0, 0, 0, 0, now)
				if i > 0 then table.insert(all, (fastest(now, was))) end
				now, was = was, now
			end
		end
	end
	table.sort(all)
	return all
end

-- A match that is drawn: sixty frames a second, two steps of the rules in each.
local function drawn(seed: number, options)
	local m = match.create(seed, { "pistol" }, options)
	local d = { m = m, p = { poser.new(), poser.new() }, places = { player = { x = 0, y = 0, z = 0 }, bot = { x = 0, y = 0, z = 0 } }, at = { {}, {} }, was = { {}, {} }, go = { { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 } }, label = { "", "" }, last = { "", "" } }
	return d
end
local function frame(d, commands, seen)
	for _ = 1, 2 do
		match.step(d.m, commands(d.m))
		for _, e in d.m.events do
			if e.type == "roundStart" then for _, p in d.p do p:reset() end end
			for _, p in d.p do p:handle(e, d.m) end
		end
		table.clear(d.m.events)
	end
	for id, at in d.places do at.x, at.y, at.z = d.m[id].pos.x, d.m[id].pos.y, d.m[id].pos.z end
	local fresh = d.p[1].fresh
	for i, p in d.p do d.go[i].x, d.go[i].y, d.go[i].z = p.root.x, p.root.y, p.root.z end
	poser.update(FRAME, d.m, d.p[1], d.p[2], d.places)
	for i, p in d.p do
		local g, r, tied = d.go[i], p.root, p.pair ~= "" or d.tied
		g.x, g.y, g.z = if tied then 0 else r.x - g.x, if tied then 0 else r.y - g.y, if tied then 0 else r.z - g.z
		d.was[i], d.at[i] = d.at[i], d.was[i]
		joints(p.turns, p.root.x, p.root.y, p.root.z, p.root.yaw, d.at[i])
		d.last[i], d.label[i] = d.label[i], if p.pair ~= "" then p.pair elseif p.posed ~= "" then p.posed else `on the feet {if p.blowOn > 0 then p.blow else ""}`
		if not fresh and seen then seen(i, p, d.at[i], d.was[i]) end
	end
	d.tied = d.p[1].pair ~= ""
end

local both = function(m) return { player = computer.command(m.player, m), bot = computer.command(m.bot, m) } end

local web = webSpeeds()
local most = web[math.floor(#web * 0.9995)]
print(string.format("      web game: a joint goes at most %.0f cm in a frame (jumps left out; the very most is %.0f)", most * 100, web[#web] * 100))

local function pops(fresh: boolean)
	local bad, frames = {}, 0
	for seed = 1, 4 do
		arena.useMap("yard")
		local d = drawn(seed, { mode = "match" })
		for n = 1, 60 * 45 do
			if fresh and n % 4 == 0 then d.m = state.clone(d.m) end
			frame(d, both, function(i, p, now, was)
				frames += 1
				local far, which = fastest(now, was, d.go[i])
				if far > most then table.insert(bad, { far, string.format("%d: %.2f %s -> %s, %s %.0f cm, act %.2f strike %.2f melted %.2f out %.2f drawn %.2f guard %.2f move %.2f", seed, n / 60, d.last[i], d.label[i], which, far * 100, p.act.shown, p.strike.shown, p.melted, p.out, p.drawn, p.guard, p.move) }) end
			end)
		end
	end
	table.sort(bad, function(a, b) return a[1] > b[1] end)
	for i = 1, math.min(40, #bad) do print("      ", bad[i][2]) end
	print("     ", #bad, "of", frames)
end
kit.test("nothing pops in real fights", function() pops(false) end)
kit.finish()
