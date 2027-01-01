-- Which entry of soundList belongs to an event of the match. Plain Luau, so it can be tested.
local pick = {}

-- Events that sound like another one.
local SAME = {
	kick = "hook", special = "hook", reach = "slip", clinch = "grab", headlock = "grab", madeRoom = "escape", caught = "grab",
	reversal = "grab", reversed = "escape", roll = "slip", moveUp = "slip", throwLoad = "slip", kneeBlock = "stuffed", throwBlocked = "stuffed",
	forcedIt = "grab", suplex = "grab", kept = "stuffed", lostPosition = "thrownOff", holdStart = "grab", throw = "grab", bellyFlop = "slam", wrench = "escape",
}
local SOFT = { mud = true, canvas = true, wood = true }
local GROUND = { concrete = "stepConcrete", mud = "stepMud" }

-- The name in soundList.events, or nil for no sound.
function pick.event(e): string?
	local t = e.type
	if t == "shieldHit" or t == "shieldBreak" or t == "healthHit" then
		if e.slam or e.blocked then return nil end
		if not (e.punch or e.kick or e.strike) then
			return if t ~= "healthHit" then t elseif e.headshot then "headshot" else "bodyHit"
		end
		local name = if t == "shieldHit" then "fistOnShield" elseif t == "shieldBreak" then "fistBreaksShield" else "fistOnHealth"
		return if e.part == "body" and t ~= "shieldBreak" then name .. "Body" else name
	elseif t == "punch" then
		return if e.name == "jab" or e.name == "cross" then e.name else "hook"
	elseif t == "footstep" then
		if e.quiet then return if e.surface == "mud" then "stepQuietMud" else "stepQuiet" end
		return GROUND[e.surface] or "stepHard"
	elseif t == "land" then
		return if e.surface == "mud" then "landMud" else "land"
	elseif t == "slam" then
		return if e.surface == "mud" then "slamMud" else "slam"
	elseif t == "gunLand" then
		return if e.hard then "gunLand" else "gunBounce"
	elseif t == "impact" then
		return if e.material == "metal" then "impactMetal" elseif SOFT[e.material] then "impactSoft" else "impactHard"
	end
	return SAME[t] or t
end

-- A plain number, or one that follows the event's own.
function pick.amount(rule: any, number: number): number
	if type(rule) ~= "table" then return rule or 1 end
	local n = if rule.limit then math.min(rule.limit, number) else number
	local v = (rule.base or 0) + (rule.each or 0) * n
	if rule.most then v = math.min(rule.most, v) end
	return v * (rule.times or 1)
end

return pick
