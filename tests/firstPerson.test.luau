-- The saved moves and the live movement against the web game's own first-person view.
local kit = require("./kit")
local want = require("./traces/firstPerson")
local data = require("../src/shared/firstPerson/pistol")
local read = require("../src/shared/firstPerson/read")
local live = require("../src/shared/firstPerson/live")

local METRES, DEGREES = 0.001, 0.5
local worst = { metres = 0, degrees = 0 }
-- w: x, y, z and the turn
local function near(got: any, w: any, what: string)
	local far = math.sqrt((got.x - w[1]) ^ 2 + (got.y - w[2]) ^ 2 + (got.z - w[3]) ^ 2)
	local s = if got.qx * w[4] + got.qy * w[5] + got.qz * w[6] + got.qw * w[7] < 0 then -1 else 1
	local chord = math.sqrt((got.qx - s * w[4]) ^ 2 + (got.qy - s * w[5]) ^ 2 + (got.qz - s * w[6]) ^ 2 + (got.qw - s * w[7]) ^ 2)
	local turned = math.deg(4 * math.asin(math.min(1, chord / 2)))
	if not (far <= METRES and turned <= DEGREES) then error(`{what}: {far * 1000} mm and {turned} degrees off`, 2) end
	worst.metres, worst.degrees = math.max(worst.metres, far), math.max(worst.degrees, turned)
end
local NAMES = { "held", "gun", "slide", "trigger", "magazine" }
local function compare(out: any, at: any, what: string)
	for i, name in NAMES do near(out[name], at[i], `{what} {name}`) end
	for n, side in { "right", "left" } do
		for i, name in { "hand", "fore", "upper" } do near(out[side][name], at[5 + (n - 1) * 3 + i], `{what} {side} {name}`) end
	end
end
-- The tips, by following the bones.
local function tips(out: any, w: any, what: string)
	for n, side in { "right", "left" } do
		local rest, p = data.about.rest[side], read.place()
		for f, finger in { "index", "middle", "ring", "little", "thumb" } do
			local from = out[side].hand
			for j = 1, 3 do
				local at, turn = rest[finger .. j], out[side].fingers[(f - 1) * 3 + j]
				local spot = read.place()
				read.on(spot, from, at[1], at[2], at[3], turn.qx, turn.qy, turn.qz, turn.qw)
				from, p = spot, spot
			end
			near(p, w[n][f], `{what} {side} {finger}`)
		end
	end
end

kit.test("every move is the web game's, also between the saved moments", function()
	local out = read.new()
	for i, w in want.moments do
		local s = live.new(data)
		s.trigger, s.inspectTime, s.wasDropped = 0, 9, true
		live.step(s, 0, w.me, 0, 0, 0, 0, w.time)
		local what = `moment {i}, {w.name} at {s.at}`
		if w.name == "reload" or w.name == "reloadEmpty" or w.name == "inspect" then assert(s.clip == w.name, `{what}: plays {s.clip}`) end
		read.pose(read.open(data, s.clip), s.at, out, s)
		compare(out, w.at, what)
		tips(out, w.tips, what)
		for n, side in { "right", "left" } do
			local a, b = out[side].shoulder, w.shoulders[n]
			assert(math.sqrt((a.x - b[1]) ^ 2 + (a.y - b[2]) ^ 2 + (a.z - b[3]) ^ 2) < METRES, `{what} {side} shoulder`)
		end
	end
	print(`      at most {string.format("%.2f", worst.metres * 1000)} mm and {string.format("%.2f", worst.degrees)} degrees off`)
end)

kit.test("sixteen seconds of play, frame by frame", function()
	local s, out, old, shells, seen = live.new(data), read.new(), nil :: any, {}, {}
	for n, w in want.frames do
		local m, v, what, heard = w.me, w.view, `frame {n}`, {}
		for _, e in w.events or {} do
			if e.type == "shot" then
				local i = 0
				local function random()
					i += 1
					return e.random[i]
				end
				live.shot(s, random)
				table.insert(shells, live.shell(s, out.gun, random))
			elseif e.type == "land" then live.land(s, e.impact)
			elseif e.type == "jump" then live.jump(s)
			elseif e.type == "modeSwitch" then live.modeSwitch(s)
			else live.beat(s, e.type) end
		end
		local me = { aim = m[1], sprinting = m[2] == 1, sliding = m[3] == 1, grounded = m[4] == 1, holsterBlend = m[5], swap = m[6],
			weapon = { id = "pistol", mode = m[7], ammo = m[8], reloading = m[9], reloadLength = m[10], reloadFromEmpty = m[11] == 1, inspecting = w.look or 0, sinceShot = m[12] } }
		live.step(s, 1 / 60, me, v[1], v[2], v[3], v[4], v[5], function(name) table.insert(heard, name) end)
		seen[s.clip] = true
		read.pose(read.open(data, s.clip), s.at, out, s)
		kit.same(heard, w.sounds or {}, 0, what)
		assert(#heard == #(w.sounds or {}), `{what}: other sounds`)
		if w.at then compare(out, w.at, what) end
		kit.same({ if s.shown then 1 else 0, if s.roundShown then 1 else 0, if s.roundsShown then 1 else 0 }, w.shown, 0, `{what} shown`)
		if w.root and s.clip == "hip" then
			local r = s.root
			kit.same({ r.x, r.y, r.z, r.rx, r.ry, r.rz }, w.root, 2e-6, `{what} root`)
		end
		if s.dropNow then old = live.oldMagazine(s, out.gun) end
		local falls = old and live.fly(old, 1 / 60)
		assert((falls or false) == (w.old ~= nil), `{what}: the old magazine`)
		if type(w.old) == "table" then near(old, w.old, `{what} old magazine`) end
		for i = #shells, 1, -1 do if not live.fly(shells[i], 1 / 60) then table.remove(shells, i) end end
		if w.shells then
			assert(#shells == #w.shells, `{what}: {#shells} cases in the air, wanted {#w.shells}`)
			for _, shell in shells do
				local best, which = math.huge, nil
				for _, b in w.shells do
					local far = (shell.x - b[1]) ^ 2 + (shell.y - b[2]) ^ 2 + (shell.z - b[3]) ^ 2
					if far < best then best, which = far, b end
				end
				near(shell, which, `{what} case`)
			end
		end
	end
	for _, name in { "hip", "reload", "reloadEmpty", "inspect" } do assert(seen[name], `{name} was never played`) end
	kit.same({ live.muzzle(s, out.gun, 80) }, want.muzzle, 0.001, "muzzle")
end)

kit.test("the same tables every time, in any order of time", function()
	local clip, a, b = read.open(data, "inspect"), read.new(), read.new()
	assert(read.pose(clip, 3, a) == a and read.open(data, "inspect") == clip)
	local hand, finger = a.left.hand, a.left.fingers[5]
	for _, t in { 6.9, 0.1, 4.44, 7, 0, 99, -1, 3 } do read.pose(clip, t, a) end
	assert(a.left.hand == hand and a.left.fingers[5] == finger)
	clip.at = 1
	read.pose(clip, 3, b)
	kit.same(a, b, 0, "pose")
	-- Drawing and putting away end where the hold begins
	read.pose(read.open(data, "hip"), 0, b)
	kit.same(read.pose(read.open(data, "draw"), 99, a), b, 1e-5, "drawn")
	kit.same(read.pose(read.open(data, "putAway"), 0, a), b, 1e-5, "not yet away")
end)

kit.test("quick enough", function()
	local clip, out, t0 = read.open(data, "inspect"), read.new(), os.clock()
	for i = 1, 2000 do read.pose(clip, i / 2000 * 7, out) end
	local each = (os.clock() - t0) / 2000
	print(`      {string.format("%.3f", each * 1000)} ms a frame`)
	assert(each < 0.001, "too slow")
end)

kit.finish()
