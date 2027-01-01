-- What lies around: the guns and boxes of bullets on the table, and guns that were thrown.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local build = require(script.Parent.build)
local worldGun = require(script.Parent.worldGun)

local items = {}

local SIZE = 1.3 -- guns lying in the world are a little big, like the fighters
local AWAY = CFrame.new(0, -400, 0)
local folder: Instance? = nil
local guns: { [string]: { any } } = {} -- a few of each, moved to wherever one lies
local boxes: { [string]: any } = {}
local lifts: { number } = {} -- how far each thing has risen, by its place in the list
local used: { [string]: number } = {}
local time = 0

local function another(id: string)
	local g = worldGun.make(id, SIZE, folder :: Instance) :: any
	-- On its right side, top away from you, muzzle to the left, around its own middle.
	local wide = g.high - g.low
	g.laid = CFrame.new(0, wide.X / 2 + 0.012 * STUDS, 0) * CFrame.Angles(-math.pi / 2 + 0.12, 0, 0) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(-(g.low + g.high) / 2)
	table.insert(guns[id], g)
	return g
end

-- One model with all three boxes in it, each named after its bullets.
local function ammoBoxes()
	for _, n in build.open("ammo").nodes do
		local made = { parts = {}, there = false, at = AWAY }
		for _, piece in n.pieces do
			local part = piece.part:Clone()
			build.skin("ammo").Parent = part
			part.CastShadow = false
			part.CFrame = AWAY
			part.Parent = folder
			table.insert(made.parts, { part = part, offset = n.rest * CFrame.new(piece.middle) })
		end
		boxes[n.name] = made
	end
end

local function putBox(b, at: CFrame)
	if b.at == at then return end
	b.at = at
	for _, p in b.parts do p.part.CFrame = if at == AWAY then AWAY else at * p.offset end
end

-- Makes everything once, so nothing hitches when a gun is first put down.
function items.build(world: Instance)
	folder = Instance.new("Folder");
	(folder :: Instance).Name = "Items"
	for _, id in worldGun.IDS do
		guns[id] = {}
		for _ = 1, if id == "pistol" then 2 else 1 do another(id) end -- both fighters start with a pistol
	end
	ammoBoxes();
	(folder :: Instance).Parent = world
end

function items.reset()
	table.clear(lifts)
end

-- Every frame. me: whose reach counts, "player" or "bot".
function items.update(dt: number, m, me: string, _view: CFrame?)
	time += dt
	table.clear(used)
	local near, k = m[me].near, 1 - math.exp(-14 * dt)
	for _, b in boxes do b.there = false end
	for i, item in m.items do
		-- The one you would pick up rises a little toward you.
		local lift = lifts[i] or 0
		lift += ((if item == near then 0.05 + math.sin(time * 4) * 0.006 else 0) - lift) * k
		if lift < 0.0002 then lift = 0 end
		lifts[i] = lift
		local x, y, z = item.pos.x * STUDS, (item.pos.y + lift) * STUDS, item.pos.z * STUDS
		if item.kind == "gun" then
			local id = item.weapon and item.weapon.id
			if not id or item.hidden or not guns[id] then continue end
			local n = (used[id] or 0) + 1
			used[id] = n
			local tumble = item.tumble or 0
			if item.flying then y += math.abs(math.sin(tumble)) * 0.08 * STUDS end
			local g = guns[id][n] or another(id)
			worldGun.place(g, CFrame.new(x, y, z) * CFrame.Angles(0, item.turn or 0, 0) * CFrame.Angles(tumble, 0, 0) * g.laid)
		elseif (item.wait or 0) <= 0 and boxes[item.type] then
			local b = boxes[item.type]
			b.there = true
			putBox(b, CFrame.new(x, y, z) * CFrame.Angles(0, math.sin(item.pos.x * 9) * 0.16, 0)) -- not lined up too neatly
		end
	end
	for _, b in boxes do if not b.there then putBox(b, AWAY) end end
	for id, list in guns do
		for n = (used[id] or 0) + 1, #list do worldGun.hide(list[n]) end
	end
end

return items
