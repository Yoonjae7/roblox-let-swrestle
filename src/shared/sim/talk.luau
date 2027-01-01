-- Before a street or elevator fight: the two get in each other's face.
-- Runs in the "talk" phase, before round 1 only. Rules only: lines, choices, tempers. No sound or graphics.
-- The one who picks lines is always m.player, the computer is m.bot.
--
-- How it goes: they walk past each other (or stand side by side), something small starts it, you
-- answer 3 or 4 times, it gets closer and louder, and someone swings. Wind them up and they swing
-- first. Stay calm and they let it go, and then it's you: the thing you'd never really do.
-- All words and numbers: ../talkLines.luau.
--
-- On m.talk, for the screen to read (plain data only, it is sent to the players):
--   what      what started it: "look", "bump", "close"...
--   stage     "arrive" | "say" | "gap" | "choose" | "part" | "swing"
--   line      { id, by, text, t, time } while someone talks, else nil
--   choices   three { id, text, kind }, or nil     left  seconds to pick
--   temper    how angry they are     swing   who swings: nil, "player" or "bot"
-- On m.talked: how often each line was used, so a second match says other things.
local Config = require("../Config")
local talkLines = require("../talkLines")
local arena = require("./world/arena")
local collision = require("./world/collision")
local measure = require("./fighter/measure")

local T = talkLines.talk
local KINDS = { "hot", "dry", "calm" }
local EARLY = 0.3 -- Space right at the start is still the click on the menu

local talk = {}

local function wrap(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

local function smooth(k: number): number
	return k * k * (3 - 2 * k)
end

local function facing(from, to): number
	return math.atan2(-(to.x - from.x), -(to.z - from.z))
end

-- Seconds a line stays up: time to read it.
function talk.lineTime(id: string): number
	local mine = string.sub(id, 1, 4) == "you."
	return math.max(T.read.least, (if mine then T.read.mine else T.read.theirs) + #talkLines.lines[id] * T.read.letter)
end

-- One of the names, but not one that was used more than the others. Remembered from match to match.
local function fresh(m, names: { any }, prefix: string): any
	m.talked = m.talked or {}
	local used, least, left = m.talked, math.huge, {}
	for _, n in names do least = math.min(least, used[prefix .. n] or 0) end
	for _, n in names do
		if (used[prefix .. n] or 0) == least then table.insert(left, n) end
	end
	local name = left[math.floor(m.rng() * #left) + 1]
	used[prefix .. name] = least + 1
	return name
end

-- The numbers at the end of the ids of a list of lines: they count from 0.
local function numbers(list: { string }): { number }
	local all = {}
	for i = 1, #list do all[i] = i - 1 end
	return all
end

local function stay()
	return { goal = nil, speed = 1.4, yaw = 0 }
end

-- Sets m.talk.
function talk.start(m)
	local scene, level = m.rounds.scene, m.rounds.level
	local who = if level and talkLines.answers[level] then level else "normal"
	local place = if scene == "elevator" then "elevator" else "street"
	local what = fresh(m, (talkLines.order :: any)[place], `{who}.start.`)
	-- Not there until they are needed: line, choices, swing, next, look, spot, reply, stopping, bumped, faced, handsUp.
	m.talk = {
		t = 0, clock = 0, stage = "arrive", place = place, who = who, what = what, turn = 1, temper = 0, left = 0, final = false,
		body = { player = stay(), bot = stay() },
	}
	m.emit({ type = "talkStart", place = place, level = who, what = what })
end

local function go(t, stage: string)
	t.stage, t.clock = stage, 0
end

-- ---- Where they stand
local function put(f, x: number, z: number, yaw: number)
	local y = collision.findGround({ x = x, y = 1.2, z = z }, 0.28, arena.current.boxes, Config.movement.stepHeight).height
	f.pos.x, f.pos.y, f.pos.z = x, y, z
	f.prevPos.x, f.prevPos.y, f.prevPos.z = x, y, z
	f.vel.x, f.vel.y, f.vel.z = 0, 0, 0
	f.yaw, f.bodyYaw, f.grounded = yaw, yaw, true
end

-- The map says where (talk = { x, z, yaw }), or it's halfway between the two corners.
local function setScene(m, command)
	local t, player, bot, W = m.talk, m.player, m.bot, T.walk
	local map = arena.current :: any
	local a, b = map.spawns.player, map.spawns.bot
	local at = table.clone(map.talk or { x = (a.x + b.x) / 2, z = (a.z + b.z) / 2, yaw = facing(a, b) })
	t.spot = at
	at.dx, at.dz = -math.sin(at.yaw), -math.cos(at.yaw)
	local rx, rz = -at.dz, at.dx -- to the player's right
	if t.place == "elevator" then -- side by side, looking at the door
		put(player, at.x - rx * T.beside, at.z - rz * T.beside, at.yaw)
		put(bot, at.x + rx * T.beside, at.z + rz * T.beside, at.yaw)
		t.body.bot.yaw = at.yaw
	else -- walking towards each other, everyone keeps right; with a bump they don't
		local half, side = W.from / 2, if t.what == "bump" then W.bump else W.side
		local far = half + W.past + 6
		put(player, at.x - at.dx * half + rx * side, at.z - at.dz * half + rz * side, at.yaw)
		put(bot, at.x + at.dx * half - rx * side, at.z + at.dz * half - rz * side, at.yaw + math.pi)
		local mine, theirs = t.body.player, t.body.bot
		mine.goal, mine.speed = { x = at.x + at.dx * far + rx * side, z = at.z + at.dz * far + rz * side }, W.speed
		theirs.goal, theirs.speed = { x = at.x - at.dx * far - rx * side, z = at.z - at.dz * far - rz * side }, W.speed * 1.04
		theirs.yaw = at.yaw + math.pi
	end
	m.emit({ type = "turned", id = "player", by = wrap(at.yaw - command.yaw) })
end

-- Face to face, as far apart as this turn asks, around the middle of the two.
local function closeIn(m)
	local p, b, t = m.player.pos, m.bot.pos, m.talk
	local list = (T.apart :: any)[t.place]
	local far = list[math.min(#list, t.turn)]
	local x, z, dx, dz = (p.x + b.x) / 2, (p.z + b.z) / 2, b.x - p.x, b.z - p.z
	local d = math.sqrt(dx * dx + dz * dz)
	if d == 0 then d = 1 end
	local ux, uz = dx / d * far / 2, dz / d * far / 2
	t.body.player.goal, t.body.player.speed = { x = x - ux, z = z - uz }, 1.3
	t.body.bot.goal, t.body.bot.speed = { x = x + ux, z = z + uz }, 1.5
end

-- The player's view turns by itself to whoever is talking; the mouse still works on top.
local function lookAtThem(m, yaw: number)
	m.talk.look = { by = wrap(facing(m.player.pos, m.bot.pos) - yaw), done = 0, t = 0 }
end

local function turnView(m, dt: number)
	local l = m.talk.look
	if not l then return end
	l.t += dt
	local k = smooth(math.min(1, l.t / T.turn))
	local by = l.by * k - l.done
	l.done += by
	if by ~= 0 then m.emit({ type = "turned", id = "player", by = by }) end
	if k == 1 then m.talk.look = nil end
end

-- ---- Talking
local function say(m, by: string, id: string, next: string)
	local t = m.talk
	local text, time = talkLines.lines[id], talk.lineTime(id)
	t.line = { id = id, by = by, text = text, t = 0, time = time }
	t.next = next
	go(t, "say")
	m.emit({ type = "talkLine", by = by, line = id, text = text, time = time, temper = t.temper })
end

-- One of their lines of this kind.
local function theirs(m, name: string): string
	local who = m.talk.who
	return `{who}.{name}.{fresh(m, numbers(talkLines.answers[who][name]), `{who}.{name}.`)}`
end

-- Three lines to pick from, one of each kind, in any order.
local function offer(m)
	local t, limit = m.talk, (T.limit :: any)[m.talk.who]
	t.final = t.turn >= 4 or (t.turn == 3 and t.temper + T.heat.hot >= limit)
	local choices = {}
	for i, kind in KINDS do
		local c: any
		if t.turn == 1 then
			c = { kind = kind, id = `you.{t.what}.{i - 1}`, reply = `{t.who}.{t.what}.{i - 1}` }
		else
			local pool, name = (if t.final then talkLines.last else talkLines.middle) :: any, if t.final then "last" else "mid"
			local n = fresh(m, numbers(pool[kind]), `you.{name}.{kind}.`)
			c = { kind = kind, id = `you.{name}.{kind}.{n}`, reply = if t.final then nil else `{t.who}.{kind}.{n}` }
		end
		c.text = talkLines.lines[c.id]
		choices[i] = c
	end
	for i = 3, 2, -1 do
		local j = math.floor(m.rng() * i) + 1
		choices[i], choices[j] = choices[j], choices[i]
	end
	t.choices, t.left = choices, T.choose
	m.emit({ type = "talkChoices" })
end

local function wind(t, kind: string)
	t.temper = math.max(0, t.temper + (T.heat :: any)[kind])
end

-- What comes after a line and the breath behind it.
local AFTER = {}

function AFTER.choose(m)
	go(m.talk, "choose")
end

function AFTER.answer(m)
	say(m, "bot", m.talk.reply, "closer")
end

function AFTER.closer(m)
	m.talk.turn += 1
	closeIn(m)
	go(m.talk, "choose")
end

-- You've said your last line.
function AFTER.decide(m)
	local t = m.talk
	if t.temper <= T.cool then
		say(m, "bot", theirs(m, "peace"), "part")
	else
		t.handsUp = true
		closeIn(m)
		say(m, "bot", theirs(m, "swing"), "theySwing")
	end
end

function AFTER.part(m)
	go(m.talk, "part")
end

function AFTER.theySwing(m)
	m.talk.swing = "bot"
	go(m.talk, "swing")
end

-- Each stage says true when the whole talk is over.
local STAGES = {}

function STAGES.arrive(m, t, command, _dt: number): boolean?
	local p, b, at = m.player, m.bot, t.spot
	if t.place == "elevator" then
		-- Nobody says a word. They look over, look away, look over again.
		local c = t.clock / T.silence
		local look = (c > 0.3 and c < 0.5) or c > 0.8
		t.body.bot.yaw = at.yaw + (if look then 0.75 else 0) -- to the left, where you are
		if t.clock < T.silence then return end
		closeIn(m)
		lookAtThem(m, command.yaw)
	else
		local gap = (b.pos.x - p.pos.x) * at.dx + (b.pos.z - p.pos.z) * at.dz -- under 0: past each other
		if gap < 2.6 and t.what ~= "bump" then -- eyes on you as you pass
			t.body.bot.yaw = at.yaw + math.pi + 0.7 * math.clamp((2.6 - gap) / 1.4, 0, 1) * (if gap > -0.6 then 1 else 0)
		end
		if gap < 0.45 and t.what == "bump" and not t.bumped then
			t.bumped = true
			m.emit({ type = "talkBump" })
		end
		if gap > -T.walk.past and t.clock < 9 then return end
		t.body.bot.goal, t.stopping = nil, 0
	end
	t.faced = true
	say(m, "bot", `{t.who}.start.{t.what}`, "choose")
	return
end

function STAGES.say(m, t, command, dt: number): boolean?
	if t.stopping then
		t.stopping += dt
		if t.stopping > 0.4 then -- "who, me?"
			t.stopping = nil
			closeIn(m)
			lookAtThem(m, command.yaw)
		end
	end
	t.line.t += dt
	if t.line.t < t.line.time then return end
	t.line = nil
	go(t, "gap")
	return
end

function STAGES.gap(m, t): boolean?
	if t.clock >= T.gap * (1 - 0.12 * math.min(6, t.temper)) then (AFTER :: any)[t.next](m) end -- angry people don't wait
	return
end

function STAGES.choose(m, t, command, dt: number): boolean?
	if not t.choices then
		if t.clock >= T.think and not t.stopping then offer(m) end
		return
	end
	local c = t.choices[(command.pick or -1) + 1]
	if c then
		t.choices, t.reply = nil, c.reply
		wind(t, c.kind)
		m.emit({ type = "talkPick", pick = command.pick, kind = c.kind })
		say(m, "player", c.id, if t.final then "decide" else "answer")
		return
	end
	t.left -= dt
	if t.left > 0 then return end
	t.choices = nil -- lost for words
	wind(t, "silent")
	if t.final then
		t.temper = math.max(t.temper, T.cool + 1)
		AFTER.decide(m)
	else
		say(m, "bot", theirs(m, "silent"), "closer")
	end
	return
end

-- They've let it go and turn away.
function STAGES.part(m, t, command, _dt: number): boolean?
	if not t.faced then
		if t.clock >= 0.75 then
			t.swing = "player"
			go(t, "swing")
		end
		return
	end
	t.faced = false
	t.body.bot.yaw = facing(m.bot.pos, m.player.pos) + 1.5
	lookAtThem(m, command.yaw)
	return
end

-- The first punch. The fight is on once it is on its way.
function STAGES.swing(m, t): boolean?
	local s = m[t.swing].fists
	if t.swing == "player" then return s.stage == "drive" and s.punch >= 0 or t.clock > 0.6 end
	return t.clock >= (T.windUp :: any)[t.who]
end

-- Enough: both face to face and ready for the count.
local function skip(m, command)
	local t, player, bot = m.talk, m.player, m.bot
	local at = table.clone(t.spot)
	if t.place ~= "elevator" and t.stage ~= "arrive" then
		at.x, at.z = (player.pos.x + bot.pos.x) / 2, (player.pos.z + bot.pos.z) / 2
	end
	local half = (T.apart :: any)[t.place][1] / 2
	put(player, at.x - at.dx * half, at.z - at.dz * half, at.yaw)
	put(bot, at.x + at.dx * half, at.z + at.dz * half, at.yaw + math.pi)
	t.line, t.choices, t.look, t.swing = nil, nil, nil, nil
	m.emit({ type = "turned", id = "player", by = wrap(at.yaw - command.yaw) })
	m.emit({ type = "talkCut" })
end

-- One step. True when it's over and the bell should ring.
-- command: the player's (command.pick: 0, 1 or 2 for a line, -1 for none; jump skips).
function talk.step(m, command, dt: number): boolean
	if not m.talk then talk.start(m) end
	local t = m.talk
	t.t += dt
	t.clock += dt
	if not t.spot then setScene(m, command) end
	if command.jump and t.t > EARLY and t.stage ~= "swing" then
		skip(m, command)
	else
		turnView(m, dt)
		if not (STAGES :: any)[t.stage](m, t, command, dt) then return false end
	end
	for _, id in { "player", "bot" } do -- the opponent starts out knowing where you are
		local f = m[id]
		f.spawn = table.clone(f.spawn) -- the map's own stays as it is
		f.spawn.x, f.spawn.z = f.pos.x, f.pos.z
	end
	return true
end

-- Turning like a person: quickly, but not at once.
local function turned(f, to: number): number
	local most = 7 / 120
	return f.yaw + math.clamp(wrap(to - f.yaw) * 0.09, -most, most)
end

-- What a fighter's body does meanwhile (walking past, stopping, turning round), or nil to stand still.
function talk.command(f, m, command): any
	local t = m.talk
	if not t or not t.spot then return nil end
	local mine = f == m.player
	local other = if mine then m.bot else m.player
	local me, cmd = t.body[f.id], measure.emptyCommand() :: any
	-- Its own head gets going before the fight does, or it would stand there for its first blink and
	-- look the wrong way. Only the server knows that head.
	if m.wake and (t.handsUp or t.stage == "part" or t.stage == "swing") then m.wake(f) end
	if t.stage == "swing" then
		if t.swing == f.id then
			local to = facing(f.pos, other.pos)
			cmd.yaw = if mine then to else turned(f, to)
			cmd.fire = not mine or t.clock < 0.02
			return cmd
		end
		if mine then -- you see it coming: guard, step back, slip
			cmd = table.clone(command)
			cmd.pick = -1
		else
			cmd.yaw = f.yaw
		end
		return cmd
	end
	if t.handsUp then f.fists.up = math.max(f.fists.up, 0.3) end
	cmd.yaw = if mine then command.yaw else turned(f, if t.faced then facing(f.pos, other.pos) else me.yaw)
	-- Talking with the head: small nods on the beat of the words.
	local l, nod = t.line, 0
	local talking = l ~= nil and l.by == f.id
	if talking then nod = 0.07 * math.sin(l.t * 11) * math.min(1, (l.time - l.t) * 5, l.t * 8) end
	cmd.pitch = (if mine then command.pitch else f.pitch * 0.9) + nod * (if mine then 1 else 0.3) - (if talking and not mine then 0.004 * t.temper else 0)
	if me.goal then
		local dx, dz = me.goal.x - f.pos.x, me.goal.z - f.pos.z
		local far = math.sqrt(dx * dx + dz * dz)
		if far > 0.05 then
			local M = Config.movement
			local v = math.min(me.speed, far * 4) / (M.runSpeed * M.emptyHandedBonus) / far
			local sin, cos = math.sin(cmd.yaw), math.cos(cmd.yaw)
			cmd.forward, cmd.right = (-sin * dx - cos * dz) * v, (cos * dx - sin * dz) * v
		elseif t.stage ~= "arrive" then
			me.goal = nil
		end
	end
	return cmd
end

return talk
