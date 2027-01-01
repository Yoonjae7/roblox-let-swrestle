-- Made by tools/exportSounds.mjs from the web game, don't edit by hand. Ids go in with:   node tools/soundIds.mjs guns=123 body=456 world=789
-- sheets: the long files to upload. hash: changes when the sheet does, then it has to be uploaded again.
-- files: where each recording is, in seconds of its sheet, with its versions. Play any of them, never the same twice in a row.
-- events: what is heard when something happens, see soundPick. own: when you do it. theirs: when the other fighter does; missing means the same.
--   volume  1 is as recorded, then everything times `master`. pitch: playback speed. vary: pitch goes this much up or down by chance.
--   volume or pitch as a table follows the event's own number (`by`, or `missing` without one): min(most, base + each * min(limit, number)) * times.
--   over, under   only when that number is higher, lower than this. dry: not when you stand in mud.
--   delay   seconds later, and up to `more` on top by chance. echo: how much of it goes into the echo. choke: a new one fades the last one out.
--   fades   quieter with distance: times 1 / (1 + perMetre * metres). keep: this part never fades.
--   side    1: heard from where it happens. pan: always this much to the right.
-- silent: events that make no sound in the web game either.
-- inspect, holster: moments from 0 to 1 of looking a gun over and of putting it away (back: while it comes out again).
-- lift, places: the elevator's own sounds, and the echo of each map. clicks: for menus. part: how any single part of a gun is played.
return {
	master = 0.875,
	perMetre = 0.06,
	volumeVary = 0.1,
	sheets = {
		guns = { file = "assets/sounds/sheets/guns.ogg", seconds = 78.48, hash = "0c5a5c9a1be1fddf", id = "92518566197462" },
		body = { file = "assets/sounds/sheets/body.ogg", seconds = 59.01, hash = "5edd0df3ce21f6c3", id = "118205790989364" },
		world = { file = "assets/sounds/sheets/world.ogg", seconds = 28.45, hash = "97cfdfbc263ff654", id = "83797612212850" },
	},
	files = {
		["pistol.catch"] = { { sheet = "guns", from = 0.5, seconds = 0.396 }, { sheet = "guns", from = 1.3, seconds = 0.199 } },
		["pistol.dryFire"] = { { sheet = "guns", from = 1.9, seconds = 0.115 } },
		["pistol.magDrop"] = {
			{ sheet = "guns", from = 2.42, seconds = 0.437 },
			{ sheet = "guns", from = 3.26, seconds = 0.437 },
			{ sheet = "guns", from = 4.1, seconds = 0.437 },
		},
		["pistol.magIn"] = { { sheet = "guns", from = 4.94, seconds = 0.448 } },
		["pistol.magOut"] = { { sheet = "guns", from = 5.79, seconds = 0.235 } },
		["pistol.modeSwitch"] = { { sheet = "guns", from = 6.43, seconds = 0.105 }, { sheet = "guns", from = 6.94, seconds = 0.1 } },
		["pistol.shellDrop"] = {
			{ sheet = "guns", from = 7.44, seconds = 0.23 },
			{ sheet = "guns", from = 8.08, seconds = 0.241 },
			{ sheet = "guns", from = 8.73, seconds = 0.239 },
			{ sheet = "guns", from = 9.37, seconds = 0.213 },
		},
		["pistol.shot"] = {
			{ sheet = "guns", from = 9.99, seconds = 0.624 },
			{ sheet = "guns", from = 11.02, seconds = 0.624 },
			{ sheet = "guns", from = 12.05, seconds = 0.624 },
			{ sheet = "guns", from = 13.08, seconds = 0.624 },
		},
		["pistol.slideBack"] = { { sheet = "guns", from = 14.11, seconds = 0.153 } },
		["pistol.slideForward"] = { { sheet = "guns", from = 14.67, seconds = 0.369 } },
		["pistol.spin"] = { { sheet = "guns", from = 15.44, seconds = 1.25 } },
		["rifle.dryFire"] = { { sheet = "guns", from = 17.09, seconds = 0.122 } },
		["rifle.magDrop"] = {
			{ sheet = "guns", from = 17.62, seconds = 0.562 },
			{ sheet = "guns", from = 18.59, seconds = 0.562 },
			{ sheet = "guns", from = 19.56, seconds = 0.562 },
		},
		["rifle.magGuide"] = { { sheet = "guns", from = 20.53, seconds = 0.149 } },
		["rifle.magIn"] = { { sheet = "guns", from = 21.08, seconds = 0.5 } },
		["rifle.magOut"] = { { sheet = "guns", from = 21.98, seconds = 0.475 } },
		["rifle.magRap"] = { { sheet = "guns", from = 22.86, seconds = 0.384 }, { sheet = "guns", from = 23.65, seconds = 0.384 } },
		["rifle.modeSwitch"] = { { sheet = "guns", from = 24.44, seconds = 0.105 }, { sheet = "guns", from = 24.95, seconds = 0.1 } },
		["rifle.palmHit"] = { { sheet = "guns", from = 25.45, seconds = 0.396 } },
		["rifle.shellDrop"] = {
			{ sheet = "guns", from = 26.25, seconds = 0.25 },
			{ sheet = "guns", from = 26.9, seconds = 0.261 },
			{ sheet = "guns", from = 27.57, seconds = 0.256 },
			{ sheet = "guns", from = 28.23, seconds = 0.219 },
		},
		["rifle.shot"] = {
			{ sheet = "guns", from = 28.85, seconds = 0.889 },
			{ sheet = "guns", from = 30.14, seconds = 0.889 },
			{ sheet = "guns", from = 31.43, seconds = 0.889 },
			{ sheet = "guns", from = 32.72, seconds = 0.889 },
		},
		["rifle.slideBack"] = { { sheet = "guns", from = 34.01, seconds = 0.497 } },
		["rifle.slideForward"] = { { sheet = "guns", from = 34.91, seconds = 0.454 } },
		["smg.catch"] = { { sheet = "guns", from = 35.77, seconds = 0.396 }, { sheet = "guns", from = 36.57, seconds = 0.199 } },
		["smg.dryFire"] = { { sheet = "guns", from = 37.17, seconds = 0.105 } },
		["smg.magDrop"] = {
			{ sheet = "guns", from = 37.68, seconds = 0.478 },
			{ sheet = "guns", from = 38.56, seconds = 0.478 },
			{ sheet = "guns", from = 39.44, seconds = 0.478 },
		},
		["smg.magIn"] = { { sheet = "guns", from = 40.32, seconds = 0.432 } },
		["smg.magOut"] = { { sheet = "guns", from = 41.16, seconds = 0.181 } },
		["smg.modeSwitch"] = { { sheet = "guns", from = 41.75, seconds = 0.105 }, { sheet = "guns", from = 42.26, seconds = 0.1 } },
		["smg.shellDrop"] = {
			{ sheet = "guns", from = 42.76, seconds = 0.235 },
			{ sheet = "guns", from = 43.4, seconds = 0.245 },
			{ sheet = "guns", from = 44.05, seconds = 0.243 },
			{ sheet = "guns", from = 44.7, seconds = 0.214 },
		},
		["smg.shot"] = {
			{ sheet = "guns", from = 45.32, seconds = 0.404 },
			{ sheet = "guns", from = 46.13, seconds = 0.404 },
			{ sheet = "guns", from = 46.94, seconds = 0.404 },
			{ sheet = "guns", from = 47.75, seconds = 0.404 },
		},
		["smg.slideBack"] = { { sheet = "guns", from = 48.56, seconds = 0.135 } },
		["smg.slideForward"] = { { sheet = "guns", from = 49.1, seconds = 0.388 } },
		["sniper.boltLift"] = { { sheet = "guns", from = 49.89, seconds = 0.467 } },
		["sniper.boltLock"] = { { sheet = "guns", from = 50.76, seconds = 0.534 } },
		["sniper.boltPull"] = { { sheet = "guns", from = 51.7, seconds = 0.189 } },
		["sniper.boltPush"] = { { sheet = "guns", from = 52.29, seconds = 0.539 } },
		["sniper.boltStop"] = { { sheet = "guns", from = 53.23, seconds = 0.453 } },
		["sniper.dryFire"] = { { sheet = "guns", from = 54.09, seconds = 0.384 } },
		["sniper.magDrop"] = {
			{ sheet = "guns", from = 54.88, seconds = 0.613 },
			{ sheet = "guns", from = 55.9, seconds = 0.613 },
			{ sheet = "guns", from = 56.92, seconds = 0.613 },
		},
		["sniper.magIn"] = { { sheet = "guns", from = 57.94, seconds = 0.53 } },
		["sniper.magOut"] = { { sheet = "guns", from = 58.87, seconds = 0.51 } },
		["sniper.modeSwitch"] = { { sheet = "guns", from = 59.78, seconds = 0.105 }, { sheet = "guns", from = 60.29, seconds = 0.1 } },
		["sniper.palmGrip"] = { { sheet = "guns", from = 60.79, seconds = 0.396 } },
		["sniper.roundIn"] = { { sheet = "guns", from = 61.59, seconds = 0.386 } },
		["sniper.roundOut"] = { { sheet = "guns", from = 62.38, seconds = 0.207 } },
		["sniper.shellDrop"] = {
			{ sheet = "guns", from = 62.99, seconds = 0.46 },
			{ sheet = "guns", from = 63.85, seconds = 0.456 },
			{ sheet = "guns", from = 64.71, seconds = 0.522 },
		},
		["sniper.shellOut"] = { { sheet = "guns", from = 65.64, seconds = 0.454 } },
		["sniper.shot"] = {
			{ sheet = "guns", from = 66.5, seconds = 1.393 },
			{ sheet = "guns", from = 68.3, seconds = 1.393 },
			{ sheet = "guns", from = 70.1, seconds = 1.393 },
			{ sheet = "guns", from = 71.9, seconds = 1.393 },
		},
		["sniper.slideBack"] = { { sheet = "guns", from = 73.7, seconds = 0.297 } },
		["sniper.slideForward"] = { { sheet = "guns", from = 74.4, seconds = 0.534 } },
		["sniper.slingOff"] = { { sheet = "guns", from = 75.34, seconds = 0.6 } },
		["sniper.slingSettle"] = { { sheet = "guns", from = 76.34, seconds = 0.634 } },
		["sniper.slingUp"] = { { sheet = "guns", from = 77.38, seconds = 0.7 } },
		blocked = {
			{ sheet = "body", from = 0.5, seconds = 0.81 },
			{ sheet = "body", from = 1.71, seconds = 0.773 },
			{ sheet = "body", from = 2.89, seconds = 0.465 },
		},
		bodyHit = {
			{ sheet = "body", from = 3.76, seconds = 0.931 },
			{ sheet = "body", from = 5.1, seconds = 0.784 },
			{ sheet = "body", from = 6.29, seconds = 0.994 },
			{ sheet = "body", from = 7.69, seconds = 0.939 },
			{ sheet = "body", from = 9.03, seconds = 0.695 },
		},
		boneBreak = {
			{ sheet = "body", from = 10.13, seconds = 1.06 },
			{ sheet = "body", from = 11.59, seconds = 1.04 },
			{ sheet = "body", from = 13.04, seconds = 0.994 },
		},
		cloth = {
			{ sheet = "body", from = 14.44, seconds = 0.28 },
			{ sheet = "body", from = 15.12, seconds = 0.22 },
			{ sheet = "body", from = 15.74, seconds = 0.25 },
			{ sheet = "body", from = 16.39, seconds = 0.23 },
		},
		creak = {
			{ sheet = "body", from = 17.02, seconds = 0.345 },
			{ sheet = "body", from = 17.77, seconds = 0.415 },
			{ sheet = "body", from = 18.59, seconds = 0.385 },
			{ sheet = "body", from = 19.38, seconds = 0.35 },
		},
		down = { { sheet = "body", from = 20.13, seconds = 0.823 }, { sheet = "body", from = 21.36, seconds = 0.762 } },
		floorSlap = {
			{ sheet = "body", from = 22.53, seconds = 0.784 },
			{ sheet = "body", from = 23.72, seconds = 0.784 },
			{ sheet = "body", from = 24.91, seconds = 0.784 },
		},
		grab = {
			{ sheet = "body", from = 26.1, seconds = 0.773 },
			{ sheet = "body", from = 27.28, seconds = 0.539 },
			{ sheet = "body", from = 28.22, seconds = 0.396 },
		},
		headshot = {
			{ sheet = "body", from = 29.02, seconds = 0.478 },
			{ sheet = "body", from = 29.9, seconds = 0.478 },
			{ sheet = "body", from = 30.78, seconds = 0.478 },
		},
		lastBreath = { { sheet = "body", from = 31.66, seconds = 0.95 } },
		punchHit = {
			{ sheet = "body", from = 33.01, seconds = 0.931 },
			{ sheet = "body", from = 34.35, seconds = 0.786 },
			{ sheet = "body", from = 35.54, seconds = 0.784 },
			{ sheet = "body", from = 36.73, seconds = 0.695 },
			{ sheet = "body", from = 37.83, seconds = 0.994 },
		},
		shieldBreak = { { sheet = "body", from = 39.23, seconds = 1.9 }, { sheet = "body", from = 41.53, seconds = 1.9 }, { sheet = "body", from = 43.83, seconds = 1.9 } },
		shieldHit = {
			{ sheet = "body", from = 46.13, seconds = 0.382 },
			{ sheet = "body", from = 46.92, seconds = 0.382 },
			{ sheet = "body", from = 47.71, seconds = 0.382 },
			{ sheet = "body", from = 48.5, seconds = 0.382 },
			{ sheet = "body", from = 49.29, seconds = 0.382 },
		},
		slam = {
			{ sheet = "body", from = 50.08, seconds = 1.041 },
			{ sheet = "body", from = 51.53, seconds = 0.932 },
			{ sheet = "body", from = 52.87, seconds = 0.999 },
		},
		squeeze = {
			{ sheet = "body", from = 54.27, seconds = 0.43 },
			{ sheet = "body", from = 55.1, seconds = 0.42 },
			{ sheet = "body", from = 55.92, seconds = 0.3 },
		},
		swing = {
			{ sheet = "body", from = 56.62, seconds = 0.232 },
			{ sheet = "body", from = 57.26, seconds = 0.22 },
			{ sheet = "body", from = 57.89, seconds = 0.156 },
			{ sheet = "body", from = 58.45, seconds = 0.156 },
		},
		ammoBox = { { sheet = "world", from = 0.5, seconds = 1.076 } },
		gunLand = {
			{ sheet = "world", from = 1.98, seconds = 0.53 },
			{ sheet = "world", from = 2.92, seconds = 0.544 },
			{ sheet = "world", from = 3.87, seconds = 0.558 },
		},
		impactHard = {
			{ sheet = "world", from = 4.83, seconds = 0.48 },
			{ sheet = "world", from = 5.72, seconds = 0.31 },
			{ sheet = "world", from = 6.44, seconds = 0.382 },
			{ sheet = "world", from = 7.23, seconds = 0.329 },
		},
		impactMetal = {
			{ sheet = "world", from = 7.96, seconds = 0.313 },
			{ sheet = "world", from = 8.68, seconds = 0.536 },
			{ sheet = "world", from = 9.62, seconds = 0.353 },
			{ sheet = "world", from = 10.38, seconds = 0.546 },
		},
		impactSoft = {
			{ sheet = "world", from = 11.33, seconds = 0.3 },
			{ sheet = "world", from = 12.03, seconds = 0.396 },
			{ sheet = "world", from = 12.83, seconds = 0.382 },
			{ sheet = "world", from = 13.62, seconds = 0.281 },
		},
		land = {
			{ sheet = "world", from = 14.31, seconds = 0.671 },
			{ sheet = "world", from = 15.39, seconds = 0.618 },
			{ sheet = "world", from = 16.41, seconds = 0.539 },
		},
		slide = { { sheet = "world", from = 17.35, seconds = 0.8 } },
		stepHard = {
			{ sheet = "world", from = 18.55, seconds = 0.539 },
			{ sheet = "world", from = 19.49, seconds = 0.539 },
			{ sheet = "world", from = 20.43, seconds = 0.539 },
			{ sheet = "world", from = 21.37, seconds = 0.539 },
			{ sheet = "world", from = 22.31, seconds = 0.539 },
			{ sheet = "world", from = 23.25, seconds = 0.539 },
		},
		stepMud = {
			{ sheet = "world", from = 24.19, seconds = 0.651 },
			{ sheet = "world", from = 25.25, seconds = 0.659 },
			{ sheet = "world", from = 26.31, seconds = 0.773 },
			{ sheet = "world", from = 27.49, seconds = 0.552 },
		},
	},
	events = {
		impactHard = { own = { { sound = "impactHard", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.25, fades = true, side = 1 } } },
		impactMetal = { own = { { sound = "impactMetal", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.25, fades = true, side = 1 } } },
		impactSoft = { own = { { sound = "impactSoft", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.25, fades = true, side = 1 } } },
		shieldHit = { own = { { sound = "shieldHit", volume = 0.8, pitch = 1, vary = 0.06, fades = false, side = 1 } } },
		shieldBreak = { own = { { sound = "shieldBreak", volume = 1.25, pitch = 1, vary = 0.03, echo = 0.3, fades = false, side = 0.5 } } },
		bodyHit = { own = { { sound = "bodyHit", volume = 0.95, pitch = 1, vary = 0.08, fades = false, side = 1 } } },
		headshot = { own = { { sound = "headshot", volume = 0.95, pitch = 1, vary = 0.08, fades = false, side = 1 } } },
		down = { own = { { sound = "down", volume = 1, pitch = 1, vary = 0.04, echo = 0.2, delay = 0.38, fades = false, side = 1 } } },
		jab = {
			by = "power",
			own = { { sound = "swing", volume = { base = 0.45, each = 0.225 }, pitch = 1.15, vary = 0.08, fades = false } },
			theirs = { { sound = "swing", volume = { base = 0.32, each = 0.16 }, pitch = 1.15, vary = 0.08, fades = false } },
		},
		cross = {
			by = "power",
			own = { { sound = "swing", volume = { base = 0.45, each = 0.225 }, pitch = 1.05, vary = 0.08, fades = false } },
			theirs = { { sound = "swing", volume = { base = 0.32, each = 0.16 }, pitch = 1.05, vary = 0.08, fades = false } },
		},
		hook = {
			by = "power",
			own = { { sound = "swing", volume = { base = 0.45, each = 0.225 }, pitch = 0.95, vary = 0.08, fades = false } },
			theirs = { { sound = "swing", volume = { base = 0.32, each = 0.16 }, pitch = 0.95, vary = 0.08, fades = false } },
		},
		fistOnShield = {
			by = "weight",
			missing = 0.7,
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, fades = false, side = 1, over = 0.95 },
				{
					sound = "punchHit",
					volume = { base = 0.5, each = 0.35, limit = 1.6 },
					pitch = { base = 1.14, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
					side = 1,
				},
				{ sound = "shieldHit", volume = 0.4, pitch = 1, vary = 0.06, fades = false, side = 1 },
			},
		},
		fistOnShieldBody = {
			by = "weight",
			missing = 0.7,
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, fades = false, side = 1, over = 0.95 },
				{
					sound = "punchHit",
					volume = { base = 0.5, each = 0.35, limit = 1.6 },
					pitch = { base = 1.06, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
					side = 1,
				},
				{ sound = "shieldHit", volume = 0.4, pitch = 1, vary = 0.06, fades = false, side = 1 },
			},
		},
		fistBreaksShield = {
			by = "weight",
			missing = 0.7,
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, fades = false, side = 1, over = 0.95 },
				{
					sound = "punchHit",
					volume = { base = 0.5, each = 0.35, limit = 1.6 },
					pitch = { base = 1.14, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
					side = 1,
				},
				{ sound = "shieldBreak", volume = 1.25, pitch = 1, vary = 0.03, echo = 0.3, fades = false, side = 0.5 },
			},
		},
		fistBreaksShieldBody = {
			by = "weight",
			missing = 0.7,
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, fades = false, side = 1, over = 0.95 },
				{
					sound = "punchHit",
					volume = { base = 0.5, each = 0.35, limit = 1.6 },
					pitch = { base = 1.06, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
					side = 1,
				},
				{ sound = "shieldBreak", volume = 1.25, pitch = 1, vary = 0.03, echo = 0.3, fades = false, side = 0.5 },
			},
		},
		fistOnHealth = {
			by = "weight",
			missing = 0.7,
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, fades = false, side = 1, over = 0.95 },
				{
					sound = "punchHit",
					volume = { base = 0.7, each = 0.35, limit = 1.6 },
					pitch = { base = 1.14, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
					side = 1,
				},
			},
		},
		fistOnHealthBody = {
			by = "weight",
			missing = 0.7,
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, fades = false, side = 1, over = 0.95 },
				{
					sound = "punchHit",
					volume = { base = 0.7, each = 0.35, limit = 1.6 },
					pitch = { base = 1.06, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
					side = 1,
				},
			},
		},
		slam = { own = { { sound = "slam", volume = 1.1, pitch = 1, vary = 0.04, echo = 0.2, fades = false } } },
		slamMud = { own = { { sound = "slam", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.2, fades = false } } },
		slamHigh = { own = { { sound = "slam", volume = 1.375, pitch = 1, vary = 0.04, echo = 0.2, fades = false } } },
		slamHighMud = { own = { { sound = "slam", volume = 1, pitch = 1, vary = 0.04, echo = 0.2, fades = false } } },
		gunLand = { own = { { sound = "gunLand", volume = 0.9, pitch = 1, vary = 0.08, echo = 0.12, fades = true, side = 1 } } },
		gunBounce = { own = { { sound = "gunLand", volume = 0.4, pitch = 1, vary = 0.08, echo = 0.12, fades = true, side = 1 } } },
		squeezeArm = {
			by = "strain",
			own = {
				{ sound = "creak", volume = { base = 0.35, each = 0.75 }, pitch = 1, vary = 0.1, fades = false },
				{ sound = "floorSlap", volume = { base = 0.3, each = 0.5 }, pitch = 1, vary = 0.08, echo = 0.08, fades = false, over = 0.14 },
				{ sound = "squeeze", volume = 0.6, pitch = 1, vary = 0.08, fades = false },
			},
		},
		squeezeNeck = {
			by = "strain",
			own = {
				{ sound = "floorSlap", volume = { base = 0.3, each = 0.5 }, pitch = 1, vary = 0.08, echo = 0.08, fades = false, over = 0.14, under = 0.85 },
				{ sound = "squeeze", volume = 0.6, pitch = 1, vary = 0.08, fades = false },
			},
		},
		breakArm = { own = { { sound = "boneBreak", volume = 1.25, pitch = 1, vary = 0.04, echo = 0.18, fades = false } } },
		breakOut = { own = { { sound = "lastBreath", volume = 0.8, pitch = 1, vary = 0.04, fades = false } } },
		stepHard = {
			by = "speed",
			own = { { sound = "stepHard", volume = { base = 0.4, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepHard", volume = { base = 0.45, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.1, fades = true, side = 1 } },
		},
		stepConcrete = {
			by = "speed",
			own = { { sound = "stepHard", volume = { base = 0.4, each = 0.07, most = 1, times = 1.1 }, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepHard", volume = { base = 0.45, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.1, fades = true, side = 1 } },
		},
		stepMud = {
			by = "speed",
			own = { { sound = "stepMud", volume = { base = 0.4, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepMud", volume = { base = 0.45, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.1, fades = true, side = 1 } },
		},
		stepQuiet = {
			own = { { sound = "stepHard", volume = 0.25, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepHard", volume = 0.12, pitch = 1, vary = 0.08, echo = 0.1, fades = true, side = 1 } },
		},
		stepQuietConcrete = {
			own = { { sound = "stepHard", volume = 0.275, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepHard", volume = 0.12, pitch = 1, vary = 0.08, echo = 0.1, fades = true, side = 1 } },
		},
		stepQuietMud = {
			own = { { sound = "stepMud", volume = 0.25, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepMud", volume = 0.12, pitch = 1, vary = 0.08, echo = 0.1, fades = true, side = 1 } },
		},
		land = {
			by = "impact",
			own = { { sound = "land", volume = { base = 0.25, each = 0.11, most = 1.1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = false } },
			theirs = { { sound = "land", volume = { base = 0.25, each = 0.1, most = 1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		landMud = {
			by = "impact",
			own = { { sound = "stepMud", volume = { base = 0.25, each = 0.11, most = 1.1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = false } },
			theirs = { { sound = "stepMud", volume = { base = 0.25, each = 0.1, most = 1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		bellyFlop = { own = { { sound = "slam", volume = 0.6, pitch = 1, vary = 0.06, echo = 0.1, fades = false } } },
		blocked = { own = { { sound = "blocked", volume = 0.9, pitch = 1, vary = 0.08, fades = false, side = 1 } } },
		brokeOut = {
			own = {
				{ sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false },
				{ sound = "blocked", volume = 0.8, pitch = 1, vary = 0.08, fades = false },
			},
		},
		caught = {
			own = {
				{ sound = "floorSlap", volume = 0.6, pitch = 1.15, vary = 0.08, fades = false },
				{ sound = "grab", volume = 0.8, pitch = 1, vary = 0.08, fades = false },
			},
		},
		clinch = {
			own = {
				{ sound = "floorSlap", volume = 0.35, pitch = 0.9, vary = 0.1, fades = false },
				{ sound = "grab", volume = 0.9, pitch = 1, vary = 0.08, fades = false },
			},
		},
		counter = { own = { { sound = "bodyHit", volume = 0.6, pitch = 0.75, vary = 0.04, echo = 0.1, fades = false, side = 1 } } },
		draw = {
			own = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		escape = {
			own = { { sound = "cloth", volume = 1.5, pitch = 1, vary = 0.04, fades = false }, { sound = "grab", volume = 0.7, pitch = 1, vary = 0.1, fades = false } },
		},
		evade = { own = { { sound = "swing", volume = 0.5, pitch = 1.25, vary = 0.05, fades = false } } },
		forcedIt = {
			own = { { sound = "cloth", volume = 1.6, pitch = 1, vary = 0.04, fades = false }, { sound = "grab", volume = 1, pitch = 1, vary = 0.06, fades = false } },
		},
		grab = { own = { { sound = "grab", volume = 0.9, pitch = 1, vary = 0.04, fades = false } } },
		headlock = {
			own = {
				{ sound = "floorSlap", volume = 0.35, pitch = 0.9, vary = 0.1, fades = false },
				{ sound = "grab", volume = 0.9, pitch = 1, vary = 0.08, fades = false },
			},
		},
		holdStart = { own = { { sound = "grab", volume = 0.8, pitch = 1, vary = 0.04, fades = false } } },
		holster = {
			own = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		kept = { own = { { sound = "blocked", volume = 0.9, pitch = 1, vary = 0.08, fades = false } } },
		kick = {
			own = {
				{ sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = false },
				{ sound = "swing", volume = 0.65, pitch = 0.8, vary = 0.08, fades = false },
			},
			theirs = {
				{ sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = false },
				{ sound = "swing", volume = 0.45, pitch = 0.8, vary = 0.08, fades = false },
			},
		},
		kneeBlock = {
			own = {
				{ sound = "cloth", volume = 1.3, pitch = 1, vary = 0.04, fades = false },
				{ sound = "blocked", volume = 0.9, pitch = 1, vary = 0.08, fades = false },
			},
		},
		knockdown = { own = { { sound = "down", volume = 0.9, pitch = 1, vary = 0.04, echo = 0.2, delay = 0.3, fades = false, side = 1 } } },
		leap = {
			own = {
				{ sound = "cloth", volume = 1.5, pitch = 1, vary = 0.04, fades = false },
				{ sound = "swing", volume = 0.8, pitch = 1, vary = 0.05, fades = false },
			},
		},
		letGo = { own = { { sound = "cloth", volume = 1.2, pitch = 1, vary = 0.04, fades = false } } },
		lostPosition = { own = { { sound = "slam", volume = 0.5, pitch = 1, vary = 0.1, fades = false } } },
		madeRoom = {
			own = { { sound = "cloth", volume = 1.6, pitch = 1, vary = 0.04, fades = false }, { sound = "grab", volume = 0.6, pitch = 1, vary = 0.1, fades = false } },
		},
		moveUp = { own = { { sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false } } },
		parry = {
			own = {
				{ sound = "blocked", volume = 1, pitch = 1.3, vary = 0.04, fades = false, side = 1 },
				{ sound = "floorSlap", volume = 0.45, pitch = 1.2, vary = 0.04, fades = false, side = 1 },
			},
		},
		pickUpAmmo = {
			own = { { sound = "ammoBox", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "ammoBox", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		position = { own = { { sound = "grab", volume = 0.45, pitch = 1, vary = 0.08, fades = false } } },
		reach = { own = { { sound = "cloth", volume = 1.1, pitch = 1, vary = 0.1, fades = false } } },
		reversal = {
			own = {
				{ sound = "grab", volume = 1, pitch = 1, vary = 0.06, fades = false },
				{ sound = "cloth", volume = 1.7, pitch = 1, vary = 0.04, delay = 0.12, fades = false },
			},
		},
		roll = { own = { { sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false } } },
		shoot = { own = { { sound = "swing", volume = 0.6, pitch = 1, vary = 0.05, fades = false } } },
		slide = {
			own = { { sound = "slide", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "slide", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		slip = { own = { { sound = "cloth", volume = 1.2, pitch = 1, vary = 0.1, fades = false } } },
		special = { own = { { sound = "cloth", volume = 1.5, pitch = 0.9, vary = 0.08, fades = false } } },
		sprawl = { own = { { sound = "slam", volume = 0.45, pitch = 1, vary = 0.1, fades = false } } },
		stuffed = {
			own = {
				{ sound = "cloth", volume = 1.3, pitch = 1, vary = 0.04, fades = false },
				{ sound = "blocked", volume = 0.9, pitch = 1, vary = 0.08, fades = false },
			},
		},
		stunned = { own = { { sound = "punchHit", volume = 0.8, pitch = 0.65, vary = 0.04, echo = 0.25, fades = false, side = 1 } } },
		suplex = {
			own = {
				{ sound = "grab", volume = 1, pitch = 1, vary = 0.04, fades = false },
				{ sound = "cloth", volume = 1.8, pitch = 1, vary = 0.04, delay = 0.4, fades = false },
				{ sound = "swing", volume = 1, pitch = 1, vary = 0.04, delay = 0.95, fades = false },
			},
		},
		swap = {
			own = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		tackle = { own = { { sound = "swing", volume = 0.6, pitch = 1, vary = 0.05, fades = false } } },
		talkBump = {
			own = {
				{ sound = "cloth", volume = 1.6, pitch = 1, vary = 0.04, fades = false },
				{ sound = "blocked", volume = 0.45, pitch = 0.85, vary = 0.04, fades = false },
			},
		},
		throw = {
			own = {
				{ sound = "grab", volume = 1, pitch = 1, vary = 0.04, fades = false },
				{ sound = "cloth", volume = 1.8, pitch = 1, vary = 0.04, delay = 0.3, fades = false },
				{ sound = "swing", volume = 1, pitch = 1, vary = 0.04, delay = 0.72, fades = false },
			},
		},
		throwBlocked = {
			own = {
				{ sound = "cloth", volume = 1.3, pitch = 1, vary = 0.04, fades = false },
				{ sound = "blocked", volume = 0.9, pitch = 1, vary = 0.08, fades = false },
			},
		},
		throwGun = { own = { { sound = "cloth", volume = 1.6, pitch = 1, vary = 0.04, fades = false } } },
		throwLoad = { own = { { sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false } } },
		thrownOff = { own = { { sound = "slam", volume = 0.5, pitch = 1, vary = 0.1, fades = false } } },
		wrench = {
			own = {
				{ sound = "cloth", volume = 1.6, pitch = 1, vary = 0.04, fades = false },
				{ sound = "creak", volume = 1.1, pitch = 1, vary = 0.05, fades = false },
			},
		},
		["pistol.shot"] = {
			own = {
				{ sound = "pistol.shellDrop", volume = 0.4, pitch = 1, vary = 0.1, echo = 0.05, delay = 0.5, fades = false, pan = 0.35, more = 0.15, dry = true },
				{ sound = "pistol.shot", volume = 1.1, pitch = 1, vary = 0.04, echo = 0.42, choke = true, fades = false },
			},
			theirs = { { sound = "pistol.shot", volume = 1, pitch = 1, vary = 0.04, echo = 0.5, choke = true, fades = true, keep = 0.35, side = 1 } },
		},
		["pistol.dryFire"] = {
			own = { { sound = "pistol.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["pistol.magOut"] = {
			own = {
				{ sound = "pistol.magDrop", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.42, fades = false },
				{ sound = "pistol.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false },
			},
			theirs = { { sound = "pistol.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["pistol.magIn"] = {
			own = { { sound = "pistol.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["pistol.slideBack"] = {
			own = { { sound = "pistol.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["pistol.slideForward"] = {
			own = { { sound = "pistol.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["pistol.modeSwitch"] = {
			own = { { sound = "pistol.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["pistol.pickUpGun"] = {
			own = {
				{ sound = "pistol.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.05, fades = false },
				{ sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false },
			},
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		["smg.shot"] = {
			own = {
				{ sound = "smg.shellDrop", volume = 0.4, pitch = 1, vary = 0.1, echo = 0.05, delay = 0.5, fades = false, pan = 0.35, more = 0.15, dry = true },
				{ sound = "smg.shot", volume = 1.1, pitch = 1, vary = 0.04, echo = 0.42, choke = true, fades = false },
			},
			theirs = { { sound = "smg.shot", volume = 1, pitch = 1, vary = 0.04, echo = 0.5, choke = true, fades = true, keep = 0.35, side = 1 } },
		},
		["smg.dryFire"] = {
			own = { { sound = "smg.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "smg.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["smg.magOut"] = {
			own = {
				{ sound = "smg.magDrop", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.42, fades = false },
				{ sound = "smg.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false },
			},
			theirs = { { sound = "smg.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["smg.magIn"] = {
			own = { { sound = "smg.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "smg.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["smg.slideBack"] = {
			own = { { sound = "smg.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "smg.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["smg.slideForward"] = {
			own = { { sound = "smg.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "smg.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["smg.modeSwitch"] = {
			own = { { sound = "smg.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "smg.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["smg.pickUpGun"] = {
			own = {
				{ sound = "smg.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.05, fades = false },
				{ sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false },
			},
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		["rifle.shot"] = {
			own = {
				{ sound = "rifle.shellDrop", volume = 0.4, pitch = 1, vary = 0.1, echo = 0.05, delay = 0.5, fades = false, pan = 0.35, more = 0.15, dry = true },
				{ sound = "rifle.shot", volume = 1.1, pitch = 1, vary = 0.04, echo = 0.42, choke = true, fades = false },
			},
			theirs = { { sound = "rifle.shot", volume = 1, pitch = 1, vary = 0.04, echo = 0.5, choke = true, fades = true, keep = 0.35, side = 1 } },
		},
		["rifle.dryFire"] = {
			own = { { sound = "rifle.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "rifle.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["rifle.magOut"] = {
			own = {
				{ sound = "rifle.magDrop", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.42, fades = false },
				{ sound = "rifle.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false },
			},
			theirs = { { sound = "rifle.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["rifle.magIn"] = {
			own = { { sound = "rifle.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "rifle.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["rifle.slideBack"] = {
			own = { { sound = "rifle.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "rifle.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["rifle.slideForward"] = {
			own = { { sound = "rifle.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "rifle.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["rifle.modeSwitch"] = {
			own = { { sound = "rifle.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "rifle.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["rifle.pickUpGun"] = {
			own = {
				{ sound = "rifle.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.05, fades = false },
				{ sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false },
			},
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
		["sniper.shot"] = {
			own = { { sound = "sniper.shot", volume = 1.1, pitch = 1, vary = 0.04, echo = 0.42, choke = true, fades = false } },
			theirs = { { sound = "sniper.shot", volume = 1, pitch = 1, vary = 0.04, echo = 0.5, choke = true, fades = true, keep = 0.35, side = 1 } },
		},
		["sniper.dryFire"] = {
			own = { { sound = "sniper.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.magOut"] = {
			own = {
				{ sound = "sniper.magDrop", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.42, fades = false },
				{ sound = "sniper.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false },
			},
			theirs = { { sound = "sniper.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.magIn"] = {
			own = { { sound = "sniper.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.slideBack"] = {
			own = { { sound = "sniper.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.slideForward"] = {
			own = { { sound = "sniper.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.boltLift"] = {
			own = { { sound = "sniper.boltLift", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.boltLift", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.boltPull"] = {
			own = { { sound = "sniper.boltPull", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.boltPull", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.boltPush"] = {
			own = { { sound = "sniper.boltPush", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.boltPush", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.boltLock"] = {
			own = { { sound = "sniper.boltLock", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.boltLock", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.shellOut"] = {
			own = {
				{ sound = "sniper.shellDrop", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.55, fades = false },
				{ sound = "sniper.shellOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false },
			},
			theirs = { { sound = "sniper.shellOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.modeSwitch"] = {
			own = { { sound = "sniper.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "sniper.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true, side = 1 } },
		},
		["sniper.pickUpGun"] = {
			own = {
				{ sound = "sniper.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.05, fades = false },
				{ sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false },
			},
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true, side = 1 } },
		},
	},
	silent = {
		"aim",
		"ammoFull",
		"hiddenGun",
		"inspect",
		"jump",
		"matchOver",
		"missed",
		"reload",
		"respawn",
		"reversed",
		"roundFight",
		"roundOver",
		"roundStart",
		"stepUp",
		"talkChoices",
		"talkCut",
		"talkLine",
		"talkOver",
		"talkPick",
		"talkStart",
		"tooTired",
		"turned",
	},
	inspect = {
		{ gun = "pistol", at = 0.1, sound = "pistol.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "pistol", at = 0.422, sound = "pistol.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "pistol", at = 0.508, sound = "pistol.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "pistol", at = 0.614, sound = "pistol.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "pistol", at = 0.7, sound = "pistol.spin", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "pistol", at = 0.866, sound = "pistol.catch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "smg", at = 0.1, sound = "smg.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "smg", at = 0.292, sound = "smg.catch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "smg", at = 0.447, sound = "smg.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "smg", at = 0.545, sound = "smg.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "smg", at = 0.805, sound = "smg.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.104, sound = "rifle.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.455, sound = "rifle.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.664, sound = "rifle.magRap", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.708, sound = "rifle.magRap", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.77, sound = "rifle.magGuide", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.844, sound = "rifle.palmHit", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.845, sound = "rifle.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "rifle", at = 0.93, sound = "rifle.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.147, sound = "sniper.boltLift", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.19, sound = "sniper.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.26, sound = "sniper.boltStop", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.39, sound = "sniper.roundOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.77, sound = "sniper.roundIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.835, sound = "sniper.boltPush", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.888, sound = "sniper.boltLock", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
	},
	holster = {
		{ gun = "sniper", at = 0.08, sound = "sniper.slingUp", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.88, sound = "sniper.slingSettle", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.92, back = true, sound = "sniper.slingOff", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
		{ gun = "sniper", at = 0.14, back = true, sound = "sniper.palmGrip", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
	},
	lift = {
		jolt = {
			{ sound = "impactMetal", volume = 0.8, pitch = 0.34, vary = 0.04, echo = 0.5 },
			{ sound = "slam", volume = 0.7, pitch = 0.5, vary = 0.04, echo = 0.3 },
			{ sound = "creak", volume = 0.5, pitch = 0.4, vary = 0.04, echo = 0.4, delay = 0.25 },
		},
		start = {
			{ sound = "impactMetal", volume = 0.35, pitch = 0.45, vary = 0.04, echo = 0.4 },
			{ sound = "creak", volume = 0.35, pitch = 0.5, vary = 0.04, echo = 0.4, delay = 0.1 },
		},
	},
	places = {
		club = { decay = 1.3, density = 0.8, diffusion = 0.9, level = 1 },
		elevator = { decay = 0.45, density = 1, diffusion = 1, level = 0.7 },
		street = { decay = 1.7, density = 0.6, diffusion = 0.7, level = 0.8 },
	},
	clicks = {
		press = { sound = "pistol.modeSwitch", volume = 0.35, pitch = 1, vary = 0.03 },
		back = { sound = "pistol.dryFire", volume = 0.3, pitch = 0.9, vary = 0.03 },
		start = { sound = "pistol.slideForward", volume = 0.5, pitch = 1, vary = 0.02, echo = 0.1 },
	},
	part = { volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05 },
}
