-- Finding the way round any map. The floor is cut into half-metre squares, worked
-- out once for each map with the same rules a walking fighter follows.
-- Squares are numbered from 0, as in the web game.
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")

local HEADROOM = 2.2 -- boxes that start higher than this hang overhead: walk under them
local CELL, ROOM = 0.5, 0.43 -- a little more than a fighter's radius, so shoulders don't scrape
local AROUND = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local plans = {} -- by map

local paths = {}

-- The web game keeps heights and costs in short numbers. Rounded the same way, equally good paths fall the same way.
local short = buffer.create(4)
local function f32(v: number): number
	buffer.writef32(short, 0, v)
	return buffer.readf32(short, 0)
end
local PLAIN, BY_WALL = 1, f32(1.7)

local function flat(a, b): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

local function index(p, x: number, z: number): number
	local cx = math.clamp(math.floor((x - p.minX) / CELL + 0.5), 0, p.w - 1)
	local cz = math.clamp(math.floor((z - p.minZ) / CELL + 0.5), 0, p.h - 1)
	return cz * p.w + cx
end

-- The middle of a square.
local function spot(p, i: number)
	return { x = p.minX + (i % p.w) * CELL, z = p.minZ + (i // p.w) * CELL }
end
paths.spot = spot

local function survey(map)
	local boxes, step = map.boxes, Config.movement.stepHeight
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, b in boxes do
		minX, maxX = math.min(minX, b.min.x), math.max(maxX, b.max.x)
		minZ, maxZ = math.min(minZ, b.min.z), math.max(maxZ, b.max.z)
	end
	local w, h = math.ceil((maxX - minX) / CELL) + 1, math.ceil((maxZ - minZ) / CELL) + 1
	-- height: only for squares you can reach. cells: those squares, in the order they were found.
	local plan = { minX = minX, minZ = minZ, w = w, h = h, height = {} :: { [number]: number }, cost = {} :: { [number]: number }, cells = {} :: { number } }
	local height, cells = plan.height, plan.cells
	local function blocked(x, z, y, room): boolean
		for _, b in boxes do
			if b.max.y <= y + step or b.min.y >= y + HEADROOM then continue end
			local dx = x - math.max(b.min.x, math.min(x, b.max.x))
			local dz = z - math.max(b.min.z, math.min(z, b.max.z))
			if dx * dx + dz * dz < room * room then return true end
		end
		return false
	end
	-- Walk outward from both starting places, so only squares you can really reach count.
	for _, id in { "player", "bot" } do
		local s = map.spawns[id]
		local i = index(plan, s.x, s.z)
		if not height[i] then
			height[i] = 0
			table.insert(cells, i)
		end
	end
	local q = 1
	while cells[q] do
		local i = cells[q]
		local cx, cz, y = i % w, i // w, height[i]
		for n = 1, 4 do
			local x, z = cx + AROUND[n][1], cz + AROUND[n][2]
			local j = z * w + x
			if x < 0 or z < 0 or x >= w or z >= h or height[j] then continue end
			local at = spot(plan, j)
			local ground = collision.findGround({ x = at.x, y = y, z = at.z }, Config.movement.radius * 0.8, boxes, step).height
			if blocked(at.x, at.z, ground, ROOM) then continue end
			height[j] = f32(ground)
			table.insert(cells, j)
		end
		q += 1
	end
	for _, i in cells do -- keep off the walls when there's room
		local at = spot(plan, i)
		plan.cost[i] = if blocked(at.x, at.z, height[i], 0.85) then BY_WALL else PLAIN
	end
	return plan
end

-- The walkable squares of the map in use. The first time on a map takes a moment.
function paths.floorPlan()
	local map = arena.current
	local plan = plans[map]
	if not plan then
		plan = survey(map)
		plans[map] = plan
	end
	return plan
end

function paths.walkable(x: number, z: number): boolean
	local p = paths.floorPlan()
	return p.height[index(p, x, z)] ~= nil
end

-- The closest square you can stand on.
local function nearest(p, x: number, z: number): number
	local i = index(p, x, z)
	if p.height[i] then return i end
	local cx, cz = i % p.w, i // p.w
	local best, close = p.cells[1], math.huge
	for r = 1, 13 do
		if close < math.huge then break end
		for dz = -r, r do
			for dx = -r, r do
				if math.max(math.abs(dx), math.abs(dz)) ~= r then continue end
				local a, b = cx + dx, cz + dz
				local j = b * p.w + a
				if a < 0 or b < 0 or a >= p.w or b >= p.h or not p.height[j] then continue end
				local s = spot(p, j)
				local d = (s.x - x) ^ 2 + (s.z - z) ^ 2
				if d < close then close, best = d, j end
			end
		end
	end
	return best
end

-- Can you walk there in a straight line?
function paths.straight(from, to): boolean
	local p, step = paths.floorPlan(), Config.movement.stepHeight
	local dx, dz = to.x - from.x, to.z - from.z
	local n = math.ceil(math.sqrt(dx * dx + dz * dz) / 0.2)
	local before = nil
	for k = 0, n do
		local y = p.height[index(p, from.x + dx * k / math.max(1, n), from.z + dz * k / math.max(1, n))]
		if not y or (before and y - before > step) then return false end
		before = y
	end
	return true
end

-- A heap: the cheapest on top. prices and squares are two lists side by side.
local function push(prices, squares, price: number, square: number)
	local i = #prices + 1
	prices[i], squares[i] = price, square
	while i > 1 do
		local up = i // 2
		if prices[up] <= prices[i] then break end
		prices[up], prices[i] = prices[i], prices[up]
		squares[up], squares[i] = squares[i], squares[up]
		i = up
	end
end

local function pop(prices, squares): number
	local top, n = squares[1], #prices
	prices[1], squares[1] = prices[n], squares[n]
	prices[n], squares[n] = nil, nil
	n -= 1
	local i = 1
	while true do
		local c = 2 * i
		if c > n then break end
		if c < n and prices[c + 1] < prices[c] then c += 1 end
		if prices[i] <= prices[c] then break end
		prices[c], prices[i] = prices[i], prices[c]
		squares[c], squares[i] = squares[i], squares[c]
		i = c
	end
	return top
end

-- The corners to walk along from one place to another, the last one being the end.
function paths.findPath(from, to)
	local p, step = paths.floorPlan(), Config.movement.stepHeight
	local w, height = p.w, p.height
	local start, goal = nearest(p, from.x, from.z), nearest(p, to.x, to.z)
	local last = if height[index(p, to.x, to.z)] then { x = to.x, z = to.z } else spot(p, goal)
	if start == goal then return { last } end

	local goalX, goalZ = goal % w, goal // w
	local function guess(i): number
		local a, b = math.abs(i % w - goalX), math.abs(i // w - goalZ)
		return math.max(a, b) + 0.414 * math.min(a, b)
	end
	local cost, came, done = { [start] = 0 }, {}, {}
	local prices, squares = { 0 }, { start }
	local closest, left = start, guess(start)
	while #prices > 0 do
		local i = pop(prices, squares)
		if done[i] then continue end
		done[i] = true
		local g = guess(i)
		if g < left then closest, left = i, g end
		if i == goal then break end
		local cx, cz, y, paid = i % w, i // w, height[i], cost[i]
		for n, way in AROUND do
			local dx, dz = way[1], way[2]
			local j = (cz + dz) * w + cx + dx
			local there = height[j]
			if cx + dx < 0 or cx + dx >= w or not there or done[j] or there - y > step then continue end
			local across = n > 4
			if across and not (height[i + dx] and height[i + dz * w]) then continue end -- no cutting corners
			local c = paid + (if across then 1.414 else 1) * p.cost[j]
			if c >= (cost[j] or math.huge) then continue end
			cost[j], came[j] = c, i
			push(prices, squares, c + guess(j), j)
		end
	end

	local back, line = {}, {}
	local i: number? = closest
	while i do
		table.insert(back, spot(p, i))
		i = came[i]
	end
	for n = #back, 1, -1 do table.insert(line, back[n]) end
	if closest == goal then line[#line] = last end
	-- Pull the string tight: only the corners stay.
	local path, at = {}, 1
	while at < #line do
		local j = math.min(#line, at + 40)
		while j > at + 1 and not paths.straight(line[at], line[j]) do j -= 1 end
		table.insert(path, line[j])
		at = j
	end
	return path
end

-- Is anything solid between two points?
function paths.blockedLine(a, b): boolean
	local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
	local far = math.sqrt(dx * dx + dy * dy + dz * dz)
	if far <= 0.01 then return false end
	local way, most = { x = dx / far, y = dy / far, z = dz / far }, far - 0.01
	for _, box in arena.current.boxes do
		if collision.rayBox(a, way, box, most) then return true end
	end
	return way.y < -1e-9 and -a.y / way.y < most -- the ground
end

-- A place near `me` that someone standing at `foe` can't see: { x, z, low }, or nil. low: only if you crouch.
function paths.findCover(me, foe, far: number?)
	local p, most = paths.floorPlan(), far or 9
	local eye, apart = { x = foe.x, y = (foe.y or 0) + 1.65, z = foe.z }, flat(me, foe)
	local options = {}
	for n, i in p.cells do
		if (i % p.w) % 2 ~= 0 or (i // p.w) % 2 ~= 0 then continue end -- every metre is plenty
		local s = spot(p, i)
		local d, away = flat(s, me), flat(s, foe)
		if d > most or away < 3.5 then continue end
		local past = math.max(0, d + 1.5 - math.abs(away - apart) - d) -- running toward them is no cover
		table.insert(options, { x = s.x, z = s.z, y = p.height[i], price = d + past * 0.6 + (if away < 6 then 2 else 0), n = n })
	end
	table.sort(options, function(a, b)
		if a.price ~= b.price then return a.price < b.price end
		return a.n < b.n
	end)
	for n = 1, math.min(160, #options) do
		local s = options[n]
		if paths.blockedLine(eye, { x = s.x, y = s.y + 0.95, z = s.z }) then
			return { x = s.x, z = s.z, low = not paths.blockedLine(eye, { x = s.x, y = s.y + 1.72, z = s.z }) }
		end
	end
	return nil
end

-- Somewhere on the map to go and look, picked by chance but not right here.
function paths.somewhere(rng, me)
	local p = paths.floorPlan()
	local best, far = nil, -1
	for _ = 1, 5 do
		local s = spot(p, p.cells[math.floor(rng() * #p.cells) + 1])
		local d = flat(s, me)
		if d > far then best, far = s, d end
	end
	return best
end

return paths
