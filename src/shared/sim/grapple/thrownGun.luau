-- Flinging the gun in your hands down to your right. It becomes a thing on the
-- ground that anyone can pick up, with the bullets it had.
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")

local thrownGun = {}

function thrownGun.throwGun(match, f)
	local T, w = Config.thrownGun, f.weapon
	local sin, cos = math.sin(f.yaw), math.cos(f.yaw)
	w.reloading, w.inspecting, w.click = 0, 0, 0
	table.remove(f.guns, table.find(f.guns, w))
	f.weapon = f.guns[1] -- the other one stays on your body
	f.holstered, f.bare, f.aim, f.swap, f.swapTo = true, true, 0, 0, -1
	f.recoil.pitch, f.recoil.yaw = 0, 0
	local function side(x, z) return cos * x + sin * z, -sin * x + cos * z end
	local atX, atZ = side(0.34, -0.42)
	local goX, goZ = side(T.right, -T.forward)
	table.insert(match.items, {
		kind = "gun", loose = true, flying = true, weapon = w,
		pos = { x = f.pos.x + atX, y = f.pos.y + 1.2, z = f.pos.z + atZ },
		vel = { x = goX + f.vel.x * 0.4, y = T.up, z = goZ + f.vel.z * 0.4 },
		turn = f.yaw, spin = 5.5, tumble = math.pi * 2, bounces = 0,
	})
	match.emit({ type = "throwGun", id = f.id, weapon = w.id })
end

function thrownGun.stepFlyingGun(item, dt, emit)
	local pos, vel, boxes = item.pos, item.vel, arena.current.boxes
	vel.y -= Config.movement.gravity * dt
	pos.x += vel.x * dt
	pos.y += vel.y * dt
	pos.z += vel.z * dt
	collision.resolveCircle(pos, vel, 0.3, boxes)
	item.turn += item.spin * dt
	item.tumble = math.max(0, item.tumble - 15 * dt) -- flat by the time it lies still
	local ground = collision.findGround(pos, 0.15, boxes, 0.1).height
	if pos.y > ground or vel.y > 0 then return end
	pos.y = ground
	emit({ type = "gunLand", weapon = item.weapon.id, hard = item.bounces == 0, point = table.clone(pos) })
	item.bounces += 1
	if item.bounces > 2 then
		item.flying = false
		vel.x, vel.y, vel.z = 0, 0, 0
		item.tumble = 0
		return
	end
	vel.y *= -Config.thrownGun.bounce
	vel.x *= 0.5
	vel.z *= 0.5
	item.spin *= 0.5
end

return thrownGun
