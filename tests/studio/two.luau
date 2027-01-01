-- Two real players in Studio, both steered by a script. Paste into Studio's command bar (or run through its
-- MCP server) with the place open in edit mode. Prints what each player saw compared with the server.
local SECONDS = 25
local server = Instance.new("Script")
server.Name = "TwoPlayers"
server.Source = [[
local RS = game:GetService("ReplicatedStorage")
local r = Instance.new("RemoteEvent") r.Name = "Report" r.Parent = RS
local got = {}
r.OnServerEvent:Connect(function(p, text) table.insert(got, p.Name .. ": " .. text) end)
local t = os.clock()
while #got < 2 and os.clock() - t < ]] .. SECONDS + 60 .. [[ do task.wait(0.5) end
game:GetService("StudioTestService"):EndTest(if #got > 0 then table.concat(got, "\n") else "nobody reported")
]]
server.Parent = game:GetService("ServerScriptService")

local client = Instance.new("LocalScript")
client.Name = "TwoPlayers"
client.Source = [[
workspace:SetAttribute("WithoutDrawing", true)
local RS, LogService = game:GetService("ReplicatedStorage"), game:GetService("LogService")
local Shared = RS:WaitForChild("Shared")
local Client = script.Parent:WaitForChild("Client")
local input = require(Client:WaitForChild("input"))
local predict, measure = require(Shared.net.predict), require(Shared.sim.fighter.measure)
local faults, events, me, worst, sum, count, most, began = {}, {}, nil, 0, 0, 0, 0, nil
LogService.MessageOut:Connect(function(text, kind) if (kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning) and #faults < 6 and not table.find(faults, text) then table.insert(faults, text) end end)
local last
local receive = predict.receive
predict.receive = function(self, news)
	last, me = self, self.me
	began = began or os.clock()
	local a = self.now[me].pos
	local fresh = receive(self, news)
	local b = self.now[me].pos
	local off = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
	worst, sum, count, most = math.max(worst, off), sum + off, count + 1, math.max(most, self.replayed)
	for _, e in news.events do events[e.type] = (events[e.type] or 0) + 1 end
	return fresh
end
local random = Random.new(if game.Players.LocalPlayer.Name:find("1") then 1 else 2)
local cmd = measure.emptyCommand()
input.command = function()
	local c = table.clone(measure.emptyCommand())
	if not last then return c end
	local m = last.now
	local f, o = m[me], m[if me == "player" then "bot" else "player"]
	local dx, dz = o.pos.x - f.pos.x, o.pos.z - f.pos.z
	local far = math.sqrt(dx * dx + dz * dz)
	c.yaw, c.pitch = math.atan2(-dx, -dz), -0.05
	c.forward = if far > 1.2 then 1 else 0
	c.sprint = far > 6
	local clock = os.clock() - (began or os.clock())
	if clock > 9 and not f.holstered and random:NextNumber() < 0.02 then c.toggleHolster = true end
	if f.holstered then
		c.fire = far < 1.8 and random:NextNumber() < 0.05
		c.block = random:NextNumber() < 0.2
		c.tackle = far < 3 and random:NextNumber() < 0.01
		c.defend = random:NextNumber() < 0.01
		c.kick = far < 1.8 and random:NextNumber() < 0.01
	else
		c.fire = far < 14 and random:NextNumber() < 0.04
	end
	return c
end
while not began or os.clock() - began < ]] .. SECONDS .. [[ do task.wait(0.5) end
local list = {}
for k, n in events do table.insert(list, k .. " " .. n) end
table.sort(list)
local m = last.now
RS:WaitForChild("Report"):FireServer(string.format("%s, off by %.1f mm on average, %.0f mm at worst, %d steps ahead, shield %d/%d health %d/%d, round %d (%d:%d)\n  events: %s\n  faults: %s", me, sum / count * 1000, worst * 1000, most, m.player.shield, m.bot.shield, m.player.health, m.bot.health, m.rounds.round, m.rounds.wins.player, m.rounds.wins.bot, table.concat(list, ", "), if #faults > 0 then table.concat(faults, "\n          ") else "none"))
]]
client.Parent = game:GetService("StarterPlayer").StarterPlayerScripts
local good, result = pcall(function() return game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "two") end)
server:Destroy()
client:Destroy()
return tostring(result)
