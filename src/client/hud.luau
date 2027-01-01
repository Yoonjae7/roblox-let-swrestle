-- Everything on the screen: the board, the big calls, bullets, hints while wrestling, the wheel.
-- What it says is decided in hud/words.luau, letters and keys are painted in hud/letters.luau.
-- Places are whole screen pixels, so the letters stay sharp; a new window size builds it all again.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local STUDS = require(Shared.units).STUDS

-- The helper folder sits next to this file and is found by what is in it, so its name doesn't matter.
local helpers: any = nil
for _, c in script.Parent:GetChildren() do
	if c:IsA("Folder") and c:FindFirstChild("words") and c:FindFirstChild("letters") then helpers = c end
end
local letters = require(helpers.letters)
local wheelArt = require(helpers.wheelArt)
local rounds = require(Shared.sim.rounds)
local words = require(helpers.words)({
	Config = Config, rounds = rounds,
	gunSpec = require(Shared.sim.combat.gunSpec), fists = require(Shared.sim.combat.fists),
	tackle = require(Shared.sim.grapple.tackle), ground = require(Shared.sim.grapple.ground), throws = require(Shared.sim.grapple.throws),
})

-- The web game's colours.
local INK, NIGHT, TAPE, DIM, GREY = 0x0d0c14, 0x211e2d, 0xf3edde, 0xb9b09b, 0x8f8674
local GOLD, LAMP, RED, BLOOD = 0xffd877, 0xf6a92f, 0xe35339, 0xc42e27
local TEAL, ICE, ROSE, DAZED = 0x3faab0, 0x93dcd4, 0xf0866a, 0xc9a6ff
local STEPS = 50 -- bars shrink in whole blocks
local CUT = 0.22 -- the picture goes dark this long around a new round
local KEEP = 400 -- pictures of words kept
local HELP, HELP_FADE = 8, 0.5
local PLAIN = Font.fromEnum(Enum.Font.BuilderSansExtraBold) -- for names and Korean: letters we never drew

local hud = {}

local gui: any, game_: any, wall: any = nil, nil, nil -- the screen, everything of a match, the waiting screen
local ui: any = {} -- the pieces that change
local W, H, S = 1280, 720, 1 -- window, and how much bigger than the web game's numbers
local me, names = "player", { player = "", bot = "" }
local begun, waiting = false, nil :: string?
local clock = { note = 0, hit = 0, go = 0, from = 0, land = 9, help = 0, said = 0 } -- seconds left; land counts up
local fromYaw, fromHealth = 0, false
local noteText, hitKind, hitHead, saying, because = "", "shieldHit", false, "", "OPEN"
local firstShot: number? = nil

local function u(n: number): number -- a length of the web game on this screen
	return math.floor(n * S + 0.5)
end
local function dots(n: number): number -- how many screen pixels one letter pixel takes
	return math.max(1, math.floor(n * S + 0.5))
end
local function small(): number -- the smallest letters that are still easy to read
	return if H < 620 then dots(1.5) else math.max(2, dots(1.5))
end

local colours: { [number]: Color3 } = {}
local function colour(hex: number): Color3
	if not colours[hex] then colours[hex] = Color3.fromRGB(bit32.rshift(hex, 16), bit32.band(bit32.rshift(hex, 8), 255), bit32.band(hex, 255)) end
	return colours[hex]
end

-- Only touches an Instance when a value really changed.
local last: { [any]: { [string]: any } } = {}
local function put(o: any, key: string, value: any)
	local seen = last[o]
	if not seen then
		seen = {}
		last[o] = seen
	end
	if seen[key] == value then return end
	seen[key] = value
	o[key] = value
end
local function place(o: any, x: number, y: number) put(o, "Position", UDim2.fromOffset(x, y)) end
local function size(o: any, w: number, h: number) put(o, "Size", UDim2.fromOffset(w, h)) end
local function show(o: any, on: boolean) put(o, "Visible", on) end

local function make(class: string, parent: Instance): any
	local o = Instance.new(class) :: any
	o.BorderSizePixel = 0
	o.BackgroundTransparency = 1
	o.Parent = parent
	return o
end
-- A solid box. see: how see-through, 0 to 1.
local function box(parent: Instance, x: number, y: number, w: number, h: number, hex: number, see: number?): any
	local o = make("Frame", parent)
	put(o, "BackgroundColor3", colour(hex))
	put(o, "BackgroundTransparency", see or 0)
	place(o, x, y)
	size(o, w, h)
	return o
end
-- A point to hang things on, to move or hide them together.
local function group(parent: Instance, x: number, y: number): any
	local o = make("Frame", parent)
	place(o, x, y)
	size(o, 0, 0)
	return o
end

-- ---- Pictures, painted once and kept
type Picture = { content: any, image: any, w: number, h: number, used: number }
local pictures: { [string]: Picture } = {}
local kept = 0

local function picture(key: string, paint: () -> letters.Art?): Picture?
	if pictures[key] then return pictures[key] end
	local art = paint()
	if not art then return nil end
	if kept >= KEEP then -- let go of what nobody shows
		for k, p in pictures do
			if p.used == 0 then
				p.image:Destroy()
				pictures[k] = nil
				kept -= 1
			end
		end
	end
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(art.w, art.h) })
	if not image then return nil end -- no memory left for it: plain letters then
	image:WritePixelsBuffer(Vector2.zero, image.Size, art.data)
	pictures[key] = { content = Content.fromObject(image), image = image, w = art.w, h = art.h, used = 0 }
	kept += 1
	return pictures[key]
end

local function hang(o: any, p: Picture) -- shows a picture in an ImageLabel
	local old = last[o] and last[o].picture
	if old == p then return end
	if old then old.used -= 1 end
	p.used += 1
	last[o] = last[o] or {}
	last[o].picture = p
	o.ImageContent = p.content
end
local function imageLabel(parent: Instance): any
	local o = make("ImageLabel", parent)
	o.ResampleMode = Enum.ResamplerMode.Pixelated
	o.ScaleType = Enum.ScaleType.Stretch
	return o
end

-- ---- Words
-- x, y: its top left, top middle or top right corner, by align "l", "c" or "r".
-- big: shadow of half a letter pixel. bare: no shadow. most: make it smaller rather than wider than this.
local function word(parent: Instance, x: number, y: number, px: number, hex: number, align: string?, more: any?): any
	local w = { x = x, y = y, px = px, hex = hex, align = align or "l", image = imageLabel(parent), parent = parent, text = "", wide = 0 } :: any
	for k, v in more or {} do w[k] = v end
	put(w.image, "ImageColor3", colour(hex))
	show(w.image, false)
	return w
end

local function plain(w, text: string) -- the letters Roblox has
	if not w.label then
		w.label = make("TextLabel", w.parent)
		w.label.FontFace = PLAIN
		w.label.TextStrokeTransparency = 0.3
		w.label.TextStrokeColor3 = colour(INK)
		w.label.TextTruncate = Enum.TextTruncate.AtEnd
		w.label.TextXAlignment = if w.align == "l" then Enum.TextXAlignment.Left elseif w.align == "r" then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center
		w.label.AnchorPoint = Vector2.new(if w.align == "l" then 0 elseif w.align == "r" then 1 else 0.5, 0)
	end
	local high = letters.ROWS * w.px
	put(w.label, "TextSize", math.min(100, math.floor(high * 1.25)))
	put(w.label, "TextColor3", colour(w.hex))
	put(w.label, "Text", text)
	size(w.label, w.most or math.floor(W * 0.9), math.floor(high * 1.3))
	place(w.label, w.x, w.y - math.floor(high * 0.15))
	w.wide = math.min(w.most or W, math.floor((utf8.len(text) or #text) * high * 0.65))
end

local function write(w, text: string)
	if w.text == text then return end
	w.text = text
	local wide = if text == "" then nil else letters.width(text)
	local art: Picture? = nil
	if wide then
		local k = if w.big then 2 else 1
		art = picture(`{k}{w.bare}{text}`, function() return letters.word(text, k, not w.bare) end)
		if art then
			local px = w.px
			while w.most and px > 1 and wide * px > w.most do px -= 1 end
			if w.big and px > 1 then px -= px % 2 end -- its dots are half letter pixels
			hang(w.image, art)
			size(w.image, math.floor(art.w * px / k), math.floor(art.h * px / k))
			w.wide = wide * px
			place(w.image, w.x - (if w.align == "l" then 0 elseif w.align == "r" then w.wide else w.wide // 2), w.y)
		end
	end
	show(w.image, art ~= nil)
	if text == "" then w.wide = 0 elseif not art then plain(w, text) end
	if w.label then show(w.label, text ~= "" and not art) end
end
local function tint(w, hex: number)
	if w.hex == hex then return end
	w.hex = hex
	put(w.image, "ImageColor3", colour(hex))
	if w.label then put(w.label, "TextColor3", colour(hex)) end
end
local function move(w, x: number, y: number) -- before write
	if w.x ~= x or w.y ~= y then w.x, w.y, w.text = x, y, nil end
end

-- Rows of keys with what they do: each item is { key, key..., what }.
-- keys: { px, hot = gold keys, align, most = width to wrap at, gap }
local function keyRows(parent: Instance, x: number, y: number, look: any): any
	return { root = group(parent, x, y), look = look, caps = {}, words = {}, wide = 0, high = 0 }
end

local function fillKeys(r, items: { { string } }, hex: number)
	local look, px = r.look, r.look.px
	local x, y, caps, said, wide = 0, 0, 0, 0, 0
	local gap, high = look.gap or 7 * px, letters.KEY * px
	local function wideOf(item): number
		local w = (letters.width(item[#item]) or 0) * px
		for i = 1, #item - 1 do w += (letters.keyWidth(item[i]) + 3) * px end
		return w
	end
	if look.align == "r" then -- one row that ends at x
		x = gap
		for _, item in items do x -= wideOf(item) + gap end
	end
	for _, item in items do
		if look.most and x > 0 and x + wideOf(item) > look.most then x, y = 0, y + high + 3 * px end
		for i = 1, #item - 1 do
			local name = item[i]
			local art = picture(`key{look.hot}{name}`, function() return letters.key(name, look.hot == true) end)
			caps += 1
			local cap = r.caps[caps] or imageLabel(r.root)
			r.caps[caps] = cap
			if art then
				hang(cap, art)
				size(cap, art.w * px, art.h * px)
			end
			place(cap, x, y)
			show(cap, art ~= nil)
			x += (letters.keyWidth(name) + 3) * px
		end
		said += 1
		local w = r.words[said] or word(r.root, 0, 0, px, hex)
		r.words[said] = w
		tint(w, hex)
		move(w, x, y + 2 * px)
		write(w, item[#item])
		x += w.wide
		wide = math.max(wide, x)
		x += gap
	end
	for i = caps + 1, #r.caps do show(r.caps[i], false) end
	for i = said + 1, #r.words do write(r.words[i], "") end
	r.wide, r.high = wide, y + high
end

-- ---- Building
-- One fighter's half of the board. way: 1 reads from the left, -1 is the mirror image.
local function side(parent: Instance, x: number, wide: number, way: number): any
	local o = { shown = {}, ghost = { shield = 1, health = 1 }, wait = { shield = 0, health = 0 }, bars = {}, pips = {} } :: any
	local root, edge = group(parent, x, 0), math.max(2, u(3))
	local pip, most = u(14), rounds.needed(Config.match)
	o.name = word(root, if way > 0 then 0 else wide, 0, dots(2), TAPE, if way > 0 then "l" else "r", { most = wide - most * (pip + u(5)) - u(8) })
	for i = 1, most do -- rounds won, next to the clock
		local at = (i - 1) * (pip + u(5))
		local p = box(root, if way > 0 then wide - at - pip else at, u(2), pip, pip, INK)
		o.pips[i] = box(p, edge, edge, pip - edge * 2, pip - edge * 2, NIGHT)
	end
	local y = letters.ROWS * dots(2) + u(7)
	for _, kind in { "shield", "health" } do
		local high, shield = u(if kind == "shield" then 12 else 18), kind == "shield"
		local back = box(root, 0, y, wide, high, INK)
		local inner = box(back, edge, edge, wide - edge * 2, high - edge * (if shield then 1 else 2), NIGHT)
		local function bar(hex: number)
			local b = box(inner, 0, 0, 0, 0, hex)
			b.AnchorPoint = Vector2.new(if way > 0 then 0 else 1, 0)
			b.Position = UDim2.fromScale(if way > 0 then 0 else 1, 0)
			return b
		end
		local ghost, real = bar(TAPE), bar(if shield then TEAL else RED)
		local top = box(real, 0, 0, 0, 0, if shield then ICE else ROSE)
		top.Size = UDim2.new(1, 0, 0, edge)
		if not shield then
			local foot = box(real, 0, 0, 0, 0, BLOOD)
			foot.AnchorPoint, foot.Position, foot.Size = Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, edge)
		end
		o.bars[kind] = { ghost = ghost, real = real }
		y += high
	end
	return o
end

local function meter(parent: Instance, x: number, y: number, w: number, h: number, hex: number): any
	local root = box(parent, x, y, w, h, INK, 0.15)
	local edge = math.max(1, u(2))
	local inner = group(root, edge, edge)
	return { root = root, fill = box(inner, 0, 0, w - edge * 2, h - edge * 2, hex), wide = w - edge * 2, high = h - edge * 2 }
end
local function fillMeter(b, share: number)
	local wide = math.floor(b.wide * math.clamp(share, 0, 1) + 0.5)
	if b.now ~= wide then
		b.now = wide
		size(b.fill, wide, b.high)
	end
end

local function buildBoard(root: Instance)
	local wide, middle, gap = math.min(u(940), W - u(24)), u(116), u(12)
	local half = (wide - middle) // 2 - gap
	local board = group(root, (W - wide) // 2, u(16))
	ui.sides = { side(board, 0, half, 1), side(board, wide - half, half, -1) } -- you are always on the left
	local time_ = box(board, half + gap, 0, wide - (half + gap) * 2, u(8) * 2 + letters.ROWS * (dots(3) + dots(1.5)) + u(8), INK)
	local centre = (wide - (half + gap) * 2) // 2
	ui.clock = word(time_, centre, u(8), dots(3), TAPE, "c")
	ui.round = word(time_, centre, u(8) * 2 + letters.ROWS * dots(3), dots(1.5), DIM, "c")
end

local function buildCall(root: Instance)
	local call = group(root, W // 2, math.floor(H * 0.27))
	ui.callScale = Instance.new("UIScale")
	ui.callScale.Parent = call
	ui.big = {} -- one for each size
	for _, px in { 9, 14, 16 } do ui.big[px] = word(call, 0, 0, dots(px), TAPE, "c", { big = true, most = math.floor(W * 0.9) }) end
	ui.small = word(call, 0, 0, dots(3), TAPE, "c", { most = math.floor(W * 0.9) })
	ui.again = word(call, 0, 0, dots(3), GOLD, "c", { most = math.floor(W * 0.9) })
	ui.note = word(root, W // 2, 0, dots(3), TAPE, "c", { most = math.floor(W * 0.9) })
end

local function buildAim(root: Instance)
	local cross = group(root, W // 2, H // 2)
	ui.cross, ui.arms = cross, {}
	local long, thick = u(8), math.max(2, u(2))
	for i = 1, 4 do
		local flat = i % 2 == 1
		local w, h = if flat then long else thick, if flat then thick else long
		local arm = box(cross, 0, 0, w + 2, h + 2, 0x000000, 0.6)
		box(arm, 1, 1, w, h, 0xffffff)
		ui.arms[i] = arm
	end
	ui.long, ui.thick = long, thick
	ui.hit, ui.marks = group(root, W // 2, H // 2), {}
	for i = 1, 4 do
		local mark = box(ui.hit, 0, 0, 1, 1, 0xffffff)
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Rotation = i * 90 - 45
		ui.marks[i] = mark
	end
	ui.from = imageLabel(root)
	ui.from.AnchorPoint = Vector2.new(0.5, 0.5)
	size(ui.from, 20 * dots(6), 6 * dots(6))
end

local function buildGun(root: Instance)
	local px, line = small(), 0
	line = H - u(28)
	ui.gun = group(root, 0, 0)
	ui.fists = group(ui.gun, 0, 0)
	for i = #words.FISTS, 1, -1 do
		line -= letters.KEY * px
		local r = keyRows(ui.fists, W - u(36), line, { px = px, align = "r" })
		fillKeys(r, words.FISTS[i], DIM)
		line -= 3 * px
	end
	-- With a gun up there is at most one line here, so everything sits lower.
	local function lines(y: number): (number, number, number)
		local weapon = y - letters.ROWS * px - u(6)
		return weapon, weapon - u(10) - letters.ROWS * dots(5), y
	end
	ui.up, ui.low, ui.one = { lines(line) }, { lines(H - u(28) - letters.ROWS * px) }, { lines(H - u(22)) }
	ui.ammo = word(ui.gun, 0, 0, dots(5), TAPE, "r")
	ui.spare = word(ui.gun, W - u(36), 0, dots(2), DIM, "r")
	ui.weapon = word(ui.gun, W - u(36), 0, px, TAPE, "r")
	ui.guns = word(ui.gun, W - u(36), ui.low[3], px, DIM, "r")

	local wide = u(224)
	ui.stamina = meter(root, (W - wide) // 2, H - u(36) - u(12), wide, u(12), LAMP)
	ui.staminaTop = box(ui.stamina.fill, 0, 0, 0, 0, GOLD)
	ui.staminaTop.Size = UDim2.new(1, 0, 0, math.max(1, u(2)))

	ui.pick = group(root, W // 2, math.floor(H * 0.58))
	ui.pickRow = keyRows(ui.pick, 0, 0, { px = math.max(2, dots(2)) })
end

-- Boxing: when to hit back, the beat of a combination, and how dazed you both are.
local function buildBoxing(root: Instance)
	local low = group(root, W // 2, H - u(54))
	ui.beat = group(low, 0, -u(16))
	local wide, thick = u(150), math.max(3, u(6))
	local bar = box(ui.beat, -wide // 2, 0, wide, thick, INK, 0.3)
	ui.beatWide, ui.beatZone = wide, box(bar, 0, 0, 0, thick, GOLD, 0.25)
	ui.beatMark = box(bar, 0, -u(4), math.max(2, u(3)), u(14), TAPE)
	ui.pips, ui.aims = {}, {}
	for i = 1, Config.fists.flowMost do ui.pips[i] = box(ui.beat, wide // 2 + u(10) + (i - 1) * u(12), (thick - u(8)) // 2, u(8), u(8), TAPE, 0.8) end
	for i, s in { { 7, 6 }, { 12, 9 }, { 8, 8 } } do -- head, body, legs
		ui.aims[i] = box(ui.beat, -wide // 2 - u(17) - u(s[1]) // 2, u(({ -9, -1, 10 })[i]), u(s[1]), u(s[2]), TAPE, 0.75)
	end
	ui.openGroup = group(low, 0, -u(32))
	ui.openWord = word(ui.openGroup, 0, -letters.ROWS * dots(2) - u(6), dots(2), GOLD, "c")
	ui.openBar = box(ui.openGroup, 0, 0, u(180), math.max(3, u(6)), GOLD)
	ui.openBar.AnchorPoint = Vector2.new(0.5, 0)
	ui.openWide = u(180)
	ui.mine = group(root, W // 2, H - u(26))
	ui.mineBar = meter(ui.mine, -u(112), 0, u(224), math.max(5, u(7)), DAZED)
	ui.mineWord = word(ui.mine, -u(122), -u(5), small(), LAMP, "r")
	ui.theirs = group(root, 0, 0)
	ui.theirBar = meter(ui.theirs, -u(45), 0, u(90), math.max(5, u(7)), DAZED)
	ui.theirWord = word(ui.theirs, 0, u(12), small(), GOLD, "c")
end

local function buildGround(root: Instance)
	local x = math.floor(W * 0.6)
	ui.say = group(root, x, 0)
	ui.sayBack = box(ui.say, -u(16), 0, 1, 1, INK, 0.23)
	ui.sayName = word(ui.say, 0, 0, dots(2), LAMP)
	ui.sayNow = keyRows(ui.say, 0, 0, { px = dots(3), hot = true, gap = 0 })
	ui.sayBar = meter(ui.say, 0, 0, u(246), u(12), TAPE)
	ui.restBack = box(ui.say, 0, 0, 1, 1, INK, 0.23)
	ui.sayRest = keyRows(ui.say, u(12), 0, { px = small(), most = math.floor(W * 0.4) - u(60) })
	-- Answer this now.
	ui.ask = group(root, 0, 0)
	ui.askKey = keyRows(ui.ask, 0, 0, { px = dots(5), hot = true })
	ui.askWord = word(ui.ask, 0, letters.KEY * dots(5) + u(10), dots(3), TAPE, "c")
	ui.askBar = meter(ui.ask, -u(63), (letters.KEY * dots(5)) + letters.ROWS * dots(3) + u(20), u(126), u(12), LAMP)
	-- Forcing the mount.
	ui.push = group(root, x, H - u(84))
	ui.pushRow = keyRows(ui.push, 0, -u(30) - letters.KEY * dots(3), { px = dots(3), hot = true })
	local wide = math.min(u(320), W - x - u(30))
	local bar = box(ui.push, 0, -u(16), wide, u(16), INK, 0.15)
	ui.pushWide, ui.pushZone = wide, box(bar, 0, u(3), 0, u(10), LAMP)
	ui.pushMark = box(bar, 0, -u(5), u(5), u(26), TAPE)
end

local function buildWheel(root: Instance)
	local px = dots(3)
	local wheel = group(root, W // 2, H // 2)
	ui.wheel, ui.wheelKinds = wheel, {}
	local out, gap = wheelArt.OUTER * px, u(8)
	local letter = math.max(2, dots(2))
	local high = letters.KEY * letter + u(8)
	for kind, about in words.WHEEL do
		local all = group(wheel, 0, 0)
		local list = {}
		for name, t in about.list do
			local b = wheelArt.BOX[t.at]
			local image = imageLabel(all)
			place(image, (b[1] - wheelArt.SIZE // 2) * px, (b[2] - wheelArt.SIZE // 2) * px)
			size(image, b[3] * px, b[4] * px)
			local back = box(all, 0, 0, 1, high, INK, 0.23)
			list[name] = { at = t.at, label = t.label, image = image, back = back, row = keyRows(back, u(9), (high - letters.KEY * letter) // 2, { px = letter }), out = out + gap, high = high, key = about.key }
		end
		ui.wheelKinds[kind] = { root = all, list = list }
	end
end

local function buildHelp(root: Instance)
	local px = small()
	local line = (letters.KEY + 4) * px
	ui.help = group(root, u(36), H - u(36) - line * #words.KEYS - u(20))
	ui.helpBack = box(ui.help, 0, 0, 1, line * #words.KEYS + u(20), INK, 0.2)
	local wide = 0
	ui.helpRows = {}
	for i, item in words.KEYS do
		local r = keyRows(ui.help, u(14), u(12) + (i - 1) * line, { px = px })
		fillKeys(r, { item }, TAPE)
		wide = math.max(wide, r.wide)
		ui.helpRows[i] = r
	end
	size(ui.helpBack, wide + u(28), line * #words.KEYS + u(20))
end

-- Everything again, for this window.
local function build()
	local cam = Workspace.CurrentCamera
	local view = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	W, H = math.max(320, math.floor(view.X)), math.max(240, math.floor(view.Y))
	S = math.clamp(math.min(H / 800, W / 1280), 0.5, 4)
	if game_ then game_:Destroy() end
	if wall then wall:Destroy() end
	table.clear(last)
	table.clear(ui)
	for _, p in pictures do p.used = 0 end

	game_ = group(gui, 0, 0)
	ui.cut = box(game_, 0, 0, W, H, INK, 1)
	buildAim(game_)
	buildGun(game_)
	buildBoxing(game_)
	buildGround(game_)
	buildWheel(game_)
	buildHelp(game_)
	buildBoard(game_)
	buildCall(game_)
	wall = box(gui, 0, 0, W, H, INK)
	ui.title = word(wall, W // 2, math.floor(H * 0.36), dots(6), LAMP, "c", { big = true })
	write(ui.title, "Let's Wrestle")
	ui.waits = {}
	show(game_, begun and not waiting)
	show(wall, waiting ~= nil)
	if waiting then hud.wait(waiting) end
end

-- ---- Each frame
local function updateSide(o, dt: number, f, name: string, wins: number)
	write(o.name, name)
	for _, kind in { "shield", "health" } do
		local v, was = math.ceil(f[kind] / Config.fighter[kind] * STEPS) / STEPS, o.shown[kind]
		local bar = o.bars[kind]
		if v ~= was then
			if was and v < was then o.wait[kind] = 0.45 end
			bar.real.Size = UDim2.fromScale(v, 1)
			o.shown[kind] = v
		end
		-- What was just lost stays white for a moment, then drains.
		o.wait[kind] -= dt
		local g = o.ghost[kind]
		if o.wait[kind] <= 0 or g < v then g = math.max(v, g - dt * 0.9) end
		o.ghost[kind] = g
		local seen = math.ceil(g * STEPS) / STEPS
		if bar.seen ~= seen then
			bar.seen = seen
			bar.ghost.Size = UDim2.fromScale(seen, 1)
		end
	end
	local v = o.shown.health
	local blink = v > 0 and v <= 0.3 and os.clock() % 0.5 < 0.25
	put(o.bars.health.real, "BackgroundColor3", colour(if blink then ROSE else RED))
	for i, p in o.pips do put(p, "BackgroundColor3", colour(if i <= wins then LAMP else NIGHT)) end
end

local BIG = { count = 16, go = 14 }
local SHADE = { count = LAMP, go = LAMP, won = LAMP, lost = RED }
local function updateCall(dt: number, r)
	local big, little, look = words.call(r, me, names, clock.go)
	local id = `{big}|{little}|{look}`
	if ui.called ~= id then
		ui.called = id
		local px = BIG[look] or 9
		for n, w in ui.big do
			if n == px then tint(w, SHADE[look] or TAPE) end
			write(w, if n == px then big else "")
		end
		local under = letters.ROWS * dots(px) + u(22)
		move(ui.small, 0, under)
		write(ui.small, little)
		move(ui.again, 0, under + letters.ROWS * dots(3) + u(26))
		if big ~= "" then clock.land = 0 end
	end
	write(ui.again, if r.phase == "done" then "Press Enter for another match" else "")
	clock.land += dt -- it lands: big at first, in four hard steps
	put(ui.callScale, "Scale", 1 + 0.15 * math.max(0, 4 - math.floor(clock.land / 0.035)))
end

local function updateGun(p, over: boolean)
	local w, fists = p.weapon, p.holstered or not p.weapon
	show(ui.gun, not p.grapple)
	show(ui.fists, fists)
	local at = if fists then ui.up elseif #p.guns > 1 then ui.low else ui.one
	local ammo, spare, low = words.ammo(p)
	move(ui.weapon, W - u(36), at[1])
	write(ui.weapon, words.weapon(p))
	move(ui.spare, W - u(36), at[2])
	write(ui.spare, spare)
	move(ui.ammo, W - u(36) - ui.spare.wide - u(10), at[2])
	tint(ui.ammo, if low then RED else TAPE)
	write(ui.ammo, ammo)
	write(ui.guns, words.guns(p))

	fillMeter(ui.stamina, p.stamina / Config.stamina.max)
	local full = p.stamina >= Config.stamina.max
	put(ui.stamina.root, "BackgroundTransparency", if full then 0.7 else 0.15)
	put(ui.stamina.fill, "BackgroundTransparency", if full then 0.65 else 0)
	put(ui.staminaTop, "BackgroundTransparency", if full then 0.65 else 0)
	put(ui.stamina.fill, "BackgroundColor3", colour(if p.exhausted then BLOOD else LAMP))
	put(ui.staminaTop, "BackgroundColor3", colour(if p.exhausted then RED else GOLD))

	local near = if p.grapple then "" else words.near(p)
	show(ui.pick, near ~= "")
	if near ~= "" and ui.near ~= near then
		fillKeys(ui.pickRow, { { "E", near } }, TAPE)
		place(ui.pickRow.root, -ui.pickRow.wide // 2, 0)
	end
	ui.near = near

	-- The crosshair opens with speed and with every shot.
	show(ui.cross, not over and not fists and not p.grapple and not p.down and not p.sprinting and p.aim < 0.4 and w.inspecting == 0)
	local speed = math.sqrt(p.vel.x * p.vel.x + p.vel.z * p.vel.z)
	local gap = u(5 + speed * 1.4 + math.max(0, 0.12 - (if w then w.sinceShot else 9)) * 50)
	if ui.gap ~= gap then
		ui.gap = gap
		local long, half = ui.long, ui.thick // 2
		place(ui.arms[1], gap - 1, -half - 1)
		place(ui.arms[2], -half - 1, gap - 1)
		place(ui.arms[3], -gap - long - 1, -half - 1)
		place(ui.arms[4], -half - 1, -gap - long - 1)
	end
end

local HIT = { shieldHit = 0x63dcff, shieldBreak = 0x63dcff, healthHit = 0xff8a5c }
local function updateMarks(dt: number, m, p, wheel: boolean)
	clock.hit -= dt
	clock.from -= dt
	clock.note -= dt
	show(ui.hit, clock.hit > 0)
	if clock.hit > 0 then
		local long = u(if hitKind == "shieldBreak" then 18 elseif hitHead then 15 else 9)
		for i, mark in ui.marks do
			local a, far = math.rad(i * 90 - 45), u(9) + long / 2
			put(mark, "BackgroundColor3", colour(HIT[hitKind]))
			size(mark, long, math.max(2, u(3)))
			place(mark, math.floor(math.cos(a) * far + 0.5), math.floor(math.sin(a) * far + 0.5))
		end
	end
	local on = clock.from > 0 and m.rounds.phase == "fight"
	show(ui.from, on)
	if on then
		local a = p.yaw - fromYaw -- clockwise from the top of the screen
		local art = picture(`arc{fromHealth}`, function() return letters.arc(fromHealth) end)
		if art then hang(ui.from, art) end
		put(ui.from, "Rotation", math.floor(math.deg(a) + 0.5))
		place(ui.from, W // 2 + math.floor(math.sin(a) * u(128) + 0.5), H // 2 - math.floor(math.cos(a) * u(128) + 0.5))
		put(ui.from, "ImageTransparency", 1 - math.ceil(math.min(1, clock.from * 2.5) * 4) / 4)
	end
	if clock.note > 0 then -- tied up: above the fighters, since the hints are below. Higher still over the wheel
		move(ui.note, W // 2, math.floor(H * (if wheel then 0.14 elseif p.grapple then 0.33 else 0.72)))
	end
	write(ui.note, if clock.note > 0 then noteText else "")
end

local function updateBoxing(dt: number, p, o)
	local b = words.boxing(p, o)
	clock.said -= dt
	local said = clock.said > 0 and b.free
	show(ui.openGroup, said or b.open > 0)
	if said or b.open > 0 then
		tint(ui.openWord, if said then TAPE else GOLD)
		write(ui.openWord, if said then saying else `{because}! HIT BACK`)
		size(ui.openBar, if said then 0 else math.floor(ui.openWide * b.open), math.max(3, u(6)))
	end
	show(ui.beat, b.free and (b.going or p.fists.up > 0))
	if b.free then
		show(ui.beatMark, b.going)
		place(ui.beatMark, math.floor(ui.beatWide * b.place), -u(4))
		place(ui.beatZone, math.floor(ui.beatWide * b.from), 0)
		size(ui.beatZone, math.floor(ui.beatWide * (b.to - b.from)), math.max(3, u(6)))
		put(ui.beatZone, "BackgroundColor3", colour(if b.mashed then RED else GOLD))
		for i, pip in ui.pips do
			put(pip, "BackgroundColor3", colour(if i <= b.flow then GOLD else TAPE))
			put(pip, "BackgroundTransparency", if i <= b.flow then 0 else 0.8)
		end
		for i, aim in ui.aims do put(aim, "BackgroundTransparency", if (i == 1) ~= b.low then 0 else 0.75) end
	end
	show(ui.mine, b.myDaze > 0.04)
	if b.myDaze > 0.04 then
		fillMeter(ui.mineBar, b.myDaze)
		put(ui.mineBar.fill, "BackgroundColor3", colour(if b.stunned then GOLD else DAZED))
		write(ui.mineWord, if b.stunned then "DAZED! GUARD UP" else "")
	end
	local on = (b.daze > 0.04 or b.state ~= "") and not p.grapple
	if on then -- above their head
		local at, seen = Workspace.CurrentCamera:WorldToViewportPoint(Vector3.new(o.pos.x, o.pos.y + 2.25 - 0.9 * (if o.rising > 0 then 1 else 0), o.pos.z) * STUDS)
		on = seen
		if seen then place(ui.theirs, math.floor(at.X), math.floor(at.Y)) end
		fillMeter(ui.theirBar, b.daze)
		put(ui.theirBar.fill, "BackgroundColor3", colour(if b.state ~= "" then GOLD else DAZED))
		write(ui.theirWord, b.state)
	end
	show(ui.theirs, on)
end

-- The hints stack up from the bottom: name, the one thing to do, the hold, the other keys.
local function layHints(say, pulling: boolean)
	local hex = if say.open then GOLD else TAPE
	write(ui.sayName, say.name)
	fillKeys(ui.sayNow, if say.now then { say.now } else {}, hex)
	fillKeys(ui.sayRest, say.rest, TAPE)
	local y = letters.ROWS * dots(2) + u(10)
	if say.now then
		place(ui.sayNow.root, 0, y)
		y += ui.sayNow.high + u(10)
	end
	if pulling then
		place(ui.sayBar.root, 0, y)
		y += u(12) + u(10)
	end
	local rest = #say.rest > 0
	show(ui.restBack, rest)
	if rest then
		place(ui.restBack, 0, y)
		size(ui.restBack, ui.sayRest.wide + u(24), ui.sayRest.high + u(12))
		place(ui.sayRest.root, u(12), y + u(6))
		y += ui.sayRest.high + u(12)
	end
	place(ui.say, math.floor(W * 0.6), H - u(84) - y)
	show(ui.sayBack, pulling)
	if pulling then
		place(ui.sayBack, -u(16), -u(10))
		size(ui.sayBack, math.max(u(246), ui.sayNow.wide, ui.sayName.wide) + u(32), y + u(10))
	end
end

local function updateGround(m, p)
	local tied = words.tied(p, m)
	local say, ask, push = tied.say, tied.ask, tied.push
	show(ui.say, say ~= nil)
	show(ui.ask, ask ~= nil)
	show(ui.push, push ~= nil)
	if say then
		local id = { say.name, tostring(say.open), tostring(tied.strain ~= nil) }
		for _, item in say.rest do table.insert(id, table.concat(item, " ")) end
		if say.now then table.insert(id, `now {table.concat(say.now, " ")}`) end
		local text = table.concat(id, "|")
		if ui.said ~= text then
			ui.said = text
			layHints(say, tied.strain ~= nil)
		end
		show(ui.sayBar.root, tied.strain ~= nil)
		if tied.strain then
			fillMeter(ui.sayBar, tied.strain)
			put(ui.sayBar.fill, "BackgroundColor3", colour(if tied.strain > 0.7 then RED else TAPE))
		end
	end
	if ask then
		local id = `{ask.key}{ask.word}{ask.side}`
		if ui.asked ~= id then
			ui.asked = id
			fillKeys(ui.askKey, { { ask.key, "" } }, TAPE)
			place(ui.askKey.root, -(letters.keyWidth(ask.key) * dots(5)) // 2, 0)
			write(ui.askWord, ask.word)
			local high = letters.KEY * dots(5) // 2
			place(ui.ask, if ask.side == 0 then math.floor(W * 0.66) else W // 2 + u(250) * ask.side, math.floor(H * (if ask.side == 0 then 0.62 else 0.46)) - high)
		end
		fillMeter(ui.askBar, ask.left)
		put(ui.askBar.fill, "BackgroundColor3", colour(if ask.left < 0.35 then BLOOD else LAMP))
	end
	if push then
		if ui.pushed ~= push.inside then
			ui.pushed = push.inside
			fillKeys(ui.pushRow, { { "X", "force it" } }, if push.inside then GOLD else TAPE)
		end
		place(ui.pushZone, math.floor(ui.pushWide * push.from), u(3))
		size(ui.pushZone, math.floor(ui.pushWide * (push.to - push.from)), u(10))
		place(ui.pushMark, math.floor(ui.pushWide * push.at) - u(5) // 2, -u(5))
	end
end

local function updateWheel(p, wheel)
	local on = wheel ~= nil and wheel.on == true
	show(ui.wheel, on)
	if not on then return end
	local kind, lit = wheel.kind, wheel[wheel.kind]
	for k, all in ui.wheelKinds do show(all.root, k == kind) end
	for name, t in ui.wheelKinds[kind].list do
		local picked, weak = name == lit, not words.can(p, kind, name)
		local id = `{name}{picked}{weak}`
		if t.id == id then continue end
		t.id = id
		local art = picture(`wheel{id}`, function() return wheelArt.piece(name, t.at, picked, weak) end)
		if art then hang(t.image, art) end
		show(t.image, art ~= nil)
		fillKeys(t.row, { if picked then { t.key, t.label } else { t.label } }, if weak then (if picked then RED else GREY) elseif picked then GOLD else TAPE)
		local wide = t.row.wide + u(18)
		size(t.back, wide, t.high)
		put(t.back, "BackgroundTransparency", if picked then 0.07 else 0.23)
		if t.at == "up" then place(t.back, -wide // 2, -t.out - t.high)
		elseif t.at == "down" then place(t.back, -wide // 2, t.out)
		elseif t.at == "left" then place(t.back, -t.out - wide, -t.high // 2)
		else place(t.back, t.out, -t.high // 2) end
	end
end

local function updateHelp(dt: number)
	clock.help = math.max(0, clock.help - dt)
	show(ui.help, clock.help > 0)
	if clock.help <= 0 then return end
	local see = 1 - math.ceil(math.min(1, clock.help / HELP_FADE) * 4) / 4 -- goes in four steps
	if ui.helpSee == see then return end
	ui.helpSee = see
	put(ui.helpBack, "BackgroundTransparency", 0.2 + 0.8 * see)
	for _, r in ui.helpRows do
		for _, cap in r.caps do put(cap, "ImageTransparency", see) end
		for _, w in r.words do put(w.image, "ImageTransparency", see) end
	end
end

-- ---- For main.client.luau
-- Once, with the PlayerGui.
function hud.start(playerGui: Instance)
	gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	build()
	gui.Parent = playerGui
	local cam, soon = Workspace.CurrentCamera, false
	if not cam then return end
	cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if soon then return end
		soon = true
		task.delay(0.15, function() -- once the window stops changing
			soon = false
			if math.floor(cam.ViewportSize.X) ~= W or math.floor(cam.ViewportSize.Y) ~= H then build() end
		end)
	end)
end

-- A match begins. side: who you play; who: { player = name, bot = name }.
function hud.begin(side_: string, who: { [string]: string })
	me, names = side_, who
	begun, firstShot, because = true, nil, "OPEN"
	for k in clock do (clock :: any)[k] = 0 end
	build() -- fresh bars and words
end

-- One event of the match.
function hud.handle(e, m, side_: string)
	me = side_
	local byMe, mine, t = e.by == me, e.id == me, e.type
	if t == "roundFight" then clock.go = 0.8 end
	if (t == "shot" or t == "punch") and mine or t == "grab" and byMe then firstShot = firstShot or m.time end
	local text, seconds = words.note(e, m, me, m.time - (firstShot or m.time))
	if text then noteText, clock.note = text, seconds or 1 end
	if t == "down" or t == "respawn" then firstShot = nil end
	if words.HITS[t] and byMe and not mine then
		hitKind, hitHead, clock.hit = t, e.headshot == true, if t == "shieldBreak" then 0.3 else 0.14
	elseif words.HITS[t] and mine and not e.blocked then -- a mark on the side it came from
		local p, o = m[me], m[words.other(me)]
		fromYaw, fromHealth, clock.from = math.atan2(-(o.pos.x - p.pos.x), -(o.pos.z - p.pos.z)), t == "healthHit", 0.9
	end
	because = words.because(e, me) or because
	if t == "counter" and byMe then saying, clock.said = if e.dive then "CAUGHT THEM DIVING" else "COUNTER", 0.7 end
end

-- Every frame. wheel: input.wheel.
function hud.update(dt: number, m, side_: string, wheel)
	if not begun or waiting then return end
	me = side_
	local them = words.other(me)
	local p, o, r = m[me], m[them], m.rounds
	local playing = r.mode == "match"
	clock.go -= dt
	updateSide(ui.sides[1], dt, p, names[me], r.wins[me])
	updateSide(ui.sides[2], dt, o, names[them], r.wins[them])
	write(ui.clock, if playing then words.clock(r) else "--")
	tint(ui.clock, if playing and r.left <= 10 and r.phase == "fight" then RED else TAPE)
	write(ui.round, if playing then `Round {r.round}` else "Practice")
	updateCall(dt, r)
	updateGun(p, r.phase == "done")
	updateMarks(dt, m, p, wheel ~= nil and wheel.on == true)
	updateBoxing(dt, p, o)
	updateGround(m, p)
	updateWheel(p, wheel)
	updateHelp(dt)
	-- Dark for a blink between rounds, so nobody sees them jump back to their corners.
	local dark = 0
	if r.phase == "over" and not r.champion then dark = 1 - (rounds.overTime(r) - r.t) / CUT
	elseif r.phase == "intro" and r.round > 1 then dark = 1 - r.t / CUT end
	put(ui.cut, "BackgroundTransparency", if playing then 1 - math.ceil(math.clamp(dark, 0, 1) * 4) / 4 else 1)
end

-- The match is left: nothing of it stays on the screen.
function hud.finish()
	begun = false
	show(game_, false)
end

-- Out of the way, while something else has the screen.
function hud.quiet(on: boolean)
	if begun and not waiting then show(game_, not on) end
end

-- A message on a dark screen, over everything. "\n" starts a new line; nil takes it away.
function hud.wait(text: string?)
	waiting = text
	show(wall, text ~= nil)
	show(game_, begun and text == nil)
	if not text then return end
	local lines = string.split(text, "\n")
	for i = 1, math.max(#lines, #ui.waits) do
		ui.waits[i] = ui.waits[i] or word(wall, W // 2, math.floor(H * 0.52) + (i - 1) * letters.ROWS * dots(3) * 2, dots(3), TAPE, "c", { most = math.floor(W * 0.9) })
		write(ui.waits[i], lines[i] or "")
	end
end

-- The list of keys: shown for 8 seconds, or taken away now.
function hud.help(shown: boolean)
	clock.help = if shown then HELP else 0
	show(ui.help, shown)
end

return hud
