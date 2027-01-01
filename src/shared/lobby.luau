-- The lobby: the street once more, far away from where the fights are, for walking around as yourself.
-- Places are in metres on the street; AT is in studs.
return {
	map = "street",
	AT = Vector3.new(0, 0, 4000),
	spawn = { x = 3.6, z = 0, wide = 2.4, long = 8 },
	-- The three to fight, in front of the shops, looking at the road.
	people = {
		{ look = "reed", who = "easy", x = -2.6, z = 4.2, yaw = -math.pi / 2, colour = 0xf6a92f },
		{ look = "flint", who = "normal", x = -2.2, z = 0, yaw = -math.pi / 2, colour = 0x3faab0 },
		{ look = "slab", who = "hard", x = -2.6, z = -4.2, yaw = -math.pi / 2, colour = 0xe35339 },
	},
	reach = 9, -- studs: how near to ask someone for a fight
	askFor = 15, -- seconds to answer
}
