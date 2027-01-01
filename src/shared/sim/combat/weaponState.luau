-- A gun someone carries.
local gunSpec = require("./gunSpec")

return function(id: string)
	return {
		id = id, ammo = gunSpec(id).magazine,
		cooldown = 0, sinceShot = 99, sinceSprint = 99, triggerHeld = false, click = 0,
		reloading = 0, reloadLength = 1, reloadFromEmpty = false, inspecting = 0,
		bolting = 0, needsBolt = false, spent = false, reloadNext = false, -- bolt-action guns only
		mode = 0, -- which fire mode is on, counted from 0
	}
end
