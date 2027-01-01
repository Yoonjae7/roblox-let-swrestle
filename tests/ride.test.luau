local kit = require("./kit")
local trace = require("./traces/ride")
local look = require("../src/shared/mapLooks/elevator")
local ride = require("../src/client/look/ride")

kit.test("the lift rides like in the web game", function()
	local seed = trace.seed
	local r = ride.new(function()
		seed = seed * 16807 % 2147483647
		return seed / 2147483647
	end)
	local steps = { 1 / 60, 1 / 48, 1 / 75 }
	local heard = {}
	for i = 1, trace.steps do
		ride.update(r, steps[i % 3 + 1])
		for _, h in r.heard do table.insert(heard, `{i} {h}`) end
		table.clear(r.heard)
		if i % 60 ~= 0 then continue end
		local want = string.split(trace.rows[i // 60], ",")
		for k, v in { r.at, r.speed, r.power, r.bad, r.dip, r.shake } do kit.same(v, tonumber(want[k]), 2e-5, `step {i}, number {k}`) end
		kit.same(ride.name(r), want[7], 0, `step {i}, name`)
	end
	kit.same(#heard, #trace.heard, 0, "sounds")
	kit.same(heard, trace.heard, 0, "sounds")
end)

kit.test("no time, no ride", function()
	local r = ride.new()
	ride.update(r, 0)
	kit.same(r.at, 4)
end)

kit.test("the number over the doors has the same dots", function()
	local C = look.counter
	local function code(c) return 0xff000000 + math.round(c.b * 255) * 65536 + math.round(c.g * 255) * 256 + math.round(c.r * 255) end
	local sign = { ["."] = C.back[1], [","] = C.back[2], ["#"] = C.ink, a = C.arrows[1], b = C.arrows[2] }
	for _, n in trace.numbers do
		local pixels = ride.number(C, n.text, n.up, n.step)
		for y, row in n.dots do
			for x = 1, #row do
				assert(buffer.readu32(pixels, ((y - 1) * C.across + x - 1) * 4) == code(sign[row:sub(x, x)]), `{n.text}: dot {x}, {y}`)
			end
		end
	end
end)

kit.finish()
