-- Your own hands and the gun in them, while the camera looks through your eyes.
-- Where everything goes comes from shared/firstPerson, seen from the camera in metres.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local REAL = require(Shared.units).STUDS
-- Roblox's camera sees nothing nearer than half a stud, and the wrists are nearer. Twice as big and
-- twice as far away looks the same, and lets them in.
local SIZE = 4
local STUDS = REAL * SIZE
local live = require(Shared.firstPerson.live)
local read = require(Shared.firstPerson.read)
local build = require(script.Parent.build)

local firstPerson = {}

local DATA: { [string]: any } = {
	pistol = require(Shared.firstPerson.pistol), smg = require(Shared.firstPerson.smg),
	rifle = require(Shared.firstPerson.rifle), sniper = require(Shared.firstPerson.sniper),
}
local ABOUT = DATA.pistol.about -- what is the same for all guns
local FAR = CFrame.new(0, -400, 0) -- where hidden things wait
local LENS = math.tan(math.rad(ABOUT.fov) / 2) -- the web game draws this view through a narrower lens
local DEPTH = 0.25 -- at this depth it looks exactly the same here; nearer and further almost
local CASES = 14 -- the fastest gun has so many in the air
local CASE = { length = 0.019, radius = 0.0046 } -- of a light round
local STRAP, LEATHER = { wide = 0.025, thick = 0.0032, pieces = 14 }, Color3.fromRGB(138, 92, 53)

local state, out = live.new(DATA.pistol), read.new()
local folder: Folder
local guns: { [string]: any } = {}
local held: any = nil -- the one on screen
local arms: { [string]: any } = {}
local cases: { any }, nextCase = {}, 0 -- small ones, for every gun but the bolt rifle
local flying: { any } = {} -- everything that can fall: cases and old magazines, a fixed set
local strap: { Part }, points = {}, {}
local view = CFrame.identity -- the camera, moved so this view looks as through its own lens
local there, drawn = false, false -- there: your hands hold the gun up. drawn: and it isn't behind a scope

local function cframe(p): CFrame
	return CFrame.new(p.x * STUDS, p.y * STUDS, p.z * STUDS, p.qx, p.qy, p.qz, p.qw)
end

local function prepare(part: BasePart)
	part.CastShadow = false
	part.CFrame = FAR
	part.Parent = folder
end

local function block(shape: Enum.PartType, size: Vector3, colour: Color3): Part
	local p = Instance.new("Part")
	p.Shape, p.Size, p.Color, p.Material = shape, size, colour, Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	prepare(p)
	return p
end

-- A copy of a part of the gun and all that is on it, to throw away. `rounds`: only there when some are left.
local function copyOf(gun, from)
	local old = { flight = nil, parts = {}, loaded = true }
	local function copy(node, at: CFrame, rounds: boolean)
		for _, p in node.pieces do
			local part = p.part:Clone()
			prepare(part)
			table.insert(old.parts, { part = part, offset = at * p.middle, rounds = rounds })
		end
		for _, n in gun.nodes do if n.parent == node then copy(n, at * n.rest, rounds or n.hides == "roundsShown") end end
	end
	copy(from, CFrame.identity, false)
	table.insert(flying, old)
	return old
end

local function buildGun(id: string)
	local about = DATA[id].about
	local N, clear = about.nodes, about.clear or {}
	local gun = { id = id, about = about, nodes = {}, old = nil :: any, cases = nil :: any, last = 0 }
	local byName = {}
	for _, n in build.open(id, SIZE).nodes do
		local node = { name = n.name, rest = n.rest, parent = if n.parent then byName[n.parent] else nil, pieces = {}, place = CFrame.identity, hidden = false }
		byName[n.name] = node
		table.insert(gun.nodes, node)
		if n.name == N.sling then continue end -- moves like cloth: made of short pieces here
		for _, piece in n.pieces do
			local part = piece.part:Clone()
			if piece.about.picture then build.skin(id).Parent = part end
			if clear[n.name] then part.Transparency = 1 - clear[n.name] end
			if about.shines and table.find(about.shines, n.name) then part.Material = Enum.Material.Neon end
			prepare(part)
			table.insert(node.pieces, { part = part, middle = CFrame.new(piece.middle) })
		end
	end
	byName[N.gun].from, byName[N.slide].from, byName[N.trigger].from, byName[N.magazine].from = "gun", "slide", "trigger", "magazine"
	byName[N.round].hides = "roundShown"
	for _, name in N.rounds do byName[name].hides = "roundsShown" end
	gun.old = copyOf(gun, byName[N.magazine])
	if N.held then -- the bolt rifle: its rounds are handled one by one
		byName[N.round].from, byName[N.held].from = "round", "taken"
		byName[N.empty].hides, byName[N.heldRound].hides, byName[N.heldCase].hides = "emptyShown", "heldRoundShown", "heldCaseShown"
		gun.cases = { copyOf(gun, byName[N.heldCase]), copyOf(gun, byName[N.heldCase]) }
	end
	guns[id] = gun
end

local function buildArm(side: string)
	local arm = { parts = {} }
	for _, n in build.open(`{side}Arm`, SIZE).nodes do
		for _, piece in n.pieces do
			local part = piece.part:Clone()
			build.skin(`{side}Arm@me`).Parent = part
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
	for _, id in { "pistol", "smg", "rifle", "sniper" } do
		buildGun(id)
		for name in DATA[id].clips do read.open(DATA[id], name) end -- unpacked now, not in the middle of a fight
	end
	held = guns.pistol
	for i = 1, CASES do
		local part = block(Enum.PartType.Cylinder, Vector3.new(CASE.length, CASE.radius * 2, CASE.radius * 2) * STUDS, Color3.fromRGB(214, 160, 74))
		cases[i] = { flight = nil, loaded = true, size = CASE, parts = { { part = part, offset = CFrame.Angles(0, math.pi / 2, 0) } } }
		table.insert(flying, cases[i])
	end
	for i = 1, STRAP.pieces do
		strap[i] = block(Enum.PartType.Block, Vector3.new(STRAP.wide, STRAP.thick, 0.05) * STUDS, LEATHER)
		strap[i].Name = "Sling"
	end
	for i = 1, STRAP.pieces + 1 do points[i] = { x = 0, y = 0, z = 0 } end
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
	for _, n in held.nodes do
		n.place = if n.from then cframe((out :: any)[n.from]) else (if n.parent then n.parent.place else CFrame.identity) * n.rest
		n.hidden = (n.hides and not (state :: any)[n.hides]) or (n.parent and n.parent.hidden) or false
		for _, p in n.pieces do p.part.CFrame = if n.hidden then FAR else view * n.place * p.middle end
	end
end

-- The leather sling: short flat pieces from point to point.
local function placeStrap()
	local gun = view * cframe(out.gun)
	for i, part in strap do
		local a, b = points[i], points[i + 1]
		local from, to = Vector3.new(a.x, a.y, a.z) * STUDS, Vector3.new(b.x, b.y, b.z) * STUDS
		local way = (to - from).Unit
		local side = (Vector3.xAxis - way * way.X).Unit
		local narrow = math.min(1, 0.55 + math.min(i - 0.5, STRAP.pieces + 0.5 - i) * 0.46) -- at the studs
		part.Size = Vector3.new(STRAP.wide * narrow * STUDS, STRAP.thick * STUDS, (to - from).Magnitude * 1.06)
		part.CFrame = gun * CFrame.fromMatrix((from + to) / 2, side, way:Cross(side), way)
	end
end

local function hideGun()
	for _, n in held.nodes do for _, p in n.pieces do p.part.CFrame = FAR end end
	if held.about.nodes.sling then for _, p in strap do p.CFrame = FAR end end
end
local function hideAll()
	hideGun()
	for _, a in arms do for _, p in a.parts do p.part.CFrame = FAR end end
end

-- Another gun comes up: what the old one threw keeps falling.
local function change(id: string)
	if drawn then hideGun() end
	held = guns[id]
	live.use(state, DATA[id], id)
end

local function throwCase()
	local about = held.about
	local case
	if held.cases then
		held.last = held.last % #held.cases + 1
		case = held.cases[held.last]
	else
		nextCase = nextCase % CASES + 1
		case = cases[nextCase]
		local size = about.shell or CASE
		if case.size ~= size then
			case.size = size
			case.parts[1].part.Size = Vector3.new(size.length, size.radius * 2, size.radius * 2) * STUDS
		end
	end
	case.flight = live.shell(state, out.gun, math.random)
end

function firstPerson.handle(e, me: string)
	if e.id ~= me or not held then return end
	if e.type == "shot" then
		live.shot(state, math.random)
		if not held.about.nodes.held then throwCase() end -- a bolt throws it out later
	elseif e.type == "land" then live.land(state, e.impact)
	elseif e.type == "jump" then live.jump(state)
	elseif e.type == "modeSwitch" then live.modeSwitch(state)
	else
		live.beat(state, e.type)
		if e.type == "shellOut" and held.about.nodes.held then throwCase() end
	end
end

-- The end of the barrel in the world, in metres.
function firstPerson.muzzle(): Vector3
	local x, y, z = read.point(out.gun, held.about.muzzle)
	return (view * Vector3.new(x * STUDS, y * STUDS, z * STUDS)) / REAL
end

-- How far into looking the gun over, 0 when you don't.
function firstPerson.inspecting(): number
	return state.inspectTime
end

-- The gun on screen: "pistol", "smg", "rifle" or "sniper". With empty hands the last one.
function firstPerson.gun(): string
	return state.id
end

-- For look/scope: how far the eye is behind the scope, 0 to 1, and how the gun sways there.
function firstPerson.scope(): (number, number, number, number)
	return if there then state.through else 0, state.lagX.x, state.lagY.x, state.flip.x
end

-- p: you. camera: where the camera is now. third: 1 when it looks over the shoulder.
function firstPerson.update(dt: number, p, camera: CFrame, dx: number, dy: number, phase: number, time: number, third: number)
	local id = p.weapon and p.weapon.id
	if id and id ~= held.id and guns[id] then change(id) end
	live.step(state, dt, p, math.sqrt(p.vel.x ^ 2 + p.vel.z ^ 2), dx, dy, phase, time)
	there = state.shown and third < 0.5 and not p.down and not p.grapple
	local draw = there and state.gunShown -- through a scope only the scope is drawn
	if drawn and not draw then hideAll() end
	drawn = draw
	if there then
		local closer = DEPTH * (1 - LENS / math.tan(math.rad(Workspace.CurrentCamera.FieldOfView) / 2))
		view = camera * CFrame.new(0, 0, closer * STUDS)
		read.pose(read.open(DATA[held.id], state.clip), state.at, out, state)
		if draw then
			placeGun()
			if held.about.nodes.sling then
				live.sling(state, out.gun, dt, points)
				placeStrap()
			end
			placeArm("right")
			placeArm("left")
		end
		if state.dropNow then
			held.old.flight = live.oldMagazine(state, out.gun)
			held.old.loaded = p.weapon.ammo > 1
		end
	end
	for _, f in flying do
		if not f.flight then continue end
		local goes = there and live.fly(f.flight, dt)
		if not goes then f.flight = nil end
		local at = if goes then view * cframe(f.flight) else FAR
		for _, q in f.parts do q.part.CFrame = if q.rounds and not f.loaded then FAR else at * q.offset end
	end
end

return firstPerson
