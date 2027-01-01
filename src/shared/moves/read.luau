--!optimize 2
-- Plays the moves recorded from the web game (index.luau lists them, tools/exportMoves.mjs makes them).
--
--   local pose = read.pose()                      one per fighter, used again every frame
--   local run = read.open("run_f")                unpacks it the first time, keeps it after that
--   read.sample(run, 1, seconds, pose)            1 = a, 2 = b of a move for two; a fifth value true mirrors it
--
-- A pose is one flat list of 140 numbers. Bone k (its name is read.BONES[k], parents first) has its turn
-- from its parent bone at k * 4 - 3 (x), - 2 (y), - 1 (z) and k * 4 (w). Then the hips' place in metres,
-- seen from the fighter's root: 137 (x), 138 (y), 139 (z). 140: how far the magazine is out (0 in the gun,
-- over 0.2 hidden). Nothing here makes a new table while playing.
local index = require("./index")

local read = {}

read.BONES = {
	"hips", "spine", "chest", "neck", "head", "eyes",
	"clavicleR", "upperArmR", "foreArmR", "elbowR", "foreTwistR", "handR", "fingersR", "fingerTipsR", "thumbR", "thighR", "shinR", "kneeR", "footR", "toesR",
	"clavicleL", "upperArmL", "foreArmL", "elbowL", "foreTwistL", "handL", "fingersL", "fingerTipsL", "thumbL", "thighL", "shinL", "kneeL", "footL", "toesL",
}
local COUNT = #read.BONES
local HX, HY, HZ, MAGAZINE = COUNT * 4 + 1, COUNT * 4 + 2, COUNT * 4 + 3, COUNT * 4 + 4
read.HX, read.HY, read.HZ, read.MAGAZINE = HX, HY, HZ, MAGAZINE
local RIGHT, LEFT, SIDE = 7, 21, 14 -- first bone of each side, and how many a side has
local ARM = 9 -- of those 14, this many are the arm; the rest is the leg

export type Pose = { number }
type Track = { bone: number, kind: number, used: number, from: number }
type Side = { pictures: number, data: buffer, moving: { Track }, still: { number }, halves: { number } }
export type Move = { name: string, length: number, loop: boolean, [number]: Side }

local TURN, HINGE, HALFWAY, PLACE, AMOUNT = 0, 1, 2, 3, 4
local BASE, LEVELS, STEPS, GRID, MIDDLE = 91, 5215, 8280, 1e-5, 376785

function read.pose(): Pose
	local pose = table.create(MAGAZINE, 0)
	for i = 4, COUNT * 4, 4 do pose[i] = 1 end
	pose[HY] = 0.95
	return pose
end

function read.copy(from: Pose, to: Pose)
	table.move(from, 1, MAGAZINE, 1, to)
end

-- ---- Unpacking ----
local function unpack(text: string): Side
	local at = 0
	local function take(size: number): number
		local n = 0
		for i = 1, size do
			local c = string.byte(text, at + i)
			n = n * BASE + (if c > 92 then c - 36 else c - 35)
		end
		at += size
		return n
	end
	local pictures = take(2)
	local moving: { Track }, halves: { number }, fixed: Pose = {}, {}, read.pose()
	local data, used = buffer.create(4096), 0 -- each moment: time, then its one, three or four numbers, in five places
	while at < #text do
		local bone, kind, count = take(1) + 1, take(1), take(2)
		if kind == HALFWAY then table.insert(halves, bone); continue end
		local ax, ay, az = 0, 0, 0
		if kind == HINGE then
			ax, ay, az = take(2) / STEPS * 2 - 1, take(2) / STEPS * 2 - 1, take(2) / STEPS * 2 - 1
			local long = math.sqrt(ax * ax + ay * ay + az * az)
			ax /= long; ay /= long; az /= long
		end
		local from, time = used, 0
		if used + count * 20 > buffer.len(data) then
			local more = buffer.create(math.max(buffer.len(data) * 2, used + count * 20))
			buffer.copy(more, 0, data, 0, used)
			data = more
		end
		local x, y, z, w, px, py, pz, pw = 0, 0, 0, 0, 0, 0, 0, 0
		for _ = 1, count do
			time += take(1)
			if kind == TURN then
				-- The largest of the four is left out: the others tell what it is.
				local n = take(6)
				local c = n % LEVELS; n = (n - c) / LEVELS
				local b = n % LEVELS; n = (n - b) / LEVELS
				local a = n % LEVELS; n = (n - a) / LEVELS
				a = (a / (LEVELS - 1) * 2 - 1) * math.sqrt(0.5)
				b = (b / (LEVELS - 1) * 2 - 1) * math.sqrt(0.5)
				c = (c / (LEVELS - 1) * 2 - 1) * math.sqrt(0.5)
				local d = math.sqrt(math.max(0, 1 - a * a - b * b - c * c))
				if n == 0 then x, y, z, w = d, a, b, c elseif n == 1 then x, y, z, w = a, d, b, c elseif n == 2 then x, y, z, w = a, b, d, c else x, y, z, w = a, b, c, d end
				if x * px + y * py + z * pz + w * pw < 0 then x, y, z, w = -x, -y, -z, -w end -- always the short way to the next
				px, py, pz, pw = x, y, z, w
			elseif kind == HINGE then
				local half = (take(2) / STEPS - 0.5) * math.pi
				local s = math.sin(half)
				x, y, z, w = ax * s, ay * s, az * s, math.cos(half)
			elseif kind == PLACE then
				x, y, z = (take(3) - MIDDLE) * GRID, (take(3) - MIDDLE) * GRID, (take(3) - MIDDLE) * GRID
			else
				x = take(2) / STEPS * 4
			end
			buffer.writef32(data, used, time); buffer.writef32(data, used + 4, x); buffer.writef32(data, used + 8, y); buffer.writef32(data, used + 12, z); buffer.writef32(data, used + 16, w)
			used += 20
		end
		if count > 1 then
			table.insert(moving, { bone = bone, kind = kind, used = count, from = from })
		elseif kind == PLACE then
			fixed[HX], fixed[HY], fixed[HZ] = x, y, z
		elseif kind == AMOUNT then
			fixed[MAGAZINE] = x
		else
			local i = bone * 4 - 3
			fixed[i], fixed[i + 1], fixed[i + 2], fixed[i + 3] = x, y, z, w
		end
	end
	local data2 = buffer.create(used)
	buffer.copy(data2, 0, data, 0, used)
	return { pictures = pictures, data = data2, moving = moving, still = fixed, halves = halves }
end

local opened: { [string]: Move } = {}
-- Unpacking takes about a millisecond. Open what a fight needs before it starts: read.openAll.
function read.open(name: string): Move
	local move = opened[name]
	if move then return move end
	local about = (index.moves :: any)[name]
	if not about then error(`no move called {name}`) end
	local made: any = { name = name, length = about.length, loop = about.loop }
	for i, text in about.load() do made[i] = unpack(text) end
	opened[name] = made
	return made
end

-- wait: called now and then, so that it can be spread over several frames (task.wait).
function read.openAll(wait: (() -> ())?)
	local n = 0
	for name in index.moves do
		read.open(name)
		n += 1
		if wait and n % 8 == 0 then wait() end
	end
end

-- ---- Playing ----
-- A mirrored turn: the other side's bone, with y and z the other way.
local function mirrored(pose: Pose)
	for i = 1, RIGHT * 4 - 7, 4 do pose[i + 1], pose[i + 2] = -pose[i + 1], -pose[i + 2] end
	local far = SIDE * 4
	for i = RIGHT * 4 - 3, LEFT * 4 - 7, 4 do
		local j = i + far
		pose[i], pose[j] = pose[j], pose[i]
		pose[i + 1], pose[j + 1] = -pose[j + 1], -pose[i + 1]
		pose[i + 2], pose[j + 2] = -pose[j + 2], -pose[i + 2]
		pose[i + 3], pose[j + 3] = pose[j + 3], pose[i + 3]
	end
	pose[HX] = -pose[HX]
end
read.mirror = mirrored

-- Elbows and knees turn half as far as the bone after them.
local function halfway(pose: Pose, bone: number)
	local i = bone * 4 - 7
	local x, y, z, w = pose[i], pose[i + 1], pose[i + 2], pose[i + 3]
	if w < 0 then x, y, z, w = -x, -y, -z, -w end
	w += 1
	local long = 1 / math.sqrt(x * x + y * y + z * z + w * w)
	pose[i + 4], pose[i + 5], pose[i + 6], pose[i + 7] = x * long, y * long, z * long, w * long
end

-- The pose of a move at t, in seconds (or whatever its clock is). Loops go round; the rest hold their last moment.
function read.sample(move: Move, person: number, t: number, pose: Pose, mirror: boolean?)
	local side, u = move[person], t / move.length
	if move.loop then u -= math.floor(u) else u = math.clamp(u, 0, 1) end
	table.move(side.still, 1, MAGAZINE, 1, pose)
	local data, now = side.data, u * side.pictures
	for _, track in side.moving do
		-- The last moment that isn't later than now.
		local low, high, from = 0, track.used - 2, track.from
		while low < high do
			local mid = (low + high + 1) // 2
			if buffer.readf32(data, from + mid * 20) <= now then low = mid else high = mid - 1 end
		end
		local at = from + low * 20
		local t0 = buffer.readf32(data, at)
		local k = math.clamp((now - t0) / (buffer.readf32(data, at + 20) - t0), 0, 1)
		local x, kind = buffer.readf32(data, at + 4), track.kind
		x += (buffer.readf32(data, at + 24) - x) * k
		if kind == AMOUNT then pose[MAGAZINE] = x; continue end
		local y, z = buffer.readf32(data, at + 8), buffer.readf32(data, at + 12)
		y += (buffer.readf32(data, at + 28) - y) * k
		z += (buffer.readf32(data, at + 32) - z) * k
		if kind == PLACE then pose[HX], pose[HY], pose[HZ] = x, y, z; continue end
		local w = buffer.readf32(data, at + 16)
		w += (buffer.readf32(data, at + 36) - w) * k
		local long, i = 1 / math.sqrt(x * x + y * y + z * z + w * w), track.bone * 4 - 3
		pose[i], pose[i + 1], pose[i + 2], pose[i + 3] = x * long, y * long, z * long, w * long
	end
	for _, bone in side.halves do halfway(pose, bone) end
	if mirror then mirrored(pose) end
end

-- ---- Mixing poses ----
-- Turns bones first to last of `out` into what lies k of the way from a to b, the short way round.
local function mix(a: Pose, b: Pose, k: number, out: Pose, first: number, last: number)
	for i = first * 4 - 3, last * 4 - 3, 4 do
		local ax, ay, az, aw, bx, by, bz, bw = a[i], a[i + 1], a[i + 2], a[i + 3], b[i], b[i + 1], b[i + 2], b[i + 3]
		if ax * bx + ay * by + az * bz + aw * bw < 0 then bx, by, bz, bw = -bx, -by, -bz, -bw end
		ax += (bx - ax) * k; ay += (by - ay) * k; az += (bz - az) * k; aw += (bw - aw) * k
		local long = 1 / math.sqrt(ax * ax + ay * ay + az * az + aw * aw)
		out[i], out[i + 1], out[i + 2], out[i + 3] = ax * long, ay * long, az * long, aw * long
	end
end

-- k: 0 is all a, 1 is all b. out may be a or b.
function read.blend(a: Pose, b: Pose, k: number, out: Pose)
	mix(a, b, k, out, 1, COUNT)
	for i = HX, MAGAZINE do out[i] = a[i] + (b[i] - a[i]) * k end
end

-- Head and arms of b on the body of a. For covering up (the cover_ moves).
function read.arms(a: Pose, b: Pose, k: number, out: Pose)
	if out ~= a then read.copy(a, out) end
	mix(a, b, k, out, 4, 5)
	mix(a, b, k, out, RIGHT, RIGHT + ARM - 1)
	mix(a, b, k, out, LEFT, LEFT + ARM - 1)
end

-- Turn by turn: a then b, both as x, y, z, w.
local function times(ax: number, ay: number, az: number, aw: number, bx: number, by: number, bz: number, bw: number): (number, number, number, number)
	return aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz
end
read.times = times

local upper: Pose = read.pose()
-- The legs of `base` with the upper body of `top`, chest and head pointing where `top` has them. k: how much.
-- For aiming, reloading and punching while the legs run.
function read.layer(base: Pose, top: Pose, k: number, out: Pose)
	read.copy(top, upper)
	-- The chest as the top move has it, seen from the root.
	local x, y, z, w = times(top[1], top[2], top[3], top[4], top[5], top[6], top[7], top[8])
	x, y, z, w = times(x, y, z, w, top[9], top[10], top[11], top[12])
	local hx, hy, hz, hw = base[1], base[2], base[3], base[4]
	if x * hx + y * hy + z * hz + w * hw < 0 then x, y, z, w = -x, -y, -z, -w end
	-- The spine is a little less than halfway between hips and chest.
	local sx, sy, sz, sw = hx + (x - hx) * 0.45, hy + (y - hy) * 0.45, hz + (z - hz) * 0.45, hw + (w - hw) * 0.45
	local long = 1 / math.sqrt(sx * sx + sy * sy + sz * sz + sw * sw)
	sx *= long; sy *= long; sz *= long; sw *= long
	upper[5], upper[6], upper[7], upper[8] = times(-hx, -hy, -hz, hw, sx, sy, sz, sw)
	upper[9], upper[10], upper[11], upper[12] = times(-sx, -sy, -sz, sw, x, y, z, w)
	if out ~= base then read.copy(base, out) end
	mix(base, upper, k, out, 2, RIGHT + ARM - 1)
	mix(base, upper, k, out, LEFT, LEFT + ARM - 1)
	out[MAGAZINE] = base[MAGAZINE] + (top[MAGAZINE] - base[MAGAZINE]) * k
end

local first: Pose, now: Pose = read.pose(), read.pose()
-- Adds what a move has changed at t, `amount` times, compared with its moment `from` (0 when left out).
-- For the moves marked `adds` (hits, blocked hits, parries; a shot counts from its end) and for looking up and
-- down (from = 1.45, level). legs: how much of it hips and legs take part in, 1 when left out, 0 while running.
function read.add(pose: Pose, move: Move, t: number, amount: number, legs: number?, from: number?)
	if math.abs(amount) < 1e-3 then return end
	local low = legs or 1
	read.sample(move, 1, from or 0, first)
	read.sample(move, 1, t, now)
	for bone = 1, COUNT do
		local k = if bone == 1 or (bone >= RIGHT + ARM and bone < LEFT) or bone >= LEFT + ARM then amount * low else amount
		if k == 0 then continue end
		local i = bone * 4 - 3
		local x, y, z, w = times(-first[i], -first[i + 1], -first[i + 2], first[i + 3], now[i], now[i + 1], now[i + 2], now[i + 3])
		if w < 0 then x, y, z, w = -x, -y, -z, -w end
		x *= k; y *= k; z *= k; w = 1 + (w - 1) * math.abs(k)
		x, y, z, w = times(pose[i], pose[i + 1], pose[i + 2], pose[i + 3], x, y, z, w)
		local long = 1 / math.sqrt(x * x + y * y + z * z + w * w)
		pose[i], pose[i + 1], pose[i + 2], pose[i + 3] = x * long, y * long, z * long, w * long
	end
	if low > 0 then for i = HX, HZ do pose[i] += (now[i] - first[i]) * amount * low end end
end

-- ---- From one move into the next ----
-- Remembers how a fighter looks now. The hips are kept in the world, because the root may jump.
-- into: a pose of its own, made once with read.pose().
function read.keep(pose: Pose, x: number, y: number, z: number, yaw: number, into: Pose)
	read.copy(pose, into)
	local s, c = math.sin(yaw / 2), math.cos(yaw / 2)
	into[1], into[2], into[3], into[4] = times(0, s, 0, c, pose[1], pose[2], pose[3], pose[4])
	local S, C, hx, hz = math.sin(yaw), math.cos(yaw), pose[HX], pose[HZ]
	into[HX], into[HY], into[HZ] = x + C * hx + S * hz, y + pose[HY], z - S * hx + C * hz
end

local was: Pose = read.pose()
-- Melts from the kept pose into `pose`, in place. u: seconds since read.keep / melt time of the new move, up to 1.
function read.melt(kept: Pose, pose: Pose, x: number, y: number, z: number, yaw: number, u: number)
	if u >= 1 then return end
	read.copy(kept, was)
	local s, c = math.sin(-yaw / 2), math.cos(-yaw / 2)
	was[1], was[2], was[3], was[4] = times(0, s, 0, c, kept[1], kept[2], kept[3], kept[4])
	local S, C, hx, hz = math.sin(yaw), math.cos(yaw), kept[HX] - x, kept[HZ] - z
	was[HX], was[HY], was[HZ] = C * hx - S * hz, kept[HY] - y, S * hx + C * hz
	local magazine = pose[MAGAZINE]
	read.blend(was, pose, u * u * (3 - 2 * u), pose)
	pose[MAGAZINE] = magazine
end

-- ---- Live, on top of a move: nothing of this can be recorded ----
-- [lean, tip, roll about the body's own length], as the wrestling poses count them.
local function lean(x: number, z: number, roll: number): (number, number, number, number)
	local a, b, c, d, e, f = math.sin(x / 2), math.cos(x / 2), math.sin(z / 2), math.cos(z / 2), math.sin(roll / 2), math.cos(roll / 2)
	local qx, qy, qz, qw = times(a, 0, 0, b, 0, 0, c, d)
	return times(qx, qy, qz, qw, 0, e, 0, f)
end
-- Someone in pain: bridging, twisting away, shaking the head, never twice in the same rhythm.
-- k: how badly, 0 to about 1.3. t: seconds on any clock that keeps running.
function read.writhe(pose: Pose, k: number, t: number)
	if k < 0.01 then return end
	local sin = math.sin
	local up, shake = math.max(0, sin(t * 7.1) + 0.35 * sin(t * 11.7)), sin(t * 43) * 0.018 * k
	pose[HX] += k * 0.03 * sin(t * 8.3); pose[HY] += k * 0.075 * up
	local hx, hy, hz, hw = pose[1], pose[2], pose[3], pose[4]
	local sx, sy, sz, sw = times(hx, hy, hz, hw, pose[5], pose[6], pose[7], pose[8])
	local cx, cy, cz, cw = times(sx, sy, sz, sw, pose[9], pose[10], pose[11], pose[12])
	local nx, ny, nz, nw = times(hx, hy, hz, hw, lean(k * 0.1 * up, k * 0.07 * sin(t * 5.9), k * 0.14 * sin(t * 8.3)))
	local mx, my, mz, mw = times(cx, cy, cz, cw, lean(-k * 0.1 * math.max(0, sin(t * 6.3 + 1)) + shake, k * 0.06 * sin(t * 5.9), k * 0.1 * sin(t * 8.3 + 0.6)))
	-- The spine stays halfway, the legs keep pointing where they did.
	if nx * mx + ny * my + nz * mz + nw * mw < 0 then mx, my, mz, mw = -mx, -my, -mz, -mw end
	sx, sy, sz, sw = nx + mx, ny + my, nz + mz, nw + mw
	local long = 1 / math.sqrt(sx * sx + sy * sy + sz * sz + sw * sw)
	sx *= long; sy *= long; sz *= long; sw *= long
	pose[1], pose[2], pose[3], pose[4] = nx, ny, nz, nw
	pose[5], pose[6], pose[7], pose[8] = times(-nx, -ny, -nz, nw, sx, sy, sz, sw)
	pose[9], pose[10], pose[11], pose[12] = times(-sx, -sy, -sz, sw, mx, my, mz, mw)
	local bx, by, bz, bw = times(-nx, -ny, -nz, nw, hx, hy, hz, hw)
	for bone = RIGHT + ARM, LEFT + ARM, SIDE do
		local i = bone * 4 - 3
		pose[i], pose[i + 1], pose[i + 2], pose[i + 3] = times(bx, by, bz, bw, pose[i], pose[i + 1], pose[i + 2], pose[i + 3])
	end
	local yaw = k * 0.5 * sin(t * 9.7)
	local tx, ty, tz, tw = times(0, math.sin(yaw / 2), 0, math.cos(yaw / 2), lean(k * 0.22 * sin(t * 6.3) + shake * 2, 0, 0))
	pose[17], pose[18], pose[19], pose[20] = times(pose[17], pose[18], pose[19], pose[20], tx, ty, tz, tw)
end

return read
