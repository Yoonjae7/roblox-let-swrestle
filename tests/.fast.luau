local index = require("../src/shared/moves/index")
local read = require("../src/shared/moves/read")
local a, b = read.pose(), read.pose()
local function spin(x, y, k) local j = k * 4 - 3; return math.deg(2 * math.acos(math.min(1, math.abs(x[j] * y[j] + x[j + 1] * y[j + 1] + x[j + 2] * y[j + 2] + x[j + 3] * y[j + 3])))) end
local out = {}
for name, about in index.moves :: any do
	if about.clock == "pitch" or about.clock == "aim" or about.clock == "strain" then continue end
	local move = read.open(name)
	for person = 1, about.people do
		read.sample(move, person, 0, a)
		for i = 1, math.floor(about.length * 120) do
			read.sample(move, person, i / 120, b)
			for k = 2, 34 do local d = spin(a, b, k) * 120; if d > 1500 then table.insert(out, { d, `{name} {person} {string.format("%.3f", i / 120)} {read.BONES[k]} {math.floor(d)}` }) end end
			a, b = b, a
		end
	end
end
table.sort(out, function(x, y) return x[1] > y[1] end)
local by, order = {}, {}
for _, o in out do local w = string.split(o[2], " "); local key = w[1] .. " " .. w[2]; if not by[key] then by[key] = {}; table.insert(order, key) end; if #by[key] < 9 then table.insert(by[key], w[4] .. "@" .. w[3] .. "=" .. w[5]) end end
for _, k in order do print(k, table.concat(by[k], " ")) end
