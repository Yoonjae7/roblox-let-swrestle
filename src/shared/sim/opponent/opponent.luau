-- The opponent. It plays by filling in a command, the same keys and mouse a person
-- has, and only goes by what it has seen and heard (senses).
--   shooting  gunfights     hands  fists, kicks, tackles     ground  wrestling
--   moving    footwork      paths  finding the way           aiming  the mouse hand
-- How good it is and what it likes to do: the web game's src/config/opponent.js.
-- A mind belongs to one fighter for one round. ../computer keeps them.
--   scramble  the pistol that turns up in a fist fight
local Config = require("../../Config")
local gunSpec = require("../combat/gunSpec")
local measure = require("../fighter/measure")
local aiming = require("./aiming")
local ground = require("./ground")
local hands = require("./hands")
local moving = require("./moving")
local paths = require("./paths")
local scramble = require("./scramble")
local senses = require("./senses")
local shooting = require("./shooting")

local DT = 1 / 120
local eyeHeight, guess, lookAt, gunUp, press, wayTo = measure.eyeHeight, senses.guess, aiming.lookAt, shooting.gunUp, moving.press, moving.wayTo

local opponent = {}

local function flat(a, b): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

local function otherOf(me, match)
	return if me == match.player then match.bot else match.player
end

-- A key pressed once, then left alone for a moment.
local function once(mind, name: string, seconds: number): boolean
	if (mind.waits[name] or -9) > mind.clock then return false end
	mind.waits[name] = mind.clock + seconds
	return true
end

-- rng: random numbers of its own, so that the match's stay as the players expect them.
function opponent.createMind(me, match, level: string, rng: () -> number)
	local mind = {
		level = level, skill = Config.opponents[level], rng = rng, clock = 0, waits = {}, once = once,
		senses = senses.createSenses(), aim = aiming.createAim(me.yaw), legs = moving.createLegs(), trigger = shooting.createTrigger(), hands = hands.createHands(),
		plan = "hunt", ["until"] = 0, think = 0, itch = rng() * 0.4, phase = 0, fetched = false, hid = false, slide = 0, duck = 0,
		-- Not there until they are needed: item, spot, search, searchFrom, turnTo, turned, dive, tie.
	} :: any
	mind.phase = rng() * 6
	local corner = otherOf(me, match).spawn -- everyone knows where the other corner is
	mind.senses.last = { x = corner.x, y = 0, z = corner.z, vx = 0, vz = 0, t = 0, sure = 0.5 }
	return mind
end

local function go(mind, plan: string, seconds: number)
	if mind.plan ~= plan then mind.legs.path, mind.legs.age = nil, 9 end
	mind.plan = plan
	mind["until"] = mind.clock + seconds
end

-- ---- Going to get something
local function still(match, item): boolean
	if not table.find(match.items, item) then return false end
	if item.kind == "gun" then return item.weapon ~= nil and not item.flying end
	return item.wait <= 0
end

-- Walk to the nearest thing that is `good`, if it isn't further than `most`.
local function fetch(mind, me, match, most: number, good: (any) -> boolean): boolean
	local found, near = nil, math.huge
	for _, item in match.items do
		if not still(match, item) or not good(item) then continue end
		local d = flat(item.pos, me.pos)
		if d < near then found, near = item, d end
	end
	if not found or near > most then return false end
	mind.item = found
	go(mind, "fetch", 2 + near / 3)
	return true
end

-- A better gun than the one it has.
local function wantedGun(mind, me, match): boolean
	if #me.guns > 1 then return false end
	for _, id in mind.skill.fetchOrder do
		if #me.guns == 1 and me.guns[1].id == id or mind.rng() > mind.skill.fetch[id] then continue end
		if fetch(mind, me, match, 24, function(i) return i.weapon ~= nil and i.weapon.id == id end) then return true end
	end
	return false
end

-- Any gun at all, if that is quicker than walking into theirs.
local function fetchGun(mind, me, match, far, now): boolean
	if now and far < 4 then return false end
	return fetch(mind, me, match, if now then math.min(30, far) else 30, function(i) return i.kind == "gun" and shooting.bulletsFor(me, i.weapon) > 0 end)
end

local function fetchBullets(mind, me, match): boolean
	return fetch(mind, me, match, 22, function(i)
		if i.kind ~= "ammo" then return false end
		for _, g in me.guns do if gunSpec(g.id).ammo == i.type then return true end end
		return false
	end)
end

-- What to do next. Several times a second, but it sticks with a plan for a while.
local function decide(mind, me, match)
	if scramble(mind, me, match) then return end
	local s, skill, rng, w = mind.senses, mind.skill, mind.rng, me.weapon
	local now, at = s.now, guess(mind)
	local far = if at then flat(at, me.pos) else 99
	local armed, spec = shooting.bestGun(me) >= 0, if w then gunSpec(w.id, w.mode) else nil
	if mind.plan == "fetch" and (not mind.item or not still(match, mind.item) or mind.clock > mind["until"] or (now and far < 4)) then
		mind.item = nil
		go(mind, "hunt", 0)
	end

	-- The itch to go and fight by hand grows when they're near, and faster when they can't shoot back.
	if now then
		mind.itch += 0.16 * skill.brawl * (if far > 11 then 0.03 elseif far > 6 then 0.13 else 0.36) * (if now.reloading and far < 9 then 3.5 else 1)
			* (if far < 3.5 then 2.5 else 1) * (0.4 + rng())
	end
	if mind.plan == "brawl" then
		local over, lost = mind.clock > mind["until"] and (far > 3.2 or not now), not now and s.hidden > 1.6
		if not armed or not (over or lost) then
			if not armed and not lost then fetchGun(mind, me, match, far, now) end
			return
		end
		mind.itch = 0
		go(mind, "hunt", 0)
	end
	if not armed then
		if not fetchGun(mind, me, match, far, now) then go(mind, if now then "brawl" else "hunt", 1) end
		return
	end
	if now and (mind.itch > 1 or (far < 2.8 and not now.armed and not now.down and rng() < 0.35 + skill.brawl * 0.4)) then
		mind.itch = 0
		go(mind, "brawl", skill.brawlTime[1] + (skill.brawlTime[2] - skill.brawlTime[1]) * rng())
		return
	end
	if mind.plan == "fetch" then return end

	local reloading = w ~= nil and w.reloading > 0
	local low = w and not me.holstered and w.reloading == 0 and me.spare[spec.ammo] > 0
		and (w.ammo == 0 or (w.ammo < spec.magazine * 0.35 and (not now or s.hidden > 0.5)))
	local broken = me.shield <= 0 and not mind.hid
	if mind.plan == "cover" then
		if mind.clock < mind["until"] or reloading then return end
		go(mind, "hunt", 0)
	end
	if (low or broken or reloading) and at and mind:once("cover?", 1.5) and rng() < skill.cover then
		if broken then mind.hid = true end
		local spot = paths.findCover(me.pos, at)
		if spot then
			mind.spot = spot
			go(mind, "cover", if low then 1.2 else 1 + rng() * 1.6)
			return
		end
	end
	if not mind.fetched and (not now or far > 7) then
		mind.fetched = true
		if wantedGun(mind, me, match) then return end
	end
	if w and me.spare[spec.ammo] == 0 and w.ammo < spec.magazine * 0.5 and not (now and far < 9) and mind:once("bullets", 3) then
		if fetchBullets(mind, me, match) then return end
	end
	go(mind, if now then "shoot" else "hunt", 0)
	if not now and s.hidden > 5 and mind:once("look", 3) then mind.search = nil end
end

-- ---- Doing it
local plans = {}

local function yawAlong(way): number return math.atan2(-way.x, -way.z) end

function plans.shoot(mind, me, match, cmd, dt)
	if mind.senses.now then shooting.gunfight(mind, me, cmd, dt) else plans.hunt(mind, me, match, cmd, dt) end
end

function plans.brawl(mind, me, match, cmd, dt)
	hands.brawl(mind, me, match, cmd, dt)
end

-- Goes to where it last saw or heard them, then looks around the map.
function plans.hunt(mind, me, _match, cmd, dt)
	local s, rng, at = mind.senses, mind.rng, guess(mind)
	local heard, goal, far = s.last.t, at, flat(at, me.pos)
	if mind.search or far < 1.6 then
		if not s.now and (not mind.searchFrom or mind.searchFrom < heard or not mind.search) then
			mind.search, mind.searchFrom = paths.somewhere(rng, me.pos), heard
		end
		goal = mind.search or at
	end
	if mind.search and heard > mind.searchFrom then -- something new
		mind.search, goal = nil, at
	end
	local armed, way = gunUp(mind, me, cmd), wayTo(mind, me, goal, dt, 1.2)
	if not way then
		mind.search, mind.searchFrom = nil, nil
		mind.turnTo = mind.aim.yaw + 1.5
		return
	end
	local w = me.weapon
	local spec = if w then gunSpec(w.id, w.mode) else nil
	if armed and w.ammo < spec.magazine * 0.5 and me.spare[spec.ammo] > 0 and w.reloading == 0 and s.hidden > 0.8 and mind:once("reload", 1) then cmd.reload = true end
	-- Far from them it runs; close by it walks with the gun ready, watching where they went.
	local near = s.clock - heard < 5 and far < 7
	if near and s.hidden < 2.5 then
		lookAt(mind, me, { x = at.x, y = 1.3, z = at.z }, eyeHeight(me), dt)
	else
		mind.turnTo = yawAlong(way)
	end
	press(cmd, me.yaw, way.x, way.z)
	if not near and me.stamina > 45 and cmd.forward > 0 then cmd.sprint = true end
	if me.sprinting and rng() < mind.skill.tricks * dt * 2 then mind.slide = 0.7 end
	mind.slide -= dt
	if mind.slide > 0 then cmd.crouch = true end
end

-- Out of sight: reload, wait a moment with the gun on the corner, then come back out.
function plans.cover(mind, me, _match, cmd, dt)
	local spot, s, at, w = mind.spot, mind.senses, guess(mind), me.weapon
	local way, armed = wayTo(mind, me, spot, dt, 0.45), gunUp(mind, me, cmd)
	local spec = if w then gunSpec(w.id, w.mode) else nil
	if armed and w.reloading == 0 and w.ammo < spec.magazine * 0.7 and me.spare[spec.ammo] > 0 and (not way or w.ammo == 0) and mind:once("reload", 0.6) then cmd.reload = true end
	local canShoot = s.now and armed and w.ammo > 0 and w.reloading == 0
	if way then
		local run = w and w.reloading == 0 and me.stamina > 25 and not s.now
		if run then
			mind.turnTo = yawAlong(way)
		else
			lookAt(mind, me, { x = at.x, y = 1.3, z = at.z }, eyeHeight(me), dt)
		end
		press(cmd, me.yaw, way.x, way.z)
		if run and cmd.forward > 0 then cmd.sprint = true end
		if canShoot then -- shoots, but keeps going the same way
			local forward, right = cmd.forward, cmd.right
			shooting.gunfight(mind, me, cmd, dt)
			cmd.forward, cmd.right, cmd.jump = forward, right, false
		end
		return
	end
	if canShoot then
		go(mind, "shoot", 0)
		shooting.gunfight(mind, me, cmd, dt)
		return
	end
	lookAt(mind, me, { x = at.x, y = 1.4, z = at.z }, eyeHeight(me), dt, true)
	cmd.crouch = spot.low
end

function plans.fetch(mind, me, _match, cmd, dt)
	local item = mind.item
	if not item then return end
	local far, high = flat(item.pos, me.pos), item.pos.y - me.pos.y - eyeHeight(me)
	if math.sqrt(far * far + high * high) < Config.items.reach - 0.12 then
		lookAt(mind, me, { x = item.pos.x, y = item.pos.y + 0.06, z = item.pos.z }, eyeHeight(me), dt)
		if me.near == item and mind:once("take", 0.35) then cmd.pickUp = true end
		if far > 1.1 then
			local way = wayTo(mind, me, item.pos, dt, 0.5)
			if way then press(cmd, me.yaw, way.x, way.z) end
		end
		return
	end
	local way = wayTo(mind, me, item.pos, dt, 0.3)
	if not way then
		mind.item = nil
		return
	end
	if mind.senses.now and gunUp(mind, me, cmd) and me.weapon.ammo > 0 and me.stamina < 30 then
		shooting.gunfight(mind, me, cmd, dt)
		press(cmd, me.yaw, way.x, way.z)
		return
	end
	mind.turnTo = yawAlong(way)
	press(cmd, me.yaw, way.x, way.z)
	if cmd.forward > 0 and me.stamina > 10 then cmd.sprint = true end
end

-- The keys and the mouse for this step.
function opponent.command(mind, me, match)
	local cmd = measure.emptyCommand() :: any
	mind.clock += DT
	mind.turnTo = nil
	if mind.turned then
		mind.aim.yaw += mind.turned
		mind.turned = nil
	end
	senses.sense(mind, me, otherOf(me, match), DT)
	if me.grapple then
		ground.wrestle(mind, me, cmd, DT)
		mind.plan, mind["until"] = "brawl", mind.clock + 1.2
	elseif not me.down and not (me.rising > 0) then
		mind.think -= DT
		if mind.think <= 0 then
			mind.think = 0.16
			decide(mind, me, match)
		end
		plans[mind.plan](mind, me, match, cmd, DT)
		if not me.tackle and not cmd.tackle then hands.answerDive(mind, me, match, cmd) end
		moving.unstick(mind, me, cmd, DT)
	end
	if mind.turnTo then aiming.face(mind, mind.turnTo, DT) end
	cmd.yaw, cmd.pitch = mind.aim.yaw, mind.aim.pitch
	return cmd
end

opponent.hear = senses.hear

return opponent
