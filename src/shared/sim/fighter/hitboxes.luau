-- What bullets hit on a body. The body faces -Z.
local collision = require("../world/collision")

local BOXES = {
	{ part = "head", min = { x = -0.2, y = 1.5, z = -0.21 }, max = { x = 0.2, y = 1.95, z = 0.21 } },
	{ part = "torso", min = { x = -0.4, y = 0.88, z = -0.24 }, max = { x = 0.4, y = 1.5, z = 0.24 } },
	{ part = "legs", min = { x = -0.29, y = 0, z = -0.2 }, max = { x = 0.29, y = 0.88, z = 0.2 } },
}

local hitboxes = {}

-- { dist, normal, part } or nil.
function hitboxes.rayFighter(o, d, f, maxDist)
	if f.down then return nil end
	local s, c = math.sin(-f.bodyYaw), math.cos(-f.bodyYaw)
	local squash = 1 - 0.32 * f.crouch -- crouching makes you a shorter target
	local x, z = o.x - f.pos.x, o.z - f.pos.z
	local from = { x = c * x + s * z, y = (o.y - f.pos.y) / squash, z = -s * x + c * z }
	local way = { x = c * d.x + s * d.z, y = d.y / squash, z = -s * d.x + c * d.z }
	local best = nil
	for _, box in BOXES do
		local h = collision.rayBox(from, way, box, if best then best.dist else maxDist)
		if h then
			h.part = box.part
			best = h
		end
	end
	if best then
		local n = best.normal
		best.normal = { x = c * n.x - s * n.z, y = n.y, z = s * n.x + c * n.z }
	end
	return best
end

return hitboxes
