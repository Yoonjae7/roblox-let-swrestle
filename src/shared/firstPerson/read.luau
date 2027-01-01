--!strict
-- Plays what tools/exportFirstPerson.mjs saved: where the gun, its parts, both hands, the arms and
-- the fingers are at any moment. Metres and quaternions, seen from the camera (-Z is forward, +Y up).
-- Plain Luau. `pose` fills in the same tables every time, so it costs no memory.
--   local clip = read.open(data, "reload")
--   local out = read.new()                      -- one is enough, for all clips and guns
--   read.pose(clip, seconds, out, state)        -- state: from live.luau. Leave it out for the bare move
local read = {}

export type Place = { x: number, y: number, z: number, qx: number, qy: number, qz: number, qw: number }
export type Turn = { qx: number, qy: number, qz: number, qw: number }
-- hand, fore (at the wrist), upper (at the elbow) and shoulder are seen from the camera.
-- fingers: 15 turns from their own parent bone: index 1-3, middle 4-6, ring 7-9, little 10-12, thumb 13-15
export type Arm = { hand: Place, fore: Place, upper: Place, shoulder: Place, fingers: { Turn } }
-- held: where the gun is held. gun: the gun itself, the same unless it spins round a finger.
-- Only the bolt rifle fills in round (the one before the bolt) and taken (what the fingers took out of it).
export type Out = { held: Place, gun: Place, slide: Place, trigger: Place, magazine: Place, round: Place, taken: Place, right: Arm, left: Arm }
export type Clip = { name: string, about: any, length: number, events: { { at: number, name: string } }, dropAt: number?, lowers: boolean, steps: { any }?, turns: { number }, moments: number, from: any, still: { number }, moving: { number }, lo: { number }, span: { number }, bytes: buffer, now: { number }, at: number }

local sin, cos, sqrt, acos, exp = math.sin, math.cos, math.sqrt, math.acos, math.exp
local u16, f32 = buffer.readu16, buffer.readf32

-- ---- Opening a clip ----
local SIXTY_FOUR = {}
for i = 1, 64 do SIXTY_FOUR[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1 end
local function decode(text: string): buffer
	local size = #text // 4 * 3
	if string.sub(text, -2) == "==" then size -= 2 elseif string.sub(text, -1) == "=" then size -= 1 end
	local out, to = buffer.create(size), 0
	for i = 1, #text, 4 do
		local a, b, c, d = string.byte(text, i, i + 3)
		local n = SIXTY_FOUR[a] * 262144 + SIXTY_FOUR[b] * 4096 + (SIXTY_FOUR[c] or 0) * 64 + (SIXTY_FOUR[d] or 0)
		if to < size then buffer.writeu8(out, to, n // 65536) end
		if to + 1 < size then buffer.writeu8(out, to + 1, n // 256 % 256) end
		if to + 2 < size then buffer.writeu8(out, to + 2, n % 256) end
		to += 3
	end
	return out
end

local TURNS = { "magazineTurn", "right.turn", "right.thumb", "left.turn", "left.thumb", "heldTurn" }
local opened: { [any]: { [string]: Clip } } = {}
-- data: require("./pistol"). Opening it again gives the same clip.
function read.open(data: any, name: string): Clip
	local mine = opened[data] or {}
	opened[data] = mine
	if mine[name] then return mine[name] end
	local c = data.clips[name]
	if not c then error(`no clip called {name}`) end
	local turns = {}
	for _, turn in TURNS do table.insert(turns, data.starts[turn]) end
	-- What stands still is filled in once, `pose` only writes the rest.
	local clip: Clip = { name = name, about = data.about, length = c.length, events = c.events or {}, dropAt = c.dropAt, lowers = c.lowers == true, steps = c.steps, turns = turns, moments = c.moments, from = data.starts,
		still = { c.aim, c.trigger }, moving = c.moving, lo = c.lo, span = c.span, bytes = decode(c.data), now = table.clone(c.lo), at = 1 }
	mine[name] = clip
	return clip
end

local function place(): Place return { x = 0, y = 0, z = 0, qx = 0, qy = 0, qz = 0, qw = 1 } end
local function arm(): Arm
	local fingers = {}
	for i = 1, 15 do fingers[i] = { qx = 0, qy = 0, qz = 0, qw = 1 } end
	return { hand = place(), fore = place(), upper = place(), shoulder = place(), fingers = fingers }
end
function read.new(): Out
	return { held = place(), gun = place(), slide = place(), trigger = place(), magazine = place(), round = place(), taken = place(), right = arm(), left = arm() }
end

-- ---- Small sums ----
local function rotate(q: any, x: number, y: number, z: number): (number, number, number)
	local qx, qy, qz, qw = q.qx, q.qy, q.qz, q.qw
	local tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
	return x + qw * tx + qy * tz - qz * ty, y + qw * ty + qz * tx - qx * tz, z + qw * tz + qx * ty - qy * tx
end
local function multiply(out: any, a: any, bx: number, by: number, bz: number, bw: number)
	local ax, ay, az, aw = a.qx, a.qy, a.qz, a.qw
	out.qx = ax * bw + aw * bx + ay * bz - az * by
	out.qy = ay * bw + aw * by + az * bx - ax * bz
	out.qz = az * bw + aw * bz + ax * by - ay * bx
	out.qw = aw * bw - ax * bx - ay * by - az * bz
end
-- A spot and a turn on something that is already in its place.
local function on(out: Place, parent: Place, x: number, y: number, z: number, qx: number, qy: number, qz: number, qw: number)
	local rx, ry, rz = rotate(parent, x, y, z)
	out.x, out.y, out.z = parent.x + rx, parent.y + ry, parent.z + rz
	multiply(out, parent, qx, qy, qz, qw)
end
-- Turned about X, then Y, then Z: three.js' "XYZ".
local function fromAngles(out: any, x: number, y: number, z: number)
	local c1, c2, c3, s1, s2, s3 = cos(x / 2), cos(y / 2), cos(z / 2), sin(x / 2), sin(y / 2), sin(z / 2)
	out.qx, out.qy = s1 * c2 * c3 + c1 * s2 * s3, c1 * s2 * c3 - s1 * c2 * s3
	out.qz, out.qw = c1 * c2 * s3 + s1 * s2 * c3, c1 * c2 * c3 - s1 * s2 * s3
end
-- +Z looks along (zx, zy, zz), +Y leans toward (ux, uy, uz).
local function lookAlong(out: any, zx: number, zy: number, zz: number, ux: number, uy: number, uz: number)
	local n = sqrt(zx * zx + zy * zy + zz * zz)
	zx, zy, zz = zx / n, zy / n, zz / n
	local xx, xy, xz = uy * zz - uz * zy, uz * zx - ux * zz, ux * zy - uy * zx
	n = sqrt(xx * xx + xy * xy + xz * xz)
	if n < 1e-9 then xx, xy, xz, n = 1, 0, 0, 1 end
	xx, xy, xz = xx / n, xy / n, xz / n
	local yx, yy, yz = zy * xz - zz * xy, zz * xx - zx * xz, zx * xy - zy * xx
	local trace = xx + yy + zz
	if trace > 0 then
		local s = 0.5 / sqrt(trace + 1)
		out.qx, out.qy, out.qz, out.qw = (yz - zy) * s, (zx - xz) * s, (xy - yx) * s, 0.25 / s
	elseif xx > yy and xx > zz then
		local s = 2 * sqrt(1 + xx - yy - zz)
		out.qx, out.qy, out.qz, out.qw = 0.25 * s, (yx + xy) / s, (zx + xz) / s, (yz - zy) / s
	elseif yy > zz then
		local s = 2 * sqrt(1 + yy - xx - zz)
		out.qx, out.qy, out.qz, out.qw = (yx + xy) / s, 0.25 * s, (zy + yz) / s, (zx - xz) / s
	else
		local s = 2 * sqrt(1 + zz - xx - yy)
		out.qx, out.qy, out.qz, out.qw = (zx + xz) / s, (zy + yz) / s, 0.25 * s, (xy - yx) / s
	end
end

-- ---- The arm behind a hand ----
local UPPER, FORE, WRIST = 0.3, 0.27, 0.026
local FREE, MOST = 0.35, 0.72 -- how far a wrist bends easily, and at all (radians)
-- The forearm runs from the wrist towards where the elbow likes to hang, but never bends the
-- wrist further than it goes. The upper arm stretches to the shoulder, which is out of sight.
-- Call it again after moving a hand yourself. side: 1 right, -1 left.
function read.bendArm(a: Arm, side: number)
	local hand, fore, upper, shoulder = a.hand, a.fore, a.upper, a.shoulder
	local bx, by, bz = rotate(hand, 0, 0, 1)
	local wx, wy, wz = hand.x + bx * WRIST, hand.y + by * WRIST, hand.z + bz * WRIST
	local fx, fy, fz = 0.2 * side - wx, (if side > 0 then -0.36 else -0.38) - wy, (if side > 0 then 0.02 else -0.06) - wz
	local n = sqrt(fx * fx + fy * fy + fz * fz)
	fx, fy, fz = fx / n, fy / n, fz / n
	local d = fx * bx + fy * by + fz * bz
	local bend = acos(math.clamp(d, -1, 1))
	if bend > FREE then
		local most = FREE + (MOST - FREE) * (1 - exp(-(bend - FREE) / (MOST - FREE)))
		fx, fy, fz = fx - bx * d, fy - by * d, fz - bz * d
		n = sqrt(fx * fx + fy * fy + fz * fz)
		local s, c = sin(most) / n, cos(most)
		fx, fy, fz = fx * s + bx * c, fy * s + by * c, fz * s + bz * c
	end
	local ux, uy, uz = rotate(hand, 0, 1, 0)
	fore.x, fore.y, fore.z = wx, wy, wz
	lookAlong(fore, fx, fy, fz, ux, uy, uz)
	local ex, ey, ez = wx + fx * FORE, wy + fy * FORE, wz + fz * FORE
	local sx, sy, sz = 0.2 * side - ex, (if side > 0 then -0.3 else -0.34) - ey, (if side > 0 then 0.26 else 0.2) - ez
	local far = sqrt(sx * sx + sy * sy + sz * sz)
	upper.x, upper.y, upper.z = ex, ey, ez
	lookAlong(upper, sx, sy, sz, 0, 1, 0)
	local long = math.max(UPPER, far) / far
	shoulder.x, shoulder.y, shoulder.z = ex + sx * long, ey + sy * long, ez + sz * long
	shoulder.qx, shoulder.qy, shoulder.qz, shoulder.qw = upper.qx, upper.qy, upper.qz, upper.qw
end

-- ---- A moment ----
-- Fills clip.now with all numbers at t seconds.
local function sample(clip: Clip, t: number)
	local turns = clip.turns
	local n, bytes, now, moving = clip.moments, clip.bytes, clip.now, clip.moving
	local count = #moving
	if count == 0 then return end
	local i = clip.at -- the moment before t; usually the same one as last time, or the next
	if i >= n then i = n - 1 end
	while i > 1 and f32(bytes, (i - 1) * 4) > t do i -= 1 end
	while i < n - 1 and f32(bytes, i * 4) <= t do i += 1 end
	clip.at = i
	local t0, t1 = f32(bytes, (i - 1) * 4), f32(bytes, i * 4)
	local k = math.clamp((t - t0) / (t1 - t0), 0, 1)
	local a, b = n * 4 + (i - 1) * count * 2, n * 4 + i * count * 2
	local lo, span = clip.lo, clip.span
	for m = 1, count do
		local c, from = moving[m], u16(bytes, a + m * 2 - 2)
		now[c] = lo[c] + span[c] * (from + (u16(bytes, b + m * 2 - 2) - from) * k) / 65535
	end
	-- The tool already saved each turn on the near side of the one before, so straight across is the short way.
	for _, s in turns do
		local x, y, z, w = now[s], now[s + 1], now[s + 2], now[s + 3]
		local l = 1 / sqrt(x * x + y * y + z * z + w * w)
		now[s], now[s + 1], now[s + 2], now[s + 3] = x * l, y * l, z * l, w * l
	end
end

-- Only how the gun is held at t seconds: metres, then angles.
function read.hold(clip: Clip, t: number): (number, number, number, number, number, number)
	sample(clip, t)
	local now, p, r = clip.now, clip.from.at, clip.from.angles
	return now[p], now[p + 1], now[p + 2], now[r], now[r + 1], now[r + 2]
end

local PULL = { 0.01, 0.05, 0.03 } -- the trigger finger as the shot breaks

local function poseArm(a: Arm, held: Place, now: { number }, from: any, side: string, about: any, alive: boolean, trigger: number, time: number)
	local s, hand, fingers = from[`{side}.at`], a.hand, a.fingers
	local q, arc = from[`{side}.turn`], from[`{side}.arc`]
	on(hand, held, now[s], now[s + 1], now[s + 2], now[q], now[q + 1], now[q + 2], now[q + 3])
	hand.x += now[arc]
	hand.y += now[arc + 1]
	hand.z += now[arc + 2]
	local curls, splays = from[`{side}.curl`], from[`{side}.splay`]
	local pulled = side == "right" and trigger > 0
	local near = math.min(1, trigger)
	local drop, bend = math.min(1, near * 2.2), math.max(0, near * 1.7 - 0.7)
	for f = 0, 3 do
		for j = 0, 2 do
			local curl, splay, out = now[curls + f * 3 + j], if j == 0 then now[splays + f] else 0, fingers[f * 3 + j + 1]
			if pulled and f == 0 then
				curl += bend * about.trigger.curl[j + 1] + math.max(0, trigger - 1) * PULL[j + 1]
				if j == 0 then splay += drop * about.trigger.splay end
			end
			if alive then curl += sin(time * 1.1 + f * 0.9 + j * 0.4) * 0.012 end -- living hands are never frozen
			local sx, cx, sy, cy = sin(-curl / 2), cos(curl / 2), sin(splay / 2), cos(splay / 2)
			out.qx, out.qy, out.qz, out.qw = cy * sx, sy * cx, -sy * sx, cy * cx
		end
	end
	local t, flex, thumb = from[`{side}.thumb`], from[`{side}.flex`], fingers[13]
	thumb.qx, thumb.qy, thumb.qz, thumb.qw = now[t], now[t + 1], now[t + 2], now[t + 3]
	for j = 0, 1 do
		local out, angle = fingers[14 + j], -now[flex + j] / 2
		out.qx, out.qw = sin(angle), cos(angle)
	end
	read.bendArm(a, if side == "right" then 1 else -1)
end

local body, free = place(), place()
local DRIFT = sin(1) * 0.0045 -- the sway that is in everything saved
-- t: seconds from the start of the clip. state: the table live.step works on, or nil for the bare move.
function read.pose(clip: Clip, t: number, out: Out, state: any?): Out
	local now, from, about = clip.now, clip.from, clip.about
	sample(clip, t)
	local held, gun = out.held, out.gun
	local p, r = from.at, from.angles
	local x, y, z, rx, ry, rz, time, trigger = 0, 0, 0, 0, 0, 0, 0, clip.still[2]
	if state then
		local root = state.root
		x, y, z, rx, ry, rz = root.x, root.y, root.z, root.rx, root.ry, root.rz
		time, trigger = state.time, state.trigger
	else
		local aim = clip.still[1]
		local hip = 1 - aim
		x, y, z, ry = about.hip[1] * hip, about.hip[2] * hip - about.sightHeight * aim, about.hip[3] * hip - about.aimDistance * aim, about.hipTurn * hip
	end
	if not (state and clip.lowers) then -- live.luau lowers and raises the gun by itself
		x, y, z, rx, ry, rz = x + now[p], y + now[p + 1], z + now[p + 2], rx + now[r], ry + now[r + 1], rz + now[r + 2]
	end
	held.x, held.y, held.z = x, y, z
	fromAngles(held, rx, ry, rz)

	-- Round a point of its own, such as a finger in the guard.
	local angle, py, pz = now[from.spin], about.spin[2], about.spin[3]
	local c, s = cos(angle), sin(angle)
	on(gun, held, 0, py - py * c + pz * s, pz - py * s - pz * c, sin(angle / 2), 0, 0, cos(angle / 2))

	local slide = now[from.slide]
	if state then slide = if state.clipSlide then math.max(slide, state.open * about.slideTravel) else state.open * about.slideTravel end
	local seat = about.slide
	if seat then -- a bolt: it also turns, and the next round comes up in front of it
		local lift, rise, first = now[from.lift] / 2, 1 - now[from.rise], about.round
		on(out.slide, gun, seat[1], seat[2], seat[3] + slide, 0, 0, sin(lift), cos(lift))
		on(out.round, out.slide, first[1], first[2] - rise * 0.008, first[3], sin(rise * 0.025), 0, 0, cos(rise * 0.025))
		local h, q = from.held, from.heldTurn
		on(out.taken, gun, now[h], now[h + 1], now[h + 2], now[q], now[q + 1], now[q + 2], now[q + 3])
	else
		on(out.slide, gun, 0, 0, slide, 0, 0, 0, 1)
	end
	local at = about.trigger.at
	on(out.trigger, gun, at[1], at[2], at[3] + (if state then state.triggerBack else 0), 0, 0, 0, 1)
	local m, q = from.magazine, from.magazineTurn
	on(out.magazine, gun, now[m], now[m + 1], now[m + 2], now[q], now[q + 1], now[q + 2], now[q + 3])

	poseArm(out.right, held, now, from, "right", about, now[from.rightAlive] > 0.5, trigger, time)
	poseArm(out.left, held, now, from, "left", about, true, trigger, time)
	if state then
		-- A hand on the slide goes back with it when the gun is empty. One that let go of the gun altogether
		-- stays where it is before the eye, whatever the gun does.
		local hand, slides, lets = out.left.hand, from["left.onSlide"], from["left.body"]
		if slides and now[slides] > 0 then
			local dx, dy, dz = rotate(gun, 0, 0, (slide - now[from.slide]) * now[slides])
			hand.x, hand.y, hand.z = hand.x + dx, hand.y + dy, hand.z + dz
			read.bendArm(out.left, -1)
		elseif lets and now[lets] > 0 then
			local k, still, h, s, q, arc = now[lets], body, about.hip, from["left.at"], from["left.turn"], from["left.arc"]
			still.x, still.y, still.z = h[1] + now[p], h[2] + now[p + 1], h[3] + now[p + 2]
			fromAngles(still, now[r], about.hipTurn + DRIFT + now[r + 1], now[r + 2])
			on(free, still, now[s], now[s + 1], now[s + 2], now[q], now[q + 1], now[q + 2], now[q + 3])
			hand.x += (free.x + now[arc] - hand.x) * k
			hand.y += (free.y + now[arc + 1] - hand.y) * k
			hand.z += (free.z + now[arc + 2] - hand.z) * k
			if hand.qx * free.qx + hand.qy * free.qy + hand.qz * free.qz + hand.qw * free.qw < 0 then k = -k end
			local a = 1 - math.abs(k)
			local qx, qy, qz, qw = hand.qx * a + free.qx * k, hand.qy * a + free.qy * k, hand.qz * a + free.qz * k, hand.qw * a + free.qw * k
			local l = 1 / sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
			hand.qx, hand.qy, hand.qz, hand.qw = qx * l, qy * l, qz * l, qw * l
			read.bendArm(out.left, -1)
		end
	end
	return out
end

-- A point of the gun (such as about.muzzle), seen from the camera.
function read.point(p: Place, at: { number }): (number, number, number)
	local x, y, z = rotate(p, at[1], at[2], at[3])
	return p.x + x, p.y + y, p.z + z
end

read.place, read.on, read.fromAngles = place, on, fromAngles
return read
