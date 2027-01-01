-- Small pictures kept as text in pictureData.luau, and a few painted here. No Roblox in here.
local data = require("./pictureData") :: any
local letters = require("./letters")

local SIGNS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local INK, GOLD = 0x0d0c14, 0xffd166
local picture = {}

function picture.has(name: string): boolean
	return data[name] ~= nil
end

-- One of the kept pictures, or a part of it: x, y from 0, width, height.
function picture.art(name: string, x: number?, y: number?, w: number?, h: number?): letters.Art?
	local p = data[name]
	if not p then return nil end
	local left, top = x or 0, y or 0
	local art = letters.blank(w or p.w - left, h or p.h - top)
	local pixels = {}
	for i, hex in p.colours do
		local r, g, b = bit32.rshift(hex, 16), bit32.band(bit32.rshift(hex, 8), 255), bit32.band(hex, 255)
		pixels[string.byte(SIGNS, i)] = bit32.bor(r, bit32.lshift(g, 8), bit32.lshift(b, 16), 0xff000000)
	end
	for j = 0, math.min(art.h, p.h - top) - 1 do
		for i = 0, math.min(art.w, p.w - left) - 1 do
			local v = pixels[string.byte(p.pixels, (top + j) * p.w + left + i + 1)]
			if v then buffer.writeu32(art.data, (j * art.w + i) * 4, v) end
		end
	end
	return art
end

-- The tail of a speech bubble, in steps. edge: the colour of whose it is.
function picture.tail(edge: number): letters.Art
	local art = letters.blank(14, 10)
	letters.fill(art, INK, 0, 0, 14, 4)
	for i = 1, 3 do letters.fill(art, INK, i * 2, 2 + i * 2, 14 - i * 4, 2) end
	letters.fill(art, edge, 2, 0, 10, 2)
	letters.fill(art, edge, 4, 2, 6, 2)
	letters.fill(art, edge, 6, 4, 2, 2)
	return art
end

-- An arrow pointing up, with an ink edge.
function picture.arrow(): letters.Art
	local art = letters.blank(13, 9)
	for j = 0, 8 do letters.fill(art, INK, 6 - math.min(6, j), j, 1 + 2 * math.min(6, j), 1) end
	for j = 0, 5 do letters.fill(art, GOLD, 6 - math.min(4, j), j + 2, 1 + 2 * math.min(4, j), 1) end
	return art
end

return picture
