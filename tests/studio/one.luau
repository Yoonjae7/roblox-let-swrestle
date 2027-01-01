-- Has to be required by a LocalScript of the game itself (workspace attribute WithoutDrawing on, if the screen is locked):
-- plays by itself for a while and says what went wrong and how long a frame takes.
local SECONDS = 25
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Client = game:GetService("Players").LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
local LogService = game:GetService("LogService")
local input = require(Client:WaitForChild("input"))
local predict = require(Shared.net.predict)
local measure = require(Shared.sim.fighter.measure)
local faults, seen, last = {}, {}, nil
local listen = LogService.MessageOut:Connect(function(text, kind)
	local short = string.sub(text, 1, 220)
	if (kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning) and #faults < 8 and not table.find(faults, short) then table.insert(faults, short) end
end)
local receive, command = predict.receive, input.command
predict.receive = function(self, news)
	last = self
	for _, e in news.events do seen[e.type] = (seen[e.type] or 0) + 1 end
	return receive(self, news)
end
local began = os.clock()
input.command = function(...)
	local c = measure.emptyCommand() :: any
	if not last then return c end
	local m = last.now
	local me = last.me
	local f, o = m[me], m[if me == "player" then "bot" else "player"]
	local dx, dz = o.pos.x - f.pos.x, o.pos.z - f.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	c.yaw, c.pitch = math.atan2(-dx, -dz), -0.05
	c.forward, c.sprint = if far > 1.2 then 1 else 0, far > 6
	if f.holstered then
		c.fire, c.block, c.tackle, c.aim = math.random() < 0.02, math.random() < 0.1, far < 3 and math.random() < 0.02, far < 2 and os.clock() % 4 < 0.5
	else
		c.fire, c.reload, c.inspect = far < 14 and math.random() < 0.03, math.random() < 0.002, math.random() < 0.002
		c.tackle = os.clock() - began > 10 and far < 3 and math.random() < 0.03
	end
	return c
end
local RunService = game:GetService("RunService")
local frames, slow = 0, 0
local beat = RunService.Heartbeat:Connect(function(dt) frames += 1 if dt > 1 / 30 then slow += 1 end end)
repeat task.wait(0.2) until last or os.clock() - began > 30
began, frames, slow = os.clock(), 0, 0
task.wait(SECONDS)
predict.receive, input.command = receive, command
listen:Disconnect()
beat:Disconnect()
local list = {}
for k, n in seen do table.insert(list, `{k} {n}`) end
table.sort(list)
return `{math.round(frames / SECONDS)} frames a second, {slow} slow ones, memory {math.round(game:GetService("Stats"):GetTotalMemoryUsageMb())} MB\nevents: {table.concat(list, ", ")}\nfaults: {if #faults > 0 then table.concat(faults, "\n  ") else "none"}`
