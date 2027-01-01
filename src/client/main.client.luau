-- The player's side: builds everything, shows the menu, plays ahead of the server, and draws.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local STUDS = require(Shared.units).STUDS
local arena = require(Shared.sim.world.arena)
local commands = require(Shared.net.commands)
local predict = require(Shared.net.predict)
local match = require(Shared.sim.match)
local rounds = require(Shared.sim.rounds)
local hands = require(Shared.sim.combat.hands)
local gunSpec = require(Shared.sim.combat.gunSpec)
local moves = require(Shared.moves.read)

local Client = script.Parent
local camera = require(Client.camera)
local gunMark = require(Client.gunMark)
local hud = require(Client.hud)
local input = require(Client.input)
local lobby = require(Client.lobbyView)
local menu = require(Client.menu)
local result = require(Client.result)
local slots = require(Client.slots)
local sound = require(Client.sound)
local talkCamera = require(Client.talkCamera)
local talkView = require(Client.talkView)
local about = require(Shared.lobby)
local avatar = require(Client.look.avatar)
local effects = require(Client.look.effects)
local fighters = require(Client.look.fighters)
local firstPerson = require(Client.look.firstPerson)
local items = require(Client.look.items)
local map = require(Client.look.map)
local scope = require(Client.look.scope)

local SEND = 4 -- steps in one message to the server: 30 messages a second
local FORGET = 14 -- how fast a wrong guess of the place is smoothed away
local LOOKS = { easy = "reed", normal = "flint", hard = "slab" } -- who you fight, by level

local function remote(name: string): RemoteEvent return ReplicatedStorage:WaitForChild(name) :: RemoteEvent end
local Fight, Cancel, Built, Commands, Again, Leave, Pause = remote("Fight"), remote("Cancel"), remote("Built"), remote("Commands"), remote("Again"), remote("Leave"), remote("Pause")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
hud.start(playerGui)
hud.wait("LOADING")
for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.EmotesMenu } do
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, false)
end

local world = Instance.new("Folder")
world.Name = "World"
world.Parent = Workspace
arena.useMap("club")
avatar.own()
fighters.dress("player", "player@me")
-- What is always close comes first, in case the memory for pictures runs out.
fighters.build(world)
moves.openAll(task.wait)
firstPerson.build(world)
items.build(world)
effects.start(world)
sound.start()

local now_: any = nil -- what is on the screen: the match as predicted (net/predict), or nil in the lobby
local real, live = false, false -- a fight of the server; and it has begun there
local names = { player = "", bot = "" }
local paused, solo, shown = false, true, false -- shown: the winner screen is up
local me, other = "player", "bot"
local wrong: { [string]: Vector3 } = {} -- what is left of a wrong guess, metres
local places: { [string]: any } = { player = { x = 0, y = 0, z = 0 }, bot = { x = 0, y = 0, z = 0 } }
local phase, waiting, unsent, firstUnsent = 0, 0, {}, 0
local turn = 0 -- counts every change of fight, so that a slow one knows it came too late

local function freshStart()
	input.yaw, input.pitch, input.dx, input.dy = arena.current.spawns[me].yaw, 0, 0, 0
	input.clear()
	camera.reset()
	fighters.reset()
	items.reset()
	table.clear(wrong)
end

-- One mistake in the looks must never stop the fight.
local told: { [string]: boolean } = {}
local function safely(what: string, f: (...any) -> ...any, ...: any)
	local good, problem = pcall(f, ...)
	if not good and not told[what .. tostring(problem)] then
		told[what .. tostring(problem)] = true
		warn(what, problem)
	end
end

local function react(e)
	local m = now_.now
	if real then
		if e.type == "turned" and e.id == me then input.yaw += e.by end
		if e.type == "roundStart" then freshStart() end
		camera.handle(e, me)
		firstPerson.handle(e, me)
		hud.handle(e, m, me)
		talkView.handle(e)
		sound.handle(e, m, me)
	end
	map.cheer(e)
	fighters.handle(e, m, me)
	effects.handle(e, m)
	if e.type == "shot" then
		local from = if real and e.id == me and camera.third < 0.5 then firstPerson.muzzle() else fighters.muzzle(e.id)
		effects.shot(from, e.dir, e.bullet and math.sqrt(e.bullet.vel.x ^ 2 + e.bullet.vel.y ^ 2 + e.bullet.vel.z ^ 2) or 300)
	end
end

-- ---- From the menu to a fight and back
-- Back to the street, as yourself.
local function goHome(text: string?)
	turn += 1
	local mine = turn
	real, live, paused, shown, now_ = false, false, false, false, nil
	input.active = false
	hud.finish()
	result.hide()
	talkView.update(9, nil, me, {}) -- nothing of the fight stays on the screen, whenever one leaves
	slots.update(false, nil)
	scope.update(0, {}, 1)
	hud.wait("LOADING")
	map.show(world, about.map, about.AT)
	if mine ~= turn then return end
	sound.place(about.map)
	remote("Home"):FireServer()
	lobby.open()
	menu.close()
	hud.wait(nil)
	if text then lobby.say(text) end
end

local function leave()
	Leave:FireServer()
	goHome()
end

local function resume()
	paused = false
	Pause:FireServer(false)
	menu.close()
end

-- In the lobby the same key opens the start page, over the street.
local function showMenu(on: boolean)
	if on then menu.open() else menu.close() end
	lobby.walk(not on)
end

local function pause()
	if lobby.inside and not menu.isOpen() then return showMenu(true) end
	if not real or shown or menu.isOpen() then return end
	paused = true
	if solo then Pause:FireServer(true) end
	local r = now_.now.rounds
	menu.pause(`{(Config.match.scenes :: any)[r.scene].name}, round {r.round}`)
end

menu.start(playerGui, {
	fight = function(scene: string, who: string)
		if who == "player" then menu.waiting("WAITING FOR ANOTHER PLAYER") end
		Fight:FireServer(scene, who)
	end,
	cancel = function()
		Cancel:FireServer()
		menu.waiting(nil)
	end,
	leave = leave,
	resume = resume,
	pause = pause,
	home = function() showMenu(false) end,
	sensitivity = function(n: number) input.sensitivity = n end,
	click = function(name: string) sound.click(name) end,
})
result.start(playerGui, {
	rematch = function() Again:FireServer() end,
	menu = leave,
	click = function(name: string) sound.click(name) end,
})
talkView.start(playerGui)
slots.start(playerGui)
gunMark.start(playerGui)
scope.start(playerGui)
lobby.start(playerGui, {
	fight = function(who: string) Fight:FireServer(menu.place(), who) end,
	ask = function(player: Player) remote("Ask"):FireServer(player, menu.place()) end,
	answer = function(user: number, yes: boolean) remote("Answer"):FireServer(user, yes) end,
	place = menu.place,
})
remote("Asked").OnClientEvent:Connect(lobby.asked)
remote("Say").OnClientEvent:Connect(lobby.say)

remote("Whole").OnClientEvent:Connect(function(news)
	turn += 1
	local mine = turn
	real, live, paused, shown, now_ = true, false, false, false, nil
	lobby.close()
	menu.waiting(nil)
	menu.close()
	result.hide()
	hud.finish()
	hud.wait("LOADING")
	me = news.me
	other = if me == "player" then "bot" else "player"
	solo, names = news.level ~= nil, news.names
	local place = rounds.mapFor("match", nil, news.scene)
	arena.useMap(place)
	map.show(world, place)
	if mine ~= turn then return end
	local foe = news.users[other]
	fighters.dress(me, "player@me")
	fighters.dress(other, if foe then avatar.look(foe) else LOOKS[news.level or ""] or "flint")
	fighters.wear(me, avatar.hats(news.users[me], fighters.HEAD))
	fighters.wear(other, if foe then avatar.hats(foe, fighters.HEAD) else {})
	now_ = predict.new(me, news.match)
	waiting, unsent = 0, {}
	sound.place(place)
	hud.wait(nil)
	hud.begin(me, names)
	hud.help(now_.now.rounds.phase ~= "talk")
	freshStart()
	Built:FireServer()
end)

-- The other one left, or something broke.
remote("Over").OnClientEvent:Connect(function(text) goHome(string.upper(text)) end)

remote("News").OnClientEvent:Connect(function(news)
	if not now_ or not real then return end
	live = true
	local before = {}
	for _, f in now_.now.fighters do before[f.id] = f.pos end
	local fresh = now_:receive(news)
	for _, f in now_.now.fighters do
		local off = Vector3.new(before[f.id].x - f.pos.x, before[f.id].y - f.pos.y, before[f.id].z - f.pos.z)
		local sum = (wrong[f.id] or Vector3.zero) + off
		wrong[f.id] = if sum.Magnitude < 1.5 then sum else Vector3.zero -- further away than that is a new place
	end
	for _, e in fresh do safely(e.type, react, e) end
end)

local function step()
	local cmd, early, id = now_:step(input.command())
	if #unsent == 0 then firstUnsent = id end
	table.insert(unsent, cmd)
	if #unsent >= SEND then
		local b = buffer.create(#unsent * commands.SIZE)
		for i, c in unsent do commands.write(b, (i - 1) * commands.SIZE, c) end
		Commands:FireServer(firstUnsent, b)
		table.clear(unsent)
	end
	for _, e in early do safely(e.type, react, e) end
end

-- The wheel for throws and strikes: when it is up, and for what.
local function setWheel(p)
	local w, g = input.wheel, p.grapple
	local c = g and g.a == p and g.clinch
	local held = c and c.act.kind ~= "break" and c.act.kind ~= "throw" and c.act.kind ~= "stuffed"
	w.ready = not held and hands.handsFree(p) and not p.sliding
	if not w.ready then w.open = false end
	w.kind = if held then "throw" else "strike"
	w.on = if held then not c.escape else w.open
	w.still = held or w.open
	if not w.still then w.x, w.y = 0, 0 end
end

-- Where everyone is between two steps.
local function place(dt: number, m, alpha: number)
	for _, f in m.fighters do
		local off = (wrong[f.id] or Vector3.zero) * math.exp(-FORGET * dt)
		wrong[f.id] = off
		local p = places[f.id]
		p.x = f.prevPos.x + (f.pos.x - f.prevPos.x) * alpha + off.X
		p.y = f.prevPos.y + (f.pos.y - f.prevPos.y) * alpha + off.Y
		p.z = f.prevPos.z + (f.pos.z - f.prevPos.z) * alpha + off.Z
	end
end

-- Seen through the eyes, over the shoulder, or from the side while they talk.
local function film(dt: number, m): CFrame
	local p = m[me]
	camera.talking = talkCamera.boxing(m)
	local view = camera.update(dt, p, m[other], places[me], input.yaw + p.recoil.yaw, input.pitch + p.recoil.pitch, phase)
	input.yaw += camera.turnBy
	if m.rounds.phase ~= "talk" then return view end
	local aside, fov = talkCamera.view(m)
	if not aside then return view end
	local cam = Workspace.CurrentCamera
	cam.CFrame = aside
	if fov then cam.FieldOfView = fov end
	camera.third, camera.distance = 1, 9
	return aside
end

local function frame(dt: number)
	if lobby.inside then
		safely("lobby", lobby.update, dt)
		safely("map", map.update, dt)
		return
	end
	local open = menu.isOpen() or result.isOpen()
	input.active = now_ ~= nil and real and not open
	input.free = now_ ~= nil and real and talkView.wantsMouse(now_.now)
	input.zoom = camera.zoom
	input.look()
	if not now_ then return end
	dt = math.min(dt, 0.1)
	if real then
		local n = talkView.picked()
		if n >= 0 then input.choose(n) end
		if talkView.skipped() then input.skip() end
		if me == "player" then input.yaw, input.pitch = talkView.settle(dt, now_.now, input.yaw, input.pitch) end
	end
	if not real or live and not (paused and solo) then
		waiting += dt
		while waiting >= match.STEP do
			waiting -= match.STEP
			step()
		end
	end
	local m = now_.now
	place(dt, m, waiting / match.STEP)
	local p = m[me]
	phase += (p.stride * math.pi - phase) * (1 - math.exp(-30 * dt))
	if real then setWheel(p) end
	local view = film(dt, m)
	local third = camera.third
	safely("fighters", fighters.update, dt, m, places, me, real and camera.distance < 0.75)
	safely("hands", firstPerson.update, dt, p, view, input.dx, input.dy, phase, m.time, third)
	safely("items", items.update, dt, m, me, view)
	safely("map", map.update, dt, m)
	if real then camera.shake = math.max(camera.shake, map.shake) end -- the lift
	safely("effects", effects.update, dt, view)
	input.dx, input.dy = 0, 0
	if not real then return end
	sound.inspect(firstPerson.inspecting(), firstPerson.gun())
	local spec = if p.weapon then gunSpec(p.weapon.id) :: any else nil
	sound.holster(if spec then math.max(math.min(1, p.holsterBlend / (spec.holsterHold or 1)), p.swap) else 0, firstPerson.gun())
	for _, name in map.heard() do sound.lift(name) end
	safely("hud", hud.update, dt, m, me, input.wheel)
	hud.quiet(talkView.quiet(m) or open)
	safely("talk", talkView.update, dt, m, me, { player = Vector3.new(places.player.x, places.player.y, places.player.z) * STUDS, bot = Vector3.new(places.bot.x, places.bot.y, places.bot.z) * STUDS })
	safely("slots", slots.update, input.slots(), p)
	safely("mark", gunMark.update, m, Workspace.CurrentCamera)
	safely("scope", scope.update, dt, p, third)
	if m.rounds.phase == "done" and not shown then
		shown = true
		menu.close()
		result.show(m, me, names)
	end
end
-- Studio draws nothing while the computer is locked: tests can set this to run anyway.
if Workspace:GetAttribute("WithoutDrawing") then
	RunService.Heartbeat:Connect(frame)
else
	RunService:BindToRenderStep("Fight", Enum.RenderPriority.Camera.Value, frame)
end

UserInputService.InputBegan:Connect(function(i, taken)
	if taken or i.KeyCode ~= Enum.KeyCode.M then return end
	if lobby.inside then return showMenu(not menu.isOpen()) end
	if not real or not now_ then return end
	if menu.isOpen() then resume() else pause() end
end)

-- How many others could be fought.
local function count() menu.online(#Players:GetPlayers() - 1) end
Players.PlayerAdded:Connect(count)
Players.PlayerRemoving:Connect(function() task.defer(count) end)

goHome()
count()
