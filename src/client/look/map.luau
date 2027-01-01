-- The yard: its meshes, light, fire and crowd. The pictures already hold the yard's own light,
-- so they shine by themselves; the lamps are for the fighters and the guns.
local AssetService = game:GetService("AssetService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LOOK = require(Shared.mapLook) :: any
local STUDS = require(Shared.units).STUDS
local build = require(script.Parent.build)

local map = { excitement = 0 }

local function colour(c): Color3
	return Color3.new(c.r, c.g, c.b)
end
local function place(p): Vector3
	return Vector3.new(p.x, p.y, p.z) * STUDS
end

-- A white picture: "all of it shines".
local white: Content? = nil
local function allOfIt(): Content?
	if not white then
		local image = AssetService:CreateEditableImage({ Size = Vector2.new(4, 4) })
		if not image then return nil end
		image:DrawRectangle(Vector2.zero, image.Size, Color3.new(1, 1, 1), 0, Enum.ImageCombineType.Overwrite)
		white = Content.fromObject(image)
	end
	return white
end

local skins: { [string]: SurfaceAppearance } = {}
local function skin(picture: string, clear: boolean): SurfaceAppearance
	local id = `{picture}{clear}`
	if not skins[id] then
		local colours = build.picture(`yard-{picture}`)
		-- Out of memory: a plain dark surface instead of a shining white one.
		local s = if colours then AssetService:CreateSurfaceAppearanceAsync({ ColorMap = colours, EmissiveMask = allOfIt() } :: any) else Instance.new("SurfaceAppearance")
		s.ResampleMode = Enum.ResamplerMode.Pixelated
		s.AlphaMode = if clear then Enum.AlphaMode.Transparency else Enum.AlphaMode.Overlay
		s.EmissiveStrength = map.SHINE
		skins[id] = s
	end
	return skins[id]:Clone()
end

map.SHINE = 1

local fires, calm, cheering, flickering = {}, {}, {}, {}

function map.build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Map"
	for _, piece in LOOK.pieces do
		for _, node in build.open(`map-{piece.name}`).nodes do
			for _, p in node.pieces do
				local part = p.part
				part.Name = piece.name
				part.CFrame = node.rest * CFrame.new(p.middle)
				part.CastShadow = false
				skin(piece.picture, piece.clear).Parent = part
				part.Parent = folder
				if piece.frame then fires[piece.frame] = part end
				if piece.name == "crowd" then calm = { part } elseif piece.name == "crowdCheer" then cheering = { part } end
			end
		end
	end
	folder.Parent = parent
	map.light(folder)
	return folder
end

function map.light(folder: Instance)
	Lighting.ClockTime = 0
	Lighting.Brightness = 0
	Lighting.Ambient = Color3.new(0, 0, 0)
	Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale = 0, 0.2
	Lighting.ExposureCompensation = 0
	Lighting.GlobalShadows = true
	local function holder(at: Vector3, name: string): Part
		local p = Instance.new("Part")
		p.Name, p.Size, p.Anchored, p.Transparency = name, Vector3.one * 0.2, true, 1
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.CFrame = CFrame.new(at)
		p.Parent = folder
		return p
	end
	local L = LOOK.lamp
	local from, to = place(L.at), place(L.to)
	local lamp = holder(from, "Lamp")
	lamp.CFrame = CFrame.lookAt(from, to, Vector3.xAxis)
	local spot = Instance.new("SpotLight")
	spot.Face, spot.Angle, spot.Range = Enum.NormalId.Front, L.angle, math.min(120, L.reach * STUDS)
	spot.Color, spot.Brightness, spot.Shadows = colour(L.colour), map.LAMP, true
	spot.Parent = lamp
	for _, l in LOOK.lamps do
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows = colour(l.colour), l.reach * STUDS, l.strength * map.SMALL, false
		light.Parent = holder(place(l.at), if l.fire then "Fire" else "Small")
		if l.fire then table.insert(flickering, light) end
	end
	-- The cold edge on the fighters, from the dock.
	local cold = Instance.new("SpotLight")
	cold.Face, cold.Angle, cold.Range = Enum.NormalId.Front, 120, 60
	cold.Color, cold.Brightness, cold.Shadows = colour(LOOK.cold.colour), map.COLD, false
	local dock = holder(place(LOOK.cold.at), "Cold")
	dock.CFrame = CFrame.lookAt(place(LOOK.cold.at), place(LOOK.cold.to))
	cold.Parent = dock
	-- Haze under the floodlights.
	for _, s in LOOK.shafts do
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
end
map.LAMP, map.SMALL, map.COLD, map.HAZE = 6, 0.8, 2, 0.88

-- Louder crowd: 0 to 1, by what just happened.
function map.cheer(e)
	map.excitement = math.max(map.excitement, LOOK.cheer[e.type] or 0)
end

local clock, flicker = 0, 0
function map.update(dt: number)
	clock += dt
	map.excitement *= math.exp(-dt / LOOK.cheer.fade / 2)
	local now = math.floor(clock * LOOK.fire.perSecond) % LOOK.fire.frames + 1
	for i, part in fires do part.Transparency = if i == now then 0 else 1 end
	local up = math.max(LOOK.cheer.rest, map.excitement) > 0.3 and math.floor(clock * 7) % 2 == 0
	for _, part in calm do part.Transparency = if up then 1 else 0 end
	for _, part in cheering do part.Transparency = if up then 0 else 1 end
	flicker -= dt
	if flicker <= 0 then
		flicker = 1 / LOOK.flicker.perSecond
		for _, light in flickering do light.Brightness = 1.6 * map.SMALL * (LOOK.flicker.from + math.random() * (LOOK.flicker.to - LOOK.flicker.from)) end
	end
end

return map
