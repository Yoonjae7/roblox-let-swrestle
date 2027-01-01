local Config = require("../../Config")
local gunSpec = require("./gunSpec")

local swapping = {}

-- Lower one gun, raise the other. cmd.slot and f.swapTo count from 0.
function swapping.stepSwap(f, cmd, dt: number, emit)
	local wanted = f.guns[cmd.slot + 1]
	if wanted and f.holstered then -- picking a gun also draws it
		f.weapon = wanted
		f.holstered = false
		emit({ type = "draw", id = f.id })
	elseif wanted and (wanted ~= f.weapon or f.swapTo >= 0) then
		f.swapTo = if wanted == f.weapon then -1 else cmd.slot
		f.weapon.reloading, f.weapon.inspecting = 0, 0
		if f.swapTo >= 0 then emit({ type = "swap", id = f.id }) end
	end
	local step = dt / ((gunSpec(f.weapon.id).swapTime or Config.swapTime) / 2)
	f.swap = if f.swapTo >= 0 then math.min(1, f.swap + step) else math.max(0, f.swap - step)
	if f.swapTo >= 0 and f.swap == 1 then
		f.weapon = f.guns[f.swapTo + 1]
		f.swapTo = -1
		local w = f.weapon
		w.cooldown, w.click, w.sinceShot, w.triggerHeld = 0, 0, 99, cmd.fire
	end
end

return swapping
