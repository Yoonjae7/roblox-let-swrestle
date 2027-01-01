-- The saved moves, unpacked in Luau, against the web game's own poses (tools/traces/moves.mjs).
local kit = require("./kit")
local index = require("../src/shared/moves/index")
local read = require("../src/shared/moves/read")
local trace = require("./traces/moves")

local DEGREES, MILLIMETRES = 0.5, 2
local LEVELS, GRID, MIDDLE, COUNT = 5215, 1e-5, 376785, #read.BONES

-- A pose from the recording, written plainly so that it doesn't lean on read.luau.
local function expected(text: string): { number }
	local at, out = 0, {}
	local function take(size: number): number
		local n = 0
		for _ = 1, size do
			at += 1
			local c = string.byte(text, at)
			n = n * 91 + (if c > 92 then c - 36 else c - 35)
		end
		return n
	end
	for _ = 1, COUNT do
		local n, v, sum = take(6), {}, 0
		for i = 3, 1, -1 do
			v[i] = (n % LEVELS / (LEVELS - 1) * 2 - 1) * math.sqrt(0.5)
			sum += v[i] ^ 2
			n //= LEVELS
		end
		table.insert(v, n + 1, math.sqrt(math.max(0, 1 - sum)))
		table.move(v, 1, 4, #out + 1, out)
	end
	for _ = 1, 3 do table.insert(out, (take(3) - MIDDLE) * GRID) end
	return out
end

local function apart(a: { number }, b: { number }): (number, number, string)
	local worst, which = 0, ""
	for k = 1, COUNT do
		local i = k * 4 - 3
		local dot = math.abs(a[i] * b[i] + a[i + 1] * b[i + 1] + a[i + 2] * b[i + 2] + a[i + 3] * b[i + 3])
		local off = math.deg(2 * math.acos(math.min(1, dot)))
		if off > worst then worst, which = off, read.BONES[k] end
	end
	local x, y, z = a[read.HX] - b[read.HX], a[read.HY] - b[read.HY], a[read.HZ] - b[read.HZ]
	return worst, math.sqrt(x * x + y * y + z * z) * 1000, which
end

local pose, other = read.pose(), read.pose()

kit.test("every move is the web game's, at saved moments and in between", function()
	local poses, turn, hips = 0, 0, 0
	for name, rows in trace.poses do
		local move = read.open(name)
		for _, row in rows do
			for person = 1, #row - 1 do
				read.sample(move, person, row[1], pose)
				local a, b, which = apart(pose, expected(row[person + 1]))
				if a > DEGREES or b > MILLIMETRES then error(`{name} {person} at {row[1]}: {which} {a} degrees, hips {b} mm`) end
				turn, hips, poses = math.max(turn, a), math.max(hips, b), poses + 1
			end
		end
	end
	print(string.format("      %d poses, at most %.2f degrees and %.2f mm off", poses, turn, hips))
end)

kit.test("the list and the recording have the same moves, and every `next` exists", function()
	for name, about in index.moves :: any do
		assert(trace.poses[name], `{name} isn't recorded`)
		assert(not about.next or (index.moves :: any)[about.next], `{name}: no {about.next}`)
		assert(#about.load() == about.people, name)
	end
	for name in trace.poses do assert((index.moves :: any)[name], `{name} isn't in the list`) end
end)

kit.test("loops close without a jump", function()
	for name, about in index.moves :: any do
		if not about.loop then continue end
		local move = read.open(name)
		for person = 1, about.people do
			read.sample(move, person, 0, pose)
			read.sample(move, person, about.length - 1e-6, other)
			local a, b, which = apart(pose, other)
			assert(a < DEGREES and b < MILLIMETRES, `{name}: {which} {a} degrees, hips {b} mm`)
		end
	end
end)

kit.test("mirrored moves are the web game's other side", function()
	for _, row in trace.mirrored do
		for person = 1, 2 do
			read.sample(read.open(row[1]), person, row[2], pose, true)
			local a, b, which = apart(pose, expected(row[person + 2]))
			-- On the other side the web game lets the elbow of a punching arm hang a little lower.
			assert(a < (if row[1] == "ground_mount_hit_R" then 12 else DEGREES) and b < MILLIMETRES, `{row[1]} {person}: {which} {a} degrees, hips {b} mm`)
		end
	end
end)

kit.test("mixing: blend, layer, add and melt end where they should", function()
	local run, aim, out, kept = read.pose(), read.pose(), read.pose(), read.pose()
	read.sample(read.open("run_f"), 1, 0.1, run)
	read.sample(read.open("pistol_aim"), 1, 0, aim)
	read.blend(run, aim, 0, out); assert(apart(out, run) < 0.001)
	read.blend(run, aim, 1, out); assert(apart(out, aim) < 0.001)
	read.layer(run, aim, 0, out); assert(apart(out, run) < 0.001)
	read.layer(aim, aim, 1, out); assert(apart(out, aim) < 1, "a move on its own legs stays itself")
	read.copy(run, out); read.add(out, read.open("hit_front"), 0, 1); assert(apart(out, run) < 0.001)
	read.add(out, read.open("hit_front"), 0.07, 1); assert(apart(out, run) > 2)
	-- Kept in the world: seen from another root it is still the same place.
	read.keep(run, 3, 0.5, -2, 1, kept)
	read.copy(aim, out); read.melt(kept, out, 3, 0.5, -2, 1, 0); local a, b = apart(out, run); assert(a < 0.001 and b < 0.001)
	read.copy(aim, out); read.melt(kept, out, 1, 0, 1, 2, 1); assert(apart(out, aim) < 0.001)
	for i = 1, COUNT do read.writhe(out, 1, i * 0.13) end
	for i = 1, COUNT * 4, 4 do assert(math.abs(out[i] ^ 2 + out[i + 1] ^ 2 + out[i + 2] ^ 2 + out[i + 3] ^ 2 - 1) < 1e-6) end
end)

kit.test("fast enough for two fighters in every frame", function()
	local move, took = read.open("seoi"), os.clock()
	for i = 1, 2000 do read.sample(move, 1 + i % 2, i % 250 / 100, pose) end
	took = (os.clock() - took) / 2000 * 1e6
	print(string.format("      one pose takes %.0f microseconds", took))
	assert(took < 400)
end)

kit.finish()
