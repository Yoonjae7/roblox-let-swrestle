--!strict
-- What moves the gun in your hands while you play: recoil, sway, breathing, steps, aiming, sprinting,
-- landing, lowering and raising it, and the slide with each shot. Copied from the web game's
-- view/firstPerson/viewModel.js, number for number. Plain Luau: metres, seconds, radians.
--   local state = live.new(data)                                                  -- data: require("./pistol")
--   live.step(state, dt, me, speed, lookDX, lookDY, phase, time, play)            -- once a frame
--   read.pose(read.open(data, state.clip), state.at, out, state)                  -- then this
-- Between frames, when it happens: live.shot, live.beat, live.land, live.jump, live.modeSwitch.
local read = require("./read")
local gunSpec: (string, number?) -> any = require("../sim/combat/gunSpec") :: any
local Config = require("../Config")

local live = {}
local sin, cos, exp, min, max = math.sin, math.cos, math.exp, math.min, math.max

local function smooth(t: number): number return t * t * (3 - 2 * t) end
local function ease(rate: number, dt: number): number return 1 - exp(-rate * dt) end
local function clamp(v: number): number return max(-0.5, min(0.5, v)) end

type Spring = { k: number, c: number, x: number, v: number }
local function spring(stiff: number, damp: number): Spring return { k = stiff, c = damp, x = 0, v = 0 } end

function live.new(data: any, id: string?)
	local s = {
		data = data, id = id or "pistol",
		-- For you to read after `step`:
		root = { x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0 }, -- where the gun is held: metres and angles, added to those of the clip
		clip = "hip", at = 0,      -- what to play, and how many seconds into it
		shown = true,              -- false: gun and hands are put away
		roundShown = true,         -- the round in the chamber
		roundsShown = true,        -- the rounds in the magazine
		dropNow = false,           -- true for one frame: the old magazine falls (live.oldMagazine)
		-- For read.pose:
		open = 0, clipSlide = false, triggerBack = 0, trigger = 1, time = 0,
		-- Its own:
		back = spring(620, 34), flip = spring(430, 25), twist = spring(380, 24), -- recoil: back, muzzle up, sideways
		drop = spring(170, 17), bump = spring(520, 26),                          -- landings; reload hits
		lagX = spring(150, 17), lagY = spring(150, 17),                          -- weight when turning
		springs = {} :: { Spring },
		slideTime = 1, sprint = 0, move = 0, slide = 0, inspectTime = 0, wasDropped = false,
		weight = 1, cycleTime = 0.24, flashSize = 1,
	}
	s.springs = { s.back, s.flip, s.twist, s.drop, s.bump, s.lagX, s.lagY }
	return s
end
export type State = typeof(live.new({}))

-- ---- Things that happen ----
-- random: gives 0 to 1. Returns how big the muzzle flash is. Throw the case out with live.shell.
function live.shot(s: State, random: () -> number): number
	local spec = gunSpec(s.id)
	-- Fast guns kick less per shot, or they'd shake themselves off the screen.
	local kick = (min(1, s.cycleTime / 0.12) / s.weight) * (spec.kick or 1)
	s.back.v += 1.15 * kick
	s.flip.v += 3.3 * kick * kick
	s.twist.v += (random() * 2 - 1) * 1.1 * kick
	s.slideTime = 0
	return s.flashSize * (spec.flash or 1)
end
function live.land(s: State, impact: number) s.drop.v -= min(9, impact) * 0.05 * s.weight end
function live.jump(s: State) s.drop.v -= 0.16 * s.weight end
function live.modeSwitch(s: State) s.twist.v += 0.9; s.bump.v += 0.12 end

-- back, flip, twist, bump
local BEATS: { [string]: { number } } = {
	magOut = { 0, 0.35, 0, 0.25 }, magIn = { 0, 0.9, 0, 0.62 },
	slideBack = { 0.35, 0.5, 0, 0 }, slideForward = { -0.75, -1.7, 0, -0.2 },
}
-- The reload events of the rules: each one pushes on the gun, so you feel the parts hit.
function live.beat(s: State, name: string)
	local b = BEATS[name]
	if not b then return end
	s.back.v += b[1]
	s.flip.v += b[2]
	s.twist.v += b[3]
	s.bump.v += b[4]
end

-- ---- Every frame ----
-- The gun going down (t = 1: out of view). Returns metres down and the tilt.
function live.lower(t: number): (number, number)
	return -0.26 * smooth(t), -0.5 * smooth(t)
end

-- How far the slide is open after a shot, 0 to 1. t: seconds since the shot; cycle: seconds between shots.
function live.slideOpen(t: number, cycle: number): number
	local quick = min(1, (cycle * 0.85) / 0.085)
	if t < 0.022 * quick then return t / (0.022 * quick) end
	return min(1, max(0, 1 - (t - 0.03 * quick) / (0.055 * quick)))
end

-- me: the fighter of the rules. speed: m/s over the ground. lookDX, lookDY: mouse counts since the last frame.
-- phase: steps taken times pi, smoothed (see the web game's stepPhase). time: seconds of the match.
-- play(name): called for the sounds of an inspect; the reload's come from the rules.
function live.step(s: State, dt: number, me: any, speed: number, lookDX: number, lookDY: number, phase: number, time: number, play: ((string) -> ())?)
	local w = me.weapon
	s.dropNow, s.time = false, time
	if not w or me.bare then
		s.shown = false
		return
	end
	local about, clips, spec = s.data.about, s.data.clips, gunSpec(w.id, w.mode)
	local aim = smooth(me.aim)
	local hip = 1 - aim
	s.weight, s.cycleTime, s.flashSize = spec.weight, 60 / spec.roundsPerMinute, 1 - aim * 0.35
	s.sprint += ((if me.sprinting then 1 else 0) - s.sprint) * ease(13, dt)
	s.slide += ((if me.sliding then 1 else 0) - s.slide) * ease(12, dt)
	s.move += ((if me.grounded and not me.sliding then min(1, speed / Config.movement.runSpeed) else 0) - s.move) * ease(10, dt)
	s.lagX.v += clamp(lookDX * 0.012) * spec.weight * (0.35 + hip * 0.65)
	s.lagY.v += clamp(lookDY * 0.012) * spec.weight * (0.35 + hip * 0.65)
	-- Small fixed slices keep the springs the same at any frame rate.
	local left = min(dt, 0.1)
	while left > 0 do
		local h = min(left, 0.004)
		for _, o in s.springs do
			o.v += (-o.k * o.x - o.c * o.v) * h
			o.x += o.v * h
		end
		left -= 0.004
	end

	local ly, lr = live.lower(max(min(1, me.holsterBlend), me.swap))
	local sp = smooth(s.sprint) * hip
	local bob = s.move * (0.12 + hip * 0.88) * (1 + sp)
	local bobX, bobY = sin(phase) * 0.0055 * bob, -(1 - cos(phase * 2)) * 0.0036 * bob
	local still = 0.15 + hip * 0.85
	local breathe, drift = (sin(time * 1.6) + sin(time * 0.73) * 0.6) * 0.0011 * still, sin(time * 0.57 + 1) * 0.0045 * still

	-- What is being played
	local reloading, look = w.reloading > 0, if w.inspecting > 0 then 1 - w.inspecting / spec.inspectTime else 0
	local done = if reloading then 1 - w.reloading / w.reloadLength else look
	s.clip = if reloading then (if w.reloadFromEmpty then "reloadEmpty" else "reload") elseif look > 0 then "inspect" else "hip"
	local clip, playing = clips[s.clip], reloading or look > 0
	s.at = done * clip.length
	for _, e in clips.inspect.events do
		local at = e.at / clips.inspect.length
		if s.inspectTime < at and look >= at then
			if play then play(e.name) end
			live.beat(s, e.name)
		end
	end
	s.inspectTime = look

	-- From the hip to exactly behind the sights
	local root, h = s.root, about.hip
	root.x = h[1] * hip + bobX - s.lagX.x * 0.05 - sp * 0.03
	root.y = h[2] * hip - about.sightHeight * aim + bobY + breathe + s.lagY.x * 0.05 + s.drop.x * (0.4 + hip * 0.6) + s.bump.x * 0.35 + ly - s.slide * 0.012 * hip - sp * 0.045
	root.z = h[3] * hip - about.aimDistance * aim + s.back.x * (0.9 + aim * 0.2) + sp * 0.03
	root.rx = s.flip.x * (0.9 - aim * 0.35) - s.lagY.x * 0.5 + lr + sp * 0.5
	root.ry = about.hipTurn * hip + drift + s.lagX.x * 0.6 + sp * 0.35
	root.rz = s.twist.x * 0.5 + s.lagX.x * 0.5 * hip + s.slide * 0.3 * hip - sp * 0.1

	-- The slide slams back and returns with each shot, and stays back when empty.
	s.slideTime += dt
	local t = s.slideTime
	s.open = if w.ammo == 0 and t > 0.01 then 1 else live.slideOpen(t, s.cycleTime)
	s.clipSlide = playing and (w.ammo == 0 or not reloading)
	if s.clipSlide then s.open = if w.ammo == 0 and not reloading then 1 else 0 end -- at least this far; the clip says the rest
	s.roundShown = w.ammo > 0 and (t > 0.085 * min(1, (s.cycleTime * 0.85) / 0.085) or playing)
	s.triggerBack = max(0, 1 - w.sinceShot / 0.09) * 0.003

	local dropped = reloading and s.at >= clip.dropAt
	s.roundsShown = w.ammo > 1 or dropped
	s.dropNow = dropped and not s.wasDropped
	s.wasDropped = dropped

	-- The trigger finger lies along the frame until you aim or shoot, and a while after.
	local ready = if not playing and not me.sprinting and me.swap == 0 and (me.aim > 0.3 or w.sinceShot < 0.8) then 1 + max(0, 1 - w.sinceShot / 0.09) else 0
	s.trigger += (ready - s.trigger) * ease(if ready > 1 then 90 else 12, dt)
	s.shown = me.holsterBlend < 0.98
end

-- ---- Loose things: cases and the old magazine. Seen from the camera, as everything here ----
export type Loose = { x: number, y: number, z: number, qx: number, qy: number, qz: number, qw: number, rx: number, ry: number, rz: number, vx: number, vy: number, vz: number, sx: number, sy: number, sz: number, life: number }

local function throw(gun: any, at: { number }, lean: number, vx: number, vy: number, vz: number, sx: number, sy: number, sz: number, life: number): Loose
	local p: any = read.place()
	read.on(p, gun, at[1], at[2], at[3], sin(lean / 2), 0, 0, cos(lean / 2))
	-- It tumbles by its three angles, as in the web game.
	local x, y, z, w = p.qx, p.qy, p.qz, p.qw
	local m13 = 2 * (x * z + w * y)
	p.ry = math.asin(math.clamp(m13, -1, 1))
	if math.abs(m13) < 0.9999999 then
		p.rx, p.rz = math.atan2(-2 * (y * z - w * x), 1 - 2 * (x * x + y * y)), math.atan2(-2 * (x * y - w * z), 1 - 2 * (y * y + z * z))
	else
		p.rx, p.rz = math.atan2(2 * (y * z + w * x), 1 - 2 * (x * x + z * z)), 0
	end
	p.vx, p.vy, p.vz, p.sx, p.sy, p.sz, p.life = vx, vy, vz, sx, sy, sz, life
	return p
end
-- gun: out.gun. Call it with the shot.
function live.shell(s: State, gun: any, random: () -> number): Loose
	local function r(a: number): number return (random() * 2 - 1) * a end
	local vx, vy, vz = 0.75 + r(0.15), 0.95 + r(0.15), 0.25 + r(0.12)
	local sx, sy, sz = r(20), r(20), 18 + r(8)
	return throw(gun, s.data.about.port, 0, vx, vy, vz, sx, sy, sz, 0.8)
end
-- Call it after read.pose in the frame where state.dropNow is true.
function live.oldMagazine(s: State, gun: any): Loose
	local m = s.data.about.magazine
	return throw(gun, m.at, m.lean, -0.05, -0.55, 0.05, 1.6, 0.4, 1.1, 0.9)
end
-- Once a frame. Returns false when it is gone.
function live.fly(o: Loose, dt: number): boolean
	if o.life <= 0 then return false end
	o.life -= dt
	o.vy -= 5.5 * dt
	o.x += o.vx * dt
	o.y += o.vy * dt
	o.z += o.vz * dt
	o.rx += o.sx * dt
	o.ry += o.sy * dt
	o.rz += o.sz * dt
	read.fromAngles(o, o.rx, o.ry, o.rz)
	return o.life > 0
end

-- The end of the barrel as it appears in the world, seen from the world's camera: this view is drawn
-- with its own, narrower lens. gun: out.gun. worldFov: degrees, top to bottom.
function live.muzzle(s: State, gun: any, worldFov: number): (number, number, number)
	local about = s.data.about
	local x, y, z = read.point(gun, about.muzzle)
	local k = math.tan(math.rad(worldFov) / 2) / math.tan(math.rad(about.fov) / 2)
	return x * k, y * k, z
end

return live
