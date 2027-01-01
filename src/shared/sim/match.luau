-- The whole game state and its rules, for two real players. Commands go in, events come out.
-- The two are called "player" and "bot", as in the web game: those are the names of the spawns.
-- Pick the map first, with arena.useMap.
local Config = require("../Config")
local arena = require("./world/arena")
local random = require("./rng")
local fighter = require("./fighter/fighter")
local weapon = require("./combat/weapon")
local projectiles = require("./combat/projectiles")
local damage = require("./combat/damage")
local rounds = require("./rounds")
local closeCombat = require("./closeCombat")
local items = require("./world/items")
local hiddenGun = require("./world/hiddenGun")
local talk = require("./talk")

local STEP = 1 / 120 -- small steps keep input lag low
local STAYS_WITHIN = 7 -- knocked further from its spot than this, a fighter gets up back there

local match = { STEP = STEP }

-- Both back where they started: full shield, health and bullets, the table laid again.
local function restartRound(m)
	for _, f in m.fighters do -- the tables stay the same ones, so others may keep them
		local fresh = fighter.createFighter(f.id, arena.current.spawns[f.id], m.loadout)
		table.clear(f)
		for k, v in fresh do f[k] = v end
	end
	m.bullets, m.grapples, m.items = {}, {}, if m.bare then {} else items.create(m.loadout)
	hiddenGun.hide(m)
end

-- Begin again from nothing, on the map in use now. The match and its fighters stay the same tables.
function match.start(m, seed: number?, loadout: { string }?, options)
	m.loadout = loadout or Config.loadout
	m.time, m.rng = 0, random(seed or 1)
	m.rounds, m.talk = rounds.createRounds(options), nil
	m.bare = options and options.bare or nil
	table.clear(m.events)
	restartRound(m)
	if m.rounds.mode == "match" then m.emit({ type = "roundStart", round = 1 }) end
	return m
end

-- options: { mode = "match" or "practice", scene = "yard", bare = true for an empty table }, and see rounds. In practice there are no rounds:
-- whoever goes down gets up again.
-- Events pile up in m.events: read them after each step, then table.clear them.
function match.create(seed: number?, loadout: { string }?, options)
	local m: any = { events = {}, bullets = {}, items = {}, grapples = {} }
	m.emit = function(e)
		table.insert(m.events, e)
		rounds.keepScore(m, e)
	end
	local spawns = arena.current.spawns
	m.player = fighter.createFighter("player", spawns.player)
	m.bot = fighter.createFighter("bot", spawns.bot)
	m.fighters = { m.player, m.bot }
	return match.start(m, seed, loadout, options)
end

-- Only looking around: before the bell, after the last hit, or when no command came.
local function stand(m, f, cmd)
	if m.rounds.phase == "talk" and m.talk then
		local acted = talk.command(f, m, cmd or fighter.emptyCommand())
		if acted then return acted end
	end
	local still = fighter.emptyCommand()
	still.yaw = if cmd then cmd.yaw else f.yaw
	still.pitch = if cmd then cmd.pitch else f.pitch
	return still
end

-- Tied up with someone: you can look around and answer, nothing else.
local function holdOn(f, cmd)
	f.prevPos.x, f.prevPos.y, f.prevPos.z = f.pos.x, f.pos.y, f.pos.z
	f.yaw, f.pitch = cmd.yaw, cmd.pitch
	fighter.blendHolster(f, STEP)
	closeCombat.answerTackle(f, cmd)
end

local function stepOne(m, f, wish)
	if f.grapple then
		holdOn(f, wish)
		return
	end
	local cmd = closeCombat.stepTackle(f, wish, STEP, m)
	if f.grapple then return end -- just caught someone
	fighter.stepFighter(f, cmd, STEP, m.fighters, m.emit)
	if f.rising > 0 then return end
	closeCombat.stepFists(f, cmd, STEP, m)
	closeCombat.stepReach(f, cmd, STEP, m)
	if f.grapple then return end
	weapon.stepWeapon(f, cmd, STEP, m)
end

local function flat(a, b): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

-- Practice: get up where you fell, or at your spawn when that is far away.
local function getUp(m, f)
	if not f.down or f.grapple or f.downTime < Config.bot.respawnDelay then return end
	local place = if flat(f.pos, f.spawn) < STAYS_WITHIN then table.clone(f.pos) else f.spawn
	for _, o in m.fighters do
		if o ~= f and flat(o.pos, place) <= 1 then return end -- don't stand up inside someone
	end
	damage.revive(f, place)
	m.emit({ type = "respawn", id = f.id })
end

-- One step of 1/120 s. commands: by fighter id, { player = ..., bot = ... }; see fighter.emptyCommand.
function match.step(m, commands)
	m.time += STEP
	local wishes, wait = {}, rounds.waiting(m.rounds)
	local talker = nil -- what the player pressed, for the trash talk
	for _, f in m.fighters do
		local raw = commands[f.id]
		if f == m.player then talker = raw end
		local wish = if wait or not raw then stand(m, f, raw) else table.clone(raw)
		wish.defend = wish.defend or (wish.block and not f.blockHeld) or false -- the moment F goes down counts for more than holding it
		f.blockHeld = wish.block
		wishes[f.id] = wish
		stepOne(m, f, wish)
	end
	closeCombat.stepGrapples(m, STEP)
	hiddenGun.step(m)
	closeCombat.stepItems(m, wishes, STEP)
	projectiles.stepBullets(m, STEP)
	if m.rounds.mode == "match" then
		-- Whoever loses stays down until the next round.
		for _, f in m.fighters do
			if f.down then f.downTime = math.min(f.downTime, Config.bot.respawnDelay - closeCombat.GET_UP_TIME - 0.02) end
		end
		rounds.stepRounds(m, STEP, function() restartRound(m) end, talker or fighter.emptyCommand())
		return
	end
	for _, f in m.fighters do getUp(m, f) end
end

return match
