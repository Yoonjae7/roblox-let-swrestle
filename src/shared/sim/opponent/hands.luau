-- Fighting with empty hands: coming in, throwing combinations, covering up,
-- reading the other one's punches, and diving for the legs when the moment is right.
local Config = require("../../Config")
local canSpecial = require("../combat/fists").canSpecial
local handsFree = require("../combat/hands").handsFree
local eyeHeight = require("../fighter/measure").eyeHeight
local incoming = require("../grapple/tackle").incoming
local lookAt = require("./aiming").lookAt
local moving = require("./moving")
local guess = require("./senses").guess

local press = moving.press
local TIMERS = { "rest", "gap", "hold", "tap", "guard", "slip", "tackleRest", "think", "back" }
local CLOSE_RANGE, CLOSE_TIMES = { 1.35, 2.0 }, { 0.5, 1.3 }

local hands = {}

-- Not there until they are decided: press, jumpOn, leap.
function hands.createHands()
	return {
		rest = 0.4, left = 0, gap = 0, hold = 0, tap = 0, guard = 0, slip = 0, slipSide = 1, slipKind = 0, tackleRest = 1.2, clinchRest = 1, think = 0,
		saw = false, body = false, back = 0, ran = false, was = false, slipped = false, opening = false,
	} :: any
end

local function between(range, r: number): number
	return range[1] + (range[2] - range[1]) * r
end

-- Someone dives at the legs: once per dive, it either sees it in time or it doesn't.
function hands.answerDive(mind, me, match, cmd)
	local now, rng, skill = mind.senses.now, mind.rng, mind.skill
	if not now or not (now.diving or (now.sprinting and now.armed == nil)) then
		mind.dive = nil
		return
	end
	local dx, dz = now.x - me.pos.x, now.z - me.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if now.diving and not now.flying then
		if not mind.dive then
			local read = rng() < skill.ground.sprawl * (if me.exhausted then 0.4 else 1)
			mind.dive = { read = read, knee = rng() < skill.hands.kneeUp }
		end
		local dive = mind.dive
		if not dive.read or dive.done then return end
		if dive.knee and handsFree(me) and me.fists.punch < 0 and far < 2.4 then
			dive.done, cmd.block, cmd.kick = true, false, true
		elseif incoming(match, me) then
			dive.done, cmd.defend = true, true
			cmd.aim = rng() < skill.ground.neck
		end
		return
	end
	-- A flying one can't be sprawled, only side-stepped.
	local speed = math.sqrt(now.vx * now.vx + now.vz * now.vz)
	local toMe = -(now.vx * dx + now.vz * dz) / (far * (if speed == 0 then 1 else speed))
	if far > 5 or not (toMe >= 0.85) then return end
	if not mind.dive then
		local read = rng() < skill.ground.sprawl * 0.8
		mind.dive = { read = read, side = if rng() < 0.5 then -1 else 1 }
	end
	local side = mind.dive.side
	if mind.dive.read and side then press(cmd, mind.aim.yaw, -dz / far * side, dx / far * side) end
end

-- Puts the gun away. True once the hands are free.
function hands.handsUp(mind, me, cmd): boolean
	if not me.holstered and me.weapon then
		if mind:once("holster", 0.45) then cmd.toggleHolster = true end
		return false
	end
	return me.holsterBlend == 1
end

local function dive(h, H, cmd, rng)
	cmd.tackle = true
	if H.tell ~= 0 then cmd.tell = H.tell end -- sinks down first, so you can see it coming
	h.tackleRest, h.left = between(H.tackleRest, rng()), 0
end

-- Still too far away, or out of sight: go there.
local function comeIn(mind, me, match, cmd, dt, at, far)
	local h, H, rng, now = mind.hands, mind.skill.hands, mind.rng, mind.senses.now
	h.left = 0
	local way = moving.wayTo(mind, me, at, dt, 0.6)
	if way then
		local x, z = way.x, way.z
		if now and now.armed and far > 4.5 then -- not straight down the barrel
			local s = math.sin(match.time * 5 + mind.phase) * 0.55
			x, z = x - z * s, z + x * s
		end
		press(cmd, me.yaw, x, z)
		local ahead = -math.sin(me.yaw) * way.x - math.cos(me.yaw) * way.z
		if ahead > 0.8 and me.stamina > 34 then
			cmd.sprint, cmd.forward = true, 1
		elseif ahead < 0.5 then
			mind.turnTo = math.atan2(-way.x, -way.z)
		end
	end
	if now and me.sprinting and far < 4.1 and not h.ran then -- a flying tackle, if the way is clear
		h.ran = true
		if h.tackleRest <= 0 and rng() < H.flying * (if now.reloading or now.block > 0.5 then 1.8 else 1) and me.stamina > 45 then dive(h, H, cmd, rng) end
	end
	if far > 5 then h.ran = false end
end

-- What they are doing, and whether to cover, slip or go.
local function read(mind)
	local h, H, rng, s = mind.hands, mind.skill.hands, mind.rng, mind.senses
	local now = s.now
	if now.punching and not h.saw then -- they start to swing: cover, slip, or dive under it
		local r = rng()
		if r < H.slip then
			h.slip, h.slipped, h.slipKind = 0.42, false, rng()
			h.slipSide = if rng() < 0.5 then -1 else 1
			h.rest = math.min(h.rest, 0.2)
		elseif r < H.slip + H.guard then
			h.guard = between(H.hold, rng())
		end
	elseif s.clock - s.hurt < 0.12 and h.guard <= 0 and h.left <= 0 and rng() < H.guard * 0.5 then
		h.guard = between(H.hold, rng())
	end
	if h.saw and not now.punching and rng() < H.counter then h.guard, h.rest = 0, 0 end -- it's over: now you
	h.saw = now.punching
	local opening = now.open > 0 or now.stun > 0 or now.missed or now.reloading
	if opening and not h.opening and rng() < 0.25 + H.counter * 0.75 then
		h.guard, h.rest, h.left = 0, 0, math.max(h.left, H.combo[2])
	end
	h.opening = opening
end

-- From the wheel, one of `names` it has the breath for. False when there is none.
local function special(mind, me, cmd, names): boolean
	local h, rng, can = mind.hands, mind.rng, {}
	for _, n in names do
		if canSpecial(me, n) and me.stamina > Config.strikes[n].stamina + 14 then table.insert(can, n) end
	end
	if #can == 0 then return false end
	cmd.special = can[math.floor(rng() * #can) + 1]
	cmd.forward, cmd.right, cmd.sprint, h.body = 0, 0, false, false
	h.left, h.rest = 0, between(mind.skill.hands.rest, rng()) + 0.6
	return true
end

-- Which strike, and how hard.
local function strike(mind, me, cmd, far)
	local h, H, rng, now = mind.hands, mind.skill.hands, mind.rng, mind.senses.now
	local reach = Config.fists.reach
	if h.rest > 0 then
		h.leap = nil
	elseif far > 1.9 and far < 2.6 and now.armed == nil then -- a leap to get in, now and then
		if h.leap == nil then h.leap = rng() < H.special * 1.5 end
		if h.leap then
			h.leap = false
			if special(mind, me, cmd, { "superman", "flyknee" }) then return end
		end
	end
	if h.left <= 0 then
		if h.rest > 0 or far > reach + 0.55 then return end
		h.left = math.floor(between(H.combo, rng()) + 0.5)
		h.rest = between(H.rest, rng())
		if rng() < H.feint then -- steps in, steps out
			h.back, h.left = 0.25, 0
			return
		end
	end
	if far > reach + 0.5 then return end -- keep walking in
	-- The direction keys pick the strike, so the feet stop for the moment of the click.
	h.left -= 1
	h.body = rng() < H.body
	cmd.forward, cmd.right, cmd.sprint = 0, 0, false
	local dazed = now.stun > 0
	if (dazed or h.left <= 0) and rng() < H.special * (if dazed then 3 else 1) -- to end it with
		and special(mind, me, cmd, if dazed then { "flyknee", "backfist", "superman" } else { "backfist", "backkick" }) then return end
	local big = rng() < H.heavy and (h.left <= 0 or dazed or now.open > 0)
	local r = rng()
	if rng() < H.kick then
		h.press = "kick"
		h.tap = if big and far > 0.95 then 0.4 else 0.04 -- held: to the head
		if (far > 1.15 and r < 0.25) or now.charge > 0.2 then cmd.forward, h.tap = 1, 0.04 end -- push them off
		h.body = r > 0.6 -- looking down: at the legs
	else
		h.press = "fire"
		h.tap = if big then between(H.load, rng()) else 0.04
		if r < H.angles then -- hook, uppercut, overhand
			local pick = rng()
			if pick < 0.4 then cmd.right = if rng() < 0.5 then -1 else 1
			elseif pick < 0.75 then cmd.forward = -1
			else cmd.forward = 1 end
		end
	end
	cmd[h.press] = true
	if h.left <= 0 then
		h.rest = between(H.rest, rng())
		if rng() < 0.45 then h.back = 0.25 + rng() * 0.3 end
	end
end

function hands.brawl(mind, me, match, cmd, dt: number)
	local h, H, rng, now, at = mind.hands, mind.skill.hands, mind.rng, mind.senses.now, guess(mind)
	local free = hands.handsUp(mind, me, cmd)
	local dx, dz = at.x - me.pos.x, at.z - me.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if far == 0 then far = 1 end
	local x, z = dx / far, dz / far
	for _, k in TIMERS do h[k] -= dt end
	lookAt(mind, me, { x = at.x, y = at.y + (if h.body then 0.75 else 1.5), z = at.z }, eyeHeight(me), dt)
	if h.tap > 0 then cmd[h.press or "fire"] = true end -- still holding the button
	local spent, punching = me.exhausted or me.stamina < 16, me.fists.punch >= 0
	if h.was and not punching and h.left > 0 then h.gap = if rng() < H.beat then 0 else 0.1 + rng() * 0.2 end -- the next one on the beat, or a little late
	h.was = punching

	if far > 2.5 or not now then
		comeIn(mind, me, match, cmd, dt, at, far)
		return
	end
	read(mind)

	if now.felled then -- on the floor: jump on them, or let them stand up into a big one
		if h.jumpOn == nil then h.jumpOn = rng() < H.jumpOn end
		if h.jumpOn and me.stamina > 20 then
			if far < 1.9 and mind.aim.off < 0.5 and mind:once("jumpOn", 0.5) then cmd.tackle = true
			elseif far > 1.2 then press(cmd, me.yaw, x, z) end
			return
		end
		h.left, h.rest, h.back = 0, math.max(h.rest, 0.15), math.max(h.back, 0.1)
	else
		h.jumpOn = nil
	end
	if me.fists.stun > 0 then -- dazed: cover up and get away
		cmd.block, h.left = true, 0
		press(cmd, me.yaw, -x, -z)
		return
	end

	-- Diving for the legs
	if h.think <= 0 and free and not punching and h.tap <= 0 then
		h.think = 0.22
		local moment = if now.felled then 1.6 elseif now.stun > 0 then 0.9 elseif now.block > 0.5 then 0.75 elseif now.punching then 0.65
			elseif now.tired or now.reloading then 0.8 else 0.16
		if h.tackleRest <= 0 and far > 1.0 and far < 2.6 and me.stamina > 38 and mind.aim.off < 0.3 and rng() < H.tackle * moment then
			dive(h, H, cmd, rng)
			return
		end
	end

	-- By the neck: mostly when they hide behind their guard
	if me.fists.reach then
		cmd.aim = true
		return
	end
	h.clinchRest -= dt
	if h.clinchRest <= 0 and free and not punching and h.tap <= 0 and far < 1.7 and me.stamina > 30 and mind.aim.off < 0.4 then
		h.clinchRest = 0.3
		if rng() < H.clinch * (if now.block > 0.5 then 2.2 elseif now.stun > 0 then 1.5 elseif now.punching then 0.2 else 0.6) then
			h.clinchRest, h.left, cmd.aim = 3 + rng() * 3, 0, true
			return
		end
	end

	-- Feet
	if h.slip > 0 then -- guard up, then one tap to a side, back or down
		cmd.block = true
		if not h.slipped and me.fists.block > 0.35 and not punching then
			h.slipped = true
			if h.slipKind < 0.2 then cmd.crouch = true elseif h.slipKind < 0.4 then cmd.forward = -1 else cmd.right = h.slipSide end
		end
		if h.slip < 0.12 then h.left = math.max(h.left, if now.open > 0 then H.combo[2] else 0) end
		return
	end
	if spent or h.back > 0 then
		local side = mind.legs.side * 0.7
		press(cmd, me.yaw, -x - z * side, -z + x * side)
	elseif h.left > 0 or h.rest < 0.12 then
		if far > Config.fists.reach * 0.72 then press(cmd, me.yaw, x, z) end
	else
		local way = moving.circle(mind, me, at, CLOSE_RANGE, CLOSE_TIMES, dt)
		press(cmd, me.yaw, way.x, way.z)
	end
	if not free then return end

	-- Hands
	if h.guard > 0 and h.left <= 0 then
		cmd.block = true
	elseif spent then
		h.left, h.rest = 0, math.max(h.rest, 0.6)
		cmd.block = now.punching
	elseif not punching and h.tap <= 0 and h.gap <= 0 then
		strike(mind, me, cmd, far)
	end
end

return hands
