-- Makes a fighter look like the player inside: their skin colour on the painted body, and their own hair and hats.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local build = require(script.Parent.build)

local avatar = {}

local SKIN = { 0x4a2620, 0x74402f, 0x9d6143, 0xc3865c, 0xdfab7e } -- the painted skin, dark to light
local MIDDLE = 4 -- this one is the colour itself
local SHIRT, RED = { 0x10283a, 0x174a5e, 0x1f7685, 0x3faab0 }, { 0x3c0d14, 0x66131b, 0x961d20, 0xc42e27 } -- so that two players differ

local function parts(hex: number): (number, number, number)
	return hex // 0x10000, hex // 0x100 % 0x100, hex % 0x100
end
-- As a picture holds it: red comes first.
local function packed(r: number, g: number, b: number): number
	return math.clamp(math.round(r), 0, 255) + math.clamp(math.round(g), 0, 255) * 0x100 + math.clamp(math.round(b), 0, 255) * 0x10000
end

-- Which colours of the painting turn into which.
local function swaps(skin: Color3, red: boolean?): { [number]: number }
	local list = {}
	local mr, mg, mb = parts(SKIN[MIDDLE])
	for _, hex in SKIN do
		local r, g, b = parts(hex)
		-- As much darker or lighter as the painted one. A very dark skin keeps a little of the light.
		list[packed(r, g, b)] = packed(skin.R * 255 * r / mr + 4, skin.G * 255 * g / mg + 4, skin.B * 255 * b / mb + 4)
	end
	if red then
		for i, hex in SHIRT do list[packed(parts(hex))] = packed(parts(RED[i])) end
	end
	return list
end

-- Your own: asked for once, before your arms are made.
function avatar.own()
	local good, colour = pcall(function() return Players:GetHumanoidDescriptionFromUserIdAsync(Players.LocalPlayer.UserId).HeadColor end)
	build.paints.me = if good then swaps(colour) else {}
end

local function clothes(user: number): Instance?
	local all = ReplicatedStorage:FindFirstChild("Avatars")
	return all and all:FindFirstChild(tostring(user))
end

-- The name of someone else's body, for fighters.dress.
function avatar.look(user: number): string
	local c = clothes(user)
	local who = `u{math.abs(user)}`
	build.paints[who] = swaps(c and c:GetAttribute("Skin") :: any or Color3.fromRGB(195, 134, 92), true)
	return `player@{who}`
end

-- What they wear on the head: { part, at }, as big as a fighter's head needs it. head: its height in studs.
function avatar.hats(user: number, head: number): { any }
	local c, list = clothes(user), {}
	if not c then return list end
	local k = head / (c:GetAttribute("Head") :: any or 1.2)
	for _, h in c:GetChildren() do
		local at = h:GetAttribute("At") :: CFrame?
		if not h:IsA("BasePart") or not at then continue end
		local part = h:Clone()
		part.Size *= k
		for _, m in part:GetChildren() do
			if m:IsA("SpecialMesh") then m.Scale *= k m.Offset *= k end
		end
		part.CastShadow = false
		table.insert(list, { part = part, at = at.Rotation + at.Position * k })
	end
	return list
end

return avatar
