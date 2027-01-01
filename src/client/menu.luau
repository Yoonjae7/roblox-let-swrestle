-- The start page over a running fight, and the same as a pause screen. The left side holds everything,
-- the right side stays open to see the fight, until someone opens the settings.
-- Keys: 1 to 4 pick who to fight, A and D (or the arrows) the place, Enter the main button, O the settings.
-- M opens and closes the pause screen: main.client.luau listens for that key.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)
local controls = require(script.Parent.hudParts.controls)
local letters = require(script.Parent.hudParts.letters)
local paper = require(script.Parent.hudParts.paper)

local PLACES = { "yard", "elevator", "street" }
-- Who to fight. face: the part of the picture that is shown.
local FOES = {
	{ who = "easy", face = "reed", edge = 0xf6a92f },
	{ who = "normal", face = "flint", edge = 0x3faab0 },
	{ who = "hard", face = "slab", edge = 0xe35339 },
	{ who = "player", face = "player", edge = 0xfff1d6 },
}
local FACE = { 0, 6, 72, 46 }
local SPEED = { least = 0.2, most = 3, step = 0.05 } -- the mouse: times the normal speed
local INK, CHALK, MAT, DIM = 0x17120d, 0xfff1d6, 0xee9a06, 0xb9b09b
local BUTTON = { face = INK, ink = MAT, hot = CHALK, hotInk = INK, lift = 2 }
local MAIN = { face = MAT, ink = INK, hot = CHALK, hotInk = INK, lift = 2 }
local K = Enum.KeyCode
local u = paper.u

local menu = {}
local does: any = {}
local screen: any, corner: any = nil, nil
local page: string? = nil -- "home", "pause", or nil while closed
local said = "" -- on the pause screen
local wait: string? = nil -- the panel over everything
local sheet, tab = false, 1 -- settings and controls
local place, foe, over = 1, 1, nil :: number? -- picked: the place, who was last fought, which card the mouse is on
local online = 0
local speed = 1
local asked = -9 -- when the last fight was picked
local ui: any = {}
local sliding = false

local function click(name: string)
	if does.click then does.click(name) end
end
local function call(name: string, ...: any)
	if does[name] then does[name](...) end
end
-- After the click that asked for it is done, for it takes the button away.
local function again()
	if screen.shown then screen.again() end
end

local function fight(i: number)
	if os.clock() - asked < 1 then return end -- one is on its way already
	foe, asked = i, os.clock()
	click("start")
	call("fight", PLACES[place], FOES[i].who)
end
local function go(i: number)
	local n = (i - 1) % #PLACES + 1
	if n == place then return end
	place = n
	click("press")
	again()
end
local function open(on: boolean)
	sheet = on
	click(if on then "press" else "back")
	again()
end

-- ---- Settings and controls
local function setSpeed(n: number, quiet: boolean?)
	n = math.clamp(math.floor(n / SPEED.step + 0.5) * SPEED.step, SPEED.least, SPEED.most)
	if math.abs(n - speed) < 1e-6 then return end
	speed = n
	call("sensitivity", n)
	if not quiet then click("press") end
	if ui.fill and ui.fill.Parent then
		paper.size(ui.fill, math.floor(ui.bar * (speed - SPEED.least) / (SPEED.most - SPEED.least)), ui.high)
		paper.write(ui.number, string.format("%.2f", speed))
	end
end

local function slideTo(x: number)
	setSpeed(SPEED.least + (x - ui.barAt.AbsolutePosition.X) / ui.bar * (SPEED.most - SPEED.least), true)
end

local function buildSheet(root: any, left: number)
	local px, big = paper.small(), paper.dots(3)
	local x, y = left, paper.top() + u(10)
	local w, h = paper.W - left - u(24), paper.H - y - u(20)
	local pad = u(20)
	local panel = paper.make("TextButton", root) -- a button, so that clicks don't go through it
	panel.Text, panel.AutoButtonColor, panel.Selectable = "", false, false
	panel.BackgroundColor3, panel.BackgroundTransparency = paper.colour(INK), 0.06
	paper.place(panel, x, y)
	paper.size(panel, w, h)
	paper.box(panel, 0, 0, w, u(4), MAT)
	local top = u(20)
	paper.word(panel, pad, top + u(6), big, CHALK, "Mouse speed", "l", { bare = true })
	local small = { face = 0x2c241b, ink = CHALK, hot = MAT, hotInk = INK, px = px }
	paper.wordButton(panel, w - pad - paper.buttonSize("Close", "O", px), top, "Close", "O", small, function() open(false) end)
	top += letters.ROWS * big + u(22)
	-- slower, the bar, faster, and the number
	local _, wide = paper.wordButton(panel, pad, top, "-", nil, small, function() setSpeed(speed - SPEED.step) end)
	local high = (letters.ROWS + 10) * px
	local number = paper.wide("0.00", big)
	ui.bar = w - pad * 2 - wide * 2 - u(24) - number - u(20)
	ui.high = high
	local at = pad + wide + u(12)
	ui.barAt = paper.make("TextButton", panel)
	ui.barAt.Text, ui.barAt.AutoButtonColor, ui.barAt.Selectable = "", false, false
	ui.barAt.BackgroundColor3, ui.barAt.BackgroundTransparency = paper.colour(0x2c241b), 0
	paper.place(ui.barAt, at, top)
	paper.size(ui.barAt, ui.bar, high)
	ui.fill = paper.box(ui.barAt, 0, 0, math.floor(ui.bar * (speed - SPEED.least) / (SPEED.most - SPEED.least)), high, MAT)
	ui.barAt.InputBegan:Connect(function(i)
		if i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch then return end
		sliding = true
		slideTo(i.Position.X)
	end)
	paper.wordButton(panel, at + ui.bar + u(12), top, "+", nil, small, function() setSpeed(speed + SPEED.step) end)
	ui.number = paper.word(panel, w - pad, top + (high - letters.ROWS * big) // 2, big, MAT, string.format("%.2f", speed), "r", { bare = true })
	top += high + u(24)
	-- one group of keys at a time
	local tx = pad
	for i, g in controls do
		local look = if i == tab then { face = MAT, ink = INK, hot = MAT, hotInk = INK, px = px } else small
		local _, tw = paper.wordButton(panel, tx, top, g.title, nil, look, function()
			tab = i
			click("press")
			again()
		end)
		tx += tw + u(6)
	end
	top += high + u(18)
	px = paper.dots(2) + 1
	local most, keys, need, texts = 0, 0, 0, {}
	repeat -- as big as there is room for
		px -= 1
		keys, need = 0, 0
		for _, c in controls[tab].list do
			local kw = 0
			for _, k in c.keys do kw += (letters.keyWidth(k) + 2) * px end
			keys = math.max(keys, kw)
		end
		most = w - pad * 2 - keys - u(14)
		for i, c in controls[tab].list do
			texts[i] = #paper.rows(c.does, px, most)
			need += math.max(letters.KEY * px, texts[i] * (letters.ROWS + 4) * px - 4 * px) + 4
		end
	until need <= h - top - pad or px == 1
	local air = math.clamp((h - top - pad - need) // #texts + 4, 2, u(14))
	for i, c in controls[tab].list do
		local one = math.max(letters.KEY * px, texts[i] * (letters.ROWS + 4) * px - 4 * px)
		local kx = pad
		for _, k in c.keys do kx += paper.key(panel, kx, top + (one - letters.KEY * px) // 2, px, k, true) + 2 * px end
		paper.text(panel, pad + keys + u(14), top + (one - (texts[i] * (letters.ROWS + 4) * px - 4 * px)) // 2, px, CHALK, c.does, most)
		top += one + air
	end
end

-- ---- The start page
local function aboutFoe(i: number): string
	local o = (Config.opponents :: any)[FOES[i].who]
	if o then return `{o.name}. {o.says}` end
	return if online == 0 then "Nobody else is here yet. You can wait." elseif online == 1 then "1 other person is here." else `{online} others are here.`
end

local function sayFoe()
	if ui.about then paper.write(ui.about, aboutFoe(over or foe)) end
end

local function opponent(i: number): any
	return (Config.opponents :: any)[FOES[i].who] or { level = "Player", name = "Anyone", style = `{online} here` }
end

-- big, px: the size of its level and of its other words.
local function card(parent: any, i: number, x: number, y: number, w: number, h: number, k: number, big: number, px: number)
	local f, o = FOES[i], opponent(i)
	local b = paper.button(parent, x, y, w, h, { face = INK, ink = CHALK, hot = 0x3a2c1c, hotInk = 0xffffff, lift = 4 }, function() fight(i) end)
	paper.picture(b.o, 0, 0, k, f.face, FACE)
	local top, pad = FACE[4] * k, u(10)
	paper.key(b.o, u(6), u(6), px, tostring(i), true)
	local most = w - pad - u(4)
	b.add(paper.word(b.o, pad, top + u(10), big, f.edge, o.level, "l", { bare = true, most = most }), f.edge)
	b.add(paper.word(b.o, pad, top + u(18) + letters.ROWS * big, px, CHALK, o.name, "l", { bare = true, most = most }))
	local style = paper.word(b.o, pad, top + u(24) + letters.ROWS * (big + px), px, DIM, o.style, "l", { bare = true, most = most })
	if f.who == "player" then ui.count = style end
	paper.box(b.o, 0, h - u(6), w, u(6), f.edge)
	b.o.MouseEnter:Connect(function()
		over = i
		sayFoe()
	end)
	b.o.MouseLeave:Connect(function()
		if over == i then over = nil end
		sayFoe()
	end)
end

local function buildHome(root: any)
	local x, px, big = u(46), paper.dots(2), paper.dots(3)
	local gap = u(12)
	-- How big the faces can be: four cards on the left half, or a little over it.
	local k = math.max(1, math.floor(paper.S * 2.1 + 0.5))
	while k > 1 and x * 2 + 4 * FACE[3] * k + 3 * gap > paper.W do k -= 1 end
	local w = FACE[3] * k
	local deck = 4 * w + 3 * gap
	local levels, rest = {}, {}
	for i in FOES do
		local o = opponent(i)
		table.insert(levels, o.level)
		table.insert(rest, o.name)
		table.insert(rest, o.style)
	end
	local cardBig, cardPx = paper.fit(levels, big, w - u(14)), paper.fit(rest, px, w - u(14))
	local cardHigh = FACE[4] * k + u(24) + letters.ROWS * (cardBig + cardPx * 2) + u(20)
	local left = x + math.max(deck, u(570)) + u(24)
	local beside = sheet and paper.W - left - u(24) >= u(440)
	if sheet and not beside then return buildSheet(root, x) end -- a narrow window: the settings come instead
	local button = (letters.ROWS + 10) * big
	local need = button + u(10) + letters.ROWS * px + u(14) + cardHigh + u(10) + letters.ROWS * px + u(16) + button
	local top = paper.top() + u(8)
	local room = paper.H - top - need - u(20)
	-- The logo, as big as the room over the cards lets it be.
	local logo = math.min(math.max(1, math.floor(paper.S * 2.6 + 0.5)), (room - u(14)) // 68, math.max(1, math.max(deck, u(570)) // 200))
	local y = top + math.max(0, room - math.max(0, logo) * 68 - u(14)) // 2
	if logo >= 1 then
		paper.picture(root, x - u(6), y, logo, "logo")
		y += logo * 68 + u(14)
	end
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		local most = math.min(paper.W - x * 2, u(620))
		local rows = #paper.rows("OPEN THIS GAME ON A COMPUTER", big, most - u(40))
		local high = rows * (letters.ROWS + 4) * big + u(40) + letters.ROWS * px * 3
		local p = paper.box(root, x, y, most, high, INK)
		paper.box(p, 0, high - u(6), most, u(6), MAT)
		local h = paper.text(p, u(20), u(20), big, MAT, "OPEN THIS GAME ON A COMPUTER", most - u(40))
		paper.text(p, u(20), u(34) + h, px, CHALK, "It needs a keyboard and a mouse.", most - u(40))
		return
	end
	-- The place, and the thought that comes with it.
	local bx = x
	for i, name in PLACES do
		local look = if i == place then { face = INK, ink = MAT, hot = INK, hotInk = CHALK, px = big } else { face = MAT, ink = INK, hot = CHALK, hotInk = INK, px = big }
		local _, wide = paper.wordButton(root, bx, y, (Config.match.scenes :: any)[name].name, nil, look, function() go(i) end)
		bx += wide + u(6)
	end
	y += button + u(10)
	paper.word(root, x, y, px, CHALK, (Config.match.scenes :: any)[PLACES[place]].thought, "l", { most = paper.W - x * 2 })
	y += letters.ROWS * px + u(14)
	for i in FOES do card(root, i, x + (i - 1) * (w + gap), y, w, cardHigh, k, cardBig, cardPx) end
	y += cardHigh + u(10)
	ui.about = paper.word(root, x, y, px, CHALK, aboutFoe(over or foe), "l", { most = deck })
	y += letters.ROWS * px + u(16)
	paper.wordButton(root, x, y, "Settings and controls", "O", { face = INK, ink = MAT, hot = CHALK, hotInk = INK, lift = 2, px = px }, function() open(not sheet) end)
	if does.home then paper.wordButton(root, x + paper.buttonSize("Settings and controls", "O", px) + u(10), y, "Walk around", "M", { face = INK, ink = MAT, hot = CHALK, hotInk = INK, lift = 2, px = px }, does.home) end
	if beside then buildSheet(root, left) end
end

-- ---- The pause screen
local function buildPause(root: any)
	paper.box(root, 0, 0, paper.W, paper.H, paper.INK, 0.35)
	local x, px, big, huge = u(70), paper.small(), paper.dots(3), paper.dots(7)
	local y = math.max(paper.top() + u(20), paper.H // 2 - u(190))
	paper.word(root, x, y, huge, MAT, "Paused", "l", { big = true })
	y += letters.ROWS * huge + u(18)
	if said ~= "" then paper.word(root, x, y, px, CHALK, said, "l", { most = paper.W - x * 2 }) end
	y += letters.ROWS * px + u(28)
	local least, high = u(330), (letters.ROWS + 10) * big + u(12)
	local function look(l: any): any
		local t = table.clone(l)
		t.px = big
		return t
	end
	paper.wordButton(root, x, y, "Resume", "Enter", look(MAIN), function()
		click("press")
		call("resume")
	end, least)
	paper.wordButton(root, x, y + high, "Settings", "O", look(BUTTON), function() open(not sheet) end, least)
	paper.wordButton(root, x, y + high * 2, "Leave fight", "L", look(BUTTON), function()
		click("press")
		call("leave")
	end, least)
	if sheet then buildSheet(root, math.min(x + u(400), paper.W - u(560))) end
end

-- ---- A word over everything: waiting for someone, or what went wrong
local function cancelWait()
	asked = -9
	click("back")
	call("cancel")
	menu.waiting(nil)
end

local function buildWait(root: any, text: string)
	local all = paper.make("TextButton", root) -- nothing under it can be clicked
	all.Text, all.AutoButtonColor, all.Selectable = "", false, false
	all.BackgroundColor3, all.BackgroundTransparency = paper.colour(paper.INK), 0.35
	paper.size(all, paper.W, paper.H)
	local px, big = paper.small(), paper.dots(3)
	local most = math.min(paper.W - u(40), u(760))
	local pad = u(34)
	local textHigh = #paper.rows(text, big, most - pad * 2) * (letters.ROWS + 4) * big
	local looking = string.find(text, "^WAITING") ~= nil
	local button = (letters.ROWS + 10) * big
	local h = pad + textHigh + u(18) + (if looking then letters.ROWS * px + u(24) else 0) + button + pad
	local p = paper.box(all, (paper.W - most) // 2, (paper.H - h) // 2, most, h, INK)
	paper.box(p, 0, 0, most, u(5), MAT)
	local y = pad
	paper.text(p, most // 2, y, big, CHALK, text, most - pad * 2, "c")
	y += textHigh + u(10)
	if looking then
		ui.others = paper.word(p, most // 2, y, px, DIM, aboutFoe(4), "c", { bare = true, most = most - pad * 2 })
		y += letters.ROWS * px + u(24)
	end
	local name = if looking then "Cancel" else "OK"
	local look = { face = MAT, ink = INK, hot = CHALK, hotInk = INK, px = big }
	paper.wordButton(p, (most - paper.buttonSize(name, "Enter", big)) // 2, y, name, "Enter", look, cancelWait)
end

local function build(root: any)
	table.clear(ui)
	over = nil
	if page == "home" then buildHome(root) elseif page == "pause" then buildPause(root) end
	if wait then buildWait(root, wait) end
end

-- The small button at the top right while you fight. The mouse is caught then, so mostly it tells you the key.
local function buildCorner(root: any)
	local px = paper.small()
	local look = { face = INK, see = 0.35, ink = CHALK, hot = MAT, hotInk = INK, px = px }
	local wide = paper.buttonSize("Menu", "M", px)
	paper.wordButton(root, paper.W - u(20) - wide, paper.top() + u(8), "Menu", "M", look, function()
		if does.pause then does.pause() else menu.pause("") end
	end)
end

local function key(k: Enum.KeyCode)
	local enter = k == K.Return or k == K.KeypadEnter
	if wait then
		if enter then cancelWait() end
		return
	end
	if k == K.O then return open(not sheet) end
	if sheet and (k == K.Minus or k == K.KeypadMinus) then return setSpeed(speed - SPEED.step) end
	if sheet and (k == K.Equals or k == K.KeypadPlus) then return setSpeed(speed + SPEED.step) end
	if page == "pause" then
		if enter then
			click("press")
			call("resume")
		elseif k == K.L then
			click("press")
			call("leave")
		end
		return
	end
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then return end
	if enter then return fight(foe) end
	if k == K.Left or k == K.A then return go(place - 1) end
	if k == K.Right or k == K.D then return go(place + 1) end
	for i, n in { K.One, K.Two, K.Three, K.Four } do
		if k == n then return fight(i) end
	end
end

-- ---- For main.client.luau
-- Once, with the PlayerGui. callbacks: fight(scene, who), cancel(), leave(), resume(), sensitivity(times normal),
-- and if wanted pause() for the small button while you fight, click(name) for the sound of a button.
function menu.start(playerGui: Instance, callbacks: any)
	does = callbacks
	screen = paper.screen(playerGui, "Menu", 30, build)
	corner = paper.screen(playerGui, "MenuButton", 9, buildCorner)
	UserInputService.InputBegan:Connect(function(i, taken)
		if taken or not page or i.UserInputType ~= Enum.UserInputType.Keyboard then return end
		key(i.KeyCode)
	end)
	UserInputService.InputChanged:Connect(function(i)
		if sliding and ui.barAt and ui.barAt.Parent and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then slideTo(i.Position.X) end
	end)
	UserInputService.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then sliding = false end
	end)
end

local function show(what: string?)
	page, sheet, sliding = what, false, false
	corner.open(what == nil)
	if what and screen.shown then screen.again() else screen.open(what ~= nil) end
end

-- The start page.
function menu.open()
	wait = nil
	show("home")
end
-- The pause screen. text: one line under the title.
function menu.pause(text: string?)
	said, wait = text or "", nil
	show("pause")
end
function menu.close()
	wait = nil
	show(nil)
end
-- The place that is picked: "yard", "elevator" or "street".
function menu.place(): string return PLACES[place] end

function menu.isOpen(): boolean
	return page ~= nil
end

-- A panel over the start page, or nil to take it away. Text that starts with "WAITING" has a Cancel
-- button, which calls does.cancel(); any other has an OK button, which does the same.
function menu.waiting(text: string?)
	if wait == text then return end
	wait = text
	again()
end

-- How many others there are to fight on this server.
function menu.online(count: number)
	if online == count then return end
	online = count
	if ui.count then paper.write(ui.count, `{count} here`) end
	if ui.others then paper.write(ui.others, aboutFoe(4)) end
	sayFoe()
end

-- For tools/fake/screens.luau.
function menu.tab_(i: number)
	tab = i
	again()
end
function menu.bar_(): (number, number, number)
	return ui.barAt.AbsolutePosition.X, ui.barAt.AbsolutePosition.Y, ui.bar
end

return menu
