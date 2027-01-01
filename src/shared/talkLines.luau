-- What they say to each other before a street or elevator fight. The rules are in sim/talk.luau.
-- Every line has an id (made below): "easy.look.0" is Reed's answer to your first line about "look".
-- Seconds and metres. Clean words only: Roblox allows no strong swearing in a game for everyone.
-- docs/talk-lines.md lists what differs from the web game.
--
-- No slurs, nothing about race, religion, gender, sexuality or disability, no threats about families.
local talkLines = {}

talkLines.talk = {
	choose = 5.5, -- time to pick a line; after that they go on without you
	gap = 0.28, -- a breath between two lines
	think = 0.45, -- before the lines to pick from appear
	letter = 0.047, -- the words of a line appear this fast, seconds a letter
	read = { theirs = 0.62, mine = 0.3, letter = 0.054, least = 1.4 }, -- and it stays this long: a moment, plus so much a letter (yours you have read in the list)
	heat = { hot = 2, dry = 1, calm = -1, silent = 1 }, -- what each kind of line does to their temper
	limit = { easy = 4, normal = 5, hard = 6 }, -- from here on they've had enough
	cool = 1, -- still at or under this at the end: they let it go. You don't
	walk = { from = 8, speed = 1.55, past = 1.9, side = 0.46, bump = 0.3 }, -- metres apart at the start, m/s, how far past each other, how far beside each other
	apart = { street = { 2.1, 1.65, 1.35, 1.2 }, elevator = { 1.25, 1.2, 1.15, 1.1 } }, -- closer with every line
	beside = 0.55, -- elevator: from the middle to each of them
	silence = 2.6, -- elevator: nobody says anything
	turn = 0.55, -- turning round
	windUp = { easy = 0.42, normal = 0.34, hard = 0.38 }, -- how long you see their first punch coming
}

-- What can start it, in order: a Luau table forgets which came first.
talkLines.order = { street = { "look", "bump", "laugh" }, elevator = { "close", "cough", "buttons" } }

-- Your three answers are always: hot, dry, calm.
talkLines.starts = {
	street = {
		look = { "You walk like your shoes are on backwards.", "Nothing much, apparently.", "Sorry. Thought I knew you." },
		bump = { "You had the whole street, you shopping cart!", "You walked into me, genius.", "My bad. Is the shoulder okay?" },
		laugh = { "Yeah. Have you seen yourself?", "At a dog video. The dog had manners.", "I just breathed out." },
	},
	elevator = {
		close = { "You stink. I should be the one complaining.", "It's an elevator. This is all of it.", "I can hold my breath if it helps." },
		cough = { "Good. Now you've got it too.", "It's dusty in here. Mostly you.", "It was a sneeze. It changed its mind." },
		buttons = { "Yeah. I wanted more time with you.", "You watched me do it, Sherlock.", "My elbow slipped. Twelve times." },
	},
}
-- Later on. One of each kind is offered at a time.
talkLines.middle = {
	hot = { "Shut your mouth before a fly moves in.", "Nobody likes you. Ask anyone.", "You're a clown, and you know it." },
	dry = { "Do you practise this in the mirror?", "Are you done, or is there a part two?", "My toaster scares me more than you." },
	calm = { "Let's both just go home.", "I skipped lunch. I'm not myself.", "You've got something in your teeth." },
}
-- The last thing you say.
talkLines.last = {
	hot = { "Come on then, potato face.", "Do something or go argue with a wall." },
	dry = { "I've got a thing at six. Hurry up.", "Hit me or hug me. Pick one." },
	calm = { "I really don't want to fight you.", "Breathe in. Now breathe out." },
}

-- Their side. start: how it begins. look, bump...: answers to your three lines there.
-- hot, dry, calm: answers to the lines in `middle`. silent: you said nothing.
talkLines.answers = {
	-- Reed: loud, quick, and everything gets to him.
	easy = {
		start = {
			look = "Bro! What are you looking at?!", bump = "Oi! Watch where you walk, you wardrobe!", laugh = "You laughing at me?",
			close = "Bro. Why are you so close to me?", cough = "Did you just cough on me?!", buttons = "Did you press every single button?!",
		},
		look = { "I walk fine! Watch! No, don't watch!", "Nothing? I'm right here, bro!", "Well, you don't! So un-know me!" },
		bump = { "Yeah, and I wanted your bit!", "I was walking straight! Straight-ish!", "Don't ask me if I'm okay!" },
		laugh = { "You're wearing swimming shorts, bro!", "I've got manners! Shut up!", "Well, breathe quieter!" },
		close = { "That's body spray! It's expensive!", "Then go stand in the wall!", "That's worse! That's so much worse!" },
		cough = { "Got what? What have you got?!", "I showered! Like, this week!", "That's not how noses work!" },
		buttons = { "I'm late, you absolute doorbell!", "I thought you lived on all of them!", "Nobody's got an elbow like that!" },
		hot = { "You shut yours! I was talking first!", "My nan loves me! She said it twice!", "No, you're the clown! Clown!" },
		dry = { "No! Who told you that?!", "There's a part three, bro!", "Then go fight your toaster!" },
		calm = { "You first! No, wait. Don't!", "Me too! That's why I'm so angry!", "Where? Which side? I hate you!" },
		silent = { "What, no mouth?", "Say something, then!", "Hello?! I'm shouting at you!" },
		swing = { "That's it! That is so it!", "Hold my hood!", "Okay! Okay! Now I'm mad!" },
		peace = { "Okay, yeah. Sorry, bro. Long day.", "You know what? You're alright." },
	},
	-- Flint: dry, polite, enjoys it.
	normal = {
		start = {
			look = "You got a problem, or just that face?", bump = "That was my shoulder. Say sorry to it.", laugh = "Something funny?",
			close = "There's a whole elevator. Use it.", cough = "Cover your mouth. It has done enough.", buttons = "Twelve floors. You pressed all of them.",
		},
		look = { "That's from kicking people like you.", "Big mouth for a man in yellow shorts.", "Do I look like I know you?" },
		bump = { "And you picked the bit with me in it.", "I train balance six days a week. It was you.", "It was. Then it met you." },
		laugh = { "Finish the joke. I'll wait.", "Show me the dog.", "Then breathe somewhere else." },
		close = { "That's cream for sore knees. Yours are next.", "Then make yourself smaller.", "Do that. Till about floor nine." },
		cough = { "I'll get it checked. Right after you.", "Keep going. You're doing great.", "Funny. Do another one." },
		buttons = { "Eleven more stops. You'll miss most of them.", "I was being polite. That just ended.", "Let's see if my foot slips." },
		hot = { "Make me. Please. It's my day off.", "They pay to watch me. Close enough.", "I've got a belt that says so." },
		dry = { "Every morning. Want to see the rest?", "Part two is mostly kicking.", "Your toaster never broke a rib." },
		calm = { "I would. You're in the way.", "Good. Less to throw up.", "Yours are about to have a foot in them." },
		silent = { "Take your time.", "Nothing? Shame.", "Say something. I warmed up for this." },
		swing = { "Good talk.", "Alright. Hands up.", "Okay. I've heard enough." },
		peace = { "Fine. You're not worth the shower.", "Forget it. Have a good one." },
	},
	-- Slab: huge, slow, hardly says a thing. Means all of it.
	hard = {
		start = {
			look = "What are you looking at.", bump = "You walked into me.", laugh = "You laughed.",
			close = "You're in my space.", cough = "That landed on my neck.", buttons = "You pressed every button.",
		},
		look = { "Say it again. Slower.", "Look harder.", "You don't. You'd remember." },
		bump = { "I am the whole street.", "I don't walk into things. They hit me.", "I didn't feel it." },
		laugh = { "People look. Then they stop.", "I like dogs. I don't like you.", "Stop doing it." },
		close = { "That's my lunch.", "Then get out.", "Hold it longer." },
		cough = { "I don't get sick.", "That's age. Show some respect.", "Wipe it off." },
		buttons = { "Nobody wants that.", "I was giving you a chance.", "Mine's about to slip too." },
		hot = { "No.", "I know.", "And you're small." },
		dry = { "The mirror broke.", "Nobody has seen part two.", "What does it weigh?" },
		calm = { "I was going home. Then you.", "I had two.", "It's a tooth." },
		silent = { "Talk.", "Quiet. Smart.", "Blink if you understand." },
		swing = { "Enough.", "Okay. Now.", "I gave you a minute." },
		peace = { "Hm. Fair enough.", "You're all right." },
	},
} :: { [string]: any }

-- Every line there is: id -> words. Yours start with "you". The last number counts from 0, as in the web game.
local lines: { [string]: string } = {}
talkLines.lines = lines
local function add(name: string, list: { string })
	for i, text in list do lines[`{name}.{i - 1}`] = text end
end
for _, group in talkLines.starts do
	for name, list in group do add(`you.{name}`, list) end
end
for kind, list in talkLines.middle do add(`you.mid.{kind}`, list) end
for kind, list in talkLines.last do add(`you.last.{kind}`, list) end
for level, all in talkLines.answers do
	for name, list in all do
		if name == "start" then
			for what, text in list do lines[`{level}.start.{what}`] = text end
		else
			add(`{level}.{name}`, list)
		end
	end
end

return talkLines
