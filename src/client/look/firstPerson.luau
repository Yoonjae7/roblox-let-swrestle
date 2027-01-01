-- Your own hands and the pistol, while the camera looks through your eyes.
-- Where everything goes comes from shared/firstPerson, seen from the camera in metres.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local REAL = require(Shared.units).STUDS
-- Roblox's camera sees nothing nearer than half a stud, and the wrists are nearer. Twice as big and
-- twice as far away looks the same, and lets them in.
local SIZE = 2
local STUDS = REAL * SIZE
local live = require(Shared.firstPerson.live)
local read = require(Shared.firstPerson.read)
local data = require(Shared.firstPerson.pistol) :: any
local build = require(script.Parent.build)

local firstPerson = {}

local ABOUT = data.about
local GUN, FAR = "pistol", CFrame.new(0, -400, 0) -- where hidden things wait
local LENS = math.tan(math.rad(ABOUT.fov) / 2) -- the web game draws this view through a narrower lens
local DEPTH = 0.42 -- at this depth it looks exactly the same here; nearer and further almost

local state, out = live.new(data), read.new()
local folder: Folder
local nodes: { any } = {}
local arms: { [string]: any } = {}
local fallen: { any } = {} -- the old magazine and the cases, a fixed set
local nextCase = 0
local view = CFrame.identity -- the camera, moved so this view looks as through its own lens
local shown = true

local function cframe(p): CFrame
	return CFrame.new(p.x * STUDS, p.y * STUDS, p.z * STUDS, p.qx, p.qy, p.qz, p.qw)
end

local function prepare(part: BasePart)
	part.CastShadow = false
	part.Parent = folder
end

local function buildGun()
	local byName = {}
	for _, n in build.open(GUN, SIZE).nodes do
		local node = { name = n.name, rest = n.rest, parent = if n.parent then byName[n.parent] else nil, pieces = {}, place = CFrame.identity, hidden = false }
		for _, piece in n.pieces do
			local part = piece.part:Clone()
			if piece.about.picture then build.skin(GUN).Parent = part end
			prepare(part)
			table.insert(node.pieces, { part = part, middle = CFrame.new(piece.middle) })
		end
		byName[n.name] = node
		table.insert(nodes, node)
	end
	local N = ABOUT.nodes
	byName[N.gun].from, byName[N.slide].from, byName[N.trigger].from, byName[N.magazine].from = "gun", "slide", "trigger", "magazine"
	byName[N.round].hides = "roundShown"
	for _, name in N.rounds do byName[name].hides = "roundsShown" end

	-- The magazine that falls out is a copy of the real one.
	local old = { flight = nil, parts = {} }
	local function copy(node, at: CFrame)
		for _, p in node.pieces do
			local part = p.part:Clone()
			prepare(part)
			table.insert(old.parts, { part = part, offset = at * p.middle })
		end
		for _, n in nodes do if n.parent == node and not n.hides then copy(n, at * n.rest) end end
	end
	copy(byName[N.magazine], CFrame.identity)
	table.insert(fallen, old)
	for _ = 1, 6 do
		local case = Instance.new("Part")
		case.Size, case.Color, case.Material = Vector3.new(0.009, 0.009, 0.019) * STUDS, Color3.fromRGB(214, 160, 74), Enum.Material.SmoothPlastic
		case.Anchored, case.CanCollide, case.CanQuery, case.CanTouch = true, false, false, false
		prepare(case)
		table.insert(fallen, { flight = nil, parts = { { part = case, offset = CFrame.identity } } })
	end
end

local function buildArm(side: string)
	local arm = { parts = {} }
	for _, n in build.open(`{side}Arm`, SIZE).nodes do
		for _, piece in n.pieces do
			local part = piece.part:Clone()
			build.skin(`{side}Arm`).Parent = part
			local bones = {}
			for _, name in ABOUT.bones do bones[name] = part:FindFirstChild(name, true) end
			prepare(part)
			table.insert(arm.parts, { part = part, middle = CFrame.new(piece.middle), bones = bones, rest = {} })
			for name, at in ABOUT.rest[side] do arm.parts[#arm.parts].rest[name] = CFrame.new(at[1] * STUDS, at[2] * STUDS, at[3] * STUDS) end
		end
	end
	arms[side] = arm
end

function firstPerson.build(world: Instance)
	folder = Instance.new("Folder")
	folder.Name = "Hands"
	buildGun()
	buildArm("right")
	buildArm("left")
	folder.Parent = world
end

local FINGERS = { "index1", "index2", "index3", "middle1", "middle2", "middle3", "ring1", "ring2", "ring3", "little1", "little2", "little3", "thumb1", "thumb2", "thumb3" }
local function placeArm(side: string)
	local a = (out :: any)[side]
	local hand = cframe(a.hand)
	local back = hand:Inverse()
	for _, p in arms[side].parts do
		p.part.CFrame = view * hand * p.middle
		for _, name in { "fore", "upper", "shoulder" } do
			p.bones[name].Transform = p.rest[name]:Inverse() * (back * cframe(a[name]))
		end
		for i, name in FINGERS do
			local q = a.fingers[i]
			p.bones[name].Transform = CFrame.new(0, 0, 0, q.qx, q.qy, q.qz, q.qw)
		end
	end
end

local function placeGun()
	for _, n in nodes do
		n.place = if n.from then cframe((out :: any)[n.from]) else (if n.parent then n.parent.place else CFrame.identity) * n.rest
		n.hidden = (n.hides and not (state :: any)[n.hides]) or (n.parent and n.parent.hidden) or false
		for _, p in n.pieces do p.part.CFrame = if n.hidden then FAR else view * n.place * p.middle end
	end
end

local function hideAll()
	for _, n in nodes do for _, p in n.pieces do p.part.CFrame = FAR end end
	for _, a in arms do for _, p in a.parts do p.part.CFrame = FAR end end
end

function firstPerson.handle(e, me: string)
	if e.id ~= me then return end
	if e.type == "shot" then
		live.shot(state, math.random)
		nextCase = nextCase % 6 + 1
		fallen[nextCase + 1].flight = live.shell(state, out.gun, math.random)
	elseif e.type == "land" then live.land(state, e.impact)
	elseif e.type == "jump" then live.jump(state)
	elseif e.type == "modeSwitch" then live.modeSwitch(state)
	else live.beat(state, e.type) end
end

-- The end of the barrel in the world, in metres.
function firstPerson.muzzle(): Vector3
	local x, y, z = read.point(out.gun, ABOUT.muzzle)
	return (view * Vector3.new(x * STUDS, y * STUDS, z * STUDS)) / REAL
end

-- How far into looking the gun over, 0 when you don't.
function firstPerson.inspecting(): number
	return state.inspectTime
end

-- p: you. camera: where the camera is now. third: 1 when it looks over the shoulder.
function firstPerson.update(dt: number, p, camera: CFrame, dx: number, dy: number, phase: number, time: number, third: number)
	live.step(state, dt, p, math.sqrt(p.vel.x ^ 2 + p.vel.z ^ 2), dx, dy, phase, time)
	local show = state.shown and third < 0.5 and not p.down and not p.grapple
	if not show then
		if shown then hideAll() end
		shown = false
	else
		shown = true
		local closer = DEPTH * (1 - LENS / math.tan(math.rad(Workspace.CurrentCamera.FieldOfView) / 2))
		view = camera * CFrame.new(0, 0, closer * STUDS)
		read.pose(read.open(data, state.clip), state.at, out, state)
		placeGun()
		placeArm("right")
		placeArm("left")
		if state.dropNow then fallen[1].flight = live.oldMagazine(state, out.gun) end
	end
	for _, f in fallen do
		if f.flight and (not show or not live.fly(f.flight, dt)) then f.flight = nil end
		local at = if f.flight then view * cframe(f.flight) else FAR
		for _, q in f.parts do q.part.CFrame = at * q.offset end
	end
end

return firstPerson
