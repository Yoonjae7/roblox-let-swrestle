-- Plays the recordings listed in shared/soundList. One without an id yet stays silent.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LIST = require(Shared.soundList) :: any
local pick = require(Shared.soundPick)

local sound = {}

local MOST = 24 -- sounds at the same time
local players: { Sound } = {}
local nextPlayer, last, choked = 0, {}, {}
local group: SoundGroup, echoGroup: SoundGroup

function sound.start()
	local function make(name: string): SoundGroup
		local g = Instance.new("SoundGroup")
		g.Name, g.Volume = name, 1
		g.Parent = SoundService
		return g
	end
	group, echoGroup = make("Dry"), make("Echo")
	local echo = Instance.new("ReverbSoundEffect")
	echo.DecayTime, echo.Density, echo.Diffusion, echo.DryLevel, echo.WetLevel = 1.3, 0.8, 0.9, -80, 0
	echo.Parent = echoGroup
	for i = 1, MOST do
		local s = Instance.new("Sound")
		s.Name = `Sound{i}`
		s.Parent = SoundService
		players[i] = s
	end
end

local function play(id: string, volume: number, pitch: number, into: SoundGroup): Sound
	nextPlayer = nextPlayer % MOST + 1
	local s = players[nextPlayer]
	s:Stop()
	s.SoundId, s.Volume, s.PlaybackSpeed, s.SoundGroup = id, volume, pitch, into
	s.TimePosition = 0
	s:Play()
	return s
end

-- One sound of an event. far: metres between you and where it happens.
local function one(layer, number: number, far: number)
	local files = LIST.files[layer.sound]
	if not files then return end
	local i = math.random(#files)
	if #files > 1 and i == last[layer.sound] then i = i % #files + 1 end
	last[layer.sound] = i
	local id = files[i].id
	if id == "" then return end
	if type(id) == "number" or not string.find(id, ":") then id = `rbxassetid://{id}` end
	local volume, pitch = pick.amount(layer.volume, number), pick.amount(layer.pitch, number)
	if layer.fades then
		local quiet = 1 / (1 + LIST.perMetre * far)
		local keep = layer.keep or 0
		volume *= keep + (1 - keep) * quiet
	end
	volume *= LIST.master * (1 + (math.random() * 2 - 1) * LIST.volumeVary)
	pitch *= 1 + (math.random() * 2 - 1) * (layer.vary or 0)
	local function now()
		if layer.choke and choked[layer.sound] then choked[layer.sound]:Stop() end
		local s = play(id, volume, pitch, group)
		if layer.choke then choked[layer.sound] = s end
		if (layer.echo or 0) > 0.02 then play(id, volume * layer.echo, pitch, echoGroup) end
	end
	if layer.delay then task.delay(layer.delay, now) else now() end
end

-- me: who you are. m: the match, for how far away it is.
function sound.handle(e, m, me: string)
	local name = pick.event(e)
	local event = name and LIST.events[name]
	if not event then return end
	local mine = e.id == me
	local a, b = m.player.pos, m.bot.pos
	local far = if mine then 0 else math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
	if e.point then
		local p = m[me].pos
		far = math.sqrt((p.x - e.point.x) ^ 2 + (p.z - e.point.z) ^ 2)
	end
	local number = if event.by then e[event.by] or 0 else 0
	for _, layer in (if mine or not event.theirs then event.own else event.theirs) do
		if not layer.over or number > layer.over then one(layer, number, far) end
	end
end

local looked = 0
-- The moments of looking the pistol over. look: 0 to 1, 0 when you don't.
function sound.inspect(look: number)
	for _, s in LIST.inspect do
		if looked < s.at and look >= s.at then one({ sound = s.sound, volume = s.volume, pitch = 1, vary = 0.04 }, 0, 0) end
	end
	looked = look
end

return sound
