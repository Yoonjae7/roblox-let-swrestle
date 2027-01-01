-- Reversals: the one below rolls the one on top over and ends up on top.
--   guard -> mount (scissor sweep)   mount -> guard (bridge and roll)   side or knee -> side (ghost roll)
-- X does it, but only while there is an opening (`loose`): after catching a punch,
-- after shrimping out, or after stopping the mount with a knee.
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")
local tire = require("../combat/hands").tire
local ground = require("./ground")

local GAP = 0.79
local EARLY = 0.3 -- seconds into kicking them off in which you can still hold on and sweep
local FROM = { idle = true, strike = true, stuffed = true, hold = true }

local reversal = {}

-- Where the new top one's starting spot is, from the old one's: metres to the right and forward (right flips with the side),
-- and whether the ground is measured across from now on. The poses end exactly there.
reversal.SWAP = {
	guard = { to = "mount", right = 0, forward = -0.24, axis = 0 },
	guillotine = { to = "mount", right = 0, forward = -0.3, axis = 0 },
	mount = { to = "guard", right = 0, forward = 0.24, axis = 0 },
	side = { to = "side", right = -1.7, forward = 2.18, axis = 0.24, across = true },
	knee = { to = "side", right = -1.7, forward = 2.18, axis = 0.24, across = true },
} :: any

-- Share of the half turn done, 0 to 1. It starts slowly, tips, and falls.
function reversal.tipped(act): number
	local u = math.max(0, math.min(1, (act.t / act.time - 0.14) / 0.68))
	return u * u * (3 - 2 * u)
end

function reversal.canReverse(g): boolean
	local s, b = g.ground, g.b
	if not s or not reversal.SWAP[s.at] or s.escape or b.down or b.exhausted or b.stamina < Config.ground.reversal.stamina then return false end
	return ((s.loose or 0) > 0 and FROM[s.act.kind] == true) or (s.act.kind == "off" and s.act.t < EARLY)
end

local function roomTo(g, n): number
	local b, dir = g.b, g.dir
	local hit = collision.rayWorld({ x = b.pos.x, y = b.pos.y + 0.4, z = b.pos.z }, { x = -dir.z * n, y = 0, z = dir.x * n }, arena.current.boxes, 4)
	return if hit then hit.dist else 4
end

-- Side control only rolls one way: over yourself. Otherwise where they push, or where there is floor.
local function rollSide(g, want): number
	if ground.beside(g.ground.at) then return -g.ground.side end
	local n = if want ~= 0 then want else 1
	local there = roomTo(g, n)
	return if there >= 1.5 or there >= roomTo(g, -n) then n else -n
end

-- The opening is there and X was pressed: nothing stops it any more. want: -1, 0 or 1, the way they push.
function reversal.turnOver(match, g, want: number)
	tire(g.b, Config.ground.reversal.stamina)
	match.emit({ type = "reversal", id = g.b.id, by = g.a.id })
	reversal.rollOver(match, g, rollSide(g, want))
end

-- Over they go.
function reversal.rollOver(match, g, way: number?)
	local R, s, side = Config.ground.reversal, g.ground, way or rollSide(g, 0)
	local far = math.max(0, math.min(R.travel, roomTo(g, side) - 1.4))
	s.escape, s.want, s.slip = nil, nil, false
	s.click, s.up, s.loose, s.turn, s.kick, s.cover = 0, 0, 0, 0, 0, 0
	ground.begin(s, "reverse", { from = s.at, dir = side, travel = side * far, time = R.time })
	match.emit({ type = "roll", id = g.b.id, by = g.a.id })
end

local function changePlaces(match, g)
	local s, a, b, dir = g.ground, g.a, g.b, g.dir
	local W, right, from = reversal.SWAP[s.act.from], { x = -dir.z, z = dir.x }, a.root
	local r = W.right * (if W.across then s.side else 1)
	local x, z = from.x + right.x * r + dir.x * W.forward, from.z + right.z * r + dir.z * W.forward
	local d = if W.across then { x = right.x * s.side, z = right.z * s.side } else dir
	local yaw = math.atan2(-d.x, -d.z)
	b.root = { x = x, y = from.y, z = z, yaw = yaw }
	a.root = { x = x + d.x * GAP, y = from.y, z = z + d.z * GAP, yaw = yaw + math.pi }
	b.bodyYaw, a.bodyYaw = b.root.yaw, a.root.yaw
	g.a, g.b, g.dir, g.move, g.wish, g.turned = b, a, d, "ground", {}, (g.turned or 0) + 1
	s.at, s.spot, s.back = W.to, ground.spotNow(g), ground.backNow(g)
	s.keys, s.open, s.hand, s.pressed = {}, 0, 0, 9
	ground.begin(s, "idle")
	s.wait = Config.ground.reversal.rest
	for _, f in { a, b } do f.think, f.side = nil, nil end
	match.emit({ type = "reversed", id = b.id, by = b.id, on = a.id, at = s.at })
	match.emit({ type = "position", id = b.id, at = s.at })
end

-- Carries both along; at the end they have changed places.
function reversal.keepReversing(match, g)
	local act, a, b, dir = g.ground.act, g.a, g.b, g.dir
	local now = reversal.tipped(act)
	local step = (now - (act.rolled or 0)) * act.travel
	act.rolled = now
	for _, f in { a, b } do
		f.root.x += -dir.z * step
		f.root.z += dir.x * step
	end
	if not act.thud and now > 0.8 then
		act.thud = true
		match.emit({ type = "sprawl", id = b.id, by = a.id, point = { x = a.pos.x, y = a.pos.y + 0.1, z = a.pos.z }, surface = a.surface })
	end
	if act.t >= act.time then changePlaces(match, g) end
end

return reversal
