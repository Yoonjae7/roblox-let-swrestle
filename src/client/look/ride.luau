-- Where the lift is, only for the eyes and ears: it goes up, sticks, sometimes changes its mind,
-- and never arrives. One of its lights has been about to die for years. Same as the web game's ride.js.
local TOP, BOTTOM, FLOOR_TIME = 88, -3, 2.1 -- seconds a floor takes

local ride = {}

-- random: gives 0 to 1, a test can hand in its own.
function ride.new(random: (() -> number)?)
	return {
		random = random or math.random,
		at = 4, up = true, speed = 1, want = 1, next = 9, stuck = 0,
		power = 1, bad = 1, dip = 0, fit = 0, nextFit = 3, tick = 0, shake = 0, clock = 0,
		heard = {} :: { string }, -- what just happened, for the sound: "jolt", "start", "floor"
	}
end
export type Ride = typeof(ride.new())

-- What the number over the doors says.
function ride.name(r: Ride): string
	local n = math.floor(r.at + 0.5)
	return if n > 0 then tostring(n) elseif n == 0 then "G" else `B{-n}`
end

function ride.update(r: Ride, dt: number)
	if not (dt > 0) then return end
	local before, random = ride.name(r), r.random
	r.clock += dt
	r.next -= dt
	if r.next <= 0 then -- it sticks between two floors, and thinks about it
		r.stuck = 1.1 + random() * 1.6
		r.next = 13 + random() * 14
		r.want, r.dip = 0, 1
		table.insert(r.heard, "jolt")
		if random() < 0.35 then r.up = not r.up end
	end
	if r.stuck > 0 then
		r.stuck -= dt
		if r.stuck <= 0 then
			r.want, r.dip = 1, 0.55
			table.insert(r.heard, "start")
		end
	end
	if r.at > TOP then r.up = false elseif r.at < BOTTOM then r.up = true end
	r.speed += (r.want - r.speed) * (1 - math.exp(-(if r.want > 0 then 2.2 else 14) * dt))
	r.at += (if r.up then 1 else -1) * r.speed * dt / FLOOR_TIME
	if ride.name(r) ~= before then table.insert(r.heard, "floor") end
	r.dip *= math.exp(-3.2 * dt)
	-- The lights flicker in steps, like a tube does.
	r.tick += dt
	r.nextFit -= dt
	if r.nextFit <= 0 then
		r.fit = 0.25 + random() * 0.7
		r.nextFit = 2.5 + random() * 7
	end
	if r.tick > 0.045 then
		r.tick = 0
		r.fit -= 0.045
		if r.fit > 0 then r.bad = if random() < 0.45 then 0.12 else 0.9 else r.bad = 0.94 + random() * 0.06 end
		r.power = 1 - r.dip * (0.35 + random() * 0.45)
	end
	r.shake = 0.05 * r.speed + r.dip * 0.9
end

-- The number over the doors as pixels, top row first, with two arrows chasing up or down. C: counter in the look file.
function ride.number(C: any, text: string, up: boolean, step: number): buffer
	local w, h = C.across, C.down
	local pixels = buffer.create(w * h * 4)
	local function put(x: number, y: number, c) -- y counts from below
		if x < 0 or y < 0 or x >= w or y >= h then return end
		buffer.writeu32(pixels, ((h - 1 - y) * w + x) * 4, 0xff000000 + math.round(c.b * 255) * 65536 + math.round(c.g * 255) * 256 + math.round(c.r * 255))
	end
	for y = 0, h - 1 do for x = 0, w - 1 do put(x, y, C.back[(x + y) % 2 + 1]) end end
	local left = 14 + (26 - (#text * 12 - 2)) // 2
	for i = 1, #text do
		for row, dots in C.letters[text:sub(i, i)] do
			for column = 0, 4 do
				if bit32.band(dots, bit32.rshift(16, column)) == 0 then continue end
				for dx = 0, 1 do for dy = 0, 1 do put(left + (i - 1) * 12 + column * 2 + dx, (7 - row) * 2 + dy, C.ink) end end
			end
		end
	end
	for r = 0, 1 do
		for i = 0, 3 do
			for k = -i, i do put(6 + k, r * 5 + 2 + (step + r) % 2 + (if up then 3 - i else i), C.arrows[(step + r) % 2 + 1]) end
		end
	end
	return pixels
end

return ride
