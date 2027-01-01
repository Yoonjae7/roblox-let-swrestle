-- The winner screen: who won, how each round ended, a few numbers, and what next.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)
local letters = require(script.Parent.hudParts.letters)
local paper = require(script.Parent.hudParts.paper)

-- What the screen calls each way a round can end.
local HOW = {
	shot = "Shot", headshot = "Headshot", strike = "Knockout", slam = "Slam", hold = "Submission",
	down = "Down", time = "Time", both = "Double knockout",
}
local SHORTER = { Submission = "Tap out", ["Double knockout"] = "Both" } -- when there were many rounds
local FACES = { easy = "reed", normal = "flint", hard = "slab" }
local K = Enum.KeyCode
local u = paper.u

local result = {}
local does: any = {}
local screen: any = nil
local shown: any = nil -- what the screen says, or nil while it is hidden
local ui: any = {}
local said = ""
local since = 0 -- when it came up

local function clock(s: number): string
	return string.format("%d:%02d", s // 60, math.floor(s % 60))
end

-- Everything on the screen, as plain words and numbers. No Roblox in here.
-- m: the match. me: "player" or "bot", whoever sits at this screen. names: { player = , bot = }.
function result.read(m, me: string, names: any): any
	local r = m.rounds
	local other = if me == "player" then "bot" else "player"
	local level = r.level
	local foe = if level and (Config.opponents :: any)[level] then (Config.opponents :: any)[level].name else nil
	local name = foe or (names and names[other] ~= "" and names[other]) or "They"
	local won = r.champion == me
	local rounds = {}
	for i, h in r.history do
		rounds[i] = {
			whose = if h.winner == me then "mine" elseif h.winner == other then "theirs" else "nobody",
			how = if h.winner == "draw" then "Draw" else (HOW :: any)[h.why or h.how] or "Down",
		}
	end
	local a, b = r.stats[me], r.stats[other]
	return {
		won = won, title = if won then "You win" elseif r.champion == nil then "Draw" else `{name} wins`, foe = name,
		face = if won then "player" else (FACES :: any)[level or ""] or "player",
		mine = r.wins[me], theirs = r.wins[other], place = (Config.match.scenes :: any)[r.scene].name, rounds = rounds,
		rows = { { "Hits", a.hits, b.hits }, { "Takedowns", a.takedowns, b.takedowns }, { "Finishes", a.finishes, b.finishes } },
		time = clock(r.time),
	}
end

local function press(name: string)
	if does.click then does.click(if name == "rematch" then "start" else "back") end
	if does[name] then does[name]() end
end

local function build(root: any)
	table.clear(ui)
	local s = shown
	if not s then return end
	local edge = if s.won then paper.LAMP else paper.RED
	local shade = paper.make("TextButton", root) -- clicks don't go through to the game
	shade.Text, shade.AutoButtonColor, shade.Selectable = "", false, false
	shade.BackgroundColor3, shade.BackgroundTransparency = paper.colour(paper.INK), 0.4
	paper.size(shade, paper.W, paper.H)
	local px, big, huge = paper.dots(2), paper.dots(3), paper.dots(6)
	local w = math.min(u(810), paper.W - u(24))
	local pad = u(44)
	local inside = w - pad * 2
	local k = math.max(1, math.floor(u(150) / 72 + 0.5))
	local face = 72 * k
	huge = math.clamp((face - u(16) - letters.ROWS * px - 4) // (2 * letters.ROWS), 2, huge) -- title, score and place beside the face
	local button = (letters.ROWS + 10) * big
	local row = letters.ROWS * big + u(22)
	local h = u(34) + face + u(26) + u(66) + u(26) + letters.ROWS * big + u(12) + row * #s.rows + u(14) + letters.ROWS * px + u(24) + button + u(10) + letters.ROWS * px + u(28)
	-- On a low window the parts move closer.
	local air = math.min(1, (paper.H - u(12)) / h)
	h = math.min(h, paper.H - u(12))
	local function gap(n: number): number return math.floor(u(n) * air) end
	local x, y = (paper.W - w) // 2, (paper.H - h) // 2
	local p = paper.box(shade, x, y, w, h, edge)
	p = paper.box(p, u(4), u(4), w - u(8), h - u(8), paper.INK)
	p = paper.box(p, u(4), u(4), w - u(16), h - u(16), paper.PANEL)
	pad -= u(8)
	local at = gap(28)
	paper.box(p, pad - u(4), at - u(4), face + u(8), face + u(8), paper.INK)
	paper.picture(p, pad, at, k, s.face)
	local tx = pad + face + u(24)
	local title = paper.word(p, tx, at, huge, edge, s.title, "l", { big = true, most = pad + inside - tx })
	local ty = at + letters.ROWS * title.px + u(16)
	paper.word(p, tx, ty, huge, paper.TAPE, `{s.mine} - {s.theirs}`, "l", { big = true })
	paper.word(p, tx, at + face - letters.ROWS * px, px, paper.DIM, s.place, "l", { bare = true })
	at += face + gap(26)
	-- One box a round; at most nine are ever fought.
	local n = math.max(1, #s.rounds)
	local space = u(6)
	local each = math.min((inside - space * (n - 1)) // n, inside // 4)
	local names = {}
	for i, r in s.rounds do names[i] = if n > 4 then (SHORTER :: any)[r.how] or r.how else r.how end
	local small = paper.fit(names, px, each - u(14))
	for i, r in s.rounds do
		local b = paper.box(p, pad + (i - 1) * (each + space), at, each, u(66), paper.INK)
		paper.box(b, 0, 0, each, u(4), if r.whose == "mine" then paper.TEAL elseif r.whose == "theirs" then paper.RED else 0x63615f)
		paper.word(b, u(10), u(12), paper.dots(2), paper.TAPE, tostring(i), "l", { bare = true })
		paper.word(b, u(10), u(40), small, paper.DIM, names[i], "l", { bare = true, most = each - u(14) })
	end
	at += u(66) + gap(26)
	-- Yours on the left, theirs on the right, what it is between them.
	local left, right, middle = pad + inside // 6, pad + inside - inside // 6, pad + inside // 2
	paper.word(p, left, at, big, paper.TEAL, "You", "c", { bare = true, most = inside // 3 })
	local them = if paper.wide(s.foe, math.min(2, big)) > inside // 3 then "They" else s.foe -- Roblox names can be long
	paper.word(p, right, at, big, paper.RED, them, "c", { bare = true, most = inside // 3 })
	at += letters.ROWS * big + gap(12)
	row = letters.ROWS * big + gap(22)
	for _, r in s.rows do
		paper.box(p, pad, at, inside, math.max(1, u(2)), 0x2f2b3d)
		local ry = at + (row - letters.ROWS * big) // 2
		paper.word(p, left, ry, big, if r[2] > r[3] then paper.TAPE else paper.GREY, tostring(r[2]), "c", { bare = true })
		paper.word(p, middle, at + (row - letters.ROWS * px) // 2, px, paper.DIM, r[1], "c", { bare = true })
		paper.word(p, right, ry, big, if r[3] > r[2] then paper.TAPE else paper.GREY, tostring(r[3]), "c", { bare = true })
		at += row
	end
	paper.box(p, pad, at, inside, math.max(1, u(2)), 0x2f2b3d)
	at += gap(14)
	paper.word(p, middle, at, px, paper.DIM, `Time fought  {s.time}`, "c", { bare = true })
	at += letters.ROWS * px + gap(24)
	local second = { face = paper.PLUM, ink = paper.TAPE, hot = paper.TAPE, hotInk = paper.INK, px = big }
	local wide = paper.buttonSize("Menu", "M", big)
	paper.wordButton(p, pad, at, "Rematch", "Enter", { face = paper.LAMP, ink = paper.INK, hot = paper.GOLD, hotInk = paper.INK, px = big }, function() press("rematch") end, inside - wide - u(10))
	paper.wordButton(p, pad + inside - wide, at, "Menu", "M", second, function() press("menu") end)
	ui.said = paper.word(p, middle, at + button + gap(10), px, paper.LAMP, said, "c", { bare = true, most = inside })
	paper.land(shade, 0, 0)
end

-- ---- For main.client.luau
-- Once, with the PlayerGui. callbacks: rematch(), menu(), and if wanted click(name) for the sound of a button.
function result.start(playerGui: Instance, callbacks: any)
	does = callbacks
	screen = paper.screen(playerGui, "Result", 25, build)
	UserInputService.InputBegan:Connect(function(i, taken)
		if taken or not shown or os.clock() - since < 0.6 then return end -- not with the last punch
		if i.KeyCode == K.Return or i.KeyCode == K.KeypadEnter then press("rematch") end
		if i.KeyCode == K.M then press("menu") end
	end)
end

-- When the match is over (m.rounds.phase is "done").
function result.show(m, me: string, names: any)
	shown, said, since = result.read(m, me, names), "", os.clock()
	if screen.shown then screen.again() else screen.open(true) end
end

-- One line under the buttons, for example while the other one still has to say yes.
function result.say(text: string)
	said = text
	if ui.said and screen.shown then paper.write(ui.said, text) end
end

function result.hide()
	shown = nil
	screen.open(false)
end

function result.isOpen(): boolean
	return shown ~= nil
end

return result
