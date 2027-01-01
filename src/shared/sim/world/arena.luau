-- The map in use, as plain data in metres. Ask `arena.current` each time, it can change.
local maps = require("./maps")

local arena = { maps = maps, current = maps.club }

function arena.useMap(name: string)
	arena.current = maps[name] or maps.empty
end

function arena.surfaceAt(x: number, z: number): string
	local map = arena.current
	for _, s in map.surfaceZones do
		if s.rx then
			local dx, dz = (x - s.x) / s.rx, (z - s.z) / s.rz
			if dx * dx + dz * dz <= 1 then return s.type end
		elseif x >= s.minX and x <= s.maxX and z >= s.minZ and z <= s.maxZ then
			return s.type
		end
	end
	return map.ground
end

return arena
