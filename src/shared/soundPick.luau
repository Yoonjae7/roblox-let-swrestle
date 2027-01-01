-- Which entry of soundList belongs to an event of the match, and how loud it is. Plain Luau, so it can be tested.
local pick = {}

local SOFT = { mud = true, canvas = true, wood = true }
local STEP = { concrete = "stepConcrete", mud = "stepMud" }
local QUIET = { concrete = "stepQuietConcrete", mud = "stepQuietMud" }
local HIGH = { seoi = true, suplex = true } -- throws that come from high up
local NECK = { back = true, darce = true, guillotine = true } -- holds around the neck: no joint that creaks
local FIST = { shieldHit = "fistOnShield", shieldBreak = "fistBreaksShield", healthHit = "fistOnHealth" }

-- The name in soundList.events, or nil for no sound. ground: how they lie, if they do.
function pick.event(e, ground: string?): string?
	local t = e.type
	if FIST[t] then
		if e.slam and t == "healthHit" then return nil end -- the slam itself is heard
		if not (e.punch or e.kick or e.strike) then
			return if t ~= "healthHit" then t elseif e.headshot then "headshot" else "bodyHit"
		end
		if e.blocked then return if t == "shieldBreak" then t else nil end -- "blocked" is heard
		return if e.part == "body" then FIST[t] .. "Body" else FIST[t]
	elseif t == "down" then
		return if e.slam then nil else "down"
	elseif t == "punch" then
		return if e.name == "jab" or e.name == "cross" then e.name else "hook"
	elseif t == "footstep" then
		return if e.quiet then QUIET[e.surface] or "stepQuiet" else STEP[e.surface] or "stepHard"
	elseif t == "land" then
		return if e.surface == "mud" then "landMud" else "land"
	elseif t == "slam" then
		return (if HIGH[e.move] then "slamHigh" else "slam") .. (if e.surface == "mud" then "Mud" else "")
	elseif t == "gunLand" then
		return if e.hard then "gunLand" else "gunBounce"
	elseif t == "impact" then
		return if e.material == "metal" then "impactMetal" elseif SOFT[e.material] then "impactSoft" else "impactHard"
	elseif t == "squeeze" then
		return if NECK[ground] then "squeezeNeck" else "squeezeArm"
	elseif t == "break" then
		return if e.breaks == "out" then "breakOut" else "breakArm"
	end
	return t
end

-- The gun an event is about: its own word first, then what that fighter holds.
function pick.gun(e, m): string?
	if type(e.weapon) == "string" then return e.weapon end
	local f = e.id and m[e.id]
	return f and f.weapon and f.weapon.id
end

-- The entry itself. What a gun does is listed for each gun: "rifle.magIn".
function pick.find(events, e, m)
	local g = m.player and m.player.grapple
	local name = pick.event(e, g and g.ground and g.ground.at)
	if not name then return nil end
	local gun = pick.gun(e, m)
	return gun and events[`{gun}.{name}`] or events[name]
end

-- A plain number, or one that follows the event's own.
function pick.amount(rule: any, number: number): number
	if type(rule) ~= "table" then return rule or 1 end
	local n = if rule.limit then math.min(rule.limit, number) else number
	local v = (rule.base or 0) + (rule.each or 0) * n
	if rule.most then v = math.min(rule.most, v) end
	return v * (rule.times or 1)
end

function pick.plays(layer, number: number): boolean
	return not (layer.over and number <= layer.over) and not (layer.under and number >= layer.under)
end

-- How far away a point is in metres, and how much to your right: -1 to 1.
function pick.where(me, point): (number, number)
	local dx, dz = point.x - me.pos.x, point.z - me.pos.z
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 1e-6 then return 0, 0 end
	return d, (dx * math.cos(me.yaw) - dz * math.sin(me.yaw)) / d
end

-- What is left of a layer's volume that far away.
function pick.fade(layer, far: number, perMetre: number): number
	if not layer.fades then return 1 end
	local keep = layer.keep or 0
	return keep + (1 - keep) / (1 + perMetre * far)
end

-- Sounds along a move of a gun that went from `before` to `now`, 0 to 1. Those marked `back` are for the way back.
function pick.moments(list, gun: string, before: number, now: number)
	local found = {}
	for _, s in list do
		if s.gun ~= gun then continue end
		if s.back then
			if before > s.at and now <= s.at then table.insert(found, s) end
		elseif before < s.at and now >= s.at then
			table.insert(found, s)
		end
	end
	return found
end

return pick
