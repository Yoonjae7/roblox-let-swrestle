-- The server's line of commands from one player. They should come one a step, but the internet
-- brings them in clumps. Waits a little when late, and catches up when too many are waiting.
local commands = require("./commands")
local measure = require("../sim/fighter/measure")

local LOOK = 60 -- steps between looks at how long the line is
local SPARE = 2 -- this many may always wait, for the next late one
local MOST = 36 -- 0.3 s: more than this is thrown together at once

local queue = {}
queue.__index = queue

function queue.new()
	return setmetatable({ list = {}, last = measure.emptyCommand(), ack = 0, newest = 0, least = math.huge, steps = 0 }, queue)
end

-- Number `id` counts up by one each step of the player.
function queue:add(id: number, cmd)
	if id ~= self.newest + 1 then
		if id <= self.newest then return end
	end
	self.newest = id
	table.insert(self.list, { id = id, cmd = cmd })
	while #self.list > MOST do self:squeeze() end
end

function queue:squeeze()
	local first = table.remove(self.list, 1)
	self.list[1].cmd = commands.merge(first.cmd, self.list[1].cmd)
end

-- The command for this step.
function queue:take()
	self.least = math.min(self.least, #self.list)
	self.steps += 1
	if self.steps >= LOOK then
		for _ = 1, math.min(3, self.least - SPARE) do self:squeeze() end
		self.steps, self.least = 0, math.huge
	end
	local next = table.remove(self.list, 1)
	if not next then
		self.last = commands.still(self.last)
		return self.last
	end
	self.ack, self.last = next.id, next.cmd
	return next.cmd
end

return queue
