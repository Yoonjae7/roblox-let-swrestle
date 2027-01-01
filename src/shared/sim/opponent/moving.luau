-- Getting about with W, A, S and D: along a path, round someone, out of a corner.
local paths = require("./paths")

local moving = {}

function moving.createLegs()
	return { goal = nil, path = nil, age = 9, side = 1, sideFor = 0, stuck = 0, went = 0, shove = 0, shoveX = 0, shoveZ = 0, jams = 0 } :: any
end

local function length(x: number, z: number): number
	return math.sqrt(x * x + z * z)
end

-- Presses the keys that point most nearly along (x, z). Eight directions, like a keyboard.
function moving.press(cmd, yaw: number, x: number, z: number)
	local len = length(x, z)
	if len < 0.01 then return end
	local sin, cos = math.sin(yaw), math.cos(yaw)
	local f, r = (-sin * x - cos * z) / len, (cos * x - sin * z) / len
	cmd.forward = if math.abs(f) > 0.38 then math.sign(f) else 0
	cmd.right = if math.abs(r) > 0.38 then math.sign(r) else 0
end
local press = moving.press

-- Which way to go for `goal`, as a direction, or nil when there.
function moving.wayTo(mind, me, goal, dt: number, near: number)
	local L = mind.legs
	L.age += dt
	if length(goal.x - me.pos.x, goal.z - me.pos.z) < near then
		L.path = nil
		return nil
	end
	local moved = not L.goal or length(goal.x - L.goal.x, goal.z - L.goal.z) > 1.2
	if not L.path or L.age > 1.6 or (moved and L.age > 0.3) then
		L.path, L.goal, L.age = paths.findPath(me.pos, goal), { x = goal.x, z = goal.z }, 0
	end
	while #L.path > 1 and (length(L.path[1].x - me.pos.x, L.path[1].z - me.pos.z) < 0.35 or paths.straight(me.pos, L.path[2])) do
		table.remove(L.path, 1)
	end
	local next = L.path[1]
	if not next then return nil end
	local x, z = next.x - me.pos.x, next.z - me.pos.z
	local far = length(x, z)
	if #L.path == 1 and far < 0.3 then
		L.path, L.age = nil, 9
		return nil
	end
	return { x = x / far, z = z / far }
end

-- Pushing but going nowhere: step aside, hop, and look for another way.
function moving.unstick(mind, me, cmd, dt: number)
	local L = mind.legs
	local trying = (cmd.forward ~= 0 or cmd.right ~= 0) and not me.tackle and me.fists.punch < 0
	if L.shove > 0 then
		L.shove -= dt
		press(cmd, cmd.yaw, L.shoveX, L.shoveZ)
		return
	end
	if not trying then
		L.stuck, L.went = 0, 0
		return
	end
	L.stuck += dt
	L.went += length(me.pos.x - me.prevPos.x, me.pos.z - me.prevPos.z) -- how far the feet really took it
	if L.stuck < 0.6 then return end
	local went = L.went
	L.stuck, L.went = 0, 0
	if went > 0.45 then return end
	L.jams += 1
	L.path, L.age, L.side, L.sideFor = nil, 9, -L.side, 0.5
	local a = mind.rng() * math.pi * 2
	L.shoveX, L.shoveZ, L.shove = math.cos(a), math.sin(a), 0.35
	cmd.jump = true
end

-- Side-stepping round a point while keeping the distance within `range`. times: seconds before it changes sides.
function moving.circle(mind, me, to, range, times, dt: number)
	local L, rng, least, most = mind.legs, mind.rng, range[1], range[2]
	local dx, dz = to.x - me.pos.x, to.z - me.pos.z
	local far = length(dx, dz)
	if far == 0 then far = 1 end
	local x, z = dx / far, dz / far
	L.sideFor -= dt
	if L.sideFor <= 0 then
		if rng() < 0.62 then L.side = -L.side end
		L.sideFor = times[1] + rng() * (times[2] - times[1])
	end
	local function room(side) return paths.walkable(me.pos.x - z * side, me.pos.z + x * side) end
	local inward = if far > most then 1 elseif far < least then -0.9 else 0
	if not room(L.side) then
		if room(-L.side) then
			L.side, L.sideFor = -L.side, times[2]
		elseif inward == 0 then -- boxed in on both sides: out the front or the back
			inward = if paths.walkable(me.pos.x + x, me.pos.z + z) then 1 else -1
		end
	end
	if inward < 0 and not paths.walkable(me.pos.x - x, me.pos.z - z) then inward = 0 end
	return { x = -z * L.side + x * inward, z = x * L.side + z * inward }
end

return moving
