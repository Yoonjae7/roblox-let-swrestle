-- The two bodies: takes the pose from shared/moves/poser and puts it on the bones.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local moves = require(Shared.moves.index)
local read = require(Shared.moves.read)
local poser = require(Shared.moves.poser)
local build = require(script.Parent.build)

local fighters = {}

local HAND, THIGH = table.find(read.BONES, "handR") :: number, table.find(read.BONES, "thighR") :: number

local LOOKS = { player = "player", bot = "flint" } -- who wears what
local bodies: { [string]: any } = {}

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

function fighters.build(world: Instance)
	for id, look in LOOKS do
		local folder = Instance.new("Folder")
		folder.Name = id
		local body = { parts = {}, folder = folder, pose = poser.new(), gun = gunFor("pistol", folder), hidden = false, root = CFrame.identity, muzzle = Vector3.zero }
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

function fighters.update(dt: number, m, places, me: string, close: boolean)
	poser.update(dt, m, bodies.player.pose, bodies.bot.pose, places)
	for id, b in bodies do
		local pose = b.pose
		local r, h, turns = pose.root, pose.hips, pose.turns
		local root = CFrame.new(r.x * STUDS, r.y * STUDS, r.z * STUDS) * CFrame.Angles(0, r.yaw, 0)
		b.root = root
		hide(b, id == me and close)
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
end

-- Follows the bones by hand, since a Bone only knows its place once it has been drawn.
function fighters.holdGun(b, at: string)
	local g = b.gun
	local show = at ~= "none"
	if g.shown ~= show then
		g.shown = show
		for _, p in g.parts do p.part.Transparency = if show then 0 else 1 end
	end
	if not show then return end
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
