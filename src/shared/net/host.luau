-- The server's side of one match: takes commands, steps the rules, and says what changed.
local state = require("./state")
local queue = require("./queue")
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

-- think: for a side without a player, a function (fighter, match) that gives its command, or nil.
function host.new(seed: number, loadout: { string }, options)
	local m = match.create(seed, loadout, options)
	m.seed = seed
	state.attach(m)
	return setmetatable({ match = m, queues = {}, think = {}, lag = {}, sent = nil, news = {} }, host)
end

function host:join(side: string)
	self.queues[side] = queue.new()
end

function host:leave(side: string)
	self.queues[side] = nil
end

function host:step()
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
