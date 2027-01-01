-- Shield first, then health. Slams and holds go past the shield.
local Config = require("../../Config")
local hands = require("./hands")

local damage = {}

local function with(event, info)
	for k, v in info or {} do event[k] = v end
	return event
end

function damage.applyDamage(target, amount, info, emit, options)
	if target.down or target.safe then return end -- safe: the round is over
	local left = amount
	if not (options and options.ignoreShield) and target.shield > 0 then
		local absorbed = math.min(target.shield, left)
		target.shield -= absorbed
		left -= absorbed
		emit(with({ type = if target.shield > 0 then "shieldHit" else "shieldBreak", id = target.id }, info))
	end
	if left <= 0 then return end
	target.health = math.max(0, target.health - left)
	emit(with({ type = "healthHit", id = target.id }, info))
	if target.health == 0 then
		target.down = true
		target.downTime = 0
		emit(with({ type = "down", id = target.id }, info))
	end
end

function damage.revive(f, place)
	place = place or f.spawn
	f.shield, f.health = Config.fighter.shield, Config.fighter.health
	f.down, f.broken, f.downTime = false, nil, 0
	hands.resetFists(f)
	f.pos = { x = place.x, y = place.y or 0, z = place.z }
	f.prevPos = table.clone(f.pos)
end

return damage
