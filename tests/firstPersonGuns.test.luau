-- The other three guns against the web game's own first-person view: every move, and play with two guns.
local kit = require("./kit")
local want = require("./traces/firstPersonGuns")
local read = require("../src/shared/firstPerson/read")
local live = require("../src/shared/firstPerson/live")
local DATA: { [string]: any } = { pistol = require("../src/shared/firstPerson/pistol"), smg = require("../src/shared/firstPerson/smg"), rifle = require("../src/shared/firstPerson/rifle"), sniper = require("../src/shared/firstPerson/sniper") }

local METRES, DEGREES = 0.002, 0.5
local worst = { metres = 0, degrees = 0 }
-- w: x, y, z and the turn
local function near(got: any, w: any, what: string, metres: number?, degrees: number?)
	local far = math.sqrt((got.x - w[1]) ^ 2 + (got.y - w[2]) ^ 2 + (got.z - w[3]) ^ 2)
	local s = if got.qx * w[4] + got.qy * w[5] + got.qz * w[6] + got.qw * w[7] < 0 then -1 else 1
	local chord = math.sqrt((got.qx - s * w[4]) ^ 2 + (got.qy - s * w[5]) ^ 2 + (got.qz - s * w[6]) ^ 2 + (got.qw - s * w[7]) ^ 2)
	local turned = math.deg(4 * math.asin(math.min(1, chord / 2)))
	if not (far <= (metres or METRES) and turned <= (degrees or DEGREES)) then error(`{what}: {far * 1000} mm and {turned} degrees off`, 2) end
	if not metres then worst.metres, worst.degrees = math.max(worst.metres, far), math.max(worst.degrees, turned) end
end
local function compare(out: any, at: any, what: string)
	for i, name in { "held", "gun", "slide", "trigger", "magazine" } do near(out[name], at[i], `{what} {name}`) end
	for n, side in { "right", "left" } do
		for i, name in { "hand", "fore", "upper" } do near(out[side][name], at[5 + (n - 1) * 3 + i], `{what} {side} {name}`) end
	end
end
-- How far fingers open on the way to an empty gun's slide depends on how far back it is: saved with a full gun only.
local function tips(data: any, out: any, w: any, what: string, loose: boolean)
	for n, side in { "right", "left" } do
		local rest = data.about.rest[side]
		for f, finger in { "index", "middle", "ring", "little", "thumb" } do
			local from = out[side].hand
			for j = 1, 3 do
				local at, turn = rest[finger .. j], out[side].fingers[(f - 1) * 3 + j]
				local spot = read.place()
				read.on(spot, from, at[1], at[2], at[3], turn.qx, turn.qy, turn.qz, turn.qw)
				from = spot
			end
			near(from, w[n][f], `{what} {side} {finger}`, if loose then 0.02 else nil, if loose then 30 else nil)
		end
	end
end
local function bit(v: boolean): number return if v then 1 else 0 end
local function shown(s: any, id: string): { number }
	local list = { bit(s.roundShown), bit(s.roundsShown) }
	if id == "sniper" then
		table.insert(list, bit(s.emptyShown))
		table.insert(list, bit(s.heldRoundShown))
		table.insert(list, bit(s.heldCaseShown))
	end
	return list
end

kit.test("every move of the smg, the rifle and the sniper", function()
	local out, played = read.new(), {}
	for i, w in want.moments do
		local id = w.me.weapon.id
		local data = DATA[id]
		local s = live.new(data, id)
		s.trigger, s.inspectTime, s.wasDropped = 0, 9, true
		live.step(s, 0, w.me, 0, 0, 0, 0, w.time)
		played[`{id} {s.clip}`] = true
		local what = `moment {i}, {id} {w.name}: {s.clip} at {s.at}`
		read.pose(read.open(data, s.clip), s.at, out, s)
		compare(out, w.at, what)
		tips(data, out, w.tips, what, w.name == "inspect dry" and id ~= "sniper")
		kit.same(shown(s, id), w.shown, 0, `{what} shown`)
		if w.bolt then
			if s.roundShown then near(out.round, w.bolt.round, `{what} round`) end
			if s.heldRoundShown or s.heldCaseShown then near(out.taken, w.bolt.taken, `{what} taken`) end
		end
	end
	for _, name in { "smg reload", "smg reloadEmpty", "smg inspect", "rifle reload", "rifle reloadEmpty", "rifle inspect", "sniper reload", "sniper reloadEmpty", "sniper inspect", "sniper inspectEmpty", "sniper bolt", "sniper holster" } do
		assert(played[name], `{name} was never played`)
	end
	print(`      {#want.moments} moments, at most {string.format("%.2f", worst.metres * 1000)} mm and {string.format("%.2f", worst.degrees)} degrees off`)
end)

for _, play in want.plays do
	kit.test(`{#play.frames // 60} seconds of play with the {play.guns[1]} and the {play.guns[2]}`, function()
		local id = play.guns[1]
		local s, out, old, cases = live.new(DATA[id], id), read.new(), nil :: any, {}
		local points = table.create(27)
		for i = 1, 27 do points[i] = { x = 0, y = 0, z = 0 } end
		for n, w in play.frames do
			local m, v, what, heard = w.me, w.view, `frame {n}, {w.gun}`, {}
			for _, e in w.events or {} do
				local i = 0
				local function random()
					i += 1
					return e.random[i]
				end
				if e.type == "shot" then
					live.shot(s, random)
					if #e.random > 1 then table.insert(cases, live.shell(s, out.gun, random)) end
				elseif e.type == "land" then live.land(s, e.impact)
				elseif e.type == "jump" then live.jump(s)
				else
					live.beat(s, e.type)
					if e.type == "shellOut" then table.insert(cases, live.shell(s, out.gun, random)) end
				end
			end
			if w.gun ~= s.id then live.use(s, DATA[w.gun], w.gun) end
			local me = { aim = m[1], sprinting = m[2] == 1, sliding = m[3] == 1, grounded = m[4] == 1, holsterBlend = m[5], swap = m[6],
				weapon = { id = w.gun, mode = m[7], ammo = m[8], reloading = m[9], reloadLength = m[10], reloadFromEmpty = m[11] == 1, inspecting = w.look or 0, sinceShot = m[12], bolting = m[13], spent = m[14] == 1 } }
			live.step(s, 1 / 60, me, v[1], v[2], v[3], v[4], v[5], function(name) table.insert(heard, name) end)
			read.pose(read.open(s.data, s.clip), s.at, out, s)
			if w.gun == "sniper" then live.sling(s, out.gun, 1 / 60, points) end
			kit.same(heard, w.sounds or {}, 0, what)
			assert(#heard == #(w.sounds or {}), `{what}: other sounds`)
			kit.same({ bit(s.shown), bit(s.gunShown), table.unpack(shown(s, w.gun)) }, w.shown, 0, `{what} shown`)
			if w.at then compare(out, w.at, what) end
			if w.root and s.clip == "hip" then
				local r = s.root
				kit.same({ r.x, r.y, r.z, r.rx, r.ry, r.rz }, w.root, if s.lowered > 0 then 0.005 else 3e-6, `{what} root`)
			end
			for i, p in w.sling or {} do
				local got = points[({ 4, 10, 14, 18, 23 })[i]]
				kit.same({ got.x, got.y, got.z }, p, 0.002, `{what} sling`)
			end
			if s.dropNow then old = live.oldMagazine(s, out.gun) end
			local falls = old and live.fly(old, 1 / 60)
			assert((falls or false) == (w.old ~= nil), `{what}: the old magazine`)
			if type(w.old) == "table" then near(old, w.old, `{what} old magazine`) end
			for i = #cases, 1, -1 do if not live.fly(cases[i], 1 / 60) then table.remove(cases, i) end end
			assert(#cases == w.cases, `{what}: {#cases} cases in the air, wanted {w.cases}`)
			for _, case in if w.shells then cases else {} do
				local best, which = math.huge, nil
				for _, b in w.shells do
					local far = (case.x - b[1]) ^ 2 + (case.y - b[2]) ^ 2 + (case.z - b[3]) ^ 2
					if far < best then best, which = far, b end
				end
				near(case, which, `{what} case`)
			end
		end
	end)
end

kit.finish()
