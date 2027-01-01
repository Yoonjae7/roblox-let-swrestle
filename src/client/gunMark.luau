-- Shows where the pistol fell: a small mark over it, or at the edge of the screen when it is behind you.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STUDS = require(Shared.units).STUDS
local letters = require(script.Parent.hudParts.letters)
local paper = require(script.Parent.hudParts.paper)
local picture = require(script.Parent.hudParts.picture)

local EDGE = 0.8 -- how far to the side of the screen it may go
local OVER = 0.45 -- metres over the gun
local GOLD = 0xffd166

local gunMark = {}
local screen: any = nil
local mark: any, arrow: any = nil, nil

local function build(root: any)
	local px = paper.dots(2)
	mark = paper.group(root, 0, 0)
	arrow = paper.painting(mark, 0, 0, px, "markArrow", picture.arrow)
	if arrow then arrow.AnchorPoint = Vector2.new(0.5, 0.5) end
	paper.word(mark, 0, -(letters.ROWS + 8) * px, px, GOLD, "Gun", "c")
end

-- Where the mark goes, from -1 to 1, and which way its arrow points: degrees clockwise, 180 is down.
-- x, y: where the gun is on the screen (paper.project); behind: behind the camera; wide: width by height.
function gunMark.at(x: number, y: number, behind: boolean, wide: number): (number, number, number)
	if not behind and math.abs(x) <= EDGE and math.abs(y) <= EDGE then return x, y, 180 end
	if behind then y = -math.abs(y) - 0.2 end
	local k = EDGE / math.max(math.abs(x), math.abs(y), 0.001)
	x, y = x * k, y * k
	return x, y, math.deg(math.atan2(x * wide, y)) -- slid to the edge, pointing outward
end

-- Once, with the PlayerGui.
function gunMark.start(playerGui: Instance)
	screen = paper.screen(playerGui, "GunMark", 11, build)
end

-- Every frame. camera: the one that draws (Workspace.CurrentCamera when left out).
function gunMark.update(m, camera: Camera?)
	local item = m and m.hidden and m.hidden.item
	screen.open(item ~= nil and item.weapon ~= nil and m.rounds.phase == "fight" and table.find(m.items, item) ~= nil)
	if not screen.shown then return end
	local x, y, far = paper.project(camera or Workspace.CurrentCamera, Vector3.new(item.pos.x, item.pos.y + OVER, item.pos.z) * STUDS)
	local turn
	x, y, turn = gunMark.at(x, y, far < 0.1 * STUDS, paper.W / paper.H)
	paper.place(mark, math.floor((x * 0.5 + 0.5) * paper.W + 0.5), math.floor((-y * 0.5 + 0.5) * paper.H + 0.5))
	if arrow then
		paper.put(arrow, "Rotation", math.floor(turn + 0.5))
		paper.put(arrow, "ImageTransparency", if os.clock() % 0.5 < 0.25 then 0 else 0.55)
	end
end

return gunMark
