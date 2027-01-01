-- What the opponent knows. It never looks at the real state of the other fighter:
-- only at pictures of it that are as old as its reaction time, taken while it could
-- really see them, and at sounds a player would hear too.
local eyeHeight = require("../fighter/measure").eyeHeight
local paths = require("./paths")

local EVERY, KEEP = 1 / 40, 32 -- a new picture this often
local HEARS = {
	footstep = 13, shot = 60, reload = 9, magIn = 9, magOut = 9, land = 14, slide = 14, jump = 8, punch = 12, kick = 12,
	tackle = 12, dryFire = 8, pickUpGun = 8, pickUpAmmo = 8,
} :: { [string]: number }
local HURTS = { shieldHit = true, shieldBreak = true, healthHit = true }

local senses = {}

function senses.createSenses()
	return {
		pictures = {}, wait = 0,
		now = nil, -- the picture it is acting on: { seen, x, y, z, vx, vz, ... }, or nil
		last = nil, -- where it believes the other one is: { x, y, z, vx, vz, t, sure }
		sounds = {}, hurt = -9, seenFor = 0, hidden = 0, clock = 0,
	} :: any
end

local function see(me, foe, wide): boolean
	local dx, dz = foe.pos.x - me.pos.x, foe.pos.z - me.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if far > 2.2 and (-math.sin(me.yaw) * dx - math.cos(me.yaw) * dz) / far < math.cos(math.rad(wide)) then return false end
	if math.abs(foe.pos.y - me.pos.y) > math.max(2.5, far * 1.2) then return false end -- far above or below the screen
	local eye, tall = { x = me.pos.x, y = me.pos.y + eyeHeight(me), z = me.pos.z }, eyeHeight(foe)
	for _, y in { tall, tall * 0.62 } do
		if not paths.blockedLine(eye, { x = foe.pos.x, y = foe.pos.y + y, z = foe.pos.z }) then return true end
	end
	return false
end

-- Everything about someone that shows from the outside.
local function picture(foe, seen: boolean, t: number)
	local s, w, k = foe.fists, if foe.holstered then nil else foe.weapon, foe.tackle
	return {
		t = t, seen = seen, x = foe.pos.x, y = foe.pos.y, z = foe.pos.z, vx = foe.vel.x, vz = foe.vel.z, crouch = foe.crouch,
		armed = if w then w.id else nil, reloading = w ~= nil and w.reloading > 0, sprinting = foe.sprinting, down = foe.down,
		punching = s.punch >= 0 and s.stage ~= "back", block = s.block, charge = s.charge, stun = s.stun, open = s.open,
		felled = s.floored and foe.rising > 0.8, tired = foe.exhausted,
		diving = k ~= nil and not k.missed, flying = k ~= nil and k.flying and not k.missed, missed = k ~= nil and k.missed,
	}
end

function senses.sense(mind, me, foe, dt: number)
	local s, reaction = mind.senses, mind.skill.reaction
	s.clock += dt
	s.wait -= dt
	if s.wait <= 0 then
		s.wait += EVERY
		table.insert(s.pictures, picture(foe, not me.down and see(me, foe, mind.skill.sight), s.clock))
		if #s.pictures > KEEP then table.remove(s.pictures, 1) end
	end
	local now = nil
	for _, p in s.pictures do
		if p.t > s.clock - reaction then break end
		now = p
	end
	s.now = if now and now.seen then now else nil
	if s.now then
		s.seenFor += dt
		s.hidden = 0
		s.last = { x = now.x, y = now.y, z = now.z, vx = now.vx, vz = now.vz, t = now.t, sure = 1 }
	else
		s.seenFor = 0
		s.hidden += dt
	end
	while s.sounds[1] and s.sounds[1].at <= s.clock do
		local n = table.remove(s.sounds, 1)
		if not s.now then s.last = { x = n.x, y = 0, z = n.z, vx = 0, vz = 0, t = s.clock, sure = n.sure } end
	end
end

-- Where they are by now, going by the last picture and how they were moving.
function senses.guess(mind)
	local s = mind.senses
	local last = s.last
	if not last then return nil end
	local ahead = if s.now then (s.clock - last.t) * mind.skill.lead else math.min(0.5, s.clock - last.t)
	return { x = last.x + last.vx * ahead, y = last.y, z = last.z + last.vz * ahead }
end

-- Called for everything that happens in the match. me: whose mind it is.
function senses.hear(mind, me, match, e)
	if e.type == "turned" and e.id == me.id then mind.turned = e.by end -- thrown round: the view goes with it
	local who, from = e.by or e.id, nil
	for _, f in match.fighters do if f.id == who then from = f end end
	if not from or from == me then return end
	local s, rng = mind.senses, mind.rng
	local dx, dz = from.pos.x - me.pos.x, from.pos.z - me.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	local hit = e.id == me.id and HURTS[e.type] == true
	if hit then s.hurt = s.clock
	elseif e.quiet or not (far < (HEARS[e.type] or 0)) then return end
	local off = far * (if hit or e.type == "shot" then 0.1 else 0.18) -- your ears only tell you roughly
	local at = s.clock + mind.skill.reaction * 1.2
	local x = from.pos.x + (rng() * 2 - 1) * off
	local z = from.pos.z + (rng() * 2 - 1) * off
	table.insert(s.sounds, { at = at, x = x, z = z, sure = 0.6 })
	if #s.sounds > 12 then table.remove(s.sounds, 1) end
end

return senses
