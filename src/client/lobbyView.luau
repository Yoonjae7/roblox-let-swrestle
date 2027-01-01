-- The lobby on your screen: you walk around as yourself, the three to fight stand in front of the shops, and
-- another player can be asked for a fight. Key E near someone; Y and N to answer.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local STUDS = require(Shared.units).STUDS
local about = require(Shared.lobby)
local read = require(Shared.moves.read)
local letters = require(script.Parent.hudParts.letters)
local paper = require(script.Parent.hudParts.paper)
local fighters = require(script.Parent.look.fighters)

local INK, CHALK, MAT, DIM = 0x17120d, 0xfff1d6, 0xee9a06, 0xb9b09b
local SAY = 4 -- seconds that a line stays
local GREY = Color3.fromRGB(70, 62, 72) -- light from everywhere, so that Roblox bodies aren't black
local DIMMER = -0.15 -- and the shops a little darker, they blind from near

local lobby = { inside = false }
local does: any = {}
local folder: Folder
local people: { any } = {}
local prompts: { [Player]: ProximityPrompt } = {}
local hint: any, ask: any = nil, nil
local asker: any = nil -- { user, name, place, till }
local said, saidTill = nil :: string?, 0
local pose, clock = read.pose(), 0
local opened = true -- the keys walk

local function placeName(scene: string): string
	return string.upper(scene:sub(1, 1)) .. scene:sub(2)
end

local function prompt(parent: Instance, name: string, what: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ObjectText, p.ActionText, p.KeyboardKeyCode = name, what, Enum.KeyCode.E
	p.MaxActivationDistance, p.RequiresLineOfSight, p.HoldDuration = about.reach, false, 0
	p.Parent = parent
	return p
end

-- ---- Reed, Flint and Slab
local function build()
	for _, one in about.people do
		local o = (Config.opponents :: any)[one.who]
		local body = fighters.model(one.look, folder)
		body.folder.Parent = folder
		local at = Vector3.new(one.x, 0.125, one.z) * STUDS + about.AT
		local spot = Instance.new("Part")
		spot.Name, spot.Anchored, spot.Transparency, spot.CanQuery, spot.CanTouch = one.look, true, 1, false, false
		spot.Size = Vector3.new(0.6, 1.9, 0.6) * STUDS -- nobody walks through them
		spot.CFrame = CFrame.new(at + Vector3.yAxis * 0.95 * STUDS)
		spot.Parent = folder
		local sign = Instance.new("BillboardGui")
		sign.Size, sign.StudsOffsetWorldSpace, sign.LightInfluence, sign.MaxDistance = UDim2.fromScale(5, 1.3), Vector3.new(0, 1.3 * STUDS, 0), 0, 90
		for i, line in { string.upper(o.name), string.upper(o.level) } do
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency, t.Font, t.TextScaled, t.Text = 1, Enum.Font.Arcade, true, line
			t.Size, t.Position = UDim2.fromScale(1, if i == 1 then 0.58 else 0.4), UDim2.fromScale(0, if i == 1 then 0 else 0.6)
			t.TextColor3, t.TextStrokeTransparency, t.TextStrokeColor3 = paper.colour(if i == 1 then CHALK else one.colour), 0, paper.colour(INK)
			t.Parent = sign
		end
		sign.Parent = spot
		prompt(spot, o.name, "Fight").Triggered:Connect(function() does.fight(one.who) end)
		table.insert(people, { body = body, root = CFrame.new(at) * CFrame.Angles(0, one.yaw, 0), late = #people * 6.7 })
	end
end

-- ---- Words on the screen
local function buildHint(root: any)
	local px, big = paper.small(), paper.dots(3)
	local y = paper.H - paper.u(64)
	local line = `Walk up to someone and press E to fight.  Place: {placeName(does.place())}.  M: menu`
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then line = "Look around! To fight you need a keyboard and a mouse." end
	paper.word(root, paper.W // 2, y, px, CHALK, line, "c", { most = paper.W - paper.u(40) })
	if said then paper.word(root, paper.W // 2, y - letters.ROWS * big - paper.u(18), big, MAT, said, "c", { most = paper.W - paper.u(40) }) end
end

local function answer(yes: boolean)
	local a = asker
	if not a then return end
	asker = nil
	ask.open(false)
	does.answer(a.user, yes)
end

local function buildAsk(root: any)
	if not asker then return end
	local u, px, big = paper.u, paper.small(), paper.dots(3)
	local most, pad = math.min(paper.W - u(40), u(620)), u(24)
	local text = `{asker.name} wants to fight you`
	local high = #paper.rows(text, big, most - pad * 2) * (letters.ROWS + 4) * big
	local button = (letters.ROWS + 10) * big
	local h = pad + high + u(8) + letters.ROWS * px + u(20) + button + pad
	local p = paper.box(root, (paper.W - most) // 2, paper.top() + u(90), most, h, INK)
	paper.box(p, 0, 0, most, u(5), MAT)
	paper.text(p, most // 2, pad, big, CHALK, text, most - pad * 2, "c")
	paper.word(p, most // 2, pad + high + u(4), px, DIM, `Place: {placeName(asker.place)}`, "c", { bare = true })
	local y = h - pad - button
	local yes, no = { face = MAT, ink = INK, hot = CHALK, hotInk = INK, px = big }, { face = 0x2c241b, ink = CHALK, hot = MAT, hotInk = INK, px = big }
	local a, b = paper.buttonSize("Fight", "Y", big), paper.buttonSize("No", "N", big)
	local x = (most - a - b - u(14)) // 2
	paper.wordButton(p, x, y, "Fight", "Y", yes, function() answer(true) end)
	paper.wordButton(p, x + a + u(14), y, "No", "N", no, function() answer(false) end)
end

function lobby.say(text: string?)
	said, saidTill = text, os.clock() + SAY
	if hint.shown then hint.again() end
end

-- Somebody asks for a fight. name nil: they don't any more.
function lobby.asked(user: number, name: string?, place: string?)
	if not name then
		if asker and asker.user == user then
			asker = nil
			ask.open(false)
		end
		return
	end
	asker = { user = user, name = name, place = place, till = os.clock() + about.askFor }
	if ask.shown then ask.again() else ask.open(lobby.inside) end
end

-- ---- Coming and going
-- Keys walk, or they work the menu.
local controls: any = nil
function lobby.walk(on: boolean)
	opened = on
	if not controls then
		local module = Players.LocalPlayer:WaitForChild("PlayerScripts"):FindFirstChild("PlayerModule")
		controls = module and (require(module) :: any):GetControls()
	end
	if controls then if on then controls:Enable() else controls:Disable() end end
	hint.open(on and lobby.inside)
end

-- callbacks: fight(who), ask(player), answer(user, yes), place() -> the picked place
function lobby.start(playerGui: Instance, callbacks: any)
	does = callbacks
	folder = Instance.new("Folder")
	folder.Name = "LobbyPeople"
	hint, ask = paper.screen(playerGui, "LobbyHint", 8, buildHint), paper.screen(playerGui, "LobbyAsk", 20, buildAsk)
	UserInputService.InputBegan:Connect(function(i, taken)
		if taken or not asker or not lobby.inside then return end
		if i.KeyCode == Enum.KeyCode.Y then answer(true) elseif i.KeyCode == Enum.KeyCode.N then answer(false) end
	end)
end

function lobby.open()
	if #people == 0 then build() end
	folder.Parent = Workspace
	lobby.inside = true
	local L = game:GetService("Lighting")
	L.Ambient, L.OutdoorAmbient, L.ExposureCompensation = GREY, GREY, DIMMER
	for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.EmotesMenu } do pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, true) end
	UserInputService.MouseBehavior, UserInputService.MouseIconEnabled = Enum.MouseBehavior.Default, true
	lobby.walk(true)
end

function lobby.close()
	if not lobby.inside then return end
	lobby.inside, asker, said = false, nil, nil
	folder.Parent = nil
	local L = game:GetService("Lighting") -- a fight on the street keeps the same map
	L.Ambient, L.OutdoorAmbient, L.ExposureCompensation = Color3.new(), Color3.new(), 0
	ask.open(false)
	lobby.walk(true)
	for player, p in prompts do
		p:Destroy()
		prompts[player] = nil
	end
	for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.EmotesMenu } do pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, false) end
	local cam = Workspace.CurrentCamera :: Camera
	cam.CameraType = Enum.CameraType.Scriptable
end

function lobby.update(dt: number)
	clock += dt
	local cam = Workspace.CurrentCamera :: Camera
	local character = Players.LocalPlayer.Character
	local human = character and character:FindFirstChildOfClass("Humanoid")
	if human then
		if cam.CameraType ~= Enum.CameraType.Custom then cam.CameraType = Enum.CameraType.Custom end
		if cam.CameraSubject ~= human then cam.CameraSubject = human end
		cam.FieldOfView = 70
	end
	local stand = read.open("stand")
	for _, one in people do
		read.sample(stand, 1, clock + one.late, pose)
		fighters.put(one.body, one.root, { x = pose[read.HX], y = pose[read.HY], z = pose[read.HZ] }, pose)
	end
	-- Everybody else who walks here can be asked.
	for _, player in Players:GetPlayers() do
		if player == Players.LocalPlayer then continue end
		local c = player.Character
		local root = c and c:FindFirstChild("HumanoidRootPart")
		local old = prompts[player]
		if old and old.Parent ~= root then
			old:Destroy()
			prompts[player], old = nil, nil
		end
		if root and not old then
			local p = prompt(root, player.DisplayName, "Ask for a fight")
			p.Triggered:Connect(function() does.ask(player) end)
			prompts[player] = p
		end
	end
	for player in prompts do if not player.Parent then prompts[player] = nil end end
	if said and os.clock() > saidTill then lobby.say(nil) end
	if asker and os.clock() > asker.till then lobby.asked(asker.user) end
end

return lobby
