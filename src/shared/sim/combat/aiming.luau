local aiming = {}

-- Guns with a `scope`: 0 until the eye reaches it, 1 = looking through it.
function aiming.scopeBlend(aim: number): number
	local t = math.max(0, math.min(1, (aim - 0.62) / 0.38))
	return t * t * (3 - 2 * t)
end

-- Blends f.aim between the hip (0) and the sights (1).
function aiming.stepAim(f, cmd, spec, dt: number, ready: boolean, emit)
	local step, want = dt / spec.aimTime, cmd.aim and ready
	if want and f.aim == 0 then emit({ type = "aim", id = f.id }) end
	f.aim = if want then math.min(1, f.aim + step) else math.max(0, f.aim - step)
end

return aiming
