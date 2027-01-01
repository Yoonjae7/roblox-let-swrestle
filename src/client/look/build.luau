--!strict
-- Builds models from src/shared/models: a tree of parts, with bones and sharp-pixel pictures.
-- Nothing is uploaded, the numbers in the scripts become meshes when the game starts.
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local models = Shared:WaitForChild("models")
local STUDS = require(Shared.units).STUDS

local build = {}

local function open(name: string): (any, buffer)
	local file = require(models:WaitForChild(name)) :: any
	local text = { file.data }
	for i = 2, file.about.pieces do table.insert(text, require(models:WaitForChild(`{name}_{i}`)) :: any) end
	local packed = EncodingService:Base64Decode(buffer.fromstring(table.concat(text)))
	return file.about, EncodingService:DecompressBuffer(packed, Enum.CompressionAlgorithm.Zstd)
end

-- The finished copy takes much less memory than the one that can still be changed.
local function finished(object: any): Content
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(object))
	if result ~= Enum.CreateContentResult.Success then
		warn("A model stays in its big form:", result)
		return Content.fromObject(object)
	end
	object:Destroy()
	return content
end

local pictures: { [string]: Content | false } = {}
function build.picture(name: string): Content?
	if pictures[name] == nil then
		if models:FindFirstChild(name) then
			local about, bytes = open(name)
			local image = AssetService:CreateEditableImage({ Size = Vector2.new(about.width, about.height) })
			if image then
				image:WritePixelsBuffer(Vector2.zero, image.Size, bytes)
				pictures[name] = Content.fromObject(image) -- a skin only takes this form
			else -- a published game gets little memory for these; Studio has no limit
				warn("No memory left for the picture", name)
				pictures[name] = false
			end
		else
			pictures[name] = false
		end
	end
	return pictures[name] or nil
end

-- Which pixels shine by themselves: all of them, or with a name only those of that picture you can't see through.
local masks: { [string]: Content | false } = {}
function build.shining(name: string?): Content?
	local key = name or ""
	if masks[key] == nil then
		masks[key] = false
		local size, pixels = Vector2.new(4, 4), nil
		if name then
			local about, bytes = open(name)
			size, pixels = Vector2.new(about.width, about.height), bytes
		end
		local count = size.X * size.Y
		local white = buffer.create(count * 4)
		for i = 0, count - 1 do
			local a = if pixels then buffer.readu8(pixels, i * 4 + 3) else 255
			buffer.writeu32(white, i * 4, 0xff000000 + a * 0x10101)
		end
		local image = AssetService:CreateEditableImage({ Size = size })
		if image then
			image:WritePixelsBuffer(Vector2.zero, size, white)
			masks[key] = Content.fromObject(image)
		end
	end
	return masks[key] or nil
end

-- The light that comes from everywhere. The map has it painted on, so only fighters, hands and guns get it.
build.FILL, build.FILL_COLOUR = 0.58, Color3.new(0.95, 0.95, 1)

local skins: { [string]: SurfaceAppearance } = {}
-- Colour and roughness together, with square pixels up close.
function build.skin(name: string): SurfaceAppearance
	if not skins[name] then
		local maps: any = { ColorMap = build.picture(`{name}-colour`) or build.picture(name) }
		maps.RoughnessMap = build.picture(`{name}-rough`)
		if maps.ColorMap then maps.EmissiveMask = build.shining() end
		local skin = if next(maps) then AssetService:CreateSurfaceAppearanceAsync(maps) else Instance.new("SurfaceAppearance")
		skin.ResampleMode = Enum.ResamplerMode.Pixelated
		skin.EmissiveStrength, skin.EmissiveTint = build.FILL, build.FILL_COLOUR
		skins[name] = skin
	end
	return skins[name]:Clone()
end

-- One mesh out of the packed bytes. Returns its content, its middle, and where the next one starts.
local function readMesh(about: any, e: any, bytes: buffer, from: number, STUDS: number): (Content, Vector3, number)
	local mesh = AssetService:CreateEditableMesh()
	local n, at = e.points, from
	local function unpack16(size: number, where: any, make: (number, number, number) -> any, scale: number)
		local list = table.create(n)
		local lo, span = where.lo, where.span
		for i = 0, n - 1 do
			local o = at + i * size * 2
			local a = (lo[1] + buffer.readu16(bytes, o) / 65535 * span[1]) * scale
			local b = (lo[2] + buffer.readu16(bytes, o + 2) / 65535 * span[2]) * scale
			local c = if size == 3 then (lo[3] + buffer.readu16(bytes, o + 4) / 65535 * span[3]) * scale else 0
			list[i + 1] = make(a, b, c)
		end
		at += n * size * 2
		return list
	end
	-- Roblox places a mesh by its middle, so the points are counted from there.
	local lo, span = e.at.lo, e.at.span
	local middle = Vector3.new(lo[1] + span[1] / 2, lo[2] + span[2] / 2, lo[3] + span[3] / 2) * STUDS
	local points = unpack16(3, e.at, function(x, y, z) return Vector3.new(x, y, z) - middle end, STUDS)
	local normals = table.create(n)
	for i = 0, n - 1 do
		normals[i + 1] = Vector3.new(buffer.readi8(bytes, at + i * 3), buffer.readi8(bytes, at + i * 3 + 1), buffer.readi8(bytes, at + i * 3 + 2)).Unit
	end
	at += n * 3
	local uvs = unpack16(2, e.uv, function(u, v) return Vector2.new(u, v) end, 1)
	local colours, solid = nil, nil
	if e.painted then
		colours, solid = table.create(n), table.create(n, 1)
		for i = 0, n - 1 do
			(colours :: any)[i + 1] = Color3.fromRGB(buffer.readu8(bytes, at + i * 3), buffer.readu8(bytes, at + i * 3 + 1), buffer.readu8(bytes, at + i * 3 + 2))
		end
		at += n * 3
	end

	local V = mesh:BatchAdd(Enum.MeshAttribute.Vertex, points)
	local N = mesh:BatchAdd(Enum.MeshAttribute.Normal, normals)
	local U = mesh:BatchAdd(Enum.MeshAttribute.UV, uvs)
	local C = if colours then (mesh :: any):BatchAdd(Enum.MeshAttribute.Color, colours, solid) else nil

	if e.skinned then
		local ids, joint = {}, {}
		local place: { [string]: Vector3 } = {}
		for _, b in about.bones do
			place[b.name] = Vector3.new(b.at[1], b.at[2], b.at[3]) * STUDS + (if b.parent then place[b.parent] else Vector3.zero)
			local options: any = { Name = b.name, CFrame = CFrame.new(place[b.name] - middle), Virtual = false }
			if b.parent then options.ParentId = ids[b.parent] end
			ids[b.name] = mesh:AddBone(options)
		end
		for i, name in about.order do joint[i - 1] = ids[name] end
		for i = 0, n - 1 do
			local bones, weights = {}, {}
			for k = 0, 3 do
				local w = buffer.readu8(bytes, at + n * 4 + i * 4 + k)
				if w > 0 then
					table.insert(bones, joint[buffer.readu8(bytes, at + i * 4 + k)])
					table.insert(weights, w / 255)
				end
			end
			mesh:SetVertexBones(V[i + 1], bones)
			mesh:SetVertexBoneWeights(V[i + 1], weights)
		end
		at += n * 8
	end

	local count = e.triangles
	local faces, faceN, faceU, faceC = table.create(count), table.create(count), table.create(count), table.create(count)
	for i = 0, count - 1 do
		local a, b, c = buffer.readu16(bytes, at + i * 6) + 1, buffer.readu16(bytes, at + i * 6 + 2) + 1, buffer.readu16(bytes, at + i * 6 + 4) + 1
		faces[i + 1] = { V[a], V[b], V[c] }
		faceN[i + 1] = { N[a], N[b], N[c] }
		faceU[i + 1] = { U[a], U[b], U[c] }
		if C then faceC[i + 1] = { C[a], C[b], C[c] } end
	end
	at += count * 6
	local F = mesh:BatchAdd(Enum.MeshAttribute.Face, faces)
	mesh:BatchSetFaceAttributes(F, faceN)
	mesh:BatchSetFaceAttributes(F, faceU)
	if C then mesh:BatchSetFaceAttributes(F, faceC) end
	mesh:RemoveUnused()
	return finished(mesh), middle, at
end

export type Piece = { part: MeshPart, middle: Vector3, about: any }
export type Node = { name: string, parent: string?, rest: CFrame, pieces: { Piece } }
export type Model = { nodes: { Node }, bones: any }

local cache: { [string]: Model } = {}
-- All parts of a model, once: clone them to put them in the world. size: 2 makes everything twice as big.
function build.open(name: string, size: number?): Model
	local key = `{name}{size or 1}`
	if cache[key] then return cache[key] end
	local STUDS = STUDS * (size or 1)
	local about, bytes = open(name)
	local from = 0
	local model: Model = { nodes = {}, bones = about.bones }
	for _, n in about.nodes do
		local p, q = n.at or { 0, 0, 0 }, n.turn or { 0, 0, 0, 1 }
		local node: Node = { name = n.name, parent = n.parent, rest = CFrame.new(p[1] * STUDS, p[2] * STUDS, p[3] * STUDS, q[1], q[2], q[3], q[4]), pieces = {} }
		for _, e in n.meshes do
			local content, middle
			content, middle, from = readMesh(about, e, bytes, from, STUDS)
			local part = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
			part.Name = n.name
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part.Material = Enum.Material.SmoothPlastic
			local c = e.colour
			if c and not e.picture then part.Color = Color3.new(c[1] ^ (1 / 2.2), c[2] ^ (1 / 2.2), c[3] ^ (1 / 2.2)) end
			part.DoubleSided = e.bothSides == true
			if e.skinned then
				local made: { [string]: Bone } = {}
				for _, b in about.bones do
					local bone = Instance.new("Bone")
					bone.Name = b.name
					local offset = Vector3.new(b.at[1], b.at[2], b.at[3]) * STUDS
					bone.CFrame = CFrame.new(if b.parent then offset else offset - middle)
					bone.Parent = if b.parent then made[b.parent] else part
					made[b.name] = bone
				end
			end
			table.insert(node.pieces, { part = part, middle = middle, about = e })
			task.wait()
		end
		table.insert(model.nodes, node)
	end
	cache[key] = model
	return model
end

return build
