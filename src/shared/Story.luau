-- Chapter 1 of Gobi Caravan: every line of story text in one place, so the server and the clients agree.
--
-- The thread: the old waystation at Camp One was built on top of the First Seal. The thing the villagers
-- call "the Warden" (Mangas) was its guardian, driven mad when the drum left the monastery and the seals
-- began to crack. The creatures that harass the caravan are what the cracking seal sheds. There are three
-- seals: the waystation, the Merchant's house, the White Monastery. Chapter 1 ends with the first one broken
-- and the caravan knowing what it is really carrying.
local Story = {}

---------------------------------------------------------------- the village

Story.NPCs = {
	Dorj = {
		Name = "Herder Dorj",
		Title = "Elder of the last ger",
		Mesh = "Herder",
	},
	Blacksmith = {
		Name = "Smith Batbayar",
		Title = "Weapons and iron",
		Mesh = "Blacksmith",
	},
	Lama = {
		Name = "Lama Tsend",
		Title = "Keeper of the old books",
		Mesh = "Lama",
	},
}

-- What each NPC says, depending on how far the chapter has gone. Each entry is a list of lines.
Story.Dialogue = {
	Dorj = {
		start = {
			"You are the ones the lama sent for. Good. Then it is true that the drum still sounds.",
			"For three hundred years my people carried that drum across the Gobi at the turn of every age. This time we cannot. The dogs have gone quiet, and when the dogs go quiet, something is walking.",
			"Fill the wagon first. Wood, iron, felt. Anything you carry out there you will be glad of when the night comes. I will tell you where the dogs fell silent.",
		},
		supplies = {
			"Wood for walls, iron for the stone, felt for the roofs. Out there, whatever you can build is what stands between you and the dark.",
			"Bring it to the wagon. Whoever carries it, it belongs to the caravan.",
		},
		clues = {
			"Look at my old ger, west of the fires. And the well to the east. If you read them, you will see what I did not want to tell you.",
			"I never found a body. Only the tracks.",
		},
		hunt = {
			"They come closer every evening. Thin things, black as burnt wolf, no fur. They circle and wait. Kill four and the rest will learn to fear the fires.",
			"Stay near the village at first. They do not like fire, and they do not like the dogs.",
		},
		lama = {
			"Lama Tsend is at the shrine. She has been waiting for someone to ask her the question I could not.",
		},
		ready = {
			"The wagon is loaded as well as it will be. Ride when you are ready. Do not wait for dusk.",
			"Camp One is two nights' ride south. It was the old waystation. We never stayed there after dark. We never said why.",
		},
		done = {
			"May the sky go with you. Beat the drum when the wind turns.",
		},
	},
	Blacksmith = {
		start = {
			"Batbayar. I make what keeps people alive, for the right price.",
			"Take what you can afford. Coins are earned out there, not here. Rich men do not survive the Gobi anyway.",
		},
		shop = {
			"Everyone gets a knife and one of my bows; that is the least I owe the caravan. The saber is quick. The axe breaks walls and monsters alike. The rifle is loud and slow, and nothing standing in a line survives it.",
			"Back at the waystation, a forge will let you improve them. Bring iron.",
		},
	},
	Lama = {
		start = {
			"You came by the south road? Then you saw the wells. Empty, yes. Not dry. Empty.",
			"The caravanserai at Camp One is not a ruin. It is a lid.",
		},
		mid = {
			"There are three seals under the Gobi. One beneath the waystation. One beneath the Merchant's house at the third camp. The last is this monastery's heart.",
			"The drum is not a drum. It is the key the first caravan used to close them. Every seal remembers it.",
			"The seals are cracking, and that which sleeps beneath sheds what it cannot keep. You have seen what it sheds. The thin ones. Soon the heavy ones.",
		},
		warn = {
			"At the waystation, build. Do not run. Whatever guards the first seal has not forgotten you.",
			"If you can, learn their habits. Thin ones hunt people. The big ones break walls. The ones with wings call the others. The ones with horns charge in a line, and cannot turn.",
		},
		done = {
			"Go, then. The drum will tell you when it is time.",
		},
	},
}

---------------------------------------------------------------- quests

-- type: deposit (res), discover (site), kill (monster kind), talk (npc), buy (any weapon), depart
Story.Quests = {
	{
		id = "supplies",
		title = "Fill the wagon",
		giver = "Dorj",
		intro = "Gather wood, iron scrap and felt around the village and bring it to the supply wagon.",
		objectives = {
			{ type = "deposit", res = "Wood", count = 14, text = "Deliver wood" },
			{ type = "deposit", res = "Iron", count = 6, text = "Deliver iron scrap" },
			{ type = "deposit", res = "Felt", count = 4, text = "Deliver felt" },
		},
		reward = { Coins = 40 },
		done = "The wagon is heavier. That will help in the dark.",
	},
	{
		id = "clues",
		title = "Where the dogs went quiet",
		giver = "Dorj",
		intro = "Search the abandoned ger and the collapsed well for what happened.",
		objectives = {
			{ type = "discover", site = "ger", text = "Search the abandoned ger" },
			{ type = "discover", site = "well", text = "Search the collapsed well" },
		},
		reward = { Coins = 45, Iron = 4 },
		done = "Claw marks, shed hair, no bodies. Something takes people whole.",
	},
	{
		id = "hunt",
		title = "Thin things in the dusk",
		giver = "Dorj",
		intro = "Stalkers circle the village at dusk. Kill four of them.",
		objectives = {
			{ type = "kill", kind = "Stalker", count = 4, text = "Kill Stalkers" },
		},
		reward = { Coins = 60, Felt = 3 },
		done = "They fear the fires and the blades now. Not for long.",
	},
	{
		id = "lama",
		title = "The Lama's question",
		giver = "Lama",
		intro = "Read the wreck of the last caravan, then speak with Lama Tsend at the shrine.",
		objectives = {
			{ type = "discover", site = "wreck", text = "Search the wrecked caravan" },
			{ type = "talk", npc = "Lama", text = "Speak with Lama Tsend" },
		},
		reward = { Coins = 70 },
		done = "The caravan before you was told the same thing. They did not listen.",
	},
	{
		id = "ready",
		title = "Ride out",
		giver = "Dorj",
		intro = "Buy a weapon from the blacksmith, then take the wagon road south together.",
		objectives = {
			{ type = "buy", text = "Buy a weapon from Smith Batbayar" },
			{ type = "depart", text = "Everyone ready at the wagon" },
		},
		reward = { Coins = 50 },
		done = "",
	},
}

---------------------------------------------------------------- discoveries (abandoned places)

-- Each one: a note the players read (the story), a bestiary line they learn, and some loot
Story.Sites = {
	ger = {
		Name = "Abandoned ger",
		Prompt = "Search the ger",
		Title = "The herder's ger",
		Lines = {
			"Felt torn outward, not inward. Whatever came out of this ger came out in a hurry.",
			"A child's boot, dry. Claw marks along the door frame: three long, one short, higher than a man's head.",
			"A scrap of paper under the stove: 'They do not use the door. They go for the one who is alone.'",
		},
		Bestiary = "Stalker",
		Loot = { Coins = 12, Felt = 3, Wood = 4 },
	},
	well = {
		Name = "Collapsed well",
		Prompt = "Search the well",
		Title = "The well that is not dry",
		Lines = {
			"The stones were pushed up from below. Something under this well knocked, patiently, until the ring gave way.",
			"The rope is wound on the bucket in a knot no herder would tie. A signal. Someone was begging for help here.",
			"Scratches inside the stone, deep: a spiral inside a circle. The same mark is on the drum.",
		},
		Bestiary = "Brute",
		Loot = { Coins = 10, Iron = 4, Wood = 4 },
		Ambush = { Stalker = 2 },
	},
	wreck = {
		Name = "Wrecked caravan",
		Prompt = "Read the journal",
		Title = "The caravan before you",
		Lines = {
			"A journal page weighted with a stone. 'Night 1. The wind has turned. They are not following the drum. They are being driven by something behind them.'",
			"'Night 2. The old waystation. The lama said do not stay. We stayed. We were tired.'",
			"'Night 3. It sat on the wall and called to the others. We could not see it. We heard it.'",
		},
		Bestiary = "Screecher",
		Loot = { Coins = 14, Iron = 6, Felt = 2 },
	},
	cairn = {
		Name = "Old cairn",
		Prompt = "Read the cairn",
		Title = "The ovoo on the ridge",
		Lines = {
			"A cairn of grey stones, each marked with the same spiral. Blue silk, bleached white by years.",
			"The offerings are placed to the south. Whoever built this asked the south, not the sky, for mercy.",
			"One stone is newer than the others. It is cracked straight through the spiral.",
		},
		Bestiary = "Ravager",
		Loot = { Coins = 15, Iron = 5 },
	},
}

-- What the caravan learns about each monster (the notebook, key J)
Story.Bestiary = {
	Stalker = {
		Name = "Stalker",
		Lines = { "Thin, quick, black as burnt wolf.", "It hunts people, not walls. It goes for whoever is alone.", "Weak: a few good hits. Dangerous in numbers." },
	},
	Brute = {
		Name = "Brute",
		Lines = { "A walking pile of stone, slow and heavy.", "It goes for the nearest wall and breaks it. Its slam throws people back.", "Shoot it from the platforms while it chews the wall, then repair what it broke." },
	},
	Screecher = {
		Name = "Screecher",
		Lines = { "A black bird with a skull for a face. It never comes close.", "Its scream calls every monster in earshot, speeds them up and slows you.", "Kill it first. It dies fast, if you can reach it." },
	},
	Ravager = {
		Name = "Ravager",
		Lines = { "A horned bull in rusted plates. It does not turn once it starts to run.", "It charges in a straight line and rams whatever is in front of it. A wall breaks, and then it is stunned.", "Step aside, then hit it while it is dazed." },
	},
	Mangas = {
		Name = "The Warden",
		Lines = { "The guardian of the First Seal. Driven mad.", "Its slam breaks anything. Its roar calls the pack.", "When it is hurt badly it enrages. Do not stand where it looks." },
	},
}

---------------------------------------------------------------- the journey and the siege

Story.Depart = {
	title = "THE ROAD SOUTH",
	lines = {
		"The wagon creaks. The dogs do not follow.",
		"Camp One is ahead: the old waystation, two nights' ride, and the sky is already turning the color of a bruise.",
	},
}

Story.Arrival = {
	title = "THE OLD WAYSTATION",
	lines = {
		"Camp one. The ruins of a caravanserai older than the khans.",
		"Dorj's people called it the Sleeping Gate. They never camped here after dark.",
		"The flagstones under your feet are carved with a seal, and the seal is cracked right through.",
		"Whatever followed you has been waiting for you to arrive.",
		"Rebuild the walls. You have until the first howl.",
	},
}

Story.RoundStart = {
	[1] = "The first howl rolls in from the north. They are testing the walls.",
	[2] = "Two directions, and a call from above. They have learned how you fight.",
	[3] = "The ground splits under the old gate. The seal is breaking.",
}

Story.BossIntro = {
	title = "THE WARDEN",
	subtitle = "Guardian of the First Seal",
	lines = {
		"It was never a monster. It was the lock.",
		"It has been guarding this door for three hundred years, and the drum you carry is the only thing it cannot forgive.",
	},
}

Story.Victory = {
	title = "THE FIRST SEAL",
	cards = {
		"The Warden falls to his knees and does not rise. The flagstones go quiet.",
		"Beneath the seat of his throne, a bronze plate. The same spiral as on the drum. The same hand that carved it.",
		"Words scratched in Lama Tsend's own script: 'If you read this, the first seal has broken and you have survived it.'",
		"'Three seals bind what sleeps beneath the Gobi. The Warden guarded the first. He went mad when the drum left the monastery. He was never the enemy. He was the lock.'",
		"'Two remain. One lies beneath the Merchant's house, at the third camp. The last is the White Monastery itself. Carry the drum. Keep it beating.'",
		"'The worm that follows you is not hunting the drum. It is hunting whoever opens the next door.'",
	},
	closing = "END OF CHAPTER ONE",
	next = "CHAPTER TWO: THE MERCHANT'S HOUSE",
}

return Story
