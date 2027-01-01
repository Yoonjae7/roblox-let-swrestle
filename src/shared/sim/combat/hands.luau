-- What punches, tackles and holds all need: who is in front, whose hands are free, getting tired.
local Config = require("../../Config")

local hands = {}

-- A fighter's hands at rest. Values are the web game's; `nil` ones (strike, result, want, slip,
-- hurt, shove, target, face, reach, moveSpeed) are simply not there.
function hands.createFists()
	return {
		punch = -1, hand = "R", stage = "back", t = 0, landed = false, weight = 0,
		power = 0, flow = 0, mashed = false, aim = "head", next = 0, rest = 9, late = 0,
		held = false, click = 0, kicked = false, kickClick = 0, crouched = false, side = 0, backed = false,
		charge = 0, loading = 0, block = 0, guardFor = 9, lowered = 9,
		stun = 0, open = 0, daze = 0, dazeWait = 0, legs = 0, stagger = 0, floored = false,
		reachWait = 0, reaching = false, up = 0, fresh = false, pace = 1,
	} :: any
end

-- The table stays the same one, so others may keep it.
function hands.resetFists(f)
	table.clear(f.fists)
	for k, v in hands.createFists() do f.fists[k] = v end
end

-- Is `to` in front of f, within reach? Angle in degrees either way.
function hands.inFront(f, to, reach, angle): boolean
	local dx, dz = to.pos.x - f.pos.x, to.pos.z - f.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if far > reach or math.abs(to.pos.y - f.pos.y) > 0.8 then return false end
	return -math.sin(f.yaw) * dx - math.cos(f.yaw) * dz >= math.cos(math.rad(angle)) * far
end

-- Whoever can be hit, nearest first.
function hands.closest(match, f, reach, angle)
	local best, near = nil, math.huge
	for _, o in match.fighters do
		if o == f or o.down or o.grapple or o.rising > 0 or not hands.inFront(f, o, reach, angle) then continue end
		local dx, dz = o.pos.x - f.pos.x, o.pos.z - f.pos.z
		local far = math.sqrt(dx * dx + dz * dz)
		if far < near then near, best = far, o end
	end
	return best
end

function hands.handsFree(f): boolean
	return f.holstered and f.holsterBlend == 1 and not f.down and not f.tackle and not f.grapple and not (f.rising > 0)
end

function hands.tire(f, amount)
	f.stamina = math.max(0, f.stamina - amount)
	f.staminaDelay = Config.stamina.regenDelay
	if f.stamina == 0 then f.exhausted = true end
end

return hands
