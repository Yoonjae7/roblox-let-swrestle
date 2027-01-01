-- What tools/screenLook.mjs does with the menus: opens each, presses and clicks, and has it painted.
-- need(path) gives a file of src/. fake: see roblox.luau.
return function(need, fake, env, want: string?)
	local match, rngOf, arena = need("shared/sim/match"), need("shared/sim/rng"), need("shared/sim/world/arena")
	local measure = need("shared/sim/fighter/measure")
	local menu, result, slots, talkView = need("client/menu"), need("client/result"), need("client/slots"), need("client/talkView")
	local gunMark, talkCamera = need("client/gunMark"), need("client/talkCamera")
	local STUDS = need("shared/units").STUDS
	local said = {}
	local function told(text) table.insert(said, text) end
	local function expect(...)
		local got = table.concat(said, " | ")
		local wanted = table.concat({ ... }, " | ")
		assert(got == wanted, `heard "{got}", wanted "{wanted}"`)
		table.clear(said)
	end
	local function look(name) if not want or string.find(name, want, 1, true) then fake.look(name) end end

	menu.start(fake.gui, {
		fight = function(scene, who) told(`fight {scene} {who}`) if who == "player" then menu.waiting("WAITING FOR ANOTHER PLAYER") end end,
		cancel = function() told("cancel") menu.waiting(nil) end,
		leave = function() told("leave") menu.open() end,
		resume = function() told("resume") menu.close() end,
		sensitivity = function(n) told(string.format("speed %.2f", n)) end,
	})
	result.start(fake.gui, { rematch = function() told("rematch") end, menu = function() told("menu") result.hide() end })
	slots.start(fake.gui)
	talkView.start(fake.gui)
	gunMark.start(fake.gui)
	assert(not menu.isOpen() and not result.isOpen())

	local SIZES = { { 1280, 720 }, { 1920, 1080 }, { 1366, 768 }, { 1024, 600 }, { 2560, 1080 }, { 800, 600 } }
	-- ---- The start page
	menu.online(2)
	menu.open()
	assert(menu.isOpen())
	for _, s in SIZES do
		fake.resize(s[1], s[2])
		look(`menu-{s[1]}x{s[2]}`)
	end
	fake.resize(1280, 720)
	fake.press("D")
	fake.press("Right")
	fake.press("Right")
	fake.press("A")
	fake.press("Three")
	expect("fight street hard")
	fake.press("Two") -- too soon
	expect()
	fake.pass(1.1)
	fake.press("Return")
	expect("fight street hard")
	fake.pass(1.1)
	fake.press("Four")
	expect("fight street player")
	look("menu-waiting")
	fake.press("One")
	expect()
	menu.online(0)
	fake.press("Return")
	expect("cancel")
	menu.waiting("THE OTHER ONE LEFT")
	look("menu-notice")
	fake.press("Return")
	expect("cancel")
	fake.move(200, 450)
	look("menu-hover")
	fake.press("O")
	for i, x in { 0, 1, 2, 3, 4 } do
		for _, s in SIZES do
			fake.resize(s[1], s[2])
			look(`settings{i}-{s[1]}x{s[2]}`)
		end
		fake.resize(1280, 720)
		if x < 4 then menu.tab_(x + 2) end
	end
	fake.press("Equals")
	expect("speed 1.05")
	fake.press("Minus")
	expect("speed 1.00")
	local sx, sy, sw = menu.bar_()
	fake.down(sx + sw / 2, sy + 4)
	expect("speed 1.60")
	fake.move(sx + sw + 400, sy)
	expect("speed 3.00")
	fake.up()
	fake.move(sx, sy)
	expect()
	look("settings-fast")
	fake.press("O")
	menu.close()
	look("closed")
	assert(not menu.isOpen())
	menu.pause("Street, round 2")
	for _, s in SIZES do
		fake.resize(s[1], s[2])
		look(`pause-{s[1]}x{s[2]}`)
	end
	fake.press("O")
	look("pause-settings")
	fake.resize(1280, 720)
	fake.press("Return")
	expect("resume")
	menu.pause("")
	fake.press("L")
	expect("leave")
	fake.touch, fake.keyboard = true, false
	menu.close()
	menu.open()
	fake.resize(844, 390)
	look("touch")
	fake.press("Return")
	expect()
	fake.touch, fake.keyboard = false, true
	menu.close()
	fake.resize(1280, 720)

	-- ---- The winner
	local function won(champion, history, level: string?)
		local m = match.create(3, {}, { mode = "match", level = level, scene = "street" })
		local r = m.rounds
		r.phase, r.champion, r.time = "done", champion, 143.4
		for _, h in history do
			table.insert(r.history, h)
			if r.wins[h.winner] then r.wins[h.winner] += 1 end
		end
		r.stats.player.hits, r.stats.player.takedowns, r.stats.player.finishes = 31, 2, 2
		r.stats.bot.hits, r.stats.bot.takedowns, r.stats.bot.finishes = 22, 3, 1
		return m
	end
	local P, B = "player", "bot"
	local long = { { winner = P, how = "down", why = "strike", time = 30 }, { winner = B, how = "down", why = "hold", time = 50 }, { winner = "draw", how = "both", time = 20 }, { winner = B, how = "time", time = 120 }, { winner = P, how = "down", why = "headshot", time = 3 }, { winner = P, how = "down", why = "slam", time = 3 } }
	result.show(won(P, long, "normal"), P, { player = "", bot = "Flint" })
	fake.pass(0.3)
	for _, s in SIZES do
		fake.resize(s[1], s[2])
		look(`won-{s[1]}x{s[2]}`)
	end
	fake.resize(1280, 720)
	result.say("WAITING FOR THE OTHER ONE")
	look("won-said")
	fake.pass(1)
	fake.press("Return")
	expect("rematch")
	result.show(won(B, { long[2], long[4] }, "hard"), P, { player = "", bot = "Slab" })
	fake.pass(0.3)
	look("lost")
	fake.press("Return") -- too soon
	expect()
	result.show(won(P, { long[1], long[1], long[5] }), B, { player = "xX_Roblox_Name_Xx99", bot = "Me" })
	fake.pass(1)
	look("lost-as-bot")
	local read = result.read(won(B, long), B, { player = "Other", bot = "Me" })
	assert(read.won and read.mine == 2 and read.theirs == 3 and read.rounds[1].whose == "theirs" and read.rows[1][2] == 22 and read.foe == "Other")
	fake.press("M")
	expect("menu")
	assert(not result.isOpen())

	-- ---- The Tab screen
	local m = match.create(3, { "pistol", "smg" }, { mode = "practice" })
	local p = m.player
	slots.update(true, p)
	for _, s in SIZES do
		fake.resize(s[1], s[2])
		look(`slots-{s[1]}x{s[2]}`)
	end
	fake.resize(1280, 720)
	table.remove(p.guns, 2)
	slots.update(true, p)
	look("slots-empty")
	local few = fake.images
	for i = 1, 50 do
		p.guns[1].ammo = i
		slots.update(true, p)
	end
	slots.update(false, p)
	assert(fake.images <= few, `pictures are left behind: {fake.images}, were {few}`)

	-- ---- The talk
	local function view(mm)
		local cam = fake.camera
		local aside, fov = talkCamera.view(mm)
		if aside then
			cam.CFrame, cam.FieldOfView = aside, fov
		else -- over the shoulder, about as camera.luau does it
			local a, b = mm.player.pos, mm.bot.pos
			cam.CFrame = env.CFrame.lookAt(env.Vector3.new(a.x + 1.2, 1.9, a.z + 2.2) * STUDS, env.Vector3.new((a.x + b.x) / 2, 1.2, (a.z + b.z) / 2) * STUDS)
			cam.FieldOfView = 60
		end
		local at = {}
		for _, f in mm.fighters do at[f.id] = env.Vector3.new(f.pos.x, f.pos.y, f.pos.z) * STUDS end
		return at
	end
	for _, scene in { "street", "elevator" } do
		arena.useMap(scene)
		local mm = match.create(7, {}, { mode = "match", level = "easy", scene = scene })
		mm.rng = rngOf(4)
		local yaw, seen, n, picked = mm.player.yaw, {}, 0, -1
		while mm.rounds.phase == "talk" do
			n += 1
			assert(n < 120 * 90)
			local cmd = measure.emptyCommand()
			cmd.yaw, cmd.pick = yaw, picked
			match.step(mm, { player = cmd })
			picked = -1
			for _, e in mm.events do
				if e.type == "turned" then yaw += e.by end
				talkView.handle(e)
			end
			table.clear(mm.events)
			if n % 2 == 0 then
				fake.now += 1 / 60
				talkView.update(1 / 60, mm, "player", view(mm))
				local y2, p2 = talkView.settle(1 / 60, mm, yaw, 0.1)
				assert(y2 == y2 and math.abs(p2) <= 0.1)
			end
			local t = mm.talk
			if not t then continue end
			local about = `{t.stage}{if t.line then t.line.by else ""}{if t.choices then "choices" else ""}`
			seen[about] = (seen[about] or 0) + 1
			if seen[about] == 90 then look(`talk-{scene}-{about}`) end
			if t.choices and t.left < 4.6 then -- click the middle line
				assert(talkView.wantsMouse(mm))
				local x, y = talkView.row_(2)
				fake.move(x, y)
				if t.turn == 1 then look(`talk-{scene}-hover`) end
				fake.click(x, y)
				picked = talkView.picked()
				assert(picked == 1 and talkView.picked() == -1, "a click on a line is not heard")
			end
			if n == 300 then
				fake.click(fake.w - 60, fake.h - 30)
				assert(talkView.skipped() and not talkView.skipped(), "a click on skip is not heard")
				assert(talkView.quiet(mm) and not talkView.wantsMouse(mm))
			end
		end
		for _ = 1, 200 do talkView.update(1 / 60, mm, "player", view(mm)) end
		look(`talk-{scene}-after`)
	end
	-- Every line fits into its bubble and its row, on every window.
	local lines = need("shared/talkLines").lines
	for id, text in lines do
		local rows = talkView.twoRows(text)
		assert(table.concat(rows, " ") == text, text)
		for _, r in rows do assert(#r <= 30, `{id}: a long row: {r}`) end
	end

	-- ---- The mark over the pistol
	local item = { weapon = { id = "pistol" }, pos = { x = 0, y = 1, z = 0 } }
	local mm = { items = { item }, hidden = { item = item }, rounds = { phase = "fight" } }
	fake.camera.FieldOfView = 70
	for name, eye in { ahead = { 0, 2, 5, 0, 1, 0 }, behind = { 0, 2, 5, 0, 1, 9 }, left = { 0, 2, 5, 7, 1, 4 } } do
		fake.camera.CFrame = env.CFrame.lookAt(env.Vector3.new(eye[1], eye[2], eye[3]) * STUDS, env.Vector3.new(eye[4], eye[5], eye[6]) * STUDS)
		gunMark.update(mm)
		look(`mark-{name}`)
	end
	mm.items = {}
	gunMark.update(mm)
	look("mark-gone")
	menu.close()
	print(`pictures at most: {fake.most}, now: {fake.images}`)
	assert(#said == 0)
end
