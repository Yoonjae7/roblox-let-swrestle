-- F on someone who was knocked off their feet: straight on top of them, into the ground game.
-- From the feet you land in their guard, from the side across their chest.
local Config = require("../../Config")
local hands = require("../combat/hands")
local ground = require("./ground")

local GAP = 0.79 -- between the two starting spots on the ground, as after a tackle
local HIPS = 0.57 -- how far behind the feet the hips of a fallen fighter are
local LIES = 0.43 -- from there to where the ground game measures from
local BESIDE = 0.45 -- closer to the head than this past the hips' line, or off to a side, means side control
local TOO_LATE = 0.7 -- nearly up again

local jumpOn = {}

-- Someone on the floor you could jump on right now, or nil.
function jumpOn.floored(match, f)
	local J = Config.fists.jumpOn
	for _, o in match.fighters do
		if o == f or not o.fists.floored or not (o.rising > TOO_LATE) or o.grapple or o.down then continue end
		-- Reach for the middle of the body, not the feet.
		local middle = { pos = { x = o.pos.x + math.sin(o.bodyYaw) * HIPS, y = o.pos.y, z = o.pos.z + math.cos(o.bodyYaw) * HIPS } }
		if hands.inFront(f, middle, J.reach, J.angle) or hands.inFront(f, o, J.reach, J.angle) then return o end
	end
	return nil
end

-- Which position you'd land in from where `a` stands now: { at, side }. side: 1 on their left, -1 on their right.
function jumpOn.landing(a, b)
	local dir = { x = math.sin(b.bodyYaw), z = math.cos(b.bodyYaw) } -- from their feet to their head
	local x, z = a.pos.x - b.pos.x - dir.x * HIPS, a.pos.z - b.pos.z - dir.z * HIPS
	local up, right = x * dir.x + z * dir.z, -dir.z * x + dir.x * z
	return {
		at = if up < -BESIDE or (up < 0 and math.abs(right) < 0.3) then "guard" else "side",
		side = if right < 0 then -1 else 1,
	}
end

-- Puts `a` on top of `b`, who is lying on the back with the head away from where they face. want: { at, side } to choose yourself.
function jumpOn.jumpOn(match, a, b, want: any?)
	if a == b or a.grapple or b.grapple or a.down or b.down then return nil end
	local lands = jumpOn.landing(a, b)
	local at, side = want and want.at or lands.at, want and want.side or lands.side
	local dir, yaw = { x = math.sin(b.bodyYaw), z = math.cos(b.bodyYaw) }, b.bodyYaw + math.pi
	local x, z = b.pos.x - dir.x * LIES, b.pos.z - dir.z * LIES
	local g = { a = a, b = b, dir = dir, clock = 9, move = "ground", decided = true, sprawled = false, landed = true, window = 0, wish = {} } :: any
	hands.tire(a, Config.fists.jumpOn.stamina)
	local height = b.pos.y
	local function place(f, fx, fz, turn)
		local legs = f.fists.legs
		hands.resetFists(f)
		f.fists.legs = legs -- sore legs stay sore
		f.grapple, f.tackle, f.sliding, f.crouch, f.momentum = g, nil, false, 0, false
		f.holstered, f.aim, f.near, f.rising, f.grounded, f.bodyYaw = true, 0, nil, 0, true, turn
		if f.weapon then f.weapon.reloading, f.weapon.inspecting = 0, 0 end
		f.vel.x, f.vel.y, f.vel.z = 0, 0, 0
		f.from, f.root = table.clone(f.pos), { x = fx, y = height, z = fz, yaw = turn }
	end
	place(a, x - dir.x * GAP, z - dir.z * GAP, yaw)
	place(b, x, z, b.bodyYaw)
	table.insert(match.grapples, g)
	ground.startGround(match, g, at, false)
	local s = g.ground
	s.side = if at == "side" then side else 1
	s.spot, s.back = ground.spotNow(g), ground.backNow(g)
	ground.begin(s, "pounce", { to = at, time = Config.ground.jumpOnTime })
	match.emit({ type = "grab", id = b.id, by = a.id, pounce = true })
	return g
end

return jumpOn
