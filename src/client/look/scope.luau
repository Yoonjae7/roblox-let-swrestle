-- What you see through a scope. The camera itself zooms the world (see camera.luau), so this is only a
-- flat picture on top of it: the dark tube, the shadow that creeps in off centre, and the cross.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local gunSpec = require(Shared.sim.combat.gunSpec)
local marks = require(Shared.firstPerson.marks)
local firstPerson = require(script.Parent.firstPerson)

local scope = {}

local HOLE = 0.9 -- of the tube's picture: how wide its opening is
local WIDE = 1.8 -- the shadow's picture, counted in openings: it must cover the glass however far it slips
local TICKS = { 0.030, 0.021, 0.013 } -- half as wide as each mark is
local INK, DARK, RED, TINT = Color3.new(0.012, 0.012, 0.012), Color3.new(0.004, 0.004, 0.004), Color3.new(0.95, 0.16, 0.08), Color3.new(0.05, 0.1, 0.16)

local gui: any, tube: any, shade: any, lip: any, stroke: any, dot: any = nil, nil, nil, nil, nil, nil
local sides: { any }, lines: { any }, ticks: { any } = {}, {}, {}
local seen: any, list: { number } = nil, {}
local fresh = 0 -- frames since the last update

local function smoothstep(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- A round picture: paint gives a colour and how solid it is, by how far from the middle (1 is the edge).
local function round(size: number, paint: (number) -> (Color3, number)): any
	local label = Instance.new("ImageLabel") :: any
	label.BackgroundTransparency, label.BorderSizePixel, label.AnchorPoint = 1, 0, Vector2.new(0.5, 0.5)
	label.Parent = gui
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(size, size) })
	if not image then
		warn("No room for the picture of the scope")
		return label
	end
	local data = buffer.create(size * size * 4)
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local c, a = paint(math.sqrt((x + 0.5 - size / 2) ^ 2 + (y + 0.5 - size / 2) ^ 2) / (size / 2))
			local o = (y * size + x) * 4
			buffer.writeu8(data, o, math.round(c.R * 255))
			buffer.writeu8(data, o + 1, math.round(c.G * 255))
			buffer.writeu8(data, o + 2, math.round(c.B * 255))
			buffer.writeu8(data, o + 3, math.round(a * 255))
		end
	end
	image:WritePixelsBuffer(Vector2.zero, image.Size, data)
	label.ImageContent = Content.fromObject(image)
	return label
end

local function bar(colour: Color3): any
	local f = Instance.new("Frame") :: any
	f.BackgroundColor3, f.BorderSizePixel = colour, 0
	f.Parent = gui
	return f
end

-- Call once. parent: the PlayerGui. It lies under the rest of the screen.
function scope.start(parent: Instance)
	gui = Instance.new("ScreenGui")
	gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "Scope", true, false, 0, false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- what is made later lies on top
	for i = 1, 7 do lines[i] = bar(INK) end
	for i in TICKS do ticks[i] = bar(INK) end
	shade = round(128, function(r) return DARK, smoothstep(0.8, 1, r * WIDE) * 0.97 end)
	-- A faint tint at the edge of the glass, then the tube.
	tube = round(256, function(r)
		local at = r / HOLE
		if at > 1 then return DARK, 1 end
		return TINT, smoothstep(0.72, 0.95, at) * 0.16
	end)
	for i = 1, 4 do sides[i] = bar(DARK) end
	lip = Instance.new("Frame")
	lip.BackgroundTransparency, lip.BorderSizePixel, lip.AnchorPoint = 1, 0, Vector2.new(0.5, 0.5)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = lip
	stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	local light = Instance.new("UIGradient") -- lit from above
	light.Rotation = 90
	light.Color = ColorSequence.new(Color3.new(0.077, 0.084, 0.098), Color3.new(0.033, 0.036, 0.042))
	light.Parent = stroke
	stroke.Parent = lip
	lip.Parent = gui
	dot = bar(RED)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	for i, f in gui:GetChildren() do if f:IsA("GuiObject") then f.ZIndex = i end end
	gui.Parent = parent
	-- Nobody calls update behind the menu: then it goes away by itself.
	RunService.Heartbeat:Connect(function()
		fresh += 1
		if fresh > 3 and gui.Enabled then gui.Enabled = false end
	end)
end

-- From corner to corner, in pixels from the middle of the screen.
local function put(f: any, mx: number, my: number, x0: number, y0: number, x1: number, y1: number)
	f.Position = UDim2.fromOffset(mx + x0, my + y0)
	f.Size = UDim2.fromOffset(math.max(0, x1 - x0), math.max(0, y1 - y0))
end

-- Every frame, after firstPerson.update. third: 1 when the camera looks over the shoulder.
function scope.update(_dt: number, p, third: number)
	fresh = 0
	local spec = p.weapon and gunSpec(p.weapon.id, p.weapon.mode)
	local blend, turnX, turnY, kick = firstPerson.scope()
	local on = blend > 0.001 and third < 0.5 and spec ~= nil and spec.scope ~= nil
	if gui.Enabled ~= on then gui.Enabled = on end
	if not on then return end
	if seen ~= spec then seen, list = spec, marks.list(spec, Config.camera.fov, Config.bullets) end

	local size = gui.AbsoluteSize
	local mx, my, half = size.X / 2, size.Y / 2, size.Y / 2
	local R = (0.47 + (0.93 - 0.47) * blend) * half
	local clear = 1 - smoothstep(0, 0.55, blend)
	local middle = UDim2.fromOffset(mx, my)

	local wide = R / HOLE
	tube.Position, tube.Size, tube.ImageTransparency = middle, UDim2.fromOffset(wide * 2, wide * 2), clear
	put(sides[1], mx, my, -mx, -my, -wide + 1, my)
	put(sides[2], mx, my, wide - 1, -my, mx, my)
	put(sides[3], mx, my, -wide + 1, -my, wide - 1, -wide + 1)
	put(sides[4], mx, my, -wide + 1, wide - 1, wide - 1, my)
	for _, f in sides do f.BackgroundTransparency = clear end
	-- The lip also covers the soft edge of the tube's picture.
	lip.Position, lip.Size = middle, UDim2.fromOffset(R * 2, R * 2)
	stroke.Thickness, stroke.Transparency = math.max(2, 0.012 * half), clear

	-- The cross stays on the exact middle, where bullets go; only the shadow slips.
	local x, y = turnX * 1.6, -turnY * 1.6 - kick * 1.1
	local far = math.sqrt(x * x + y * y)
	if far > 0.35 then x, y = x * 0.35 / far, y * 0.35 / far end
	shade.Position = UDim2.fromOffset(mx - x * half, my + y * half)
	shade.Size, shade.ImageTransparency = UDim2.fromOffset(R * WIDE * 2, R * WIDE * 2), clear

	local thin, gap, post, from = math.max(0.5, math.round(half / 540) / 2), 0.022 * half, 0.0065 * half, math.min(R, 0.4 * half)
	put(lines[1], mx, my, -from, -thin, -gap, thin)
	put(lines[2], mx, my, gap, -thin, from, thin)
	put(lines[3], mx, my, -thin, -R, thin, -gap)
	put(lines[4], mx, my, -thin, gap, thin, from)
	put(lines[5], mx, my, -R, -post, -from, post)
	put(lines[6], mx, my, from, -post, R, post)
	put(lines[7], mx, my, -post, from, post, R)
	local ink = 1 - 0.93 * (1 - clear)
	for _, f in lines do f.BackgroundTransparency = ink end
	for i, f in ticks do
		local at = (list[i] or 9) * half
		f.Visible = at < R
		put(f, mx, my, -TICKS[i] * half, at - thin, TICKS[i] * half, at + thin)
		f.BackgroundTransparency = ink
	end
	local red = math.max(3, math.round(half / 135))
	dot.Position, dot.Size, dot.BackgroundTransparency = middle, UDim2.fromOffset(red, red), clear
end

return scope
