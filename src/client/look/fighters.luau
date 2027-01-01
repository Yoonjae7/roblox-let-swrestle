-- The two bodies: takes the pose from shared/moves/poser, the guns on it from shared/carry/hold,
-- and puts them on the bones.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local read = require(Shared.moves.read)
local poser = require(Shared.moves.poser)
local hold = require(Shared.carry.hold)
local build = require(script.Parent.build)
local worldGun = require(script.Parent.worldGun)
local arena = require(Shared.sim.world.arena)
local collision = require(Shared.sim.world.collision)

local fighters = {}

local LOOKS = { player = "player", bot = "flint" } -- who wears what, until fighters.dress says otherwise
local SIZE = 1.16 -- hands and guns on a body are a little big
local bodies: { [string]: any } = {}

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

-- One body model for one side. Made the first time that side wears it.
local function model(look: string, folder: Instance)
	local made = { look = look, folder = Instance.new("Folder"), parts = {}, hidden = false }
	made.folder.Name = look
	for _, n in build.open(look).nodes do
		for _, piece in n.pieces do
			local part = piece.part:Clone()
			build.skin(look).Parent = part
			local bones = {}
			for i, name in read.BONES do bones[i] = part:FindFirstChild(name, true) end
			-- hips: from where the hips rest, back to the fighter's root.
			table.insert(made.parts, { part = part, middle = CFrame.new(piece.middle), bones = bones, hips = bones[1].CFrame:Inverse() * CFrame.new(-piece.middle) })
			part.Parent = made.folder
		end
	end
	return made
end

-- Changes who the side `id` ("player" or "bot") looks like: "player", "flint", "reed" or "slab".
-- The first time it waits a moment while that body is made; after that it is free.
function fighters.dress(id: string, look: string)
	local b = bodies[id]
	if not b then
		LOOKS[id] = look
		return
	end
	b.wants = look
	if b.body and b.body.look == look then return end
	local made = b.models[look]
	if not made then
		made = model(look, b.folder)
		b.models[look] = b.models[look] or made
		made = b.models[look]
		if b.wants ~= look then return end -- changed again meanwhile
	end
	if b.body then b.body.folder.Parent = nil end -- only what is worn is in the world
	made.folder.Parent = b.folder
	b.body = made
end

function fighters.build(world: Instance)
	for id, look in LOOKS do
		local folder = Instance.new("Folder")
		folder.Name = id
		local b = { folder = folder, models = {}, body = nil :: any, wants = look, pose = poser.new(), hold = hold.new(), guns = {}, shadow = shadow(folder), root = CFrame.identity, muzzle = Vector3.zero }
		for _, gun in worldGun.IDS do b.guns[gun] = worldGun.make(gun, SIZE, folder) end
		bodies[id] = b
		fighters.dress(id, look)
		folder.Parent = world
	end
end

function fighters.reset()
	for _, b in bodies do
		b.pose:reset()
		hold.reset(b.hold)
	end
end

function fighters.handle(e, m, _me: string)
	for _, b in bodies do b.pose:handle(e, m) end
end

-- The end of the barrel of the gun in someone's hand, in metres.
function fighters.muzzle(id: string): Vector3
	return bodies[id].muzzle
end

local function hide(body, hidden: boolean)
	if body.hidden == hidden then return end
	body.hidden = hidden
	for _, p in body.parts do p.part.LocalTransparencyModifier = if hidden then 1 else 0 end
end

function fighters.update(dt: number, m, places, me: string, close: boolean)
	poser.update(dt, m, bodies.player.pose, bodies.bot.pose, places)
	for id, b in bodies do
		local pose = b.pose
		hold.update(b.hold, dt, m[id], pose)
		local r, h, turns = pose.root, pose.hips, b.hold.turns
		local root = CFrame.new(r.x * STUDS, r.y * STUDS, r.z * STUDS) * CFrame.Angles(0, r.yaw, 0)
		b.root = root
		local unseen = id == me and close
		hide(b.body, unseen)
		local hips = root * Vector3.new(h.x * STUDS, h.y * STUDS, h.z * STUDS) / STUDS
		local floor = collision.findGround({ x = hips.X, y = math.max(0, r.y), z = hips.Z }, 0.1, arena.current.boxes, 0.3).height
		local high = math.clamp((hips.Y - floor - 0.95) / 1.5, 0, 1) -- fainter under a jump
		for i, ring in b.shadow do
			ring.Transparency = 0.62 + 0.3 * high
			ring.CFrame = CFrame.new(hips.X * STUDS, (floor + 0.008 + i * 0.006) * STUDS, hips.Z * STUDS) * CFrame.Angles(0, 0, math.pi / 2)
		end
		for _, p in b.body.parts do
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
		fighters.holdGun(b, if unseen then "none" else "all")
	end
end

-- Every gun of a body where shared/carry/hold has put it. at: "none" draws none of them.
function fighters.holdGun(b, at: string)
	for id, gun in b.guns do
		local g = b.hold.guns[id]
		if not g or not g.shown then
			worldGun.hide(gun)
			continue
		end
		local place = b.root * CFrame.new(g.x * STUDS, g.y * STUDS, g.z * STUDS, g.qx, g.qy, g.qz, g.qw)
		if b.hold.held == g then b.muzzle = (place * gun.muzzle) / STUDS end
		if at == "none" then worldGun.hide(gun) else worldGun.place(gun, place, g.magazineOut) end
	end
end

return fighters
