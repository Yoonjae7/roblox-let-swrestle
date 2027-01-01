-- The server's side of the lobby: something to stand on, everybody's own Roblox body, and a copy of what
-- they wear on the head, for the fighter they turn into.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local maps = require(Shared.sim.world.maps) :: any
local about = require(Shared.lobby)

local lobby = {}
local inside: { [Player]: number } = {} -- who walks around now, and a number for each time
local times = 0

local worn = Instance.new("Folder")
worn.Name = "Avatars"
worn.Parent = ReplicatedStorage

-- Nobody sees these: every player draws the street alone.
local function solid(parent: Instance, name: string, min, max)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Transparency, p.CastShadow = name, true, 1, false
	p.Size = Vector3.new(max.x - min.x, max.y - min.y, max.z - min.z) * STUDS
	p.CFrame = CFrame.new(Vector3.new(min.x + max.x, min.y + max.y, min.z + max.z) / 2 * STUDS + about.AT)
	p.Parent = parent
end

function lobby.build()
	local folder = Instance.new("Folder")
	folder.Name = "LobbyFloor"
	solid(folder, "ground", { x = -8, y = -2, z = -18 }, { x = 10, y = 0, z = 18 })
	for _, b in maps[about.map].boxes do solid(folder, b.kind, b.min, b.max) end
	-- Higher than anybody can jump.
	solid(folder, "edge", { x = -6, y = 0, z = -17 }, { x = -5, y = 30, z = 17 })
	solid(folder, "edge", { x = 7.5, y = 0, z = -17 }, { x = 8.5, y = 30, z = 17 })
	solid(folder, "edge", { x = -6, y = 0, z = 15 }, { x = 8.5, y = 30, z = 16 })
	solid(folder, "edge", { x = -6, y = 0, z = -16 }, { x = 8.5, y = 30, z = -15 })
	local S = about.spawn
	local spawn_ = Instance.new("SpawnLocation")
	spawn_.Anchored, spawn_.Transparency, spawn_.CanCollide, spawn_.Neutral, spawn_.Duration = true, 1, false, true, 0
	spawn_.Size = Vector3.new(S.long * STUDS, 0.2, S.wide * STUDS)
	spawn_.CFrame = CFrame.new(Vector3.new(S.x, 0.02, S.z) * STUDS + about.AT) * CFrame.Angles(0, math.pi / 2, 0) -- looking at the shops
	spawn_.Parent = folder
	folder.Parent = Workspace
end

-- Hair, hats and glasses, where they sit on the head, and the colour of the skin.
local KEEP = { SpecialMesh = true, SurfaceAppearance = true, Decal = true, Texture = true }
local function remember(player: Player, character: Model)
	local head = character:FindFirstChild("Head") :: BasePart?
	if not head then return end
	local folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	folder:SetAttribute("Skin", head.Color)
	folder:SetAttribute("Head", head.Size.Y)
	for _, a in character:GetChildren() do
		local handle = if a:IsA("Accessory") then a:FindFirstChild("Handle") :: BasePart? else nil
		if not handle or handle:FindFirstChildWhichIsA("WrapLayer") then continue end -- clothes that bend only fit their own body
		local hook = handle:FindFirstChildWhichIsA("Attachment") -- has the name of the place on the body that it hangs on
		if not hook or not head:FindFirstChild(hook.Name) then continue end
		local copy = handle:Clone()
		for _, c in copy:GetChildren() do if not KEEP[c.ClassName] then c:Destroy() end end
		copy.Anchored, copy.CanCollide, copy.CanQuery, copy.CanTouch, copy.Massless = true, false, false, false, true
		copy:SetAttribute("At", head.CFrame:ToObjectSpace(handle.CFrame))
		copy.Parent = folder
	end
	local old = worn:FindFirstChild(folder.Name)
	if old then old:Destroy() end
	folder.Parent = worn
end

function lobby.isIn(player: Player): boolean
	return inside[player] ~= nil and player.Character ~= nil
end

-- How far apart two of them stand, in studs.
function lobby.between(a: Player, b: Player): number
	local p, q = a.Character and a.Character.PrimaryPart, b.Character and b.Character.PrimaryPart
	return if p and q then (p.Position - q.Position).Magnitude else math.huge
end

function lobby.enter(player: Player)
	times += 1
	local mine = times
	inside[player] = mine
	player.CameraMinZoomDistance, player.CameraMaxZoomDistance = 4, 18
	local good, problem = pcall(function() player:LoadCharacterAsync() end)
	if not good then warn(problem) end
	if inside[player] ~= mine then -- a fight began meanwhile
		if not inside[player] then lobby.leave(player) end
		return
	end
	local character = player.Character
	local human = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not human then return end
	human.Died:Once(function()
		task.wait(2)
		if inside[player] == mine and player.Parent then lobby.enter(player) end
	end)
	for _ = 1, 50 do
		if player:HasAppearanceLoaded() or not player.Parent then break end
		task.wait(0.2)
	end
	if character.Parent then remember(player, character) end
end

function lobby.leave(player: Player)
	inside[player] = nil
	local character = player.Character
	if character then
		player.Character = nil
		character:Destroy()
	end
end

Players.PlayerRemoving:Connect(function(player)
	inside[player] = nil
	local old = worn:FindFirstChild(tostring(player.UserId))
	if old then old:Destroy() end
end)

return lobby
