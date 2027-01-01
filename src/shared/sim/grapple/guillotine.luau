-- The guillotine: right click and F against a tackle. You catch the head on the way
-- in, stand over them for a moment, then fall back into guard with the neck in your arms.
-- Here the one BELOW (b) attacks: hold right click to squeeze, X rolls them over into
-- the mount, and if they posture out you are on your back in your own guard.
local Config = require("../../Config")
local damage = require("../combat/damage")
local tire = require("../combat/hands").tire
local ground = require("./ground")
local reversal = require("./reversal")
local begin = ground.begin

local guillotine = {}

local function facing(f, dir) return if math.cos(f.yaw) * -dir.z - math.sin(f.yaw) * dir.x < 0 then -1 else 1 end

local function throat(g)
	local b, dir = g.b, g.dir
	return { x = b.pos.x + dir.x * 0.2, y = b.pos.y + 0.4, z = b.pos.z + dir.z * 0.2 }
end

-- The head is free: they are on top, in your guard.
local function slipOut(match, g)
	local s = g.ground
	s.at, s.side = "guard", 1
	begin(s, "idle")
	s.wait, s.open = 0.5, 0
	match.emit({ type = "lostPosition", id = g.b.id, by = g.a.id })
	match.emit({ type = "position", id = g.a.id, at = "guard" })
end

-- The caught one pushes up and to a side; b has to follow the same way to keep the neck.
local function tryPosture(match, g, wa): boolean
	local G, s, a, b = Config.ground, g.ground, g.a, g.b
	local side = if wa.push and wa.push ~= 0 then wa.push else wa.right * facing(a, g.dir)
	if side == 0 or s.wait > 0 or s.open > 0 or a.stamina < G.escapeStamina then return false end
	tire(a, G.escapeStamina)
	a.think, a.side = nil, nil
	s.escape = { dir = side, key = side * facing(b, g.dir), t = 0, window = G.guillotine.window * (1.4 - 0.4 * a.stamina / Config.stamina.max), by = "a" }
	match.emit({ type = "escape", id = a.id, by = b.id })
	return true
end

local function answer(match, g, wb, dt)
	local G, s = Config.ground, g.ground
	local e = s.escape
	e.t += dt
	s.act.t -= dt
	if wb.tap == 0 and e.t < e.window then return end
	s.escape, s.wait = nil, G.escapeRest
	if wb.tap ~= e.key then return slipOut(match, g) end
	s.open = G.openTime
	match.emit({ type = "kept", id = g.b.id })
end

-- Out cold. b rolls them off and stands up.
local function out(match, g)
	local G, a, b, act = Config.ground, g.a, g.b, g.ground.act
	if not act.done and act.t >= G.snap.hit then
		act.done = true
		local point = throat(g)
		match.emit({ type = "break", id = a.id, by = b.id, name = G.guillotine.hold, breaks = "out", point = point })
		damage.applyDamage(a, a.health, { by = b.id, point = point, normal = { x = 0, y = 1, z = 0 }, hold = true, ground = true, slam = true }, match.emit, { ignoreShield = true })
	end
	if act.t >= G.snap.time then reversal.rollOver(match, g, 1) end
end

-- What is left to do once both are on the floor. wa, wb: this step's fresh key presses.
function guillotine.stepGuillotine(match, g, wa, wb, dt)
	local G, s, a, b = Config.ground, g.ground, g.a, g.b
	local C = G.guillotine
	if s.act.kind == "reverse" then return end
	if s.act.kind == "snap" then return out(match, g) end
	if s.act.kind ~= "choke" then begin(s, "choke", { strain = 0, beats = 0, loose = 0 }) end
	local now = s.act
	if s.escape then return answer(match, g, wb, dt) end
	if tryPosture(match, g, wa) then return end
	if wb.tackle and s.wait <= 0 and not b.exhausted and b.stamina >= G.reversal.stamina then
		tire(b, G.reversal.stamina)
		match.emit({ type = "reversal", id = b.id, by = a.id })
		return reversal.rollOver(match, g, if wb.right ~= 0 then wb.right else 1)
	end
	now.squeezing = not not wb.aim and not b.exhausted
	if not now.squeezing then
		now.loose += dt
		now.strain = math.max(0, now.strain - dt * 0.3)
		if now.loose > C.letGo then slipOut(match, g) end
		return
	end
	now.loose = 0
	now.held = (now.held or 0) + dt
	local weak = 1 - math.min(1, a.health / Config.fighter.health)
	now.strain = math.min(1, now.strain + dt / C.breakTime * (1 + weak * G.hurtBreaks))
	if now.strain >= 1 then
		match.emit({ type = "wrench", id = a.id, by = b.id })
		return begin(s, "snap", { strain = 1 })
	end
	local due = math.floor(now.held / G.holdBeat)
	if due <= now.beats then return end
	now.beats = due
	local point = throat(g)
	match.emit({ type = "squeeze", id = a.id, by = b.id, point = point, strain = now.strain })
	damage.applyDamage(a, math.min(C.damage, a.health - 1), { by = b.id, point = point, normal = { x = 0, y = 1, z = 0 }, hold = true, ground = true, slam = true }, match.emit, { ignoreShield = true })
end

return guillotine
