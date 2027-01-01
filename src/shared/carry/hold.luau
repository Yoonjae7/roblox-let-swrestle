--!optimize 2
-- Guns on a body: in the hands, on the thigh, at the hip or across the back, and on the way between.
-- Copied from the web game's view/characters/{animator,rig}.js. The saved moves (shared/moves) are all made
-- with the pistol: with another gun, or while changing guns, the arms are bent here to hold it instead.
--
--   local h = hold.new()                 once for each fighter
--   hold.update(h, dt, f, p)             every frame, after poser.update; p is that fighter's poser
--   h.turns                              like p.turns, with the arms on the gun
--   h.guns[id]                           { x, y, z, qx, qy, qz, qw } seen from p.root, in metres; magazineOut; shown
-- Plain Luau: no Roblox types.
local data: any = require("./guns")
local read: any = require("../moves/read")
local index: any = require("../moves/index")

local hold = {}
local sin, cos, sqrt, exp, min, max, abs = math.sin, math.cos, math.sqrt, math.exp, math.min, math.max, math.abs
local function clamp01(t: number): number return max(0, min(1, t)) end
local function smooth(t: number): number return t * t * (3 - 2 * t) end

local AT: { [string]: number } = {}
for i, name in read.BONES do AT[name] = i end
local BONE = data.bones
local TWIST = 0.55 -- how much of a wrist's turn the forearm takes over

-- ---- Turns and places ----
type Q = { [number]: number } -- x, y, z, w
local function mul(ax, ay, az, aw, bx, by, bz, bw): (number, number, number, number)
	return aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz
end
local function times(a: Q, b: Q): Q
	local x, y, z, w = mul(a[1], a[2], a[3], a[4], b[1], b[2], b[3], b[4])
	return { x, y, z, w }
end
local function back(a: Q): Q return { -a[1], -a[2], -a[3], a[4] } end
local function rotate(q: Q, x: number, y: number, z: number): (number, number, number)
	local qx, qy, qz, qw = q[1], q[2], q[3], q[4]
	local tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
	return x + qw * tx + qy * tz - qz * ty, y + qw * ty + qz * tx - qx * tz, z + qw * tz + qx * ty - qy * tx
end
local function slerp(a: Q, b: Q, k: number): Q
	if k <= 0 then return a elseif k >= 1 then return b end
	local d = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
	local s = if d < 0 then -1 else 1
	d = min(1, abs(d))
	local p, q = 1 - k, k
	if d < 0.99999 then
		local half = math.acos(d)
		local n = sin(half)
		p, q = sin(half * (1 - k)) / n, sin(half * k) / n
	end
	q *= s
	local x, y, z, w = a[1] * p + b[1] * q, a[2] * p + b[2] * q, a[3] * p + b[3] * q, a[4] * p + b[4] * q
	local l = 1 / sqrt(x * x + y * y + z * z + w * w)
	return { x * l, y * l, z * l, w * l }
end
local function around(x: number, y: number, z: number, angle: number): Q
	local s = sin(angle / 2)
	return { x * s, y * s, z * s, cos(angle / 2) }
end
local function yxz(x: number, y: number, z: number): Q return times(times(around(0, 1, 0, y), around(1, 0, 0, x)), around(0, 0, 1, z)) end
local function xyz(x: number, y: number, z: number): Q return times(times(around(1, 0, 0, x), around(0, 1, 0, y)), around(0, 0, 1, z)) end

type V = { [number]: number }
local function add(a: V, b: V): V return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function spin(q: Q, v: V): V
	local x, y, z = rotate(q, v[1], v[2], v[3])
	return { x, y, z }
end
local function mix(a: V, b: V, k: number): V return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
local function cross(a: V, b: V): V return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function dot(a: V, b: V): number return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function unit(a: V): V
	local l = 1 / max(1e-9, sqrt(dot(a, a)))
	return { a[1] * l, a[2] * l, a[3] * l }
end
-- The turn whose x follows a and whose y leans toward b.
local function frame(a: V, b: V): Q
	local x = unit(a)
	local z = unit(cross(x, b))
	local y = cross(z, x)
	local m11, m22, m33 = x[1], y[2], z[3]
	local sum = m11 + m22 + m33
	if sum > 0 then
		local s = 0.5 / sqrt(sum + 1)
		return { (y[3] - z[2]) * s, (z[1] - x[3]) * s, (x[2] - y[1]) * s, 0.25 / s }
	elseif m11 > m22 and m11 > m33 then
		local s = 2 * sqrt(1 + m11 - m22 - m33)
		return { 0.25 * s, (y[1] + x[2]) / s, (z[1] + x[3]) / s, (y[3] - z[2]) / s }
	elseif m22 > m33 then
		local s = 2 * sqrt(1 + m22 - m11 - m33)
		return { (y[1] + x[2]) / s, 0.25 * s, (z[2] + y[3]) / s, (z[1] - x[3]) / s }
	end
	local s = 2 * sqrt(1 + m33 - m11 - m22)
	return { (z[1] + x[3]) / s, (z[2] + y[3]) / s, 0.25 * s, (x[2] - y[1]) / s }
end

-- ---- One fighter ----
function hold.new()
	return { turns = read.pose(), guns = {} :: { [string]: any }, fresh = true, flat = 0, slide = 0, held = nil :: any, mine = false,
		swing = { x = 0, v = 0 }, forward = 0, rot = {} :: { [string]: Q }, pos = {} :: { [string]: V } }
end
export type Hold = typeof(hold.new())

function hold.reset(h: Hold) h.fresh = true end

-- Where a bone is now, seen from the root. Its parent has to be known already.
local function chain(h: Hold, name: string)
	local b, i = BONE[name], AT[name] * 4 - 3
	local own = { h.turns[i], h.turns[i + 1], h.turns[i + 2], h.turns[i + 3] }
	if b.parent then
		h.rot[name] = times(h.rot[b.parent], own)
		h.pos[name] = add(h.pos[b.parent], spin(h.rot[b.parent], b.at))
	else
		h.rot[name] = own
	end
end
-- Turns a bone that way in the root's own axes.
local function turn(h: Hold, name: string, to: Q)
	local b, i = BONE[name], AT[name] * 4 - 3
	h.rot[name] = to
	h.pos[name] = add(h.pos[b.parent], spin(h.rot[b.parent], b.at))
	h.turns[i], h.turns[i + 1], h.turns[i + 2], h.turns[i + 3] = mul(-h.rot[b.parent][1], -h.rot[b.parent][2], -h.rot[b.parent][3], h.rot[b.parent][4], to[1], to[2], to[3], to[4])
end
local function bend(h: Hold, name: string, by: Q) turn(h, name, times(h.rot[BONE[name].parent], by)) end

-- ---- The gun in the hands ----
local WIDE = data.wide
-- The reload at t, 0 to 1: fills `now` with its numbers.
local now: { number } = table.create(WIDE, 0)
local function reloadAt(list: { number }, t: number): { number }
	local n = #list // WIDE - 1
	local u = clamp01(t) * n
	local i = min(n - 1, u // 1)
	local k, a = u - i, i * WIDE
	local b = a + WIDE
	local s = if list[a + 11] * list[b + 11] + list[a + 12] * list[b + 12] + list[a + 13] * list[b + 13] + list[a + 14] * list[b + 14] < 0 then -1 else 1
	for j = 1, WIDE do
		local to = list[b + j] * (if j > 10 and j < 15 then s else 1)
		now[j] = list[a + j] + (to - list[a + j]) * k
	end
	return now
end

-- At the hip, at the eye, lowered while sprinting or changing, or reloading.
local function inHands(h: Hold, f, p, g, aim: number): (V, Q)
	local own, w = g.data, f.weapon
	local eye = add(h.pos.head, spin(h.rot.head, { 0, 0.125, -0.06 }))
	local at = mix({ 0.08, -0.255, -max(0.34, own.stock + 0.08) }, { 0.012, -own.sight - 0.004, -max(own.aimDistance * 1.05, own.stock + 0.08) }, aim)
	local rx, ry, rz = 0, 0, 0
	g.magazineOut = 0
	if w.id == g.id and w.reloading > 0 then
		local r = reloadAt(if w.reloadFromEmpty then own.reloadEmpty else own.reload, 1 - w.reloading / w.reloadLength)
		at = { at[1] + r[1], at[2] + r[2] + 0.03, at[3] + r[3] }
		rx, ry, rz = r[4], r[5], r[6]
		g.magazineOut = r[7]
	end
	local kick = if w.sinceShot < 1 then exp(-w.sinceShot * 16) else 0
	local away = f.swap or 0
	at[3] += kick * 0.028
	at[2] -= away * 0.22
	rx += kick * 0.05 - away * 0.8
	local look = around(1, 0, 0, f.pitch)
	local pos, rot = add(eye, spin(look, at)), times(look, xyz(rx, ry, rz))
	local run = p.sprint * (1 - aim)
	if run > 0.001 then -- carried across the chest
		local beat, chest = cos(math.pi * (p.stride.shown - 0.5)), h.rot.chest
		pos = mix(pos, add(h.pos.chest, spin(chest, { 0.1 + beat * 0.025, -abs(beat) * 0.02, -0.3 })), run)
		rot = slerp(rot, times(chest, yxz(-0.35, 0.85 + beat * 0.08, 0.25)), run)
	end
	return pos, rot
end

-- One arm to where its hand sits on the gun. on: 0 leaves it as it was, 1 is all there.
local function arm(h: Hold, f, g, tag: string, on: number, onBody: number)
	local s, own, w = (if tag == "R" then 1 else -1), g.data, f.weapon
	local limb = data.arms[tag]
	local Clavicle, Upper, Fore, Elbow, ForeTwist, Hand = "clavicle" .. tag, "upperArm" .. tag, "foreArm" .. tag, "elbow" .. tag, "foreTwist" .. tag, "hand" .. tag
	local grip, o = if s > 0 then own.right else own.left, 0
	if s < 0 and w.id == g.id and w.reloading > 0 then
		grip, o = reloadAt(if w.reloadFromEmpty then own.reloadEmpty else own.reload, 1 - w.reloading / w.reloadLength), 7
	end
	local rot, wrist = g.rot, nil :: any
	wrist = add(g.at, spin(rot, { grip[o + 1], grip[o + 2], grip[o + 3] }))
	local l = 1 / sqrt(grip[o + 4] ^ 2 + grip[o + 5] ^ 2 + grip[o + 6] ^ 2 + grip[o + 7] ^ 2)
	local hand = times(rot, { grip[o + 4] * l, grip[o + 5] * l, grip[o + 6] * l, grip[o + 7] * l })
	local elbow: V = { s * (if s > 0 then 0.75 else 0.55), -0.85, 0.35 }
	if s > 0 and onBody > 0 then elbow = mix(elbow, own.elbow, onBody) end
	local pole = spin(h.rot.chest, elbow)
	local fingers, tips, thumb = around(limb.handX[1], limb.handX[2], limb.handX[3], -grip[o + 8]), around(limb.handX[1], limb.handX[2], limb.handX[3], -grip[o + 9]), around(limb.handX[1], limb.handX[2], limb.handX[3], -max(0, grip[o + 8]) * 0.4)
	local clavicle = around(0, 1, 0, s * 0.16)

	local was: any = nil
	if on < 1 then -- on the way: from where the saved move has the arm
		chain(h, Clavicle); chain(h, Upper); chain(h, Fore); chain(h, ForeTwist); chain(h, Hand)
		local a, b, c = h.pos[Upper], h.pos[Fore], h.pos[Hand]
		local line = { c[1] - a[1], c[2] - a[2], c[3] - a[3] }
		local out = { b[1] - a[1], b[2] - a[2], b[3] - a[3] }
		local k = dot(out, line) / max(1e-6, dot(line, line))
		local own2 = { out[1] - line[1] * k, out[2] - line[2] * k, out[3] - line[3] * k }
		if dot(own2, own2) > 1e-6 then pole = mix(unit(own2), pole, on) end
		wrist = mix(c, wrist, on)
		hand = slerp(times(h.rot[Hand], back(limb.hand)), hand, on) -- limb.hand: from a hand's own axes to the bone's
		local function old(name: string): Q
			local i = AT[name] * 4 - 3
			return { h.turns[i], h.turns[i + 1], h.turns[i + 2], h.turns[i + 3] }
		end
		clavicle = slerp(old(Clavicle), clavicle, on)
		was = { old("fingers" .. tag), old("fingerTips" .. tag), old("thumb" .. tag) }
		fingers, tips, thumb = slerp(was[1], fingers, on), slerp(was[2], tips, on), slerp(was[3], thumb, on)
	end
	bend(h, Clavicle, clavicle)

	-- Two bones that bend like an elbow
	local from = add(h.pos[Clavicle], spin(h.rot[Clavicle], BONE[Upper].at))
	local d: V = { wrist[1] - from[1], wrist[2] - from[2], wrist[3] - from[3] }
	local a, b = limb.upper, limb.lower
	local far = max(abs(a - b) + 0.02, min((a + b) * 0.998, sqrt(dot(d, d))))
	d = unit(d)
	local along = (a * a - b * b + far * far) / (2 * far)
	local side = sqrt(max(0, a * a - along * along))
	local k = dot(pole, d)
	local out: V = { pole[1] - d[1] * k, pole[2] - d[2] * k, pole[3] - d[3] * k }
	if dot(out, out) < 1e-6 then out = { -d[1] * d[3], -d[2] * d[3], 1 - d[3] * d[3] } end
	out = unit(out)
	local hinge = unit(cross(d, out))
	local first: V = { d[1] * along + out[1] * side, d[2] * along + out[2] * side, d[3] * along + out[3] * side }
	local second: V = { d[1] * far - first[1], d[2] * far - first[2], d[3] * far - first[3] }
	turn(h, Upper, times(frame(first, hinge), limb.restA))
	turn(h, Fore, times(frame(second, hinge), limb.restB))
	turn(h, Elbow, slerp(h.rot[Upper], h.rot[Fore], 0.5))
	local want, axis = times(hand, limb.hand), limb.axis
	local own2 = times(back(h.rot[Fore]), want)
	local twist = 2 * math.atan2(own2[1] * axis[1] + own2[2] * axis[2] + own2[3] * axis[3], own2[4])
	if twist > math.pi then twist -= 2 * math.pi elseif twist < -math.pi then twist += 2 * math.pi end
	bend(h, ForeTwist, around(axis[1], axis[2], axis[3], twist * TWIST))
	turn(h, Hand, want)
	bend(h, "fingers" .. tag, fingers)
	bend(h, "fingerTips" .. tag, tips)
	bend(h, "thumb" .. tag, thumb)
end

-- ---- Every frame ----
local function gunOf(h: Hold, id: string): any
	local g = h.guns[id]
	if not g then
		g = { id = id, data = data.guns[id], out = 0, rest = 1, magazineOut = 0, shown = false, at = { 0, 0, 0 }, rot = { 0, 0, 0, 1 }, x = 0, y = 0, z = 0, qx = 0, qy = 0, qz = 0, qw = 1 }
		h.guns[id] = g
	end
	return g
end

-- f: the fighter of the rules. p: their poser, already updated.
function hold.update(h: Hold, dt: number, f, p)
	read.copy(p.turns, h.turns)
	h.pos.hips = { p.hips.x, p.hips.y, p.hips.z }
	for _, name in { "hips", "spine", "chest", "neck", "head", "thighR" } do chain(h, name) end

	-- Which ones there are, and how far each is out. The first long gun lies under the second.
	for _, g in h.guns do g.there = false end
	local long, held = 1, nil :: any
	local w = f.weapon
	local quick = f.swap > 0 or f.swapTo >= 0
	local up = w ~= nil and not f.holstered and not f.down and not f.bare and f.swapTo < 0
	for _, one in f.guns do
		local id = if type(one) == "table" then one.id else one
		if not data.guns[id] then continue end
		local g = gunOf(h, id)
		if g.there then continue end
		local wanted = up and w.id == id
		if h.fresh then g.out = if wanted then 1 else 0 elseif not g.shown then g.out = 0 end -- picked up just now
		g.there, g.shown = true, true
		g.out = clamp01(g.out + (if wanted then 1 else -1) * dt / (if quick then 0.21 elseif wanted then 0.4 else 0.55))
		g.rest = 1
		if g.data.place == "back" then g.rest, long = math.min(long, #g.data.rests), long + 1 end
		if g.out > 0 and (not held or g.out > held.out) then held = g end
	end
	for _, g in h.guns do if not g.there then g.shown, g.out = false, 0 end end
	h.held = held

	-- How what hangs on the body swings and slides
	local yaw = p.root.yaw
	local forward = -sin(yaw) * f.vel.x - cos(yaw) * f.vel.z
	if dt > 0 and not h.fresh then h.swing.v -= math.clamp((forward - h.forward) / dt, -40, 40) * dt * 0.5 end
	h.forward = forward
	local left, sp = min(dt, 0.1), h.swing
	while left > 0 do
		local step = min(left, 0.006)
		sp.v += (-90 * sp.x - 7 * sp.v) * step
		sp.x += sp.v * step
		left -= 0.006
	end
	h.slide += ((if f.sliding then 1 else 0) - h.slide) * (1 - exp(-15 * dt))
	h.flat += (max(h.slide, if f.down and p.hips.y < 0.7 then 1 else 0) - h.flat) * (1 - exp(-12 * dt))
	h.fresh = false
	local run = p.move * (1 - p.air) * (1 - h.slide)
	local beat = sin(2 * math.pi * p.stride.shown)
	local swing = sp.x + beat * 0.05 * run

	-- The pistol alone is in the saved moves already. While changing guns it is held here too.
	if held and held.id == "pistol" then h.mine = quick or (h.mine and held.out < 1) else h.mine = held ~= nil end

	for id, g in h.guns do
		if not g.shown then continue end
		local own = g.data
		if id == "pistol" and not h.mine then -- as it was saved with the hand, or on the thigh
			local spot = if p.gunAt == "hand" then index.gun.hand else index.gun.thigh
			if spot.bone == "handR" then for _, name in { "clavicleR", "upperArmR", "foreArmR", "foreTwistR", "handR" } do chain(h, name) end end
			g.at, g.rot = add(h.pos[spot.bone], spin(h.rot[spot.bone], spot.at)), times(h.rot[spot.bone], spot.turn)
			g.magazineOut = p.turns[read.MAGAZINE]
		else
			local rest = own.rests[g.rest]
			local at, rot = rest.at, rest.turn
			if rest.level then -- a long gun slides level across the back when the hips go near the ground
				at, rot = mix(at, rest.level.at, h.flat), slerp(rot, rest.level.turn, h.flat)
				rot = times(around(0, 0, 1, swing * 0.35), rot)
				at = { at[1], at[2] + beat * 0.006 * run, at[3] }
			elseif own.bone == "hips" then -- hangs from the top like a pendulum
				rot = times(yxz(swing + h.flat * 0.9, 0, -abs(swing) * 0.4 - p.air * 0.12), rot)
			end
			local B = h.rot[own.bone]
			at, rot = add(h.pos[own.bone], spin(B, at)), times(B, rot)
			local k = smooth(clamp01((g.out - 0.3) / 0.7))
			g.magazineOut = 0
			if k > 0 and w then
				local to, toRot = inHands(h, f, p, g, smooth(f.aim))
				local mid = add(h.pos.chest, spin(h.rot.chest, own.via))
				local a, b, c = (1 - k) * (1 - k), 2 * k * (1 - k), k * k
				at = { at[1] * a + mid[1] * b + to[1] * c, at[2] * a + mid[2] * b + to[2] * c, at[3] * a + mid[3] * b + to[3] * c }
				rot = slerp(rot, toRot, k)
			end
			g.at, g.rot = at, rot
		end
		g.x, g.y, g.z = g.at[1], g.at[2], g.at[3]
		g.qx, g.qy, g.qz, g.qw = g.rot[1], g.rot[2], g.rot[3], g.rot[4]
	end

	-- While wrestling the hands are busy with the other one.
	if h.mine and held and w and p.pair == "" then
		local R, L = smooth(clamp01(held.out / 0.32)), smooth(clamp01((held.out - 0.72) / 0.28))
		if R > 0 then arm(h, f, held, "R", R, 1 - smooth(clamp01((held.out - 0.3) / 0.4))) end
		if L > 0 then arm(h, f, held, "L", L, 0) end
	end
end

return hold
