-- Bolt-action guns: a gun with `bolt` in its settings has to be worked by hand
-- after each shot. Guns without it never enter any of this.
--
-- bolt: { delay, time, beats, aimAgain, keepAim }
--   delay     seconds from the shot until the hand moves
--   time      seconds for the whole move
--   beats     { part of the move, event }, as in RELOAD_BEATS
--   aimAgain  from this part of the move the sights may come back up
--   keepAim   true = stay in the scope the whole time
local bolting = {}

function bolting.boltProgress(w, spec): number
	return if w.bolting > 0 then 1 - w.bolting / spec.bolt.time else 0
end

-- The empty case leaves the gun once, however often the move is restarted.
function bolting.gunBeat(f, w, type: string, emit)
	if type == "shellOut" then
		if not w.spent then return end
		w.spent = false
	end
	emit({ type = type, id = f.id })
end

-- ready: the gun is up. Lowering it half way means starting the move again.
function bolting.stepBolt(f, w, spec, dt: number, ready: boolean, emit)
	if not w.needsBolt then return end
	if not ready then
		w.bolting = 0
		return
	end
	if w.bolting == 0 then
		if w.sinceShot < spec.bolt.delay then return end
		w.bolting = spec.bolt.time
	end
	local before = bolting.boltProgress(w, spec)
	w.bolting = math.max(0, w.bolting - dt)
	local now = if w.bolting > 0 then bolting.boltProgress(w, spec) else 1
	for _, beat in spec.bolt.beats do
		if before < beat[1] and now >= beat[1] then bolting.gunBeat(f, w, beat[2], emit) end
	end
	if w.bolting == 0 then w.needsBolt = false end
end

-- Working the bolt takes your eye off the sights, unless the gun says otherwise.
function bolting.boltAllowsAim(w, spec): boolean
	return w.bolting == 0 or spec.bolt.keepAim or bolting.boltProgress(w, spec) >= spec.bolt.aimAgain
end

return bolting
