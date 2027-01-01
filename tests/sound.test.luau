local kit = require("./kit")
local pick = require("../src/shared/soundPick")
local LIST = require("../src/shared/soundList") :: any

local GUNS = { "pistol", "smg", "rifle", "sniper" }
local function match_(gun: string?, at: string?)
	local weapon = if gun then { id = gun } else nil
	local grapple = if at then { ground = { at = at } } else nil
	local function one(z) return { pos = { x = 0, y = 0, z = z }, yaw = 0, surface = "asphalt", weapon = weapon, grapple = grapple } end
	return { player = one(0), bot = one(-5) }
end

kit.test("every event that should be heard has an entry in the list", function()
	local heard = {
		{ type = "punch", name = "jab" }, { type = "punch", name = "uppercut" }, { type = "kick" },
		{ type = "shieldHit" }, { type = "healthHit" }, { type = "healthHit", headshot = true }, { type = "healthHit", punch = "jab", part = "body" }, { type = "shieldBreak", punch = true }, { type = "shieldBreak", punch = true, part = "body" },
		{ type = "footstep", surface = "concrete" }, { type = "footstep", surface = "concrete", quiet = true }, { type = "footstep", surface = "mud", quiet = true }, { type = "footstep", surface = "canvas" }, { type = "land", surface = "mud" },
		{ type = "slam" }, { type = "slam", surface = "mud", move = "seoi" }, { type = "gunLand", hard = true, weapon = "rifle" }, { type = "gunLand", hard = false }, { type = "impact", material = "metal" }, { type = "impact", material = "wood" }, { type = "impact", material = "brick" },
		{ type = "squeeze", strain = 0.5 }, { type = "break", breaks = "out" }, { type = "break", breaks = "arm" },
	}
	for _, t in {
		"clinch", "headlock", "caught", "roll", "throwLoad", "kneeBlock", "suplex", "throw", "lostPosition", "bellyFlop", "tackle", "shoot", "sprawl", "stuffed", "throwBlocked", "blocked", "parry", "counter", "stunned", "knockdown",
		"slide", "draw", "holster", "swap", "pickUpAmmo", "throwGun", "special", "slip", "evade", "reach", "madeRoom", "brokeOut", "reversal", "leap", "moveUp", "position", "escape", "forcedIt", "kept", "thrownOff", "holdStart",
		"wrench", "letGo", "grab", "down", "talkBump",
	} do table.insert(heard, { type = t }) end
	for _, e in heard do assert(pick.find(LIST.events, e, match_("pistol")), `{e.type} {e.name or e.surface or e.material or ""}`) end
	for _, t in LIST.silent do assert(not pick.find(LIST.events, { type = t }, match_("pistol")), t) end
end)

kit.test("every gun has its own sounds, from the event or from the hand", function()
	for _, gun in GUNS do
		for _, t in { "shot", "dryFire", "magOut", "magIn", "modeSwitch", "pickUpGun" } do
			local inHand = pick.find(LIST.events, { type = t, id = "bot" }, match_(gun))
			assert(inHand and inHand == LIST.events[`{gun}.{t}`], `{gun} {t}`)
			assert(pick.find(LIST.events, { type = t, id = "bot", weapon = gun }, match_("pistol")) == inHand, `{gun} {t} named by the event`)
		end
		for _, t in if gun == "sniper" then { "boltLift", "boltPull", "shellOut", "boltPush", "boltLock" } else { "slideBack", "slideForward" } do assert(LIST.events[`{gun}.{t}`], `{gun} {t}`) end
		local shot = LIST.events[`{gun}.shot`]
		assert(#shot.own == (if gun == "sniper" then 1 else 2) and #shot.theirs == 1, "a bolt throws its case out later, and theirs isn't heard")
		assert(#pick.moments(LIST.inspect, gun, 0, 1) >= 5, `{gun}: looking it over`)
	end
	assert(not pick.find(LIST.events, { type = "shot", id = "bot" }, match_(nil)), "empty hands")
end)

kit.test("hits are told apart", function()
	local m = match_("pistol")
	assert(pick.event({ type = "healthHit", slam = true }) == nil and pick.event({ type = "down", slam = true }) == nil)
	assert(pick.event({ type = "shieldHit", punch = true, blocked = true }) == nil)
	assert(pick.find(LIST.events, { type = "squeeze" }, match_("pistol", "back")) == LIST.events.squeezeNeck and pick.find(LIST.events, { type = "squeeze" }, match_("pistol", "side")) == LIST.events.squeezeArm)
	local fist = pick.find(LIST.events, { type = "healthHit", punch = true }, m)
	assert(fist.by == "weight" and fist.missing == 0.7)
	kit.same(pick.plays(fist.own[1], 0.7), false)
	kit.same(pick.plays(fist.own[1], 1.2), true)
end)

local function everyLayer(check)
	for name, event in LIST.events do
		for _, side in { "own", "theirs" } do for _, layer in event[side] or {} do check(layer, name) end end
	end
	for _, key in { "inspect", "holster" } do for _, s in LIST[key] do check(s, `{key} {s.gun}`) end end
	for name, layers in LIST.lift do for _, s in layers do check(s, `lift {name}`) end end
	for name, s in LIST.clicks do check(s, `click {name}`) end
end

kit.test("every sound that is asked for is there, with sensible numbers", function()
	everyLayer(function(layer, name)
		assert(LIST.files[layer.sound] and #LIST.files[layer.sound] > 0, `{name}: {layer.sound}`)
		local v, p = pick.amount(layer.volume, 3), pick.amount(layer.pitch, 3)
		assert(v > 0 and v < 4 and p > 0.3 and p < 3, `{name}: {v} {p}`)
	end)
end)

kit.test("nothing overlaps in the sheets, and no neighbour can be heard", function()
	local bySheet = {}
	for name, files in LIST.files do
		for i, f in files do
			assert(LIST.sheets[f.sheet], `{name}: no sheet {f.sheet}`)
			bySheet[f.sheet] = bySheet[f.sheet] or {}
			table.insert(bySheet[f.sheet], { name = `{name}.{i}`, from = f.from, to = f.from + f.seconds })
		end
	end
	for name, sheet in LIST.sheets do
		local list = bySheet[name]
		assert(list and sheet.seconds < 420 and #sheet.hash > 8 and type(sheet.id) == "string" and string.find(sheet.file, name), name)
		table.sort(list, function(a, b) return a.from < b.from end)
		local before = 0
		for _, f in list do
			assert(f.to > f.from and f.from - before >= 0.395, `{f.name} begins {f.from - before} s after the one before`)
			before = f.to
		end
		assert(sheet.seconds - before >= 0.395, `{name}: the last one reaches the end`)
	end
end)

kit.test("distance, direction and moments", function()
	local me = { pos = { x = 0, y = 0, z = 0 }, yaw = 0 }
	local far, right = pick.where(me, { x = 3, y = 0, z = -4 })
	kit.same(far, 5)
	kit.same(right, 0.6)
	_, right = pick.where({ pos = me.pos, yaw = math.pi / 2 }, { x = -4, y = 0, z = 0 }) -- turned left, looking at it
	kit.same(right, 0)
	kit.same(pick.fade({ fades = true }, 10, 0.06), 1 / 1.6)
	kit.same(pick.fade({ fades = true, keep = 0.35 }, 10, 0.06), 0.35 + 0.65 / 1.6)
	kit.same(pick.fade({ fades = false }, 10, 0.06), 1)
	kit.same(#pick.moments(LIST.inspect, "pistol", 0.4, 0.43), 1)
	kit.same(#pick.moments(LIST.inspect, "pistol", 0.43, 0), 0)
	kit.same(pick.moments(LIST.holster, "sniper", 0, 1)[1].sound, "sniper.slingUp")
	kit.same(pick.moments(LIST.holster, "sniper", 1, 0)[1].sound, "sniper.slingOff")
	kit.same(#pick.moments(LIST.holster, "pistol", 0, 1), 0)
end)

kit.finish()
