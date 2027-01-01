--!optimize 2
-- Chooses and mixes the saved moves from the state of the rules: what animator.js, striking/ and
-- wrestling/play.js do in the web game.
--
--   local p = poser.new()                            once for each fighter
--   poser.update(dt, m, p1, p2, places)              every frame; p1 is m.player, p2 is m.bot
--   p.turns  every bone's turn in the order of read.BONES, x, y, z, w
--   p.hips   the hips' place, seen from p.root       p.root  { x, y, z, yaw }, all in metres
--   p.gunAt  "hand", "thigh" or "none"; where exactly is in index.gun
--   p:handle(e, m) for every event, p:reset() for a new round
--
-- Online the match is a fresh copy many times a second, and may jump back a little. So nothing of it is kept
-- here but names and numbers, and every clock runs on smoothly when the rules' one stumbles (see follow).
local Config = require("../Config")
local index = require("./index")
local read = require("./read")

local poser = {}
poser.__index = poser

local about = index.moves :: any
local HX, HY, HZ = read.HX, read.HY, read.HZ
local WAYS = { "f", "fr", "r", "br", "b", "bl", "l", "fl" } -- clockwise
local LEVEL = 1.45 -- in the look_ moves: looking straight ahead
local RISE = 1.05 -- seconds it takes to get up
local AGAIN = 0.15 -- a clock that goes back further than this began again

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function near(a: number, b: number, rate: number, dt: number): number return a + (b - a) * (1 - math.exp(-rate * dt)) end
local function toward(a: number, b: number, most: number): number return a + math.clamp(b - a, -most, most) end
local function wrap(a: number): number return math.atan2(math.sin(a), math.cos(a)) end

-- Working poses, shared by everyone: nothing in them outlives a call.
local A, B, C, D, E, F = read.pose(), read.pose(), read.pose(), read.pose(), read.pose(), read.pose()

local function newClock() return { raw = 0, shown = 0 } end
-- Runs along with a clock of the rules, without its stumbles. True when it began again.
local function follow(c, raw: number, dt: number): boolean
	local went = raw - c.raw
	c.raw = raw
	if went < -AGAIN or math.abs(raw - c.shown) > 0.35 then
		c.shown = raw
		return true
	end
	local was = c.shown
	local on = was + (if went >= 0 then math.min(went, 3 * dt + 0.01) elseif went < 0 then dt else 0)
	c.shown = math.max(was, on + (raw - on) * (1 - math.exp(-10 * dt)))
	return false
end
local function start(c, t: number) c.raw, c.shown = t, t end

function poser.new()
	local p = setmetatable({
		turns = read.pose(), hips = { x = 0, y = 0.95, z = 0 }, root = { x = 0, y = 0, z = 0, yaw = 0 }, gunAt = "none",
		work = read.pose(), kept = read.pose(), stride = newClock(), act = newClock(), strike = newClock(),
		ways = table.create(8, 0), hits = {},
	}, poser)
	for i = 1, 3 do p.hits[i] = { name = "", t = 9, amount = 0 } end
	p:reset()
	return p
end

-- As if just put there: the next update shows the right pose at once.
function poser.reset(p)
	p.fresh = true
	p.speed = 0
	p.time, p.move, p.sprint, p.air, p.guard, p.daze, p.tired, p.reach = 0, 0, 0, 0, 0, 0, 0, 0
	p.landed, p.hard, p.grounded, p.fell = 9, false, true, 0
	p.out, p.drawing, p.drawn, p.reload, p.reloaded, p.reloadName, p.reached = 0, false, 9, 0, 0, "pistol_reload", 0
	p.posed, p.since, p.pair = "", 0, ""
	p.blow, p.hand, p.blowOn, p.charge, p.side = "", "", 0, 0, false
	p.slip, p.slipped, p.hurt, p.hurtT, p.hurtK, p.hurtStage = "", 9, "", 9, 0, -1
	p.parry = 9
	p.melted, p.meltFor, p.inWorld = 1, 0, false
	p.pain, p.push, p.cover = 0, 0, 0
	for i = 1, 8 do p.ways[i] = 0 end
	p.ways[1] = 1
	for _, h in p.hits do h.t = 9 end
end

-- From what is shown now into whatever comes next. inWorld: the root is about to jump, so hold on to the place.
local function melt(p, seconds: number, inWorld: boolean?)
	if p.fresh then return end
	local r = p.root
	p.inWorld = inWorld == true
	if p.inWorld then read.keep(p.turns, r.x, r.y, r.z, r.yaw, p.kept) else read.copy(p.turns, p.kept) end
	p.melted, p.meltFor = 0, seconds
end

-- ---- On the feet ----
-- All eight directions of a way of running, mixed by p.ways, at this point of the stride.
local function steps(p, family: string, into)
	local u, sum = p.stride.shown % 2 / 2, 0
	for i, way in WAYS do
		local k = p.ways[i]
		if k < 0.02 then continue end
		local name = family .. way
		if not about[name] then name = (if family == "sprint_" then "run_" else "pistol_run_") .. way end
		local move = read.open(name)
		sum += k
		if sum == k then
			read.sample(move, 1, u * move.length, into)
		else
			read.sample(move, 1, u * move.length, E)
			read.blend(into, E, k / sum, into)
		end
	end
end

-- Slower than it was saved, a foot stays down longer: the legs of a slower way of going take over.
local SLOW = { run_ = "pistol_aim_", pistol_run_ = "pistol_aim_", guard_ = "block_" }

-- Standing and running of one kind together.
local function onFeet(p, still: string, family: string, into)
	if p.move < 0.99 then read.sample(read.open(still), 1, p.time, into) end
	if p.move <= 0.01 then return end
	steps(p, family, D)
	local slow = SLOW[family]
	if slow then
		local fast, low = about[family .. "f"].speed, about[slow .. "f"].speed
		local k = math.clamp((fast - p.speed) / (fast - low), 0, 1)
		if k > 0.02 then
			steps(p, slow, F)
			read.layer(F, D, 1, F)
			read.blend(D, F, k, D)
		end
	end
	if p.move >= 0.99 then
		read.copy(D, into)
		return
	end
	read.blend(into, D, p.move, into)
end

local function emptyHands(p, f, into)
	local low, g = f.crouch, p.guard
	if g < 0.99 or low > 0.01 then
		if low < 0.99 then onFeet(p, "stand", "run_", into) end
		if p.sprint > 0.01 and low < 0.99 then
			steps(p, "sprint_", C)
			read.blend(into, C, p.sprint, into)
		end
		if low > 0.01 then
			onFeet(p, "sneak", "sneak_", C)
			read.blend(into, C, if low >= 0.99 then 1 else smooth(low), into)
		end
	end
	if g <= 0.01 then return end
	onFeet(p, "guard", "guard_", C)
	local block = smooth(f.fists.block)
	if block > 0.01 then
		onFeet(p, "block", "block_", B)
		read.blend(C, B, block, C)
	end
	if low > 0.01 then read.layer(into, C, g, into) end -- the legs stay low
	read.blend(into, C, g * (1 - low), into)
end

local function withPistol(p, f, into)
	local low, aim = f.crouch, f.aim
	onFeet(p, "pistol_stand", "pistol_run_", into)
	if p.sprint > 0.01 then
		steps(p, "pistol_sprint_", C)
		read.blend(into, C, p.sprint, into)
	end
	if low > 0.01 then
		onFeet(p, "pistol_sneak", "pistol_sneak_", C)
		read.blend(into, C, smooth(low), into)
	end
	if aim > 0.005 then
		onFeet(p, "pistol_aim", "pistol_aim_", C)
		local k = smooth(aim)
		if low > 0.01 then read.layer(into, C, k, into) end
		read.blend(into, C, k * (1 - low), into)
		local between = math.min(1, aim / 0.15, (1 - aim) / 0.15) * (1 - p.move) * (1 - low)
		if between > 0.01 then -- both hands stay on the gun while it comes up
			read.sample(read.open("pistol_aiming"), 1, aim, C)
			read.blend(into, C, between, into)
		end
	end
end

-- Puts a pose over the whole body while standing, and over the upper body alone while the legs run.
local function over(p, pose, top, k: number)
	if k <= 0.005 then return end
	if p.move < 0.99 then read.blend(pose, top, k * (1 - p.move), pose) end
	if p.move > 0.01 then read.layer(pose, top, k, pose) end
end

-- ---- Strikes ----
-- Where a strike is in its saved move, from seconds in the move that was thrown with a tap.
local function heavyTime(tap, heavy, t: number, charge: number): number
	local full = heavy.full or heavy.drive
	if t < tap.drive then
		local u = (t - tap.load) / (tap.drive - tap.load)
		local cocked = heavy.load + (tap.drive - tap.load)
		return if u < 1 and charge <= 0 then heavy.load + (t - tap.load) else cocked + math.max(0, full - cocked) * charge
	elseif t < tap.back then
		return heavy.drive + (t - tap.drive) / (tap.back - tap.drive) * (heavy.back - heavy.drive)
	end
	return heavy.back + (t - tap.back)
end

local function strikes(p, f, pose, dt: number)
	local s = f.fists
	local on = s.punch >= 0 and s.strike ~= nil and not f.down
	if on then
		local name, side = `{s.strike}_{s.hand}`, false
		if not about[name] then name, side = `{s.strike}_{if s.hand == "R" then "L" else "R"}`, true end
		if s.aim == "body" and about[name .. "_body"] then name ..= "_body" end
		if about[name] then
			local a, spec = about[name].stage, Config.strikes[s.strike]
			local t = if s.stage == "load" then a.load + math.min(1, s.t / spec.load) * (a.drive - a.load)
				elseif s.stage == "drive" then a.drive + math.min(1, s.t / spec.drive) * (a.back - a.drive)
				else a.back + math.min(1, s.t / (spec.back + s.late)) * (a.over - a.back)
			local again = follow(p.strike, t, dt)
			if name ~= p.blow or again or p.side ~= side then
				if p.blowOn > 0.05 then melt(p, 0.1) end
				p.blow, p.side, p.charge = name, side, 0
				start(p.strike, t)
			end
			p.charge = near(p.charge, math.max(s.charge, s.power), 40, dt)
		end
	else
		p.strike.shown += dt
	end
	-- Hands that were down are where the strike needs them by the time it lands.
	local arrive = if on and p.blow ~= "" then math.min(0.15, about[p.blow].stage.back - about[p.blow].stage.load) else 0.2
	p.blowOn = toward(p.blowOn, if on then 1 else 0, dt / arrive)
	if p.blowOn <= 0 or p.blow == "" then return end
	local move, t, heavy = read.open(p.blow), p.strike.shown, p.blow .. "_heavy"
	read.sample(move, 1, t, B, p.side)
	if about[heavy] and p.charge > 0.01 then
		read.sample(read.open(heavy), 1, heavyTime(about[p.blow].stage, about[heavy].stage, t, math.min(1, s.charge)), C, p.side)
		read.blend(B, C, smooth(p.charge), B)
	end
	local k = smooth(p.blowOn)
	local spec = Config.strikes[string.match(p.blow, "^%a+") :: string]
	if spec and (spec.kick or spec.special) then read.blend(pose, B, k, pose) else over(p, pose, B, k) end
end

-- ---- Hits, on top of everything ----
function poser.handle(p, e, m)
	local f = if p.id then m[p.id] else nil
	if not f or e.id ~= p.id then return end
	if e.type == "parry" then p.parry = 0; return end
	local strength = if e.type == "shieldHit" then 0.35 elseif e.type == "shieldBreak" then 1.5
		elseif e.type == "healthHit" then (if e.part == "head" then 1.2 else 0.8) else 0
	if strength == 0 or e.slam or f.grapple or f.down then return end
	if e.punch then strength = if e.type == "healthHit" and not e.blocked then 0.3 else 0.1 end
	local name, n = "hit_front", e.normal
	if n then
		local s, c = math.sin(p.root.yaw), math.cos(p.root.yaw)
		local x, z = -(c * n.x - s * n.z), -(s * n.x + c * n.z) -- the way it pushes, seen from the body
		if math.abs(x) > math.abs(z) then
			name = if x > 0 then "hit_left" else "hit_right"
		elseif z < 0 then
			name = "hit_back"
		elseif e.point then
			local off = (c * (e.point.x - p.root.x) - s * (e.point.z - p.root.z)) * -5
			name = if off > 0.5 then "hit_front_R" elseif off < -0.5 then "hit_front_L" else name
		end
	end
	local slot = p.hits[1]
	for _, h in p.hits do if h.t > slot.t then slot = h end end -- the one that has faded most
	slot.name, slot.t, slot.amount = name, 0, strength
end

local function shaken(p, f, pose, dt: number)
	local legs, s = 1 - p.move, f.fists
	local h = s.hurt
	if h then
		local name = `hurt_{h.part}_{h.line}{if h.blocked then "_blocked" else ""}_{if h.side < 0 then "L" else "R"}`
		if not about[name] then name = if h.part == "legs" then "hurt_legs_round_R" elseif h.part == "body" then "hurt_body_straight_R" else "hurt_head_straight_R" end
		local t = h.t / h.time * 0.68
		if name ~= p.hurt or t < p.hurtT - AGAIN or h.stage ~= p.hurtStage then
			if p.hurtT < 0.5 then melt(p, 0.07) end
			p.hurt, p.hurtT, p.hurtStage = name, t, h.stage
		end
		local d, yaw = h.dir, p.root.yaw
		local behind = d.x * -math.sin(yaw) + d.z * -math.cos(yaw) > 0.2
		p.hurtT, p.hurtK = math.max(p.hurtT, t), math.min(1.5, h.power) * (if behind then -1 else 1)
	else
		p.hurtT += dt
	end
	if p.hurt ~= "" and p.hurtT < 0.8 then read.add(pose, read.open(p.hurt), p.hurtT, p.hurtK, legs) end
	if p.parry < 0.5 then
		p.parry += dt
		read.add(pose, read.open("parry"), p.parry, 1, 0)
	end
	for _, hit in p.hits do
		if hit.t >= 0.8 then continue end
		hit.t += dt
		read.add(pose, read.open(hit.name), hit.t, hit.amount, legs)
	end
end

-- ---- The gun ----
local function gun(p, f, dt: number)
	local up = not f.holstered and not f.down and f.weapon ~= nil and not f.bare
	if up ~= p.drawing then -- turned round halfway: on from there
		p.drawing = up
		if p.drawn < 0.5 then melt(p, 0.12) end
		p.drawn = if up then p.out * 0.4 else (1 - p.out) * 0.55
	elseif p.fresh then
		p.drawn, p.out = 9, if up then 1 else 0
	end
	p.drawn += dt
	p.out = toward(p.out, if up then 1 else 0, dt / (if up then 0.4 else 0.55))
	if #f.guns == 0 then
		p.gunAt = "none"
	else
		p.gunAt = if up == (p.drawn >= (if up then index.gun.drawn else index.gun.away)) then "hand" else "thigh"
	end
end

local function useGun(p, f, pose, dt: number)
	if p.drawn < 0.6 then
		read.sample(read.open(if p.drawing then "pistol_draw" else "pistol_away"), 1, p.drawn, B)
		local k = smooth(p.drawn / 0.12) * (1 - smooth((p.drawn - 0.4) / 0.2))
		read.layer(pose, B, k, pose)
	end
	local w = f.weapon
	local loading = w ~= nil and w.reloading > 0 and not f.holstered
	if loading then
		p.reloadName = if w.reloadFromEmpty then "pistol_reload_empty" else "pistol_reload"
		p.reloaded = (1 - w.reloading / w.reloadLength) * about[p.reloadName].length
	end
	p.reload = toward(p.reload, if loading then 1 else 0, dt / 0.12)
	if p.reload > 0 then
		read.sample(read.open(p.reloadName), 1, p.reloaded, B)
		read.layer(pose, B, smooth(p.reload), pose)
		if not loading then pose[read.MAGAZINE] = 0 end
	end
	if w and p.out > 0.9 and w.sinceShot < 0.4 then -- it kicks at once and settles
		read.add(pose, read.open("pistol_shot"), w.sinceShot, 1 - f.aim, 0, 0.4)
		read.add(pose, read.open("pistol_aim_shot"), w.sinceShot, f.aim, 0, 0.4)
	end
end

-- Head, chest and gun follow where you look.
local function look(p, f, pose, armed: number)
	local t, g = f.pitch + LEVEL, p.guard
	if math.abs(f.pitch) < 0.002 then return end
	read.add(pose, read.open("look"), t, (1 - armed) * (1 - g), 0, LEVEL)
	read.add(pose, read.open("guard_look"), t, (1 - armed) * g, 0, LEVEL)
	local a = smooth(f.aim)
	local k = armed * (1 - 0.7 * p.sprint * (1 - a))
	read.add(pose, read.open("pistol_look"), t, k * (1 - a), 0, LEVEL)
	read.add(pose, read.open("pistol_aim_look"), t, k * a, 0, LEVEL)
end

-- ---- Poses for the whole body: lying, diving, sliding ----
local function wholeBody(p, f): (string?, number)
	local s, k = f.fists, f.tackle
	if f.rising > 0 then
		if s.floored and f.riseTime then
			local fell = s.fell
			local name = if fell and fell.line == "round" then (if fell.side < 0 then "knocked_round_L" else "knocked_round_R") else "knocked_straight"
			return name, f.riseTime - f.rising
		end
		return "get_up", RISE - f.rising
	elseif f.down then
		local left = Config.bot.respawnDelay - f.downTime
		if left < RISE and f.downTime > RISE then return "get_up", RISE - left end
		if f.broken then return `broken_{f.broken.at}_{f.broken.arm}`, f.downTime end
		if f.downTime < about.fall.length then return "fall", f.downTime end
		return "lie", -1
	elseif k then
		if k.flying then
			if k.missed then return "flop", k.t - (k.landed or k.t) end
			if k.diving then return "leap", k.flew end
		else
			return if k.threw then "dive_threw" else "dive", k.t
		end
	elseif f.sliding then
		return if p.out > 0.5 then "pistol_slide" else "slide", -1
	end
	return nil, 0
end

local function alone(p, f, at, dt: number)
	local r, pose = p.root, p.work
	local speed = math.sqrt(f.vel.x * f.vel.x + f.vel.z * f.vel.z)
	local was = p.pair ~= ""
	local turn = wrap(f.bodyYaw - r.yaw)
	local name, t = wholeBody(p, f)
	local posed = name or ""
	if was then
		melt(p, 0.22, true)
		p.pair, p.move, p.sprint, p.air, p.guard, p.blowOn, p.reach, p.daze = "", 0, 0, 0, 0, 0, 0, 0
		p.pain, p.push, p.cover = 0, 0, 0
		p.posed, p.since = posed, 0
		start(p.act, t)
	elseif posed ~= p.posed then
		-- Getting up and breaking a fall keep their place; anything that runs takes its pose along.
		melt(p, if name == "lie" then 0.3 elseif name == "leap" then 0.1 else 0.17, math.abs(turn) > 0.7)
		p.posed, p.since = posed, 0
		start(p.act, t)
	elseif math.abs(turn) > 0.7 and not p.fresh then
		melt(p, 0.15, true)
	end
	if p.fresh or was or math.abs(turn) > 0.7 then r.yaw = f.bodyYaw else r.yaw += turn * (1 - math.exp(-45 * dt)) end
	r.x, r.y, r.z = at.x, at.y, at.z

	-- Everything that fades in and out, whatever is shown.
	p.time += dt
	p.since += dt
	local s = f.fists
	if p.fresh then start(p.stride, f.stride) elseif follow(p.stride, f.stride, dt * 3) then melt(p, 0.12) end
	p.move = near(p.move, if f.grounded then math.clamp(speed / 2.4, 0, 1) else p.move, 14, dt)
	if p.move < 0.01 and speed < 0.3 then p.move = 0 end
	p.speed = near(p.speed, speed, 20, dt)
	p.sprint = near(p.sprint, if f.sprinting and speed > Config.movement.runSpeed * 0.95 then 1 else 0, 9, dt)
	p.air = near(p.air, if f.grounded then 0 else 1, if f.grounded then 22 else 15, dt)
	if p.air < 0.005 then p.air = 0 end
	if f.grounded and not p.grounded then p.landed, p.hard = 0, p.fell > 9 end
	if not f.grounded then p.fell = -f.vel.y end
	p.grounded = f.grounded
	p.landed += dt
	local fighting = f.holstered and not f.down and not f.tackle and f.rising <= 0 and (s.up > 0 or s.block > 0 or s.punch >= 0)
	p.guard = near(p.guard, if fighting then 1 else 0, if s.punch >= 0 or s.block > 0 then 24 else 9, dt)
	if p.guard < 0.005 then p.guard = 0 end
	if speed > 0.4 then
		local sin, cos = math.sin(r.yaw), math.cos(r.yaw)
		local way = math.atan2(cos * f.vel.x - sin * f.vel.z, -sin * f.vel.x - cos * f.vel.z) / (math.pi / 4) % 8
		local first = math.floor(way)
		local part, sum = way - first, 0
		for i = 1, 8 do
			local want = if i == first % 8 + 1 then 1 - part elseif i == (first + 1) % 8 + 1 then part else 0
			p.ways[i] = if p.move < 0.05 then want else near(p.ways[i], want, 13, dt)
			sum += p.ways[i]
		end
		for i = 1, 8 do p.ways[i] /= sum end
	end
	gun(p, f, dt)

	if name then
		local move = read.open(name)
		if t < 0 then
			t = p.since
		else
			if follow(p.act, t, dt) then melt(p, 0.15) end
			t = p.act.shown
		end
		read.sample(move, 1, t, pose)
		p.blowOn, p.landed, p.slipped = 0, 9, 9
		if name ~= "lie" and name ~= "fall" then shaken(p, f, pose, dt) end
		return
	end

	local armed = smooth((p.out - 0.35) / 0.65)
	if armed < 1 then emptyHands(p, f, pose) end
	if armed > 0 then
		withPistol(p, f, A)
		if armed >= 1 then read.copy(A, pose) else read.blend(pose, A, armed, pose) end
	end
	if p.landed < 0.6 and p.move < 0.95 then
		read.sample(read.open(if armed > 0.5 then "pistol_land" elseif p.hard then "land_hard" else "land"), 1, p.landed, B)
		read.blend(pose, B, (1 - p.move) * (1 - p.guard) * (1 - smooth((p.landed - 0.3) / 0.3)), pose)
	end
	if p.air > 0 then
		local up = math.sqrt(2 * Config.movement.gravity * Config.movement.jumpHeight)
		local flown = math.clamp((up - (if f.grounded then -p.fell else f.vel.y)) / Config.movement.gravity, 0, 0.8)
		read.sample(read.open(if armed > 0.5 then "pistol_jump" else "jump"), 1, flown, B)
		if p.move > 0.01 then
			read.sample(read.open(if armed > 0.5 then "pistol_run_jump" else "run_jump"), 1, flown, C)
			read.blend(B, C, p.move, B)
		end
		if p.guard > 0.01 then read.layer(B, pose, p.guard, B) end
		read.blend(pose, B, p.air, pose)
	end

	-- Hands up: slipping, reaching, dazed, out of breath.
	local slip = s.slip
	if slip then
		if slip.name ~= p.slip or slip.t < p.slipped - AGAIN then
			if p.slipped < 0.5 then melt(p, 0.1) end
			p.slip, p.slipped = slip.name, slip.t
		end
		p.slipped = math.max(p.slipped, slip.t)
	else
		p.slipped += dt
	end
	if p.slipped < 0.6 then read.add(pose, read.open("slip_" .. p.slip), p.slipped, 1, 1 - p.move) end
	p.reach = near(p.reach, if s.reach then 1 else 0, if s.reach then 20 else 12, dt)
	if p.reach > 0.01 then
		if s.reach then p.reached = s.reach end
		read.sample(read.open("reach"), 1, math.min(p.reached, Config.clinch.time), B)
		over(p, pose, B, p.reach)
	end
	p.daze = near(p.daze, if s.stun > 0 then 1 else 0, if s.stun > 0 then 9 else 4, dt)
	if p.daze > 0.01 then
		read.sample(read.open("dazed"), 1, p.time, B)
		over(p, pose, B, p.daze)
	end
	p.tired = near(p.tired, if f.exhausted then 1 else 0, 3, dt)
	local puff = p.tired * p.guard * (1 - p.daze) * (1 - s.block)
	if puff > 0.01 then
		read.sample(read.open("tired"), 1, p.time, B)
		over(p, pose, B, puff)
	end
	strikes(p, f, pose, dt)
	useGun(p, f, pose, dt)
	look(p, f, pose, armed)
	shaken(p, f, pose, dt)
end

-- ---- Two together ----
-- Which move a grapple is in: name, its clock, whether that clock is time, mirrored, seconds to melt into it.
local function onGround(s): (string, number, boolean)
	local act, e, side = s.act, s.escape, if s.side < 0 then -1 else 1
	local at, kind, t = act.from or s.at, act.kind, math.max(0, act.t)
	local G = Config.ground
	if not G.positions[at] and at ~= "guillotine" then at = s.at end
	local own = "ground_" .. at
	local way = if ((if e then e.dir else act.dir) or 1) * side > 0 then "R" else "L"
	if e then return own .. (if kind == "hold" then "_hold_shrimp_" else "_shrimp_") .. way, e.t, true end
	if kind == "strike" then return own .. (if (s.hand or 0) ~= 0 then "_hit_R" else "_hit_L"), t, true end
	if kind == "hold" then
		local beats = (t - G.holdSetUp[at]) / G.holdBeat
		if beats >= 0 then return own .. "_squeeze", math.min(1, act.strain * 0.94 + 0.06 * (0.5 - 0.5 * math.cos(beats * 2 * math.pi))), false end
		if at == "darce" then return if (act.travel or 1) * side < 0 then "ground_darce_hold_L" else "ground_darce_hold_R", t, true end
		return own .. "_hold", t, true
	end
	if kind == "choke" then
		return "ground_guillotine_choke", math.min(1, act.strain * 0.9 + (if act.squeezing then 0.1 * (0.5 - 0.5 * math.cos((act.held or 0) / G.holdBeat * 2 * math.pi)) else 0)), false
	end
	if kind == "snap" then return if at == "guillotine" then "ground_guillotine_choked" else own .. "_snap", t, true end
	if kind == "stand" then return own .. (if s.snapped and about[own .. "_stand_broken"] then "_stand_broken" else "_stand"), t, true end
	if kind == "lose" then return own .. "_lose_" .. way, t, true end
	if kind == "reverse" then
		local name = own .. "_reverse_" .. way
		return if about[name] then name else own .. "_reverse_L", t, true
	end
	if kind == "advance" or kind == "retreat" then return own .. "_to_" .. act.to, t, true end
	if kind == "pounce" then return "ground_pounce_" .. s.at, t, true end
	if kind == "settle" then return if act.from == "suplexed" then "ground_settle" else "ground_settle_back", t, true end
	local other = "ground_" .. kind -- drop, suplex, block, through, stuffed, off
	if about[other] then return other, t, true end
	return own, t, true
end

local function inClinch(c): (string, number, boolean)
	local act = c.act
	local kind, t = act.kind, math.max(0, act.t)
	if kind == "short" or kind == "answer" then return `clinch_{kind}_{if c.hand ~= 0 then "R" else "L"}`, t, true end
	if kind == "knee" then return "clinch_knee", t, true end
	if kind == "break" then return if act.thrown then "clinch_out" else "clinch_loose", t, true end
	if kind == "throw" then return "clinch_load_" .. act.name, t / act.time * about["clinch_load_" .. act.name].length, true end
	if kind == "stuffed" then return "clinch_stuffed_" .. act.name, t, true end
	return "clinch", t, true
end

-- How badly it hurts, 0 to about 1.3, and whether it is a who feels it.
local function painOf(s): (number, boolean)
	local act, G = s.act, Config.ground
	local at, kind = act.from or s.at, act.kind
	local here = G.positions[at]
	local out = here ~= nil and here.breaks == "out"
	if kind == "stand" then return if s.snapped and not out then 0.6 else 0, false end
	if kind == "snap" then return if not act.done then 1.1 elseif out then 0 elseif act.t < G.snap.hit + 0.42 then 1.35 else 0.85, false end
	if kind == "choke" then return if act.squeezing then 0.55 * math.max(0.15, 1 - math.max(0, act.strain - 0.55) / 0.4) else 0.2, true end
	if kind ~= "hold" then return 0, false end
	if act.t < G.holdSetUp[at] then return 0.15, false end
	return if out and act.strain > 0.6 then 0.9 * math.max(0.1, 1 - (act.strain - 0.6) / 0.4) else 0.25 + 0.75 * act.strain, false
end

local function together(p, f, g, dt: number)
	local first = g.a.id == f.id
	local s = g.ground or g.clinch
	local name, t, timed = g.move, g.clock, true
	local flip = g.side ~= nil and g.side < 0 and name ~= "seoi"
	if g.ground then
		name, t, timed = onGround(g.ground)
		flip = g.ground.side < 0
	elseif g.clinch then
		name, t, timed = inClinch(g.clinch)
		flip = false
	end
	if not about[name] then name = "ground_guard" end
	local key = if first then name else name .. " b" -- they may have changed places
	local new = p.pair == ""
	local again = follow(p.act, t, dt)
	if key ~= p.pair or p.side ~= flip or (again and timed) then
		local held = string.find(p.pair, "shrimp") and not string.find(name, "lose") and not string.find(name, "off")
		melt(p, if new then (if name == "spear" then 0.12 elseif g.clinch then 0.15 else 0.2)
			elseif held then 0.32 elseif name == "seoi" and (g.began or 0) > 0.1 then 0.24 else about[name].melt or 0.17, true)
		p.pair, p.side = key, flip
		start(p.act, t)
	end
	if new then p.posed, p.blowOn, p.drawn, p.reload, p.hurtT, p.parry, p.slipped, p.landed = "", 0, math.max(p.drawn, 0), 0, 9, 9, 9, 9 end
	if not timed then -- not a clock: how far a hold has come
		p.act.shown = if p.melted < 0.01 then t else near(p.act.shown, t, 25, dt)
		p.act.raw = t
	end
	p.time += dt
	gun(p, f, dt)
	local r, pose = p.root, p.work
	r.x, r.y, r.z, r.yaw = f.root.x, f.root.y, f.root.z, f.root.yaw
	local person = if first then 1 else 2
	read.sample(read.open(name), person, p.act.shown, pose, flip)

	-- The one below covers up.
	local e, kind = s and s.escape, s and s.act.kind
	local cover = if s and not first and not e and kind ~= "reverse" and kind ~= "break" then s.cover or 0 else 0
	p.cover = near(p.cover, cover, 22, dt)
	if p.cover > 0.01 then
		local hide = "cover_" .. (if g.ground then g.ground.at else "clinch")
		if about[hide] then
			read.sample(read.open(hide), 2, 0, B, flip)
			read.arms(pose, B, smooth(p.cover), pose)
		end
	end
	-- Both strain while the one below tries to get out.
	p.push = near(p.push, if e then e.dir else 0, if e then 14 else 9, dt)
	if math.abs(p.push) > 0.01 then
		local x = math.sin(p.time * 26) * 0.012 * math.abs(p.push)
		pose[HX] += if first then x else -x
		pose[HY] += math.max(0, x)
	end
	local pain, isA = 0, false
	if g.ground then pain, isA = painOf(g.ground) end
	if isA ~= first then pain = 0 end
	p.pain = near(p.pain, pain, if pain > p.pain then 16 else 7, dt)
	read.writhe(pose, p.pain, p.time)
end

-- ---- Every frame ----
-- In a few moves of the web game a forearm or a foot flips round between two frames. Nothing may turn faster
-- than its fastest real move, so that a flip becomes a quick roll.
local MOST = math.rad(4000)
local function limit(from: { number }, to: { number }, dt: number)
	local most = MOST * dt
	if most > 3 then return end
	local cos = math.cos(most / 2)
	for i = 5, #read.BONES * 4 - 3, 4 do
		local ax, ay, az, aw, x, y, z, w = from[i], from[i + 1], from[i + 2], from[i + 3], to[i], to[i + 1], to[i + 2], to[i + 3]
		local dot = ax * x + ay * y + az * z + aw * w
		if math.abs(dot) >= cos then continue end
		if dot < 0 then dot, x, y, z, w = -dot, -x, -y, -z, -w end
		local half = math.acos(math.min(1, dot))
		local s = math.sin(half)
		local p, q = math.sin(half - most / 2) / s, math.sin(most / 2) / s
		to[i], to[i + 1], to[i + 2], to[i + 3] = ax * p + x * q, ay * p + y * q, az * p + z * q, aw * p + w * q
	end
end

local function one(p, f, g, at, dt: number)
	p.id = f.id
	if g and f.root then together(p, f, g, dt) else alone(p, f, at, dt) end
	local r, first = p.root, p.fresh
	if first then
		p.melted, p.fresh = 1, false
	elseif p.melted < 1 then
		-- The moment it changes still shows the old pose: the new one comes in from there.
		p.melted = math.min(1, p.melted + dt / p.meltFor)
		if p.inWorld then
			read.melt(p.kept, p.work, r.x, r.y, r.z, r.yaw, p.melted)
		elseif p.melted < 1 then
			local out = p.work[read.MAGAZINE]
			read.blend(p.kept, p.work, smooth(p.melted), p.work)
			p.work[read.MAGAZINE] = out
		end
	end
	if not first then limit(p.turns, p.work, dt) end
	read.copy(p.work, p.turns)
	p.hips.x, p.hips.y, p.hips.z = p.turns[HX], p.turns[HY], p.turns[HZ]
end

-- places: where each one is drawn in this frame, { player = { x, y, z }, bot = { x, y, z } }.
function poser.update(dt: number, m, p1, p2, places)
	local g = m.grapples[1]
	one(p1, m.player, if m.player.grapple then g else nil, places.player, dt)
	one(p2, m.bot, if m.bot.grapple then g else nil, places.bot, dt)
end

return poser
