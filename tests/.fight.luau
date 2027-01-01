local arena = require("../src/shared/sim/world/arena")
local computer = require("../src/shared/sim/computer")
local match = require("../src/shared/sim/match")
local state = require("../src/shared/net/state")
local poser = require("../src/shared/moves/poser")
local read = require("../src/shared/moves/read")
arena.useMap("yard")
local worst, seen, speed, total = {}, {}, {}, 0
local cost, frames = 0, 0
for seed = 1, 6 do
	local m = match.create(seed, { "pistol" }, { mode = "match" })
	local a, b = poser.new(), poser.new()
	local places = { player = { x = 0, y = 0, z = 0 }, bot = { x = 0, y = 0, z = 0 } }
	local last = { read.pose(), read.pose() }
	local names = { "", "" }
	for i = 1, 120 * 60 do
		match.step(m, { player = computer.command(m.player, m), bot = computer.command(m.bot, m) })
		for _, e in m.events do
			if e.type == "roundStart" then a:reset(); b:reset() end
			a:handle(e, m); b:handle(e, m)
		end
		table.clear(m.events)
		if i % 2 == 1 then continue end
		for id, at in places do local p = m[id].pos; at.x, at.y, at.z = p.x, p.y, p.z end
		local fresh = a.fresh
		local t0 = os.clock()
		poser.update(1 / 60, m, a, b, places)
		cost += os.clock() - t0; frames += 1
		for n, p in { a, b } do
			local f = m[p.id]
			local name = if p.pair ~= "" then p.pair elseif p.posed ~= "" then p.posed else `feet {if p.blowOn > 0 then p.blow else ""}`
			seen[name] = (seen[name] or 0) + 1
			if not fresh then
				local top, which = 0, 0
				for k = 1, 34 do
					local j, t, l = k * 4 - 3, p.turns, last[n]
					local d = math.abs(t[j] * l[j] + t[j + 1] * l[j + 1] + t[j + 2] * l[j + 2] + t[j + 3] * l[j + 3])
					assert(d == d, name)
					local off = math.deg(2 * math.acos(math.min(1, d)))
					if off > top then top, which = off, k end
				end
				if top > 25 then table.insert(worst, { top, `{seed} {string.format("%.2f", i / 120)} {p.id} {names[n]} -> {name} {read.BONES[which]} {string.format("%.0f", top)} melt {string.format("%.2f", p.melted)} at {string.format("%.2f", if p.pair ~= "" or p.posed ~= "" then p.act.shown else p.strike.shown)}` }) end
			end
			names[n] = name
			read.copy(p.turns, last[n])
		end
	end
end
table.sort(worst, function(x, y) return x[1] > y[1] end)
print(#worst, "ms per frame for two", cost / frames * 1000)
for i = 1, math.min(45, #worst) do print(worst[i][2]) end
local list = {}
for k, v in seen do table.insert(list, k .. " " .. v) end
table.sort(list)
print(table.concat(list, ", "))
