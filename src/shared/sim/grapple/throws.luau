-- Throws out of the clinch, picked on the wheel and done with F.
-- First the one holding loads it up: that is the moment to block it, with a fresh F.
-- Then nothing stops it, and it ends on the ground: see `to` in timelineData.
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")
local damage = require("../combat/damage")
local tire = require("../combat/hands").tire
local ground = require("./ground")
local timeline = require("./timeline")

local TIMELINE, START = timeline.TIMELINE, timeline.START
local SEOI_FROM = 0.3 -- the first part of that throw is getting up from a sprawl
local BESIDE, ARM = 1.45, 0.6 -- floor needed next to the one lying there, on the thrower's side and on the other

local throws = { THROWS = { "suplex", "uchi", "osoto", "seoi" } } -- the order on the wheel, as in the web game's config

local function between(range, k) return range[1] + (range[2] - range[1]) * k end

-- Takes the weight for a throw. The more tired, the slower, and the easier to stop.
function throws.loadThrow(match, g, name: string)
	local T, a, b = Config.throws, g.a, g.b
	local spec = T.list[name]
	if a.exhausted or a.stamina < spec.stamina then return match.emit({ type = "tooTired", id = a.id }) end
	local time = spec.load * (1 + T.slower * (1 - a.stamina / Config.stamina.max))
	local window = time * between(T.window, ground.fresher(b, a))
	tire(a, spec.stamina)
	g.clinch.act = { kind = "throw", t = 0, name = name, time = time, window = window }
	match.emit({ type = "throwLoad", id = a.id, on = b.id, name = name })
end

-- Can the one held still stop it?
function throws.canStop(g): boolean
	local c, b = g.clinch, g.b
	return c ~= nil and c.act.kind == "throw" and c.act.t <= c.act.window and b.stamina >= Config.throws.blockStamina and not b.exhausted
end

-- Floor from a spot in a direction, `wide` metres to either side counted too.
local function free(from, dx, dz, far, wide: number?): number
	local w, best = wide or 0.35, far
	for _, off in { -w, 0, w } do
		local hit = collision.rayWorld({ x = from.x - dz * off, y = from.y + 0.4, z = from.z + dx * off }, { x = dx, y = 0, z = dz }, arena.current.boxes, far)
		if hit then best = math.min(best, hit.dist) end
	end
	return best
end

-- Near something solid the whole throw happens a little further from it, and the thrower ends up on the side with floor.
local function makeRoom(g, room)
	local ahead, behind, lies = room[1], room[2], room[3]
	local a, b, dir = g.a, g.b, g.dir
	local right, root = { x = -dir.z, z = dir.x }, a.root
	local function move(d, by)
		for _, f in { a, b } do
			f.root.x += d.x * by
			f.root.z += d.z * by
		end
	end
	if free(root, -dir.x, -dir.z, 6) < behind or free(root, dir.x, dir.z, 6) < ahead then -- in a corner: out of it sideways first
		local want = 1.5
		local r, l = free(root, right.x, right.z, 4, 0.1), free(root, -right.x, -right.z, 4, 0.1)
		if math.min(r, l) < want then
			move(right, if r < l then -math.min(want - r, math.max(0, l - want)) else math.min(want - l, math.max(0, r - want)))
		end
	end
	local f, k = free(root, dir.x, dir.z, 6, 0.2), free(root, -dir.x, -dir.z, 6)
	move(dir, if k < behind then math.min(behind - k, math.max(0, f - ahead)) elseif f < ahead then -math.min(ahead - f, math.max(0, k - behind)) else 0)
	local at = { x = root.x + dir.x * lies, y = root.y, z = root.z + dir.z * lies }
	local r, l = free(at, right.x, right.z, 4, 0.7), free(at, -right.x, -right.z, 4, 0.7)
	local side = if r >= BESIDE or r >= l then 1 else -1
	local near, far = if side > 0 then r else l, if side > 0 then l else r
	g.side = side
	if near < BESIDE then move(right, -side * math.min(BESIDE - near, math.max(0, far - ARM)))
	elseif far < ARM then move(right, side * math.min(ARM - far, near - BESIDE)) end
end

local function launch(match, g, name)
	local a, b, dir = g.a, g.b, g.dir
	if name == "seoi" then -- in this one the thrower is b
		g.a, g.b, g.dir, g.clinch, g.wish, g.wantDown, g.decided = b, a, { x = -dir.x, z = -dir.z }, nil, {}, true, true
		return require("./tackle").startThrow(match, g, SEOI_FROM, true)
	end
	makeRoom(g, TIMELINE[name].room)
	g.move, g.clock, g.began, g.decided, g.sprawled, g.landed, g.clinch, g.wish = name, START, START, true, false, false, nil, {}
	a.from, b.from = table.clone(a.pos), table.clone(b.pos)
	match.emit({ type = "throw", id = a.id, by = a.id, on = b.id, name = name })
end

-- While it is being loaded, and while it goes wrong: "busy", "over" (back to the clinch) or "lost" (the grip is gone).
function throws.stepThrow(match, g, pressed): string
	local T, a, b, dir, c = Config.throws, g.a, g.b, g.dir, g.clinch
	local act = c.act
	if act.kind == "throw" then
		if pressed and throws.canStop(g) then
			tire(b, T.blockStamina)
			tire(a, T.missStamina)
			c.act = { kind = "stuffed", t = 0, name = act.name }
			match.emit({ type = "throwBlocked", id = b.id, by = a.id, name = act.name })
		elseif act.t >= act.time then launch(match, g, act.name) end
		return "busy"
	end
	local hurts = T.list[act.name].backfire
	if hurts and not act.paid and act.t >= T.stuffedTime * 0.5 then -- all their weight comes down on you
		act.paid = true
		damage.applyDamage(a, hurts, {
			by = b.id, point = { x = a.pos.x + dir.x * 0.15, y = a.pos.y + 1.3, z = a.pos.z + dir.z * 0.15 },
			normal = { x = -dir.x, y = 0, z = -dir.z }, punch = "uppercut", part = "body", power = 0.5, clinch = true,
		}, match.emit)
	end
	return if act.t < T.stuffedTime then "busy" elseif hurts then "lost" else "over"
end

-- Down: from here on it is the ground game. The ground is measured from where the feet of the one below point.
function throws.land(match, g)
	local name, dir = g.move, g.dir
	local line = TIMELINE[name]
	local by = line.shift or 0
	for _, f in { g.a, g.b } do
		f.root.x += dir.x * by
		f.root.z += dir.z * by
	end
	g.wish = {}
	ground.startGround(match, g, line.to, name ~= "suplex")
	local s = g.ground
	s.side, s.spot, s.back = g.side, ground.spotNow(g), ground.backNow(g)
	if name == "suplex" then ground.begin(s, "settle", { from = "suplexed", to = line.to, time = Config.throws.settleTime }) end
end

return throws
