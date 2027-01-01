-- The ground game after a slam. a is on top, b below.
--   X moves up: guard, side control, knee on belly, mount, back     left click strikes
--   C from the knee goes back down to side control
--   X from the back is a suplex, which ends in a front headlock (darce)
--   holding right click locks a hold in              Space lets go and stands up
-- A hold strains more and more until the arm breaks (or they pass out).
-- b shrimps to one side; a has a moment to follow the same way (A or D).
-- A good answer leaves b open; a wrong or late one lets them all the way out.
-- b holds F to cover up. F just before a hit catches the arm, and getting out or
-- stopping the mount makes room too: then X rolls them over (reversal).
local Config = require("../../Config")
local arena = require("../world/arena")
local collision = require("../world/collision")
local damaging = require("../combat/damage")
local tire = require("../combat/hands").tire

-- These two need this file as well, so they are asked for later.
local function reversal() return require("./reversal") end
local function guillotine() return require("./guillotine") end

local COVERED = { idle = true, strike = true, stuffed = true, block = true, pounce = true, advance = true, retreat = true, through = true }
local ARRIVES = { advance = true, retreat = true, through = true, drop = true, settle = true, pounce = true }
local CLICK_MEMORY, KEY_MEMORY, PUSH_MEMORY = 0.25, 0.35, 0.5 -- a key pressed a little early still counts
local SIDE_ROOM = 1.5
-- Where a's middle is in each position, from a's starting spot: { to the right, forward }. The first flips with the side.
local SPOT = {
	guard = { 0, 1.3 }, side = { 0.6, 2.0 }, knee = { 0.5, 1.95 }, mount = { 0, 1.9 }, back = { 0, 1.85 },
	north = { 0, 2.7 }, darce = { 0.7, 2.35 }, guillotine = { 0, 1.3 },
}
local B_LIES, B_ENDS = 0.95, 0.43 -- how far b has moved back, on the ground and when it's over
local STAND_GUARD, STAND_OTHER, THROWN = { 0, 0.3 }, { 0.95, 1.9 }, { 0, -0.2 }
local SUPLEXED = { -0.66, 0.62 }
local GAP = 0.79

local ground = {}

local function between(range, k) return range[1] + (range[2] - range[1]) * k end
local function smooth(u) return u * u * (3 - 2 * u) end
-- The dummy says which side outright (push); a player's A or D comes in `right`.
local function sideOf(push, right) return if push and push ~= 0 then push else right end

-- Next to them, not on top or between the legs.
function ground.beside(at): boolean return at == "side" or at == "knee" end

function ground.standTime(at): number
	local here = Config.ground.positions[at]
	return here and here.standTime or Config.ground.standTime
end

-- How much fresher `f` is than `other`: 0 worn out against fresh, 0.5 even, 1 the other way round.
function ground.fresher(f, other): number
	return math.max(0, math.min(1, 0.5 + (f.stamina - other.stamina) / (2 * Config.stamina.max)))
end

-- Measure the ground from the other end, `far` metres ahead, so that b's head
-- points away from a's start again. Nobody moves. swap: the other one is on top now.
local function turnRound(g, far, swap)
	local dir, from = g.dir, g.a.root
	local a, b = if swap then g.b else g.a, if swap then g.a else g.b
	local d = { x = -dir.x, z = -dir.z }
	local yaw = math.atan2(-d.x, -d.z)
	local x, z = from.x + dir.x * far, from.z + dir.z * far
	a.root = { x = x, y = from.y, z = z, yaw = yaw }
	b.root = { x = x + d.x * GAP, y = from.y, z = z + d.z * GAP, yaw = yaw + math.pi }
	a.bodyYaw, b.bodyYaw = a.root.yaw, b.root.yaw
	g.a, g.b, g.dir, g.move = a, b, d, "ground"
end

-- Where a is now, from its starting spot: { to the right, forward }.
function ground.spotNow(g)
	local a, dir = g.a, g.dir
	local x, z = a.pos.x - a.root.x, a.pos.z - a.root.z
	return { -dir.z * x + dir.x * z, dir.x * x + dir.z * z }
end

-- How far back b is now.
function ground.backNow(g): number
	local b, dir = g.b, g.dir
	return (b.pos.x - b.root.x) * dir.x + (b.pos.z - b.root.z) * dir.z
end

function ground.begin(s, kind: string, more: any?)
	local act = more or {}
	act.kind, act.t = kind, 0
	s.act = act
end
local begin = ground.begin

-- After the over-the-shoulder throw: the thrower drops onto them from the head end.
function ground.dropNorth(match, g)
	turnRound(g, 3.14, true)
	g.wish = {}
	ground.startGround(match, g, "north")
	g.ground.spot, g.ground.back = ground.spotNow(g), ground.backNow(g)
	begin(g.ground, "drop", { to = "north", time = Config.ground.moveUpTime.north })
	match.emit({ type = "moveUp", id = g.a.id, to = "north" })
end

function ground.startGround(match, g, at: string?, tell: boolean?)
	local where = at or "guard"
	if tell == nil then tell = where == "guard" end
	g.ground = {
		at = where, side = 1, act = { kind = "idle", t = 0 }, escape = nil, wait = 0.5, open = 0, click = 0, up = 0, away = 0, hand = 0,
		keys = {}, spot = table.clone(SPOT.guard), done = false, stale = true,
	}
	if where == "guillotine" then begin(g.ground, "choke", { strain = 0, beats = 0, loose = 0 }) end
	if tell then match.emit({ type = "position", id = g.a.id, at = where }) end
end

local function rest(f, dt)
	local S = Config.stamina
	f.stamina = math.min(S.max, f.stamina + Config.ground.regen * dt)
	if f.exhausted and f.stamina >= S.restartAt then f.exhausted = false end
end

-- They have room now: for a moment X rolls the one on top over.
function ground.loosen(s, why: string)
	s.loose, s.up = Config.ground.opening[why], 0
end
local loosen = ground.loosen

-- The one below hides behind the arms. `pressed` counts from the moment F went down.
local function coverUp(s, b, wb, dt)
	local C = Config.ground.cover
	local up = wb.block and not b.exhausted and not b.down and not s.escape and COVERED[s.act.kind]
	if wb.defend then
		s.clean = (s.pressed or 9) >= C.catchRest
		s.pressed = 0
	else
		s.pressed = (s.pressed or 9) + dt
	end
	s.cover = math.max(0, math.min(1, (s.cover or 0) + (if up then dt else -dt) / C.time))
end

-- Keys that count once per press. s.keys remembers what was held, for "a" and "b".
function ground.press(s, who: string, cmd: any?)
	local c = cmd or {}
	local was, right = s.keys[who] or {}, math.sign(c.right or 0)
	s.keys[who] = { fire = c.fire, right = right, kick = c.kick, low = c.crouch }
	return {
		fire = c.fire and not was.fire, aim = c.aim, tackle = c.tackle, jump = c.jump,
		right = right, tap = if right ~= 0 and right ~= was.right then right else 0,
		yaw = c.yaw, push = c.push, block = c.block, defend = c.defend, kick = c.kick and not was.kick,
		low = c.crouch and not was.low, wheel = c.wheel, forward = c.forward or 0,
	}
end

-- 1 if `f`'s own right is the ground's right, -1 if they look the other way.
local function facing(f, dir) return if math.cos(f.yaw) * -dir.z - math.sin(f.yaw) * dir.x < 0 then -1 else 1 end

-- Metres of floor beside b, `way` 1 to the right and -1 to the left.
local function floorBeside(g, way, far)
	local b, dir = g.b, g.dir
	local hit = collision.rayWorld({ x = b.pos.x, y = b.pos.y + 0.4, z = b.pos.z }, { x = -dir.z * way, y = 0, z = dir.x * way }, arena.current.boxes, far)
	return if hit then hit.dist else far
end

local function tooTired(match, f) match.emit({ type = "tooTired", id = f.id }) end

local function standUp(match, g)
	begin(g.ground, "stand", { from = g.ground.at, time = ground.standTime(g.ground.at) })
	match.emit({ type = "letGo", id = g.a.id })
end

-- Feet on the hips, and away: Space, or by itself when the room they made runs out. X early in it keeps hold and sweeps them instead.
local function kickOff(match, g)
	local s = g.ground
	s.kick, s.slip, s.loose = 0, false, 0
	begin(s, "off", { time = Config.ground.throwOffTime })
	match.emit({ type = "thrownOff", id = g.a.id, by = g.b.id })
end

-- ---- Escapes
local function tryEscape(match, g): boolean
	local G, s, a, b = Config.ground, g.ground, g.a, g.b
	local here, want = G.positions[s.at], s.want
	local cost = here.escapeStamina or G.escapeStamina
	-- The dummy says which way outright; a player's A or D goes by where they look.
	local side = if want then sideOf(want.push, want.right * facing(b, g.dir)) else 0
	if side == 0 or s.slip or s.wait > 0 or s.open > 0 or b.stamina < cost then return false end
	local tired = 1.4 - 0.4 * b.stamina / Config.stamina.max
	local window = here.window * tired * (if s.act.kind == "hold" then G.holdWindow else 1)
	tire(b, cost)
	s.want = nil
	-- Which key pushes that way depends on where a is looking right now.
	s.escape = { dir = side, key = side * facing(a, g.dir), t = 0, window = window }
	b.think, b.side = nil, nil
	match.emit({ type = "escape", id = b.id, by = a.id })
	return true
end

-- How far both can go sideways, `far` at most, before a wall.
local function roomTo(g, way, far) return math.max(0, math.min(far, floorBeside(g, way, 4) - 1.4)) end

-- Moves both sideways, the ground they are measured from too.
local function carry(g, step)
	local dir = g.dir
	for _, f in { g.a, g.b } do
		f.root.x += -dir.z * step
		f.root.z += dir.x * step
	end
end

-- The shrimp carries both a little to that side.
local function slideOut(g)
	local act = g.ground.act
	local now = smooth(math.max(0, math.min(1, (act.t / act.time - 0.05) / 0.75)))
	carry(g, (now - (act.slid or 0)) * act.slide)
	act.slid = now
end

local function answer(match, g, wa, dt)
	local G, s = Config.ground, g.ground
	local e = s.escape
	e.t += dt
	s.act.t -= dt -- a hold waits while you fight for it
	if wa.tap == 0 and e.t < e.window then return end
	s.escape, s.wait = nil, G.escapeRest
	if wa.tap == e.key then
		s.open = G.openTime
		match.emit({ type = "kept", id = g.a.id })
		return
	end
	s.click = 0
	if s.at == "guard" then
		s.slip = true
		begin(s, "idle")
		loosen(s, "guard")
		match.emit({ type = "madeRoom", id = g.b.id, by = g.a.id })
	else
		local way = if ground.beside(s.at) or s.at == "darce" then -s.side else e.dir
		begin(s, "lose", { from = s.at, time = G.loseTime, dir = e.dir, slide = way * roomTo(g, way, G.shrimpSlide) })
		match.emit({ type = "lostPosition", id = g.a.id, by = g.b.id })
	end
end

-- ---- The knee that stops the mount, and forcing past it
function ground.canBlock(g): boolean
	local act, b = g.ground.act, g.b
	return act.kind == "advance" and act.to == "mount" and act.t <= act.window and b.stamina >= Config.ground.block.stamina and not b.down
end

local function block(match, g)
	local B, a, b, s = Config.ground.block, g.a, g.b, g.ground
	local wide = between(B.zone, ground.fresher(a, b))
	local from = 0.35 + match.rng() * (0.95 - 0.35 - wide)
	tire(b, B.stamina)
	s.up = 0
	begin(s, "block", { zone = { from, from + wide } })
	match.emit({ type = "kneeBlock", id = b.id, by = a.id })
end

-- One try: X while the marker is in the zone.
local function pushThrough(match, g, wa)
	local B, a, b, s = Config.ground.block, g.a, g.b, g.ground
	local act = s.act
	local at = act.t / B.sweep
	if at < 1 and not (wa.tackle and act.t > 0.12) then return end
	s.up = 0
	if at < 1 and at >= act.zone[1] and at <= act.zone[2] then
		begin(s, "through", { from = "knee", to = "mount", time = B.throughTime })
		match.emit({ type = "forcedIt", id = a.id, by = a.id })
		return
	end
	tire(a, B.missStamina)
	s.wait = math.max(s.wait, 0.3)
	s.at = "side"
	begin(s, "stuffed", { time = B.stuffedTime })
	loosen(s, "stuffed")
	match.emit({ type = "stuffed", id = a.id, by = b.id })
end

-- ---- Suplex
local function startSuplex(match, g)
	local S, a = Config.ground.suplex, g.a
	if a.exhausted or a.stamina < S.stamina then return tooTired(match, a) end
	tire(a, S.stamina)
	begin(g.ground, "suplex")
	match.emit({ type = "suplex", id = g.b.id, by = a.id })
end

local function suplex(match, g)
	local S, a, b, dir, s = Config.ground.suplex, g.a, g.b, g.dir, g.ground
	local act = s.act
	if not act.landed and act.t >= S.hit then
		act.landed = true
		local point = { x = a.root.x + dir.x * 0.4, y = b.pos.y + 0.1, z = a.root.z + dir.z * 0.4 }
		match.emit({ type = "slam", id = b.id, by = a.id, point = point, surface = b.surface, move = "suplex" })
		damaging.applyDamage(b, S.damage, { by = a.id, point = point, normal = { x = 0, y = 1, z = 0 }, slam = true, ground = true }, match.emit, { ignoreShield = true })
	end
	if act.t < S.time then return end
	turnRound(g, 2.34, false)
	s.at, s.spot, s.back = "darce", ground.spotNow(g), ground.backNow(g)
	begin(s, "settle", { to = "darce", time = Config.ground.moveUpTime.darce })
end

-- The side you're pressing toward, if there's floor there; otherwise the roomier one.
local function pickSide(g, wa)
	local want = wa.right * facing(g.a, g.dir)
	if want == 0 then want = 1 end
	local there = floorBeside(g, want, 3)
	return if there >= SIDE_ROOM or there >= floorBeside(g, -want, 3) then want else -want
end

local function strike(match, g, spec)
	local a, b, dir, s, C = g.a, g.b, g.dir, g.ground, Config.ground.cover
	local harm, head = spec.damage, if s.at == "guard" then 0.4 else 0.8
	local point = { x = b.pos.x + dir.x * head, y = b.pos.y + 0.36, z = b.pos.z + dir.z * head }
	if s.clean and s.pressed <= C.catchTime and s.at ~= "back" and not b.down then
		loosen(s, "caught")
		match.emit({ type = "caught", id = b.id, by = a.id, point = point })
		return
	end
	if s.cover > 0.5 then
		harm *= C.letsThrough
		tire(b, C.stamina)
		match.emit({ type = "blocked", id = b.id, by = a.id, point = point, ground = true, power = 0.3 })
	end
	damaging.applyDamage(b, harm * (if s.open > 0 then Config.ground.openDamage else 1), {
		by = a.id, point = point, normal = { x = 0, y = 1, z = 0 }, punch = "ground", ground = true, slam = b.health <= harm * 1.5 and b.shield <= 0,
	}, match.emit)
end

-- How far along the roll is, 0 to 1.
function ground.rolled(act): number
	local R = Config.ground.roll
	return smooth(math.max(0, math.min(1, (act.t / Config.ground.holdSetUp.darce - R.from) / (R.to - R.from))))
end

-- Left to right as the one on top sees it, unless a wall is in the way.
local function rollWay(g): number
	local seen, far = facing(g.a, g.dir), Config.ground.roll.travel
	local there, other = roomTo(g, seen, far), roomTo(g, -seen, far)
	return if there >= far * 0.5 or there >= other then seen * math.max(0.01, there) else -seen * other
end

-- Carries both along with the roll. True while they are turning over: nobody can let go then.
local function keepRolling(match, g): boolean
	local act = g.ground.act
	local now, was = ground.rolled(act), act.rolled or 0
	if now > 0 and was == 0 then match.emit({ type = "roll", id = g.b.id, by = g.a.id }) end
	act.rolled = now
	carry(g, (now - was) * act.travel)
	return now > 0 and now < 1
end

local function keepHold(match, g, wa, dt)
	local G, s, a, b = Config.ground, g.ground, g.a, g.b
	local act = s.act
	if b.down then return standUp(match, g) end
	if act.travel and act.travel ~= 0 and keepRolling(match, g) then return end
	if tryEscape(match, g) then return end
	if not wa.aim or s.away > 0 or s.up > 0 then return begin(s, "idle") end
	if act.t < G.holdSetUp[s.at] then return end
	local weak = 1 - math.min(1, b.health / Config.fighter.health)
	act.strain = math.min(1, act.strain + dt / G.breakTime[s.at] * (1 + weak * G.hurtBreaks))
	if act.strain >= 1 then
		match.emit({ type = "wrench", id = b.id, by = a.id })
		return begin(s, "snap", { strain = 1 })
	end
	local due = math.floor((act.t - G.holdSetUp[s.at]) / G.holdBeat)
	if due <= act.beats then return end
	act.beats = due
	local point = { x = b.pos.x, y = b.pos.y + 0.3, z = b.pos.z }
	match.emit({ type = "squeeze", id = b.id, by = a.id, point = point, strain = act.strain })
	damaging.applyDamage(b, math.min(G.holdDamage[s.at], b.health - 1), {
		by = a.id, point = point, normal = { x = 0, y = 1, z = 0 }, hold = true, ground = true, slam = true,
	}, match.emit, { ignoreShield = true })
end

-- The last wrench. Once it starts nothing stops it.
local function snap(match, g)
	local G, s, a, b, dir = Config.ground, g.ground, g.a, g.b, g.dir
	local act, here = s.act, G.positions[s.at]
	if not act.done and act.t >= G.snap.hit then
		act.done, s.snapped = true, true
		local out = if here.breaks == "out" then 0 else 0.45 * s.side
		local point = { x = b.pos.x + dir.x * 0.45 - dir.z * out, y = b.pos.y + 0.35, z = b.pos.z + dir.z * 0.45 + dir.x * out }
		if here.breaks ~= "out" then b.broken = { arm = if s.side > 0 then "L" else "R", at = here.breaks } end
		match.emit({ type = "break", id = b.id, by = a.id, name = here.hold, breaks = here.breaks, point = point })
		damaging.applyDamage(b, b.health, { by = a.id, point = point, normal = { x = 0, y = 1, z = 0 }, hold = true, ground = true, slam = true }, match.emit, { ignoreShield = true })
	end
	if act.t >= G.snap.time then standUp(match, g) end
end

local function choose(match, g, wa)
	local G, s, a, b = Config.ground, g.ground, g.a, g.b
	local here = G.positions[s.at]
	if b.down then return standUp(match, g) end
	if tryEscape(match, g) then return end
	if s.away > 0 then return standUp(match, g) end
	if s.low > 0 and s.at == "knee" then
		s.low, s.up = 0, 0
		return begin(s, "retreat", { from = "knee", to = "side", time = G.downTime })
	end
	if s.up > 0 and here.next and not (s.loose > 0) then -- while they have room there is no passing
		s.up = 0
		if here.next == "suplex" then return startSuplex(match, g) end
		if a.stamina < G.moveUpStamina then return tooTired(match, a) end
		tire(a, G.moveUpStamina)
		if s.at == "guard" or s.at == "north" then s.side = pickSide(g, wa) end
		match.emit({ type = "moveUp", id = a.id, to = here.next })
		return begin(s, "advance", { from = s.at, to = here.next, time = G.moveUpTime[here.next], window = between(G.block.window, ground.fresher(b, a)) })
	end
	if wa.aim and not s.stale and here.hold and not a.exhausted and not (s.loose > 0) then
		match.emit({ type = "holdStart", id = b.id, by = a.id, name = here.hold })
		return begin(s, "hold", { beats = 0, strain = 0, travel = if s.at == "darce" then rollWay(g) else nil })
	end
	if s.click > 0 and not a.exhausted and not s.slip then
		s.click, s.hand = 0, 1 - s.hand
		tire(a, G.strikeStamina)
		match.emit({ type = "punch", id = a.id, name = here.strike.name, ground = true })
		begin(s, "strike")
	end
end

-- ---- Where the two are
local function endSpot(s)
	local act = s.act
	if act.kind == "suplex" then return if act.t < 0.9 then SPOT.back else SUPLEXED end
	if act.to then return SPOT[act.to] end
	if act.kind == "off" then return THROWN end
	if act.kind == "stand" then return if act.from == "guard" then STAND_GUARD else STAND_OTHER end
	return SPOT[if act.kind == "lose" then "guard" else s.at]
end

local function place(f, dir, right, forward)
	f.pos.x = f.root.x + dir.x * forward - dir.z * right
	f.pos.y = f.root.y
	f.pos.z = f.root.z + dir.z * forward + dir.x * right
end

-- Getting up beside a wall: both move away from it together, k of the way.
local function offWall(g, f, radius, k)
	local free = table.clone(f.pos)
	collision.resolveCircle(free, { x = 0, y = 0, z = 0 }, radius, arena.current.boxes, Config.movement.stepHeight)
	local x, z = (free.x - f.pos.x) * k, (free.z - f.pos.z) * k
	if x == 0 and z == 0 then return end
	for _, w in { g.a, g.b } do
		w.pos.x += x
		w.pos.z += z
		w.root.x += x
		w.root.z += z
	end
end

local function follow(g, dt)
	local s, a, b, dir = g.ground, g.a, g.b, g.dir
	local to, k = endSpot(s), 1 - math.exp(-7 * dt)
	local over = s.act.kind == "off" or s.act.kind == "stand"
	s.spot[1] += (to[1] * s.side - s.spot[1]) * k
	s.spot[2] += (to[2] - s.spot[2]) * k
	local was = s.back or B_LIES
	s.back = was + ((if over then B_ENDS elseif s.act.kind == "suplex" and s.act.t > 0.7 then -0.24 else B_LIES) - was) * k
	place(a, dir, s.spot[1], s.spot[2])
	place(b, dir, 0, s.back)
	if not over then return end
	for _, f in { a, b } do
		offWall(g, f, Config.movement.radius, 1 - math.exp(-6 * dt))
		offWall(g, f, 0.06, 1)
	end
end

-- Both exactly where the last pose leaves them, so nobody jumps.
local function finish(g)
	local s, a, b, dir = g.ground, g.a, g.b, g.dir
	local to = endSpot(s)
	place(a, dir, to[1] * s.side, to[2])
	place(b, dir, 0, B_ENDS)
	if s.act.kind == "stand" and s.act.from ~= "guard" then a.bodyYaw = a.root.yaw + s.side * math.pi / 2 end
	s.done = true
end

function ground.stepGround(match, g, dt)
	local s, a, b = g.ground, g.a, g.b
	local wa, wb = ground.press(s, "a", g.wish.a), ground.press(s, "b", g.wish.b)
	local act, here = s.act, Config.ground.positions[s.at]
	local kind = act.kind
	act.t += dt
	s.open = math.max(0, s.open - dt)
	s.wait -= dt
	s.click = if wa.fire then CLICK_MEMORY else s.click - dt
	s.up = if wa.tackle then KEY_MEMORY else s.up - dt
	s.away = if wa.jump then KEY_MEMORY else s.away - dt
	s.low = if wa.low then KEY_MEMORY else (s.low or 0) - dt
	s.loose = math.max(0, (s.loose or 0) - dt)
	local pressed = if kind == "lose" then 9 else KEY_MEMORY -- while they slide out it is remembered until the end
	s.turn = if wb.tackle then pressed else (s.turn or 0) - dt
	s.kick = if wb.jump then pressed else (s.kick or 0) - dt
	local push = sideOf(wb.push, wb.right)
	if push ~= 0 then
		s.want = { push = wb.push, right = wb.right, left = PUSH_MEMORY } -- A or D during their punch counts right after it
	elseif s.want then
		s.want.left -= dt
		if s.want.left <= 0 then s.want = nil end
	end
	if wa.aim == false then s.stale = false end -- still holding right click from the clinch is no hold yet: press it again
	coverUp(s, b, wb, dt)
	rest(a, dt)
	if not (s.cover > 0.5) then rest(b, dt) end
	if kind == "reverse" then
		reversal().keepReversing(match, g)
		return follow(g, dt)
	end
	if s.at == "guillotine" then
		guillotine().stepGuillotine(match, g, wa, wb, dt)
		return follow(g, dt)
	end

	if s.escape then answer(match, g, wa, dt)
	elseif s.turn > 0 and reversal().canReverse(g) then reversal().turnOver(match, g, push)
	elseif s.kick > 0 and s.loose > 0 and s.at == "guard" and kind == "idle" and not b.down then kickOff(match, g)
	elseif s.slip and not (s.loose > 0) and kind == "idle" and not b.down then kickOff(match, g) -- made room and did nothing with it: just away
	elseif kind == "idle" then choose(match, g, wa)
	elseif kind == "strike" then
		if not act.landed and act.t >= here.strike.hit then
			act.landed = true
			strike(match, g, here.strike)
		end
		if act.t >= here.strike.time then begin(s, "idle") end
	elseif kind == "hold" then keepHold(match, g, wa, dt)
	elseif kind == "snap" then snap(match, g)
	elseif kind == "advance" and act.to == "mount" and ground.canBlock(g) and wb.defend then block(match, g)
	elseif kind == "block" then pushThrough(match, g, wa)
	elseif kind == "suplex" then suplex(match, g)
	elseif kind == "stuffed" and act.t >= act.time then begin(s, "idle")
	elseif ARRIVES[kind] and act.t >= act.time then
		s.at = act.to
		begin(s, "idle")
		s.wait = math.max(s.wait, 0.35)
		match.emit({ type = "position", id = a.id, at = s.at })
	elseif kind == "lose" then
		slideOut(g)
		if act.t >= act.time then
			s.at = "guard"
			begin(s, "idle")
			loosen(s, "shrimp")
			s.turn, s.kick = math.min(s.turn, KEY_MEMORY), math.min(s.kick, KEY_MEMORY)
			match.emit({ type = "position", id = a.id, at = "guard" })
		end
	elseif (kind == "off" or kind == "stand") and act.t >= act.time then finish(g) end
	if not s.done then follow(g, dt) end
end

return ground
