-- Hold Tab: the two gun slots and the spare bullets.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local gunSpec = require(Shared.sim.combat.gunSpec)
local letters = require(script.Parent.hudParts.letters)
local paper = require(script.Parent.hudParts.paper)

local GUN = { 128, 52 } -- a picture of a gun, in its own pixels
local KINDS = { "light", "heavy", "sniper" }
local HELD = 0xffd166
local u = paper.u

local slots = {}
local screen: any = nil
local p_: any = nil -- whose guns
local shown = ""

local function card(parent: any, x: number, y: number, w: number, h: number, k: number, i: number)
	local gun = p_.guns[i]
	local held = gun ~= nil and gun == p_.weapon and not p_.holstered
	local pad, big, small = u(20), paper.dots(3), paper.small()
	paper.box(parent, x, y, w, h, if held then 0x37343d else 0x2a2931)
	paper.box(parent, x, y + h - u(5), w, u(5), if held then HELD else 0x55535f)
	paper.word(parent, x + pad, y + u(14), big, if held then HELD else paper.GREY, tostring(i), "l", { bare = true })
	if held then paper.word(parent, x + w - pad, y + u(16), small, HELD, "In hand", "r", { bare = true }) end
	local low = y + h - u(18) - letters.ROWS * small
	if not gun then
		paper.word(parent, x + pad, low - u(10) - letters.ROWS * big, big, paper.GREY, "Empty slot", "l", { bare = true })
		paper.word(parent, x + pad, low, small, paper.GREY, "Look at a gun and press E", "l", { bare = true, most = w - pad * 2 })
		return
	end
	local spec = gunSpec(gun.id, gun.mode)
	paper.picture(parent, x + (w - GUN[1] * k) // 2, y + u(30), k, gun.id)
	local count = paper.word(parent, x + w - pad, low - u(6), big, paper.TAPE, `{gun.ammo} / {spec.magazine}`, "r", { bare = true })
	paper.word(parent, x + pad, low - u(10) - letters.ROWS * big, big, paper.TAPE, spec.name, "l", { bare = true })
	local about = { `{spec.ammoName} bullets` }
	if spec.label then table.insert(about, spec.label) end
	paper.word(parent, x + pad, low, small, paper.DIM, table.concat(about, "  ·  "), "l", { bare = true, most = w - pad * 3 - count.wide })
end

local function build(root: any)
	if not p_ then return end
	paper.box(root, 0, 0, paper.W, paper.H, 0x15141a, 0.2)
	local n = Config.carry.slots
	local k = math.max(2, math.floor(paper.S * 3 + 0.5))
	local gap, w = u(22), GUN[1] * k + u(44)
	while k > 1 and n * w + gap > paper.W - u(20) do
		k -= 1
		w = GUN[1] * k + u(44)
	end
	local big, small = paper.dots(4), paper.small()
	local h = u(30) + GUN[2] * k + u(20) + letters.ROWS * paper.dots(3) + u(10) + letters.ROWS * small + u(18)
	local all = h + u(30) + letters.ROWS * (big + small) + u(8)
	local x, y = (paper.W - n * w - gap) // 2, (paper.H - all) // 2
	for i = 1, n do card(root, x + (i - 1) * (w + gap), y, w, h, k, i) end
	local each = (n * w + gap) // #KINDS
	for i, kind in KINDS do
		local middle = x + (i - 1) * each + each // 2
		local left = p_.spare[kind] or 0
		paper.word(root, middle, y + h + u(30), big, if left > 0 then paper.TAPE else paper.GREY, tostring(left), "c")
		paper.word(root, middle, y + h + u(38) + letters.ROWS * big, small, paper.DIM, `{Config.ammo[kind].ammoName} bullets`, "c")
	end
end

-- Once, with the PlayerGui.
function slots.start(playerGui: Instance)
	screen = paper.screen(playerGui, "Slots", 15, build)
end

-- Every frame. open: is Tab held down? p: your fighter.
function slots.update(open: boolean, p)
	if not open or not p then
		screen.open(false)
		shown = ""
		return
	end
	-- Drawn again only when something on it changed.
	local now = { tostring(table.find(p.guns, p.weapon)), tostring(p.holstered) }
	for _, g in p.guns do table.insert(now, `{g.id} {g.ammo} {g.mode}`) end
	for _, kind in KINDS do table.insert(now, tostring(p.spare[kind])) end
	local id = table.concat(now, "|")
	p_ = p
	if id == shown and screen.shown then return end
	shown = id
	if screen.shown then screen.again() else screen.open(true) end
end

return slots
