local kit = require("./kit")
local replay = require("./replay")
local runs = require("./traces/movement")

local ABOUT = {
	walk = "walking, strafing, backing up, crouching, hands empty", sprint = "sprinting into a slide, and a second one without the push",
	sideways = "sprint speed is no sidestep", jumps = "jumping out of a sprint and a slide", crates = "climbing the crates",
	dock = "up the steps of the dock and off it", ledge = "a jump just after the edge still counts", mud = "mud is slow and slippery",
	tired = "running out of stamina and getting it back", walls = "along the van and the walls", bodies = "two bodies push each other",
}

for name, run in runs :: any do
	kit.test(ABOUT[name] or `both do anything ({name})`, function() replay(run) end)
end

kit.test("the runs really did all of that", function()
	local seen = {}
	for _, run in runs :: any do
		for _, e in run.events do
			seen[e.type] = true
			if e.type == "footstep" then seen[e.surface] = true end
		end
	end
	for _, what in { "jump", "land", "slide", "stepUp", "footstep", "mud", "wood", "canvas", "concrete", "holster", "draw" } do
		assert(seen[what], `no {what} in any run`)
	end
	assert(runs.tired.last.player.stamina < 100, "never tired")
end)

kit.finish()
