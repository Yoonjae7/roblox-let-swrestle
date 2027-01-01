-- The camera while they talk. Mostly the same picture as in a fist fight, so the first swing
-- needs no cut. In the elevator it first stands at the doors and looks at you both: two people
-- side by side, saying nothing. When you turn to each other, it cuts to the usual place.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local arena = require(Shared.sim.world.arena)
local collision = require(Shared.sim.world.collision)

local FAR, HIGH, AT, FOV = 2.9, 1.62, 1.32, 50 -- metres in front of them, how high, what it looks at; for wide screens

local talkCamera = {}

local function talking(m): any
	return if m and m.rounds and m.rounds.phase == "talk" then m.talk else nil
end

-- Show the boxing picture, with the hands still down? Walking toward each other it is the usual view from behind.
function talkCamera.boxing(m): boolean
	local t = talking(m)
	return t ~= nil and (t.place == "elevator" or t.stage ~= "arrive")
end

-- Where the camera stands instead of its usual place, in studs, and its field of view; or nil.
function talkCamera.view(m): (CFrame?, number?)
	local t = talking(m)
	if not t or not t.spot or t.place ~= "elevator" or t.stage ~= "arrive" then return nil, nil end
	local x, z, yaw, y = t.spot.x, t.spot.z, t.spot.yaw, m.player.pos.y
	local from, dir = { x = x, y = y + HIGH, z = z }, { x = -math.sin(yaw), y = 0, z = -math.cos(yaw) }
	local hit = collision.rayWorld(from, dir, arena.current.boxes, FAR + 0.2)
	local far = if hit then math.max(0.9, hit.dist - 0.2) else FAR
	local cam = Workspace.CurrentCamera
	local aspect = if cam then cam.ViewportSize.X / math.max(1, cam.ViewportSize.Y) else 1.78
	local fov = math.deg(2 * math.atan(math.tan(math.rad(FOV) / 2) * math.max(1, FAR / far, 1.2 / aspect)))
	local stand = Vector3.new(from.x + dir.x * far, from.y, from.z + dir.z * far) * STUDS
	return CFrame.lookAt(stand, Vector3.new(x, y + AT, z) * STUDS), math.min(80, fov)
end

return talkCamera
