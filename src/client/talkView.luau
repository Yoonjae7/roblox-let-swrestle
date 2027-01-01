-- The talk before a street or elevator fight, on screen: a speech bubble over whoever is talking,
-- and your three lines to pick from. Keys 1, 2, 3 (input.luau sends those), or a click on a line.
-- Only reads m.talk; the rules are in shared/sim/talk.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local T = require(Shared.talkLines).talk
local letters = require(script.Parent.hudParts.letters)
local paper = require(script.Parent.hudParts.paper)
local picture = require(script.Parent.hudParts.picture)

local HEAD = 2.02 -- metres: the top of a head
local EDGE = 14 -- pixels kept free at the side of the screen
local LONG = 27 -- letters in one row of a bubble
local LINGER = 0.22 -- seconds the line you picked stays lit
local u, show, place, size = paper.u, paper.show, paper.place, paper.size

local talkView = {}

local screen: any = nil
local ui: any = {}
local dark, linger, taken = 0, 0, 0
local clicked, skipped = -1, false
local lastTalk: any = nil -- what is built now
local shake, width = 0, 0

-- A long line in two rows of about the same length, so no word stands alone.
function talkView.twoRows(text: string): { string }
	if #text <= LONG then return { text } end
	local best, least = nil, math.huge
	for i = 2, #text - 1 do
		if string.sub(text, i, i) ~= " " then continue end
		local uneven = math.abs(i - 1 - #text / 2) - (if string.find(string.sub(text, i - 1, i - 1), "[.,!?]") then 3 else 0) -- rather after a comma or a full stop
		if uneven < least then best, least = i, uneven end
	end
	if not best then return { text } end
	return { string.sub(text, 1, best - 1), string.sub(text, best + 1) }
end

local function build(root: any)
	table.clear(ui)
	lastTalk = { line = nil, choices = nil }
	ui.dark = paper.box(root, 0, 0, paper.W, paper.H, paper.INK, 1)
	ui.bubble = paper.group(root, 0, 0)
	ui.choose = paper.group(root, 0, 0)
	local px = paper.small()
	local wide = paper.wide("Space  skip", px) + 10 * px
	local high = (letters.ROWS + 9) * px
	ui.skip = paper.button(root, paper.W - u(20) - wide, paper.H - u(18) - high, wide, high, { face = paper.INK, see = 0.35, ink = 0xdcd4c0, hot = paper.LAMP, hotInk = paper.INK }, function() skipped = true end)
	ui.skip.add(paper.word(ui.skip.o, wide // 2, math.floor(4.5 * px), px, 0xdcd4c0, "Space  skip", "c", { bare = true }))
end

-- Paper with an ink edge and cut corners; the colour at its foot says whose it is.
local function buildBubble(line, mine: boolean)
	paper.clear(ui.bubble)
	local px, edge = paper.dots(2), if mine then paper.TEAL else paper.BLOOD
	local gap, row = 4 * px, (letters.ROWS + 3) * px
	local rows = talkView.twoRows(line.text)
	local most = 0
	for _, r in rows do most = math.max(most, paper.wide(r, px)) end
	local w, h = most + 18 * px, 13 * px + #rows * row - 3 * px + 6 * px
	ui.inside = paper.group(ui.bubble, 0, 0)
	paper.box(ui.inside, 2 * px, 0, w - 4 * px, h, paper.INK)
	paper.box(ui.inside, 0, 2 * px, w, h - 4 * px, paper.INK)
	paper.box(ui.inside, 2 * px, 2 * px, w - 4 * px, h - 4 * px, paper.TAPE)
	paper.box(ui.inside, 2 * px, h - 4 * px, w - 4 * px, 2 * px, edge)
	ui.words, ui.seen = {}, 0
	for i, r in rows do
		local x = 9 * px
		for _, part in string.split(r, " ") do
			local one = paper.word(ui.inside, x, 8 * px + (i - 1) * row, px, paper.INK, part, "l", { bare = true })
			if one.image then show(one.image, false) end
			if one.label then show(one.label, false) end
			table.insert(ui.words, one)
			x += one.wide + gap
		end
	end
	ui.tail = paper.painting(ui.bubble, 0, h - 2 * px, px, `tail{edge}`, function() return picture.tail(edge) end)
	ui.w, ui.h, ui.px = w, h, px
end

local function buildChoices(choices)
	paper.clear(ui.choose)
	local px = paper.dots(2)
	local high, gap, key = 23 * px, 3 * px, letters.KEY * px
	local most = math.floor(paper.W * 0.94) - key - 20 * px
	local w = 170 * px
	for _, c in choices do w = math.max(w, math.min(most, paper.wide(c.text, px)) + key + 20 * px) end
	local all = #choices * (high + gap) + 4 * px
	local x, y = (paper.W - w) // 2, paper.H - u(40) - all
	place(ui.choose, x, y)
	ui.rows, ui.top = {}, y
	for i, c in choices do
		local b = paper.button(ui.choose, 0, (i - 1) * (high + gap), w, high, { face = paper.INK, see = 0.1, ink = paper.TAPE, hot = paper.LAMP, hotInk = paper.INK }, function() clicked = i - 1 end)
		paper.key(b.o, 4 * px, 4 * px, px, tostring(i), true)
		b.add(paper.word(b.o, key + 11 * px, 7 * px, px, paper.TAPE, c.text, "l", { bare = true, most = most }))
		ui.rows[i] = b
	end
	ui.timeWide = w
	local back = paper.box(ui.choose, 0, all - 3 * px, w, 3 * px, paper.INK, 0.3)
	ui.time = paper.box(back, 0, 0, w, 3 * px, paper.LAMP)
end

-- The bubble sits over the head, stays on the screen, and its tail points at who is talking.
local function follow(line, mine: boolean, positions)
	local seen = math.ceil(math.min(1, line.t / math.min(line.time * 0.82, #line.text * T.letter)) * #ui.words)
	for i = ui.seen + 1, seen do
		local one = ui.words[i]
		if one.image then show(one.image, true) end
		if one.label then show(one.label, true) end
	end
	ui.seen = math.max(ui.seen, seen)
	local at = positions and positions[line.by]
	if not at then return end
	local cx, cy, far = paper.project(Workspace.CurrentCamera, at + Vector3.new(0, HEAD * STUDS, 0))
	local x, y = (cx * 0.5 + 0.5) * paper.W, (-cy * 0.5 + 0.5) * paper.H
	if far <= 0 then -- behind you
		x = if mine then paper.W * 0.36 elseif cx > 0 then paper.W else 0
		y = paper.H * 0.4
	end
	local low = (if ui.top then ui.top else paper.H - u(240)) - ui.h - 12 * ui.px -- above the lines to pick from
	local left = math.floor(math.clamp(x - ui.w / 2, EDGE, math.max(EDGE, paper.W - ui.w - EDGE)) + 0.5)
	local top = math.floor(math.clamp(y - ui.h - 10 * ui.px, EDGE, math.max(EDGE, low)) + 0.5)
	place(ui.bubble, left, top)
	if ui.tail then place(ui.tail, math.floor(math.clamp(x - left, 11 * ui.px, ui.w - 11 * ui.px)) - 7 * ui.px, ui.h - 2 * ui.px) end
end

-- ---- For main.client.luau
-- Once, with the PlayerGui.
function talkView.start(playerGui: Instance)
	screen = paper.screen(playerGui, "Talk", 12, build)
end

-- One event of the match.
function talkView.handle(e)
	if e.type == "talkStart" then dark = 1.6 end -- fades in from black
	if e.type == "talkCut" then dark = 1.15 end -- a blink, while both jump to their places
	if e.type == "talkPick" then taken, linger = e.pick + 1, LINGER end
end

-- Should bars, bullets and crosshair stay away? Until it gets serious there is nothing but the two of them.
function talkView.quiet(m): boolean
	local t = if m and m.rounds.phase == "talk" then m.talk else nil
	return t ~= nil and not t.handsUp and t.stage ~= "swing"
end

-- Are there lines to click? Then the mouse should be free; the view comes back to the two of them by itself (settle).
function talkView.wantsMouse(m): boolean
	return m ~= nil and m.rounds.phase == "talk" and m.talk ~= nil and m.talk.choices ~= nil
end

-- Every frame. positions[id]: a fighter's feet, in studs.
function talkView.update(dt: number, m, _me: string, positions: { [string]: Vector3 })
	local t = if m and m.rounds.phase == "talk" then m.talk else nil
	dark = math.max(0, dark - dt * 2.6)
	linger = math.max(0, linger - dt)
	screen.open(t ~= nil or dark > 0)
	if not screen.shown then
		clicked, skipped = -1, false
		return
	end
	paper.put(ui.dark, "BackgroundTransparency", 1 - math.ceil(math.min(1, dark) * 5) / 5)
	show(ui.skip.o, t ~= nil and t.stage ~= "swing")
	local line, choices = t and t.line, t and t.choices
	show(ui.bubble, line ~= nil)
	show(ui.choose, choices ~= nil or (t ~= nil and linger > 0 and ui.rows ~= nil))
	if line then
		local mine = line.by == "player" -- the one who picks the lines
		if lastTalk.line ~= line.id then
			lastTalk.line = line.id
			buildBubble(line, mine)
			shake = if string.find(line.text, "!") or t.temper >= 4 then 0.48 else 0
		end
		follow(line, mine, positions)
		shake = math.max(0, shake - dt) -- loud: it rattles
		local off = if shake > 0 and math.floor(shake / 0.08) % 2 == 1 then ui.px else 0
		place(ui.inside, off, -off)
	else
		lastTalk.line = nil
	end
	if choices then
		local id = `{choices[1].id}|{choices[2].id}|{choices[3].id}`
		if lastTalk.choices ~= id then
			lastTalk.choices, taken, linger, clicked = id, 0, 0, -1
			buildChoices(choices)
		end
		width = math.ceil(math.clamp(t.left / T.choose, 0, 1) * ui.timeWide)
		place(ui.time, (ui.timeWide - width) // 2, 0)
		size(ui.time, width, 3 * paper.dots(2))
	elseif linger > 0 and ui.rows and ui.rows[taken] then
		ui.rows[taken].pick(true)
	end
end

-- The line clicked since last asked: 0, 1 or 2 like command.pick, or -1.
function talkView.picked(): number
	local was = clicked
	clicked = -1
	return was
end

-- Was "Space skip" clicked since last asked? Then the next command should have jump = true.
function talkView.skipped(): boolean
	local was = skipped
	skipped = false
	return was
end

-- You can glance around, but the view comes back to the two of you. Gives the new yaw and pitch.
-- Only for the one who picks the lines (m.player).
function talkView.settle(dt: number, m, yaw: number, pitch: number): (number, number)
	local t = if m and m.rounds.phase == "talk" then m.talk else nil
	if not t or t.stage == "swing" then return yaw, pitch end
	local k = 1 - math.exp(-3.5 * dt)
	pitch -= pitch * k
	if t.look then return yaw, pitch end -- turning to them already
	local p, b, to = m.player.pos, m.bot.pos, nil
	if t.stage == "arrive" then to = t.spot and t.spot.yaw
	elseif t.faced and not t.stopping then to = math.atan2(p.x - b.x, p.z - b.z) end
	if to then yaw += math.atan2(math.sin(to - yaw), math.cos(to - yaw)) * k end
	return yaw, pitch
end

-- For tools/fake/screens.luau: a point on one of the lines to pick from.
function talkView.row_(i: number): (number, number)
	local at = ui.rows[i].o.AbsolutePosition
	return at.X + 20, at.Y + 10
end

return talkView
