-- Stand-in until the punches are rewritten: nobody punches, and nothing stops a dive.
return {
	stepFists = function(_f, _cmd, _dt, _match) end,
	meetDive = function(_match, _diver, _f) return false end,
}
