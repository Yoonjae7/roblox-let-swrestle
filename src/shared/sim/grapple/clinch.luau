-- The clinch: right click with empty hands takes them by the neck, holding it holds on.
--   the one holding (a):  click short uppercut   Q knee   X takedown   F the throw lit up on the wheel (throws)
--   the one held (b):     F cover, or stop a throw   A or D break out (a follows the same way)   click body shot
local Config = require("../../Config")
local damaging = require("../combat/damage")
local hands = require("../combat/hands")
local ground = require("./ground")
local throws = require("./throws")
local START = require("./timeline").START

-- Needs this file as well, so it is asked for later.
local function tackle() return require("./tackle") end

local CLOSE_A, CLOSE_B = 0.13, -0.11 -- metres each moves in from their starting spot
local MEMORY, DOWN_MEMORY = 0.25, 0.7
local tire = hands.tire

local clinch = {}

local function begin(c, kind: string, more: any?)
	local act = more or {}
	act.kind, act.t = kind, 0
	c.act = act
end

local function take(match, a, b)
	local g = tackle().tieUp(match, a, b, "clinch", 1.3)
	g.clinch = {
		t = 0, act = { kind = "idle", t = 0 }, escape = nil, wait = 0.35, open = 0, cover = 0, click = 0, knee = 0, down = 0, lift = 0,
		name = "", sinceF = 9, hand = 1, keys = {}, done = false,
	}
	match.emit({ type = "clinch", id = b.id, by = a.id })
	return g
end

-- Hands out for the neck. Holding right click keeps them out for a moment.
function clinch.stepReach(f, cmd, dt, match)
	local C, s = Config.clinch, f.fists
	local pressed = cmd.aim and not s.reaching
	s.reaching = not not cmd.aim
	s.reachWait = math.max(0, s.reachWait - dt)
	local able = hands.handsFree(f) and not f.sliding and f.grounded and s.punch < 0 and s.stagger <= 0 and s.stun <= 0
	if not s.reach then
		if not pressed or not able or s.reachWait > 0 or f.exhausted or tackle().incoming(match, f) then return end
		s.reach, s.slip = 0, nil
		tire(f, C.stamina)
		match.emit({ type = "reach", id = f.id })
	end
	local function stop(missed)
		s.reach, s.moveSpeed, s.reachWait = nil, nil, C.recover
		if missed then s.open = math.max(s.open, C.open) end
	end
	if not able then return stop(false) end
	s.reach += dt
	s.up, s.moveSpeed = Config.fists.handsUpTime, C.speed
	local o = hands.closest(match, f, C.homing, C.angle)
	if o then
		s.target = o.id
		local dx, dz = o.pos.x - f.pos.x, o.pos.z - f.pos.z
		local far = math.sqrt(dx * dx + dz * dz)
		if far == 0 then far = 1 end
		local go = math.max(0, math.min(C.step * dt, far - 0.8))
		f.pos.x += dx / far * go
		f.pos.z += dz / far * go
		if s.reach >= C.startUp and far <= C.range and o.grounded and not o.tackle then
			stop(false)
			return take(match, f, o)
		end
	end
	if s.reach >= C.time or (not cmd.aim and s.reach >= C.startUp) then stop(true) end
end

local function letGo(match, g, thrown: boolean)
	local a, b, c = g.a, g.b, g.clinch
	begin(c, "break", { thrown = thrown, dir = if c.escape then c.escape.dir else 1 })
	match.emit(if thrown then { type = "brokeOut", id = a.id, by = b.id } else { type = "letGo", id = a.id })
end

-- Both free again. Broken out of, the one who held on is the one off balance.
local function part(g)
	local C, a, b, dir, c = Config.clinch, g.a, g.b, g.dir, g.clinch
	c.done = true
	for _, f in { a, b } do
		f.fists.reachWait, f.fists.up = C.rest, Config.fists.handsUpTime
	end
	if not c.act.thrown then return end
	a.fists.stagger, a.fists.open = 0.25, 0.5
	a.fists.shove = { x = -dir.x * C.push * 0.4, z = -dir.z * C.push * 0.4, t = 0 }
end

local function strike(match, g, kind, S)
	local C, c, dir = Config.clinch, g.clinch, g.dir
	local answers, knee = kind == "answer", kind == "knee"
	local f, o, way = if answers then g.b else g.a, if answers then g.a else g.b, if answers then -1 else 1
	local covered = o == g.b and c.cover > 0.5
	local name = if knee then "knee" else "uppercut"
	local point = { x = o.pos.x - dir.x * way * 0.16, y = o.pos.y + (if kind == "short" then 1.5 else 1.12), z = o.pos.z - dir.z * way * 0.16 }
	local info = {
		by = f.id, point = point, normal = { x = -dir.x * way, y = 0, z = -dir.z * way }, punch = name, name = name,
		part = if kind == "short" then "head" else "body", kick = knee, power = if knee then 0.75 else 0.45, clinch = true,
	} :: any
	local harm = S.damage * (if f.exhausted then Config.fists.tiredDamage else 1) * (if o == g.b and c.open > 0 then C.openDamage else 1)
	if covered then
		harm *= C.letsThrough
		info.blocked = true
		tire(o, C.coverStamina)
		local event = table.clone(info)
		event.type, event.id = "blocked", o.id
		match.emit(event)
	else
		tire(o, S.tires)
	end
	damaging.applyDamage(o, harm, info, match.emit)
end

-- ---- Breaking out
local function keyFor(f, dir, side): number
	return side * (if math.cos(f.yaw) * -dir.z - math.sin(f.yaw) * dir.x < 0 then -1 else 1)
end

local function tryBreak(match, g): boolean
	local C, c, a, b, dir = Config.clinch, g.clinch, g.a, g.b, g.dir
	local w = c.want
	local side = if not w then 0 elseif w.push and w.push ~= 0 then w.push else keyFor(b, dir, w.right)
	if side == 0 or c.wait > 0 or c.open > 0 or b.stamina < C.escapeStamina then return false end
	tire(b, C.escapeStamina)
	c.want, b.think, b.side = nil, nil, nil
	c.escape = { dir = side, key = keyFor(a, dir, side), t = 0, window = C.window * (1.4 - 0.4 * b.stamina / Config.stamina.max) }
	match.emit({ type = "escape", id = b.id, by = a.id })
	return true
end

local function answer(match, g, wa, dt)
	local C, c = Config.clinch, g.clinch
	local e = c.escape
	e.t += dt
	c.act.t -= dt
	if wa.tap == 0 and e.t < e.window then return end
	c.escape, c.wait = nil, C.escapeRest
	if wa.tap ~= e.key then return letGo(match, g, true) end
	c.open = C.openTime
	match.emit({ type = "kept", id = g.a.id })
end

-- ---- Down from here
local function takeDown(match, g)
	local C, T, a, b = Config.clinch, Config.tackle, g.a, g.b
	if a.stamina < C.takedown then return match.emit({ type = "tooTired", id = a.id }) end
	tire(a, C.takedown)
	local time = T.sprawlWindow * C.takedownWindow * (0.4 + 0.6 * b.stamina / Config.stamina.max) + tackle().extra(b)
	g.extra = if b.lag then tackle().extra(b) else nil
	g.move, g.clock, g.began, g.decided, g.sprawled, g.headlock, g.landed = "takedown", START, START, false, false, false, false
	g.window, g.full, g.clinch, g.wish = time, time, nil, {}
	a.from, b.from = table.clone(a.pos), table.clone(b.pos)
	match.emit({ type = "shoot", id = a.id, by = a.id })
end

-- Holds both on their spots, and moves them apart when it breaks.
local function stand(g)
	local a, b, dir, c = g.a, g.b, g.dir, g.clinch
	local u = math.min(1, c.t / 0.16)
	local k = u * u * (3 - 2 * u)
	local out = if c.act.kind == "break" then math.min(1, c.act.t / Config.clinch.breakTime) else 0
	local function place(f, at)
		f.pos.x = f.from.x + (f.root.x + dir.x * at - f.from.x) * k
		f.pos.z = f.from.z + (f.root.z + dir.z * at - f.from.z) * k
		f.pos.y = f.from.y + (f.root.y - f.from.y) * k
	end
	place(a, CLOSE_A * (1 - out))
	place(b, CLOSE_B * (1 - out) + out * (if c.act.thrown then Config.clinch.push * 0.6 else 0))
end

function clinch.stepClinch(match, g, dt)
	local C, c, a, b = Config.clinch, g.clinch, g.a, g.b
	local wa, wb, act = ground.press(c, "a", g.wish.a), ground.press(c, "b", g.wish.b), c.act
	c.t += dt
	act.t += dt
	c.wait -= dt
	c.open = math.max(0, c.open - dt)
	c.click = if wa.fire then MEMORY else c.click - dt
	c.knee = if wa.kick then MEMORY else c.knee - dt
	c.down = if wa.tackle then DOWN_MEMORY else c.down - dt
	local named = wa.defend and wa.wheel and wa.wheel ~= ""
	c.lift = if named and table.find(throws.THROWS, wa.wheel) then DOWN_MEMORY else c.lift - dt
	if named then c.name = wa.wheel end -- X or F in the middle of a hit comes right after it
	local stop = wb.defend and c.sinceF >= Config.throws.mash
	c.sinceF = if wb.defend then 0 else c.sinceF + dt -- hammering F is no block
	if (wb.push and wb.push ~= 0) or wb.right ~= 0 then
		c.want = { push = wb.push, right = wb.right, left = 0.5 }
	elseif c.want then
		c.want.left -= dt
		if c.want.left <= 0 then c.want = nil end
	end
	c.cover = math.max(0, math.min(1, c.cover + (if wb.block and not b.exhausted and not c.escape then dt else -dt) / Config.fists.blockTime))
	a.stamina = math.max(0, a.stamina - C.drain * dt)
	if a.stamina == 0 then a.exhausted = true end
	stand(g)
	if act.kind == "break" then
		if act.t >= C.breakTime then part(g) end
		return
	end
	if (act.kind == "throw" or act.kind == "stuffed") and not a.down and not b.down then
		local now = throws.stepThrow(match, g, stop)
		if now == "over" then begin(c, "idle") elseif now == "lost" then letGo(match, g, true) end
		return
	end
	if a.down or b.down or a.exhausted then return letGo(match, g, false) end
	if c.escape then return answer(match, g, wa, dt) end
	if act.kind ~= "idle" then
		local S = C.strikes[act.kind]
		if not act.landed and act.t >= S.hit then
			act.landed = true
			strike(match, g, act.kind, S)
		end
		if act.t >= S.time then begin(c, "idle") end
		return
	end
	if tryBreak(match, g) then return end
	if c.down > 0 then
		c.down, c.lift = 0, 0
		return takeDown(match, g)
	end
	if c.lift > 0 then
		c.lift, c.click, c.knee = 0, 0, 0
		return throws.loadThrow(match, g, c.name)
	end
	if not wa.aim and c.t >= C.least then return letGo(match, g, false) end
	local wants = if c.knee > 0 then "knee" elseif c.click > 0 then "short" elseif wb.fire and not b.exhausted then "answer" else nil
	if not wants then return end
	c.click, c.knee = 0, 0
	if wants ~= "knee" then c.hand = 1 - c.hand end
	local by = if wants == "answer" then b else a
	tire(by, C.strikes[wants].stamina)
	match.emit({
		type = if wants == "knee" then "kick" else "punch", id = by.id, name = if wants == "knee" then "knee" else "uppercut",
		hand = if c.hand ~= 0 then "R" else "L", power = 0, aim = "body", clinch = true,
	})
	begin(c, wants)
end

return clinch
