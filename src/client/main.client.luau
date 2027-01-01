-- The player's side: builds everything, plays ahead of the server, and draws.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local arena = require(Shared.sim.world.arena)
local commands = require(Shared.net.commands)
local predict = require(Shared.net.predict)
local match = require(Shared.sim.match)
local hands = require(Shared.sim.combat.hands)

local camera = require(script.Parent.camera)
local hud = require(script.Parent.hud)
local moves = require(Shared.moves.read)
local input = require(script.Parent.input)
local sound = require(script.Parent.sound)
local effects = require(script.Parent.look.effects)
local fighters = require(script.Parent.look.fighters)
local firstPerson = require(script.Parent.look.firstPerson)
local map = require(script.Parent.look.map)

local SEND = 4 -- steps in one message to the server: 30 messages a second
local FORGET = 14 -- how fast a wrong guess of the place is smoothed away

local player = Players.LocalPlayer
arena.useMap("club")
hud.start(player:WaitForChild("PlayerGui"))
hud.wait("LOADING")
for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.EmotesMenu } do
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, false)
end

local world = Instance.new("Folder")
world.Name = "World"
world.Parent = Workspace
-- What is always close comes first, in case the memory for pictures runs out.
fighters.build(world)
moves.openAll(task.wait)
firstPerson.build(world)
map.build(world)
effects.start(world)
sound.start()

local now_: any = nil -- the match as predicted, see net/predict
local me, other = "player", "bot"
local wrong: { [string]: Vector3 } = {} -- what is left of a wrong guess, metres
local places: { [string]: any } = { player = { x = 0, y = 0, z = 0 }, bot = { x = 0, y = 0, z = 0 } }
local phase, waiting, unsent, firstUnsent = 0, 0, {}, 0

local function freshStart()
	input.yaw, input.pitch, input.dx, input.dy = arena.current.spawns[me].yaw, 0, 0, 0
	input.clear()
	camera.reset()
	fighters.reset()
	table.clear(wrong)
end

local function react(e)
	local m = now_.now
	if e.type == "turned" and e.id == me then input.yaw += e.by end
	if e.type == "roundStart" then freshStart() end
	camera.handle(e, me)
	map.cheer(e)
	fighters.handle(e, m, me)
	firstPerson.handle(e, me)
	hud.handle(e, m, me)
	effects.handle(e, m)
	sound.handle(e, m, me)
	if e.type == "shot" then
		local from = if e.id == me and camera.third < 0.5 then firstPerson.muzzle() else fighters.muzzle(e.id)
		effects.shot(from, e.dir, e.bullet and math.sqrt(e.bullet.vel.x ^ 2 + e.bullet.vel.y ^ 2 + e.bullet.vel.z ^ 2) or 300)
	end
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

ReplicatedStorage:WaitForChild("Whole").OnClientEvent:Connect(function(news)
	if news.full then
		hud.wait("TWO ARE FIGHTING. YOU'RE NEXT")
		return
	end
	me = news.me
	other = if me == "player" then "bot" else "player"
	now_ = predict.new(me, news.match)
	waiting, unsent = 0, {}
	input.active = true
	hud.wait(nil)
	hud.begin(me, news.names)
	hud.help(true)
	freshStart()
end)

ReplicatedStorage:WaitForChild("News").OnClientEvent:Connect(function(news)
	if not now_ then return end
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

local Commands = ReplicatedStorage:WaitForChild("Commands")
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

local function frame(dt: number)
	if not now_ then return end
	dt = math.min(dt, 0.1)
	input.zoom = camera.zoom
	input.look()
	waiting += dt
	while waiting >= match.STEP do
		waiting -= match.STEP
		step()
	end
	local m, alpha = now_.now, waiting / match.STEP
	for _, f in m.fighters do
		local off = (wrong[f.id] or Vector3.zero) * math.exp(-FORGET * dt)
		wrong[f.id] = off
		local p = places[f.id]
		p.x = f.prevPos.x + (f.pos.x - f.prevPos.x) * alpha + off.X
		p.y = f.prevPos.y + (f.pos.y - f.prevPos.y) * alpha + off.Y
		p.z = f.prevPos.z + (f.pos.z - f.prevPos.z) * alpha + off.Z
	end
	local p, foe = m[me], m[other]
	setWheel(p)
	phase += (p.stride * math.pi - phase) * (1 - math.exp(-30 * dt))
	local view = camera.update(dt, p, foe, places[me], input.yaw + p.recoil.yaw, input.pitch + p.recoil.pitch, phase)
	input.yaw += camera.turnBy
	safely("fighters", fighters.update, dt, m, places, me, camera.distance < 0.75)
	safely("hands", firstPerson.update, dt, p, view, input.dx, input.dy, phase, m.time, camera.third)
	safely("map", map.update, dt)
	sound.inspect(firstPerson.inspecting())
	safely("effects", effects.update, dt, view)
	safely("hud", hud.update, dt, m, me, input.wheel)
	input.dx, input.dy = 0, 0
end
-- Studio draws nothing while the computer is locked: tests can set this to run anyway.
if Workspace:GetAttribute("WithoutDrawing") then
	RunService.Heartbeat:Connect(frame)
else
	RunService:BindToRenderStep("Fight", Enum.RenderPriority.Camera.Value, frame)
end

UserInputService.InputBegan:Connect(function(i)
	if i.KeyCode == Enum.KeyCode.Return and now_ and now_.now.rounds.phase == "done" then
		ReplicatedStorage:WaitForChild("Again"):FireServer()
	end
end)

hud.wait("WAITING FOR THE SERVER")
ReplicatedStorage:WaitForChild("Ready"):FireServer()
