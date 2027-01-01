-- Everything that flies, flashes or leaves a mark in the world, all in square pixels.
-- A fixed set of pieces is made once and used again and again, so a fight never makes a new one.
-- The rules give places in metres, Roblox draws in studs: converted where a piece is put down.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local STUDS = require(Shared.units).STUDS
local arena = require(Shared.sim.world.arena)
local collision = require(Shared.sim.world.collision)
local measure = require(Shared.sim.fighter.measure)
local gunSpec = require(Shared.sim.combat.gunSpec)

-- Ramps of the web game's palette, dark to light.
local R = {
	ink = { 0x0d0c14, 0x16141f },
	concrete = { 0x34333a, 0x4a4950, 0x63615f, 0x807c74, 0x9f998c, 0xbdb6a4 },
	brick = { 0x371a1e, 0x552629, 0x763733, 0x95493d, 0xb0604a },
	steel = { 0x1c1f27, 0x323743, 0x4e5663, 0x737d89, 0x9ea8b0, 0xcfd6d8 },
	wood = { 0x35211b, 0x573524, 0x7b4d2e, 0x9f6b3e, 0xc18d55 },
	canvas = { 0x4a4237, 0x6e6350, 0x94866c, 0xb8a98a, 0xd8cbab },
	tape = { 0x8f8674, 0xb9b09b, 0xdcd4c0, 0xf3edde },
	blood = { 0x3c0d14, 0x66131b, 0x961d20, 0xc42e27, 0xe35339 },
	sodium = { 0x5c2a10, 0x9a4a12, 0xd97a16, 0xf6a92f, 0xffd877 },
	cold = { 0x10283a, 0x174a5e, 0x1f7685, 0x3faab0, 0x93dcd4 },
}
local WHITE = 0xffffff

-- Try these in Studio.
local LIT = 0.72 -- dust, blood and chips don't shine: how much darker than their paint they are
local HOLE = 0.6 -- the same for bullet holes
local LIGHT = 5 -- how bright the blast lights up the place

local BITS, FLASHES, DUSTS, RINGS, TRACERS, BLASTS, HOLES = 96, 14, 18, 2, 16, 4, 48 -- 154 that move; enough for two fast guns at once, and the holes, which don't
local PIXEL = 1 / 32 -- one pixel of the world, in metres
local P = PIXEL / 2 -- pieces are measured in half their width
local THIN = 0.05 -- studs: the thinnest a part should be
local AWAY = CFrame.new(0, 3000, 0) -- where pieces wait
local LONG, JOIN = 2.4, 9 -- metres: a streak's length, and where it meets the bullet's true path
local PUSH = 0.12 -- metres nearer to the camera, so a burst on a fist isn't lost inside it
local GLASS, SWEAT = { R.cold[4], R.cold[5], WHITE }, { R.tape[4], R.cold[5], R.tape[3] }

local effects = {}

local function rand(a: number): number
	return (math.random() - 0.5) * 2 * a
end
local function mixed(hex: number, k: number): Color3
	return Color3.fromRGB(math.floor(bit32.rshift(hex, 16) * k + 0.5), math.floor(bit32.band(bit32.rshift(hex, 8), 255) * k + 0.5), math.floor(bit32.band(hex, 255) * k + 0.5))
end
-- The same few colours come back all the time.
local shades: { [number]: { [number]: Color3 } } = {}
local function colour(hex: number, k: number): Color3
	local of = shades[k]
	if not of then
		of = {}
		shades[k] = of
	end
	of[hex] = of[hex] or mixed(hex, k)
	return of[hex]
end

-- ---- Painting. Like the web game's pictures, row 0 is the lowest, so they are written upside down.
local function makeRandom(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 16807) % 2147483647
		return s / 2147483647
	end
end

local function canvas(w: number, h: number): (buffer, (number, number, number) -> ())
	local data = buffer.create(w * h * 4)
	return data, function(x: number, y: number, hex: number)
		if x < 0 or y < 0 or x >= w or y >= h then return end
		buffer.writeu32(data, ((h - 1 - y) * w + x) * 4, bit32.bor(bit32.rshift(hex, 16), bit32.band(hex, 0xff00), bit32.lshift(bit32.band(hex, 255), 16), 0xff000000))
	end
end

local function content(data: buffer, w: number, h: number): any
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
	if not image then
		warn("No room for the pictures of the effects")
		return nil
	end
	image:WritePixelsBuffer(Vector2.zero, image.Size, data)
	return Content.fromObject(image)
end

-- Short films that play once: 8 by 8 pictures of 32 pixels, one film in each row, in three greys.
local CELL, CELLS, TURN = 32, 8, math.pi * 2
local FILMS = {
	star = { row = 0, frames = 4 }, guard = { row = 1, frames = 4 }, puff = { row = 2, frames = 6 }, ring = { row = 3, frames = 6 },
	spark = { row = 4, frames = 3 }, cross = { row = 5, frames = 4 }, wave = { row = 6, frames = 5 },
}
local L1, L2, L3 = WHITE, 0xb8b8b8, 0x787878

-- Each gets the picture's number, the place from the middle, and 64 random numbers; gives a grey or nil.
local DRAW: { [string]: (number, number, number, number, number, { number }) -> number? } = {
	-- A blow landing: a solid spiky star, then only its points, flying apart.
	star = function(f, _, _, r, a, mem)
		local k = ((a + 0.2) % TURN) / TURN * 9
		local i = math.floor(k)
		local off, long = math.abs(k - i - 0.5) * 2, ({ 10, 15, 15.5, 15.5 })[f] * (0.6 + 0.4 * mem[i % 9 + 1])
		local edge = long * (1 - off * ({ 0.55, 0.7, 0.85, 0.95 })[f])
		if r > edge or r < ({ 0, 4, 9, 12.5 })[f] then return nil end
		return if r < edge * ({ 0.7, 0.62, 0.4, 0 })[f] then L1 elseif r < edge * 0.9 then L2 else L3
	end,
	-- Stopped by the arms: a hard square bracket that jumps outward.
	guard = function(f, x, y)
		local d, at, thick = math.max(math.abs(x), math.abs(y)), ({ 6, 9, 12, 14 })[f], ({ 3, 3, 2, 1 })[f]
		local corner = math.min(math.abs(x), math.abs(y)) > at * ({ 0.3, 0.5, 0.65, 0.8 })[f]
		if d >= at or d < at - thick or not corner then return nil end
		return if d > at - 1.1 then L2 else L1
	end,
	-- Dust: round lumps that swell, break up into dots, and are gone.
	puff = function(f, x, y, _, _, mem)
		local depth = -9
		for i = 1, 6 do
			local t, out = mem[i] * TURN, (2 + (f - 1) * 1.3) * (0.4 + mem[i + 8])
			local wide = ({ 4, 6, 7, 6.5, 5.5, 4 })[f] * (0.6 + mem[i + 16] * 0.5)
			depth = math.max(depth, wide - math.sqrt((x - math.cos(t) * out) ^ 2 + (y - math.sin(t) * out * 0.8) ^ 2))
		end
		if depth < 0 then return nil end
		local px, py, holes = math.floor(x + 16), math.floor(y + 16), ({ 0, 0, 1, 2, 2, 3 })[f]
		local odd = (px + py) % 2 == 1
		if (holes == 1 and depth < 2 and odd) or (holes == 2 and odd) or (holes == 3 and (px % 2 == 1 or py % 2 == 1)) then return nil end
		return if y > 1 and depth > 1.2 then L1 elseif y > -4 then L2 else L3
	end,
	-- Dust pushed out along the floor by a body.
	ring = function(f, x, y, r, a, mem)
		local bump = mem[math.floor((a % TURN) / TURN * 18) + 1] * 2.2
		local at, thick = ({ 5, 8.5, 11, 12.8, 13.8, 14.4 })[f] - bump * 0.6, ({ 4.5, 4.5, 4, 3, 2.2, 1.6 })[f] + bump
		local px, py = math.floor(x + 16), math.floor(y + 16)
		if r > at + 1 or r < at - thick or (f > 3 and (px + py) % 2 == 1) or (f > 5 and px % 2 == 1) then return nil end
		return if r > at - thick * 0.45 then L1 else L2
	end,
	spark = function(f, x, y, r)
		local lean, far = math.min(math.abs(x), math.abs(y)), math.max(math.abs(x), math.abs(y))
		if far >= ({ 7, 10, 12 })[f] or far <= ({ 0, 3, 8 })[f] or lean >= ({ 2.6, 1.6, 0.6 })[f] * (1 - far / 14) + 0.5 then return nil end
		return if r < 5 then L1 else L2
	end,
	-- A parry: a thin four-pointed glint, wider than it is tall.
	cross = function(f, x, y)
		local p, q = math.abs(x), math.abs(y) * 1.35
		local far, lean, long = math.max(p, q), math.min(p, q), ({ 9, 15.5, 15.5, 15.5 })[f]
		if far >= long or far < ({ 0, 0, 5, 11 })[f] then return nil end
		local wide = ({ 4.5, 3.6, 1.6, 0.8 })[f] * (1 - far / long) ^ 1.6 + 0.6
		if lean >= wide then return nil end
		return if lean < wide * 0.5 or lean < 0.8 then L1 else L2
	end,
	-- A thin broken ring, running outward: a shield letting go.
	wave = function(f, _, _, r, a, mem)
		local at, gap = ({ 5, 9, 12, 14, 15.3 })[f], mem[math.floor((a % TURN) / TURN * 14) + 1] < ({ 0.1, 0.25, 0.4, 0.6, 0.75 })[f]
		if gap or r >= at or r <= at - ({ 2.4, 2, 1.6, 1.1, 1.1 })[f] then return nil end
		return if r > at - 1 then L2 else L1
	end,
}

local function paintFilms(): any
	local side = CELL * CELLS
	local data, put = canvas(side, side)
	local rnd = makeRandom(5)
	for _, name in { "star", "guard", "puff", "ring", "spark", "cross", "wave" } do
		local film, mem = FILMS[name], table.create(64)
		for i = 1, 64 do mem[i] = rnd() end
		for f = 1, film.frames do
			for y = 0, CELL - 1 do
				for x = 0, CELL - 1 do
					local dx, dy = x - 15.5, y - 15.5
					local tone = DRAW[name](f, dx, dy, math.sqrt(dx * dx + dy * dy), math.atan2(dy, dx), mem)
					if tone then put((f - 1) * CELL + x, film.row * CELL + y, tone) end
				end
			end
		end
	end
	return content(data, side, side)
end

-- What flies off a wall, and which hole it leaves. ring: the broken edge, dark to light.
local STONE = { hole = 0, chips = { R.concrete[3], R.concrete[5], R.concrete[6] }, puff = R.concrete[5], ring = { R.concrete[1], R.concrete[4], R.concrete[6] } }
local KIND: { [string]: any } = {
	concrete = STONE,
	plaster = { hole = 0, chips = { 0x86b0ac, R.concrete[5], 0x6c9590 }, puff = 0x9dbab4, ring = STONE.ring },
	brick = { hole = 1, chips = { R.brick[2], R.brick[4], R.brick[5] }, puff = R.brick[4], ring = { R.brick[1], R.brick[4], R.brick[5] } },
	metal = { hole = 2, chips = { R.steel[4], R.steel[5] }, sparks = true, ring = { R.ink[2], R.steel[5], R.steel[6] } },
	wood = { hole = 3, chips = { R.wood[3], R.wood[4], R.wood[5] }, splinters = true, puff = R.wood[4], ring = { R.wood[1], R.wood[5], R.wood[5] } },
	canvas = { hole = 4, chips = { R.canvas[3], R.canvas[4], R.canvas[5] }, puff = R.canvas[4], ring = { R.canvas[1], R.canvas[3], R.canvas[2] } },
	asphalt = { hole = 5, chips = { R.steel[2], R.steel[3], R.concrete[2] }, puff = R.concrete[3], ring = { R.ink[1], R.steel[3], R.concrete[4] } },
	mud = { chips = { R.wood[1], R.wood[2], R.brick[1] }, puff = R.wood[2], heavy = true },
}
local SPOT, VARIANTS, SPOTS = 16, 4, 6 -- holes: 16 pixels wide, 4 shapes of each of the 6

local function paintHoles(): any
	local data, put = canvas(SPOT * VARIANTS, SPOT * SPOTS)
	local rnd = makeRandom(9)
	for _, name in { "concrete", "brick", "asphalt", "metal", "wood", "canvas" } do
		local hole, dark, edge, light = KIND[name].hole, KIND[name].ring[1], KIND[name].ring[2], KIND[name].ring[3]
		for v = 0, VARIANTS - 1 do
			local function at(x: number, y: number, hex: number)
				if x >= -8 and x < 8 and y >= -8 and y < 8 then put(v * SPOT + 8 + x, hole * SPOT + 8 + y, hex) end
			end
			local wide = ({ 2.6, 2.4, 1.5, 1.4, 1.1, 2.3 })[hole + 1] + rnd() * 0.6
			for y = -5, 4 do -- the broken edge, lit from above, then the hole itself
				for x = -5, 4 do
					local r = math.sqrt((x + 0.5) ^ 2 + (y + 0.5) ^ 2) + (rnd() - 0.5) * (if hole == 2 then 0.2 else 1.1)
					if r < wide * 0.62 then at(x, y, R.ink[1]) elseif r < wide then at(x, y, dark) elseif r < wide + 1 then at(x, y, if y < 0 then light else edge) end
				end
			end
			for _ = 1, ({ 3, 2, 0, 0, 0, 3 })[hole + 1] do -- cracks
				local a = rnd() * TURN
				local x, y = math.cos(a) * wide, math.sin(a) * wide
				for _ = 1, math.ceil(2 + rnd() * 4) do
					at(math.floor(x), math.floor(y), dark)
					a += (rnd() - 0.5) * 1.4
					x += math.cos(a)
					y += math.sin(a)
				end
			end
			if name == "wood" then -- splits along the grain
				for _ = 1, 5 do
					local y, s = math.floor((rnd() - 0.5) * 4.8), if rnd() < 0.5 then -1 else 1
					for n = 1, math.ceil(2 + rnd() * 3) do at(s * n + (if s < 0 then -1 else 0), y, if n < 3 then dark else light) end
				end
			elseif name == "canvas" then -- a tear
				for i = -3, 2 do at(i, if (i + v) % 2 == 1 then 0 else -1, if i > -2 and i < 1 then R.ink[1] else dark) end
			end
		end
	end
	return content(data, SPOT * VARIANTS, SPOT * SPOTS)
end

-- The blast at the end of the barrel: a burst seen from behind and a flame from the side, in 3 shapes and 5 sizes.
local FIRE = { R.blood[4], R.sodium[3], R.sodium[4], R.sodium[5], R.tape[4], WHITE } -- cool edge to white heart
local BLAST, RADII, KINDS, FINE = 72, { 9, 13, 18, 24, 31 }, 3, 320 -- FINE: pixels in a metre, as on the guns

local function paintBlasts(): any
	local w, h = BLAST * KINDS * 2, BLAST * #RADII
	local data, put = canvas(w, h)
	for row, r in RADII do
		for kind = 0, KINDS - 1 do
			for side = 0, 1 do
				local rnd, jets = makeRandom(91 + kind * 17 + side * 5), {}
				if side == 1 then
					jets = {
						{ a = math.pi / 2, long = r * 2.3, wide = r * 0.36 },
						{ a = 1.25 - rnd() * 0.3, long = r * (1 + rnd() * 0.5), wide = r * 0.2 },
						{ a = 1.9 + rnd() * 0.3, long = r * (1 + rnd() * 0.5), wide = r * 0.2 },
					}
				else
					local n = 5 + kind
					for i = 0, n - 1 do jets[i + 1] = { a = (i + rnd() * 0.5) / n * TURN, long = r * (if i % 2 == 1 then 0.68 else 1) * (0.85 + rnd() * 0.15), wide = r * 0.24 } end
				end
				local spots, heart = makeRandom(299 + row * 40 + kind * 7 + side), r * (if side == 1 then 0.3 else 0.46)
				for _, j in jets do j.x, j.y = math.cos(j.a), math.sin(j.a) end
				for y = 0, BLAST - 1 do
					for x = 0, BLAST - 1 do
						local X, Y = x + 0.5 - BLAST / 2, if side == 1 then y + 0.5 - r * 0.12 else y + 0.5 - BLAST / 2
						local heat = 1.25 - math.sqrt(X * X + Y * Y) / heart
						for _, j in jets do
							local k, off = (X * j.x + Y * j.y) / j.long, math.abs(Y * j.x - X * j.y)
							local here = j.wide * (1 - k) + 0.4
							if k > 0 and k < 1 then heat = math.max(heat, (1 - off / here) * 0.45 + (if off < here then (1 - k) * 0.6 else 0)) end
						end
						heat += (spots() - 0.5) * 0.16
						if heat >= 0.12 then put((kind * 2 + side) * BLAST + x, (row - 1) * BLAST + y, FIRE[math.min(6, math.floor((heat - 0.12) * 6.2) + 1)]) end
					end
				end
			end
		end
	end
	return content(data, w, h)
end

-- ---- The pieces
local bits: { any }, flashes: { any }, dusts: { any }, rings: { any }, tracers: { any }, blasts: { any }, holes: { any } = {}, {}, {}, {}, {}, {}, {}
local nextOf: { [any]: number } = {}
local light: any, lightAt: any = nil, nil
local moved, places = {}, {} -- parts to move this frame, and where to
local view = CFrame.identity
local map: any = nil -- where the marks were made

local function part(parent: Instance, name: string): any
	local p = Instance.new("Part") :: any
	p.Name, p.Anchored, p.Locked = name, true, true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Size = Vector3.one * THIN
	p.CFrame = AWAY
	p.Parent = parent
	return p
end

-- One cell of a sheet: the whole sheet lies behind a window that shows only that cell.
local function window(gui: any, sheet: any, across: number, down: number): any
	gui.LightInfluence = 0
	gui.Enabled = false
	local frame = Instance.new("Frame") :: any
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency, frame.BorderSizePixel, frame.ClipsDescendants = 1, 0, true
	frame.Parent = gui
	local image = Instance.new("ImageLabel") :: any
	image.Size = UDim2.fromScale(across, down)
	image.BackgroundTransparency, image.BorderSizePixel = 1, 0
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	if sheet then image.ImageContent = sheet end
	image.Parent = frame
	return image
end
local function cell(image: any, down: number, x: number, y: number) -- y counts from the lowest row
	image.Position = UDim2.fromScale(-x, -(down - 1 - y))
end

local function surface(p: any, face: Enum.NormalId, pixels: number, sheet: any, across: number, down: number): (any, any)
	p.Transparency = 1
	local gui = Instance.new("SurfaceGui") :: any
	gui.Face, gui.Adornee = face, p
	gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(pixels, pixels)
	local image = window(gui, sheet, across, down)
	gui.Parent = p
	return gui, image
end

-- A picture that always faces the camera, hung on a point.
local function board(anchor: any, sheet: any, across: number, down: number): any
	local point = Instance.new("Attachment") :: any
	point.Parent = anchor
	local gui = Instance.new("BillboardGui") :: any
	gui.Adornee = point
	local image = window(gui, sheet, across, down)
	gui.Parent = anchor
	return { point = point, gui = gui, image = image, life = 0 }
end

local function take(list: { any }): any -- the next piece, or the oldest when all are flying
	local i = (nextOf[list] or 0) % #list + 1
	nextOf[list] = i
	return list[i]
end

local function floorAt(x: number, y: number, z: number): number
	return collision.findGround({ x = x, y = y, z = z }, 0.01, arena.current.boxes, 0.1).height
end

-- shines: glows by itself, or a thing that only takes the light of the place.
local function bit(hex: number, shines: boolean, x: number, y: number, z: number, vx: number, vy: number, vz: number, size: number, life: number, floor: number): any
	local p = take(bits)
	p.part.Color = colour(hex, if shines then 1 else LIT)
	p.x, p.y, p.z, p.vx, p.vy, p.vz = x, y, z, vx, vy, vz
	p.size, p.life, p.max, p.floor = size, life, life, floor
	p.tall, p.gravity, p.bounce, p.step = 1, 9, 0.3, nil
	return p
end

-- Pieces thrown off a surface. count, and for each its colour and half its width.
local function burst(point, n, count: number, shines: boolean, speed: number, life: number, look: (number) -> (number, number), change: ((any, number) -> ())?)
	local floor = floorAt(point.x, point.y, point.z)
	for i = 0, math.ceil(count) - 1 do
		local hex, size = look(i)
		local p = bit(hex, shines, point.x, point.y, point.z,
			n.x * speed + rand(speed * 0.6), n.y * speed + rand(speed * 0.5) + 0.8, n.z * speed + rand(speed * 0.6),
			size * (0.7 + math.random() * 0.8), life * (0.6 + math.random() * 0.7), floor)
		if change then change(p, i) end
	end
end

-- Plays a film. size: width in metres; life: seconds for all of it; vel: drift; tall: squashed below 1.
local function play(list: { any }, name: string, point, hex: number, size: number, life: number, vel: any?, tall: number?)
	local p = take(list)
	p.film, p.x, p.y, p.z, p.vel = FILMS[name], point.x, point.y, point.z, vel
	p.life, p.max, p.fresh, p.frame = life, life, true, nil
	p.image.ImageColor3 = colour(hex, if list == flashes then 1 else LIT)
	if p.part then p.part.Size = Vector3.new(size * STUDS, THIN, size * STUDS) else p.gui.Size = UDim2.fromScale(size * STUDS, size * (tall or 1) * STUDS) end
end
local function flash(name: string, point, hex: number, size: number, life: number)
	play(flashes, name, point, hex, size, life)
end

-- ---- What each thing looks like
local function chips(point, n, count: number, speed: number, life: number)
	local floor = floorAt(point.x, point.y, point.z)
	for i = 0, count - 1 do
		local p = bit(GLASS[i % 3 + 1], true, point.x + rand(0.06), point.y + rand(0.1), point.z + rand(0.06),
			n.x * speed * 0.6 + rand(speed * 0.7), 0.8 + rand(speed * 0.6), n.z * speed * 0.6 + rand(speed * 0.7),
			P * ({ 0.6, 1, 0.6, 1.4 })[i % 4 + 1], life * (0.5 + math.random() * 0.7), floor)
		p.tall, p.gravity = ({ 1, 1, 2, 1, 0.5 })[i % 5 + 1], 11
	end
end

local function onShield(point, n)
	chips(point, n, 7, 2.8, 0.4)
	flash("spark", point, R.cold[5], 0.24, 0.07)
end
-- The last of the shield: it comes off in chunks where the blow went in.
local function onShieldBreak(point, n)
	chips(point, n, 34, 3.8, 0.8)
	flash("star", point, R.cold[5], 0.62, 0.13)
	flash("wave", point, R.cold[4], 1, 0.2)
end
local function onBody(point, n)
	burst(point, n, 8, false, 1.9, 0.4, function(i) return R.blood[2 + i % 3], if i % 3 > 0 then P * 0.7 else P end)
	flash("spark", point, R.blood[4], 0.2, 0.06)
end

-- Drops of sweat, thrown along `dir`.
local function sweat(point, dir, amount: number)
	burst(point, dir, 3 + amount * 11, false, 1.2 + amount * 1.6, 0.55, function(i) return SWEAT[i % 3 + 1], P * (if i % 4 > 0 then 0.42 else 0.7) end, function(p)
		p.x += rand(0.07)
		p.y += rand(0.08)
		p.z += rand(0.07)
		p.bounce = 0
	end)
end

-- A clean hit: a hard little star, sharp lines, and sweat flying off the far side. power: a jab is about 0.4.
local function strikeHit(point, n, power: number)
	power = math.min(1.2, power)
	if power > 0.65 then flash("star", point, R.blood[5], 0.26 + 0.26 * power, 0.1) end
	flash("star", point, if power > 0.8 then R.sodium[5] else R.tape[4], 0.18 + 0.14 * power, 0.09 + 0.05 * power)
	burst(point, n, 3 + power * 5, true, 2.6 + power * 2, 0.16, function(i) return if i % 2 == 1 then R.tape[4] else R.sodium[5], P * 0.55 end)
	sweat(point, { x = -n.x, y = 0.3, z = -n.z }, power)
end
-- Stopped by the arms: a dull square clap. Nothing shines, so it never reads as a hit.
local function blockHit(point, n, power: number)
	flash("guard", point, R.tape[2], 0.24 + 0.16 * power, 0.13)
	burst(point, n, 4 + power * 3, false, 1.6, 0.25, function(i) return if i % 2 == 1 then R.tape[2] else R.canvas[3], P * 0.6 end)
end

local SPECIAL: { [string]: (any, any) -> () } = {
	-- Turned aside at the right moment: one clean cold flash.
	parry = function(point, n)
		flash("cross", point, R.cold[5], 0.55, 0.15)
		burst(point, n, 8, true, 3.6, 0.22, function(i) return if i % 3 > 0 then R.cold[5] else WHITE, P * 0.5 end)
	end,
	-- A hit into an opening: gold, and twice as sharp as any other.
	counter = function(point, n)
		flash("wave", point, R.sodium[4], 0.6, 0.16)
		flash("cross", point, R.sodium[5], 0.85, 0.18)
		burst(point, n, 12, true, 4.2, 0.28, function(i) return R.sodium[3 + i % 3], P * 0.6 end)
	end,
	-- The one that puts them down: a red ring and a spray of sweat.
	knockdown = function(point, n)
		flash("wave", point, R.blood[5], 0.9, 0.2)
		sweat(point, { x = -n.x, y = 0.8, z = -n.z }, 1.3)
	end,
	stunned = function(point, n) sweat(point, { x = -n.x, y = 0.6, z = -n.z }, 1) end,
}

-- A body landing. Dust runs out along the ground and stays low, so the fighters stay in view.
local function slamDust(point, power: number, ground: string?)
	local three = if ground == "mud" then { R.wood[1], R.wood[2], R.brick[1] } elseif ground == "canvas" then { R.canvas[4], R.canvas[5], R.tape[2] } else { R.concrete[4], R.concrete[5], R.concrete[6] }
	local y, turn, n = floorAt(point.x, point.y + 0.3, point.z), math.random() * TURN, math.floor(4.5 + power * 7)
	play(rings, "ring", { x = point.x, y = y + 0.03, z = point.z }, three[2], 1.1 + power * 1.3, 0.2 + power * 0.14)
	for i = 0, n - 1 do
		local a, out, speed = turn + i / n * TURN, 0.35 + math.random() * 0.15, 1.6 + power * 2.4
		local x, z = math.cos(a), math.sin(a)
		play(dusts, "puff", { x = point.x + x * out, y = y + 0.07, z = point.z + z * out }, three[i % 3 + 1], 0.17 + power * 0.15 * math.random(), 0.26 + power * 0.18 * math.random(), { x = x * speed, y = 0.25, z = z * speed }, 0.75)
	end
	for i = 0, math.ceil(6 + power * 14) - 1 do
		local a = math.random() * TURN
		local x, z = math.cos(a), math.sin(a)
		burst({ x = point.x + x * 0.3, y = y + 0.04, z = point.z + z * 0.3 }, { x = x, y = 0.7, z = z }, 1, false, 1 + power * 1.1, 0.45, function() return three[i % 3 + 1], P * (if i % 4 > 0 then 0.7 else 1.1) end)
	end
end

-- Feet landing hard, or a slide starting.
local function footDust(pos, power: number, ground: string?)
	local hex = if ground == "mud" then R.wood[2] elseif ground == "canvas" then R.canvas[4] else R.concrete[4]
	for _, s in { -1, 1 } do
		play(dusts, "puff", { x = pos.x + s * 0.16, y = pos.y + 0.07, z = pos.z + rand(0.1) }, hex, 0.2 + 0.14 * power, 0.26, { x = s * 1.1, y = 0.2, z = rand(0.8) })
	end
end

local function snap(v: number, flat: number): number -- the hole's pixels line up with the wall's
	return if math.abs(flat) > 0.9 then v else math.floor(v / PIXEL + 0.5) * PIXEL
end

-- A bullet in the world: chips, dust or sparks, and a hole.
local function impact(point, n, material: string?)
	local k = KIND[material or ""] or STONE
	burst(point, n, 6, false, if k.heavy then 1.8 else 2.4, 0.45, function() return k.chips[math.random(#k.chips)], P end, function(p, i)
		if k.splinters and i % 2 == 1 then p.tall = 2.5 end
	end)
	local at = { x = point.x + n.x * 0.05, y = point.y + n.y * 0.05, z = point.z + n.z * 0.05 }
	if k.sparks then
		burst(point, n, 7, true, 5, 0.28, function(i) return R.sodium[4 + i % 2], 0.009 end)
		flash("spark", at, R.sodium[5], 0.26, 0.07)
	else
		play(dusts, "puff", at, k.puff, 0.34, 0.3, { x = n.x * 0.9, y = n.y * 0.9 + 0.25, z = n.z * 0.9 })
	end
	if not k.hole then return end
	local h, out = take(holes), Vector3.new(n.x, n.y, n.z)
	local spot = Vector3.new(snap(point.x, n.x), snap(point.y, n.y), snap(point.z, n.z)) * STUDS + out * 0.02
	h.part.CFrame = CFrame.lookAt(spot, spot + out, if math.abs(n.y) > 0.9 then Vector3.xAxis else Vector3.yAxis)
	cell(h.image, SPOTS, math.random(0, VARIANTS - 1), k.hole)
	h.gui.Enabled = true
end

-- ---- Events
local HURT = { healthHit = true, shieldHit = true, shieldBreak = true }
local shot: any = nil -- the last "shot" event, for the effects.shot that follows it

-- Where an event happened; without a point, at the head, on the side of the other fighter.
local function where(e, m): (any, any)
	if e.point and e.normal then return e.point, e.normal end
	local f = if e.id == "bot" then m.bot else m.player
	local o = if f == m.bot then m.player else m.bot
	local x, z = o.pos.x - f.pos.x, o.pos.z - f.pos.z
	local far = math.max(1e-3, math.sqrt(x * x + z * z))
	local n = e.normal or { x = x / far, y = 0, z = z / far }
	return e.point or { x = f.pos.x + n.x * 0.2, y = f.pos.y + 1.55, z = f.pos.z + n.z * 0.2 }, n
end

local function stopStreak(e) -- the bullet met something: its streak ends there
	for i = #tracers, 1, -1 do
		local t = tracers[i]
		if t.on and not t.stopped and (e.by == nil or e.by == t.by) then
			local d = (e.point.x - t.ox) * t.dx + (e.point.y - t.oy) * t.dy + (e.point.z - t.oz) * t.dz
			local off = math.abs(e.point.x - t.ox - t.dx * d) + math.abs(e.point.z - t.oz - t.dz * d)
			if d > 0 and d < t.stop + 1 and off < 0.5 then
				t.stop, t.stopped = d, true
				return
			end
		end
	end
end

-- Call for every event of the match.
function effects.handle(e, m)
	local t, strike = e.type, e.punch or e.kick or e.strike
	if t == "shot" then
		shot = { e = e, f = m[e.id] }
	elseif t == "impact" then
		stopStreak(e)
		impact(e.point, e.normal, e.material)
	elseif t == "blocked" and strike then
		local point, n = where(e, m)
		blockHit(point, n, e.weight or (Config.strikes[strike] and Config.strikes[strike].weight) or 0.8)
	elseif SPECIAL[t] then
		SPECIAL[t](where(e, m))
	elseif t == "land" then
		if e.impact > 5.5 and m[e.id] then footDust(m[e.id].pos, math.min(1, e.impact / 10), e.surface) end
	elseif t == "slide" then
		if m[e.id] then footDust(m[e.id].pos, 1, e.surface) end
	elseif t == "slam" or t == "sprawl" then
		if e.point then slamDust(e.point, if t == "slam" then 1 else 0.35, e.surface) end
	elseif t == "bellyFlop" then
		if m[e.id] then slamDust(m[e.id].pos, 0.35, e.surface) end
	elseif HURT[t] then
		local point, n = where(e, m)
		local bullet = not strike and not e.ground and not e.slam and not e.hold
		if bullet and e.point then stopStreak(e) end
		if strike and not e.blocked then strikeHit(point, n, e.weight or 0.8) end
		if t == "shieldHit" then onShield(point, n)
		elseif t == "shieldBreak" then onShieldBreak(point, n)
		elseif bullet then onBody(point, n) end -- a slam or a ground punch is shown by the bodies themselves
	end
end

-- A gun goes off. from: the muzzle, dir: where the bullet goes, both in metres; speed: metres a second.
-- Right after the "shot" event, the streak also follows that bullet: it really starts at the eye, and drops.
function effects.shot(from, dir, speed: number)
	local fx, fy, fz = (from :: any).X or from.x, (from :: any).Y or from.y, (from :: any).Z or from.z
	local dx, dy, dz = (dir :: any).X or dir.x, (dir :: any).Y or dir.y, (dir :: any).Z or dir.z
	local f, big, drop, by = nil, 1, 14, nil
	local ox, oy, oz = fx, fy, fz
	if shot then
		f, by = shot.f, shot.e.id
		local spec = gunSpec(shot.e.weapon)
		drop, big = spec.bulletDrop * Config.bullets.dropScale, spec.flash or 1
		if f then
			big *= 1 - f.aim * 0.35 -- don't hide the target behind the blast
			ox, oy, oz = f.pos.x, f.pos.y + measure.eyeHeight(f), f.pos.z
		end
		shot = nil
	end

	local b = take(blasts)
	b.time, b.fresh, b.size = 0.045, true, big * (0.85 + math.random() * 0.35)
	b.kind = (b.kind + math.random(KINDS - 1)) % KINDS -- never the same twice running
	b.at, b.dir, b.row = Vector3.new(fx, fy, fz) * STUDS, Vector3.new(dx, dy, dz), nil
	lightAt.Position = b.at
	light.Brightness, light.Enabled = LIGHT, true

	local t = take(tracers)
	local muzzle = (fx - ox) * dx + (fy - oy) * dy + (fz - oz) * dz
	t.on, t.by, t.ox, t.oy, t.oz, t.dx, t.dy, t.dz = true, by, ox, oy, oz, dx, dy, dz
	t.ax, t.ay, t.az = fx - ox - dx * muzzle, fy - oy - dy * muzzle, fz - oz - dz * muzzle -- how far beside its path it starts
	t.muzzle, t.far, t.speed, t.drop, t.fresh, t.stopped = muzzle, muzzle, math.max(1, speed), drop, true, false
	local wall = collision.rayWorld({ x = ox, y = oy, z = oz }, { x = dx, y = dy, z = dz }, arena.current.boxes, 120)
	t.stop = if wall then wall.dist else 120
end

-- ---- Each frame
local function moveTo(p: any, to: CFrame)
	table.insert(moved, p)
	table.insert(places, to)
end

local function updateBits(dt: number)
	local turned = view.Rotation
	for _, p in bits do
		if p.life <= 0 then continue end
		p.life -= dt
		if p.life <= 0 then
			moveTo(p.part, AWAY)
			continue
		end
		p.vy -= p.gravity * dt
		p.x += p.vx * dt
		p.y += p.vy * dt
		p.z += p.vz * dt
		if p.y < p.floor + p.size and p.vy < 0 then
			p.y = p.floor + p.size
			p.vy *= -p.bounce
			p.vx *= 0.55
			p.vz *= 0.55
		end
		local step = math.min(3, math.ceil(p.life / p.max * 4)) -- shrinks in steps, never fades
		if step ~= p.step then
			p.step = step
			local w = p.size * 2 * step / 3 * STUDS
			p.part.Size = Vector3.new(math.max(THIN, w), math.max(THIN, w * p.tall), THIN)
		end
		moveTo(p.part, turned + Vector3.new(p.x, p.y, p.z) * STUDS)
	end
end

local function updateFilms(list: { any }, dt: number, push: number)
	local eye = view.Position
	for _, p in list do
		if p.life <= 0 then continue end
		if p.fresh then p.fresh = false else p.life -= dt end -- the first picture always shows
		if p.life <= 0 then
			p.gui.Enabled = false
			continue
		end
		local v = p.vel
		if v then
			local slow = math.exp(-5 * dt)
			v.x *= slow
			v.y *= slow
			v.z *= slow
			p.x += v.x * dt
			p.y += v.y * dt
			p.z += v.z * dt
		end
		local f = math.min(p.film.frames - 1, math.floor((1 - p.life / p.max) * p.film.frames))
		if f ~= p.frame then
			p.frame = f
			cell(p.image, CELLS, f, p.film.row)
		end
		local at = Vector3.new(p.x, p.y, p.z) * STUDS
		if p.part then
			moveTo(p.part, CFrame.new(at))
		else
			local to = eye - at
			p.point.Position = if push > 0 and to.Magnitude > 1 then at + to.Unit * push * STUDS else at
		end
		if not p.gui.Enabled then p.gui.Enabled = true end
	end
end

local function updateTracers(dt: number)
	for _, t in tracers do
		if not t.on then continue end
		local before = t.far
		t.far += t.speed * dt
		local near, far = math.max(t.muzzle, t.far - LONG), math.min(t.far, t.stop)
		if t.fresh then near = t.muzzle end -- seen leaving the barrel once, however fast it is
		t.fresh = false
		if far - near < 0.05 or before > t.stop then
			t.on = false
			moveTo(t.part, AWAY)
			continue
		end
		local function at(d: number): Vector3
			local k, time = math.max(0, 1 - (d - t.muzzle) / JOIN), d / t.speed
			return Vector3.new(t.ox + t.dx * d + t.ax * k, t.oy + t.dy * d + t.ay * k - 0.5 * t.drop * time * time, t.oz + t.dz * d + t.az * k) * STUDS
		end
		local head, tail = at(far), at(near)
		local long = (head - tail).Magnitude
		if math.abs(long - t.long) > 0.05 then
			t.long = long
			t.part.Size = Vector3.new(THIN, THIN, long)
		end
		moveTo(t.part, CFrame.lookAt((head + tail) / 2, head, if math.abs(t.dy) > 0.95 then Vector3.xAxis else Vector3.yAxis))
	end
end

local function updateBlasts(dt: number)
	for _, b in blasts do
		if b.time <= 0 and not b.fresh then
			if b.on then
				b.on = false
				b.burst.gui.Enabled, b.gui.Enabled = false, false
			end
			continue
		end
		-- It shrinks by changing picture, never by shrinking its pixels.
		local want, row = 18 * b.size * (0.65 + 0.35 * math.min(1, b.time / 0.03)), 1
		for i, r in RADII do
			if math.abs(r - want) < math.abs(RADII[row] - want) then row = i end
		end
		if b.row ~= row then
			b.row = row
			cell(b.burst.image, #RADII, b.kind * 2, row - 1)
			cell(b.image, #RADII, b.kind * 2 + 1, row - 1)
		end
		b.burst.point.Position = b.at
		-- The flame lies along the barrel and turns its flat side to the camera. Its picture starts at the lowest row.
		local to = view.Position - b.at
		local out = to - b.dir * to:Dot(b.dir)
		local flat = out.Magnitude < to.Magnitude * 0.35 -- seen along the barrel: only the burst
		if not flat then moveTo(b.part, CFrame.lookAt(b.at + b.dir * (BLAST / FINE / 2 * STUDS), b.at + b.dir * (BLAST / FINE / 2 * STUDS) + out, b.dir)) end
		b.on = true
		if b.burst.gui.Enabled ~= true then b.burst.gui.Enabled = true end
		if b.gui.Enabled ~= not flat then b.gui.Enabled = not flat end
		b.fresh = false
		b.time -= dt -- after drawing, so even a slow frame shows it once
	end
	if light.Enabled then
		light.Brightness *= math.exp(-32 * dt)
		if light.Brightness < 0.05 then light.Enabled = false end
	end
end

-- Every frame. cameraCFrame: in studs, where the camera is now.
function effects.update(dt: number, cameraCFrame: CFrame)
	view = cameraCFrame
	if map ~= arena.current then -- the old holes would hang in the air
		if map then effects.clear() end
		map = arena.current
	end
	table.clear(moved)
	table.clear(places)
	updateBits(dt)
	updateFilms(flashes, dt, PUSH)
	updateFilms(dusts, dt, 0)
	updateFilms(rings, dt, 0)
	updateTracers(dt)
	updateBlasts(dt)
	if #moved > 0 then Workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged) end
end

-- Makes every piece, once. parent: a folder in the Workspace.
function effects.start(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Effects"
	local films, spots, fires = paintFilms(), paintHoles(), paintBlasts()
	local anchor = part(folder, "Points") -- at the middle of the world, so its points count like the world does
	anchor.Transparency, anchor.CFrame = 1, CFrame.new(0, 0, 0)
	for i = 1, BITS do bits[i] = { part = part(folder, "Bit"), life = 0 } end
	for i = 1, FLASHES do flashes[i] = board(anchor, films, CELLS, CELLS) end
	for i = 1, DUSTS do dusts[i] = board(anchor, films, CELLS, CELLS) end
	for i = 1, RINGS do
		local p = part(folder, "Ring")
		local gui, image = surface(p, Enum.NormalId.Top, CELL * 8, films, CELLS, CELLS)
		rings[i] = { part = p, gui = gui, image = image, life = 0 }
	end
	for i = 1, TRACERS do
		local p = part(folder, "Streak")
		p.Color, p.Transparency = colour(0xffe2a0, 1), 0.25
		tracers[i] = { part = p, on = false, long = 0 }
	end
	for i = 1, BLASTS do
		local p, b = part(folder, "Flame"), board(anchor, fires, KINDS * 2, #RADII)
		p.Size = Vector3.new(BLAST / FINE * STUDS, BLAST / FINE * STUDS, THIN)
		b.gui.Size = UDim2.fromScale(BLAST / FINE * STUDS, BLAST / FINE * STUDS)
		local gui, image = surface(p, Enum.NormalId.Front, BLAST * 4, fires, KINDS * 2, #RADII)
		blasts[i] = { part = p, gui = gui, image = image, burst = b, time = 0, kind = i }
	end
	for i = 1, HOLES do
		local p = part(folder, "Hole")
		p.Size = Vector3.new(SPOT * PIXEL * STUDS, SPOT * PIXEL * STUDS, THIN)
		local gui, image = surface(p, Enum.NormalId.Front, SPOT * 8, spots, VARIANTS, SPOTS)
		image.ImageColor3 = colour(WHITE, HOLE)
		holes[i] = { part = p, gui = gui, image = image }
	end
	lightAt = Instance.new("Attachment")
	lightAt.Parent = anchor
	light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows, light.Enabled = colour(0xffc070, 1), 9 * STUDS, 0, false, false
	light.Parent = lightAt
	folder.Parent = parent
end

-- Takes everything away at once, the holes too: for another map or a new match.
function effects.clear()
	shot = nil
	for _, p in bits do
		p.life = 0
		p.part.CFrame = AWAY
	end
	for _, list in { flashes, dusts, rings } do
		for _, p in list do
			p.life = 0
			p.gui.Enabled = false
		end
	end
	for _, t in tracers do
		t.on = false
		t.part.CFrame = AWAY
	end
	for _, b in blasts do
		b.time, b.fresh, b.on = 0, false, false
		b.burst.gui.Enabled, b.gui.Enabled = false, false
	end
	for _, h in holes do h.gui.Enabled = false end
	if light then light.Enabled = false end
end

return effects
