-- What tools/lookRun.mjs does with the looks: a practice fight in which every gun is taken, fired, reloaded,
-- looked over, swapped and thrown, drawn each frame as main.client.luau does it.
return function(need, fake, env)
	local arena, match, fighter = need("shared/sim/world/arena"), need("shared/sim/match"), need("shared/sim/fighter/fighter")
	local thrownGun, STUDS = need("shared/sim/grapple/thrownGun"), need("shared/units").STUDS
	arena.useMap("club")
	local fighters, firstPerson, items, effects, scope = need("client/look/fighters"), need("client/look/firstPerson"), need("client/look/items"), need("client/look/effects"), need("client/look/scope")
	local world, V3, CF = fake.world, env.Vector3, env.CFrame
	fighters.build(world)
	firstPerson.build(world)
	items.build(world)
	effects.start(world)
	scope.start(world)
	local gui = world:FindFirstChild("Scope")
	gui.AbsoluteSize = env.Vector2.new(1920, 1080)
	for _, look in { "reed", "slab", "flint" } do fighters.dress("bot", look) end
	local made = fake.made
	print(`{made} things, {string.format("%.2f", fake.pixels / 1e6)} MB of pictures painted here (effects, scope)`)

	local function shown(name) -- parts in the world, not waiting far away
		local n = 0
		for _, p in world:FindFirstChild(name).kids do if p.class ~= "Folder" and p.CFrame.Position.Y > -50 * STUDS then n += 1 end end
		return n
	end
	local seen: { [string]: number } = {}
	-- Writes down what the scope puts on the screen, for the picture.
	local function tell()
		for _, f in gui.kids do
			local p, q = f.props.Position, f.props.Size
			if not p or not f.Visible then continue end
			local a, c = f.props.AnchorPoint or { X = 0, Y = 0 }, f.props.BackgroundColor3 or { R = 0, G = 0, B = 0 }
			local w, h = q.X.Offset, q.Y.Offset
			local round = f:FindFirstChild("UIStroke")
			print("SCOPE", p.X.Offset - a.X * w, p.Y.Offset - a.Y * h, w, h, c.R, c.G, c.B, f.props.BackgroundTransparency or 0, f.props.ImageTransparency or 0, if round then round.Thickness else 0)
			local image = f.props.ImageContent
			if image then
				local t = {}
				for i = 0, buffer.len(image.data) - 1 do t[i + 1] = string.format("%02x", buffer.readu8(image.data, i)) end
				print("PIXELS", image.Size.X, table.concat(t))
			end
		end
	end
	local slowest, total, frames = 0, 0, 0
	for _, guns in { { "pistol", "smg" }, { "rifle", "sniper" }, { "smg", "rifle" } } do
		for _, third in { 0, 1 } do
			local m = match.create(5, guns, { mode = "practice" })
			fighters.reset()
			items.reset()
			local me, places, phase = m.player, { player = {}, bot = {} }, 0
			for n = 0, 60 * 24 do
				local t = n / 60
				local function near(at) return math.abs(t - at) < 0.0045 end
				local function within(a, b) return t > a and t < b end
				for i = 1, 2 do
					local cmd = fighter.emptyCommand()
					cmd.yaw, cmd.pitch = me.yaw + 0.004, math.sin(t) * 0.3
					cmd.fire = within(1, 1.6) or within(8, 9) or within(13, 13.1)
					cmd.aim = within(0.8, 2) or within(12, 14)
					cmd.reload = i == 1 and (near(3) or near(10))
					cmd.inspect = i == 1 and (near(5.5) or near(15))
					cmd.slot = if i == 1 and near(7.5) then 1 elseif i == 1 and near(17) then 0 else -1
					cmd.forward, cmd.sprint = if within(14, 15) then 1 else 0, within(14.3, 15)
					cmd.toggleHolster = i == 1 and (near(18.5) or near(20))
					match.step(m, { player = cmd })
					for _, e in m.events do
						fighters.handle(e, m, "player")
						firstPerson.handle(e, "player")
						effects.handle(e, m)
						seen[e.type] = (seen[e.type] or 0) + 1
						if e.type == "shot" then effects.shot(if third < 0.5 then firstPerson.muzzle() else fighters.muzzle(e.id), e.dir, 300) end
					end
					table.clear(m.events)
				end
				if near(21) or near(21.3) then thrownGun.throwGun(m, me) end -- first one, then both: empty hands
				for _, f in m.fighters do places[f.id] = { x = f.pos.x, y = f.pos.y, z = f.pos.z } end
				phase += (me.stride * math.pi - phase) * 0.4
				local view = CF.new(V3.new(me.pos.x, me.pos.y + 1.6, me.pos.z) * STUDS) * CF.Angles(0, me.yaw, 0) * CF.Angles(me.pitch, 0, 0)
				local from = os.clock()
				fighters.update(1 / 60, m, places, "player", third < 0.5)
				firstPerson.update(1 / 60, me, view, math.sin(t * 3) * 5, 1, phase, t, third)
				items.update(1 / 60, m, "player", view)
				effects.update(1 / 60, view)
				scope.update(1 / 60, me, third)
				fake.beat()
				local took = os.clock() - from
				slowest, total, frames = math.max(slowest, took), total + took, frames + 1
				-- What should be on the screen
				assert(not me.weapon or firstPerson.gun() == me.weapon.id, "another gun is in your hands")
				local looking = gui.Enabled
				if looking then
					seen.scope = (seen.scope or 0) + 1
					if me.aim >= 1 and not seen.told then
						seen.told = 1
						tell()
					end
				end
				if looking then assert(third < 0.5 and me.weapon.id == "sniper" and me.aim > 0.6, "a scope without a reason") end
				if third > 0.5 then assert(shown("Hands") == 0, "your own hands show from outside") end
				if third < 0.5 and not me.holstered and me.swap == 0 and me.aim == 0 and me.holsterBlend == 0 and n > 60 then assert(shown("Hands") > 5, "no hands at all") end
			end
			assert(shown("Items") > 10, "nothing lies on the table")
		end
	end
	assert(fake.made == made, `{fake.made - made} things were made during the fight`)
	for _, name in { "shot", "scope", "magOut", "shellOut", "impact" } do assert(seen[name], `never saw {name}`) end
	for _ = 1, 6 do fake.beat() end
	assert(not gui.Enabled, "the scope stays when the fight is over")
	print(`{frames} frames, {string.format("%.2f", total / frames * 1000)} ms each, the slowest {string.format("%.1f", slowest * 1000)} ms, with slow make-believe vectors`)
	print(`shots {seen.shot}, scoped frames {seen.scope}, holes and hits {seen.impact}`)
end
