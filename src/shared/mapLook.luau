-- Made by tools/exportMap.mjs from the web game, don't edit by hand.
-- How the yard looks. Places and reach in metres, colours 0 to 1 as on a screen, angle in degrees from edge to edge.
-- The pictures in assets/map/ already hold all this light: the lamps are for fighters, guns and the plain pictures.
--   lamp    the floodlights over the mat as one lamp, the only one with shadows
--   lamps   the small ones. fire: flickers between flicker.from and flicker.to
--   fighters the light from everywhere as the fighters, hands and guns get it in Roblox, matched by eye
--   fill    light from everywhere, from above and below
--   cold    the cold edge on the fighters, from the dock; the yard itself ignores it
--   fog     density is the web game's (squared fog); from and to are the nearest straight fog
--   sky     colours by height above the horizon in degrees, for when the picture isn't there; moon is a direction
--   shafts  haze under the floodlights, for Beams that face the camera
--   pieces  the meshes in assets/map/. middle and size are where the mesh goes. clear: has see-through pixels.
--           Show one of fire1 to fire4 at a time, and crowd or crowdCheer. Cheer numbers are the web game's.
return {
	lamp = {
		at = { x = 1, y = 12, z = 0.8 },
		to = { x = 0, y = 0, z = 0 },
		colour = { r = 1, g = 0.784, b = 0.58 },
		strength = 165,
		reach = 28,
		angle = 112.3,
		soft = 0.25,
		shadows = true,
	},
	lamps = {
		{ at = { x = 11, y = 3.3, z = 0 }, colour = { r = 0.978, g = 0.906, b = 0.767 }, strength = 1.5, reach = 8, angle = 360, fire = false },
		{ at = { x = 11, y = 4.4, z = -6.9 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.7, reach = 11, angle = 360, fire = false },
		{ at = { x = -12.4, y = 4, z = -2.6 }, colour = { r = 0.485, g = 0.936, b = 0.955 }, strength = 1.35, reach = 9.5, angle = 360, fire = false },
		{ at = { x = -14.2, y = 4.6, z = -9.4 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1, reach = 9, angle = 360, fire = false },
		{ at = { x = -12.75, y = 1.5, z = -12.5 }, colour = { r = 1, g = 0.68, b = 0.381 }, strength = 1.6, reach = 7.5, angle = 360, fire = true },
		{ at = { x = -7, y = 6, z = -21 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.7, reach = 17, angle = 360, fire = false },
		{ at = { x = 6, y = 6, z = -22 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.5, reach = 16, angle = 360, fire = false },
		{ at = { x = 9.4, y = 11.4, z = -13 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.2, reach = 11, angle = 360, fire = false },
		{ at = { x = 11, y = 4.4, z = 6.9 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.7, reach = 11, angle = 360, fire = false },
		{ at = { x = -12.4, y = 4, z = 2.6 }, colour = { r = 0.485, g = 0.936, b = 0.955 }, strength = 1.35, reach = 9.5, angle = 360, fire = false },
		{ at = { x = -14.2, y = 4.6, z = 9.4 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1, reach = 9, angle = 360, fire = false },
		{ at = { x = -12.75, y = 1.5, z = 12.5 }, colour = { r = 1, g = 0.68, b = 0.381 }, strength = 1.6, reach = 7.5, angle = 360, fire = true },
		{ at = { x = -7, y = 6, z = 21 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.7, reach = 17, angle = 360, fire = false },
		{ at = { x = 6, y = 6, z = 22 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.5, reach = 16, angle = 360, fire = false },
		{ at = { x = 9.4, y = 11.4, z = 13 }, colour = { r = 1, g = 0.774, b = 0.485 }, strength = 1.2, reach = 11, angle = 360, fire = false },
		{ at = { x = -14.3, y = 6.4, z = 0 }, colour = { r = 0.485, g = 0.936, b = 0.955 }, strength = 0.9, reach = 9, angle = 360, fire = false },
	},
	flicker = { from = 0.85, to = 1.15, perSecond = 12 },
	fighters = { strength = 0.58, colour = { r = 0.95, g = 0.95, b = 1 } },
	fill = { above = { r = 0.522, g = 0.573, b = 0.8 }, below = { r = 0.416, g = 0.318, b = 0.282 }, strength = 3 },
	cold = { at = { x = -10, y = 7, z = 0 }, to = { x = 0, y = 0, z = 0 }, colour = { r = 0.498, g = 0.812, b = 0.839 }, strength = 2.6 },
	fog = { colour = { r = 0.2, g = 0.157, b = 0.227 }, density = 0.0135, from = 14, to = 108 },
	sky = {
		radius = 110,
		moon = { x = 0.409, y = 0.461, z = -0.788 },
		colours = {
			{ height = 0, colour = { r = 0.046, g = 0.033, b = 0.07 } },
			{ height = 11.3, colour = { r = 0.143, g = 0.093, b = 0.181 } },
			{ height = 22.5, colour = { r = 0.055, g = 0.046, b = 0.101 } },
			{ height = 33.8, colour = { r = 0.02, g = 0.016, b = 0.048 } },
			{ height = 45, colour = { r = 0.013, g = 0.011, b = 0.033 } },
			{ height = 67.5, colour = { r = 0.013, g = 0.01, b = 0.033 } },
			{ height = 89.6, colour = { r = 0.013, g = 0.01, b = 0.033 } },
		},
	},
	shafts = {
		{ from = { x = -1.75, y = 6.66, z = -1.75 }, to = { x = -1.75, y = 0.9, z = -1.75 }, widthFrom = 0.64, widthTo = 3.8 },
		{ from = { x = -1.75, y = 6.66, z = 1.75 }, to = { x = -1.75, y = 0.9, z = 1.75 }, widthFrom = 0.64, widthTo = 3.8 },
		{ from = { x = 1.75, y = 6.66, z = -1.75 }, to = { x = 1.75, y = 0.9, z = -1.75 }, widthFrom = 0.64, widthTo = 3.8 },
		{ from = { x = 1.75, y = 6.66, z = 1.75 }, to = { x = 1.75, y = 0.9, z = 1.75 }, widthFrom = 0.64, widthTo = 3.8 },
	},
	shaft = { colour = { r = 1, g = 0.865, b = 0.665 }, strength = 0.055 },
	fire = { frames = 4, perSecond = 11 },
	cheer = { rest = 0.12, fade = 0.7, down = 1, matchOver = 1, knockdown = 0.9, roundOver = 0.8, slam = 0.8, shieldBreak = 0.7, grab = 0.4 },
	gunLight = 0.72,
	pieces = {
		{ name = "ground", picture = "ground", clear = false, middle = { x = 0, y = 0, z = 0 }, size = { x = 30, y = 0, z = 30 } },
		{ name = "mud", picture = "mud", clear = false, middle = { x = -8, y = 0, z = 0 }, size = { x = 4, y = 0, z = 8 } },
		{ name = "mat", picture = "props", clear = false, middle = { x = 0, y = 0.0625, z = 0 }, size = { x = 8, y = 0.125, z = 8 } },
		{ name = "table", picture = "props", clear = false, middle = { x = 11, y = 0.4375, z = 0 }, size = { x = 6.5, y = 0.875, z = 1.125 } },
		{ name = "dock", picture = "props", clear = false, middle = { x = -13.095, y = 1.0625, z = 0 }, size = { x = 3.81, y = 2.125, z = 11.25 } },
		{ name = "barriers", picture = "props", clear = false, middle = { x = 2.75, y = 0.5, z = 0 }, size = { x = 2.5, y = 1, z = 19.125 } },
		{ name = "crates", picture = "props", clear = false, middle = { x = 3.5, y = 0.625, z = 0 }, size = { x = 19.75, y = 1.25, z = 23.75 } },
		{ name = "drums", picture = "props", clear = false, middle = { x = -12.75, y = 0.4688, z = 0 }, size = { x = 0.625, y = 0.9375, z = 25.625 } },
		{ name = "pillars", picture = "props", clear = false, middle = { x = 11, y = 3.75, z = 0 }, size = { x = 1.5, y = 7.5, z = 13.04 } },
		{ name = "van", picture = "props", clear = false, middle = { x = 7.25, y = 1.125, z = 8.6175 }, size = { x = 2, y = 2.25, z = 4.765 } },
		{ name = "container", picture = "props", clear = false, middle = { x = 7.25, y = 1.125, z = -8.6415 }, size = { x = 2.03, y = 2.25, z = 4.807 } },
		{ name = "warehouse", picture = "walls", clear = false, middle = { x = -13.3211, y = 4.35, z = 0 }, size = { x = 3.8579, y = 8.7, z = 32 } },
		{ name = "streetWall", picture = "walls", clear = false, middle = { x = 17, y = 3.8, z = 0 }, size = { x = 4.2, y = 7.6, z = 60 } },
		{ name = "fence", picture = "walls", clear = false, middle = { x = 0, y = 2.015, z = -15.125 }, size = { x = 30.09, y = 4.03, z = 0.25 } },
		{ name = "sheets", picture = "walls", clear = false, middle = { x = -0.03, y = 2.0775, z = 15.08 }, size = { x = 30.06, y = 4.355, z = 0.16 } },
		{ name = "flyover", picture = "far", clear = false, middle = { x = 14, y = 5.875, z = 0 }, size = { x = 10, y = 11.75, z = 60 } },
		{ name = "rig", picture = "far", clear = false, middle = { x = -2.9981, y = 7.0187, z = 0 }, size = { x = 24.0135, y = 3.1894, z = 16.4283 } },
		{ name = "city", picture = "far", clear = false, middle = { x = 0, y = 9, z = 0 }, size = { x = 80, y = 18, z = 78 } },
		{ name = "fire1", picture = "marks", clear = true, middle = { x = -12.75, y = 1.3225, z = 0 }, size = { x = 0.6, y = 1.05, z = 25.6 }, frame = 1 },
		{ name = "fire2", picture = "marks", clear = true, middle = { x = -12.75, y = 1.3225, z = 0 }, size = { x = 0.6, y = 1.05, z = 25.6 }, frame = 2 },
		{ name = "fire3", picture = "marks", clear = true, middle = { x = -12.75, y = 1.3225, z = 0 }, size = { x = 0.6, y = 1.05, z = 25.6 }, frame = 3 },
		{ name = "fire4", picture = "marks", clear = true, middle = { x = -12.75, y = 1.3225, z = 0 }, size = { x = 0.6, y = 1.05, z = 25.6 }, frame = 4 },
		{ name = "neonSign", picture = "marks", clear = true, middle = { x = -13.165, y = 5.71, z = -0.025 }, size = { x = 3.35, y = 3.42, z = 5.25 } },
		{ name = "fenceWire", picture = "marks", clear = true, middle = { x = 0, y = 2.615, z = -15.015 }, size = { x = 30, y = 3.73, z = 0.09 } },
		{ name = "sheetsWire", picture = "marks", clear = true, middle = { x = 0, y = 2.4, z = 15.054 }, size = { x = 30, y = 3.7, z = 0.132 } },
		{ name = "crowd", picture = "crowd", clear = true, middle = { x = 0.5813, y = 3.18, z = -0.3072 }, size = { x = 31.2375, y = 6.36, z = 34.268 } },
		{
			name = "crowdCheer",
			picture = "crowd",
			clear = true,
			middle = { x = 0.5813, y = 3.2425, z = -0.3072 },
			size = { x = 31.2375, y = 6.485, z = 34.268 },
		},
		{ name = "sky", picture = "sky", clear = false, middle = { x = 0, y = 48.1067, z = 0 }, size = { x = 218.2652, y = 123.7867, z = 218.2652 } },
	},
}
