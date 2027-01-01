local bolting = require("./bolting")

local reloading = {}

-- Sound beats as a fraction of the reload; the animation uses the same ones.
-- A gun can bring its own with `reloadBeats` in its settings.
reloading.RELOAD_BEATS = {
	partial = { { 0.17, "magOut" }, { 0.66, "magIn" } },
	empty = { { 0.13, "magOut" }, { 0.5, "magIn" }, { 0.74, "slideBack" }, { 0.84, "slideForward" } },
} :: any

function reloading.reloadProgress(w): number
	return if w.reloading > 0 then 1 - w.reloading / w.reloadLength else 0
end

-- Does nothing without spare bullets.
function reloading.startReload(f, w, spec, emit)
	if f.spare[spec.ammo] <= 0 then return end
	w.reloadFromEmpty = w.ammo == 0
	w.reloadLength = if w.reloadFromEmpty then spec.reloadEmptyTime else spec.reloadTime
	w.reloading = w.reloadLength
	emit({ type = "reload", id = f.id })
end

function reloading.stepReload(f, w, spec, dt: number, emit)
	local before = reloading.reloadProgress(w)
	w.reloading = math.max(0, w.reloading - dt)
	local now = if w.reloading > 0 then reloading.reloadProgress(w) else 1
	local beats = spec.reloadBeats or reloading.RELOAD_BEATS
	for _, beat in if w.reloadFromEmpty then beats.empty else beats.partial do
		if before < beat[1] and now >= beat[1] then bolting.gunBeat(f, w, beat[2], emit) end
	end
	if w.reloading == 0 then
		local taken = math.min(spec.magazine - w.ammo, f.spare[spec.ammo])
		w.ammo += taken
		f.spare[spec.ammo] -= taken
	end
end

return reloading
