-- What the screen says, from both sides, and the letters it is written with.
-- The helpers' folder can't be called `hud`: next to hud.luau that name means two things, here and in Roblox.
local Config = require("../src/shared/Config")
local kit = require("./kit")
local letters = require("../src/client/hudParts/letters")
local wheelArt = require("../src/client/hudParts/wheelArt")
local arena = require("../src/shared/sim/world/arena")
local match = require("../src/shared/sim/match")
local words = require("../src/client/hudParts/words")({
	Config = Config,
	gunSpec = require("../src/shared/sim/combat/gunSpec"), rounds = require("../src/shared/sim/rounds"),
	tackle = require("../src/shared/sim/grapple/tackle"), ground = require("../src/shared/sim/grapple/ground"),
	throws = require("../src/shared/sim/grapple/throws"), fists = require("../src/shared/sim/combat/fists"),
})
local test, same = kit.test, kit.same

arena.useMap("club")
local names = { player = "Ann", bot = "Ben_2" }
local function fresh() return match.create(1, { "pistol" }, { mode = "match" }) end
local function note(e, me: string, m: any?): string?
	local text = words.note(e, m or fresh(), me, 0)
	return text
end
local function tie(a, b, more)
	local g = { a = a, b = b, move = "takedown", clock = 2, decided = true, landed = true } :: any
	for k, v in more do g[k] = v end
	a.grapple, b.grapple = g, g
	return g
end
local function onGround(at: string, act: any?) return { ground = { at = at, side = 1, act = act or { kind = "idle", t = 0 }, open = 0, loose = 0 } } end

test("every note and label can be written in pixels, except Korean", function()
	for _, list in { Config.throws.list, Config.specials.list } do
		for name, t in list do assert(letters.width(t.label), name) end
	end
	for _, p in Config.ground.positions do assert(letters.width(p.label), p.label) end
	for _, rows in words.KEYS do assert(letters.width(rows[#rows]), rows[#rows]) end
	for _, n in names do assert(letters.width(n), n) end
	assert(letters.width("Press Enter for another match"))
	same(letters.width("업어치기!"), nil, "no Korean letters")
end)

test("a word is as wide as its letters, with its shadow beside it", function()
	local art = letters.word("I", 1, true)
	same(letters.width("I"), 2, "width")
	same(buffer.len(art.data), art.w * art.h * 4, "bytes")
	same(buffer.readu32(art.data, 0), 0xffffffff, "white first pixel")
	assert(art.w > 2 and art.h > letters.ROWS, "room for the shadow")
	same(letters.width("ab"), letters.width("AB"), "small letters are drawn as capitals")
end)

test("the wheel has four pieces that fit together", function()
	for _, list in { Config.throws.list, Config.specials.list } do
		local sides = {}
		for name, t in list do
			sides[t.at] = true
			local art, box = wheelArt.piece(name, t.at, true, false), wheelArt.BOX[t.at]
			assert(art.w == box[3] and art.h == box[4], name)
		end
		assert(sides.up and sides.down and sides.left and sides.right)
	end
end)

test("notes are told from your own side", function()
	local slam = { type = "slam", id = "player", by = "bot", move = "suplex" }
	same(note(slam, "bot"), "SUPLEX!")
	same(note(slam, "player"), "SUPLEXED")
	same(note({ type = "slam", id = "bot", by = "player", move = "seoi" }, "player"), "업어치기!")
	same(note({ type = "reversed", by = "bot", id = "player" }, "bot"), "YOU'RE ON TOP")
	same(note({ type = "reversed", by = "bot", id = "player" }, "player"), "THEY ROLLED YOU OVER")
	same(note({ type = "tooTired", id = "player" }, "bot"), nil, "their breath is their business")
	same(note({ type = "shieldBreak", id = "player", by = "bot" }, "bot"), "SHIELD CRACKED")
	same(note({ type = "down", id = "player" }, "player"), nil, "the big call says it")
end)

test("the big call through a match", function()
	local r = fresh().rounds
	r.phase, r.t, r.round = "intro", 0, 1
	local big, little, look = words.call(r, "bot", names, 0)
	same({ big, little, look }, { "Ann", "First to 3", "name" }, "who you meet")
	r.round = 2
	r.t = require("../src/shared/sim/rounds").introTime(r) - 1.5
	big, little, look = words.call(r, "bot", names, 0)
	same({ little, look }, { "Round 2", "count" }, "count")
	r.phase = "fight"
	same(words.call(r, "bot", names, 0.5), "Fight!")
	same(words.call(r, "bot", names, 0), "")
	r.phase, r.t, r.winner, r.how, r.why = "over", 1, "bot", "down", "headshot"
	big, little, look = words.call(r, "bot", names, 0)
	same({ big, little, look }, { "Headshot", "Your round", "won" })
	big, little, look = words.call(r, "player", names, 0)
	same({ big, little, look }, { "Headshot", "Ben_2 takes it", "lost" })
	r.winner = "draw"
	same((select(2, words.call(r, "player", names, 0))), "Nobody scores. Again")
	r.phase, r.winner, r.champion, r.wins = "done", "bot", "bot", { player = 1, bot = 3 }
	big, little, look = words.call(r, "bot", names, 0)
	same({ big, little, look }, { "You win", "3 - 1", "won" })
	big, little, look = words.call(r, "player", names, 0)
	same({ big, little, look }, { "Ben_2 wins", "1 - 3", "lost" })
end)

test("clock, bullets and gun", function()
	local m = fresh()
	m.rounds.left = 83.2
	same(words.clock(m.rounds), "1:24")
	local p = m.bot
	local ammo, spare, low = words.ammo(p)
	same({ ammo, low }, { tostring(p.weapon.ammo), false })
	same(string.sub(spare, 1, 2), "/ ")
	p.weapon.ammo = 1
	same((select(3, words.ammo(p))), true, "nearly empty")
	p.weapon.reloading = 1
	same(words.weapon(p), "Reloading")
	p.holstered = true
	same(words.weapon(p), "Fists  ·  3 to draw Rook")
end)

test("on the ground each side gets its own hints", function()
	local m = fresh()
	tie(m.bot, m.player, onGround("knee"))
	local top, under = words.tied(m.bot, m), words.tied(m.player, m)
	same(top.say.now, { "X", "mount" })
	same(top.say.name, "Knee on belly")
	same(under.say.name, "On your back")
	m.bot.exhausted = true
	assert((words.tied(m.bot, m).say.now or {})[1] ~= "X", "too tired to move up")
end)

test("a hold shows how near it is, and a way out to follow", function()
	local m = fresh()
	local g = tie(m.bot, m.player, onGround("side", { kind = "hold", t = 1, strain = 0.8 }))
	local now = words.tied(m.bot, m)
	same(now.strain, 0.8)
	same(now.say.now, { "hold", "nearly there" })
	g.ground.escape = { key = 1, t = 0.35, window = 0.7 }
	same(words.tied(m.bot, m).ask, { key = "D", word = "follow", left = 0.5, side = 1 })
	same(words.tied(m.player, m).ask, nil, "they are the one getting out")
	g.ground.escape = nil
	g.ground.act = { kind = "block", t = Config.ground.block.sweep / 2, zone = { 0.4, 0.6 } }
	same(words.tied(m.bot, m).push.inside, true)
	same(words.tied(m.player, m).push, nil)
end)

test("sprawl is asked of the one being tackled only", function()
	local m = fresh()
	tie(m.player, m.bot, { decided = false, landed = false, clock = 0.2, window = 0.3 })
	local ask = words.tied(m.bot, m).ask
	same(ask.key, "F")
	same(ask.word, "sprawl")
	same(words.tied(m.player, m).ask, nil)
end)

test("boxing: open, dazed, and why", function()
	local m = fresh()
	local p, o = m.bot, m.player
	o.pos.x, o.pos.y, o.pos.z = p.pos.x + 1, p.pos.y, p.pos.z
	o.fists.open, o.fists.stun = Config.fists.counterTime / 2, Config.fists.stunTime
	same(words.boxing(p, o).open, 0, "a gun in the hands")
	p.holstered = true
	local b = words.boxing(p, o)
	same({ b.open, b.daze, b.state }, { 0.5, 1, "DAZED" })
	o.pos.x += 9
	same(words.boxing(p, o).state, "", "too far away")
	same(words.because({ type = "missed", id = "player" }, "bot"), "THEY MISSED")
	same(words.because({ type = "missed", id = "player" }, "player"), nil)
	same(words.because({ type = "evade", id = "bot", name = "duck" }, "bot"), "DUCKED")
end)

test("the wheel knows what you have breath for", function()
	local p = fresh().bot
	p.stamina = 1
	for name in Config.throws.list do same(words.can(p, "throw", name), false, name) end
	for name in Config.specials.list do same(words.can(p, "strike", name), false, name) end
end)

kit.finish()
