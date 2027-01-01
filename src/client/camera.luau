-- One camera between the eye (gun up) and over the shoulder (empty hands), as in the web game.
-- Everything is counted in metres with -Z forward; only the end is in studs.
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local STUDS = require(Shared.units).STUDS
local arena = require(Shared.sim.world.arena)
local collision = require(Shared.sim.world.collision)
local measure = require(Shared.sim.fighter.measure)
local gunSpec = require(Shared.sim.combat.gunSpec)
local aiming = require(Shared.sim.combat.aiming)

local C, T, M = Config.camera, Config.camera.thirdPerson, Config.movement
local RAD = math.pi / 180

local function ease(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end
local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end
local function turn(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

local camera = {
	talking = false, -- hands down, but already the picture of a fist fight
	distance = 0, -- from the eye, in metres: used to hide your own body up close
	zoom = 1, -- how far the sights zoom in right now
	turnBy = 0, -- how much the view turned by itself this frame to keep facing them
	third = 0, -- 0 through your eyes, 1 over the shoulder
	pull = 1, dip = 0, dipVel = 0, step = 0, tilt = 0, wide = 0, bob = 0, side = 0, duel = 0,
	punch = 0, floor = 0, orbit = 0, grip = 0, close = 0, shake = 0, time = 0,
	bearing = nil :: number?,
}

-- Putting the gun away as the camera sees it. A gun with `holsterHold` goes first.
function camera.outOfHands(p): number
	local hold = if p.weapon and not p.bare then (gunSpec(p.weapon.id) :: any).holsterHold or 0 else 0
	return math.max(0, (p.holsterBlend - hold) / (1 - hold))
end

function camera.reset()
	for _, k in { "close", "floor", "side", "orbit", "grip", "shake", "duel", "punch" } do (camera :: any)[k] = 0 end
	camera.bearing = nil
end

local function knock(s: number) camera.shake = math.min(1, camera.shake + s) end
local function push(s: number) camera.punch = math.min(1, camera.punch + s) end

-- Answers what happens to `me`, the id of the fighter you play.
function camera.handle(e, me: string)
	local mine, byMe = e.id == me, e.by == me
	if e.type == "land" and mine then camera.dipVel -= math.min(9, e.impact) * 0.24 * C.landingDip
	elseif e.type == "jump" and mine then camera.dipVel -= 0.35 * C.landingDip
	elseif e.type == "stepUp" and mine then camera.step -= e.rise
	elseif e.type == "turned" and mine then camera.orbit -= e.by
	elseif (e.type == "slam" or e.type == "sprawl") and (mine or byMe) then knock(if e.type == "slam" then 1 else 0.35)
	elseif e.type == "break" then knock(if e.breaks == "out" then 0.2 else 1)
	elseif e.type == "wrench" then knock(0.25)
	elseif (e.type == "healthHit" or e.type == "shieldHit" or e.type == "shieldBreak" or e.type == "blocked") and (e.punch or e.kick or e.strike) then
		if byMe then push(if e.type == "blocked" then 0.3 else 0.7) elseif mine then knock(if e.type == "blocked" then 0.2 else 0.5) end
	elseif e.type == "knockdown" and (mine or byMe) then knock(0.8) end
end

-- Hands up and close to someone: they stay in front of you while you circle. The mouse still wins.
local function boxing(dt: number, p, foe, pos, yaw: number)
	local busy = not foe or foe.down or p.grapple or p.down or p.rising > 0 or not (p.fists.up > 0 or camera.talking)
	camera.duel += ((if busy then 0 else 1) - camera.duel) * ease(5, dt)
	camera.turnBy = 0
	if busy then camera.bearing = nil return end
	local dx, dz = foe.pos.x - pos.x, foe.pos.z - pos.z
	local far, to = math.sqrt(dx * dx + dz * dz), math.atan2(-dx, -dz)
	local off = turn(to - yaw)
	if camera.bearing and far < 2.8 and far > 0.3 and math.abs(off) < 1 then
		local moved = turn(to - camera.bearing :: number)
		if math.abs(moved) < 0.3 then
			camera.turnBy = moved * 0.85 + (if p.fists.punch >= 0 and math.abs(off) < 0.6 then off * ease(1.8, dt) else 0)
		end
	end
	camera.bearing = to
end

-- p: your fighter; pos: where it is this frame; phase: of the walk, two pi a pair of steps.
function camera.update(dt: number, p, foe, pos, yaw: number, pitch: number, phase: number)
	local t = smooth(math.clamp(camera.outOfHands(p), 0, 1))
	camera.third = t
	local left = math.min(dt, 0.1)
	while left > 0 do
		local h = math.min(left, 0.004)
		camera.dipVel += (-190 * camera.dip - 22 * camera.dipVel) * h
		camera.dip += camera.dipVel * h
		left -= 0.004
	end
	camera.step *= math.exp(-16 * dt)
	camera.close += ((if p.grapple or p.down or p.rising > 0 then 1 else 0) - camera.close) * ease(5, dt)
	local g = p.grapple
	local spin = 0
	if g and g.move == "seoi" and g.b == p then
		local began = g.began or 0
		spin = smooth(math.clamp((g.clock - began) / (1.9 - began), 0, 1)) * math.pi
	end
	camera.orbit = if spin ~= 0 then spin else camera.orbit * math.exp(-10 * dt)
	yaw += camera.orbit
	local act = g and g.ground and g.ground.act
	local down = act and act.kind ~= "stand" and act.kind ~= "off"
	local far = if not down then 0 elseif act.kind == "suplex" then (if act.t < 0.75 then 0.4 else 1.7) else 1
	camera.floor += (far - camera.floor) * ease(4, dt)
	local mineAct = if g and g.a == p then act else nil
	local hold = if not mineAct then 0 elseif mineAct.kind == "snap" then 1.15 elseif mineAct.kind == "hold" then 0.25 + (mineAct.strain or 0) * 0.6 else 0
	camera.grip += (hold - camera.grip) * ease(5, dt)
	camera.side += ((if (p.fists.up > 0 or camera.talking) and not g then 1 else 0) - camera.side) * ease(6, dt)
	boxing(dt, p, foe, pos, yaw)
	camera.shake *= math.exp(-9 * dt)
	camera.punch *= math.exp(-11 * dt)
	camera.time += dt
	local jolt = math.sin(camera.time * 95) * 0.035 * camera.shake * t

	local speed = measure.speedOf(p)
	local sideways = (p.vel.x * math.cos(yaw) - p.vel.z * math.sin(yaw)) / M.runSpeed
	local lean = (if p.sliding then 2.2 else -sideways * C.strafeTilt) * RAD * (1 - t)
	camera.tilt += (lean - camera.tilt) * ease(20, dt)
	camera.wide += (math.clamp((speed - M.runSpeed) / (M.sprintSpeed - M.runSpeed), 0, 1) - camera.wide) * ease(9, dt)
	local walking = if p.grounded and not p.sliding then math.min(1.2, speed / M.runSpeed) else 0
	camera.bob += (walking - camera.bob) * ease(10, dt)
	local bob = camera.bob * C.headBob * (1 - t) * (1 - p.aim * 0.85)
	local sway = math.sin(phase) * 0.012 * bob

	local look = pitch - (camera.close * 0.17 + camera.floor * 0.3) * t - (1 - math.cos(phase * 2)) * 0.0011 * bob
	local heading = yaw + (camera.side * 0.34 + camera.duel * 0.3 + camera.close * 0.5) * t
	local roll = camera.tilt - math.sin(phase) * 0.0022 * bob
	local eye = Vector3.new(
		pos.x + math.cos(yaw) * sway,
		pos.y + measure.eyeHeight(p) - camera.close * 0.5 * t + jolt + camera.dip + camera.step - (1 - math.cos(phase * 2)) * 0.014 * bob,
		pos.z - math.sin(yaw) * sway
	)
	local turned = CFrame.fromEulerAnglesYXZ(look, heading, roll)
	local offset = Vector3.new(
		T.right * (1 - camera.floor * 0.75) + camera.side * 0.1,
		T.up + camera.close * 0.35 + camera.side * 0.12 - camera.floor * 0.15,
		T.back - camera.close * 0.2 - camera.side * 0.6 + camera.duel * 0.35 - camera.punch * 0.16 + camera.floor * 0.3
	) * t * (1 - camera.grip * 0.22)
	local want = offset.Magnitude
	local at = eye
	camera.distance = 0
	if want > 0.001 then
		local dir = turned:VectorToWorldSpace(offset / want)
		local hit = collision.rayWorld(eye, dir, (arena.current :: any).cameraBoxes or arena.current.boxes, want + 0.25)
		local free = if hit then math.max(0, hit.dist - 0.25) / want else 1
		camera.pull = math.min(free, camera.pull + dt * 3) -- in at once when blocked, out slowly
		camera.distance = want * camera.pull
		at = eye + dir * camera.distance
	else
		camera.pull = 1
	end
	if camera.floor > 0.01 and g then -- on the ground: both of them in the picture
		local k = math.min(1, camera.floor) * t
		local x, y, z = (g.a.pos.x + g.b.pos.x) / 2 - at.X, (g.a.pos.y + g.b.pos.y) / 2 + 0.45 - at.Y, (g.a.pos.z + g.b.pos.z) / 2 - at.Z
		local far = math.max(0.01, math.sqrt(x * x + z * z))
		heading += math.clamp(turn(math.atan2(-x, -z) - 0.12 - heading), -0.5, 0.5) * 0.85 * k
		look += math.clamp(math.atan2(y, far) + 0.1 - look, -0.5, 0.5) * 0.85 * k
	end
	look -= 0.19 * camera.duel * t
	heading += 0.13 * camera.duel * t
	local spec = if p.weapon then gunSpec(p.weapon.id) :: any else nil
	camera.zoom = if spec then 1 + (spec.aimZoom - 1) * (if spec.scope then aiming.scopeBlend(p.aim) else smooth(p.aim)) else 1
	local wide = C.fov + (C.thirdPersonFov - C.fov) * t + camera.wide * C.sprintFov - camera.grip * 9 - (camera.punch * 1.6 + camera.duel * 12) * t
	local cam = Workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 2 * math.atan(math.tan(wide * RAD / 2) / camera.zoom) / RAD
	cam.CFrame = CFrame.new(at * STUDS) * CFrame.fromEulerAnglesYXZ(look, heading, roll)
	return cam.CFrame
end

return camera
