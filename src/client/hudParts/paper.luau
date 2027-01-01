-- Boxes, pixel words, keys, pictures and buttons for the menus, the winner screen, the Tab screen and
-- the talk. The same look as hud.luau: whole screen pixels, and a new window size builds it all again.
local AssetService = game:GetService("AssetService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local letters = require(script.Parent.letters)
local pictures = require(script.Parent.picture)

local KEEP = 300 -- pictures kept, also the ones nobody shows right now
local PLAIN = Font.fromEnum(Enum.Font.BuilderSansExtraBold) -- for names with letters we never drew

local paper = {
	W = 1280, H = 720, S = 1, -- the window, and how much bigger than the web game's numbers
	-- The web game's colours.
	INK = 0x0d0c14, PANEL = 0x16141f, NIGHT = 0x211e2d, PLUM = 0x2f2b3d, TAPE = 0xf3edde, DIM = 0xb9b09b, GREY = 0x8f8674,
	MAT = 0xee9a06, GOLD = 0xffd877, LAMP = 0xf6a92f, RED = 0xe35339, BLOOD = 0xc42e27, TEAL = 0x3faab0,
}

-- A length of the web game on this screen.
function paper.u(n: number): number
	return math.floor(n * paper.S + 0.5)
end
-- How many screen pixels one letter pixel takes.
function paper.dots(n: number): number
	return math.max(1, math.floor(n * paper.S + 0.5))
end
-- The smallest letters that are still easy to read.
function paper.small(): number
	return if paper.H < 620 then paper.dots(1.5) else math.max(2, paper.dots(1.5))
end
-- Free of Roblox's own buttons at the top.
function paper.top(): number
	local inset = GuiService:GetGuiInset()
	return math.max(36, math.floor(inset.Y))
end

local colours: { [number]: Color3 } = {}
function paper.colour(hex: number): Color3
	if not colours[hex] then colours[hex] = Color3.fromRGB(bit32.rshift(hex, 16), bit32.band(bit32.rshift(hex, 8), 255), bit32.band(hex, 255)) end
	return colours[hex]
end
local colour = paper.colour

-- Only touches an Instance when a value really changed.
local last: { [any]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any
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
paper.put = put
function paper.place(o: any, x: number, y: number) put(o, "Position", UDim2.fromOffset(x, y)) end
function paper.size(o: any, w: number, h: number) put(o, "Size", UDim2.fromOffset(w, h)) end
function paper.show(o: any, on: boolean) put(o, "Visible", on) end
local place, size, show = paper.place, paper.size, paper.show

function paper.make(class: string, parent: Instance): any
	local o = Instance.new(class) :: any
	o.BorderSizePixel = 0
	o.BackgroundTransparency = 1
	o.Parent = parent
	return o
end
local make = paper.make

-- A solid box. see: how see-through, 0 to 1.
function paper.box(parent: Instance, x: number, y: number, w: number, h: number, hex: number, see: number?): any
	local o = make("Frame", parent)
	put(o, "BackgroundColor3", colour(hex))
	put(o, "BackgroundTransparency", see or 0)
	place(o, x, y)
	size(o, w, h)
	return o
end

-- A point to hang things on, to move or hide them together.
function paper.group(parent: Instance, x: number, y: number): any
	local o = make("Frame", parent)
	place(o, x, y)
	size(o, 0, 0)
	return o
end

-- ---- Pictures, painted once and kept
type Picture = { content: any, image: any, w: number, h: number, used: number }
local kept: { [string]: Picture } = {}
local count = 0
local hung: { [any]: Picture } = setmetatable({}, { __mode = "k" }) :: any -- which picture a label shows

-- Lets go of every picture nobody shows: after a big screen closes.
function paper.tidy()
	for k, p in kept do
		if p.used > 0 then continue end
		p.image:Destroy()
		kept[k] = nil
		count -= 1
	end
end

local function painted(key: string, paint: () -> letters.Art?): Picture?
	if kept[key] then return kept[key] end
	local art = paint()
	if not art then return nil end
	if count >= KEEP then paper.tidy() end
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(art.w, art.h) })
	if not image then return nil end -- no memory left for it
	image:WritePixelsBuffer(Vector2.zero, image.Size, art.data)
	kept[key] = { content = Content.fromObject(image), image = image, w = art.w, h = art.h, used = 0 }
	count += 1
	return kept[key]
end

local function hang(o: any, p: Picture)
	local old = hung[o]
	if old == p then return end
	if old then old.used -= 1 end
	p.used += 1
	hung[o] = p
	o.ImageContent = p.content
end

local function label(parent: Instance): any
	local o = make("ImageLabel", parent)
	o.ResampleMode = Enum.ResamplerMode.Pixelated
	o.ScaleType = Enum.ScaleType.Stretch
	return o
end

-- Takes away everything inside something, or the thing itself too.
function paper.clear(o: any, itself: boolean?)
	for _, c in o:GetDescendants() do
		local p = hung[c]
		if p then
			p.used -= 1
			hung[c] = nil
		end
	end
	if itself then o:Destroy() else o:ClearAllChildren() end
end

-- A picture at k screen pixels a dot. paint: gives the art the first time. nil without memory for it.
function paper.painting(parent: Instance, x: number, y: number, k: number, key: string, paint: () -> letters.Art?): any
	local p = painted(key, paint)
	if not p then return nil end
	local o = label(parent)
	hang(o, p)
	place(o, x, y)
	size(o, p.w * k, p.h * k)
	return o
end

-- One of pictureData.luau: a face, a gun, the logo. part: { x, y, w, h } of it.
function paper.picture(parent: Instance, x: number, y: number, k: number, name: string, part: { number }?): any
	local p = part or {}
	return paper.painting(parent, x, y, k, `{name}|{table.concat(p, ",")}`, function() return pictures.art(name, p[1], p[2], p[3], p[4]) end)
end

-- ---- Words
-- The letters our set lacks, as the nearest it has.
local function plainer(text: string): string
	return (string.gsub(string.gsub(text, "\u{2019}", "'"), "\u{2026}", "..."))
end

-- How wide a text is at px screen pixels a letter pixel.
function paper.wide(text: string, px: number): number
	local w = letters.width(plainer(text))
	return if w then w * px else math.floor((utf8.len(text) or #text) * letters.ROWS * px * 0.65)
end

-- A text. x, y: its top left, top middle or top right corner, by align "l", "c" or "r".
-- more: { bare = no shadow, big = shadow of half a letter pixel, most = smaller rather than wider than this }
function paper.word(parent: Instance, x: number, y: number, px: number, hex: number, text: string, align: string?, more: any?): any
	local w = { x = x, y = y, px = px, hex = hex, align = align or "l", parent = parent, wide = 0, text = nil } :: any
	for k, v in more or {} do w[k] = v end
	paper.write(w, text)
	return w
end

local function plain(w, text: string) -- with the letters Roblox has
	if not w.label then
		w.label = make("TextLabel", w.parent)
		w.label.FontFace = PLAIN
		w.label.TextTruncate = Enum.TextTruncate.AtEnd
		w.label.TextXAlignment = if w.align == "l" then Enum.TextXAlignment.Left elseif w.align == "r" then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center
		w.label.AnchorPoint = Vector2.new(if w.align == "l" then 0 elseif w.align == "r" then 1 else 0.5, 0)
	end
	local high = letters.ROWS * w.px
	put(w.label, "TextSize", math.min(100, math.floor(high * 1.25)))
	put(w.label, "TextColor3", colour(w.hex))
	put(w.label, "Text", text)
	w.wide = math.min(w.most or paper.W, paper.wide(text, w.px))
	size(w.label, w.most or math.floor(paper.W * 0.9), math.floor(high * 1.3))
	place(w.label, w.x, w.y - math.floor(high * 0.15))
end

function paper.write(w, given: string)
	local text = plainer(given)
	if w.text == text then return end
	w.text = text
	local wide = if text == "" then nil else letters.width(text)
	local k = if w.big then 2 else 1
	local art = if wide then painted(`word{k}{w.bare}{text}`, function() return letters.word(text, k, not w.bare) end) else nil
	if art and wide then
		local px = w.px
		while w.most and px > 1 and wide * px > w.most do px -= 1 end
		if w.big and px > 1 then px -= px % 2 end -- its dots are half letter pixels
		if not w.image then
			w.image = label(w.parent)
			put(w.image, "ImageColor3", colour(w.hex))
		end
		hang(w.image, art)
		size(w.image, math.floor(art.w * px / k), math.floor(art.h * px / k))
		w.wide = wide * px
		place(w.image, w.x - (if w.align == "l" then 0 elseif w.align == "r" then w.wide else w.wide // 2), w.y)
	elseif text == "" then
		w.wide = 0
	else
		plain(w, text)
	end
	if w.image then show(w.image, art ~= nil) end
	if w.label then show(w.label, text ~= "" and not art) end
end

function paper.tint(w, hex: number)
	if w.hex == hex then return end
	w.hex = hex
	if w.image then put(w.image, "ImageColor3", colour(hex)) end
	if w.label then put(w.label, "TextColor3", colour(hex)) end
end

-- A long text cut into rows of at most `most` screen pixels.
function paper.rows(text: string, px: number, most: number): { string }
	local rows, row = {}, ""
	for _, w in string.split(text, " ") do
		local longer = if row == "" then w else `{row} {w}`
		if row ~= "" and paper.wide(longer, px) > most then
			table.insert(rows, row)
			row = w
		else
			row = longer
		end
	end
	table.insert(rows, row)
	return rows
end

-- A long text in rows. Returns how high it became.
function paper.text(parent: Instance, x: number, y: number, px: number, hex: number, text: string, most: number, align: string?): number
	local line = (letters.ROWS + 4) * px
	local rows = paper.rows(text, px, most)
	for i, row in rows do paper.word(parent, x, y + (i - 1) * line, px, hex, row, align, { most = most }) end
	return #rows * line - 4 * px
end

-- A key, or the mouse ("click": its left button, "hold": its right one). Returns how wide it is.
function paper.key(parent: Instance, x: number, y: number, px: number, name: string, hot: boolean?): number
	paper.painting(parent, x, y, px, `key{hot == true}{name}`, function() return letters.key(name, hot == true) end)
	return letters.keyWidth(name) * px
end

-- ---- Buttons
-- look: { face, ink } and, with the mouse on it, { hot, hotInk }; see: how see-through its face is.
-- Gives back a table: `o` to hang things on, `add(word, hotHex)` for words that change colour with it,
-- `pick(on)` to keep it lit, `press()` to show a key press.
function paper.button(parent: Instance, x: number, y: number, w: number, h: number, look: any, click: () -> ()): any
	local b = { over = false, down = false, picked = false, words = {} } :: any
	local o = make("TextButton", parent)
	o.Text = ""
	o.AutoButtonColor = false
	o.Selectable = false -- the keyboard has its own keys here
	size(o, w, h)
	b.o = o
	local lift = paper.u(look.lift or 0)
	local function paint()
		local lit = b.over or b.picked or b.down
		put(o, "BackgroundColor3", colour(if lit then look.hot else look.face))
		put(o, "BackgroundTransparency", if lit then 0 else look.see or 0)
		place(o, x, y + (if b.down then math.max(2, paper.u(2)) elseif b.over then -lift else 0))
		for _, one in b.words do paper.tint(one.word, if lit then one.hot else one.cold) end
	end
	function b.add(one: any, hot: number?): any
		table.insert(b.words, { word = one, cold = one.hex, hot = hot or look.hotInk })
		paint()
		return one
	end
	function b.pick(on: boolean)
		b.picked = on
		paint()
	end
	function b.press()
		b.down = true
		paint()
		task.delay(0.1, function()
			b.down = false
			if o.Parent then paint() end
		end)
	end
	o.MouseEnter:Connect(function()
		b.over = true
		paint()
	end)
	o.MouseLeave:Connect(function()
		b.over, b.down = false, false
		paint()
	end)
	o.MouseButton1Down:Connect(function()
		b.down = true
		paint()
	end)
	o.MouseButton1Up:Connect(function()
		b.down = false
		paint()
	end)
	o.Activated:Connect(click)
	paint()
	return b
end

-- The size of letter pixel at which all of these fit: words side by side should be equally big.
function paper.fit(texts: { string }, px: number, most: number): number
	while px > 1 do
		local good = true
		for _, t in texts do good = good and paper.wide(t, px) <= most end
		if good then break end
		px -= 1
	end
	return px
end

-- The key on a button is a little smaller than its word, but never too small to read.
local function capOf(px: number): number
	return if px > 2 then px - 1 else px
end

-- How wide and high a button with one word and a key gets.
function paper.buttonSize(text: string, key: string?, px: number): (number, number)
	local cap = if key then letters.keyWidth(key) * capOf(px) + 4 * px else 0
	return paper.wide(text, px) + cap + 10 * px, (letters.ROWS + 10) * px
end

-- A button with one word, and the key that does the same. look.px: size of the letters. Returns it and its width.
function paper.wordButton(parent: Instance, x: number, y: number, text: string, key: string?, look: any, click: () -> (), least: number?): (any, number)
	local px = look.px or paper.dots(3)
	local small = capOf(px)
	local own, high = paper.buttonSize(text, key, px)
	local wide = math.max(least or 0, own)
	local b = paper.button(parent, x, y, wide, high, look, click)
	local from = (wide - own) // 2 + 5 * px
	if key then
		paper.key(b.o, from, (high - letters.KEY * small) // 2, small, key)
		from += letters.keyWidth(key) * small + 4 * px
	end
	b.add(paper.word(b.o, from, 5 * px, px, look.ink, text, "l", { bare = true }))
	return b, wide
end

-- ---- Screens
-- A whole screen of its own. build(root) draws it; it is called again for a new window size, and by s.again().
-- s.open(on) shows or hides it; a hidden screen holds nothing.
local screens = {}

local function measure()
	local cam = Workspace.CurrentCamera
	local view = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	paper.W, paper.H = math.max(320, math.floor(view.X)), math.max(240, math.floor(view.Y))
	paper.S = math.clamp(math.min(paper.H / 800, paper.W / 1280), 0.5, 4)
end

local watching = false
local function watch()
	local cam = Workspace.CurrentCamera
	if watching or not cam then return end
	watching = true
	local soon = false
	cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if soon then return end
		soon = true
		task.delay(0.15, function() -- once the window stops changing
			soon = false
			local w, h = paper.W, paper.H
			measure()
			if paper.W == w and paper.H == h then return end
			for _, s in screens do
				if s.shown then s.again() end
			end
		end)
	end)
end

function paper.screen(playerGui: Instance, name: string, order: number, build: (any) -> ()): any
	measure()
	watch()
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	local s = { gui = gui, shown = false, root = nil } :: any
	function s.again()
		if s.root then paper.clear(s.root, true) end
		s.root = paper.group(gui, 0, 0)
		build(s.root)
	end
	function s.open(on: boolean)
		if s.shown == on then return end
		s.shown = on
		gui.Enabled = on
		if on then
			s.again()
		elseif s.root then
			paper.clear(s.root, true)
			s.root = nil
			paper.tidy()
		end
	end
	gui.Parent = playerGui
	table.insert(screens, s)
	return s
end

-- Lands from a little above, in four hard steps.
function paper.land(o: any, x: number, y: number)
	task.spawn(function()
		for i = 3, 0, -1 do
			if not o.Parent then return end
			place(o, x, y - paper.u(8) * i)
			task.wait(0.04)
		end
	end)
end

-- Where a place in studs is on the screen: x and y in pixels from the middle as -1 to 1, up is 1,
-- and how far in front of the camera it is (under 0: behind).
function paper.project(camera: Camera, at: Vector3): (number, number, number)
	local p = camera.CFrame:PointToObjectSpace(at)
	local view = camera.ViewportSize
	local high = math.tan(math.rad(camera.FieldOfView) / 2)
	local far = math.max(0.01, math.abs(p.Z))
	return p.X / (far * high * (view.X / math.max(1, view.Y))), p.Y / (far * high), -p.Z
end

return paper
