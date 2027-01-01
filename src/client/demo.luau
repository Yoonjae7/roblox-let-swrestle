-- The fight behind the menu: two computers with empty hands, only on this screen.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local computer = require(Shared.sim.computer)
local match = require(Shared.sim.match)
local Workspace = game:GetService("Workspace")

local FAR, HIGH, TURN = 4.6, 1.7, 0.11 -- metres from them, metres up, and how fast it walks round them

local demo = {}
demo.__index = demo

function demo.new()
	local m = match.create(math.random(1, 1e6), {}, { mode = "practice", bare = true })
	for i, f in m.fighters do -- close together in the middle, so that something happens soon
		f.pos.x, f.pos.z = 0, if i == 1 then 1.6 else -1.6
		f.prevPos.x, f.prevPos.z = f.pos.x, f.pos.z
	end
	return setmetatable({ now = m, angle = 0.7, at = Vector3.new(0, 1, 0), think = { player = computer.forLevel("normal"), bot = (computer.forLevel("hard")) } }, demo)
end

-- The events of this step.
function demo:step()
	local m = self.now
	table.clear(m.events)
	match.step(m, { player = self.think.player(m.player, m), bot = self.think.bot(m.bot, m) })
	return table.clone(m.events)
end

-- The camera: slowly round the two of them. They stand a little right of the middle, beside the menu.
function demo:film(dt: number, places): CFrame
	self.angle += TURN * dt
	local a, b = places.player, places.bot
	local middle = Vector3.new((a.x + b.x) / 2, (a.y + b.y) / 2 + 0.95, (a.z + b.z) / 2)
	self.at = self.at:Lerp(middle, 1 - math.exp(-2.5 * dt))
	local far = FAR + math.min(3, Vector3.new(a.x - b.x, 0, a.z - b.z).Magnitude * 0.5)
	local eye = self.at + Vector3.new(math.sin(self.angle) * far, HIGH - 0.95, math.cos(self.angle) * far)
	local cam = Workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 42
	cam.CFrame = CFrame.lookAt(eye * STUDS, self.at * STUDS) * CFrame.Angles(0, math.rad(9), 0)
	return cam.CFrame
end

return demo
