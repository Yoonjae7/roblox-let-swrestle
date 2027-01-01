-- One shot: spread, bullet, recoil.
local Config = require("../../Config")
local measure = require("../fighter/measure")
local projectiles = require("./projectiles")

local shooting = {}

function shooting.directionFrom(yaw: number, pitch: number)
	local c = math.cos(pitch)
	return { x = -math.sin(yaw) * c, y = math.sin(pitch), z = -math.cos(yaw) * c }
end

function shooting.shoot(f, w, spec, match)
	w.ammo -= 1
	w.sinceShot = 0
	if spec.bolt then -- the last case stays in until the reload
		w.spent = true
		w.needsBolt = w.ammo > 0
	end
	local rng = match.rng
	local function mix(hip: number, aimed: number): number
		return hip + (aimed - hip) * f.aim
	end

	local moving = math.min(1, measure.speedOf(f) / Config.movement.runSpeed)
	local cone = math.rad((spec.spread + spec.spreadMoving * moving) * mix(1, spec.aimSpread)) * math.sqrt(rng())
	local around = rng() * math.pi * 2
	local dir = shooting.directionFrom(
		f.yaw + f.recoil.yaw + math.cos(around) * cone,
		f.pitch + f.recoil.pitch + math.sin(around) * cone
	)
	local origin = { x = f.pos.x, y = f.pos.y + measure.eyeHeight(f), z = f.pos.z }
	local bullet = projectiles.spawnBullet(match, f, spec, origin, dir)
	match.emit({ type = "shot", id = f.id, weapon = w.id, bullet = bullet, dir = dir, last = w.ammo == 0 })

	local kick = math.rad(mix(1, spec.aimRecoil))
	f.recoil.pitch += spec.recoilUp * kick
	f.recoil.yaw += (rng() * 2 - 1) * spec.recoilSide * kick
end

return shooting
