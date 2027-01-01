-- Plays the recordings listed in shared/soundList. They sit one after the other in a few long files ("sheets");
-- every Sound here belongs to one sheet for good and only plays a piece of it, so nothing has to load during a fight.
-- A sheet without an id yet stays silent.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LIST = require(Shared.soundList) :: any
local pick = require(Shared.soundPick)

local sound = {}

-- How many at the same time. flat: in both ears. placed: from one side. echo: only what the echo hears.
local POOL = { guns = { flat = 12, placed = 10, echo = 10 }, body = { flat = 10, placed = 10, echo = 6 }, world = { flat = 8, placed = 10, echo = 8 } }
local LOUD = 0.7 -- when all are busy, quieter ones than this are skipped
local EARLY, LATE = 0.003, 0.06 -- seconds of the silence around a recording that are played too, so nothing is cut
local SIDE = 0.6 -- how far to one side a sound can get
local AWAY = 200 -- studs to a placed sound. Only its direction counts, it doesn't get quieter
local FADE, GONE = 0.03, 0.12 -- a shot's tail when the next one comes: how fast it fades, when it stops

type Player = { sound: Sound, spot: Attachment?, ends: number, volume: number, fading: number? }
local pools: { [string]: { [string]: { Player } } } = {}
local last: { [string]: number } = {}
local choked: { [string]: { Player } } = {}
local main: SoundGroup?, echoGroup: SoundGroup?, echo: ReverbSoundEffect?
local loudness, mapName = 1, "club"

local function group(name: string, parent: Instance): SoundGroup
	local g = Instance.new("SoundGroup")
	g.Name, g.Volume = name, 1
	g.Parent = parent
	return g
end

local function address(id: any): string
	return if string.find(tostring(id), ":") then id else `rbxassetid://{id}`
end

-- Makes everything once. Loading goes on by itself.
function sound.start()
	if main then return end
	local top = group("Fight", SoundService)
	local dry, wet = group("Dry", top), group("Echo", top)
	main, echoGroup = top, wet
	-- As in the web game: many sounds at once are held down instead of cracking.
	local limit = Instance.new("CompressorSoundEffect")
	limit.Threshold, limit.Ratio, limit.Attack, limit.Release, limit.GainMakeup = -9, 8, 0.002, 0.12, 0
	limit.Parent = top
	local e = Instance.new("ReverbSoundEffect")
	e.DryLevel, e.WetLevel = -80, 0
	e.Parent = wet
	echo = e
	sound.volume(loudness)
	sound.place(mapName)

	local all: { Instance } = {}
	for sheet, info in LIST.sheets do
		if info.id == "" then continue end
		pools[sheet] = {}
		for kind, count in (POOL :: any)[sheet] do
			local list = {}
			for i = 1, count do
				local s, spot = Instance.new("Sound"), nil
				s.Name = `{sheet}_{kind}{i}`
				s.SoundId, s.PlaybackRegionsEnabled, s.Looped = address(info.id), true, false
				s.SoundGroup = if kind == "echo" then wet else dry
				if kind == "placed" then
					spot = Instance.new("Attachment")
					spot.Name = s.Name
					s.RollOffMode, s.RollOffMinDistance, s.RollOffMaxDistance = Enum.RollOffMode.Inverse, 10000, 100000
					spot.Parent = Workspace.Terrain
				end
				s.Parent = spot or SoundService
				list[i] = { sound = s, spot = spot, ends = 0, volume = 0 }
				table.insert(all, s)
			end
			pools[sheet][kind] = list
		end
	end
	if #all > 0 then
		task.spawn(function() pcall(ContentProvider.PreloadAsync, ContentProvider, all) end)
	end
	RunService.Heartbeat:Connect(function(dt: number)
		for _, kinds in pools do
			for _, list in kinds do
				for _, p in list do
					if not p.fading then continue end
					p.fading += dt
					if p.fading >= GONE then
						p.sound:Stop()
						p.fading, p.ends = nil, 0
					else
						p.sound.Volume = p.volume * math.exp(-p.fading / FADE)
					end
				end
			end
		end
	end)
end

-- One that has finished, or else the one that started first.
local function free(sheet: string, kind: string, loud: boolean): Player?
	local list = pools[sheet] and pools[sheet][kind]
	if not list then return nil end
	local now, first = os.clock(), nil
	for _, p in list do
		if p.ends <= now then return p end
		if not first or p.ends < first.ends then first = p end
	end
	return if loud then first else nil
end

local function play(kind: string, file, volume: number, pitch: number, right: number, loud: boolean): Player?
	local p = free(file.sheet, kind, loud)
	if not p or not p.sound.IsLoaded then return nil end -- late is worse than silent
	local s = p.sound
	s:Stop()
	p.fading, p.volume, p.ends = nil, volume, os.clock() + (file.seconds + LATE) / pitch
	s.Volume, s.PlaybackSpeed = volume, pitch
	s.PlaybackRegion = NumberRange.new(math.max(0, file.from - EARLY), file.from + file.seconds + LATE)
	local view = Workspace.CurrentCamera
	if p.spot and view then
		p.spot.WorldPosition = view.CFrame:PointToWorldSpace(Vector3.new(right, 0, -math.sqrt(1 - right * right)) * AWAY)
	end
	s:Play()
	return p
end

-- One layer. number: what its volume may follow. far: metres away. right: -1 to 1. choke: whose last shot it fades out.
local function one(layer, number: number, far: number, right: number, choke: string?)
	local files = LIST.files[layer.sound]
	if not files or not pools[files[1].sheet] then return end
	local i = math.random(#files)
	if #files > 1 and i == last[layer.sound] then i = i % #files + 1 end -- never the same twice
	last[layer.sound] = i
	local gain = pick.amount(layer.volume, number) * pick.fade(layer, far, LIST.perMetre)
	local volume = gain * LIST.master * (1 + (math.random() * 2 - 1) * LIST.volumeVary)
	local pitch = pick.amount(layer.pitch, number) * (1 + (math.random() * 2 - 1) * (layer.vary or 0))
	local pan = math.clamp(right * (layer.side or 0) * SIDE + (layer.pan or 0), -1, 1)
	local function now()
		if layer.choke and choke then
			for _, p in choked[choke] or {} do p.fading = p.fading or 0 end
		end
		local a = play(if math.abs(pan) < 0.02 then "flat" else "placed", files[i], volume, pitch, pan, gain >= LOUD)
		local b = if (layer.echo or 0) > 0.02 then play("echo", files[i], volume * layer.echo, pitch, 0, gain >= LOUD) else nil
		if layer.choke and choke then
			local both = {}
			if a then table.insert(both, a) end
			if b then table.insert(both, b) end
			choked[choke] = both
		end
	end
	local wait = (layer.delay or 0) + math.random() * (layer.more or 0)
	if wait > 0 then task.delay(wait, now) else now() end
end

-- me: who you are. m: the match, for the guns in hand and where everybody stands.
function sound.handle(e, m, me: string)
	local event = pick.find(LIST.events, e, m)
	if not event then return end
	local mine, who = e.id == me, e.id and m[e.id]
	local from = e.point or (if not mine and who then who.pos else nil)
	local far, right = 0, 0
	if from then far, right = pick.where(m[me], from) end
	local number = if event.by then e[event.by] or event.missing or 0 else 0
	for _, layer in (if mine or not event.theirs then event.own else event.theirs) do
		if not pick.plays(layer, number) or (layer.dry and who and who.surface == "mud") then continue end
		one(layer, number, far, right, if mine then "mine" else "theirs")
	end
end

local looked, lookedAt = 0, ""
-- Every frame: how far you are in looking your gun over, 0 to 1 (0 when you don't).
function sound.inspect(look: number, gun: string?)
	local id = gun or "pistol"
	if id ~= lookedAt then looked, lookedAt = 0, id end
	for _, s in pick.moments(LIST.inspect, id, looked, look) do one(s, 0, 0, 0) end
	looked = look
end

local put, putGun = 0, ""
-- Every frame: how far your gun is put away, 0 to 1. Only for a gun with its own way on and off the back (the sniper).
function sound.holster(away: number, gun: string?)
	local id = gun or ""
	if id ~= putGun then put, putGun = away, id end
	for _, s in pick.moments(LIST.holster, id, put, away) do one(s, 0, 0, 0) end
	put = away
end

-- One part of a gun by name, such as "magIn", for a move that says itself when it is heard.
-- Use this or sound.inspect and sound.holster for the same move, not both.
function sound.part(name: string, gun: string)
	local layer = table.clone(LIST.part)
	layer.sound = `{gun}.{name}`
	one(layer, 0, 0, 0)
end

-- What the lift just did: "jolt" or "start". "floor" makes no sound.
function sound.lift(name: string)
	for _, layer in LIST.lift[name] or {} do one(layer, 0, 0, 0) end
end

-- For menus: "press", "back" or "start".
function sound.click(name: string)
	local layer = LIST.clicks[name]
	if layer then one(layer, 0, 0, 0) end
end

-- The echo of a map: "club", "elevator" or "street".
function sound.place(name: string)
	mapName = name
	local p = LIST.places[name] or LIST.places.club
	if not echo or not echoGroup then return end
	echo.DecayTime, echo.Density, echo.Diffusion = p.decay, p.density, p.diffusion
	echoGroup.Volume = p.level
end

-- How loud everything is, 0 to 1.
function sound.volume(n: number)
	loudness = math.clamp(n, 0, 1)
	if main then main.Volume = loudness end
end

-- For checking in Studio: which sheets have an id, are loaded, and are as long as they should be.
function sound.report()
	local result = {}
	for sheet, info in LIST.sheets do
		local first = pools[sheet] and pools[sheet].flat[1].sound
		local length = if first then first.TimeLength else 0
		result[sheet] = { id = info.id, loaded = first ~= nil and first.IsLoaded, length = length, right = math.abs(length - info.seconds) < 0.1 }
	end
	return result
end

return sound
