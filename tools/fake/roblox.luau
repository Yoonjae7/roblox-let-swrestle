-- Just enough of Roblox to run the menus without Studio: tools/screenLook.mjs puts this in front of them.
-- Gives back the things a script finds by itself (game, Instance, Vector2...) and `fake`, to press keys,
-- move the mouse, let time pass and write down what is on the screen.
local fake = { now = 100, w = 1280, h = 720, mouse = nil, touch = false, keyboard = true }
local env: any = {}

-- ---- Numbers
local V2, V3 = {}, {}
V2.__index, V3.__index = V2, V3
V2.__eq = function(a, b) return a.X == b.X and a.Y == b.Y end
env.Vector2 = { new = function(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, V2) end }
env.Vector2.zero = env.Vector2.new()
local function v3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3) end
V3.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__mul = function(a, n) return v3(a.X * n, a.Y * n, a.Z * n) end
function V3:Dot(b) return self.X * b.X + self.Y * b.Y + self.Z * b.Z end
function V3:Cross(b) return v3(self.Y * b.Z - self.Z * b.Y, self.Z * b.X - self.X * b.Z, self.X * b.Y - self.Y * b.X) end
function V3:Unit_() return self * (1 / math.sqrt(self:Dot(self))) end
env.Vector3 = { new = v3, zero = v3() }
local CF = {}
CF.__index = CF
env.CFrame = { lookAt = function(at, to)
	local back = (at - to):Unit_()
	local right = v3(0, 1, 0):Cross(back):Unit_()
	return setmetatable({ Position = at, right = right, up = back:Cross(right), back = back }, CF)
end }
function CF:PointToObjectSpace(p)
	local d = p - self.Position
	return v3(d:Dot(self.right), d:Dot(self.up), d:Dot(self.back))
end
env.UDim2 = { fromOffset = function(x, y)
	assert(x == x and y == y and math.abs(x) < 1e6 and math.abs(y) < 1e6, "a bad place or size")
	return { X = { Offset = x }, Y = { Offset = y } }
end }
env.Color3 = { fromRGB = function(r, g, b) return { r = r, g = g, b = b } end }
env.Font = { fromEnum = function(f) return f end }
env.Content = { fromObject = function(o) return { object = o } end }
env.Enum = setmetatable({}, { __index = function(all, kind)
	local list = setmetatable({}, { __index = function(t, name)
		local item = { Name = name, kind = kind }
		rawset(t, name, item)
		return item
	end })
	rawset(all, kind, list)
	return list
end })

-- ---- Time
local later = {}
env.os = { clock = function() return fake.now end }
env.task = {
	spawn = function(f, ...) local co = coroutine.create(f) assert(coroutine.resume(co, ...)) end,
	delay = function(t, f) table.insert(later, { at = fake.now + t, f = f }) end,
	defer = function(f) table.insert(later, { at = fake.now, f = f }) end,
	wait = function(t) local co = coroutine.running() table.insert(later, { at = fake.now + (t or 0), f = function() assert(coroutine.resume(co)) end }) coroutine.yield() end,
}
function fake.pass(seconds)
	local till = fake.now + seconds
	while true do
		table.sort(later, function(a, b) return a.at < b.at end)
		if not later[1] or later[1].at > till then break end
		local one = table.remove(later, 1)
		fake.now = math.max(fake.now, one.at)
		one.f()
	end
	fake.now = till
end

-- ---- Things
local function signal()
	local s = { list = {} }
	function s:Connect(f) table.insert(s.list, f) return { Disconnect = function() table.remove(s.list, table.find(s.list, f)) end } end
	function s.fire(...) for _, f in table.clone(s.list) do f(...) end end
	return s
end
local EVENTS = { MouseEnter = true, MouseLeave = true, MouseButton1Down = true, MouseButton1Up = true, Activated = true, InputBegan = true, InputChanged = true, InputEnded = true }
-- Only these may be set or read: a wrong name is an error, as in Roblox.
local GUI = { Position = 1, Size = 1, Visible = true, BackgroundColor3 = 1, BackgroundTransparency = 0, BorderSizePixel = 0, AnchorPoint = 1, Rotation = 0, ZIndex = 1 }
local PROPS = {
	Frame = {}, ScreenGui = { IgnoreGuiInset = 1, ResetOnSpawn = 1, DisplayOrder = 1, ZIndexBehavior = 1, Enabled = true },
	ImageLabel = { ImageContent = 1, ImageColor3 = 1, ImageTransparency = 0, ResampleMode = 1, ScaleType = 1 },
	TextButton = { Text = 1, AutoButtonColor = 1, Selectable = 1, Modal = 1 },
	TextLabel = { Text = 1, TextSize = 1, TextColor3 = 1, FontFace = 1, TextTruncate = 1, TextXAlignment = 1 },
}
local methods = {}
local T = {}
local function position(o)
	local x, y = 0, 0
	while o do
		local at = o.props.Position
		if at then
			local a, s = o.props.AnchorPoint, o.props.Size
			x += at.X.Offset - (if a and s then a.X * s.X.Offset else 0)
			y += at.Y.Offset - (if a and s then a.Y * s.Y.Offset else 0)
		end
		o = rawget(o, "up_")
	end
	return x, y
end
T.__index = function(o, k)
	if methods[k] then return methods[k] end
	if k == "Parent" then return rawget(o, "up_") end
	if k == "AbsolutePosition" then local x, y = position(o) return env.Vector2.new(x, y) end
	if EVENTS[k] then
		if not o.events[k] then o.events[k] = signal() end
		return o.events[k]
	end
	local v = o.props[k]
	if v ~= nil then return v end
	for _, c in o.kids do if c.props.Name == k then return c end end
	return error(`{k} is not a part of {o.class}`)
end
T.__newindex = function(o, k, v)
	assert(not rawget(o, "gone"), `{k} set on something destroyed`)
	if k == "Parent" then
		if rawget(o, "up_") then table.remove(o.up_.kids, table.find(o.up_.kids, o)) end
		rawset(o, "up_", v)
		if v then table.insert(v.kids, o) end
		return
	end
	assert(k == "Name" or PROPS[o.class][k] or o.class ~= "ScreenGui" and GUI[k], `{o.class} has no {k}`)
	assert(v ~= nil, `{k} is nil`)
	o.props[k] = v
end
local function new(class)
	assert(PROPS[class] or class == "Folder", `no {class} here`)
	return setmetatable({ class = class, props = { Name = class }, kids = {}, events = {} }, T)
end
function methods.Destroy(o)
	for _, c in table.clone(o.kids) do c:Destroy() end
	o.Parent = nil
	rawset(o, "gone", true)
end
function methods.ClearAllChildren(o) for _, c in table.clone(o.kids) do c:Destroy() end end
function methods.GetDescendants(o)
	local all = {}
	local function add(x) for _, c in x.kids do table.insert(all, c) add(c) end end
	add(o)
	return all
end
env.Instance = { new = new }

-- ---- Services
fake.images, fake.most = 0, 0 -- pictures in memory now, and at most
local resized = signal()
fake.camera = { FieldOfView = 70, CFrame = env.CFrame.lookAt(v3(0, 5, 10), v3(0, 5, 0)), GetPropertyChangedSignal = function() return resized end }
setmetatable(fake.camera, { __index = function(_, k) return if k == "ViewportSize" then env.Vector2.new(fake.w, fake.h) else nil end })
local keys = { InputBegan = signal(), InputChanged = signal(), InputEnded = signal() }
setmetatable(keys, { __index = function(_, k) return if k == "TouchEnabled" then fake.touch elseif k == "KeyboardEnabled" then fake.keyboard else nil end })
local services = {
	AssetService = { CreateEditableImage = function(_, o)
		fake.images += 1
		fake.most = math.max(fake.most, fake.images)
		assert(o.Size.X >= 1 and o.Size.Y >= 1 and o.Size.X <= 1024 and o.Size.Y <= 1024, "a picture of a bad size")
		return { Size = o.Size, WritePixelsBuffer = function(self, _, size, data)
			assert(buffer.len(data) == size.X * size.Y * 4, "wrong number of pixels")
			self.data = data
		end, Destroy = function(self)
			self.data = nil
			fake.images -= 1
		end }
	end },
	GuiService = { GetGuiInset = function() return env.Vector2.new(0, 58), env.Vector2.zero end },
	UserInputService = keys,
	Workspace = { CurrentCamera = fake.camera },
	ReplicatedStorage = { WaitForChild = function(_, name) return fake.folders[name] end },
}
env.game = { GetService = function(_, name) return assert(services[name], name) end }
env.Workspace, env.workspace = services.Workspace, services.Workspace
fake.gui = setmetatable({ class = "Folder", props = { Name = "PlayerGui" }, kids = {}, events = {} }, T)

-- ---- What a person does
local MOUSE = env.Enum.UserInputType
function fake.press(name, taken) keys.InputBegan.fire({ KeyCode = env.Enum.KeyCode[name], UserInputType = MOUSE.Keyboard }, taken == true) end
function fake.resize(w, h)
	fake.w, fake.h = w, h
	resized.fire()
	fake.pass(0.3)
end
-- Everything that can be seen, back to front: f(thing, x, y, w, h).
local function each(f)
	local guis = table.clone(fake.gui.kids)
	table.sort(guis, function(a, b) return (a.props.DisplayOrder or 0) < (b.props.DisplayOrder or 0) end)
	local function visit(o)
		if o.props.Visible == false then return end
		if o.class ~= "ScreenGui" then
			local x, y = position(o)
			local s = assert(o.props.Size, `{o.class} without a size`)
			f(o, x, y, s.X.Offset, s.Y.Offset)
		end
		for _, c in o.kids do visit(c) end
	end
	for _, g in guis do if g.props.Enabled then visit(g) end end
end
local function under(x, y)
	local hit
	each(function(o, ox, oy, w, h) if o.class == "TextButton" and x >= ox and y >= oy and x < ox + w and y < oy + h then hit = o end end)
	return hit
end
function fake.move(x, y)
	local was, is = fake.over, under(x, y)
	fake.mouse, fake.over = { x, y }, is
	if was ~= is then
		if was and not rawget(was, "gone") then was.MouseLeave.fire() end
		if is then is.MouseEnter.fire() end
	end
	keys.InputChanged.fire({ UserInputType = MOUSE.MouseMovement, Position = v3(x, y) }, false)
end
function fake.down(x, y)
	fake.move(x, y)
	local o, i = fake.over, { UserInputType = MOUSE.MouseButton1, KeyCode = env.Enum.KeyCode.Unknown, Position = v3(x, y) }
	if o then
		o.MouseButton1Down.fire()
		o.InputBegan.fire(i)
	end
	keys.InputBegan.fire(i, o ~= nil)
end
function fake.up()
	local o = fake.over
	if o and not rawget(o, "gone") then o.MouseButton1Up.fire() end
	keys.InputEnded.fire({ UserInputType = MOUSE.MouseButton1, KeyCode = env.Enum.KeyCode.Unknown, Position = v3() }, false)
	if o and not rawget(o, "gone") then o.Activated.fire() end
end
function fake.click(x, y)
	fake.down(x, y)
	fake.up()
end

-- ---- What is on the screen, for the tool to paint
local function hex(b)
	local out = {}
	for i = 0, buffer.len(b) - 1, 4 do table.insert(out, string.format("%08x", buffer.readu32(b, i))) end
	return table.concat(out)
end
local sent = {}
function fake.look(name)
	print(`LOOK {name} {fake.w} {fake.h}`)
	each(function(o, x, y, w, h)
		local p = o.props
		local see = p.BackgroundTransparency or 0
		if see < 1 then
			local c = p.BackgroundColor3
			print(`BOX {x} {y} {w} {h} {c.r} {c.g} {c.b} {1 - see}`)
		end
		if o.class == "ImageLabel" then
			local image = p.ImageContent.object
			assert(image.data, "a picture on the screen that was thrown away")
			if not sent[image] then
				sent[image] = (fake.sent or 0) + 1
				fake.sent = sent[image]
				print(`IMAGE {sent[image]} {image.Size.X} {image.Size.Y} {hex(image.data)}`)
			end
			local c = p.ImageColor3 or { r = 255, g = 255, b = 255 }
			print(`PICTURE {sent[image]} {x} {y} {w} {h} {c.r} {c.g} {c.b} {1 - (p.ImageTransparency or 0)} {p.Rotation or 0}`)
		elseif o.class == "TextLabel" then
			print(`TEXT {x} {y} {w} {h} {p.Text}`)
		end
	end)
	print("END")
end

return env, fake
