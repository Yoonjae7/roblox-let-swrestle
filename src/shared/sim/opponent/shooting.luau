-- Gunfights: keep a good distance, side-step, settle the sights, fire in bursts,
-- let the gun calm down, reload where it's safe.
local gunSpec = require("../combat/gunSpec")
local eyeHeight = require("../fighter/measure").eyeHeight
local lookAt = require("./aiming").lookAt
local moving = require("./moving")
local guess = require("./senses").guess

local SCOPED_RANGE = { 12, 22 }

local shooting = {}

function shooting.createTrigger()
	return { left = 0, pause = 0.2, click = 0, ammo = -1, high = false, wait = false }
end

-- Bullets in and for a gun.
function shooting.bulletsFor(f, w): number
	return if w then w.ammo + f.spare[gunSpec(w.id).ammo] else 0
end

-- The first gun that still has bullets, counted from 0, or -1.
function shooting.bestGun(f): number
	for i, w in f.guns do
		if shooting.bulletsFor(f, w) > 0 then return i - 1 end
	end
	return -1
end

-- Gets a loaded gun in the hands. True once it is there.
function shooting.gunUp(mind, me, cmd): boolean
	local held = me.weapon and table.find(me.guns, me.weapon)
	local wanted = if held and shooting.bulletsFor(me, me.weapon) > 0 then held - 1 else shooting.bestGun(me)
	if wanted < 0 then return false end
	if me.guns[wanted + 1] ~= me.weapon then
		if mind:once("swap", 0.6) then cmd.slot = wanted end
		return false
	end
	if me.holstered then
		if mind:once("holster", 0.45) then cmd.toggleHolster = true end
		return false
	end
	return me.holsterBlend == 0 and me.swap == 0
end

-- Shoot at someone it can see.
function shooting.gunfight(mind, me, cmd, dt: number)
	local now, skill, g, rng = mind.senses.now, mind.skill, mind.trigger, mind.rng
	local A, at, ready, w = skill.aim, guess(mind), shooting.gunUp(mind, me, cmd), me.weapon
	local spec = if w then gunSpec(w.id, w.mode) else nil
	local dx, dz = at.x - me.pos.x, at.z - me.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if far == 0 then far = 1 end
	local tall = 1 - 0.32 * now.crouch
	local across = math.abs((now.vx - me.vel.x) * dz / far - (now.vz - me.vel.z) * dx / far)
	local flight = far / (if spec then spec.bulletSpeed else 230)
	local drop = 0.5 * (if spec then spec.bulletDrop else 14) * flight * flight
	local point = {
		x = at.x + now.vx * flight * skill.lead,
		y = at.y + (if g.high then 1.7 else 1.2) * tall + drop,
		z = at.z + now.vz * flight * skill.lead,
	}
	local off = lookAt(mind, me, point, eyeHeight(me), dt, ready, across * math.min(1, 9 / far))

	local scoped = spec ~= nil and spec.scope ~= nil
	local way = moving.circle(mind, me, at, if scoped then SCOPED_RANGE else skill.range, skill.strafe, dt)
	if not (scoped and me.aim > 0.5) then moving.press(cmd, mind.aim.yaw, way.x, way.z) end
	if rng() < skill.tricks * dt then cmd.jump = true end
	mind.duck = math.max(0, mind.duck - dt)
	if mind.duck > 0 then cmd.crouch = true
	elseif rng() < skill.tricks * 2 * dt then mind.duck = 0.3 + rng() * 0.5 end
	if not ready or not w or not spec then return end

	cmd.aim = scoped or far > 8.5
	if g.ammo >= 0 and w.ammo < g.ammo then g.left -= g.ammo - w.ammo end
	g.ammo = w.ammo
	g.pause -= dt
	g.click -= dt
	if w.ammo == 0 then
		if mind:once("reload", 0.5) then cmd.reload = true end
		return
	end
	if g.left <= 0 then
		if g.pause < -5 then g.pause = 0 end
		if g.wait then
			g.wait = false
			g.pause = A.pause[1] + (A.pause[2] - A.pause[1]) * rng()
		end
		if g.pause > 0 then return end
		local few, many = A.burst[1], A.burst[2]
		g.left = math.floor((few + (many - few) * rng()) * (if spec.automatic then 1.5 else 0.8) + 0.5)
		g.wait = true
		g.high = rng() < A.head
	end
	local on = off < A.near * 0.3 / far + 0.007 and (not scoped or me.aim == 1)
	if spec.automatic then
		cmd.fire = on
	elseif on and g.click <= 0 then
		cmd.fire = true
		g.click = A.clicks * (0.8 + rng() * 0.5)
	end
end

return shooting
