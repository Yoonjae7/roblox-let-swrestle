-- The maps: their meshes, light, and what moves in them. One at a time. The pictures already hold the map's own
-- light, so they shine by themselves; the lamps are for the fighters and the guns.
local AssetService = game:GetService("AssetService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local rules = require(Shared.sim.world.maps) :: any
local STUDS = require(Shared.units).STUDS
local build = require(script.Parent.build)
local ride = require(script.Parent.ride)

-- look: places, lamps and pieces. meshes, pictures: how their names in src/shared/models begin.
local MAPS: { [string]: any } = {
	club = { look = require(Shared.mapLook), meshes = "map-", pictures = "yard-" },
	elevator = { look = require(Shared.mapLooks.elevator), meshes = "map-elevator-", pictures = "elevator-" },
	street = { look = require(Shared.mapLooks.street), meshes = "map-street-", pictures = "street-" },
}

local map = {
	excitement = 0,
	name = nil :: string?, -- the map that stands there now
	shake = 0, -- 0 to 1, how much the floor shakes the camera: only in the lift
	ride = nil :: ride.Ride?,
}
map.SHINE = 0.82
-- See-through pixels are packed as black, so they can't shine. If they do in Studio after all: true gives every
-- see-through picture a second one that says what shines, for 1 to 1.3 MB more.
map.MASKS = false
map.LAMP, map.SMALL, map.COLD, map.HAZE = 0.5, 0.2, 0.4, 0.92

-- Roblox draws see-through pixels only on a part that is a little see-through itself.
local SHOWN = 0.02
local NEAR = { ground = 1, room = 1, props = 2, walls = 3, marks = 4, mud = 5, crowd = 6, sky = 7, far = 8 }
local BEATS = 4 -- pieces made before the game gets a frame again

local function colour(c): Color3
	return Color3.new(c.r, c.g, c.b)
end
local function place(p): Vector3
	return Vector3.new(p.x, p.y, p.z) * STUDS
end

-- What belongs to the map that stands there now.
local folder: Folder? = nil
local LOOK: any = nil
local skins: { [string]: SurfaceAppearance } = {}
local images: { EditableImage } = {}
local fires, calm, cheering, flickering, sides, dimming = {}, {}, {}, {}, {}, {}
local number: any, slots: any = nil, nil
local lit = { bad = 1, power = 1 }

local function skin(picture: string, clear: boolean): SurfaceAppearance
	local id = `{picture}{clear}`
	if not skins[id] then
		local colours = build.picture(picture)
		-- Out of memory: a plain dark surface instead of a shining white one.
		local s = if colours then AssetService:CreateSurfaceAppearanceAsync({ ColorMap = colours, EmissiveMask = build.shining(if clear and map.MASKS then picture else nil) } :: any) else Instance.new("SurfaceAppearance")
		s.ResampleMode = Enum.ResamplerMode.Pixelated
		s.AlphaMode = if clear then Enum.AlphaMode.Transparency else Enum.AlphaMode.Overlay
		s.EmissiveStrength = map.SHINE
		skins[id] = s
	end
	return skins[id]:Clone()
end

local function holder(at: Vector3, name: string): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.Anchored, p.Transparency = name, Vector3.one * 0.2, true, 1
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.CFrame = CFrame.new(at)
	p.Parent = folder
	return p
end

local function lights()
	Lighting.ClockTime = 0
	Lighting.Brightness = 0
	Lighting.Ambient = Color3.new(0, 0, 0)
	Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale = 0, 0.2
	Lighting.ExposureCompensation = 0
	Lighting.GlobalShadows = true
	local function dims(light: any, bad: boolean) table.insert(dimming, { light = light, full = light.Brightness, bad = bad }) end
	local L = LOOK.lamp
	local from, to = place(L.at), place(L.to)
	local lamp = holder(from, "Lamp")
	lamp.CFrame = CFrame.lookAt(from, to, Vector3.xAxis)
	local spot = Instance.new("SpotLight")
	spot.Face, spot.Angle, spot.Range = Enum.NormalId.Front, L.angle, math.min(120, L.reach * STUDS)
	spot.Color, spot.Brightness, spot.Shadows = colour(L.colour), map.LAMP * (L.power or 1), true
	spot.Parent = lamp
	dims(spot, false)
	local small = map.SMALL * (if map.name == "street" then 0.45 else 1) -- its shop windows are bright already
	for _, l in LOOK.lamps do
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows = colour(l.colour), l.reach * STUDS, l.strength * small, false
		light.Parent = holder(place(l.at), if l.fire then "Fire" else "Small")
		if l.fire then table.insert(flickering, light) else dims(light, l.bad == true) end
	end
	-- The edge of light on the fighters from one side: cold from the dock, warm from the shop windows.
	local cold = Instance.new("SpotLight")
	cold.Face, cold.Angle, cold.Range = Enum.NormalId.Front, 120, 60
	cold.Color, cold.Brightness, cold.Shadows = colour(LOOK.cold.colour), map.COLD * (LOOK.cold.power or 1), false
	local side = holder(place(LOOK.cold.at), "Cold")
	side.CFrame = CFrame.lookAt(place(LOOK.cold.at), place(LOOK.cold.to))
	cold.Parent = side
	dims(cold, false)
	-- Haze under the floodlights.
	for _, s in LOOK.shafts or {} do
		local ends = {}
		for i, at in { s.from, s.to } do
			local a = Instance.new("Attachment")
			a.Parent = holder(place(at), "Shaft")
			ends[i] = a
		end
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = ends[1], ends[2]
		beam.Width0, beam.Width1 = s.widthFrom * STUDS, s.widthTo * STUDS
		beam.Color = ColorSequence.new(colour(LOOK.shaft.colour))
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, map.HAZE), NumberSequenceKeypoint.new(1, 1) })
		beam.LightEmission, beam.LightInfluence, beam.FaceCamera, beam.Segments = 1, 0, true, 1
		beam.Parent = ends[1].Parent
	end
	if LOOK.fighters then build.fill(LOOK.fighters.strength, colour(LOOK.fighters.colour)) end
end

-- ---- What only the lift has
-- A flat screen that looks into the room (+Z), with one picture on it.
local function screen(at, wide: number, high: number, across: number, down: number, content: Content?): (SurfaceGui, ImageLabel)
	local p = holder(place(at) - Vector3.zAxis * 0.01, "Screen")
	p.Size = Vector3.new(wide * STUDS, high * STUDS, 0.02)
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.LightInfluence, gui.ClipsDescendants = Enum.NormalId.Back, 0, true
	gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(across * 8, down * 8)
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency, image.Size, image.ResampleMode = 1, UDim2.fromScale(1, 1), Enum.ResamplerMode.Pixelated
	if content then image.ImageContent = content end
	image.Parent = gui
	gui.Parent = p
	return gui, image
end

local function lift()
	map.ride = ride.new()
	lit.bad, lit.power = 1, 1
	local C, S = LOOK.counter, LOOK.slots
	local picture = AssetService:CreateEditableImage({ Size = Vector2.new(C.across, C.down) })
	local gui, label = screen(C.at, C.width, C.height, C.across, C.down, if picture then Content.fromObject(picture) else nil)
	if picture then table.insert(images, picture) end
	number = { gui = gui, label = label, picture = picture, shown = "" }
	slots = { guis = {}, labels = {} }
	local floors = build.picture(`{MAPS.elevator.pictures}{S.picture}`)
	for i, at in S.at do
		local g, image = screen(at, S.width, S.height, S.across, S.floor, floors)
		image.Size = UDim2.fromScale(1, 2) -- two floors high, and one shows
		slots.guis[i], slots.labels[i] = g, image
	end
	-- Nothing but dark outside.
	local far = LOOK.half * 2 + 5
	for _, way in { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis } do
		local p = holder(way * far * STUDS, "Dark")
		p.Size = (Vector3.one * 2 * far - Vector3.new(math.abs(way.X), math.abs(way.Y), math.abs(way.Z)) * (2 * far - 0.1)) * STUDS
		p.Color, p.Material, p.Transparency = colour(LOOK.background), Enum.Material.Neon, 0
	end
end

local function moveLift(dt: number)
	local r = map.ride :: ride.Ride
	ride.update(r, dt)
	map.shake = r.shake
	-- Only what changed is touched.
	local name, step = ride.name(r), math.floor(r.clock * LOOK.counter.perSecond) % 2
	local now = `{name}{r.up}{step}`
	if number.shown ~= now and number.picture then
		number.shown = now
		number.picture:WritePixelsBuffer(Vector2.zero, number.picture.Size, ride.number(LOOK.counter, name, r.up, step))
	end
	local past = r.at % 1
	for _, image in slots.labels do image.Position = UDim2.fromScale(0, past - 1) end
	if math.abs(r.bad - lit.bad) > 0.05 or math.abs(r.power - lit.power) > 0.02 or (r.bad > 0.9 and lit.bad < 0.9) then
		lit.bad, lit.power = r.bad, r.power
		local D = LOOK.dim
		-- How bright it looks on a screen, and the light it takes for that.
		local power = r.power ^ (math.log(D.power) / math.log(0.5))
		local room = ((1 - (1 - D.bad) * (1 - r.bad) / 0.88) * power) ^ 2.2
		local tube = (r.bad * r.power) ^ (math.log(D.badLight) / math.log(0.12) * 2.2)
		for _, s in sides.skins do s.skin.EmissiveStrength = map.SHINE * (if s.tube then tube else room) end
		for _, l in dimming do l.light.Brightness = l.full * r.power * (if l.bad then r.bad else 0.72 + 0.28 * r.bad) end
		local white = (0.35 + 0.65 * r.power) ^ (1 / 2.2)
		for _, image in slots.labels do image.ImageColor3 = Color3.new(white, white, white) end
	end
	-- The camera may step back through a wall: then that wall goes, and the dark shaft behind it shows.
	local eye = (Workspace.CurrentCamera :: Camera).CFrame.Position / STUDS
	for side, n in LOOK.sides do
		local inside = eye.X * n.x + eye.Z * n.z > -LOOK.half + 0.02
		if sides.inside[side] == inside then continue end
		sides.inside[side] = inside
		for _, part in sides.here[side] do part.Transparency = if inside then 0 else 1 end
		for _, part in sides.away[side] do part.Transparency = if inside then 1 else 0 end
		if side == "north" then
			number.gui.Enabled = inside
			for _, g in slots.guis do g.Enabled = inside end
		end
	end
end

-- ---- Building one and taking it away
local moved = Vector3.zero -- how far the map stands from where the rules have it, in studs: only the lobby does
local function clear()
	local old = map.name and MAPS[map.name]
	map.name, map.ride, map.shake, map.excitement = nil, nil, 0, 0
	moved = Vector3.zero
	if folder then folder:Destroy() end
	folder, LOOK, number, slots = nil, nil, nil, nil
	for _, s in skins do s:Destroy() end
	for _, i in images do i:Destroy() end
	for _, list in { skins, images, fires, calm, cheering, flickering, dimming } :: { any } do table.clear(list) end
	sides = { here = {}, away = {}, inside = {}, skins = {} }
	if not old then return end
	-- "map-" begins the other maps' names too, but only one map is ever there.
	build.forget(old.meshes)
	build.forget(old.pictures)
end

local wanted: string, parentWanted: Instance, atWanted: Vector3 = "", Workspace, Vector3.zero

-- Roblox leaves lamps that were moved far away dark until something about them changes, so for some seconds they
-- get a little brighter and back again, too little to see.
local nudges, nudgeIn = 0, 0
local function nudge(dt: number)
	nudgeIn -= dt
	if nudges == 0 or nudgeIn > 0 or not folder then return end
	nudges, nudgeIn = nudges - 1, 0.4
	local k = if nudges % 2 == 1 then 1.02 else 1 / 1.02
	for _, d in folder:GetDescendants() do if d:IsA("Light") then d.Brightness *= k end end
end

local function move(to: Vector3)
	nudges, nudgeIn = 14, 0
	if folder then
		for _, p in folder:GetDescendants() do if p:IsA("BasePart") then p.CFrame += to - moved end end
	end
	moved = to
end
local busy = false

-- Stops halfway when another map is wanted by now.
local function raise(name: string)
	clear()
	local M = MAPS[name]
	LOOK, map.name = M.look, name
	local own = Instance.new("Folder")
	own.Name = "Map"
	folder = own
	for side in LOOK.sides or {} do sides.here[side], sides.away[side] = {}, {} end
	-- All meshes first: they need some of the memory too, and the pictures take what there is.
	local made = {}
	for i, piece in LOOK.pieces do
		for _, node in build.open(`{M.meshes}{piece.name}`).nodes do
			for _, p in node.pieces do
				local part = p.part
				part.Name = piece.name
				part.CFrame = node.rest * CFrame.new(p.middle)
				part.CastShadow = false
				part.Transparency = if piece.clear then SHOWN elseif piece.away then 1 else 0
				if piece.frame then fires[piece.frame] = part end
				if piece.name == "crowd" then calm = { part } elseif piece.name == "crowdCheer" then cheering = { part } end
				if piece.side then table.insert((if piece.away then sides.away else sides.here)[piece.side], part) end
				table.insert(made, { part = part, piece = piece })
			end
		end
		if i % BEATS == 0 then task.wait() end
		if wanted ~= name then return end
	end
	-- What is close comes first: when the memory runs out, the last pictures are made coarser. And some of it is
	-- held back meanwhile, for the words and pictures on the screen.
	table.sort(made, function(a, b)
		local p, q = NEAR[a.piece.picture] or 9, NEAR[b.piece.picture] or 9
		return if p == q then a.piece.name < b.piece.name else p < q
	end)
	local spare = AssetService:CreateEditableImage({ Size = Vector2.new(700, 700) })
	if spare then images[1] = spare end
	for _, m in made do
		local fresh = not skins[`{M.pictures}{m.piece.picture}{m.piece.clear}`]
		local s = skin(`{M.pictures}{m.piece.picture}`, m.piece.clear)
		s.Parent = m.part
		m.part.Parent = own
		if name == "elevator" then table.insert(sides.skins, { skin = s, tube = m.piece.name == "badLight" }) end
		if fresh then task.wait() end -- a big picture takes a while
		if wanted ~= name then return end
	end
	if spare then
		spare:Destroy()
		table.clear(images)
	end
	lights()
	if atWanted ~= Vector3.zero then move(atWanted) end
	if name == "elevator" then
		lift()
		moveLift(1e-4)
	end
	own.Parent = parentWanted
end

-- The looks know three maps. Another one may borrow the yard, if the rules say that it stands just the same.
local function known(name: string): string?
	if MAPS[name] then return name end
	local function same(a: any, b: any): boolean
		if type(a) ~= "table" or type(b) ~= "table" then return a == b end
		for k, v in a do if not same(v, b[k]) then return false end end
		for k in b do if a[k] == nil then return false end end
		return true
	end
	if rules[name] and same(rules[name].boxes, rules.club.boxes) then return "club" end
	return nil
end

-- Puts this map there and takes the old one away with all its light and memory. Takes some frames, and returns when
-- it is done; quick when it stands there already. Asked again meanwhile: the last one asked for wins.
function map.show(parent: Instance, name: string, at: Vector3?): Instance?
	local which = known(name)
	if not which then
		warn(`No looks for the map {name}`)
		return nil
	end
	wanted, parentWanted, atWanted = which, parent, at or Vector3.zero
	if busy then
		while busy do task.wait() end
		return folder
	end
	if map.name == which and folder then
		if folder.Parent ~= parent then folder.Parent = parent end
		if moved ~= atWanted then move(atWanted) end
		return folder
	end
	busy = true
	local good, problem = true, nil
	repeat
		local goal = wanted
		good, problem = pcall(raise, goal)
	until not good or wanted == goal
	busy = false
	if not good then
		pcall(clear)
		error(problem, 0)
	end
	return folder
end

function map.build(parent: Instance): Instance?
	return map.show(parent, "club")
end

-- Louder crowd: 0 to 1, by what just happened.
function map.cheer(e)
	if LOOK and LOOK.cheer then map.excitement = math.max(map.excitement, LOOK.cheer[e.type] or 0) end
end

-- What the lift did since the last time somebody asked: "jolt", "start", "floor".
function map.heard(): { string }
	local r = map.ride
	if not r or #r.heard == 0 then return {} end
	local list = r.heard
	r.heard = {}
	return list
end

local clock, flicker = 0, 0
-- m is the match, or nil. Nothing in the three maps listens to it yet, as in the web game.
function map.update(dt: number, _m: any?)
	if not LOOK or busy then return end
	clock += dt
	nudge(dt)
	if map.ride then moveLift(dt) end
	if not LOOK.cheer then return end
	map.excitement *= math.exp(-dt / LOOK.cheer.fade / 2)
	local now = math.floor(clock * LOOK.fire.perSecond) % LOOK.fire.frames + 1
	for i, part in fires do part.Transparency = if i == now then SHOWN else 1 end
	local up = math.max(LOOK.cheer.rest, map.excitement) > 0.3 and math.floor(clock * 7) % 2 == 0
	for _, part in calm do part.Transparency = if up then 1 else SHOWN end
	for _, part in cheering do part.Transparency = if up then SHOWN else 1 end
	flicker -= dt
	if flicker <= 0 then
		flicker = 1 / LOOK.flicker.perSecond
		for _, light in flickering do light.Brightness = 1.6 * map.SMALL * (LOOK.flicker.from + math.random() * (LOOK.flicker.to - LOOK.flicker.from)) end
	end
end

return map
