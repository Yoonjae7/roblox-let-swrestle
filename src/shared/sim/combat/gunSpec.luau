-- Everything about a gun: its ammo type's settings, its own on top, then its fire mode's.
local Config = require("../../Config")

local cache = {}

-- mode counts from 0, as in the web game.
return function(id: string, mode: number?)
	local which = mode or 0
	local key = `{id}/{which}`
	if not cache[key] then
		local gun, spec = Config.weapons[id], { id = id }
		for _, layer in { Config.ammo[gun.ammo], gun, gun.modes and gun.modes[which + 1] or {} } do
			for k, v in layer do spec[k] = v end
		end
		cache[key] = spec
	end
	return cache[key]
end
