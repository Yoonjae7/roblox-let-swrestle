-- Small things everyone asks about a fighter, and the command that moves one.
local Config = require("../../Config")

local measure = {}

function measure.speedOf(f): number
	return math.sqrt(f.vel.x * f.vel.x + f.vel.z * f.vel.z)
end

function measure.eyeHeight(f): number
	local M = Config.movement
	return M.eyeHeight + (M.crouchEyeHeight - M.eyeHeight) * f.crouch
end

-- What a fighter wants to do this step. Keys, a computer opponent or the network fill one in.
function measure.emptyCommand()
	return {
		forward = 0, right = 0, yaw = 0, pitch = 0,
		sprint = false, jump = false, crouch = false, fire = false, aim = false, reload = false, toggleHolster = false,
		inspect = false, switchMode = false, pickUp = false, tackle = false, block = false, defend = false, kick = false,
		pick = -1, wheel = "", special = "", slot = -1, -- pick and slot count from 0, -1 is none
	}
end

return measure
