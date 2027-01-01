-- What happens when a strike arrives: missed, slipped, parried, blocked or a hit, and what a hit does.
-- Split off from fists.luau, which decides when one arrives.
local Config = require("../../Config")
local damage = require("./damage")
local hands = require("./hands")

local hits = {}

local GET_UP = 1.05 -- the same as GET_UP_TIME in grapple/tackle
local HEIGHT = { head = 1.62, body = 1.18, legs = 0.6 }

-- The strike on its way is called off.
function hits.drop(s)
	s.punch = -1
	s.strike, s.want, s.target, s.moveSpeed = nil, nil, nil, nil
	s.charge, s.loading = 0, 0
end

-- Which side it comes from: 1 = the attacker's right. A back fist comes round from the other side.
local function sideOf(s): number
	return (if s.hand == "L" then -1 else 1) * (if Config.strikes[s.strike].across then -1 else 1)
end

-- Straight ones are slipped to either side, a hook only by going away from it; leaning back takes the
-- head out of reach of every punch and kick to it; ducking goes under all but the rising ones.
local function evades(o, s, p): boolean
	local F, slip = Config.fists, o.fists.slip
	if not slip or slip.t < F.slipFrom or slip.t > F.slipUntil or s.aim == "legs" then return false end
	if slip.name == "back" then return s.aim == "head" or (p.line == "straight" and not p.kick) end
	if s.aim ~= "head" then return p.kick == true and p.line == "straight" and slip.dir ~= 0 end
	if slip.name == "duck" then return p.line ~= "rising" end
	return p.line == "straight" or (p.line == "round" and slip.dir == sideOf(s)) or (p.line == "rising" and slip.dir ~= 0)
end

-- From one to the other on the floor: direction and distance. Never divides by 0.
local function toward(from, to): (number, number, number)
	local dx, dz = to.pos.x - from.pos.x, to.pos.z - from.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if far == 0 then far = 1 end
	return dx / far, dz / far, far
end

-- Where it lands, in the world.
local function spot(f, o, s)
	local x, z = toward(o, f)
	-- To the attacker's right: a hook lands on the side of the head it comes from.
	local round = if Config.strikes[s.strike].line == "round" then sideOf(s) * 0.14 else 0
	return { x = o.pos.x + x * 0.17 + z * round, y = o.pos.y + HEIGHT[s.aim] - 0.35 * o.crouch, z = o.pos.z + z * 0.17 - x * round }
end

local function hurt(o, s, power, dir, blocked)
	local t = o.fists
	t.up = Config.fists.handsUpTime
	t.hurt = {
		t = 0, time = 0.34 + 0.34 * math.min(1.6, power), name = s.strike, part = s.aim, line = Config.strikes[s.strike].line,
		side = sideOf(s), power = power, blocked = blocked, dir = dir, stage = if t.hurt then (t.hurt.stage or 0) + 1 else 0,
	}
end

local function shove(o, dir, far)
	local p = o.fists.shove
	o.fists.shove = { x = (if p then p.x else 0) + dir.x * far, z = (if p then p.z else 0) + dir.z * far, t = 0 }
end

local function knockDown(o, f, match, info)
	local t, kept = o.fists, o.fists.hurt
	hands.resetFists(o)
	t.floored = true
	t.fell = { name = info.name, side = if kept then kept.side else 1, line = if kept then kept.line else "straight", legs = 0 }
	o.rising = Config.fists.floorTime + GET_UP
	o.riseTime = o.rising
	o.tackle, o.sliding, o.holstered, o.aim, o.crouch = nil, false, true, 0, 0
	o.vel.x, o.vel.z = 0, 0
	if o.weapon then o.weapon.reloading, o.weapon.inspecting = 0, 0 end
	o.yaw = math.atan2(-(f.pos.x - o.pos.x), -(f.pos.z - o.pos.z)) -- falls away from the one who hit them
	o.bodyYaw = o.yaw
	match.emit({ type = "knockdown", id = o.id, by = f.id, name = info.name, point = info.point })
end

-- f's strike lands on o. covered: into their guard. dive: they were diving onto it.
function hits.hit(f, o, s, p, match, covered: boolean, dive: boolean?)
	local F, t = Config.fists, o.fists
	local counter, shielded = t.open > 0 or dive == true, o.shield > 0
	local x, z = toward(f, o)
	local dir = { x = x, z = z }
	local info = { by = f.id, point = spot(f, o, s), normal = { x = -x, y = 0, z = -z }, punch = s.strike, name = s.strike, part = s.aim, kick = p.kick == true } :: any
	local grow = (1 + F.flowDamage * s.flow) * (s.weak or 1) * (if f.exhausted then F.tiredDamage else 1) * (if s.stun > 0 then 0.7 else 1)
	local amount = p.damage * grow * (1 + F.chargeDamage * s.power) * (if s.aim == "body" and not p.kick then F.bodyDamage else 1)
	if counter then amount *= if dive then F.diveDamage else F.counterDamage end
	local weight = p.weight * (1 + 0.6 * s.power) * (if counter then 1.25 else 1) * (if f.exhausted then 0.7 else 1)
	s.weight, s.result = weight, if covered then "blocked" else "hit"
	info.power = math.min(1, 0.2 + 0.55 * weight) -- how big it looks: a jab about 0.4, a head kick 1

	if covered then
		amount *= if o.exhausted then F.tiredLetsThrough else F.blockLetsThrough + (F.heavyLetsThrough - F.blockLetsThrough) * s.power
		info.blocked = true
		t.up = F.handsUpTime
		hands.tire(o, F.blockStamina * (0.6 + 0.6 * weight))
		local event = table.clone(info)
		event.type, event.id = "blocked", o.id
		match.emit(event)
		hurt(o, s, weight * 0.4, dir, true)
		shove(o, dir, p.push * (if p.name == "push" then 0.7 else 0.8))
		damage.applyDamage(o, amount, info, match.emit)
		return
	end

	info.weight, info.counter = weight, counter
	if counter then
		match.emit({ type = "counter", id = o.id, by = f.id, name = s.strike, point = info.point, dive = dive == true })
		t.open = math.min(t.open, 0.4)
	end
	hurt(o, s, weight, dir, false)
	shove(o, dir, p.push * (1 + 0.5 * s.power))
	t.stagger = math.max(t.stagger, F.staggerTime + F.staggerWeight * weight)
	-- Clean hits stop what they were about to throw, unless it's already on its way.
	if t.punch >= 0 and (t.stage == "load" or (weight > 0.8 and t.stage == "back")) then hits.drop(t) end
	t.slip = nil
	if s.aim == "body" then hands.tire(o, (p.tires or F.bodyTires * p.weight) * (1 + s.power)) end
	if s.aim == "legs" then t.legs = math.min(1, t.legs + p.legs * (1 + s.power) * (if counter then 1.4 else 1)) end
	damage.applyDamage(o, amount, info, match.emit)
	if o.down or (s.aim ~= "head" and not dive) then return end

	-- The head: dazed already means down; otherwise it adds up.
	local daze = (if dive then math.max(F.diveDaze, p.daze) else p.daze * grow * (1 + F.chargeDaze * s.power) * (if counter then F.counterDaze else 1))
		* (if shielded then F.dazeShield else 1)
	t.dazeWait = F.dazeWait
	if o.grounded and (t.stun > 0 or t.daze + daze >= F.flashDaze) then
		knockDown(o, f, match, info)
		return
	end
	t.daze += daze
	if t.daze < F.dazeFrom then return end
	t.daze, t.stun = 0, F.stunTime
	hits.drop(t)
	match.emit({ type = "stunned", id = o.id, by = f.id, name = s.strike, point = info.point })
end

-- The strike is all the way out: what did it meet?
function hits.land(f, s, p, match)
	local F, o = Config.fists, hands.closest(match, f, p.reach, Config.fists.angle)
	s.landed = true
	if not o then -- into the air
		s.target, s.result = nil, "missed"
		if p.heavy or s.power > 0.5 then s.open = math.max(s.open, F.whiffTime) end
		match.emit({ type = "missed", id = f.id, name = s.strike })
		return
	end
	s.target = o.id
	local t = o.fists
	if evades(o, s, p) then
		s.open, s.late, s.result = F.counterTime, 0.1, "missed"
		match.emit({ type = "evade", id = o.id, by = f.id, name = t.slip.name, point = spot(f, o, s) })
		return
	end
	local covered = t.block > 0.5 and s.aim ~= "legs" and hands.inFront(o, f, 9, F.blockAngle)
	if covered and t.guardFor <= F.parryTime and t.lowered >= F.parryRest then
		s.open, s.late, s.result = F.counterTime, 0.16, "parried"
		t.up = F.handsUpTime
		match.emit({ type = "parry", id = o.id, by = f.id, name = s.strike, point = spot(f, o, s), kick = p.kick == true })
		return
	end
	hits.hit(f, o, s, p, match, covered)
end

return hits
