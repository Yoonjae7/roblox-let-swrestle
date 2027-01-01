-- Runs the one match of this server: takes the players' commands, steps the rules 120 times a
-- second, and tells everyone what changed. A side nobody plays is taken by the computer.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local arena = require(Shared.sim.world.arena)
local commands = require(Shared.net.commands)
local host = require(Shared.net.host)
local match = require(Shared.sim.match)
local computer = require(Shared.sim.computer)

local LOADOUT = { "pistol" }
local EVERY = 1 / 30 -- seconds between words to the players
local MOST_AT_ONCE = 12 -- commands in one message; more is someone playing tricks

arena.useMap("club")

local function remote(name: string, class: string?): any
	local r = Instance.new(class or "RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end
local Ready, Whole, News, Commands, Again = remote("Ready"), remote("Whole"), remote("News"), remote("Commands"), remote("Again")

local seats: { [string]: Player } = {} -- "player" and "bot", the two corners
local ready: { [Player]: boolean } = {}
local game_: any = nil

local function seatOf(player: Player): string?
	for side, p in seats do if p == player then return side end end
	return nil
end

-- A clean match for whoever is here now.
local function begin()
	game_ = host.new(math.random(1, 1e6), LOADOUT, { mode = "match" })
	for _, side in { "player", "bot" } do
		if seats[side] then game_:join(side) else game_.think[side] = computer.command end
	end
	local whole = game_:whole()
	local names = {}
	for _, side in { "player", "bot" } do names[side] = if seats[side] then seats[side].DisplayName else computer.NAME end
	for player in ready do Whole:FireClient(player, { match = whole, me = seatOf(player), names = names }) end
end

local function seat(player: Player): boolean
	for _, side in { "player", "bot" } do
		if not seats[side] then
			seats[side] = player
			return true
		end
	end
	return false
end

-- A player says so once their models are built.
Ready.OnServerEvent:Connect(function(player)
	if ready[player] then return end
	ready[player] = true
	if seat(player) then begin() else Whole:FireClient(player, { full = true }) end
end)

Players.PlayerRemoving:Connect(function(player)
	local side = seatOf(player)
	ready[player] = nil
	if not side then return end
	seats[side] = nil
	for other in ready do
		if not seatOf(other) and seat(other) then break end
	end
	if next(seats) then begin() else game_ = nil end
end)

Commands.OnServerEvent:Connect(function(player, first, data)
	local side = seatOf(player)
	if not game_ or not side or type(first) ~= "number" or first ~= first or typeof(data) ~= "buffer" then return end
	local line, count = game_.queues[side], math.floor(buffer.len(data) / commands.SIZE)
	if not line or count > MOST_AT_ONCE or first > line.newest + 600 then return end
	for i = 0, count - 1 do line:add(math.floor(first) + i, commands.read(data, i * commands.SIZE)) end
end)

-- After the last round: another match.
Again.OnServerEvent:Connect(function(player)
	if game_ and seatOf(player) and game_.match.rounds.phase == "done" then begin() end
end)

-- How slow everyone's connection is, in steps of 10 ms so that it seldom has to be sent.
task.spawn(function()
	while true do
		task.wait(1)
		if game_ then
			for side, player in seats do game_.lag[side] = math.round(player:GetNetworkPing() * 100) / 100 end
		end
	end
end)

local left, quiet = 0, 0
RunService.Heartbeat:Connect(function(dt)
	if not game_ then return end
	left = math.min(left + dt, 0.1)
	while left >= match.STEP do
		left -= match.STEP
		game_:step()
	end
	quiet += dt
	if quiet < EVERY then return end
	quiet = math.min(quiet - EVERY, EVERY)
	for side, news in game_:tell() do News:FireClient(seats[side], news) end
end)
