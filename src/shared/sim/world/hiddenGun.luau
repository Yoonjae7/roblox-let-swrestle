-- One loaded pistol that lands on the floor in the middle of a fist fight, once a round.
-- Nobody starts with a gun there (Config.match.scenes: hiddenGun). It drops about as far from
-- one as from the other, never on top of them, and lies there until someone is free to take it.
local Config = require("../../Config")
local arena = require("./arena")
local weaponState = require("../combat/weaponState")
local paths = require("../opponent/paths")

local GUN, NEAR, BEST = "pistol", 1.3, 2.1 -- metres: never closer to anyone than NEAR, best about BEST away
local DROP = 2.6 -- how high it falls from; a lower roof makes it less

local hiddenGun = {}

local function away(p, q): number
	local dx, dz = p.x - q.x, p.z - q.z
	return math.sqrt(dx * dx + dz * dz)
end

-- A new round: when will it come?
function hiddenGun.hide(m)
	local scene = (Config.match.scenes :: any)[m.rounds.scene]
	local when = if m.rounds.mode == "match" and scene then scene.hiddenGun else nil
	m.hidden = nil
	if not when then return end
	m.hidden = { at = when[1] + (when[2] - when[1]) * m.rng() }
	-- Nothing to reload with: what is in it is all there is.
	for _, f in m.fighters do for kind in f.spare do f.spare[kind] = 0 end end
end

-- Somewhere open that both can get to equally fast.
function hiddenGun.fairSpot(m)
	local plan, a, b = paths.floorPlan(), m.player.pos, m.bot.pos
	local best, least = nil, math.huge
	for _, i in plan.cells do
		local at = paths.spot(plan, i)
		local s = { x = at.x, y = plan.height[i], z = at.z }
		local da, db = away(s, a), away(s, b)
		local near = math.min(da, db)
		if s.y > 0.3 then continue end -- not on top of a car
		local bad = math.abs(da - db) * 1.5 + math.abs(near - BEST) * 0.7 + (if near < NEAR then 20 else 0) + (if plan.cost[i] > 1 then 1.2 else 0) + m.rng() * 0.9
		if bad < least and paths.straight(a, s) and paths.straight(b, s) then least, best = bad, s end
	end
	return best or { x = (a.x + b.x) / 2, y = math.min(a.y, b.y), z = (a.z + b.z) / 2 }
end

function hiddenGun.step(m)
	local h = m.hidden
	if not h or h.item or m.rounds.phase ~= "fight" or m.rounds.t < h.at then return end
	local at, roof = hiddenGun.fairSpot(m), 9
	for _, b in arena.current.boxes do if (b :: any).roof then roof = math.min(roof, b.min.y) end end
	h.item = {
		kind = "gun", loose = true, flying = true, hidden = true, weapon = weaponState(GUN),
		pos = { x = at.x, y = math.min(at.y + DROP, roof - 0.15), z = at.z }, vel = { x = (m.rng() - 0.5) * 0.7, y = 0, z = (m.rng() - 0.5) * 0.7 },
		turn = m.rng() * 6.28, spin = 5.5, tumble = math.pi * 2, bounces = 0,
	}
	table.insert(m.items, h.item)
	m.emit({ type = "hiddenGun", weapon = GUN, point = at })
end

return hiddenGun
