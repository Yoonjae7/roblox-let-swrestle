-- Empty hands: left click punches, Q kicks, holding F guards, and a tap on A, D, S or C behind
-- the guard slips, leans back or ducks. cmd.special names one from the strike wheel.
--
-- On f.fists, for everyone else to read:
--   punch    -1, or the number of the strike on its way, counted from 0 (kicks too)
--   strike, hand, stage ("load" | "drive" | "back"), t   which one and how far
--   charge   0 to 1 while a heavy one is held
--   block    0 to 1     slip   { dir, t, name } or nil (dir -1 left, 1 right, 0 back or duck)
--   stun     seconds left dazed     daze   0 to 100 towards it
--   open     seconds left in which hits ON THIS FIGHTER count as counters
--   legs     0 to 1, how sore they are     floored   lying after a knockdown
--   hurt     the last hit taken, for the body to show
-- What a strike does when it arrives is in fistsHits.luau.
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")
local hands = require("./hands")
local hits = require("./fistsHits")

local fists = {}

-- In the web game's order: `punch` is a place in this list, counted from 0.
fists.STRIKE_NAMES = {
	"jab", "cross", "hook", "uppercut", "overhand", "middle", "low", "high", "push", "knee",
	"superman", "flyknee", "backfist", "backkick",
}
fists.SPECIALS = { "superman", "backfist", "flyknee", "backkick" }

local CLICK_MEMORY = 0.22
local NUMBER = {} -- name to its number, from 0
for i, name in fists.STRIKE_NAMES do NUMBER[name] = i - 1 end
local POWERLESS = { knee = true, push = true } -- these can't be held to load them
for _, name in fists.SPECIALS do POWERLESS[name] = true end
local MEETS_DIVE = { knee = true, uppercut = true, flyknee = true }

local drop = hits.drop

-- Enough breath for one from the wheel?
function fists.canSpecial(f, name: string): boolean
	return not f.exhausted and f.stamina >= Config.strikes[name].stamina
end

-- Someone diving at your legs, or nil.
function fists.diving(match, f)
	for _, o in match.fighters do
		if o ~= f and o.tackle and not o.tackle.missed and not o.grapple and hands.inFront(f, o, 3.4, 70) and hands.inFront(o, f, 3.4, 45) then return o end
	end
	return nil
end

-- Daze, soreness, staggers and shoves wear off, whatever you are doing.
local function recover(f, s, dt)
	local F, M = Config.fists, Config.movement
	s.stun = math.max(0, s.stun - dt)
	s.open = math.max(0, s.open - dt)
	s.stagger = math.max(0, s.stagger - dt)
	s.legs = math.max(0, s.legs - F.legsFade * dt)
	s.dazeWait -= dt
	if s.dazeWait <= 0 then s.daze = math.max(0, s.daze - F.dazeFade * dt) end
	if s.floored and not (f.rising > 0) then s.floored = false end
	if s.hurt then
		s.hurt.t += dt
		if s.hurt.t > s.hurt.time then s.hurt = nil end
	end
	local p = s.shove
	if p then -- slid back by a hit: a blink of contact first, then quick
		p.t += dt
		local k = math.min(1, dt * 11) * math.clamp((p.t - 0.014) / 0.04, 0, 1)
		local x, z = p.x * k, p.z * k
		f.pos.x += x
		f.pos.z += z
		p.x -= x
		p.z -= z
		collision.resolveCircle(f.pos, f.vel, M.radius, arena.current.boxes, M.stepHeight)
		if p.t > 0.06 and math.sqrt(p.x * p.x + p.z * p.z) < 0.004 then s.shove = nil end
	end
	s.pace = (if s.stun > 0 then F.stunPace else 1) * (1 - F.legsSlow * math.min(1, s.legs))
end

-- Seconds until the strike on its way is fully back. Before it has landed: long.
local function leftOf(s): number
	return if s.stage == "back" then Config.strikes[s.strike].back + s.late - s.t else 9
end

-- A press: which strike does it mean, and did it come on the beat?
local function ask(f, s, cmd, kick, match)
	local F, low, side = Config.fists, cmd.pitch < -Config.fists.lookDown, math.sign(cmd.right)
	if kick then
		local near = hands.closest(match, f, F.kneeFrom, F.angle)
		local strike = if fists.diving(match, f) or (near and not low and not (cmd.forward > 0)) then "knee"
			elseif cmd.forward > 0 and not low then "push"
			elseif low then "low"
			else "middle"
		s.want = { strike = strike, hand = if side < 0 and strike ~= "knee" then "L" else "R", aim = if strike == "low" then "legs" else "body" }
		s.kickClick, s.click = CLICK_MEMORY, 0
	else
		local other = if (s.rest < F.comboTime or s.punch >= 0) and s.hand == "R" then "L" else "R"
		-- No strike named: the plain combination.
		local strike = if cmd.forward < 0 then "uppercut" elseif side ~= 0 then "hook" elseif cmd.forward > 0 then "overhand" else nil
		local hand = if side ~= 0 and cmd.forward >= 0 then (if side < 0 then "L" else "R") else other
		s.want = { strike = strike, hand = hand, aim = if low then "body" else "head" }
		s.click, s.kickClick = CLICK_MEMORY, 0
	end
	if s.punch < 0 then return end
	-- Too early: it still comes, but only after the last one is all the way back.
	local left = leftOf(s)
	if left > F.beatEarly then s.mashed = true end
	if kick then s.kickClick += math.min(0.5, left) else s.click += math.min(0.5, left) end
end

-- One from the wheel. It waits for the strike before it to come back.
local function askSpecial(f, s, name, match)
	if not table.find(fists.SPECIALS, name) then return end
	if not fists.canSpecial(f, name) then
		match.emit({ type = "tooTired", id = f.id })
		return
	end
	s.want = { strike = name, hand = "R", aim = Config.strikes[name].aim }
	s.kickClick = CLICK_MEMORY + math.min(0.5, if s.punch < 0 then 0 else leftOf(s))
	s.click = 0
end

local function begin(f, s, match)
	local F, want = Config.fists, s.want
	local onBeat = s.rest <= F.beatLate and not s.mashed
	local strike, hand = want.strike, want.hand
	s.flow = if onBeat then math.min(F.flowMost, s.flow + 1) else 0
	if not strike then -- the plain combination; on the beat it goes on with another cross
		local n = if s.rest < F.comboTime then s.next else 0
		local p = F.punches[n + 1] or F.punches[if onBeat then 2 else 1]
		strike, hand = p.name, p.hand
		s.next = if n >= #F.punches then (if onBeat then 2 else 1) else n + 1
	else
		s.next = if Config.strikes[strike].kick then 0 elseif hand == "R" then 2 else 1 -- carry on from the other hand
	end
	local p = Config.strikes[strike]
	local mash = if s.mashed then F.mashStamina elseif onBeat then F.flowStamina else 1
	local target = hands.closest(match, f, p.from or F.stepInFrom, F.angle)
	s.punch, s.strike, s.hand, s.aim = NUMBER[strike], strike, hand, want.aim
	s.stage, s.t, s.landed, s.result = "load", 0, false, nil
	s.power, s.late, s.charge, s.loading = 0, 0, 0, 0
	s.want, s.click, s.kickClick = nil, 0, 0
	s.weak, s.mashed = if s.mashed then F.mashDamage else 1, false
	s.up, s.target = F.handsUpTime, if target then target.id else nil
	hands.tire(f, p.stamina * mash)
	if p.special then match.emit({ type = "special", id = f.id, name = strike }) end
end

-- To the distance this strike is thrown from: in quickly, or a little back out.
local function stepIn(f, s, p, dt, match)
	local F = Config.fists
	local o = hands.closest(match, f, p.from or F.stepInFrom, F.angle)
	if not o or not f.grounded then return end
	s.target = o.id
	local dx, dz = o.pos.x - f.pos.x, o.pos.z - f.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if far == 0 then far = 1 end
	local to = p.to + (if p.line == "straight" and s.aim == "head" then F.gloveRoom * o.fists.block else 0)
	local leap = if p.from then math.min(1, s.loading / 0.12) else 1 -- a leap gathers speed first
	local go = math.clamp(far - to, -1.3 * dt, p.step * (1 + s.power * 0.4) * leap * dt)
	f.pos.x += (dx / far) * go
	f.pos.z += (dz / far) * go
end

-- Loading. True once it goes on its way.
local function load(f, s, cmd, dt, pace, match): boolean
	local F, p = Config.fists, Config.strikes[s.strike]
	s.t += dt * pace
	s.loading += dt
	stepIn(f, s, p, dt, match) -- the feet go first
	local held = (if p.kick then cmd.kick else cmd.fire) and not POWERLESS[s.strike]
	if held and s.loading > F.holdTime then -- keep it cocked
		if s.charge == 0 then -- a jab isn't worth loading, and a held middle kick goes to the head
			if s.strike == "jab" then
				s.strike, s.hand, s.next = "cross", "R", 2
			elseif s.strike == "middle" then
				s.strike, s.aim = "high", "head"
			end
			s.punch = NUMBER[s.strike]
			p = Config.strikes[s.strike]
		end
		s.charge = math.min(1, math.max(0.01, (s.loading - F.holdTime) / F.chargeTime))
		s.moveSpeed = F.chargeSpeed
		s.t = math.min(s.t, p.load)
		if cmd.block then -- think better of it: a feint
			drop(s)
			s.rest = 9
			return false
		end
		if s.loading < F.holdTime + F.chargeMost then return false end
	end
	-- Up to here a held button might still become a heavy one, so a tap goes on its way at once.
	if s.t < p.load or (held and s.loading <= F.holdTime) then
		s.t = math.min(s.t, p.load)
		return false
	end
	s.power, s.charge, s.stage, s.t = s.charge, 0, "drive", 0
	if s.power > 0 then hands.tire(f, F.chargeStamina * s.power) end
	match.emit({ type = if p.kick then "kick" else "punch", id = f.id, name = s.strike, hand = s.hand, power = s.power, aim = s.aim })
	return true
end

-- Loading, on its way, landing, and snapping back.
local function advance(f, s, cmd, dt, match)
	local F = Config.fists
	local pace = (if f.exhausted then F.tiredPace else 1) * (1 + F.flowSpeed * s.flow) * (if s.stun > 0 then 0.8 else 1)
	s.up = F.handsUpTime
	s.moveSpeed = if Config.strikes[s.strike].kick then F.kickSpeed else F.punchSpeed
	if s.stage == "load" then
		if not load(f, s, cmd, dt, pace, match) then return end
	else
		s.t += dt * (if s.stage == "back" then pace else math.max(pace, 0.8))
	end

	local p = Config.strikes[s.strike]
	if s.stage == "drive" then
		stepIn(f, s, p, dt, match)
		if s.t < p.drive then return end
		s.stage, s.t = "back", 0
		if not s.landed then hits.land(f, s, p, match) end
	end
	local left = p.back + s.late - s.t
	if left <= 0 or (s.want and not s.mashed and left <= F.beatEarly * 0.85) or (cmd.block and s.t > p.back * 0.45 and not s.want) then
		s.punch, s.strike, s.moveSpeed = -1, nil, nil
		s.rest = if left > 0 then 0 else -left
	end
end

-- Arms up or down. Only a guard raised from down can parry.
local function guard(s, cmd, dt)
	local F, was = Config.fists, s.block
	local blocking = cmd.block and s.punch < 0 and not s.want and s.reach == nil
	if blocking then
		if was == 0 then s.guardFor = 0 end
		s.guardFor += dt
		s.up = F.handsUpTime
	elseif was == 0 then
		s.lowered += dt
	end
	s.block = math.clamp(was + (if blocking then dt else -dt) / F.blockTime, 0, 1)
	if was > 0 and s.block == 0 then s.lowered = 0 end
end

-- Hands up and someone near: the body squares up to them, wherever you look.
local function face(f, s, match)
	local o = if s.up > 0 or s.punch >= 0 then hands.closest(match, f, Config.fists.squareFrom, 60) else nil
	if not o then
		s.face = nil
		return
	end
	local off = math.atan2(-(o.pos.x - f.pos.x), -(o.pos.z - f.pos.z)) - f.yaw
	s.face = f.yaw + math.atan2(math.sin(off), math.cos(off))
end

function fists.stepFists(f, cmd, dt: number, match)
	local F, s = Config.fists, f.fists
	if f.down then
		if not s.fresh then
			hands.resetFists(f)
			s.fresh = true
		end
		return
	end
	s.fresh = false
	recover(f, s, dt)

	local side, back = math.sign(cmd.right), cmd.forward < -0.5
	local pressed, kicked = cmd.fire and not s.held, cmd.kick and not s.kicked
	local tapped = if side ~= s.side then side else 0
	local leaned, ducked = back and not s.backed, cmd.crouch and not s.crouched
	s.held, s.kicked, s.side, s.backed, s.crouched = cmd.fire == true, cmd.kick == true, side, back, cmd.crouch == true
	s.click -= dt
	s.kickClick -= dt
	s.rest += dt
	s.up = math.max(0, s.up - dt)
	if not hands.handsFree(f) or f.sliding then
		drop(s)
		s.block, s.click, s.kickClick, s.slip, s.face = 0, 0, 0, nil, nil
		if not f.holstered then s.up = 0 end
		return
	end

	if cmd.special and cmd.special ~= "" then
		askSpecial(f, s, cmd.special, match)
	elseif pressed or kicked then
		ask(f, s, cmd, kicked, match)
	end
	guard(s, cmd, dt)
	if s.slip then
		s.slip.t += dt
		if s.slip.t >= F.slipTime then s.slip = nil end
	end
	if s.block > 0.3 and s.punch < 0 and not s.slip and not f.exhausted and (tapped ~= 0 or leaned or ducked) and f.grounded then
		local name = if ducked then "duck" elseif tapped < 0 then "left" elseif tapped > 0 then "right" else "back"
		s.slip = { dir = if ducked then 0 else tapped, t = 0, name = name }
		hands.tire(f, F.slipStamina)
		match.emit({ type = "slip", id = f.id, name = name })
	end
	if s.punch < 0 and s.want and s.stagger <= 0 then begin(f, s, match) end
	if s.punch >= 0 then advance(f, s, cmd, dt, match) end
	if s.click <= 0 and s.kickClick <= 0 then s.want = nil end
	face(f, s, match)
end

-- They dive onto your knee or uppercut. True when it catches them.
function fists.meetDive(match, diver, f): boolean
	local F, s = Config.fists, f.fists
	if s.punch < 0 or not MEETS_DIVE[s.strike] or not hands.handsFree(f) or not hands.inFront(f, diver, 9, 70) then return false end
	local p = Config.strikes[s.strike]
	local due = if s.stage == "load" then p.load - s.t + p.drive elseif s.stage == "drive" then p.drive - s.t else -s.t
	if due > F.diveEarly or due < -F.diveLate then return false end
	diver.tackle = nil
	s.landed, s.target, s.aim = true, diver.id, "head"
	if s.stage ~= "back" then s.stage, s.t = "back", 0 end
	diver.vel.x *= 0.2
	diver.vel.z *= 0.2
	hits.hit(f, diver, s, p, match, false, true)
	return true
end

return fists
