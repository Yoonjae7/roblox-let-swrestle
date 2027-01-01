-- The player's side: plays the match ahead of the server with their own commands, and each time
-- the server's word comes in, starts from that and plays the newest commands again.
local state = require("./state")
local commands = require("./commands")
local match = require("../sim/match")

local KEEP = 1 -- seconds an event already shown is remembered
local MOST = 60 -- never play more than half a second ahead

-- Only the server says these: taking one back would look silly.
local SERVER_ONLY = { down = true, respawn = true, roundStart = true, roundFight = true, roundOver = true, matchOver = true }

local predict = {}
predict.__index = predict

function predict.new(me: string, packed)
	local self = setmetatable({
		me = me, other = if me == "player" then "bot" else "player",
		truth = packed, ack = 0, mine = {}, theirs = nil,
		now = state.unpack(packed), id = 0, shown = {}, clock = 0, replayed = 0,
	}, predict)
	return self
end

local function sign(e): string
	return `{e.type}|{e.id}|{e.by}|{e.strike}|{e.move}`
end

-- One step of the player. Returns the command as it is sent, and the events to show right away.
function predict:step(wish)
	local cmd = commands.rounded(wish)
	self.id += 1
	table.insert(self.mine, { id = self.id, cmd = cmd })
	local early = {}
	if #self.mine <= MOST then
		table.clear(self.now.events)
		match.step(self.now, { [self.me] = cmd, [self.other] = self.theirs })
		for _, e in self.now.events do
			if SERVER_ONLY[e.type] then continue end
			table.insert(early, e)
			table.insert(self.shown, { sign = sign(e), at = self.clock })
		end
	end
	self.clock += match.STEP
	while self.shown[1] and self.clock - self.shown[1].at > KEEP do table.remove(self.shown, 1) end
	return cmd, early, self.id
end

-- The server's word. news: { d = difference, ack, theirs = the other one's last command, events }.
-- Returns the events that were not shown yet.
function predict:receive(news)
	if news.d then state.patch(self.truth, news.d) end
	self.ack = news.ack
	self.theirs = if news.theirs then commands.still(news.theirs) else nil
	while self.mine[1] and self.mine[1].id <= news.ack do table.remove(self.mine, 1) end
	local now = state.unpack(self.truth)
	self.replayed = math.min(#self.mine, MOST)
	for i = 1, self.replayed do
		table.clear(now.events)
		match.step(now, { [self.me] = self.mine[i].cmd, [self.other] = self.theirs })
	end
	table.clear(now.events)
	self.now = now
	local fresh = {}
	for _, e in news.events or {} do
		local s, seen = sign(e), false
		for i, old in self.shown do
			if old.sign == s then
				table.remove(self.shown, i)
				seen = true
				break
			end
		end
		if not seen then table.insert(fresh, e) end
	end
	return fresh
end

return predict
