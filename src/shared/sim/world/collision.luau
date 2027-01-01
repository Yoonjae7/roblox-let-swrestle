-- Circles against boxes, and rays against boxes. Metres.
local HEADROOM = 2.2 -- boxes that start higher than this above the feet hang overhead
local AXES = { "x", "y", "z" }

local collision = {}

local function slide(pos, vel, nx, nz, push)
	pos.x += nx * push
	pos.z += nz * push
	local into = vel.x * nx + vel.z * nz
	if into < 0 then
		vel.x -= nx * into
		vel.z -= nz * into
	end
end

-- Push a body out of all boxes. Boxes whose top is within stepHeight of the feet are stepped onto instead.
function collision.resolveCircle(pos, vel, radius, boxes, stepHeight)
	stepHeight = stepHeight or 0
	for _ = 1, 2 do
		for _, b in boxes do
			if b.max.y <= pos.y + stepHeight or b.min.y >= pos.y + HEADROOM or b.roof then continue end
			local nx = pos.x - math.max(b.min.x, math.min(pos.x, b.max.x))
			local nz = pos.z - math.max(b.min.z, math.min(pos.z, b.max.z))
			local d2 = nx * nx + nz * nz
			if d2 >= radius * radius then continue end
			local push
			if d2 > 1e-10 then
				local d = math.sqrt(d2)
				nx /= d
				nz /= d
				push = radius - d
			else -- inside the box: leave through the nearest face
				local l, r, n, f = pos.x - b.min.x, b.max.x - pos.x, pos.z - b.min.z, b.max.z - pos.z
				local m = math.min(l, r, n, f)
				nx = if m == l then -1 elseif m == r then 1 else 0
				nz = if nx ~= 0 then 0 elseif m == n then -1 else 1
				push = m + radius
			end
			slide(pos, vel, nx, nz, push)
		end
	end
end

-- Highest thing to stand on under the feet: { height, box }.
function collision.findGround(pos, radius, boxes, stepHeight)
	local height, box = 0, nil
	for _, b in boxes do
		if b.max.y <= height or b.max.y > pos.y + stepHeight then continue end
		local dx = pos.x - math.max(b.min.x, math.min(pos.x, b.max.x))
		local dz = pos.z - math.max(b.min.z, math.min(pos.z, b.max.z))
		if dx * dx + dz * dz < radius * radius then
			height, box = b.max.y, b
		end
	end
	return { height = height, box = box }
end

function collision.resolveCircles(pos, vel, radius, other, otherRadius)
	local nx, nz = pos.x - other.x, pos.z - other.z
	local d, least = math.sqrt(nx * nx + nz * nz), radius + otherRadius
	if d >= least or d < 1e-6 then return end
	slide(pos, vel, nx / d, nz / d, least - d)
end

-- { dist, normal } or nil.
function collision.rayBox(o, d, box, maxDist)
	local near, far, axis, sign = 0, maxDist or math.huge, nil, 0
	for _, a in AXES do
		if math.abs(d[a]) < 1e-9 then
			if o[a] < box.min[a] or o[a] > box.max[a] then return nil end
			continue
		end
		local t1, t2, s = (box.min[a] - o[a]) / d[a], (box.max[a] - o[a]) / d[a], -1
		if t1 > t2 then
			t1, t2, s = t2, t1, 1
		end
		if t1 > near then
			near, axis, sign = t1, a, s
		end
		far = math.min(far, t2)
		if near > far then return nil end
	end
	if not axis then return nil end -- started inside
	local normal = { x = 0, y = 0, z = 0 }
	normal[axis] = sign
	return { dist = near, normal = normal }
end

-- Nearest hit on the map, the ground at y = 0 included.
function collision.rayWorld(o, d, boxes, maxDist)
	local best = nil
	for _, b in boxes do
		local h = collision.rayBox(o, d, b, if best then best.dist else maxDist)
		if h then
			h.box = b
			best = h
		end
	end
	if d.y < -1e-9 then
		local t = -o.y / d.y
		if t < (if best then best.dist else maxDist) then best = { dist = t, normal = { x = 0, y = 1, z = 0 }, box = nil } end
	end
	return best
end

return collision
