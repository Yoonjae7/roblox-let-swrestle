-- The one door from match.luau to punches, tackles, holds and things on the floor.
-- Only punches are switched on. To switch on the rest, forward to grapple/tackle and grapple/clinch here.
local fists = require("./combat/fists")

local closeCombat = {
	GET_UP_TIME = 1.05, -- the web game's, from grapple/tackle.js
	stepFists = fists.stepFists, -- (f, cmd, dt, match)
}

-- Starts and steers a dive. Returns the command to use instead of the player's own.
function closeCombat.stepTackle(_f, cmd, _dt: number, _match)
	return cmd
end

-- Hands out for the clinch.
function closeCombat.stepReach(_f, _cmd, _dt: number, _match) end

-- Called for someone who is tied up, instead of everything else.
function closeCombat.answerTackle(_f, _cmd) end

-- Moves everyone who is tied up.
function closeCombat.stepGrapples(_match, _dt: number) end

-- Thrown guns flying, and picking them up. wishes: this step's commands by fighter id.
function closeCombat.stepItems(_match, _wishes, _dt: number) end

return closeCombat
