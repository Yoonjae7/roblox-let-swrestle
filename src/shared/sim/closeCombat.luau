-- The one door from match.luau to punches, tackles, holds and things on the floor.
local fists = require("./combat/fists")
local clinch = require("./grapple/clinch")
local tackle = require("./grapple/tackle")
local items = require("./world/items")

return {
	GET_UP_TIME = tackle.GET_UP_TIME,
	stepFists = fists.stepFists, -- (f, cmd, dt, match)
	stepTackle = tackle.stepTackle, -- (f, cmd, dt, match): starts and steers a dive, returns the command to use instead of the player's own
	stepReach = clinch.stepReach, -- (f, cmd, dt, match): hands out for the clinch
	answerTackle = tackle.answerTackle, -- (f, cmd): for someone who is tied up, instead of everything else
	stepGrapples = tackle.stepGrapples, -- (match, dt): moves everyone who is tied up
	stepItems = items.step, -- (match, wishes, dt): thrown guns flying, and picking them up
}
