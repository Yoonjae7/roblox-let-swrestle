-- Tied up with someone: sprawling and throwing, working up and locking holds on
-- top, shrimping and blocking from the bottom.
local Config = require("../../Config")
local grappleGround = require("../grapple/ground")
local tackle = require("../grapple/tackle")
local throws = require("../grapple/throws")

local STEP = 1 / 120

local ground = {}

local function between(range, r: number): number
	return range[1] + (range[2] - range[1]) * r
end

-- The dive has just arrived: sprawl, then maybe throw them, then maybe drop on them.
local function standing(t, g, G, mind, cmd)
	local rng = mind.rng
	if g.move == "takedown" and not g.sprawled and not g.decided then
		if not t.sprawlAt then
			local sees = (mind.dive and mind.dive.done) or rng() < G.sprawl * 0.7
			t.sprawlAt = if sees then tackle.START + mind.skill.reaction * (0.55 + rng() * 0.6) * Config.tackle.pace else math.huge
		end
		if g.clock >= t.sprawlAt and not t.sprawled then
			t.sprawled, cmd.defend = true, true
			cmd.aim = rng() < G.neck
		end
	elseif g.move == "sprawl" and g.landed and tackle.canThrow(g) and t.throwing == nil then
		t.throwing = rng() < G.throwIt
		cmd.tackle = t.throwing
	elseif g.move == "seoi" and g.landed and t.dropping == nil then
		t.dropping = rng() < G.dropOn
		cmd.tackle = t.dropping
	end
end

local function onTop(t, g, G, mind, me, cmd)
	local rng, s, foe = mind.rng, g.ground, g.b
	local act, e = s.act, s.escape
	if e then -- they shrimp: follow the same way, if it reads it right
		if t.escape ~= e then
			t.escape, t.at = e, mind.skill.reaction * (0.9 + rng() * 0.7)
			t.way = if rng() < G.read then e.key elseif rng() < 0.6 then -e.key else 0
		end
		cmd.aim = t.holding == true
		if e.t >= t.at then cmd.right = t.way end
		return
	end
	t.escape = nil
	if act.kind == "block" then -- their knee is in the way: one timed push
		if t.push ~= act then
			local from, to = act.zone[1], act.zone[2]
			t.push = act
			t.pushAt = if rng() < G.force then from + (to - from) * (0.25 + rng() * 0.5) else math.min(0.97, to + 0.06 + rng() * 0.2)
		end
		cmd.tackle = act.t / Config.ground.block.sweep >= t.pushAt
		return
	end
	if act.kind == "hold" then -- hang on, unless it is clearly not going to work
		cmd.aim, t.holding = true, true
		return
	end
	t.holding = false
	local here = Config.ground.positions[s.at]
	if act.kind ~= "idle" or t.think > 0 or not here then return end
	t.think = between(G.act, rng())
	local tired, weak = 1 - foe.stamina / Config.stamina.max, 1 - foe.health / Config.fighter.health
	-- An opening is worth most: lock something in while they can't get out.
	if here.hold and not me.exhausted and rng() < G.hold * (0.45 + tired * 0.6 + weak * 0.5 + (if s.open > 0 then 0.5 else 0)) then
		cmd.aim, t.holding = true, true
		return
	end
	local next = here.next
	local fresh = me.stamina > (if next == "suplex" then Config.ground.suplex.stamina + 8 else 14)
	local wish = if next == "suplex" then G.climb * G.suplex * 1.6 elseif s.at == "guard" or next == "knee" then G.climb * 1.5 else G.climb
	if next and fresh and rng() < wish then
		cmd.tackle = true
	elseif me.stamina > 8 then
		cmd.fire = true
	end
end

local function under(t, g, G, mind, me, cmd)
	local rng, s, reaction = mind.rng, g.ground, mind.skill.reaction
	local act = s.act
	if s.at == "guillotine" then
		cmd.aim = true
		if t.think <= 0 then
			t.think = 0.6
			cmd.tackle = me.stamina > 40 and rng() < G.reverse * 0.4
		end
		return
	end
	if (s.loose or 0) > 0 then -- room at last: over they go, or not
		if not t.loose then
			t.loose = true
			t.overAt = if rng() < G.reverse then reaction * (0.8 + rng() * 0.8) else math.huge
		end
		t.overAt -= STEP
		cmd.tackle = t.overAt <= 0
		return
	end
	t.loose = false
	if grappleGround.canBlock(g) then
		if t.knee ~= act then
			t.knee = act
			t.kneeAt = if rng() < G.knee * (0.6 + 0.8 * grappleGround.fresher(me, g.a)) then reaction * (0.7 + rng() * 0.6) else math.huge
		end
		if act.t >= t.kneeAt then cmd.defend = true end
		return
	end
	if act.kind == "strike" and t.hit ~= act then -- cover up for a while, and now and then catch the arm
		t.hit = act
		local r, hit = rng(), Config.ground.positions[s.at].strike.hit
		t.catchAt = if r < G.catch then hit - 0.02 - rng() * 0.12 else math.huge
		if r >= G.catch and r < G.catch + G.cover then t.cover = 0.5 + rng() * 0.8 end
	end
	if t.hit == act and act.t >= t.catchAt then
		cmd.defend, cmd.block, t.catchAt = true, true, math.huge
	end
	t.cover -= STEP
	if t.cover > 0 and not me.exhausted then cmd.block = true end
	if s.escape or s.open > 0 or s.wait > 0 then
		t.side = 0
		return
	end
	if act.kind == "hold" then t.think -= STEP end -- it hurts: hurry
	if t.think > 0 and t.side == 0 then return end
	if t.side == 0 then
		t.side = if rng() < 0.5 then -1 else 1
		t.think = between(G.escape, rng())
	end
	cmd.right = t.side -- keep pushing that way until something gives
end

-- They have someone by the neck: short ones, knees, then down.
local function holding(t, g, G, mind, me, cmd, dt)
	local rng, c = mind.rng, g.clinch
	local e = c.escape
	cmd.aim = true
	if e then
		if t.escape ~= e then
			t.escape, t.at = e, mind.skill.reaction * (0.8 + rng() * 0.6)
			t.way = if rng() < G.read then e.key else 0
		end
		if e.t >= t.at then cmd.right = t.way end
		return
	end
	t.think -= dt
	if t.think > 0 or c.act.kind ~= "idle" then return end
	t.think = between(G.act, rng()) * 0.55
	local r = rng()
	if me.stamina < 24 or r < 0.08 then
		cmd.aim = false
	elseif r < 0.08 + 0.45 * G.climb then -- down: a throw they can pay for, or by the legs
		local can = {}
		for _, n in throws.THROWS do
			if Config.throws.list[n].stamina + 14 < me.stamina then table.insert(can, n) end
		end
		if #can > 0 and rng() < G.throwIt then
			cmd.wheel, cmd.defend = can[math.floor(rng() * #can) + 1], true
		else
			cmd.tackle = true
		end
	elseif r < 0.62 then
		cmd.fire = true
	else
		cmd.kick = true
	end
end

-- Held by the neck: cover, hit back or break out.
local function held(t, g, G, mind, me, cmd, dt)
	local rng, c = mind.rng, g.clinch
	local act = c.act
	t.cover -= dt
	if act.kind == "throw" then -- seen in time, or not
		if t.load ~= act then
			t.load = act
			t.stopAt = if rng() < G.stop * (0.6 + 0.8 * grappleGround.fresher(me, g.a)) then mind.skill.reaction * (0.8 + rng() * 0.6) else math.huge
		end
		cmd.defend = act.t >= t.stopAt and throws.canStop(g)
		return
	end
	if act.kind ~= "idle" and t.hit ~= act then
		t.hit = act
		if rng() < G.cover then t.cover = 0.4 + rng() * 0.6 end
	end
	if t.cover > 0 then cmd.block = true end
	if c.escape or c.wait > 0 or c.open > 0 then
		t.side = 0
		return
	end
	t.think -= dt
	if t.side == 0 then
		if t.think > 0 then return end
		if rng() < 0.3 then
			t.think, cmd.fire = 0.25, true
			return
		end
		t.side = if rng() < 0.5 then -1 else 1
		t.think = between(G.escape, rng()) * 0.7
	end
	cmd.right = t.side
end

-- Only for someone who is tied up. What it thinks about this one hold is in mind.tie.
function ground.wrestle(mind, me, cmd, dt: number)
	local g, G = me.grapple, mind.skill.ground
	local below, t = g.b == me, mind.tie
	if not t or t.g ~= g then
		t = { g = g, think = 0.3 + mind.rng() * 0.3, cover = 0, side = 0 }
		mind.tie = t
	end
	if g.clinch then
		if below then held(t, g, G, mind, me, cmd, dt) else holding(t, g, G, mind, me, cmd, dt) end
	elseif not g.ground then
		if below then standing(t, g, G, mind, cmd) end
	else
		t.think -= dt
		if below then under(t, g, G, mind, me, cmd) else onTop(t, g, G, mind, me, cmd) end
	end
end

return ground
