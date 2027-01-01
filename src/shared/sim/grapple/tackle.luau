-- X: throw the gun aside, dive for the legs, and take them down, unless they
-- sprawl in time (F, for the one being tackled).
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")
local damage = require("../combat/damage")
local fists = require("../combat/fists")
local hands = require("../combat/hands")
local measure = require("../fighter/measure")
local clinch = require("./clinch")
local ground = require("./ground")
local jumping = require("./jumpOn")
local throws = require("./throws")
local thrownGun = require("./thrownGun")
local timeline = require("./timeline")

local TIMELINE, START, along = timeline.TIMELINE, timeline.START, timeline.along
local GAP = 0.79 -- between the two when the hands take hold
local GET_UP_TIME = 1.05
local ROOM = 2.9 -- floor needed in front of the attacker

local tackle = { START = START, GAP = GAP, GET_UP_TIME = GET_UP_TIME }

-- Only looking around, for someone busy with a tackle.
local function onlyLook(cmd)
	local own = measure.emptyCommand()
	own.yaw, own.pitch = cmd.yaw, cmd.pitch
	return own
end

-- A copy of where f is.
local function spotOf(f) return { x = f.pos.x, y = f.pos.y, z = f.pos.z } end

-- Online the one being tackled sees it later than it happens. lag: seconds there and back, from net/host.
function tackle.extra(f): number
	return math.min(f.lag or 0, 0.2)
end

-- Puts both on their spots, facing each other, and starts the move. room: floor it needs in front.
function tackle.tieUp(match, a, b, move: string, room: number?)
	local needs, boxes = room or ROOM, arena.current.boxes
	local dx, dz = b.pos.x - a.pos.x, b.pos.z - a.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	if far == 0 then far = 1 end
	local dir = { x = dx / far, z = dz / far }
	-- Near a wall the whole move happens a little further from it.
	local atX, atZ = b.pos.x - dir.x * GAP, b.pos.z - dir.z * GAP
	local function free(sx, sz, max)
		local hit = collision.rayWorld({ x = atX, y = a.pos.y + 0.4, z = atZ }, { x = sx, y = 0, z = sz }, boxes, max)
		return if hit then hit.dist else max
	end
	local back = math.min(math.max(0, needs - free(dir.x, dir.z, needs)), math.max(0, free(-dir.x, -dir.z, 4) - 0.6))
	atX -= dir.x * back
	atZ -= dir.z * back

	local yaw, T = math.atan2(-dir.x, -dir.z), Config.tackle
	local braced, dazed, fresh = (b.brace or 0) > 0, b.fists.stun > 0, b.stamina / Config.stamina.max
	local extra = if dazed then 0 else tackle.extra(b)
	local g = {
		a = a, b = b, dir = dir, clock = START, move = move, decided = move ~= "takedown", wish = {},
		sprawled = braced, headlock = braced and b.braceHead == true and tackle.canChoke(b), landed = false,
		-- A high guard or a daze is easy to tackle.
		full = T.sprawlWindow * (if dazed then 0 else 0.5 + 0.5 * fresh) + extra,
		window = T.sprawlWindow * (0.4 + 0.6 * fresh) * (if dazed then 0 elseif b.fists.block > 0.5 then Config.fists.guardSprawl else 1) + extra,
		extra = if extra > 0 then extra else nil,
	} :: any
	local function place(f, x, z, turn)
		f.grapple, f.tackle, f.sliding, f.crouch, f.momentum = g, nil, false, 0, false
		f.holstered, f.aim, f.near = true, 0, nil
		if f.weapon then f.weapon.reloading, f.weapon.inspecting = 0, 0 end
		f.fists.punch, f.fists.block, f.fists.reach, f.fists.slip = -1, 0, nil, nil
		f.vel.x, f.vel.y, f.vel.z = 0, 0, 0
		f.from = spotOf(f)
		f.root = { x = x, y = b.pos.y, z = z, yaw = turn }
		f.bodyYaw, f.grounded = turn, true
	end
	place(a, atX, atZ, yaw)
	place(b, atX + dir.x * GAP, atZ + dir.z * GAP, yaw + math.pi)
	table.insert(match.grapples, g)
	return g
end

local function grab(match, a, b, move: string?)
	tackle.tieUp(match, a, b, move or "takedown")
	match.emit({ type = "grab", id = b.id, by = a.id })
end

-- Out of a sprint: leave the ground, and either hit them or land on your belly.
local function fly(f, s, own, dt, match)
	local J = Config.flyingTackle
	if s.t < s.windup then
		own.forward, own.sprint = 1, true
		return own
	end
	if not s.diving and not s.missed then -- take off
		s.diving = true
		local x, z = -math.sin(f.yaw), -math.cos(f.yaw)
		f.vel.x, f.vel.z, f.vel.y = x * J.speed, z * J.speed, J.up
		f.grounded, f.airSpeed = false, J.speed
		match.emit({ type = "leap", id = f.id })
	elseif s.diving and f.grounded then
		s.diving, s.missed, s.landed = false, true, s.t
		match.emit({ type = "bellyFlop", id = f.id, surface = f.surface })
	end
	if s.missed then
		if s.t - s.landed >= J.recover then f.tackle = nil end
		return own
	end
	s.flew += dt
	local caught = hands.closest(match, f, J.reach, J.angle)
	if caught and caught.grounded then
		if not fists.meetDive(match, f, caught) then grab(match, f, caught, "spear") end
		return own
	end
	own.forward = 1
	return own
end

-- Starts and steers the dive. Returns the command to use instead of the player's own.
function tackle.stepTackle(f, cmd, dt, match)
	local T, J = Config.tackle, Config.flyingTackle
	f.brace = math.max(0, (f.brace or 0) - dt)
	if not f.tackle then
		if cmd.defend and tackle.incoming(match, f) then
			f.brace, f.braceHead = Config.seoi.braceTime, not not cmd.aim
			return cmd
		end
		if not cmd.tackle or not f.grounded or f.down or f.grapple or f.rising > 0 then return cmd end
		local lying = jumping.floored(match, f)
		if lying then
			if not f.holstered and f.weapon then thrownGun.throwGun(match, f) end
			jumping.jumpOn(match, f, lying)
			return onlyLook(cmd)
		end
		local flying = f.sprinting and measure.speedOf(f) > Config.movement.runSpeed
		local cost = if flying then J.stamina else T.stamina
		if f.exhausted or f.stamina < cost then
			match.emit({ type = "tooTired", id = f.id })
			return cmd
		end
		local armed = not f.holstered and f.weapon ~= nil
		if armed then thrownGun.throwGun(match, f) end
		f.tackle = { t = 0, windup = (if armed then T.throwWindup else T.windup) + (cmd.tell or 0), threw = armed, diving = false, missed = false, flying = flying, flew = 0 }
		f.sliding, f.fists.punch, f.fists.block = false, -1, 0
		hands.tire(f, cost)
		match.emit({ type = "tackle", id = f.id, flying = flying })
	end
	local s, own = f.tackle, onlyLook(cmd)
	s.t += dt
	if s.flying then return fly(f, s, own, dt, match) end
	local dive = s.t - s.windup
	s.diving = dive >= 0 and dive < T.time
	if s.diving then
		local caught = hands.closest(match, f, T.reach, T.angle)
		if caught and caught.grounded then
			if not fists.meetDive(match, f, caught) then grab(match, f, caught) end
			return own
		end
	end
	if dive >= T.time then
		s.missed = true
		if dive >= T.time + T.recover then f.tackle = nil end
		return own
	end
	own.forward = 1
	local target = hands.closest(match, f, T.homing, T.homingAngle)
	if target then
		local off = math.atan2(-(target.pos.x - f.pos.x), -(target.pos.z - f.pos.z)) - f.yaw
		own.forward, own.right = math.cos(off), -math.sin(off)
	end
	return own
end

-- Someone diving at your legs right now, or nil.
function tackle.incoming(match, f)
	for _, o in match.fighters do
		if o == f or not o.tackle or o.tackle.missed or o.tackle.flying or o.grapple then continue end
		local dx, dz = f.pos.x - o.pos.x, f.pos.z - o.pos.z
		local far = math.sqrt(dx * dx + dz * dz)
		if far < Config.tackle.homing + 0.4 and (-math.sin(o.yaw) * dx - math.cos(o.yaw) * dz) / far > 0.7 then return o end
	end
	return nil
end

-- The one being tackled: F inside the window throws the legs back. X after that throws them.
function tackle.answerTackle(f, cmd)
	local g, pace = f.grapple, Config.tackle.pace
	g.wish[if g.a == f then "a" else "b"] = cmd
	if g.b ~= f then return end
	if cmd.tackle and g.sprawled then g.wantThrow = true end -- once more: over the shoulder
	if cmd.tackle and g.move == "seoi" and g.landed and not g.a.down then g.wantDown = true end -- and down on top of them
	if not cmd.defend or g.decided then return end
	local since = (g.clock - START) / pace
	if cmd.aim and not g.sprawled and tackle.canChoke(f) and since <= g.full then g.sprawled, g.headlock = true, true end -- right click and F: take the neck
	if since <= g.window then g.sprawled = true end
end

-- The thrower has turned half round, and so has the way they look.
local function turned(match, f)
	f.yaw += math.pi
	match.emit({ type = "turned", id = f.id, by = math.pi })
end

local function dropOn(match, g)
	turned(match, g.b)
	ground.dropNorth(match, g)
end

local function release(match, g)
	local M = Config.movement
	g.over = true
	for _, f in { g.a, g.b } do
		f.grapple, f.root, f.from = nil, nil, nil
		collision.resolveCircle(f.pos, f.vel, M.radius, arena.current.boxes, M.stepHeight)
		f.prevPos.x, f.prevPos.z = f.pos.x, f.pos.z
	end
	if g.move == "sprawl" or g.move == "clinch" then return end
	if g.move == "seoi" then
		g.b.bodyYaw += math.pi
		turned(match, g.b)
		if g.a.down then g.a.downTime = math.max(g.a.downTime, GET_UP_TIME) else g.a.rising = GET_UP_TIME end
		return
	end
	if g.b.broken then g.b.downTime = 0 -- time to roll around holding the arm
	elseif g.b.down then g.b.downTime = math.max(g.b.downTime, GET_UP_TIME) -- already on the back
	else g.b.rising = GET_UP_TIME end
end

-- The moment it arrives: a slam, or nobody falls.
local function arrive(match, g, hurt)
	local a, b = g.a, g.b
	local point = { x = hurt.pos.x, y = hurt.pos.y + 0.1, z = hurt.pos.z }
	g.landed = true
	if g.move == "sprawl" then return match.emit({ type = "sprawl", id = b.id, by = a.id, point = point }) end
	if g.move == "guillotine" then return match.emit({ type = "headlock", id = a.id, by = b.id, point = point }) end
	local T, spec = Config.tackle, Config.throws.list[g.move]
	local by = (if hurt == a then b else a).id
	local bonus = if g.move == "spear" then Config.flyingTackle.bonus elseif g.move == "seoi" then Config.seoi.bonus else spec and spec.bonus or 0
	match.emit({ type = "slam", id = hurt.id, by = by, point = point, surface = hurt.surface, move = g.move })
	damage.applyDamage(hurt, (T.slam[hurt.surface] or T.slam.concrete) + bonus, { by = by, point = point, normal = { x = 0, y = 1, z = 0 }, slam = true }, match.emit, { ignoreShield = true })
end

local function stepOne(match, g, dt)
	local T, a, b, dir = Config.tackle, g.a, g.b, g.dir
	if g.ground then
		ground.stepGround(match, g, dt)
		if g.ground.done then release(match, g) end
		return
	end
	if g.move == "clinch" then
		clinch.stepClinch(match, g, dt)
		if g.clinch and g.clinch.done then release(match, g) end
		return
	end
	g.clock += dt * T.pace
	if not g.decided and (g.clock - START) / T.pace >= T.sprawlWindow + (g.extra or 0) then
		g.decided = true
		if g.sprawled then g.move = if g.headlock then "guillotine" else "sprawl" end
		if g.headlock then hands.tire(b, Config.ground.guillotine.stamina) end
	end
	if g.move == "sprawl" and g.wantThrow and g.landed and tackle.canThrow(g) then tackle.startThrow(match, g) end
	local line, hurt = TIMELINE[g.move], if g.move == "seoi" then a else b
	local settle = math.min(1, (g.clock - (g.began or START)) / 0.18)
	local k = settle * settle * (3 - 2 * settle)
	local function carry(f, path)
		local way = along(path, g.clock)
		local x, z = f.root.x + dir.x * way, f.root.z + dir.z * way
		f.pos.y = f.from.y + (f.root.y - f.from.y) * k
		f.pos.x = f.from.x + (x - f.from.x) * k
		f.pos.z = f.from.z + (z - f.from.z) * k
	end
	carry(a, line.a)
	carry(b, line.b)
	if g.decided and not g.landed and g.clock >= line.impact then arrive(match, g, hurt) end
	if g.move == "guillotine" and not g.fell and g.clock >= line.fall then
		g.fell = true
		match.emit({ type = "sprawl", id = b.id, by = a.id, point = { x = b.pos.x, y = b.pos.y + 0.1, z = b.pos.z } })
	end
	if g.wantDown and g.clock >= Config.seoi.dropFrom and not a.down then dropOn(match, g)
	elseif line.to and g.clock >= line.ground then throws.land(match, g)
	elseif line.ground and g.clock >= line.ground then ground.startGround(match, g, if g.move == "guillotine" then "guillotine" else "guard")
	elseif g.clock >= line["end"] then release(match, g) end
end

function tackle.stepGrapples(match, dt)
	for _, g in match.grapples do stepOne(match, g, dt) end
	for i = #match.grapples, 1, -1 do
		if match.grapples[i].over then table.remove(match.grapples, i) end
	end
end

function tackle.canChoke(f): boolean return not f.exhausted and f.stamina >= Config.ground.guillotine.stamina end

function tackle.canThrow(g): boolean
	local S = Config.seoi
	return g.clock >= S.from and g.clock <= S["until"] and not g.b.exhausted and g.b.stamina >= S.stamina
end

-- b throws a over the shoulder. from: where in the move to begin; paid: the strength for it is already spent.
function tackle.startThrow(match, g, from: number?, paid: boolean?)
	local a, b, at = g.a, g.b, from or START
	if not paid then hands.tire(b, Config.seoi.stamina) end
	g.move, g.clock, g.began, g.landed, g.wantThrow = "seoi", at, at, false, false
	a.from, b.from = spotOf(a), spotOf(b)
	match.emit({ type = "throw", id = b.id, by = b.id, on = a.id, name = "seoi" })
end

return tackle
