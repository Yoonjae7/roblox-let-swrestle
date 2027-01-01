-- Guns on a body against the web game: on the thigh, at the hip, across the back, in both hands and on the way.
local kit = require("./kit")
local want = require("./traces/carry")
local read = require("../src/shared/moves/read")
local hold = require("../src/shared/carry/hold")

local AT = {}
for i, name in read.BONES do AT[name] = i end
local BODY = { "hips", "spine", "chest", "neck", "head", "thighR" }
local PARTS = { "clavicle", "upperArm", "foreArm", "elbow", "foreTwist", "hand", "fingers", "fingerTips", "thumb" }
local worst = { metres = 0, degrees = 0 }

local function apart(x: number, y: number, z: number, w: number, l: { number }, o: number): number
	local s = if x * l[o + 1] + y * l[o + 2] + z * l[o + 3] + w * l[o + 4] < 0 then -1 else 1
	local chord = math.sqrt((x - s * l[o + 1]) ^ 2 + (y - s * l[o + 2]) ^ 2 + (z - s * l[o + 3]) ^ 2 + (w - s * l[o + 4]) ^ 2)
	return math.deg(4 * math.asin(math.min(1, chord / 2)))
end

for _, play in want.plays do
	kit.test(`a body with the {table.concat(play.guns, ", the ")}`, function()
		local h, turns, compared, late = hold.new(), read.pose(), { 0, 0 }, 0
		for n, t in play.frames do
			local v, q = t.f, t.p
			for i, name in BODY do for j = 1, 4 do turns[AT[name] * 4 - 4 + j] = t.body[i * 4 - 4 + j] end end
			local guns = {}
			for _, id in play.guns do table.insert(guns, { id = id }) end
			local f = { pitch = v[1], aim = v[2], swap = v[3], swapTo = v[4], holstered = v[5] == 1, sliding = v[6] == 1, down = false, vel = { x = v[7], y = 0, z = v[8] }, guns = guns,
				weapon = { id = t.weapon, reloading = v[9], reloadLength = v[10], reloadFromEmpty = v[11] == 1, sinceShot = v[12] } }
			local p = { turns = turns, hips = { x = t.hips[1], y = t.hips[2], z = t.hips[3] }, root = { yaw = q[1] }, sprint = q[2], move = q[3], air = q[4], stride = { shown = q[5] }, pair = "", gunAt = if f.holstered then "thigh" else "hand" }
			hold.update(h, 1 / 60, f, p)
			for id, w in t.guns do
				local g = h.guns[id]
				if id == "pistol" and not h.mine then continue end -- from the saved moves, see moves.test
				local what = `frame {n}, {id}, out {w[8]}`
				assert(math.abs(g.out - w[8]) < 0.002, `{what}: {g.out} out`)
				local far = math.sqrt((g.x - w[1]) ^ 2 + (g.y - w[2]) ^ 2 + (g.z - w[3]) ^ 2)
				local turned = apart(g.qx, g.qy, g.qz, g.qw, w, 3)
				local moving = v[9] > 0 -- a reload is saved 30 times a second, so quick corners are a little rounder
				assert(far < (if moving then 0.004 else 0.001) and turned < (if moving then 2 else 1), `{what}: {far * 1000} mm and {turned} degrees off`)
				worst.metres, worst.degrees = math.max(worst.metres, far), math.max(worst.degrees, turned)
				if (g.magazineOut < 0.2) ~= (w[9] < 0.2) then late += 1 end -- hidden or not
			end
			for i, tag in { "R", "L" } do
				if not t.arms[i] or not h.mine then continue end
				compared[i] += 1
				for k, part in PARTS do
					local o = AT[part .. tag] * 4 - 3
					local turned = apart(h.turns[o], h.turns[o + 1], h.turns[o + 2], h.turns[o + 3], t.arms[i], k * 4 - 4)
					assert(turned < (if f.weapon.reloading > 0 then 5 else 1), `frame {n}, {h.held.id}: {part}{tag} is {turned} degrees off`)
					worst.degrees = math.max(worst.degrees, turned)
				end
			end
		end
		assert(late <= 4, `the magazine is out at another time in {late} frames`)
		assert(compared[1] > 200 and compared[2] > 150, "too little to compare")
		print(`      at most {string.format("%.1f", worst.metres * 1000)} mm and {string.format("%.2f", worst.degrees)} degrees off`)
	end)
end

kit.test("marks of the scope", function()
	local gunSpec, Config, marks = require("../src/shared/sim/combat/gunSpec"), require("../src/shared/Config"), require("../src/shared/firstPerson/marks")
	kit.same(marks.list(gunSpec("sniper"), Config.camera.fov, Config.bullets), { 0.016464423594, 0.033470652516, 0.051048137844 }, 1e-9) -- the web game's
end)

kit.test("quick enough", function()
	local h, t = hold.new(), want.plays[1].frames[30]
	local f = { pitch = 0.1, aim = 0, swap = 0, swapTo = -1, holstered = false, sliding = false, down = false, vel = { x = 0, y = 0, z = 1 }, guns = { { id = "smg" }, { id = "rifle" } }, weapon = { id = "smg", reloading = 1, reloadLength = 1.7, reloadFromEmpty = false, sinceShot = 9 } }
	local p = { turns = read.pose(), hips = { x = 0, y = 0.95, z = 0 }, root = { yaw = 0 }, sprint = 0, move = 1, air = 0, stride = { shown = t.p[5] }, pair = "", gunAt = "hand" }
	local from = os.clock()
	for _ = 1, 2000 do hold.update(h, 1 / 60, f, p) end
	local ms = (os.clock() - from) / 2
	print(`      {string.format("%.3f", ms)} ms a body`)
	assert(ms < 0.5, "too slow")
end)

kit.finish()
