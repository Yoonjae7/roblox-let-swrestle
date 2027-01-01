-- A gun as it is in the world: on a body, on the table or on the floor. Stiff parts that follow one place.
-- The same meshes as in your own hands, only smaller, so they are in memory once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local build = require(script.Parent.build)
local ABOUT: { [string]: any } = {
	pistol = require(Shared.firstPerson.pistol).about, smg = require(Shared.firstPerson.smg).about,
	rifle = require(Shared.firstPerson.rifle).about, sniper = require(Shared.firstPerson.sniper).about,
}

local worldGun = {}
worldGun.IDS = { "pistol", "smg", "rifle", "sniper" }

local BIG = 4 -- as look/firstPerson builds them
local AWAY = CFrame.new(0, -400, 0) -- where hidden things wait

-- size: 1 is as the web game's hands hold it. Starts hidden.
function worldGun.make(id: string, size: number, parent: Instance)
	local N, small = ABOUT[id].nodes, size / BIG
	local places: { [string]: CFrame }, skip, inMagazine = {}, {}, {}
	local gun = { id = id, parts = {}, shown = false, muzzle = Vector3.new(table.unpack(ABOUT[id].muzzle)) * size * STUDS, low = Vector3.one * math.huge, high = -Vector3.one * math.huge }
	for _, n in build.open(id, BIG).nodes do
		local up = n.parent
		places[n.name] = (if up then places[up] else CFrame.identity) * n.rest
		-- What only shows while the bolt is worked, and the sling, which hangs by itself.
		skip[n.name] = (up ~= nil and skip[up]) or n.name == N.held or n.name == N.empty or n.name == N.sling
		inMagazine[n.name] = (up ~= nil and inMagazine[up]) or n.name == N.magazine
		if skip[n.name] then continue end
		for _, piece in n.pieces do
			if not piece.about.picture then continue end -- glass and sight dots are too small to see from here
			local part = piece.part:Clone()
			part.Size *= small
			build.skin(id).Parent = part
			part.CastShadow = false
			part.CFrame = AWAY
			part.Parent = parent
			local at = places[n.name] * CFrame.new(piece.middle)
			local offset = at.Rotation + at.Position * small
			local half = part.Size / 2
			for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
				local corner = offset * (half * Vector3.new(x, y, z))
				gun.low, gun.high = gun.low:Min(corner), gun.high:Max(corner)
			end end end
			table.insert(gun.parts, { part = part, offset = offset, magazine = inMagazine[n.name] })
		end
	end
	gun.drop = size * STUDS -- a magazine one "out" below its place
	return gun
end

-- at: where the gun is, in studs. out: how far the magazine is out; from 0.2 on it isn't drawn.
function worldGun.place(gun, at: CFrame, out: number?)
	local o = out or 0
	if gun.shown and gun.at == at and gun.out == o then return end -- lies still
	gun.shown, gun.at, gun.out = true, at, o
	for _, p in gun.parts do
		p.part.CFrame = if not p.magazine or o == 0 then at * p.offset elseif o >= 0.2 then AWAY else at * CFrame.new(0, -o * gun.drop, 0) * p.offset
	end
end

function worldGun.hide(gun)
	if not gun.shown then return end
	gun.shown = false
	for _, p in gun.parts do p.part.CFrame = AWAY end
end

return worldGun
