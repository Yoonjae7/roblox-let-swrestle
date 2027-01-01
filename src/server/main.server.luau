-- Runs every fight of this server: takes the players' commands, steps the rules 120 times a second,
-- and tells both sides what changed. A player picks a place and someone to fight: the computer, or
-- the next person who also wants a real one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local commands = require(Shared.net.commands)
local host = require(Shared.net.host)
local match = require(Shared.sim.match)
local rounds = require(Shared.sim.rounds)
local computer = require(Shared.sim.computer)

local EVERY = 1 / 30 -- seconds between words to the players
local MOST_AT_ONCE = 12 -- commands in one message; more is someone playing tricks
local BUILD_TIME = 25 -- seconds to wait for a slow computer to build the map
local SIDES = { "player", "bot" }

local function remote(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end
-- From the players: Fight(scene, who), Cancel(), Built() once the map stands, Commands, Again(), Leave(), Pause(on).
-- To them: Whole (a fight begins), News (what changed), Over (it ended early, with the reason).
local Fight, Cancel, Built, Commands, Again, Leave = remote("Fight"), remote("Cancel"), remote("Built"), remote("Commands"), remote("Again"), remote("Leave")
local Pause = remote("Pause")
local Whole, News, Over = remote("Whole"), remote("News"), remote("Over")

-- A fight: { host, seats = { player, bot }, scene, level or nil, built = { [Player] }, since, left, quiet }
local fights: { [any]: boolean } = {}
local fightOf: { [Player]: any } = {}
local queue: { { player: Player, scene: string } } = {} -- waiting for someone real
local asked: { [Player]: number } = {}

local function sideOf(fight, player: Player): string?
	for side, p in fight.seats do if p == player then return side end end
	return nil
end

local function unqueue(player: Player)
	for i, w in queue do
		if w.player == player then
			table.remove(queue, i)
			return
		end
	end
end

-- (Again) from the very start.
local function begin(fight)
	local place = (Config.match.scenes :: any)[fight.scene]
	local real = fight.level == nil
	local said = fight.host and fight.host.match.talked -- so that a rematch has other lines
	fight.host = host.new(math.random(1, 1e6), place.loadout, {
		mode = "match", scene = fight.scene, map = rounds.mapFor("match", nil, fight.scene), level = fight.level, talk = not real,
	})
	fight.built, fight.since, fight.left, fight.quiet, fight.paused = {}, os.clock(), 0, 0, false
	fight.host.match.talked = said
	local names = {}
	for _, side in SIDES do
		if fight.seats[side] then
			fight.host:join(side)
			names[side] = fight.seats[side].DisplayName
		else
			fight.host.think[side], fight.host.wakes[side] = computer.forLevel(fight.level)
			names[side] = Config.opponents[fight.level].name
		end
	end
	local whole = fight.host:whole()
	for side, player in fight.seats do
		Whole:FireClient(player, { match = whole, me = side, names = names, scene = fight.scene, level = fight.level })
	end
end

local function start(seats, scene: string, level: string?)
	local fight = { seats = seats, scene = scene, level = level }
	fights[fight] = true
	for _, player in seats do
		unqueue(player)
		fightOf[player] = fight
	end
	begin(fight)
end

-- One of them goes: the fight is over for both.
local function leave(player: Player)
	unqueue(player)
	local fight = fightOf[player]
	if not fight then return end
	fights[fight] = nil
	for _, p in fight.seats do
		fightOf[p] = nil
		if p ~= player then Over:FireClient(p, `{player.DisplayName} left`) end
	end
end

Fight.OnServerEvent:Connect(function(player, scene, who)
	if type(scene) ~= "string" or type(who) ~= "string" or not (Config.match.scenes :: any)[scene] then return end
	if who ~= "player" and not Config.opponents[who] then return end
	if os.clock() - (asked[player] or -9) < 0.5 then return end
	asked[player] = os.clock()
	leave(player)
	if who ~= "player" then
		start({ player = player }, scene, who)
		return
	end
	local first = table.remove(queue, 1)
	if first then -- whoever waited longest picked the place
		start({ player = first.player, bot = player }, first.scene)
	else
		table.insert(queue, { player = player, scene = scene })
	end
end)

Cancel.OnServerEvent:Connect(unqueue)
Leave.OnServerEvent:Connect(leave)
Players.PlayerRemoving:Connect(function(player)
	leave(player)
	asked[player] = nil
end)

Built.OnServerEvent:Connect(function(player)
	local fight = fightOf[player]
	if fight then fight.built[player] = true end
end)

Commands.OnServerEvent:Connect(function(player, first, data)
	local fight = fightOf[player]
	if not fight or type(first) ~= "number" or first ~= first or typeof(data) ~= "buffer" then return end
	local line, count = fight.host.queues[sideOf(fight, player)], math.floor(buffer.len(data) / commands.SIZE)
	if not line or not fight.built[player] or count > MOST_AT_ONCE or first > line.newest + 600 then return end -- not built: still from the fight before
	for i = 0, count - 1 do line:add(math.floor(first) + i, commands.read(data, i * commands.SIZE)) end
end)

-- Only the computer can be told to wait.
Pause.OnServerEvent:Connect(function(player, on)
	local fight = fightOf[player]
	if fight and fight.level then fight.paused = on == true end
end)

-- After the last round: another match.
Again.OnServerEvent:Connect(function(player)
	local fight = fightOf[player]
	if fight and fight.host.match.rounds.phase == "done" then begin(fight) end
end)

-- How slow everyone's connection is, in steps of 10 ms so that it seldom has to be sent.
task.spawn(function()
	while true do
		task.wait(1)
		for fight in fights do
			for side, player in fight.seats do fight.host.lag[side] = math.round(player:GetNetworkPing() * 100) / 100 end
		end
	end
end)

-- Nobody moves before both can see the place.
local function standing(fight): boolean
	if os.clock() - fight.since > BUILD_TIME then return true end
	for _, player in fight.seats do if not fight.built[player] then return false end end
	return true
end

local function run(fight, dt: number)
	if fight.paused or not standing(fight) then return end
	fight.left = math.min(fight.left + dt, 0.1)
	while fight.left >= match.STEP do
		fight.left -= match.STEP
		fight.host:step()
	end
	fight.quiet += dt
	if fight.quiet < EVERY then return end
	fight.quiet = math.min(fight.quiet - EVERY, EVERY)
	for side, news in fight.host:tell() do News:FireClient(fight.seats[side], news) end
end

-- One broken fight must not stop the others.
RunService.Heartbeat:Connect(function(dt)
	for fight in table.clone(fights) do
		local good, problem = pcall(run, fight, dt)
		if good then continue end
		warn(problem)
		fights[fight] = nil
		for _, p in fight.seats do
			fightOf[p] = nil
			Over:FireClient(p, "Something broke. Sorry")
		end
	end
end)
