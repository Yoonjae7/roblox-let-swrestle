-- The web game's own pixel letters, keys and mouse, painted into buffers of red, green, blue, see-through.
-- No Roblox in here: hud.luau turns what comes out into pictures, tests/hud.test.luau looks at it directly.
local letters = { ROWS = 9, KEY = 15 } -- how high a letter and a key are, in their own pixels

local INK = 0x0d0c14
local TAPE = { 0x8f8674, 0xb9b09b, 0xdcd4c0, 0xf3edde }
local RED, TEAL = 0xc42e27, 0x3faab0
local QUIET, HOT = { 0xf3edde, 0xdcd4c0, 0x8f8674 }, { 0xffd877, 0xf6a92f, 0x9a4a12 } -- a key's top edge, face and foot

local G = {
	A = ".####.|######|##..##|##..##|######|######|##..##|##..##|##..##",
	B = "#####.|######|##..##|#####.|#####.|##..##|##..##|######|#####.",
	C = ".####.|######|##..##|##....|##....|##....|##..##|######|.####.",
	D = "#####.|######|##..##|##..##|##..##|##..##|##..##|######|#####.",
	E = "#####|#####|##...|####.|####.|##...|##...|#####|#####",
	F = "#####|#####|##...|####.|####.|##...|##...|##...|##...",
	G = ".####.|######|##..##|##....|##.###|##.###|##..##|######|.####.",
	H = "##..##|##..##|##..##|######|######|##..##|##..##|##..##|##..##",
	I = "##|##|##|##|##|##|##|##|##",
	J = "...##|...##|...##|...##|...##|...##|##.##|#####|.###.",
	K = "##..##|##..##|##.##.|####..|####..|##.##.|##..##|##..##|##..##",
	L = "##...|##...|##...|##...|##...|##...|##...|#####|#####",
	M = "##...##|###.###|#######|#######|##.#.##|##...##|##...##|##...##|##...##",
	N = "##..##|###.##|###.##|######|######|##.###|##.###|##..##|##..##",
	O = ".####.|######|##..##|##..##|##..##|##..##|##..##|######|.####.",
	P = "#####.|######|##..##|##..##|######|#####.|##....|##....|##....",
	Q = ".####.|######|##..##|##..##|##..##|##..##|##.###|######|.#####",
	R = "#####.|######|##..##|##..##|#####.|#####.|##.##.|##..##|##..##",
	S = ".####.|######|##..##|###...|.####.|...###|##..##|######|.####.",
	T = "######|######|..##..|..##..|..##..|..##..|..##..|..##..|..##..",
	U = "##..##|##..##|##..##|##..##|##..##|##..##|##..##|######|.####.",
	V = "##..##|##..##|##..##|##..##|##..##|##..##|.####.|.####.|..##..",
	W = "##...##|##...##|##...##|##...##|##.#.##|#######|#######|###.###|##...##",
	X = "##..##|##..##|.####.|.####.|..##..|.####.|.####.|##..##|##..##",
	Y = "##..##|##..##|##..##|.####.|.####.|..##..|..##..|..##..|..##..",
	Z = "######|######|...##.|...##.|..##..|.##...|.##...|######|######",
	["0"] = ".####.|######|##..##|##..##|##..##|##..##|##..##|######|.####.",
	["1"] = ".###|####|..##|..##|..##|..##|..##|..##|..##",
	["2"] = ".####.|######|##..##|...###|..###.|.###..|###...|######|######",
	["3"] = ".####.|######|##..##|...##.|..###.|....##|##..##|######|.####.",
	["4"] = "...###|..####|.##.##|##..##|##..##|######|######|....##|....##",
	["5"] = "######|######|##....|#####.|######|....##|##..##|######|.####.",
	["6"] = ".####.|######|##....|#####.|######|##..##|##..##|######|.####.",
	["7"] = "######|######|....##|...##.|...##.|..##..|..##..|.##...|.##...",
	["8"] = ".####.|######|##..##|.####.|.####.|##..##|##..##|######|.####.",
	["9"] = ".####.|######|##..##|##..##|######|.#####|....##|######|.####.",
	["!"] = "##|##|##|##|##|##|..|##|##",
	["?"] = ".####.|######|##..##|...###|..###.|..##..|......|..##..|..##..",
	["."] = "..|..|..|..|..|..|..|##|##",
	[","] = "..|..|..|..|..|..|##|##|#.",
	[":"] = "..|..|##|##|..|..|##|##|..",
	["-"] = "....|....|....|####|####|....|....|....|....",
	["_"] = ".....|.....|.....|.....|.....|.....|.....|#####|#####", -- not in the web game: Roblox names have it
	["+"] = "......|..##..|..##..|######|######|..##..|..##..|......|......",
	["'"] = "##|##|#.|..|..|..|..|..|..",
	["/"] = "...##|...##|...##|..##.|..##.|.##..|.##..|##...|##...",
	["%"] = "##..##|##..##|...##.|...##.|..##..|.##...|.##...|##..##|##..##",
	[" "] = "...|...|...|...|...|...|...|...|...",
	["·"] = "..|..|..|##|##|..|..|..|..",
	["<"] = "..##|.###|###.|##..|##..|###.|.###|..##|....",
	[">"] = "##..|###.|.###|..##|..##|.###|###.|##..|....",
}
local glyphs: { [string]: { string } } = {}
for ch, rows in G do glyphs[ch] = string.split(rows, "|") end

export type Art = { w: number, h: number, data: buffer }

function letters.blank(w: number, h: number): Art
	return { w = w, h = h, data = buffer.create(w * h * 4) } -- all see-through
end

-- A filled box. see: 0 to 255, 255 is solid.
function letters.fill(art: Art, hex: number, x: number, y: number, w: number, h: number, see: number?)
	local r, g, b = bit32.rshift(hex, 16), bit32.band(bit32.rshift(hex, 8), 255), bit32.band(hex, 255)
	local pixel = bit32.bor(r, bit32.lshift(g, 8), bit32.lshift(b, 16), bit32.lshift(see or 255, 24))
	for j = math.max(0, y), math.min(art.h, y + h) - 1 do
		for i = math.max(0, x), math.min(art.w, x + w) - 1 do buffer.writeu32(art.data, (j * art.w + i) * 4, pixel) end
	end
end
local fill = letters.fill

-- The glyphs of a text, or nil if one of its letters was never drawn.
local function spell(text: string): { { string } }?
	local list = {}
	if not utf8.len(text) then return nil end
	for _, code in utf8.codes(string.upper(text)) do
		local rows = glyphs[utf8.char(code)]
		if not rows then return nil end
		table.insert(list, rows)
	end
	return list
end

-- How wide a text is in letter pixels, or nil if a letter is missing.
function letters.width(text: string): number?
	local list, x = spell(text), 0
	if not list then return nil end
	for _, rows in list do x += #rows[1] + 1 end
	return math.max(1, x - 1)
end

local function letter(art: Art, list, x: number, y: number, k: number, hex: number)
	for _, rows in list do
		for j, row in rows do
			for i = 1, #row do
				if string.byte(row, i) == 35 then fill(art, hex, x + (i - 1) * k, y + (j - 1) * k, k, k) end
			end
		end
		x += (#rows[1] + 1) * k
	end
end

-- A text in white, to be coloured when shown, with an ink shadow to the lower right.
-- k: dots for one letter pixel. The shadow is one dot, so with k = 2 it is half a letter pixel.
function letters.word(text: string, k: number, shadow: boolean): Art?
	local list, wide = spell(text), letters.width(text)
	if not list or not wide then return nil end
	local more = if shadow then 1 else 0
	local art = letters.blank(wide * k + more, letters.ROWS * k + more)
	if shadow then letter(art, list, 1, 1, k, INK) end
	letter(art, list, 0, 0, k, 0xffffff)
	return art
end

-- The mouse, 11 by 13, with one button lit.
local function mouse(art: Art, x: number, y: number, right: boolean)
	for _, b in { { INK, 2, 0, 7, 13 }, { INK, 1, 1, 9, 11 }, { INK, 0, 2, 11, 9 }, { TAPE[4], 1, 6, 9, 5 }, { TAPE[4], 2, 11, 7, 1 } } do
		fill(art, b[1], x + b[2], y + b[3], b[4], b[5])
	end
	local l, r = if right then TAPE[2] else RED, if right then RED else TAPE[2]
	fill(art, l, x + 2, y + 1, 3, 1)
	fill(art, l, x + 1, y + 2, 4, 3)
	fill(art, r, x + 6, y + 1, 3, 1)
	fill(art, r, x + 6, y + 2, 4, 3)
end

local MICE = { click = false, hold = true } -- names that are a mouse button, and whether it's the right one

function letters.keyWidth(name: string): number
	return math.max(letters.KEY, (if MICE[name] ~= nil then 11 else letters.width(name) or 1) + 8)
end

-- A key: light top, thick shaded foot, corners cut by a pixel. hot: the one to press now.
function letters.key(name: string, hot: boolean): Art
	local wide, high = letters.keyWidth(name), letters.KEY
	local art, c = letters.blank(wide, high), if hot then HOT else QUIET
	fill(art, c[2], 0, 1, wide, high - 2)
	fill(art, c[1], 1, 0, wide - 2, 1)
	fill(art, c[3], 0, high - 3, wide, 2)
	fill(art, c[3], 1, high - 1, wide - 2, 1)
	if MICE[name] ~= nil then
		mouse(art, math.floor((wide - 11) / 2), 0, MICE[name])
	else
		local list = spell(name)
		if list then letter(art, list, math.floor((wide - (letters.width(name) or 1)) / 2), 2, 1, INK) end
	end
	return art
end

-- The mark round the crosshair on the side a hit came from: 18 by 4, with an ink edge.
function letters.arc(health: boolean): Art
	local art = letters.blank(20, 6)
	local bars = { { 4, 0, 10 }, { 1, 1, 16 }, { 0, 2, 5 }, { 13, 2, 5 }, { 0, 3, 2 }, { 16, 3, 2 } }
	for _, b in bars do fill(art, INK, b[1], b[2], b[3] + 2, 3) end
	for _, b in bars do fill(art, if health then 0xe35339 else TEAL, b[1] + 1, b[2] + 1, b[3], 1) end
	return art
end

return letters
