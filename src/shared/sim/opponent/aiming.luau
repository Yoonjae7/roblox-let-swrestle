-- Turning like a person with a mouse: quick toward where it wants to look, then
-- settling, never perfectly still, and always a little behind.
local aiming = {}

function aiming.wrap(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end
local wrap = aiming.wrap

function aiming.yawTo(from, to): number
	return math.atan2(-(to.x - from.x), -(to.z - from.z))
end

function aiming.createAim(yaw: number)
	return { yaw = yaw, pitch = 0, wx = 0, wy = 0, steady = 0, off = 9 }
end

local function turn(a, yaw, pitch, A, dt)
	local k, most = 1 - math.exp(-A.snap * dt), math.rad(A.turn) * dt
	a.yaw += math.clamp(wrap(yaw - a.yaw) * k, -most, most)
	a.pitch += math.clamp((math.clamp(pitch, -1.3, 1.3) - a.pitch) * k, -most, most)
end

-- Turn toward a point in the world. eye: height of the eyes. careful: settle the sights.
-- sideways: how much they move across. Returns how far off it feels, in radians.
function aiming.lookAt(mind, me, to, eye: number, dt: number, careful: boolean?, sideways: number?): number
	local A, a, rng = mind.skill.aim, mind.aim, mind.rng
	local dx, dz = to.x - me.pos.x, to.z - me.pos.z
	local far = math.max(0.5, math.sqrt(dx * dx + dz * dz))
	local yaw, pitch = aiming.yawTo(me.pos, to), math.atan2(to.y - me.pos.y - eye, far)
	-- The hand is never still: the wobble drifts, grows when either of you moves, and shrinks the longer it aims.
	a.steady = if careful then math.min(3, a.steady + dt) else 0
	local size = if careful then A.wobble * (1 + A.moving * (sideways or 0)) * (0.55 + 1.6 * math.exp(-a.steady * A.settle)) else 1.2
	local k = 1 - math.exp(-dt * 5)
	local kick = math.rad(math.sqrt(1 - (1 - k) ^ 2) * size) * 1.2
	a.wx += -a.wx * k + (rng() * 2 - 1) * kick
	a.wy += -a.wy * k + (rng() * 2 - 1) * kick * 0.6
	turn(a, yaw + a.wx - me.recoil.yaw * A.recoil, pitch + a.wy - me.recoil.pitch * A.recoil, A, dt)
	local offYaw, offPitch = wrap(a.yaw - yaw), a.pitch - pitch
	a.off = math.sqrt(offYaw * offYaw + offPitch * offPitch)
	return a.off
end

-- Turn to face a direction along the floor.
function aiming.face(mind, yaw: number, dt: number)
	mind.aim.steady = 0
	turn(mind.aim, yaw, 0, mind.skill.aim, dt)
end

return aiming
