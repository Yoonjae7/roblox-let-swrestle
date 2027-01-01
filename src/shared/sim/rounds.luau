-- Best of five: countdown, fight, who won it, and a clean start for the next one.
-- Everything lives on match.rounds. In practice it only says so and does nothing.
--   phase: "talk" (scenes with trash talk, once, before round 1: ./talk), "intro" (nobody can move), "fight", "over" (it's decided, bodies still fall), "done"
local Config = require("../Config")
local maps = require("./world/maps")
local talk = require("./talk")

local HITS = { shieldHit = true, shieldBreak = true, healthHit = true }

local rounds = {}

local function count()
	return { hits = 0, takedowns = 0, finishes = 0, damage = 0 }
end

-- options: { mode, scene, level = "easy", "normal" or "hard", talk = false for no trash talk (two real players) }.
-- Not there until they are known: winner, how, why, champion, down, point.
function rounds.createRounds(options)
	local M, mode = Config.match, options and options.mode or "match"
	local scene = options and options.scene or "yard"
	local talks = (M.scenes :: any)[scene].talk and not (options and options.talk == false)
	return {
		mode = mode, scene = scene, level = options and options.level, best = M.best, wins = { player = 0, bot = 0 },
		phase = if mode ~= "match" then "fight" elseif talks then "talk" else "intro", t = 0,
		round = 1, left = M.roundTime, -- seconds left on the clock
		winner = nil, how = nil, why = nil, -- of the round just finished: "player", "bot" or "draw"; "down", "time", "both"; and what did it
		history = {}, -- every finished round: { winner, how, why, time }
		champion = nil, time = 0, -- set at the end; seconds fought in all rounds
		stats = { player = count(), bot = count() },
	} :: any
end

function rounds.needed(r): number
	return math.floor(r.best / 2) + 1
end

function rounds.introTime(r): number
	return if r.round == 1 then Config.match.introFirst else Config.match.intro
end

function rounds.overTime(r): number
	return if r.champion then Config.match.overLast else Config.match.over
end

-- Nobody can act: before the bell, and once it's decided.
function rounds.waiting(r): boolean
	return r.mode == "match" and r.phase ~= "fight"
end

-- Which map a mode is played on.
function rounds.mapFor(mode: string, asked: string?, scene: string?): string
	local M = Config.match :: any
	local place = if mode == "match" and scene then M.scenes[scene] else nil
	for _, name in { asked or "", place and place.map or "", M.maps[mode] or "", M.maps.fallback } do
		if (maps :: any)[name] then return name end
	end
	return "empty"
end

local function go(r, phase: string)
	r.phase, r.t = phase, 0
end

-- JavaScript's Math.round.
local function round(x: number): number
	return math.floor(x + 0.5)
end

-- Time's up: more health wins, then more shield.
local function ahead(a, b): string
	local by = round(a.health - b.health)
	if by == 0 then by = round(a.shield - b.shield) end
	return if by > 0 then a.id elseif by < 0 then b.id else "draw"
end

-- A draw counts for nobody; the round is fought again.
local function finish(match, winner: string, how: string)
	local r = match.rounds
	r.winner, r.how = winner, how
	if how ~= "down" then r.why = nil end
	table.insert(r.history, { winner = winner, how = how, why = r.why, time = Config.match.roundTime - r.left })
	if winner ~= "draw" then
		r.wins[winner] += 1
		if r.wins[winner] >= rounds.needed(r) then r.champion = winner end
	end
	go(r, "over")
	for _, f in match.fighters do f.safe = true end -- whatever is still in the air no longer counts
	match.emit({ type = "roundOver", winner = winner, how = how, why = r.why })
	if r.champion then match.emit({ type = "matchOver", winner = winner }) end
end

-- Moves the round along. restart: puts both back at the start, fresh. command: the one of the fighter called "player".
function rounds.stepRounds(match, dt: number, restart: () -> (), command: any)
	local r = match.rounds
	if r.mode ~= "match" then return end
	r.t += dt
	if r.phase == "talk" then
		if not match.talk then talk.start(match) end
		if talk.step(match, command, dt) then
			local swung = match.talk.swing ~= nil -- no count then
			go(r, if swung then "fight" else "intro")
			match.emit({ type = "talkOver" })
			if swung then match.emit({ type = "roundFight", round = 1 }) end
		end
	elseif r.phase == "intro" then
		if r.t >= rounds.introTime(r) then
			go(r, "fight")
			match.emit({ type = "roundFight", round = r.round })
		end
	elseif r.phase == "fight" then
		r.left = math.max(0, r.left - dt)
		r.time += dt
		local player, bot = match.player, match.bot
		if player.down or bot.down then
			r.down = r.down or r.t
			if player.down and bot.down then
				finish(match, "draw", "both")
			elseif r.t - r.down >= Config.match.doubleKnockout then
				finish(match, if player.down then "bot" else "player", "down")
			end
		elseif r.left == 0 then
			finish(match, ahead(player, bot), "time")
		end
	elseif r.phase == "over" and r.t >= rounds.overTime(r) then
		if r.champion then
			go(r, "done")
			return
		end
		r.round += 1
		r.left = Config.match.roundTime
		r.winner, r.how, r.why, r.down = nil, nil, nil, nil
		go(r, "intro")
		restart()
		match.emit({ type = "roundStart", round = r.round })
	end
end

local function causeOf(e): string
	if e.hold then return "hold" end
	if e.punch or e.kick then return "strike" end
	if e.slam then return "slam" end
	return if e.headshot then "headshot" else "shot"
end

-- Listens to the fight for the winner screen. One blow that goes through the
-- shield gives two events with the same `point`, and counts once.
function rounds.keepScore(match, e)
	local r = match.rounds
	if not r or r.mode ~= "match" or r.phase ~= "fight" then return end
	local mine = if e.by then r.stats[e.by] else nil
	if e.type == "down" then
		r.why = causeOf(e)
		if mine and e.by ~= e.id then mine.finishes += 1 end
		return
	end
	if not mine or e.by == e.id then return end
	if e.type == "slam" then
		mine.takedowns += 1
	elseif HITS[e.type] and not e.hold and not e.blocked and r.point ~= e.point then
		r.point = e.point
		if not e.slam or e.punch then mine.hits += 1 end
	end
end

return rounds
