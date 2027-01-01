-- Made by tools/exportSounds.mjs from the web game, don't edit by hand, except each `id`: fill those in after uploading.
-- files: our name for each recording, with its versions. Play any of them, never the same twice in a row.
--   "pistol.shot.1" is assets/sounds/pistol.shot.1.ogg and assets/sounds/wav/pistol.shot.1.wav.
-- events: what is heard when something happens. own: when you do it. theirs: when the other fighter does; missing means the same.
--   volume  1 is as recorded, then everything times `master`. pitch: playback speed. vary: pitch goes this much up or down by chance.
--   volume or pitch as a table follows the event's own number (`by`): min(most, base + each * min(limit, number)) * times.
--   over    only when that number is higher than this
--   delay   seconds later. echo: how much of it goes into the echo. choke: a new one cuts the last one off within 0.09 s.
--   fades   quieter with distance: times 1 / (1 + perMetre * metres). keep: this part never fades.
-- inspect: for looking the pistol over, moments from 0 to 1 of the move. There are no crowd recordings.
return {
	master = 0.7,
	perMetre = 0.06,
	volumeVary = 0.1,
	files = {
		["pistol.shellDrop"] = {
			{ file = "pistol.shellDrop.1", id = "", seconds = 0.23 },
			{ file = "pistol.shellDrop.2", id = "", seconds = 0.241 },
			{ file = "pistol.shellDrop.3", id = "", seconds = 0.239 },
			{ file = "pistol.shellDrop.4", id = "", seconds = 0.213 },
		},
		["pistol.shot"] = {
			{ file = "pistol.shot.1", id = "", seconds = 0.624 },
			{ file = "pistol.shot.2", id = "", seconds = 0.624 },
			{ file = "pistol.shot.3", id = "", seconds = 0.624 },
			{ file = "pistol.shot.4", id = "", seconds = 0.624 },
		},
		["pistol.dryFire"] = { { file = "pistol.dryFire.1", id = "", seconds = 0.115 } },
		["pistol.magDrop"] = {
			{ file = "pistol.magDrop.1", id = "", seconds = 0.437 },
			{ file = "pistol.magDrop.2", id = "", seconds = 0.437 },
			{ file = "pistol.magDrop.3", id = "", seconds = 0.437 },
		},
		["pistol.magOut"] = { { file = "pistol.magOut.1", id = "", seconds = 0.235 } },
		["pistol.magIn"] = { { file = "pistol.magIn.1", id = "", seconds = 0.448 } },
		["pistol.slideBack"] = { { file = "pistol.slideBack.1", id = "", seconds = 0.153 } },
		["pistol.slideForward"] = { { file = "pistol.slideForward.1", id = "", seconds = 0.369 } },
		["pistol.modeSwitch"] = { { file = "pistol.modeSwitch.1", id = "", seconds = 0.105 }, { file = "pistol.modeSwitch.2", id = "", seconds = 0.1 } },
		cloth = {
			{ file = "cloth.1", id = "", seconds = 0.28 },
			{ file = "cloth.2", id = "", seconds = 0.22 },
			{ file = "cloth.3", id = "", seconds = 0.25 },
			{ file = "cloth.4", id = "", seconds = 0.23 },
		},
		impactHard = {
			{ file = "impactHard.1", id = "", seconds = 0.48 },
			{ file = "impactHard.2", id = "", seconds = 0.31 },
			{ file = "impactHard.3", id = "", seconds = 0.382 },
			{ file = "impactHard.4", id = "", seconds = 0.329 },
		},
		impactMetal = {
			{ file = "impactMetal.1", id = "", seconds = 0.313 },
			{ file = "impactMetal.2", id = "", seconds = 0.536 },
			{ file = "impactMetal.3", id = "", seconds = 0.353 },
			{ file = "impactMetal.4", id = "", seconds = 0.546 },
		},
		impactSoft = {
			{ file = "impactSoft.1", id = "", seconds = 0.3 },
			{ file = "impactSoft.2", id = "", seconds = 0.396 },
			{ file = "impactSoft.3", id = "", seconds = 0.382 },
			{ file = "impactSoft.4", id = "", seconds = 0.281 },
		},
		shieldHit = {
			{ file = "shieldHit.1", id = "", seconds = 0.382 },
			{ file = "shieldHit.2", id = "", seconds = 0.382 },
			{ file = "shieldHit.3", id = "", seconds = 0.382 },
			{ file = "shieldHit.4", id = "", seconds = 0.382 },
			{ file = "shieldHit.5", id = "", seconds = 0.382 },
		},
		shieldBreak = {
			{ file = "shieldBreak.1", id = "", seconds = 1.9 },
			{ file = "shieldBreak.2", id = "", seconds = 1.9 },
			{ file = "shieldBreak.3", id = "", seconds = 1.9 },
		},
		bodyHit = {
			{ file = "bodyHit.1", id = "", seconds = 0.931 },
			{ file = "bodyHit.2", id = "", seconds = 0.784 },
			{ file = "bodyHit.3", id = "", seconds = 0.994 },
			{ file = "bodyHit.4", id = "", seconds = 0.939 },
			{ file = "bodyHit.5", id = "", seconds = 0.695 },
		},
		headshot = {
			{ file = "headshot.1", id = "", seconds = 0.478 },
			{ file = "headshot.2", id = "", seconds = 0.478 },
			{ file = "headshot.3", id = "", seconds = 0.478 },
		},
		down = { { file = "down.1", id = "", seconds = 0.823 }, { file = "down.2", id = "", seconds = 0.762 } },
		swing = {
			{ file = "swing.1", id = "", seconds = 0.232 },
			{ file = "swing.2", id = "", seconds = 0.22 },
			{ file = "swing.3", id = "", seconds = 0.156 },
			{ file = "swing.4", id = "", seconds = 0.156 },
		},
		punchHit = {
			{ file = "punchHit.1", id = "", seconds = 0.931 },
			{ file = "punchHit.2", id = "", seconds = 0.786 },
			{ file = "punchHit.3", id = "", seconds = 0.784 },
			{ file = "punchHit.4", id = "", seconds = 0.695 },
			{ file = "punchHit.5", id = "", seconds = 0.994 },
		},
		blocked = {
			{ file = "blocked.1", id = "", seconds = 0.81 },
			{ file = "blocked.2", id = "", seconds = 0.773 },
			{ file = "blocked.3", id = "", seconds = 0.465 },
		},
		floorSlap = {
			{ file = "floorSlap.1", id = "", seconds = 0.784 },
			{ file = "floorSlap.2", id = "", seconds = 0.784 },
			{ file = "floorSlap.3", id = "", seconds = 0.784 },
		},
		grab = { { file = "grab.1", id = "", seconds = 0.773 }, { file = "grab.2", id = "", seconds = 0.539 }, { file = "grab.3", id = "", seconds = 0.396 } },
		slam = { { file = "slam.1", id = "", seconds = 1.041 }, { file = "slam.2", id = "", seconds = 0.932 }, { file = "slam.3", id = "", seconds = 0.999 } },
		gunLand = {
			{ file = "gunLand.1", id = "", seconds = 0.53 },
			{ file = "gunLand.2", id = "", seconds = 0.544 },
			{ file = "gunLand.3", id = "", seconds = 0.558 },
		},
		stepHard = {
			{ file = "stepHard.1", id = "", seconds = 0.539 },
			{ file = "stepHard.2", id = "", seconds = 0.539 },
			{ file = "stepHard.3", id = "", seconds = 0.539 },
			{ file = "stepHard.4", id = "", seconds = 0.539 },
			{ file = "stepHard.5", id = "", seconds = 0.539 },
			{ file = "stepHard.6", id = "", seconds = 0.539 },
		},
		stepMud = {
			{ file = "stepMud.1", id = "", seconds = 0.651 },
			{ file = "stepMud.2", id = "", seconds = 0.659 },
			{ file = "stepMud.3", id = "", seconds = 0.773 },
			{ file = "stepMud.4", id = "", seconds = 0.552 },
		},
		land = { { file = "land.1", id = "", seconds = 0.671 }, { file = "land.2", id = "", seconds = 0.618 }, { file = "land.3", id = "", seconds = 0.539 } },
		slide = { { file = "slide.1", id = "", seconds = 0.8 } },
		["pistol.spin"] = { { file = "pistol.spin.1", id = "", seconds = 1.25 } },
		["pistol.catch"] = { { file = "pistol.catch.1", id = "", seconds = 0.396 }, { file = "pistol.catch.2", id = "", seconds = 0.199 } },
	},
	events = {
		shot = {
			own = {
				{ sound = "pistol.shellDrop", volume = 0.4, pitch = 1, vary = 0.1, echo = 0.05, delay = 0.575, fades = false },
				{ sound = "pistol.shot", volume = 1.1, pitch = 1, vary = 0.04, echo = 0.42, choke = true, fades = false },
			},
			theirs = { { sound = "pistol.shot", volume = 1, pitch = 1, vary = 0.04, echo = 0.5, choke = true, fades = true, keep = 0.35 } },
		},
		dryFire = {
			own = { { sound = "pistol.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.dryFire", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		magOut = {
			own = {
				{ sound = "pistol.magDrop", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, delay = 0.42, fades = false },
				{ sound = "pistol.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false },
			},
			theirs = { { sound = "pistol.magOut", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		magIn = {
			own = { { sound = "pistol.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.magIn", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		slideBack = {
			own = { { sound = "pistol.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.slideBack", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		slideForward = {
			own = { { sound = "pistol.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.slideForward", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		modeSwitch = {
			own = { { sound = "pistol.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.05, fades = false } },
			theirs = { { sound = "pistol.modeSwitch", volume = 0.6, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		draw = {
			own = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true } },
		},
		holster = {
			own = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "cloth", volume = 1, pitch = 1, vary = 0.04, fades = true } },
		},
		impactHard = { own = { { sound = "impactHard", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.25, fades = true } } },
		impactMetal = { own = { { sound = "impactMetal", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.25, fades = true } } },
		impactSoft = { own = { { sound = "impactSoft", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.25, fades = true } } },
		shieldHit = { own = { { sound = "shieldHit", volume = 0.8, pitch = 1, vary = 0.06, fades = false } } },
		shieldBreak = { own = { { sound = "shieldBreak", volume = 1.25, pitch = 1, vary = 0.03, echo = 0.3, fades = false } } },
		bodyHit = { own = { { sound = "bodyHit", volume = 0.95, pitch = 1, vary = 0.08, fades = false } } },
		headshot = { own = { { sound = "headshot", volume = 0.95, pitch = 1, vary = 0.08, fades = false } } },
		down = { own = { { sound = "down", volume = 1, pitch = 1, vary = 0.04, echo = 0.2, delay = 0.38, fades = false } } },
		jab = {
			own = { { sound = "swing", volume = 0.45, pitch = 1.15, vary = 0.08, fades = false } },
			theirs = { { sound = "swing", volume = 0.32, pitch = 1.15, vary = 0.08, fades = false } },
		},
		cross = {
			own = { { sound = "swing", volume = 0.45, pitch = 1.05, vary = 0.08, fades = false } },
			theirs = { { sound = "swing", volume = 0.32, pitch = 1.05, vary = 0.08, fades = false } },
		},
		hook = {
			own = { { sound = "swing", volume = 0.45, pitch = 0.95, vary = 0.08, fades = false } },
			theirs = { { sound = "swing", volume = 0.32, pitch = 0.95, vary = 0.08, fades = false } },
		},
		fistOnShield = {
			by = "weight",
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, over = 0.95, fades = false },
				{
					sound = "punchHit",
					volume = { base = 0.5, each = 0.35, limit = 1.6 },
					pitch = { base = 1.14, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
				},
				{ sound = "shieldHit", volume = 0.4, pitch = 1, vary = 0.06, fades = false },
			},
		},
		fistOnShieldBody = {
			by = "weight",
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, over = 0.95, fades = false },
				{
					sound = "punchHit",
					volume = { base = 0.5, each = 0.35, limit = 1.6 },
					pitch = { base = 1.06, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
				},
				{ sound = "shieldHit", volume = 0.4, pitch = 1, vary = 0.06, fades = false },
			},
		},
		fistBreaksShield = {
			by = "weight",
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, over = 0.95, fades = false },
				{
					sound = "punchHit",
					volume = { base = 0.5, each = 0.35, limit = 1.6 },
					pitch = { base = 1.14, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
				},
				{ sound = "shieldBreak", volume = 1.25, pitch = 1, vary = 0.03, echo = 0.3, fades = false },
			},
		},
		fistOnHealth = {
			by = "weight",
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, over = 0.95, fades = false },
				{
					sound = "punchHit",
					volume = { base = 0.7, each = 0.35, limit = 1.6 },
					pitch = { base = 1.14, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
				},
			},
		},
		fistOnHealthBody = {
			by = "weight",
			own = {
				{ sound = "bodyHit", volume = { base = 0, each = 0.35, limit = 1.6 }, pitch = 0.85, vary = 0.08, over = 0.95, fades = false },
				{
					sound = "punchHit",
					volume = { base = 0.7, each = 0.35, limit = 1.6 },
					pitch = { base = 1.06, each = -0.2, limit = 1.6 },
					vary = 0.06,
					fades = false,
				},
			},
		},
		blocked = { own = { { sound = "blocked", volume = 0.9, pitch = 1, vary = 0.08, fades = false } } },
		parry = {
			own = {
				{ sound = "blocked", volume = 1, pitch = 1.3, vary = 0.04, fades = false },
				{ sound = "floorSlap", volume = 0.45, pitch = 1.2, vary = 0.04, fades = false },
			},
		},
		counter = { own = { { sound = "bodyHit", volume = 0.6, pitch = 0.75, vary = 0.04, echo = 0.1, fades = false } } },
		slip = { own = { { sound = "cloth", volume = 1.2, pitch = 1, vary = 0.1, fades = false } } },
		evade = { own = { { sound = "swing", volume = 0.5, pitch = 1.25, vary = 0.05, fades = false } } },
		stunned = { own = { { sound = "punchHit", volume = 0.8, pitch = 0.65, vary = 0.04, echo = 0.25, fades = false } } },
		knockdown = { own = { { sound = "down", volume = 0.9, pitch = 1, vary = 0.04, echo = 0.2, delay = 0.3, fades = false } } },
		shoot = { own = { { sound = "swing", volume = 0.6, pitch = 1, vary = 0.05, fades = false } } },
		tackle = { own = { { sound = "swing", volume = 0.6, pitch = 1, vary = 0.05, fades = false } } },
		leap = {
			own = {
				{ sound = "cloth", volume = 1.5, pitch = 1, vary = 0.04, fades = false },
				{ sound = "swing", volume = 0.8, pitch = 1, vary = 0.05, fades = false },
			},
		},
		grab = { own = { { sound = "grab", volume = 0.9, pitch = 1, vary = 0.04, fades = false } } },
		sprawl = { own = { { sound = "slam", volume = 0.45, pitch = 1, vary = 0.1, fades = false } } },
		stuffed = {
			own = {
				{ sound = "cloth", volume = 1.3, pitch = 1, vary = 0.04, fades = false },
				{ sound = "blocked", volume = 0.9, pitch = 1, vary = 0.08, fades = false },
			},
		},
		position = { own = { { sound = "grab", volume = 0.45, pitch = 1, vary = 0.08, fades = false } } },
		escape = {
			own = { { sound = "cloth", volume = 1.5, pitch = 1, vary = 0.04, fades = false }, { sound = "grab", volume = 0.7, pitch = 1, vary = 0.1, fades = false } },
		},
		brokeOut = {
			own = {
				{ sound = "cloth", volume = 1.4, pitch = 1, vary = 0.04, fades = false },
				{ sound = "blocked", volume = 0.8, pitch = 1, vary = 0.08, fades = false },
			},
		},
		thrownOff = { own = { { sound = "slam", volume = 0.5, pitch = 1, vary = 0.1, fades = false } } },
		throwGun = { own = { { sound = "cloth", volume = 1.6, pitch = 1, vary = 0.04, fades = false } } },
		slam = { own = { { sound = "slam", volume = 1.1, pitch = 1, vary = 0.04, echo = 0.2, fades = false } } },
		slamMud = { own = { { sound = "slam", volume = 0.8, pitch = 1, vary = 0.04, echo = 0.2, fades = false } } },
		gunLand = { own = { { sound = "gunLand", volume = 0.9, pitch = 1, vary = 0.08, echo = 0.12, fades = true } } },
		gunBounce = { own = { { sound = "gunLand", volume = 0.4, pitch = 1, vary = 0.08, echo = 0.12, fades = true } } },
		stepHard = {
			by = "speed",
			own = { { sound = "stepHard", volume = { base = 0.4, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepHard", volume = { base = 0.45, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.1, fades = true } },
		},
		stepConcrete = {
			by = "speed",
			own = { { sound = "stepHard", volume = { base = 0.4, each = 0.07, most = 1, times = 1.1 }, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepHard", volume = { base = 0.45, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.1, fades = true } },
		},
		stepMud = {
			by = "speed",
			own = { { sound = "stepMud", volume = { base = 0.4, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepMud", volume = { base = 0.45, each = 0.07, most = 1 }, pitch = 1, vary = 0.08, echo = 0.1, fades = true } },
		},
		stepQuiet = {
			own = { { sound = "stepHard", volume = 0.25, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepHard", volume = 0.12, pitch = 1, vary = 0.08, echo = 0.1, fades = true } },
		},
		stepQuietMud = {
			own = { { sound = "stepMud", volume = 0.25, pitch = 1, vary = 0.08, echo = 0.06, fades = false } },
			theirs = { { sound = "stepMud", volume = 0.12, pitch = 1, vary = 0.08, echo = 0.1, fades = true } },
		},
		land = {
			by = "impact",
			own = { { sound = "land", volume = { base = 0.25, each = 0.11, most = 1.1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = false } },
			theirs = { { sound = "land", volume = { base = 0.25, each = 0.1, most = 1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		landMud = {
			by = "impact",
			own = { { sound = "stepMud", volume = { base = 0.25, each = 0.11, most = 1.1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = false } },
			theirs = { { sound = "stepMud", volume = { base = 0.25, each = 0.1, most = 1 }, pitch = 1, vary = 0.04, echo = 0.1, fades = true } },
		},
		slide = {
			own = { { sound = "slide", volume = 1, pitch = 1, vary = 0.04, fades = false } },
			theirs = { { sound = "slide", volume = 1, pitch = 1, vary = 0.04, fades = true } },
		},
	},
	inspect = {
		{ at = 0.1, sound = "pistol.magOut", volume = 0.6 },
		{ at = 0.422, sound = "pistol.magIn", volume = 0.6 },
		{ at = 0.508, sound = "pistol.slideBack", volume = 0.6 },
		{ at = 0.614, sound = "pistol.slideForward", volume = 0.6 },
		{ at = 0.7, sound = "pistol.spin", volume = 0.6 },
		{ at = 0.866, sound = "pistol.catch", volume = 0.6 },
	},
}
