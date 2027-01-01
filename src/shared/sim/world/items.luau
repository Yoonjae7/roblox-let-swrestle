-- Things lying around that a fighter can pick up with E: the guns and boxes of bullets on the
-- table, and guns someone threw.
local Config = require("../../Config")
local measure = require("../fighter/measure")
local thrownGun = require("../grapple/thrownGun")
local weaponState = require("../combat/weaponState")
local arena = require("./arena")

local BOX_SPACE = 0.44 -- the boxes stand side by side at the left end, the guns share the rest
local AMMO = { "light", "heavy", "sniper" } -- in the order they stand

local items = {}

-- One of every gun you aren't already carrying, plus a box of each kind of bullets. Nothing without a table.
function items.create(carried: { string })
	local top, list = nil, {}
	for _, b in arena.current.boxes do if b.kind == "table" then top = b break end end
	if not top then return list end
	local y, z = top.max.y, (top.min.z + top.max.z) / 2
	local left = top.min.x + 0.12 + BOX_SPACE * #AMMO
	local width = top.max.x - 0.1 - left
	for i, id in Config.table do
		table.insert(list, {
			kind = "gun", pos = { x = left + width * ((i - 0.5) / #Config.table), y = y, z = z },
			weapon = if table.find(carried, id) then nil else weaponState(id),
		})
	end
	for i, kind in AMMO do
		table.insert(list, { kind = "ammo", type = kind, pos = { x = top.min.x + 0.12 + BOX_SPACE * (i - 0.5), y = y, z = z + 0.1 }, wait = 0 })
	end
	return list
end

local function there(item): boolean
	return if item.kind == "gun" then item.weapon ~= nil and not item.flying else (item.wait or 0) <= 0
end

-- The thing a fighter is looking at and can reach, if any.
function items.inReach(lying, f)
	if f.down then return nil end
	local c = math.cos(f.pitch)
	local dx, dy, dz = -math.sin(f.yaw) * c, math.sin(f.pitch), -math.cos(f.yaw) * c
	-- Whatever is closest to the middle, counted against how far off each kind may be.
	local best, closest = nil, 1
	for _, item in lying do
		if not there(item) then continue end
		local x, y, z = item.pos.x - f.pos.x, item.pos.y + 0.06 - f.pos.y - measure.eyeHeight(f), item.pos.z - f.pos.z
		local far = math.sqrt(x * x + y * y + z * z)
		if far > Config.items.reach then continue end
		local limit = math.rad(if item.loose then Config.thrownGun.reachAngle else Config.items.aimAngle)
		local off = math.acos(math.clamp((x * dx + y * dy + z * dz) / far, -1, 1)) / limit
		if off < closest then closest, best = off, item end
	end
	return best
end

-- Into the free slot, or in exchange for the gun in hand.
local function takeGun(match, f, item)
	local taken = item.weapon
	if f.weapon then f.weapon.reloading, f.weapon.inspecting = 0, 0 end
	if #f.guns < Config.carry.slots then
		table.insert(f.guns, taken)
		item.weapon = nil
		if f.weapon and not f.holstered then f.swapTo = #f.guns - 1 else f.weapon = taken end
	else
		local slot = table.find(f.guns, f.weapon) :: number
		item.weapon = f.weapon
		f.guns[slot], f.weapon = taken, taken
		f.swapTo = -1
		if not f.holstered then f.swap = 1 end -- comes up from below
	end
	f.aim = 0
	taken.cooldown, taken.click, taken.sinceShot, taken.triggerHeld, taken.bolting, taken.reloadNext = 0, 0, 99, true, 0, false
	if f.holstered then
		f.holstered = false
		match.emit({ type = "draw", id = f.id })
	end
	match.emit({ type = "pickUpGun", id = f.id, weapon = taken.id })
end

local function takeAmmo(match, f, item)
	local kind = item.type
	local room = Config.carry.maxSpare[kind] - f.spare[kind]
	if room <= 0 then
		match.emit({ type = "ammoFull", id = f.id, ammo = kind })
		return
	end
	local amount = math.min(room, Config.items.ammoBox[kind])
	f.spare[kind] += amount
	item.wait = 1e9 -- in a match a box is one box
	match.emit({ type = "pickUpAmmo", id = f.id, ammo = kind, amount = amount })
end

-- What one fighter can reach, and takes when they press E.
function items.pickUp(match, f, cmd)
	if f.tackle or f.grapple or f.rising > 0 then
		f.near = nil
		return
	end
	local item = items.inReach(match.items, f)
	f.near = item
	if not cmd or not cmd.pickUp or not item then return end
	if item.kind == "gun" then takeGun(match, f, item) else takeAmmo(match, f, item) end
	if not there(item) then f.near = nil end -- it's in your hands now
	for i = #match.items, 1, -1 do
		local one = match.items[i]
		if one.loose and not one.weapon then table.remove(match.items, i) end
	end
end

-- Thrown guns flying, and picking them up. wishes: this step's commands by fighter id.
function items.step(match, wishes, dt: number)
	for _, item in match.items do
		if (item.wait or 0) > 0 then item.wait -= dt end
		if item.flying then thrownGun.stepFlyingGun(item, dt, match.emit) end
	end
	for _, f in match.fighters do items.pickUp(match, f, wishes[f.id]) end
end

return items
