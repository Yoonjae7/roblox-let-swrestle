-- Keyboard and mouse into one command a step. Quick taps are never lost.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local measure = require(Shared.sim.fighter.measure)

local MAX_PITCH = 1.45
local K = Enum.KeyCode

local input = {
	active = false,
	free = false, -- the mouse is needed for clicking, but the keys still count
	yaw = 0, pitch = 0, dx = 0, dy = 0, -- where you look; how far the mouse went since last asked
	sensitivity = 1, -- from the menu
	zoom = 1, -- aiming slows the mouse to match what you see
	wheel = { ready = false, open = false, kind = "throw", x = 0, y = 0, on = false, still = false, throw = Config.throws.first, strike = Config.specials.first },
}

-- Keys that count as one press, and what they set.
local PRESS = { [K.Space] = "jump", [K.N] = "inspect", [K.B] = "switchMode", [K.E] = "pickUp", [K.X] = "tackle", [K.C] = "ducked", [K.F] = "blocked", [K.Q] = "kicked", [K.Three] = "holster" }
local NUMBER = { [K.One] = 0, [K.Two] = 1, [K.Three] = 2 }
local taps: any = {}
local slot, pick, special = -1, -1, ""
local firing, aiming = false, false

local function held(key: Enum.KeyCode): number
	return if input.active and UserInputService:IsKeyDown(key) then 1 else 0
end

function input.clear()
	table.clear(taps)
	slot, pick, special, firing, aiming = -1, -1, "", false, false
	input.wheel.open = false
end

UserInputService.InputBegan:Connect(function(i, taken)
	if not input.active or taken then return end
	if i.UserInputType == Enum.UserInputType.MouseButton1 then
		firing, taps.fire = true, true
	elseif i.UserInputType == Enum.UserInputType.MouseButton2 then
		aiming = true
	elseif i.KeyCode == K.R then
		local w = input.wheel
		if w.ready then w.open, w.on, w.kind, w.x, w.y = true, true, "strike", 0, 0 else taps.reload = true end
	else
		if PRESS[i.KeyCode] then taps[PRESS[i.KeyCode]] = true end
		local n = NUMBER[i.KeyCode]
		if n then
			pick = n
			if n < 2 then slot = n end
		end
	end
end)

UserInputService.InputEnded:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 then firing = false end
	if i.UserInputType == Enum.UserInputType.MouseButton2 then aiming = false end
	if i.KeyCode == K.R and input.wheel.open then -- let go: throw it
		input.wheel.open = false
		special = input.wheel.strike
	end
end)

UserInputService.WindowFocusReleased:Connect(input.clear)

-- The mouse on the wheel: whichever way it went last.
local function point(dx: number, dy: number)
	local w, W = input.wheel, Config.throws.wheel
	w.x += dx
	w.y += dy
	local far = math.sqrt(w.x * w.x + w.y * w.y)
	if far > W.reach then w.x *= W.reach / far w.y *= W.reach / far end
	if not w.on or far < W.move then return end
	local at = if math.abs(w.x) > math.abs(w.y) then (if w.x > 0 then "right" else "left") else (if w.y > 0 then "down" else "up")
	for name, t in (if w.kind == "strike" then Config.specials else Config.throws).list :: any do
		if t.at == at then w[w.kind] = name end
	end
end

-- Once a frame: the mouse turns the view.
function input.look(): ()
	local locked = input.active and not input.free
	UserInputService.MouseBehavior = if locked then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = not locked
	if not locked then return end
	local d = UserInputService:GetMouseDelta()
	if input.wheel.still then return point(d.X, d.Y) end
	local s = Config.camera.mouseSensitivity * input.sensitivity / input.zoom
	input.yaw -= d.X * s
	input.pitch = math.clamp(input.pitch - d.Y * s, -MAX_PITCH, MAX_PITCH)
	input.dx += d.X
	input.dy += d.Y
end

-- As if this key went down: a line of trash talk clicked with the mouse.
function input.choose(n: number) pick = n end
function input.skip() taps.jump = true end

-- Tab shows what you carry.
function input.slots(): boolean return held(K.Tab) == 1 end

function input.command()
	local cmd = measure.emptyCommand() :: any
	cmd.forward, cmd.right = held(K.W) - held(K.S), held(K.D) - held(K.A)
	cmd.sprint = held(K.LeftShift) == 1
	cmd.yaw, cmd.pitch = input.yaw, input.pitch
	cmd.jump, cmd.reload, cmd.inspect, cmd.switchMode = taps.jump == true, taps.reload == true, taps.inspect == true, taps.switchMode == true
	cmd.pickUp, cmd.tackle, cmd.toggleHolster = taps.pickUp == true, taps.tackle == true, taps.holster == true
	cmd.crouch = held(K.C) == 1 or taps.ducked == true
	cmd.block = held(K.F) == 1 or taps.blocked == true
	cmd.defend = taps.blocked == true
	cmd.kick = held(K.Q) == 1 or taps.kicked == true
	cmd.fire, cmd.aim = firing or taps.fire == true, aiming
	cmd.slot, cmd.pick, cmd.special, cmd.wheel = slot, pick, special, if input.wheel.on and input.wheel.kind == "throw" then input.wheel.throw else ""
	table.clear(taps)
	slot, pick, special = -1, -1, ""
	return cmd
end

return input
