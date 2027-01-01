-- The pictures of the wheel: a quarter of a ring with two little figures in it. No Roblox in here.
local letters = require("./letters")

local fill = letters.fill
local SIZE, INNER, OUTER, GAP = 104, 32, 50, 2
local MID = SIZE / 2
local INK, INK2 = 0x0d0c14, 0x16141f
local TAPE, BLOOD, SODIUM = { 0x8f8674, 0xf3edde }, { 0x66131b, 0xc42e27, 0xe35339 }, { 0xd97a16, 0xffd877 }

local wheelArt = { SIZE = SIZE, OUTER = OUTER }

-- Where each quarter sits in the whole picture: x, y, width, height.
wheelArt.BOX = { up = { 16, 2, 72, 28 }, down = { 16, 74, 72, 28 }, left = { 2, 16, 28, 72 }, right = { 74, 16, 28, 72 } }
local WAY = { up = { 0, -1 }, right = { 1, 0 }, down = { 0, 1 }, left = { -1, 0 } }

-- Lines from x, y to x, y. First the one doing it and their head, then the other one and theirs.
local FIGURE = {
	suplex = { { { 4, 13, 4, 9 }, { 4, 9, 7, 6 }, { 7, 6, 10, 4 }, { 8, 13, 5, 9 } }, { 10, 6 }, { { 9, 2, 13, 3 }, { 13, 3, 16, 7 }, { 16, 7, 18, 6 } }, { 7, 2 } },
	uchi = { { { 8, 13, 9, 8 }, { 9, 8, 4, 6 }, { 9, 8, 14, 5 }, { 14, 5, 17, 2 } }, { 2, 7 }, { { 5, 3, 11, 3 }, { 11, 3, 14, 1 } }, { 3, 3 } },
	osoto = { { { 5, 13, 6, 8 }, { 6, 8, 8, 4 }, { 6, 8, 10, 11 }, { 8, 5, 12, 6 } }, { 8, 2 }, { { 13, 9, 16, 5 }, { 13, 9, 9, 13 }, { 13, 9, 13, 13 } }, { 17, 3 } },
	superman = { { { 1, 9, 5, 7 }, { 2, 13, 6, 8 }, { 6, 7, 10, 5 }, { 10, 4, 16, 3 } }, { 11, 2 }, { { 18, 5, 18, 9 }, { 18, 9, 17, 13 } }, { 18, 3 } },
	backfist = { { { 5, 13, 6, 8 }, { 9, 13, 6, 8 }, { 6, 8, 6, 4 }, { 6, 5, 14, 4 } }, { 6, 2 }, { { 17, 5, 17, 9 }, { 17, 9, 16, 13 }, { 17, 9, 19, 13 } }, { 17, 3 } },
	flyknee = { { { 2, 13, 6, 9 }, { 6, 9, 7, 4 }, { 6, 9, 12, 6 }, { 12, 6, 11, 10 }, { 7, 5, 10, 4 } }, { 8, 2 }, { { 17, 6, 16, 9 }, { 16, 9, 16, 13 } }, { 16, 4 } },
	backkick = { { { 7, 13, 7, 8 }, { 7, 8, 3, 5 }, { 7, 8, 14, 6 }, { 14, 5, 14, 7 }, { 3, 6, 5, 8 } }, { 2, 3 }, { { 18, 4, 17, 8 }, { 17, 8, 18, 13 } }, { 18, 2 } },
	seoi = { { { 7, 13, 9, 9 }, { 9, 9, 5, 6 }, { 11, 13, 9, 9 } }, { 3, 7 }, { { 5, 3, 10, 4 }, { 10, 4, 13, 1 }, { 10, 4, 14, 4 } }, { 3, 3 } },
}

local function round(x: number): number
	return math.floor(x + 0.5)
end

local function sideOf(dx: number, dy: number): string
	if math.abs(dx) > math.abs(dy) then return if dx > 0 then "right" else "left" end
	return if dy > 0 then "down" else "up"
end

-- One quarter. lit: the one picked; weak: no breath for it.
function wheelArt.piece(name: string, side: string, lit: boolean, weak: boolean): letters.Art
	local box = wheelArt.BOX[side]
	local left, top = box[1], box[2]
	local art = letters.blank(box[3], box[4])
	for y = top, top + box[4] - 1 do
		for x = left, left + box[3] - 1 do
			local dx, dy = x + 0.5 - MID, y + 0.5 - MID
			local r, apart = math.sqrt(dx * dx + dy * dy), math.abs(math.abs(dx) - math.abs(dy))
			if r < INNER or r > OUTER or apart < GAP or sideOf(dx, dy) ~= side then continue end
			local edge = r > OUTER - 1.5 or r < INNER + 1.5 or apart < GAP + 1.5
			if not lit then
				fill(art, if edge then INK2 else INK, x - left, y - top, 1, 1, if edge then 230 else 192)
			elseif weak then
				fill(art, if edge then BLOOD[2] else BLOOD[1], x - left, y - top, 1, 1)
			else
				fill(art, if edge then SODIUM[2] else SODIUM[1], x - left, y - top, 1, 1)
			end
		end
	end
	local way, mid, figure = WAY[side], (INNER + OUTER) / 2, FIGURE[name]
	if not figure then return art end
	local x0, y0 = round(MID + way[1] * mid - 9.5) - left, round(MID + way[2] * mid - 7.5) - top
	local function body(hex: number, lines, head)
		for _, l in lines do
			local n = math.max(math.abs(l[3] - l[1]), math.abs(l[4] - l[2]))
			for i = 0, n do fill(art, hex, x0 + round(l[1] + (l[3] - l[1]) * i / n), y0 + round(l[2] + (l[4] - l[2]) * i / n), 2, 1) end
		end
		fill(art, hex, x0 + head[1] - 1, y0 + head[2] - 1, 3, 3)
	end
	body(if lit then (if weak then INK else BLOOD[1]) elseif weak then BLOOD[1] else BLOOD[2], figure[3], figure[4])
	body(if lit then INK elseif weak then TAPE[1] else TAPE[2], figure[1], figure[2])
	return art
end

return wheelArt
