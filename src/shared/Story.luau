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
		vanished = {
			"My son Tomor. Four nights ago, he and two others were gone from my old ger, west of the fires. The well to the east collapsed the same night.",
			"Everyone says the thin ones took them. Look for yourselves. I could not bear to.",
		},
		tracks = {
			"Tracks? Follow them, then. Quickly. The wind here erases everything by evening.",
		},
		questions = {
			"You look at me like you have a question. Then ask it.",
		},
		wreck = {
			"The last caravan's wagon lies in the dunes. The lama will want you to read it.",
		},
		case = {
			"You know more than I do now. Say it, then. What happened to my son?",
		},
		hunt = {
			"They come closer every evening. Thin things, black as burnt wolf, no fur. They circle and wait. Kill four and the rest will learn to fear the fires.",
			"Stay near the village at first. They do not like fire, and they do not like the dogs.",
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
		reward = { Coins = 30 },
		done = "The wagon is heavier. Dorj looks south for a long time, then asks you to come to his ger.",
	},
	{
		id = "vanished",
		title = "The vanished herders",
		giver = "Dorj",
		intro = "Four nights ago Dorj's son Tomor and two herders disappeared. Search his old ger and the collapsed well.",
		objectives = {
			{ type = "discover", site = "ger", text = "Search Dorj's old ger" },
			{ type = "discover", site = "well", text = "Search the collapsed well" },
		},
		reward = { Coins = 35, Iron = 4 },
		done = "Felt torn from the inside. A knot that is a signal. And outside the ger, boot prints in the sand.",
	},
	{
		id = "tracks",
		title = "Footprints in the sand",
		giver = "Dorj",
		intro = "Three men's boot prints lead away from the ger. Follow them before the wind takes them.",
		objectives = {
			{ type = "trail", count = 6, text = "Follow the tracks" },
			{ type = "discover", site = "cairn", text = "See where they lead" },
		},
		reward = { Coins = 40 },
		done = "The tracks end at the old cairn, where one stone has split clean through the spiral.",
	},
	{
		id = "questions",
		title = "Someone knows more",
		giver = "Dorj",
		intro = "Ask the villagers about what you found. Talk to them and pick a question.",
		objectives = {
			{ type = "clue", clue = "picks", text = "Ask the blacksmith about the tracks" },
			{ type = "clue", clue = "coin", text = "Ask Dorj about what Tomor bought" },
			{ type = "clue", clue = "lid", text = "Ask the lama about the spiral" },
		},
		reward = { Coins = 45 },
		done = "Picks, an old coin, and a seal with a crack in it. It is starting to fit together.",
	},
	{
		id = "hunt",
		title = "Thin things in the dusk",
		giver = "Dorj",
		intro = "Stalkers circle the village at dusk. Kill four. They came from somewhere.",
		objectives = {
			{ type = "kill", kind = "Stalker", count = 4, text = "Kill Stalkers" },
			{ type = "clue", clue = "amulet", text = "Find out where they came from" },
		},
		reward = { Coins = 55, Felt = 3 },
		done = "Tomor's amulet, in the jaws of a thing that came from the south.",
	},
	{
		id = "wreck",
		title = "The caravan before you",
		giver = "Lama",
		intro = "The last caravan to pass left its wagon in the dunes. Read what they wrote.",
		objectives = {
			{ type = "discover", site = "wreck", text = "Search the wrecked caravan" },
		},
		reward = { Coins = 40, Iron = 4 },
		done = "They stayed at the waystation. They should not have.",
	},
	{
		id = "case",
		title = "Answer the question",
		giver = "Dorj",
		intro = "You have the clues. Open the journal (J) and answer what happened to Tomor.",
		objectives = {
			{ type = "case", count = 4, text = "Solve the case in the journal (J)" },
		},
		reward = { Coins = 100 },
		done = "",
	},
	{
		id = "ready",
		title = "Ride out",
		giver = "Dorj",
		intro = "Buy a better weapon from the blacksmith, then take the wagon road south together.",
		objectives = {
			{ type = "buy", text = "Buy a weapon from Smith Batbayar" },
			{ type = "depart", text = "Everyone ready at the wagon" },
		},
		reward = { Coins = 50 },
		done = "",
	},
}

---------------------------------------------------------------- the mystery: clues, questions, the case

-- Every clue the caravan can find. "source" says where it comes from (for the journal).
Story.Clues = {
	felt = { Title = "Felt torn outward", Text = "Dorj's ger was opened from the inside. Whoever left, left on their own, in a hurry." },
	knot = { Title = "A signal knot", Text = "The well rope is tied in a herders' signal: 'gone ahead, follow'. Not a cry for help. A message." },
	spiral = { Title = "The spiral mark", Text = "Scratched deep inside the well: a spiral inside a circle. The same mark is on the drum." },
	tracks = { Title = "Three sets of boots", Text = "Three men walked south from the ger at a steady pace, dragging something heavy. No claw marks with them. Nobody was chasing them." },
	cracked = { Title = "The cracked stone", Text = "At the cairn, the newest stone has split straight through the spiral. The crack is fresh: four nights, no more." },
	picks = { Title = "Three picks and a shovel", Text = "Batbayar sold Tomor three picks and a shovel four nights ago. Tomor paid with a coin from the time of the khans." },
	coin = { Title = "The khan's coin", Text = "Tomor found an old coin by the waystation's flagstones and talked of nothing but buried gold. Dorj forbade him to go." },
	lid = { Title = "A lid, not a ruin", Text = "Lama Tsend: the spiral is a seal. The waystation was built over the First Seal to keep it shut. 'Nobody digs there. Nobody.'" },
	amulet = { Title = "Tomor's amulet", Text = "A Stalker carried Tomor's silver amulet in its jaws. The pack came up from the south, from the waystation road." },
	journal = { Title = "The last caravan", Text = "The caravan before you stayed a night at the waystation. Their journal ends there." },
	worm = { Title = "Olgoi-khorkhoi", Text = "A worm as long as a caravan lives under the sand around the village. It rose out of the dunes, roared, and went back under as if it knew we were watching." },
	wormlore = { Title = "Living with the worm", Text = "Dorj: it has no eyes; it hears feet on the sand. Walk, never run, and never with a rattling pack. Stone and rock are safe, the village stones too. If the sand churns in a ring under you, get out of the ring." },
}

-- Which clues each discovery gives.
Story.SiteClues = {
	ger = { "felt" },
	well = { "knot", "spiral" },
	cairn = { "cracked" },
	wreck = { "journal" },
}

-- Questions you can put to each villager once you hold the clue they react to.
Story.Topics = {
	Blacksmith = {
		{ id = "picks", needs = "tracks", text = "Someone dragged tools south. Did you sell any?", answer = {
			"Hm. Tomor came to me four nights ago. Three picks and a shovel, the good ones.",
			"He paid with this. Look at it: a khan's coin. Three hundred years old. I should have asked where a herder's son found it.",
		} },
	},
	Dorj = {
		{ id = "wormlore", needs = "worm", text = "What was that thing under the sand?", answer = {
			"Olgoi-khorkhoi. The death worm. My grandfather's grandfather saw it, and his caravan did not.",
			"It has no eyes. It hears. Feet on the sand, a running camel, a dropped pot. Walk slowly. Never run with a heavy pack.",
			"It cannot rise through stone. Our village stands on the old stones; rock outcrops are safe too.",
			"If the sand starts to turn in a ring under your feet, it is already under you. Get out of the ring. If it catches you, fight it. Kick, tear, scream. It spits out what fights.",
		} },
		{ id = "coin", needs = "picks", text = "Tomor paid the smith with a khan's coin. Where did he get it?", answer = {
			"... He found it at the waystation, between the flagstones, when we drove the herd past in spring.",
			"After that he talked of nothing else. Gold under the old gate, he said. I told him nobody digs there. I told him.",
			"I did not want you to know my son was a fool. Forgive an old man.",
		} },
	},
	Lama = {
		{ id = "lid", needs = "spiral", text = "What does the spiral in the well mean?", answer = {
			"It is a seal. The first caravan drew it with the drum's own rhythm.",
			"The waystation was built on top of the first one, to keep it shut. That is why your elders never slept there.",
			"If anyone has put iron into those flagstones, then the thin ones are not hunting you. They are escaping.",
		} },
	},
}

-- The case board (journal, J). Each question has one answer the clues support.
Story.Case = {
	{
		q = "What happened to Tomor and the two herders?",
		options = { "Stalkers dragged them away", "They left on their own, at night", "Bandits took them", "The worm swallowed them" },
		answer = 2,
		hint = "Look at how the felt was torn, and at the boot prints.",
	},
	{
		q = "Where did they go?",
		options = { "To the White Monastery", "Back to the city", "To the old waystation", "Down the collapsed well" },
		answer = 3,
		hint = "Where was the coin found? Where did the pack come from?",
	},
	{
		q = "Why did they go there?",
		options = { "To pray at the cairn", "To dig for the khans' gold", "To hunt the Stalkers", "To warn the next caravan" },
		answer = 2,
		hint = "What did Tomor buy, and how did he pay?",
	},
	{
		q = "What did their digging do?",
		options = { "Nothing: they found gold and ran", "Flooded the well", "Cracked the First Seal and let things out", "Angered the bandits" },
		answer = 3,
		hint = "What did the lama say the spiral is? What happened to the stone at the cairn?",
	},
}

Story.CaseSolved = {
	title = "WHAT HAPPENED TO TOMOR",
	cards = {
		"In spring, Tomor found a khan's coin between the flagstones of the old waystation.",
		"Four nights ago he took two friends, three picks and a shovel, and went to dig for the gold beneath it.",
		"There was no gold. There was a seal. Their picks cracked it, and that night the dogs went quiet.",
		"What came up through the crack has been circling the village ever since.",
		"The waystation is Camp One. Whatever guards the First Seal is awake, and it is waiting for the drum.",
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
			"Three bedrolls, rolled up neatly and left behind. Nobody packs their bed before being dragged off.",
			"Claw marks along the door frame, but old ones, weathered grey. Outside, in the fresh sand: boot prints, heading away.",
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
			"The rope is wound on the bucket in a herders' signal knot: 'gone ahead, follow'.",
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
	Worm = {
		Name = "Olgoi-khorkhoi (Death Worm)",
		Lines = {
			"As long as a caravan and blind. It lives under the sand and hunts what it hears: footsteps, camels, gunshots, drums, monsters on the run.",
			"Rock and stone stop it. A ridge racing toward you means it heard you: freeze, or get onto rock.",
			"When the sand churns in a ring under your feet, get out of the ring. If it catches you, struggle (mash Space). Friends can shoot it to make it let go.",
		},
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
