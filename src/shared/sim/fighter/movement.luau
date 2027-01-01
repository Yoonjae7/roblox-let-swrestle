-- Running, sprinting, jumping, crouching and sliding.
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")
local gunSpec = require("../combat/gunSpec")
local measure = require("./measure")

local speedOf = measure.speedOf
local movement = { speedOf = speedOf }

-- Where the keys point, in world space. Forward is -Z at yaw 0.
local function wishDirection(f, cmd)
	local ahead, side = cmd.forward, cmd.right
	local len = math.sqrt(ahead * ahead + side * side)
	if len > 1 then
		ahead /= len
		side /= len
	end
	local sin, cos = math.sin(f.yaw), math.cos(f.yaw)
	return { x = -sin * ahead + cos * side, z = -cos * ahead - sin * side, moving = len > 0, forward = ahead > 0 }
end

local function approach(vel, tx, tz, amount)
	local dx, dz = tx - vel.x, tz - vel.z
	local gap = math.sqrt(dx * dx + dz * dz)
	if gap <= amount then
		vel.x, vel.z = tx, tz
	else
		vel.x += dx / gap * amount
		vel.z += dz / gap * amount
	end
end

local function stepSprint(f, cmd, dt)
	local S = Config.stamina
	if f.exhausted and f.stamina >= S.restartAt then f.exhausted = false end
	-- Shooting or aiming drops you out of a sprint, so the gun always answers.
	local w = if f.holstered then nil else f.weapon
	local shooting = w and (cmd.fire or cmd.aim or w.click > 0 or w.sinceShot < Config.movement.shootingSlowTime)
	local hands = f.fists
	local busy = hands.punch >= 0 or hands.block > 0 or hands.stun > 0
		or (f.weapon and f.weapon.reloading > 0) or (w and w.needsBolt)
	f.sprinting = if cmd.sprint and cmd.forward > 0.5 and not cmd.crouch and not shooting and not f.exhausted and not busy then true else false
	if f.sprinting then
		f.stamina = math.max(0, f.stamina - S.sprintDrain * dt)
		f.staminaDelay = S.regenDelay
		if f.stamina == 0 then f.exhausted = true end
	else
		f.staminaDelay -= dt
		if f.staminaDelay <= 0 then f.stamina = math.min(S.max, f.stamina + S.regen * dt) end
	end
end

local function stepCrouchAndSlide(f, cmd, dt, emit)
	local M = Config.movement
	-- Pressing crouch in the air is remembered, so you can land into a slide.
	f.wantSlide = cmd.crouch and (f.wantSlide or not f.crouchHeld)
	f.crouchHeld = cmd.crouch
	f.boostWait -= dt

	if f.sliding then
		f.sliding = cmd.crouch and f.grounded and speedOf(f) > M.slideEndSpeed
	elseif f.wantSlide and f.grounded then
		f.wantSlide = false
		local speed = speedOf(f)
		if f.momentum and cmd.forward > 0 then
			f.sliding = true
			if f.boostWait <= 0 then
				local k = math.max(speed, math.min(M.slideMaxSpeed, speed + M.slideBoost)) / speed
				f.vel.x *= k
				f.vel.z *= k
				f.boostWait = M.slideBoostCooldown
			end
			emit({ type = "slide", id = f.id, surface = f.surface })
		end
	end
	local step = dt / M.crouchTime
	f.crouch = if cmd.crouch then math.min(1, f.crouch + step) else math.max(0, f.crouch - step)
end

local function topSpeed(f): number
	local M, hands = Config.movement, f.fists
	if f.tackle and f.tackle.diving then return Config.tackle.speed end
	if hands.block > 0 then return Config.fists.blockSpeed end
	if hands.punch >= 0 then return hands.moveSpeed or Config.fists.punchSpeed end
	if f.crouchHeld then return M.crouchSpeed end
	if f.sprinting then return M.sprintSpeed end
	if f.aim > 0 then return M.aimingSpeed end
	return if f.weapon and f.weapon.sinceShot < M.shootingSlowTime then M.shootingSpeed else M.runSpeed
end

local function moveOnGround(f, wish, dt)
	local M, surf = Config.movement, Config.surfaces[f.surface] or Config.surfaces.asphalt
	local speed = topSpeed(f)
	speed *= if f.holstered then M.emptyHandedBonus elseif f.weapon then gunSpec(f.weapon.id).moveSpeed else 1
	speed *= surf.speed * (f.fists.pace or 1) -- dazed or limping
	-- Extra speed fades instead of vanishing, so sprints, slides and jumps flow on.
	if wish.moving and f.momentum and not f.crouchHeld then
		speed = math.max(speed, speedOf(f) - M.momentumLoss / surf.speed * dt)
	end
	local brake = if f.tackle and f.tackle.flying and f.tackle.missed
		then Config.flyingTackle.skid * dt
		else (if f.momentum then M.fastBraking else M.braking) * surf.grip * dt
	if not wish.moving then
		approach(f.vel, 0, 0, brake)
		return
	end

	-- Split velocity into "where I want to go" and "drift". Drift is braked hard,
	-- which is what makes left-right switches crisp.
	local len = math.sqrt(wish.x * wish.x + wish.z * wish.z)
	local wx, wz = wish.x / len, wish.z / len
	local along = f.vel.x * wx + f.vel.z * wz
	local dx, dz = f.vel.x - wx * along, f.vel.z - wz * along
	local drift = math.sqrt(dx * dx + dz * dz)
	local keep = if drift > brake then 1 - brake / drift else 0
	if along < 0 then
		along = math.min(0, along + brake)
	else
		local step = M.acceleration * surf.grip * dt
		along += math.max(-brake, math.min(step, speed * len - along))
	end
	f.vel.x = wx * along + dx * keep
	f.vel.z = wz * along + dz * keep
end

local function slideAlong(f, wish, dt)
	local M, speed = Config.movement, speedOf(f)
	local after = math.max(0, speed - M.slideFriction * dt)
	if wish.moving then approach(f.vel, wish.x * speed, wish.z * speed, M.slideSteer * dt) end
	local now = speedOf(f)
	local k = after / (if now == 0 then 1 else now) -- steering bends the slide but never adds speed
	if k < 1 then
		f.vel.x *= k
		f.vel.z *= k
	end
end

-- You keep your momentum and can bend it, but never gain speed in the air.
local function steerInAir(f, wish, dt)
	if not wish.moving then return end
	local M = Config.movement
	local most = if wish.forward then f.airSpeed else math.min(f.airSpeed, M.runSpeed)
	local speed = math.max(most, M.runSpeed * 0.6)
	approach(f.vel, wish.x * speed, wish.z * speed, M.airAcceleration * dt)
end

local function leaveGround(f)
	local speed, most = speedOf(f), Config.movement.slideJumpSpeed
	if speed > most then
		f.vel.x *= most / speed
		f.vel.z *= most / speed
	end
	f.airSpeed = math.min(speed, most)
	f.grounded = false
end

local function groundType(f, ground): string
	return if ground.box then ground.box.material else arena.surfaceAt(f.pos.x, f.pos.z)
end

local function stepVertical(f, dt, emit)
	local M = Config.movement
	if not f.grounded then
		f.vel.y -= M.gravity * dt
		f.pos.y += f.vel.y * dt
	end
	local ground = collision.findGround(f.pos, M.radius * 0.8, arena.current.boxes, M.stepHeight)
	local above = f.pos.y - ground.height

	if f.vel.y <= 0 and above <= (if f.grounded then M.stepHeight else 0) then
		if not f.grounded then emit({ type = "land", id = f.id, impact = -f.vel.y, surface = groundType(f, ground) }) end
		if math.abs(above) > 0.02 then emit({ type = "stepUp", id = f.id, rise = -above }) end
		f.pos.y, f.vel.y, f.grounded = ground.height, 0, true
	elseif f.grounded then
		leaveGround(f) -- walked off an edge
	end
	if f.grounded then f.surface = groundType(f, ground) end
end

-- Distance covered per footstep.
local function strideLength(speed: number): number
	return 0.8 + speed * 0.16
end

local function countFootsteps(f, emit)
	if not f.grounded or f.sliding then return end
	local dx, dz = f.pos.x - f.prevPos.x, f.pos.z - f.prevPos.z
	local speed, before = speedOf(f), math.floor(f.stride + 0.5)
	f.stride += math.sqrt(dx * dx + dz * dz) / strideLength(speed)
	-- A foot lands halfway through each step, when the legs are furthest apart.
	if math.floor(f.stride + 0.5) > before then
		emit({ type = "footstep", id = f.id, surface = f.surface, speed = speed, quiet = f.crouchHeld })
	end
end

function movement.stepMovement(f, cmd, dt: number, others, emit)
	local M = Config.movement
	local wish = wishDirection(f, cmd)

	f.jumpBuffer = if cmd.jump then M.jumpBuffer else f.jumpBuffer - dt
	f.ledgeTime = if f.grounded then M.ledgeGrace else f.ledgeTime - dt
	stepSprint(f, cmd, dt)
	-- Sprinting builds momentum. It lasts, even through a jump, until you slow down.
	-- Strafing or backing up drops it, so sprint speed can't become a fast sidestep.
	local strafing = f.grounded and not f.sliding and wish.moving and not wish.forward
	f.momentum = not strafing and speedOf(f) >= M.slideNeedsSpeed and (f.momentum or f.sprinting)
	stepCrouchAndSlide(f, cmd, dt, emit)

	if f.jumpBuffer > 0 and f.ledgeTime > 0 then
		f.vel.y = math.sqrt(2 * M.gravity * M.jumpHeight)
		f.jumpBuffer, f.ledgeTime = 0, 0
		if f.grounded then leaveGround(f) end
		emit({ type = "jump", id = f.id })
	end

	if not f.grounded then
		steerInAir(f, wish, dt)
	elseif f.sliding then
		slideAlong(f, wish, dt)
	else
		moveOnGround(f, wish, dt)
	end

	f.pos.x += f.vel.x * dt
	f.pos.z += f.vel.z * dt
	for _, o in others do
		if o ~= f and not o.down and math.abs(o.pos.y - f.pos.y) < 1.8 then
			collision.resolveCircles(f.pos, f.vel, M.radius, o.pos, M.radius)
		end
	end
	collision.resolveCircle(f.pos, f.vel, M.radius, arena.current.boxes, M.stepHeight)
	stepVertical(f, dt, emit)
	countFootsteps(f, emit)
end

return movement
