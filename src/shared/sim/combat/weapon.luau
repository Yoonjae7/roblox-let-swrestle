-- What a held gun does each step: trigger, reload, aim, inspect, swap. Works from
-- settings only, so a new gun needs no new code here.
local gunSpec = require("./gunSpec")
local reloading = require("./reloading")
local aiming = require("./aiming")
local swapping = require("./swapping")
local shooting = require("./shooting")
local bolting = require("./bolting")

local CLICK_MEMORY = 0.2 -- a click this early still fires when the gun is ready

local weapon = { createWeaponState = require("./weaponState") }

function weapon.inspectProgress(w): number
	return if w.inspecting > 0 then 1 - w.inspecting / gunSpec(w.id).inspectTime else 0
end

function weapon.stepWeapon(f, cmd, dt: number, match)
	if f.weapon and not f.down then swapping.stepSwap(f, cmd, dt, match.emit) end
	local w = f.weapon
	if not w or f.down then return end
	local emit, modes = match.emit, gunSpec(w.id).modes
	if cmd.switchMode and modes and #modes > 1 and not f.holstered and f.swap == 0 then
		w.mode = (w.mode + 1) % #modes
		w.inspecting, w.click = 0, 0
		emit({ type = "modeSwitch", id = f.id })
	end
	local spec = gunSpec(w.id, w.mode)

	local settle = math.exp(-spec.recoilRecovery * dt)
	f.recoil.pitch *= settle
	f.recoil.yaw *= settle
	w.cooldown -= dt
	w.sinceShot += dt
	w.click -= dt
	w.sinceSprint = if f.sprinting then 0 else w.sinceSprint + dt
	local pressed = cmd.fire and not w.triggerHeld
	w.triggerHeld = cmd.fire
	if pressed then w.click = CLICK_MEMORY end
	if f.holstered then w.click = 0 end

	if w.reloading > 0 then reloading.stepReload(f, w, spec, dt, emit) end

	local gunUp = not f.holstered and f.holsterBlend == 0 and f.swap == 0 and w.reloading == 0
	bolting.stepBolt(f, w, spec, dt, gunUp, emit)
	if w.needsBolt then
		w.reloadNext = gunUp and (w.reloadNext or cmd.reload) -- R during the bolt waits for it
	else
		if gunUp and (cmd.reload or w.reloadNext) and w.ammo < spec.magazine then reloading.startReload(f, w, spec, emit) end
		w.reloadNext = false
	end
	aiming.stepAim(f, cmd, spec, dt, gunUp and w.reloading == 0 and bolting.boltAllowsAim(w, spec), emit)

	if cmd.inspect and gunUp and not w.needsBolt and w.reloading == 0 and w.inspecting == 0 then
		w.inspecting = spec.inspectTime
		emit({ type = "inspect", id = f.id })
	end
	w.inspecting = math.max(0, w.inspecting - dt)
	if not gunUp or w.reloading > 0 or w.click > 0 or cmd.aim or f.sprinting then w.inspecting = 0 end -- anything useful cancels it

	local canShoot = gunUp and not w.needsBolt and w.reloading == 0 and not f.sprinting and w.sinceSprint >= spec.afterSprintDelay
	local wantsShot = w.click > 0 or (spec.automatic and cmd.fire)
	if wantsShot and canShoot and w.ammo == 0 then
		if pressed then emit({ type = "dryFire", id = f.id }) end
		w.click = 0
		reloading.startReload(f, w, spec, emit)
	elseif wantsShot and canShoot and w.cooldown <= 1e-9 then
		w.click = 0
		shooting.shoot(f, w, spec, match)
		-- Adding keeps the exact fire rate even though steps don't line up with it.
		w.cooldown += 60 / spec.roundsPerMinute
	end
	if not wantsShot or not canShoot then w.cooldown = math.max(0, w.cooldown) end
end

return weapon
