-- Bullet physics, the same for every gun. A bullet flies, drops, slows down and
-- loses damage with distance, all from the gun's settings.
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")
local hitboxes = require("../fighter/hitboxes")
local damage = require("./damage")

local MAX_DISTANCE = 400

local projectiles = {}

function projectiles.spawnBullet(match, owner, spec, origin, dir)
	local speed = spec.bulletSpeed * Config.bullets.speedScale
	local bullet = {
		owner = owner, spec = spec, distance = 0, done = false,
		pos = table.clone(origin), prev = table.clone(origin),
		vel = { x = dir.x * speed, y = dir.y * speed, z = dir.z * speed },
	}
	table.insert(match.bullets, bullet)
	return bullet
end

-- Full damage up close, fading to falloffMin at range.
function projectiles.damageAt(spec, distance: number): number
	local t = math.max(0, math.min(1, (distance - spec.falloffStart) / (spec.falloffEnd - spec.falloffStart)))
	return spec.damage * (1 - t * (1 - spec.falloffMin))
end

local function stepBullet(match, b, dt)
	local spec, pos, vel = b.spec, b.pos, b.vel
	local drop = spec.bulletDrop * Config.bullets.dropScale
	local mx, my, mz = vel.x * dt, vel.y * dt - 0.5 * drop * dt * dt, vel.z * dt
	vel.y -= drop * dt
	local slow = math.exp(-spec.bulletDrag * dt)
	vel.x *= slow
	vel.y *= slow
	vel.z *= slow

	-- Sweep the whole path of this step, so fast bullets can't skip through things.
	local length = math.sqrt(mx * mx + my * my + mz * mz)
	local dir = { x = mx / length, y = my / length, z = mz / length }
	local world = collision.rayWorld(pos, dir, arena.current.boxes, length)
	local dist, victim, hit = if world then world.dist else length, nil, nil
	for _, f in match.fighters do
		if f == b.owner then continue end
		local h = hitboxes.rayFighter(pos, dir, f, dist)
		if h then
			hit, victim, dist = h, f, h.dist
		end
	end

	b.prev = table.clone(pos)
	pos.x += dir.x * dist
	pos.y += dir.y * dist
	pos.z += dir.z * dist
	b.distance += dist
	local point = table.clone(pos)
	if victim and hit then
		local headshot = hit.part == "head"
		local amount = projectiles.damageAt(spec, b.distance) * (if headshot then spec.headshotMultiplier else 1)
		damage.applyDamage(victim, amount, { by = b.owner.id, point = point, normal = hit.normal, dir = dir, headshot = headshot }, match.emit)
	elseif world then
		local material = if world.box then world.box.material else arena.surfaceAt(point.x, point.z)
		match.emit({ type = "impact", point = point, normal = world.normal, material = material })
	end
	b.done = victim ~= nil or world ~= nil or b.distance > MAX_DISTANCE
end

function projectiles.stepBullets(match, dt: number)
	local flying = {}
	for _, b in match.bullets do
		stepBullet(match, b, dt)
		if not b.done then table.insert(flying, b) end
	end
	match.bullets = flying
end

return projectiles
