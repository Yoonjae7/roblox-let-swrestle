-- For looking at the game in Studio: a LocalScript of the game requires this, then the workspace attribute
-- "Scene" says what the player does by itself: stand, aim, reload, inspect, fists, fight, wrestle.
local Client = game:GetService("Players").LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local input = require(Client:WaitForChild("input"))
local predict = require(Shared.net.predict)
local measure = require(Shared.sim.fighter.measure)
local last
local receive = predict.receive
predict.receive = function(self, news) last = self return receive(self, news) end
input.command = function()
	local c = measure.emptyCommand() :: any
	if not last then return c end
	local m, me, scene = last.now, last.me, workspace:GetAttribute("Scene") or "stand"
	local f, o = m[me], m[if me == "player" then "bot" else "player"]
	local dx, dz = o.pos.x - f.pos.x, o.pos.z - f.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	input.yaw, input.pitch = math.atan2(-dx, -dz), -0.05
	c.yaw, c.pitch = input.yaw, input.pitch
	if scene == "stand" then return c end
	if scene == "aim" then c.aim = true return c end
	if scene == "reload" then c.fire, c.reload = f.weapon.ammo > 14 and os.clock() % 0.3 < 0.1, f.weapon.ammo <= 14 return c end
	if scene == "inspect" then c.inspect = os.clock() % 0.5 < 0.1 return c end
	if not f.holstered then c.toggleHolster = math.random() < 0.05 return c end
	if scene == "fists" then return c end
	c.forward = if far > 1.1 then 1 else 0
	c.sprint = far > 5
	c.fire = far < 1.8 and math.random() < 0.02
	if scene == "wrestle" then c.tackle, c.aim = far < 2.5 and math.random() < 0.05, far < 1.6 and os.clock() % 3 < 0.5 end
	if f.grapple then c.fire = math.random() < 0.02 end
	return c
end
return true
