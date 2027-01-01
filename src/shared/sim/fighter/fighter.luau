-- One fighter: everything about them, and what they do in a step.
local Config = require("../../Config")
local gunSpec = require("../combat/gunSpec")
local hands = require("../combat/hands")
local weaponState = require("../combat/weaponState")
local measure = require("./measure")
local movement = require("./movement")

local fighter = { speedOf = measure.speedOf, eyeHeight = measure.eyeHeight, emptyCommand = measure.emptyCommand }

-- Not there until they are needed: weapon, broken, near, tackle, grapple, root.
function fighter.createFighter(id: string, spawn, loadout: { string }?)
	local guns = {}
	for _, gun in loadout or {} do table.insert(guns, weaponState(gun)) end
	local armed, y = #guns > 0, spawn.y or 0
	return {
		id = id, spawn = spawn,
		pos = { x = spawn.x, y = y, z = spawn.z },
		prevPos = { x = spawn.x, y = y, z = spawn.z },
		vel = { x = 0, y = 0, z = 0 },
		grounded = true, airSpeed = 0, ledgeTime = 0, jumpBuffer = 0,
		crouch = 0, crouchHeld = false, -- crouch blends 0 to 1
		momentum = false, -- built only by sprinting; needed to slide
		sliding = false, boostWait = 0, wantSlide = false,
		yaw = spawn.yaw, pitch = 0, bodyYaw = spawn.yaw,
		recoil = { pitch = 0, yaw = 0 },
		aim = 0, -- 0 = hip, 1 = looking down the sights
		shield = Config.fighter.shield, health = Config.fighter.health,
		down = false, downTime = 0, broken = nil, -- broken: { arm, at } until they come back
		stamina = Config.stamina.max, staminaDelay = 0, exhausted = false, sprinting = false,
		guns = guns, weapon = guns[1], -- carried guns, and the one in hand
		spare = table.clone(Config.carry.spare), near = nil, -- spare bullets by ammo type; what E would pick up
		swap = 0, swapTo = -1, -- changing guns: 0 = up, 1 = fully lowered; swapTo counts from 0
		holstered = not armed,
		holsterBlend = if armed then 0 else 1, -- 0 = gun up, 1 = empty-handed
		bare = false, -- nothing in the hands at all: the gun was thrown away
		fists = hands.createFists(),
		tackle = nil, grapple = nil, root = nil, rising = 0, -- diving; tied up with someone; getting up
		surface = "asphalt",
		stride = 0, -- steps taken; footsteps, legs, view and gun all move to this
	} :: any
end

-- Moves between gun up and empty-handed.
function fighter.blendHolster(f, dt: number)
	local own = if f.weapon and not f.bare then gunSpec(f.weapon.id).holsterTime else nil -- a heavy gun takes longer
	local rate = dt / (own or Config.camera.switchTime)
	f.holsterBlend = if f.holstered then math.min(1, f.holsterBlend + rate) else math.max(0, f.holsterBlend - rate)
end

local function stepHolster(f, cmd, dt, emit)
	if cmd.toggleHolster and f.weapon then
		f.holstered = not f.holstered
		f.weapon.reloading, f.weapon.inspecting = 0, 0
		f.swapTo = -1
		emit({ type = if f.holstered then "holster" else "draw", id = f.id })
	end
	if not f.holstered then f.bare = false end
	fighter.blendHolster(f, dt)
end

local function stepBodyTurn(f, dt)
	local diff = (f.fists.face or f.yaw) - f.bodyYaw -- hands up: squared up to whoever is in front
	diff = math.atan2(math.sin(diff), math.cos(diff))
	local most = math.rad(Config.movement.bodyTurnSpeed) * dt
	-- With the gun up the body follows the aim exactly.
	f.bodyYaw += if f.holsterBlend < 1 then diff else math.max(-most, math.min(most, diff))
end

function fighter.stepFighter(f, cmd, dt: number, others, emit)
	f.prevPos.x, f.prevPos.y, f.prevPos.z = f.pos.x, f.pos.y, f.pos.z
	if f.down then
		f.downTime += dt
		f.vel.x, f.vel.z = 0, 0
		f.holstered = true
		fighter.blendHolster(f, dt)
		return
	end
	f.yaw, f.pitch = cmd.yaw, cmd.pitch
	if f.rising > 0 then
		f.rising -= dt
		f.vel.x, f.vel.z = 0, 0
		fighter.blendHolster(f, dt)
		return
	end
	stepHolster(f, cmd, dt, emit)
	movement.stepMovement(f, cmd, dt, others, emit)
	stepBodyTurn(f, dt)
end

return fighter
