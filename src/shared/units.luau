-- The rules count in metres, Roblox in studs. Convert here and nowhere else.
local STUDS = 1 / 0.28

local units = { STUDS = STUDS }

function units.toStuds(v): Vector3
	return Vector3.new(v.x, v.y, v.z) * STUDS
end

function units.toMetres(v: Vector3)
	return { x = v.X / STUDS, y = v.Y / STUDS, z = v.Z / STUDS }
end

return units
