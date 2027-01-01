-- What the screen says, and when. No Roblox in here, so the tests can read along.
-- Give it the rules it asks about: require(words)({ Config, gunSpec, rounds, tackle, ground, throws, fists }).
-- `me` is always the side this person plays, "player" or "bot".

-- What the screen calls each way a round can end.
local HOW = {
	shot = "Shot down", headshot = "Headshot", strike = "Knockout", slam = "Slammed", hold = "Submission",
	down = "Down", time = "Time", both = "Double knockout",
}
local BREAKS = { elbow = "ARM BROKEN", shoulder = "SHOULDER TORN OUT", out = "CHOKED OUT" }
local EVADED = { left = "SLIPPED", right = "SLIPPED", back = "LEANED BACK", duck = "DUCKED" }
local NEXT = { side = "pass", knee = "knee on belly", mount = "mount", back = "take the back", suplex = "suplex" }
local HITS = { shieldHit = true, shieldBreak = true, healthHit = true }
local QUIET = {} -- nothing to press during these
for _, k in { "off", "lose", "stand", "snap", "suplex", "settle", "drop", "block", "through", "stuffed", "pounce", "reverse", "break", "throw", "retreat" } do QUIET[k] = true end

return function(rules)
	local Config, gunSpec = rules.Config, rules.gunSpec
	local words = { HITS = HITS }

	local function other(me: string): string
		return if me == "player" then "bot" else "player"
	end
	words.other = other

	-- ---- Short notes. Returns the text and for how many seconds, or nil.
	-- since: seconds since the first shot, for practice.
	function words.note(e, m, me: string, since: number?): (string?, number?)
		local t, byMe, mine = e.type, e.by == me, e.id == me
		if t == "hiddenGun" then return "A GUN! GRAB IT", 2 end
		if t == "pickUpGun" and m.hidden then return if mine then "YOU HAVE THE GUN" else "THEY HAVE THE GUN", 1.6 end
		if t == "tooTired" and mine then return "TOO TIRED", 0.8 end
		if t == "sprawl" and byMe then return "SPRAWLED! THEY STOPPED IT", 1.3 end
		if t == "slam" then
			if e.move == "seoi" then return if byMe then "업어치기!" else "THROWN", 1.6 end
			if e.move == "suplex" then return if byMe then "SUPLEX!" else "SUPLEXED", 1.6 end
			if e.move == "osoto" or e.move == "uchi" then return if byMe then `{string.upper(Config.throws.list[e.move].label)}!` else "THROWN", 1.6 end
		end
		if t == "throwBlocked" then return if mine then "THROW STOPPED" else "THEY STOPPED IT", 1 end
		if t == "caught" then return if mine then "CAUGHT THE ARM" else "THEY CAUGHT YOUR ARM", 0.8 end
		if t == "reversed" then return if byMe then "YOU'RE ON TOP" else "THEY ROLLED YOU OVER", 1.2 end
		if t == "headlock" then return if byMe then "GOT THE NECK" else "THEY HAVE YOUR NECK", 1.1 end
		if t == "brokeOut" then return if byMe then "BROKE OUT" else "THEY BROKE OUT", 0.8 end
		if t == "stuffed" then return if mine then "THEY BLOCKED IT" else "BLOCKED IT", 1 end
		if t == "forcedIt" then return if byMe then "FORCED IT" else "THEY FORCED IT", 1 end
		if t == "bellyFlop" and mine then return "MISSED", 0.8 end
		if t == "kept" and mine then return "HELD THEM! THEY'RE OPEN", 1 end
		if t == "lostPosition" and mine then return "THEY SHRIMPED OUT", 0.6 end
		if t == "thrownOff" and mine then return "THROWN OFF", 1.1 end
		if t == "break" and byMe then return BREAKS[e.breaks], 2.4 end
		if t == "shieldBreak" and byMe then return "SHIELD CRACKED", 1 end
		if t == "pickUpAmmo" and mine then return `+{e.amount} {string.upper(Config.ammo[e.ammo].ammoName)}`, 0.9 end
		if t == "down" and m.rounds.mode ~= "match" then -- in a match the big call says it
			if mine then return "YOU WENT DOWN", 2 end
			if not e.hold then return string.format("DOWN IN %.1fs", since or 0), 2.2 end
		end
		return nil
	end

	-- ---- The big call in the middle: big words, small words, and a look: "name", "count", "go", "won", "lost" or "".
	-- go: seconds left of "Fight!".
	function words.call(r, me: string, names, go: number): (string, string, string)
		local them = other(me)
		if r.mode ~= "match" or r.phase == "talk" then return "", "", "" end
		if r.phase == "intro" then
			local left = rules.rounds.introTime(r) - r.t
			if left > 3 then return names[them], `First to {rules.rounds.needed(r)}`, "name" end
			local scene = Config.match.scenes[r.scene]
			return tostring(math.max(1, math.ceil(left))), if r.round > 1 or not scene then `Round {r.round}` else `{scene.name}  ·  Round 1`, "count"
		end
		if r.phase == "fight" then
			if go > 0 then return "Fight!", "", "go" end
			return "", "", ""
		end
		local done = r.phase == "done"
		if not done and r.t < 0.35 and r.how == "down" then return "", "", "" end -- let the last hit land first
		local look = if r.winner == me then "won" elseif r.winner == them then "lost" else ""
		if r.champion and (done or r.t > 1.9) then
			return if r.champion == me then "You win" else `{names[them]} wins`, `{r.wins[me]} - {r.wins[them]}`, look
		end
		local who = if r.winner == "draw" then "Nobody scores. Again" elseif r.champion then "" elseif r.winner == me then "Your round" else `{names[them]} takes it`
		return HOW[r.why or r.how] or "", who, look
	end

	function words.clock(r): string
		local left = math.max(0, math.ceil(r.left))
		return string.format("%d:%02d", left // 60, left % 60)
	end

	-- ---- The gun in the corner
	function words.ammo(p): (string, string, boolean) -- in the gun, spare, and whether it's nearly empty
		local w = p.weapon
		if not w then return "", "", false end
		local spec = gunSpec(w.id, w.mode)
		local busy = w.reloading > 0
		return if busy then "··" else tostring(w.ammo), `/ {p.spare[spec.ammo]}`, not busy and w.ammo <= spec.magazine * 0.25
	end

	function words.weapon(p): string
		local w = p.weapon
		if not w then return "Fists" end
		local spec = gunSpec(w.id, w.mode)
		if p.holstered then return `Fists  ·  3 to draw {spec.name}` end
		if w.reloading > 0 then return "Reloading" end
		if w.ammo == 0 and p.spare[spec.ammo] == 0 then return "No bullets" end
		return table.concat({ spec.name, spec.ammoName, spec.label }, "  ·  ") -- label: the fire mode, if it has more than one
	end

	-- The other guns you carry.
	function words.guns(p): string
		if p.holstered or not p.weapon then return "" end
		local list = {}
		for i, g in p.guns do
			if g ~= p.weapon and #p.guns > 1 then table.insert(list, `{i} {gunSpec(g.id).name}`) end
		end
		return table.concat(list, "   ")
	end

	words.FISTS = { { { "click", "punch" }, { "Q", "kick" }, { "F", "block" } }, { { "X", "tackle" }, { "hold", "clinch" }, { "R", "big strikes" } } }

	-- What E would do right now.
	function words.near(p): string
		local n = p.near
		if not n then return "" end
		if n.kind == "ammo" then
			local name = Config.ammo[n.type].ammoName
			return if p.spare[n.type] >= Config.carry.maxSpare[n.type] then `{name} bullets full` else `{name} bullets`
		end
		if not n.weapon then return "" end
		local name = gunSpec(n.weapon.id).name
		return if #p.guns < Config.carry.slots or not p.weapon then name else `{name}, leave {gunSpec(p.weapon.id).name}`
	end

	-- The list when a match starts.
	words.KEYS = {
		{ "W", "A", "S", "D", "move" }, { "Shift", "sprint" }, { "Space", "jump" }, { "C", "duck, slide" },
		{ "click", "shoot, punch" }, { "hold", "aim, clinch" }, { "R", "reload, big strikes" }, { "3", "gun or fists" },
		{ "F", "block, sprawl" }, { "Q", "kick" }, { "X", "tackle" }, { "E", "pick up" }, { "B", "fire mode" }, { "N", "look at the gun" },
	}

	-- ---- Tied up with someone
	-- The one thing worth doing right now, and the other keys: { name, now = { key..., what }, rest = { { key, what } }, open }.
	function words.hints(s, p, under: boolean)
		local G, act = Config.ground, s.act
		local pull = if (act.strain or 0) > 0.7 then "nearly there" else nil
		if s.at == "guillotine" then
			if under then return { name = G.guillotine.label, now = { "hold", pull or "squeeze" }, rest = { { "X", "roll on top" } } } end
			return { name = "They have your neck", now = { "A", "D", "get out" }, rest = {} }
		end
		if under and (s.loose or 0) > 0 then
			return { name = "You have room", now = { "X", "roll them over" }, rest = if s.at == "guard" then { { "Space", "get up" } } else {}, open = true }
		end
		if under then return { name = "On your back", now = { "A", "D", "shrimp out" }, rest = { { "F", "cover up" } } } end
		local here = G.positions[s.at]
		if act.kind == "hold" then return { name = here.hold, now = { "hold", pull or "keep holding" }, rest = {} } end
		local tired = p.exhausted or p.stamina < (if here.next == "suplex" then G.suplex.stamina else G.moveUpStamina)
		local up = if here.next then { "X", NEXT[here.next] } else nil
		local hit = { "click", here.strike.name }
		local hold = if here.hold then { "hold", here.hold } else nil
		local now: any = nil
		if s.open > 0 then now = { "click", "hit now" }
		elseif tired then now = if p.exhausted then nil else hold
		elseif s.at == "mount" or s.at == "darce" then now = hold
		else now = up end
		local rest = {}
		for _, k in { up or false, hit, hold or false, if s.at == "knee" then { "C", "side control" } else false, { "Space", "stand" } } :: { any } do
			if k and not (now and k[1] == now[1]) then table.insert(rest, k) end
		end
		return { name = here.label, now = now, rest = rest }
	end

	-- The same while standing, by the neck.
	function words.clinchHints(c, held: boolean)
		if held then return { name = "They have your neck", now = { "A", "D", "break out" }, rest = { { "F", "cover up" }, { "click", "hit back" } } } end
		return { name = "Clinch", now = { "click", if c.open > 0 then "hit now" else "uppercut" }, rest = { { "Q", "knee" }, { "X", "take down" }, { "F", "throw" } } }
	end

	-- One key, right now: someone is at your legs, or ready to be thrown. left: 1 down to 0.
	function words.react(p, m)
		local g, T = p.grapple, Config.tackle
		local function ask(key: string, word: string, t: number, window: number)
			return { key = key, word = word, left = math.clamp(1 - t / window, 0, 1) }
		end
		if not g then
			if p.brace or p.tackle or p.down or not rules.tackle.incoming(m, p) then return nil end
			return ask("F", "sprawl", 0, 1)
		end
		if g.b ~= p then return nil end
		local from, till = Config.seoi.from, Config.seoi["until"]
		if g.move == "sprawl" and not g.wantThrow and not p.exhausted and g.clock < till and (g.clock < from or rules.tackle.canThrow(g)) then return ask("X", "throw", g.clock, till) end
		if g.move == "takedown" and not g.sprawled and not g.decided then return ask("F", "sprawl", (g.clock - rules.tackle.START) / T.pace, g.window or T.sprawlWindow) end
		if g.move == "seoi" and g.landed and not g.wantDown and not g.a.down then return ask("X", "drop on them", g.clock - 1.26, 1.24) end
		if g.clinch and rules.throws.canStop(g) then return ask("F", "block", g.clinch.act.t, g.clinch.act.window) end
		if g.ground and rules.ground.canBlock(g) then return ask("F", "knee in", g.ground.act.t, g.ground.act.window) end
		return nil
	end

	-- Everything about being tied up, one thing at a time:
	--   ask    { key, word, left, side }   answer this; side: -1 or 1 to follow them that way, 0 in the middle
	--   push   { from, to, at, inside }    forcing the mount, 0 to 1 along the bar
	--   say    hints, and strain 0 to 1 while a hold is on
	function words.tied(p, m)
		local out: any, g = {}, p.grapple
		local now: any = words.react(p, m)
		if now then
			now.side = 0
			out.ask = now
		end
		local s = g and (g.ground or g.clinch)
		if not s then return out end
		local under, act = g.b == p, s.act
		if QUIET[act.kind] then
			if act.kind == "block" and not under and act.zone then
				local at = math.min(1, act.t / Config.ground.block.sweep)
				out.push = { from = act.zone[1], to = act.zone[2], at = at, inside = at >= act.zone[1] and at <= act.zone[2] }
			end
			return out
		end
		if now then return out end
		local e = s.escape
		if e and under == (e.by == "a") then -- they try to get out: follow them
			out.ask = { key = if e.key < 0 then "A" else "D", word = "follow", left = math.clamp(1 - e.t / e.window, 0, 1), side = e.key }
			return out
		end
		out.say = if g.clinch then words.clinchHints(s, under) else words.hints(s, p, under)
		out.say.open = out.say.open or s.open > 0
		if act.kind == "hold" or act.kind == "choke" then out.strain = act.strain or 0 end
		return out
	end

	-- ---- The wheel
	-- Is there breath for this one?
	function words.can(p, kind: string, name: string): boolean
		if kind == "strike" then return rules.fists.canSpecial(p, name) end
		return not p.exhausted and p.stamina >= Config.throws.list[name].stamina
	end
	words.WHEEL = { throw = { list = Config.throws.list, key = "F" }, strike = { list = Config.specials.list, key = "R" } }

	-- ---- Boxing
	-- Why they are open right now, if this event is the reason.
	function words.because(e, me: string): string?
		if e.type == "evade" and e.id == me then return EVADED[e.name] end
		if e.type == "parry" and e.id == me then return "PARRIED" end
		if e.type == "missed" and e.id ~= me then return "THEY MISSED" end
		return nil
	end

	-- p: you, o: the other one.
	function words.boxing(p, o)
		local F, s, t = Config.fists, p.fists, o.fists
		local free = p.holstered and not p.down and not p.grapple and not (p.rising > 0)
		local dx, dz = o.pos.x - p.pos.x, o.pos.z - p.pos.z
		local near = not o.down and math.sqrt(dx * dx + dz * dz) < 4
		local out: any = { free = free, near = near, open = 0, going = false, place = 0, flow = 0, mashed = false, low = p.pitch < -F.lookDown }
		if free and near then out.open = math.clamp(t.open / F.counterTime, 0, 1) end
		-- The beat of a combination: press as the mark crosses the bright part, which never moves.
		local span, spec = 0.62, if s.strike then Config.strikes[s.strike] else nil
		out.from, out.to = 1 - (F.beatEarly + F.beatLate + 0.1) / span, 1 - 0.1 / span
		if free and ((s.punch >= 0 and spec) or (s.punch < 0 and s.rest < F.comboTime * 0.6)) then
			local before = -s.rest
			if s.punch >= 0 and spec then
				before = (if s.stage == "load" then spec.load - s.t + spec.drive elseif s.stage == "drive" then spec.drive - s.t else -s.t) + spec.back + s.late
			end
			out.going, out.flow, out.mashed = true, s.flow, s.punch >= 0 and (s.weak or 1) < 1
			out.place = math.clamp(1 - (before + F.beatLate + 0.1) / span, 0, 1)
		end
		-- How dazed each of you is, 0 to 1.
		out.daze = if near and not o.grapple then math.min(1, (if t.stun > 0 then t.stun / F.stunTime else t.daze / F.dazeFrom) :: number) else 0
		out.state = if not near then "" elseif t.floored and o.rising > 0.7 and free then "X  JUMP ON THEM" elseif t.stun > 0 then "DAZED" else ""
		out.myDaze = if free then math.min(1, (if s.stun > 0 then s.stun / F.stunTime else s.daze / F.dazeFrom) :: number) else 0
		out.stunned = free and s.stun > 0
		return out
	end

	return words
end
