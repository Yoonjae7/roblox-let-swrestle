-- Enough of Roblox's 3D side to run src/client/look without Studio, see tools/lookRun.mjs: vectors, places,
-- and parts that only remember what was set. Nothing is drawn. A wrong property name or a bad number is an error.
local fake = { now = 100, made = 0 }
local env: any = {}
local function good(n) return type(n) == "number" and n == n and math.abs(n) < 1e6 end

local V2 = {}
V2.__index = V2
local function v2(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, V2) end
env.Vector2 = { new = v2, zero = v2(0, 0), one = v2(1, 1) }

local V3 = {}
local function v3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3) end
V3.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
	if k == "Unit" then local m = 1 / v.Magnitude return v3(v.X * m, v.Y * m, v.Z * m) end
	return rawget(V3, k) or error(`Vector3 has no {k}`)
end
V3.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
	if type(a) == "number" then return v3(b.X * a, b.Y * a, b.Z * a) elseif type(b) == "number" then return v3(a.X * b, a.Y * b, a.Z * b) end
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, n) return v3(a.X / n, a.Y / n, a.Z / n) end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
function V3:Dot(b) return self.X * b.X + self.Y * b.Y + self.Z * b.Z end
function V3:Cross(b) return v3(self.Y * b.Z - self.Z * b.Y, self.Z * b.X - self.X * b.Z, self.X * b.Y - self.Y * b.X) end
function V3:Min(b) return v3(math.min(self.X, b.X), math.min(self.Y, b.Y), math.min(self.Z, b.Z)) end
function V3:Max(b) return v3(math.max(self.X, b.X), math.max(self.Y, b.Y), math.max(self.Z, b.Z)) end
env.Vector3 = { new = v3, zero = v3(), one = v3(1, 1, 1), xAxis = v3(1, 0, 0), yAxis = v3(0, 1, 0), zAxis = v3(0, 0, 1) }

local CF = {}
local function raw(p, x, y, z) return setmetatable({ p = p, x = x, y = y, z = z }, CF) end -- x, y, z: where its axes point
CF.__index = function(c, k)
	if k == "Position" then return c.p elseif k == "Rotation" then return raw(v3(), c.x, c.y, c.z) elseif k == "LookVector" then return -c.z elseif k == "UpVector" then return c.y elseif k == "RightVector" then return c.x end
	return rawget(CF, k) or error(`CFrame has no {k}`)
end
local function out(c, v) return c.x * v.X + c.y * v.Y + c.z * v.Z end
CF.__mul = function(a, b)
	if getmetatable(b) == V3 then return out(a, b) + a.p end
	return raw(out(a, b.p) + a.p, out(a, b.x), out(a, b.y), out(a, b.z))
end
CF.__add = function(a, v) return raw(a.p + v, a.x, a.y, a.z) end
CF.__eq = function(a, b) return a.p == b.p and a.x == b.x and a.y == b.y and a.z == b.z end
function CF:Inverse()
	local x, y, z = v3(self.x.X, self.y.X, self.z.X), v3(self.x.Y, self.y.Y, self.z.Y), v3(self.x.Z, self.y.Z, self.z.Z)
	local r = raw(v3(), x, y, z)
	return raw(-out(r, self.p), x, y, z)
end
local X, Y, Z = env.Vector3.xAxis, env.Vector3.yAxis, env.Vector3.zAxis
local function new(a, b, c, qx, qy, qz, qw)
	if a == nil then return raw(v3(), X, Y, Z) end
	if getmetatable(a) == V3 then assert(b == nil, "CFrame.new with a second point") return raw(a, X, Y, Z) end
	if not qx then return raw(v3(a, b, c), X, Y, Z) end
	local l = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
	local x, y, z, w = qx / l, qy / l, qz / l, qw / l
	return raw(v3(a, b, c), v3(1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w)), v3(2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w)), v3(2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y)))
end
local function angles(x, y, z)
	local function half(ax, ay, az, t) local s = math.sin(t / 2) return new(0, 0, 0, ax * s, ay * s, az * s, math.cos(t / 2)) end
	return half(1, 0, 0, x) * half(0, 1, 0, y) * half(0, 0, 1, z)
end
env.CFrame = {
	new = new, Angles = angles, identity = new(),
	fromMatrix = function(p, x, y, z) return raw(p, x, y, z or x:Cross(y)) end,
	lookAt = function(at, to, up)
		local z = (at - to).Unit
		local x = (up or Y):Cross(z).Unit
		return raw(at, x, z:Cross(x), z)
	end,
}
env.UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
local function udim2(a, b, c, d)
	assert(good(a) and good(b) and good(c) and good(d), "a bad place or size on the screen")
	return { X = { Scale = a, Offset = b }, Y = { Scale = c, Offset = d } }
end
env.UDim2 = { new = udim2, fromOffset = function(x, y) return udim2(0, x, 0, y) end, fromScale = function(x, y) return udim2(x, 0, y, 0) end }
env.Color3 = { new = function(r, g, b) return { R = r or 0, G = g or 0, B = b or 0 } end, fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end }
env.ColorSequence = { new = function(a, b) return { a, b } end }
env.Content = { fromObject = function(o) return o end }
env.Enum = setmetatable({}, { __index = function(all, kind)
	local list = setmetatable({}, { __index = function(t, name) local item = { Name = name } rawset(t, name, item) return item end })
	rawset(all, kind, list)
	return list
end })
env.os = { clock = os.clock }
env.task = { wait = function() end, spawn = function(f, ...) f(...) end, defer = function(f) f() end }
env.warn = function(...) print("WARNING", ...) end

-- ---- Things
local function words(list) local t = {} for w in string.gmatch(list, "%S+") do t[w] = true end return t end
local PART = "Size Color Material Transparency LocalTransparencyModifier Anchored CanCollide CanQuery CanTouch CastShadow CFrame Locked DoubleSided "
local SCREEN = "Size Position AnchorPoint BackgroundColor3 BackgroundTransparency BorderSizePixel ZIndex Visible ClipsDescendants Rotation "
local PROPS = {
	Folder = words(""), Part = words(PART .. "Shape"), MeshPart = words(PART), Bone = words("CFrame Transform"), Attachment = words("Position CFrame"),
	SurfaceAppearance = words(""), PointLight = words("Color Range Brightness Shadows Enabled"),
	SurfaceGui = words("Face Adornee SizingMode CanvasSize LightInfluence Enabled"), BillboardGui = words("Adornee Size LightInfluence Enabled"),
	ScreenGui = words("IgnoreGuiInset ResetOnSpawn DisplayOrder Enabled ZIndexBehavior AbsoluteSize"), Frame = words(SCREEN), ImageLabel = words(SCREEN .. "ImageContent ImageColor3 ImageTransparency ResampleMode"),
	UICorner = words("CornerRadius"), UIStroke = words("Color Thickness Transparency"), UIGradient = words("Rotation Color"),
}
local GUIS = { Frame = true, ImageLabel = true }
local T, methods = {}, {}
local function make(class)
	assert(PROPS[class], `no {class} here`)
	fake.made += 1
	return setmetatable({ class = class, props = { Name = class, Transparency = 0, Enabled = true, Visible = true }, kids = {} }, T)
end
T.__index = function(o, k)
	if methods[k] then return methods[k] end
	if k == "Parent" then return rawget(o, "up") end
	local v = o.props[k]
	if v ~= nil then return v end
	return error(`{o.class} has no {k} yet`)
end
T.__newindex = function(o, k, v)
	assert(not rawget(o, "gone"), `{k} set on something destroyed`)
	if k == "Parent" then
		if rawget(o, "up") then table.remove(o.up.kids, table.find(o.up.kids, o)) end
		rawset(o, "up", v)
		if v then table.insert(v.kids, o) end
		return
	end
	assert(k == "Name" or PROPS[o.class][k], `{o.class} has no {k}`)
	assert(v ~= nil, `{k} is nil`)
	if k == "CFrame" or k == "Transform" then
		assert(getmetatable(v) == CF, `{k} is no CFrame`)
		for _, a in { v.p, v.x, v.y, v.z } do assert(good(a.X) and good(a.Y) and good(a.Z), `a bad {k}`) end
		assert(math.abs(v.x.Magnitude - 1) < 1e-3 and math.abs(v.y:Dot(v.z)) < 1e-3, `a {k} that isn't square`)
	elseif k == "Size" and getmetatable(v) == V3 then assert(good(v.X) and v.X > 0 and v.Y > 0 and v.Z > 0, "a bad Size") end
	o.props[k] = v
end
function methods.Clone(o)
	local c = make(o.class)
	for k, v in o.props do c.props[k] = v end
	for _, kid in o.kids do kid:Clone().Parent = c end
	return c
end
function methods.GetChildren(o) return table.clone(o.kids) end
function methods.IsA(o, class) return o.class == class or (class == "GuiObject" and GUIS[o.class] == true) end
function methods.FindFirstChild(o, name, deep)
	for _, c in o.kids do
		if c.props.Name == name then return c end
		local f = if deep then c:FindFirstChild(name, true) else nil
		if f then return f end
	end
	return nil
end
function methods.Destroy(o) o.Parent = nil rawset(o, "gone", true) end
env.Instance = { new = make }

local beats = {}
function fake.beat() for _, f in beats do f() end end
fake.camera = { FieldOfView = 80 }
fake.pixels = 0
local services = {
	AssetService = { CreateEditableImage = function(_, o)
		fake.pixels += o.Size.X * o.Size.Y * 4
		return { Size = o.Size, WritePixelsBuffer = function(self, _, size, data)
			assert(buffer.len(data) == size.X * size.Y * 4, "wrong number of pixels")
			self.data = data
		end }
	end },
	RunService = { Heartbeat = { Connect = function(_, f) table.insert(beats, f) end } },
	Workspace = { CurrentCamera = fake.camera, BulkMoveTo = function(_, parts, places) assert(#parts == #places) for i, p in parts do p.CFrame = places[i] end end },
	ReplicatedStorage = { WaitForChild = function(_, name) return fake.folders[name] end },
}
env.game = { GetService = function(_, name) return assert(services[name], name) end }
fake.world = make("Folder")

-- Stands in for look/build.luau: the same parts from the same packed files, without their points.
function fake.builder(open, STUDS)
	local build, cache = {}, {}
	function build.open(name, size)
		local key = `{name}{size or 1}`
		if cache[key] then return cache[key] end
		local about, k, model = open(name), STUDS * (size or 1), { nodes = {} }
		for _, n in about.nodes do
			local p, q = n.at or { 0, 0, 0 }, n.turn or { 0, 0, 0, 1 }
			local node = { name = n.name, parent = n.parent, rest = new(p[1] * k, p[2] * k, p[3] * k, q[1], q[2], q[3], q[4]), pieces = {} }
			for _, e in n.meshes do
				local lo, span = e.at.lo, e.at.span
				if span[1] + span[2] + span[3] == 0 then continue end
				local part = make("MeshPart")
				part.Name, part.Size = n.name, v3(math.max(0.001, span[1] * k), math.max(0.001, span[2] * k), math.max(0.001, span[3] * k))
				local middle = v3(lo[1] + span[1] / 2, lo[2] + span[2] / 2, lo[3] + span[3] / 2) * k
				if e.skinned then
					local bones = {}
					for _, b in about.bones do
						local bone, at = make("Bone"), v3(b.at[1], b.at[2], b.at[3]) * k
						bone.Name, bone.CFrame = b.name, new(if b.parent then at else at - middle)
						bone.Parent = if b.parent then bones[b.parent] else part
						bones[b.name] = bone
					end
				end
				table.insert(node.pieces, { part = part, middle = middle, about = e })
			end
			table.insert(model.nodes, node)
		end
		cache[key] = model
		return model
	end
	function build.skin(name) open(`{name}-colour`) return make("SurfaceAppearance") end
	return build
end
return env, fake
