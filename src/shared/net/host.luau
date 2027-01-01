-- The server's side of one match: takes commands, steps the rules, and says what changed.
local state = require("./state")
local queue = require("./queue")
local arena = require("../sim/world/arena")
local match = require("../sim/match")

local host = {}

-- An event as it is sent. A bullet knows its shooter, and through them everything else: only its flight goes along.
local function flat(e)
	local out = {}
	for k, v in e do
		if k == "bullet" then
			out.bullet = { pos = table.clone(v.pos), vel = table.clone(v.vel) }
		elseif type(v) ~= "table" then
			out[k] = v
		elseif type(v.x) == "number" then
			out[k] = { x = v.x, y = v.y, z = v.z }
		end
	end
	return out
end
host.__index = host

-- options: as in match.create, and map = the one it is fought on (several fights at once may be on different ones).
-- think: for a side without a player, a function (fighter, match) that gives its command, or nil.
function host.new(seed: number, loadout: { string }, options)
	local map = options and options.map
	if map then arena.useMap(map) end
	local m = match.create(seed, loadout, options)
	m.seed = seed
	state.attach(m)
	local self = setmetatable({ match = m, map = map, queues = {}, think = {}, wakes = {}, lag = {}, sent = nil, news = {} }, host)
	m.wake = function(f) -- while they talk: the computer gets ready
		local wake = self.wakes[f.id]
		if wake then wake(f, m) end
	end
	return self
end

function host:join(side: string)
	self.queues[side] = queue.new()
end

function host:leave(side: string)
	self.queues[side] = nil
end

function host:step()
	if self.map then arena.useMap(self.map) end
	local m, wishes = self.match, {}
	for _, f in m.fighters do
		local line, think = self.queues[f.id], self.think[f.id]
		f.lag = self.lag[f.id] -- seconds there and back, for the one being tackled
		wishes[f.id] = if line then line:take() elseif think then think(f, m) else nil
	end
	table.clear(m.events)
	match.step(m, wishes)
	self.wishes = wishes
	for _, e in m.events do table.insert(self.news, flat(e)) end
end

-- Everything, for someone who just came in. Call it right after `tell`.
function host:whole()
	self.sent = self.sent or state.pack(self.match)
	return self.sent
end

-- What changed since last time, for each side.
function host:tell()
	local now = state.pack(self.match)
	local d = if self.sent then state.diff(self.sent, now) else nil
	local out = {}
	for side, line in self.queues do
		local other = if side == "player" then "bot" else "player"
		out[side] = { d = d, ack = line.ack, theirs = self.wishes and self.wishes[other], events = self.news }
	end
	self.sent, self.news = now, {}
	return out
end

return host
