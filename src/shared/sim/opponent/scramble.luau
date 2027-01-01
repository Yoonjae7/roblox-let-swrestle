-- The pistol that turns up in the middle of a fist fight (world/hiddenGun): the opponent drops what
-- it was doing and goes for it, unless you will clearly be there first: then it goes for you.
local WANTS = { easy = 0.6, normal = 0.85, hard = 1 }
local NOTICES = { easy = 0.9, normal = 0.5, hard = 0.28 }

local function flat(a, b): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

-- True while it is after the gun.
return function(mind, me, match): boolean
	local item = match.hidden and match.hidden.item
	if not item or not item.weapon or not table.find(match.items, item) or #me.guns > 0 then return false end
	if mind.saw ~= item then
		mind.saw, mind.sawAt = item, mind.clock + NOTICES[mind.level] * (0.7 + mind.rng() * 0.6)
		mind.wants = mind.rng() < WANTS[mind.level]
	end
	if item.flying or mind.clock < mind.sawAt or not mind.wants then return false end
	local foe = mind.senses.now
	if foe and not foe.down and flat(foe, item.pos) + 0.9 < flat(me.pos, item.pos) then return false end
	mind.item, mind["until"] = item, mind.clock + 3
	if mind.plan ~= "fetch" then mind.legs.path, mind.legs.age, mind.plan = nil, 9, "fetch" end
	return true
end
