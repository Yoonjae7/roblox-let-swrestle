-- The two bodies: takes the pose from shared/moves/poser and puts it on the bones.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local moves = require(Shared.moves.index)
local read = require(Shared.moves.read)
local poser = require(Shared.moves.poser)
local build = require(script.Parent.build)
local arena = require(Shared.sim.world.arena)
local collision = require(Shared.sim.world.collision)

local fighters = {}

local HAND, THIGH = table.find(read.BONES, "handR") :: number, table.find(read.BONES, "thighR") :: number

local LOOKS = { player = "player", bot = "flint" } -- who wears what
local bodies: { [string]: any } = {}
local lying: { any } = {} -- a gun for each fighter's, for when it is on the floor

local function offsetOf(o): CFrame
	local a, t = o.at, o.turn
	return CFrame.new(a[1] * STUDS, a[2] * STUDS, a[3] * STUDS, t[1], t[2], t[3], t[4])
end
local GUN = { hand = offsetOf(moves.gun.hand), thigh = offsetOf(moves.gun.thigh) }

-- A gun as stiff parts that follow one place.
local function gunFor(name: string, parent: Instance)
	local places: { [string]: CFrame }, parts = {}, {}
	local front = Vector3.zero
	for _, n in build.open(name).nodes do
		local at = (if n.parent then places[n.parent] else CFrame.identity) * n.rest
		places[n.name] = at
		for _, piece in n.pieces do
			local part = piece.part:Clone()
			if piece.about.picture or piece.about.material == "paint" then build.skin(name).Parent = part end
			part.CastShadow = false
			part.Parent = parent
			local offset = at * CFrame.new(piece.middle)
			if offset.Z - part.Size.Z / 2 < front.Z then front = Vector3.new(0, offset.Y, offset.Z - part.Size.Z / 2) end
			table.insert(parts, { part = part, offset = offset })
		end
	end
	return { parts = parts, front = front, shown = true }
end

-- A dark spot on the floor: real shadows don't show on a yard that shines by itself.
local function shadow(parent: Instance): { Part }
	local rings = {}
	for i, wide in { 1.05, 0.7 } do
		local p = Instance.new("Part")
		p.Name, p.Shape, p.Size = "Shadow", Enum.PartType.Cylinder, Vector3.new(0.02, wide * STUDS, wide * STUDS)
		p.Color, p.Material, p.Transparency = Color3.fromRGB(12, 8, 20), Enum.Material.SmoothPlastic, 0.62
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Parent = parent
		rings[i] = p
	end
	return rings
end

-- The same gun on its side, turning round its own middle, as the web game lays it down.
local function lyingGun(name: string, parent: Instance)
	local g: any = gunFor(name, parent)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in g.parts do
		local half = p.part.Size / 2
		for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
			local corner = p.offset * (half * Vector3.new(x, y, z))
			low, high = low:Min(corner), high:Max(corner)
		end end end
	end
	local size = high - low
	g.laid = CFrame.new(0, size.X / 2 + 0.012 * STUDS, 0) * CFrame.Angles(-math.pi / 2 + 0.12, 0, 0) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(-(low + high) / 2)
	g.lift = 0
	return g
end

function fighters.build(world: Instance)
	for id, look in LOOKS do
		local folder = Instance.new("Folder")
		folder.Name = id
		local body = { parts = {}, folder = folder, pose = poser.new(), gun = gunFor("pistol", folder), hidden = false, shadow = shadow(folder), root = CFrame.identity, muzzle = Vector3.zero }
		for _, n in build.open(look).nodes do
			for _, piece in n.pieces do
				local part = piece.part:Clone()
				build.skin(look).Parent = part
				local bones = {}
				for i, name in read.BONES do bones[i] = part:FindFirstChild(name, true) end
				-- hips: from where the hips rest, back to the fighter's root.
				table.insert(body.parts, { part = part, middle = CFrame.new(piece.middle), bones = bones, hips = bones[1].CFrame:Inverse() * CFrame.new(-piece.middle) })
				part.Parent = folder
			end
		end
		folder.Parent = world
		bodies[id] = body
	end
	local floor = Instance.new("Folder")
	floor.Name = "Lying"
	for i = 1, 2 do lying[i] = lyingGun("pistol", floor) end
	floor.Parent = world
end

function fighters.reset()
	for _, b in bodies do b.pose:reset() end
end

function fighters.handle(e, m, _me: string)
	for _, b in bodies do b.pose:handle(e, m) end
end

-- The end of the barrel of the gun in someone's hand, in metres.
function fighters.muzzle(id: string): Vector3
	return bodies[id].muzzle
end

local function hide(b, hidden: boolean)
	if b.hidden == hidden then return end
	b.hidden = hidden
	for _, p in b.parts do p.part.LocalTransparencyModifier = if hidden then 1 else 0 end
end

local function showGun(g, show: boolean)
	if g.shown == show then return end
	g.shown = show
	for _, p in g.parts do p.part.Transparency = if show then 0 else 1 end
end

-- Thrown guns, in the air and on the floor. The one you would pick up rises a little.
local function layGuns(dt: number, m, me: string)
	for i, g in lying do
		local item = m.items[i]
		local there = item ~= nil and item.kind == "gun" and item.weapon ~= nil
		showGun(g, there)
		if not there then continue end
		local want = if m[me].near == item then 0.05 + math.sin(os.clock() * 4) * 0.006 else 0
		g.lift += (want - g.lift) * (1 - math.exp(-14 * dt))
		local tumble = item.tumble or 0
		local up = g.lift + (if item.flying then math.abs(math.sin(tumble)) * 0.08 else 0)
		local at = CFrame.new(item.pos.x * STUDS, (item.pos.y + up) * STUDS, item.pos.z * STUDS) * CFrame.Angles(0, item.turn or 0, 0) * CFrame.Angles(tumble, 0, 0) * g.laid
		for _, p in g.parts do p.part.CFrame = at * p.offset end
	end
end

function fighters.update(dt: number, m, places, me: string, close: boolean)
	poser.update(dt, m, bodies.player.pose, bodies.bot.pose, places)
	for id, b in bodies do
		local pose = b.pose
		local r, h, turns = pose.root, pose.hips, pose.turns
		local root = CFrame.new(r.x * STUDS, r.y * STUDS, r.z * STUDS) * CFrame.Angles(0, r.yaw, 0)
		b.root = root
		hide(b, id == me and close)
		local hips = root * Vector3.new(h.x * STUDS, h.y * STUDS, h.z * STUDS) / STUDS
		local floor = collision.findGround({ x = hips.X, y = math.max(0, r.y), z = hips.Z }, 0.1, arena.current.boxes, 0.3).height
		local high = math.clamp((hips.Y - floor - 0.95) / 1.5, 0, 1) -- fainter under a jump
		for i, ring in b.shadow do
			ring.Transparency = 0.62 + 0.3 * high
			ring.CFrame = CFrame.new(hips.X * STUDS, (floor + 0.008 + i * 0.006) * STUDS, hips.Z * STUDS) * CFrame.Angles(0, 0, math.pi / 2)
		end
		for _, p in b.parts do
			p.part.CFrame = root * p.middle
			for i, bone in p.bones do
				local o = (i - 1) * 4
				-- Every bone rests unturned, so its turn is the whole transform. Only the hips also move.
				if i == 1 then
					bone.Transform = p.hips * CFrame.new(h.x * STUDS, h.y * STUDS, h.z * STUDS, turns[1], turns[2], turns[3], turns[4])
				else
					bone.Transform = CFrame.new(0, 0, 0, turns[o + 1], turns[o + 2], turns[o + 3], turns[o + 4])
				end
			end
		end
		fighters.holdGun(b, if id == me and close then "none" else pose.gunAt)
	end
	layGuns(dt, m, me)
end

-- Follows the bones by hand, since a Bone only knows its place once it has been drawn.
function fighters.holdGun(b, at: string)
	local g = b.gun
	showGun(g, at ~= "none")
	if at == "none" then return end
	local bones = b.parts[1].bones
	local bone: Bone? = bones[if at == "hand" then HAND else THIGH]
	local place = CFrame.identity
	while bone and bone:IsA("Bone") do
		place = bone.CFrame * bone.Transform * place
		bone = bone.Parent :: any
	end
	place = b.parts[1].part.CFrame * place * GUN[at]
	for _, p in g.parts do p.part.CFrame = place * p.offset end
	b.muzzle = (place * g.front) / STUDS
end

return fighters
