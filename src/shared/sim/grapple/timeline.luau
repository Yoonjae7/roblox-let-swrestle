-- When things happen in a takedown and a sprawl, and where both fighters end up.
-- Times are on the animation's own clock, counted from when the shot starts.
-- The numbers are made from the web game: see timelineData.
local data = require("./timelineData")

local timeline = { TIMELINE = data.TIMELINE, START = data.START }

-- How far along `path` ({ time, metres } pairs) someone is at time t.
function timeline.along(path, t: number): number
	local i = 2
	while i < #path and t > path[i][1] do i += 1 end
	local from, to = path[i - 1], path[i]
	local k = math.max(0, math.min(1, (t - from[1]) / (to[1] - from[1])))
	return from[2] + (to[2] - from[2]) * k * k * (3 - 2 * k)
end

return timeline
