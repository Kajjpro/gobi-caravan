-- Gobi Caravan: every tunable number lives here.
-- If the game is too hard or too easy, tweak it here.

local Config = {}

Config.MaxPlayers = 4
Config.Nights = 3
Config.NightLength = 420 -- seconds (7 minutes)
Config.LobbyCountdown = 5
Config.DayIntermission = 10 -- break between nights
Config.FailScreenTime = 7
Config.WinScreenTime = 25
Config.MapSeed = 2026

-- Movement
Config.WalkSpeed = 12
Config.SprintSpeed = 20
Config.CrouchSpeed = 6
Config.CarrySpeed = 8

-- Warmth
Config.Warmth = {
	Max = 100,
	BaseDrain = { 0.8, 1.1, 1.5 }, -- warmth lost per second, per night
	FireRadius = 18,
	FireGain = 6,
	StoveRadius = 7.5,
	StoveGain = 5,
	CamelRadius = 8,
	CamelReduce = 1.5,
	FriendRadius = 6,
	FriendReduce = 0.8,
	FriendMax = 2,
	LanternReduce = 0.6,
	SprintDrainMult = 0.5, -- running keeps you warmer
	GustDrainMult = 1.5,
	ChotgorDrain = 2.0, -- extra loss near a Chotgor spirit
	ChotgorDrainRadius = 25,
	DownedTime = 60,
	ReviveTime = 3,
	ReviveWarmth = 40,
}

-- Noise (0-100)
Config.Noise = {
	Crouch = 5,
	Walk = 20,
	Sprint = 60,
	Carry = 25,
	Build = 50,
	Drum = 100,
	VoiceMax = 80,
	Camel = 20, -- a camel running to keep up (you sprinted)
	CamelWalk = 6, -- a camel walking at your pace: only heard up close
	GustMult = 0.25,
	HeavyPack = 20, -- a pack this full rattles: extra noise while moving
	PackRattle = 8,
	VoiceThreshold = 0.015, -- mic RmsLevel below this counts as silent
	VoiceFull = 0.25, -- mic level that produces VoiceMax noise
}

-- Wind
Config.Wind = {
	CalmMin = 20,
	CalmMax = 35,
	GustMin = 8,
	GustMax = 14,
	Warning = 3,
}

-- Death Worm (olgoi-khorkhoi)
-- It hears vibration on sand (Config.Noise) and cannot come up through rock or stone.
-- TelegraphTime is how long the sand churns in a ring before it erupts: get out of the ring.
Config.Worm = {
	Speed = 18,
	WanderSpeed = 7,
	HearRange = 140,
	HearThreshold = 6,
	LungeDistance = 10,
	TelegraphTime = 1.4,
	KillRadius = 9,
	Cooldown = 7,
	MemoryTime = 4,
	StartDistance = 110,
	BreachEvery = 13, -- while hunting: breaches toward its prey so you can see it coming
	WanderBreachEvery = 45, -- while wandering: a glimpse of its back in the dunes now and then
	WanderMin = 45,
	WanderMax = 90,
	FlinchAt = 140, -- weapon damage that makes a roaring worm recoil and dive
}

-- Night 1 teaches the rules: a slower, shorter-eared worm that gives you time
-- to react. Night 2 is in between. Night 3 uses the base numbers above.
Config.WormByNight = {
	[1] = { Speed = 13, WanderSpeed = 5, HearRange = 90, TelegraphTime = 2.1, Cooldown = 11, StartDistance = 140, BreachEvery = 11 },
	[2] = { Speed = 16, WanderSpeed = 6, HearRange = 115, TelegraphTime = 1.7, Cooldown = 9, StartDistance = 120 },
}

-- The village by day: only the outskirts (never inside the ring of village stones), only once it
-- has shown itself, and only for real noise: running, or walking with a rattling pack.
Config.WormDay = {
	Speed = 11,
	WanderSpeed = 5,
	HearRange = 70,
	HearThreshold = 14,
	LungeDistance = 9,
	TelegraphTime = 2.4,
	KillRadius = 8,
	Cooldown = 20,
	MemoryTime = 3,
	BreachEvery = 15,
	WanderBreachEvery = 32,
	WanderMin = 30,
	WanderMax = 75,
	FlinchAt = 80,
}

-- The siege: it swims around the fort and eats whatever runs on the sand outside the walls
Config.WormSiege = {
	Speed = 16,
	WanderSpeed = 8,
	HearRange = 120,
	HearThreshold = 10,
	LungeDistance = 10,
	TelegraphTime = 1.5,
	KillRadius = 9,
	Cooldown = 32,
	MemoryTime = 4,
	BreachEvery = 12,
	WanderBreachEvery = 20,
	FlinchAt = 160,
}

-- The shape of a strike (see WormPath)
Config.WormStrike = {
	Height = 21, -- how high the head rears above the sand
	Rise = 0.95, -- seconds from under the sand to full height
	Fall = 1.3, -- seconds for the arc over and down into the dive
	Arc = 26, -- distance from the hole to where it dives back in
	Under = 26, -- swimming speed once it is back under
	MissHold = 0.4, -- a moment at the top when it caught nothing
	RoarHold = 3.4, -- how long it rears and roars when it shows itself
}

-- Caught in the jaws: mash Space (or click / tap) this many times before Time runs out.
-- Friends' weapon damage counts too: every DamagePerPress damage is one press.
Config.WormStruggle = {
	Presses = { Day = 8, [1] = 12, [2] = 15, [3] = 18 },
	Time = 4.5,
	DamagePerPress = 15,
	SpitDamage = 30,
	SpitDamageDay = 15,
	GrazeDamage = 22, -- thrown aside at the edge of the bite
}

-- The worm's look (generated meshes; WormFX builds the body from these at run time)
Config.WormArt = {
	Segment = { Mesh = "rbxassetid://101183963548076", Texture = "rbxassetid://96641658963246", Size = Vector3.new(10, 5.859, 5.974) }, -- long axis = X
	Tail = { Mesh = "rbxassetid://139268594743745", Texture = "rbxassetid://88146160047332", Size = Vector3.new(6.888, 7, 4.222) }, -- point = +Y
	Hide = "WormHide",
	Gullet = "WormGullet",
}

-- Chotgor spirit
Config.Chotgor = {
	Speed = 7,
	MaxPerNight = { 1, 2, 3 },
	SpawnMin = 40,
	SpawnMax = 70,
	SpawnDistance = 70,
	TouchRadius = 6,
	FireReach = 4,
	FadeTime = 5,
	TravelOnlyWithLantern = true,
}

-- Almas
Config.Almas = {
	FirstNight = 2,
	ActivateAfter = 60, -- seconds after night start (almost 0 with the Goat prophecy)
	StalkDistance = 70,
	IsolationRadius = 30,
	IsolationTime = 8,
	ApproachSpeed = 19,
	StalkSpeed = 14,
	GrabRadius = 4,
	Cooldown = 45,
	StealTime = 10,
	StealRadius = 25,
	StealCooldown = 90,
	FakeNight = 3, -- also night 2 with the Goat prophecy
	FakeDelay = 90,
	FakeAloneRadius = 22,
	FakeNearRadius = 14,
	FakeAloneTime = 5,
}

-- Fire, ger
Config.Fire = {
	BurnTime = 90,
	KeeperBurnMult = 2,
	LightTime = 6,
	KeeperLightTime = 2,
}

Config.Ger = {
	BuildTimeDuo = 4,
	BuildTimeSolo = 10,
	PairWindow = 6,
	Radius = 8,
}

Config.Drum = { Cooldown = 20, Radius = 35, NoiseDuration = 3 }
Config.Watch = { Cooldown = 15, Duration = 6, Radius = 160 }
Config.Ping = { Cooldown = 3, Duration = 8 }
Config.Shagai = { RerollCost = 15, LieChance = 0.25, LieFromNight = 2, WatchHintRadius = 12 }

Config.Camel = {
	Count = 2,
	Load = 3,
	FollowDistance = 7,
	MaxSpeed = 17,
}

-- Map (the route runs along +Z)
Config.Map = {
	NightLength = 420, -- travel distance per night (studs)
	HalfWidth = 240,
	CampRadius = 36,
	VillageRadius = 50, -- camp 0: room for the village
	FortCampRadius = 68, -- camp 1: the waystation fort and its yard
	MonasteryRadius = 34, -- inside the monastery walls
}

-- Sound IDs (Creator Store, licensed library sounds). Empty = no sound.
Config.Sounds = {
	Ambience = "rbxassetid://9114244977",
	Wind = "rbxassetid://9125742262",
	WormRumble = "rbxassetid://9125615158",
	WormEmerge = "rbxassetid://9113980319",
	WormRoar = "rbxassetid://9114628818", -- Pro Sound Effects: deep growling voice, pitched down in code
	WormBite = "rbxassetid://9113542694", -- Pro Sound Effects: bone cracks
	WormGulp = "rbxassetid://9113607507", -- Pro Sound Effects: gurgling, wet mouth pops
	Fire = "rbxassetid://9112780462",
	Drum = "rbxassetid://1837830084",
	Chotgor = "rbxassetid://9126165905",
	Almas = "rbxassetid://9113957077",
	Jumpscare = "rbxassetid://9113436052",
	Shagai = "rbxassetid://9119116960",
	Heartbeat = "rbxassetid://9043365842",
	UIClick = "rbxassetid://17582213219",
	UIHover = "rbxassetid://113085021060403",
	Whoosh = "rbxassetid://9114156934",
	NightSting = "rbxassetid://9113435763",
	Creak = "rbxassetid://9125563505",
	ClockChime = "rbxassetid://108664309636345",
	DoorSlam = "rbxassetid://121982576409852",
	Screech = "rbxassetid://120080200131565",
	Thunder = "rbxassetid://91467741639547",
	SlowSteps = "rbxassetid://9114496277",
	ShelfSlide = "rbxassetid://9114154737",
	Howl = "rbxassetid://9120052193",
	Hammer = "rbxassetid://9114753510", -- Pro Sound Effects: hammer hits wood
	Bow = "rbxassetid://9114156934", -- no bow-shot sound found; the whoosh, pitched in code, stands in
	open = "rbxassetid://17582213219", -- panel-open tick (same asset as UIClick)
}

-- 3D models (AI-generated meshes). The server uses ServerStorage.Assets.<Name>
-- if it exists, otherwise loads the mesh by id. If both fail, it falls back
-- to the simple part-built models, so the game always works.
Config.Models = {
	Camel = { Mesh = "rbxassetid://81800773905381", Texture = "rbxassetid://78422439928869", Height = 7.6 },
	Almas = { Mesh = "rbxassetid://133315316802096", Texture = "rbxassetid://86341995968415", Height = 9.6 },
	Worm = { Mesh = "rbxassetid://116977598205393", Texture = "rbxassetid://137975057623092", Height = 15 },
	Saxaul = { Mesh = "rbxassetid://104067931922326", Texture = "rbxassetid://127922002727707", Height = 4.2 },
	Ovoo = { Mesh = "rbxassetid://121571187952308", Texture = "rbxassetid://73925991460954", Height = 6.5 },
	MerchantGhost = { Mesh = "rbxassetid://104220508432798", Texture = "rbxassetid://87348238390973", Height = 7.6 },
	DeadTree = { Mesh = "rbxassetid://75813683194723", Texture = "rbxassetid://74909499503520", Height = 8 },
	Ger = { Mesh = "rbxassetid://124684151929602", Texture = "rbxassetid://124091665883904", Height = 8 },
	DrumMesh = { Mesh = "rbxassetid://103294652001159", Texture = "rbxassetid://77804427131648", Height = 2.6 },
	Herder = { Mesh = "rbxassetid://71943648176093", Texture = "rbxassetid://91628867361676", Height = 5.4 },
	Fossil = { Mesh = "rbxassetid://103102406966807", Texture = "rbxassetid://71036026368619", Height = 4.2 },
	Wreck = { Mesh = "rbxassetid://103098970044879", Texture = "rbxassetid://73852702003462", Height = 4.4 },
	-- Chapter 1: monsters and the village people (generated)
	Stalker = { Mesh = "rbxassetid://99315266167295", Texture = "rbxassetid://88039069956063", Height = 4.2 },
	Brute = { Mesh = "rbxassetid://119649708143538", Texture = "rbxassetid://86970503417931", Height = 11.5 },
	Screecher = { Mesh = "rbxassetid://71832024248139", Texture = "rbxassetid://116905287418921", Height = 7.6 },
	Ravager = { Mesh = "rbxassetid://99647105404278", Texture = "rbxassetid://122923755354555", Height = 6.2 },
	Mangas = { Mesh = "rbxassetid://77920569685539", Texture = "rbxassetid://76424078084808", Height = 24 },
	Blacksmith = { Mesh = "rbxassetid://140286661632269", Texture = "rbxassetid://132814517382772", Height = 5.4 },
	Lama = { Mesh = "rbxassetid://137567526276399", Texture = "rbxassetid://123295106543444", Height = 5.6 },
	-- the merchant's house furniture (generated)
	HouseClock = { Mesh = "rbxassetid://130470999015286", Texture = "rbxassetid://72721056946357", Height = 8.4 },
	Sofa = { Mesh = "rbxassetid://90066189703841", Texture = "rbxassetid://133039592165050", Height = 3.2 },
	Armchair = { Mesh = "rbxassetid://96810927541757", Texture = "rbxassetid://114057936383426", Height = 4.2 },
	Wardrobe = { Mesh = "rbxassetid://124443143377104", Texture = "rbxassetid://124624168000041", Height = 8 },
	Bookshelf = { Mesh = "rbxassetid://78296506030497", Texture = "rbxassetid://89088170478672", Height = 8.5 },
	Fireplace = { Mesh = "rbxassetid://72912892780511", Texture = "rbxassetid://77182507650277", Height = 5 },
	DiningTable = { Mesh = "rbxassetid://115310664345536", Texture = "rbxassetid://79941966813935", Height = 2.9 },
	Chair = { Mesh = "rbxassetid://115225406640055", Texture = "rbxassetid://138346555499597", Height = 3.9 },
	Desk = { Mesh = "rbxassetid://119439142000299", Texture = "rbxassetid://129659291886354", Height = 3.4 },
	RockingChair = { Mesh = "rbxassetid://100901028776210", Texture = "rbxassetid://92372130423821", Height = 4 },
	IronStove = { Mesh = "rbxassetid://135990179360734", Texture = "rbxassetid://117371164488890", Height = 5 },
	Chest = { Mesh = "rbxassetid://77774587810854", Texture = "rbxassetid://108302962676832", Height = 2.1 },
	SideTable = { Mesh = "rbxassetid://103267687004253", Texture = "rbxassetid://120486212632324", Height = 2.7 },
	Candelabra = { Mesh = "rbxassetid://76480775076014", Texture = "rbxassetid://113916254705744", Height = 1.6 },
	Pedestal = { Mesh = "rbxassetid://85876996253184", Texture = "rbxassetid://100687298192533", Height = 3.2 },
	-- chapter 1: village props and fort pieces
	Wagon = { Mesh = "rbxassetid://80119700903759", Texture = "rbxassetid://133862259473680", Height = 6.4 },
	Forge = { Mesh = "rbxassetid://116839472323410", Texture = "rbxassetid://111193160437766", Height = 8 },
	FeltBales = { Mesh = "rbxassetid://120999412666311", Texture = "rbxassetid://77226448418832", Height = 2.8 },
	IronPile = { Mesh = "rbxassetid://130897393175002", Texture = "rbxassetid://71408789103450", Height = 2 },
	PalisadeWall = { Mesh = "rbxassetid://73363373940967", Texture = "rbxassetid://118395363804705", Height = 11 },
	StoneWall = { Mesh = "rbxassetid://127486307384580", Texture = "rbxassetid://97112444883592", Height = 11 },
	Barricade = { Mesh = "rbxassetid://119805461001185", Texture = "rbxassetid://121422470586305", Height = 3.2 },
}

-- Roles
Config.Roles = {
	Navigator = { Name = "Navigator", Desc = "Only you see the compass. Press G to mark a spot for everyone." },
	CamelDriver = { Name = "Camel Driver", Desc = "The camels follow you. Press K to make them kneel (silent)." },
	FireKeeper = { Name = "Fire Keeper", Desc = "You light fires 3x faster and they burn twice as long." },
	Watchman = { Name = "Watchman", Desc = "Press B to reveal nearby monsters to everyone." },
}
Config.RoleOrder = { "Navigator", "CamelDriver", "FireKeeper", "Watchman" }

Config.NightNames = {
	"Black Sands",
	"Stone Valley",
	"Monastery Road",
}

---------------------------------------------------------------- Chapter 1: coins, stock, weapons, fort, monsters, waves

-- Economy. Coins belong to each player. The stockpile (Wood / Iron / Felt) belongs to the whole
-- caravan: it is what the fort is built from, so everything you haul back from the village matters.
Config.Econ = {
	StartCoins = 20,
	Resources = { "Wood", "Iron", "Felt" },
	Names = { Wood = "Saxaul", Iron = "Iron scrap", Felt = "Felt" },
	-- the village's gift: enough to raise a few walls even if nobody gathers anything
	StockStart = { Wood = 12, Iron = 4, Felt = 4 },
	StockCap = { 120, 260, 520 }, -- by Storage tier
	CarryLimit = 40, -- what one player can carry before dropping it at the supply wagon
}

Config.Weapons = {
	Knife = { Name = "Hunting Knife", Kind = "melee", Damage = 16, Cooldown = 0.42, Range = 7.5, Arc = 120, Targets = 2, Price = 0, Desc = "Quick and light. Never leave the village without it." },
	Bow = { Name = "Composite Bow", Kind = "ranged", Damage = 30, Cooldown = 0.85, Range = 150, Price = 0, Desc = "Everyone carries one. Shoot from the walls and platforms." },
	Saber = { Name = "Cavalry Saber", Kind = "melee", Damage = 36, Cooldown = 0.6, Range = 9, Arc = 140, Targets = 3, Price = 120, Desc = "Wide, fast cuts for when they get through the gate." },
	Axe = { Name = "Battle Axe", Kind = "melee", Damage = 78, Cooldown = 1.05, Range = 8.5, Arc = 110, Targets = 4, Price = 210, Desc = "Slow and heavy. Brutes fear it." },
	Rifle = { Name = "Berdan Rifle", Kind = "ranged", Damage = 88, Cooldown = 1.7, Range = 260, Pierce = 2, Price = 260, Desc = "One loud shot that goes through two monsters." },
}
Config.WeaponOrder = { "Knife", "Bow", "Saber", "Axe", "Rifle" }
-- The rifle fires cartridges; the bow's arrows are gathered back after every fight (unlimited).
-- A rifle comes with Start rounds. More: the blacksmith or the fort's armory (Pack for PackPrice),
-- the supply chest after each siege round (ChestGift each), and the big monsters (Drops: chance, min, max).
-- Over the whole siege that is roughly 65-75 rounds per rifle: about what it takes to kill every big
-- monster and the Warden with it. Use the bow on Stalkers and you will not run dry.
Config.Ammo = {
	Start = 20,
	Max = 60,
	Pack = 10,
	PackPrice = 15,
	ChestGift = 12,
	Drops = {
		Brute = { 0.75, 2, 4 },
		Ravager = { 0.7, 2, 3 },
		Screecher = { 0.5, 1, 2 },
		Stalker = { 0.08, 1, 1 },
	},
	CoinsPerRound = 2, -- cartridges that reach someone without a rifle are sold for this
}
Config.WeaponTierMult = { 1, 1.35, 1.75 }
Config.WeaponUpgrade = { -- cost to reach tier 2 / 3
	[2] = { Coins = 60, Iron = 6 },
	[3] = { Coins = 140, Iron = 14 },
}

-- Players in combat
Config.Combat = {
	PlayerHealth = 100,
	RegenDelay = 7, -- seconds without damage before health returns by itself
	RegenRate = 1.2,
	ReviveHealth = 45,
	HitMarker = 0.18,
}

-- Monsters (all numbers are for one player; the server scales health and counts for the party)
Config.Monsters = {
	Stalker = { Name = "Khar Chono", Title = "The Stalker", Health = 62, Walk = 11, Run = 24, Damage = 9, AttackRange = 4.4, AttackCooldown = 0.85, StructDamage = 5, Aggro = 46, Radius = 2.4, Bounty = 6, Height = 4.2 },
	Brute = { Name = "Dev", Title = "The Brute", Health = 480, Walk = 6, Run = 9, Damage = 36, AttackRange = 8.5, AttackCooldown = 2.4, Windup = 0.95, StructDamage = 95, Aggro = 15, Radius = 5.5, Bounty = 28, Height = 11.5 },
	Screecher = { Name = "Shuvuu", Title = "The Screecher", Health = 170, Walk = 10, Run = 14, Damage = 0, AttackRange = 4, AttackCooldown = 2, StructDamage = 0, Aggro = 70, Radius = 3.4, Bounty = 22, Height = 7.6, ScreamCooldown = 9, ScreamWindup = 1.3, ScreamRadius = 85, ScreamHurtRadius = 42, KeepDistance = 40 },
	Ravager = { Name = "Buh", Title = "The Ravager", Health = 340, Walk = 9, Run = 13, Damage = 40, AttackRange = 6.2, AttackCooldown = 1.6, StructDamage = 70, Aggro = 38, Radius = 4.2, Bounty = 32, Height = 6.2, ChargeSpeed = 36, ChargeDamage = 170, ChargeWindup = 1.15, ChargeCooldown = 8, ChargeStun = 2.4, ChargeRange = 70 },
	Mangas = { Name = "Mangas", Title = "Devourer of Seals", Health = 3000, Walk = 7.5, Run = 11, Damage = 55, AttackRange = 15, AttackCooldown = 2.6, StructDamage = 150, Aggro = 80, Radius = 9, Bounty = 150, Height = 24 },
}

-- Party scaling: health multiplier and extra monsters per extra player
Config.Scale = { Health = { 1, 1.55, 2.0, 2.45 }, Count = { 1, 1.4, 1.8, 2.2 } }

-- The fort. Each kind has tiers; tier 0 is the ruined starting state.
Config.Base = {
	Size = Vector3.new(36, 0, 28), -- inner footprint (x, -, z)
	Defs = {
		Wall = {
			Name = "Wall",
			Tiers = {
				[0] = { Name = "Rubble", Hp = 60 },
				[1] = { Name = "Timber palisade", Hp = 340, Cost = { Wood = 5, Felt = 1 } },
				[2] = { Name = "Stone wall", Hp = 880, Cost = { Wood = 3, Iron = 7 } },
				[3] = { Name = "Ironbound wall", Hp = 1800, Cost = { Wood = 3, Iron = 14 } },
			},
		},
		Door = {
			Name = "Gate",
			Tiers = {
				[0] = { Name = "Open gap", Hp = 0 },
				[1] = { Name = "Wooden door", Hp = 380, Cost = { Wood = 6 } },
				[2] = { Name = "Reinforced door", Hp = 900, Cost = { Wood = 4, Iron = 7 } },
				[3] = { Name = "Iron gate", Hp = 1900, Cost = { Iron = 15 } },
			},
		},
		Floor2 = {
			Name = "Second floor",
			Tiers = { [0] = { Name = "Open to the sky", Hp = 0 }, [1] = { Name = "Second floor and stairs", Hp = 900, Cost = { Wood = 14, Felt = 4 } } },
		},
		Roof = {
			Name = "Roof deck",
			Requires = "Floor2",
			Tiers = { [0] = { Name = "No roof", Hp = 0 }, [1] = { Name = "Roof deck", Hp = 900, Cost = { Wood = 10, Iron = 4 } } },
		},
		Platform = {
			Name = "Shooting platform",
			Requires = "Floor2",
			Tiers = {
				[0] = { Name = "No platform", Hp = 0 },
				[1] = { Name = "Timber platform", Hp = 420, Cost = { Wood = 6, Iron = 2 } },
				[2] = { Name = "Shielded platform", Hp = 900, Cost = { Iron = 7, Felt = 2 } },
			},
		},
		Turret = {
			Name = "Crossbow turret",
			Requires = "Platform",
			Tiers = {
				[0] = { Name = "No turret", Hp = 0 },
				[1] = { Name = "Crossbow turret", Hp = 240, Cost = { Wood = 6, Iron = 12 }, Damage = 22, Cooldown = 1.1, Range = 80 },
				[2] = { Name = "Rapid crossbow", Hp = 340, Cost = { Iron = 14, Felt = 2 }, Damage = 26, Cooldown = 0.65, Range = 90 },
				[3] = { Name = "Fire-bolt ballista", Hp = 520, Cost = { Iron = 22, Wood = 4 }, Damage = 44, Cooldown = 0.8, Range = 105, Burn = 6 },
			},
		},
		Barricade = {
			Name = "Spike barricade",
			Tiers = {
				[0] = { Name = "Empty ground", Hp = 0 },
				[1] = { Name = "Wooden spikes", Hp = 220, Cost = { Wood = 3 }, Dps = 12 },
				[2] = { Name = "Iron-tipped spikes", Hp = 460, Cost = { Iron = 5, Wood = 1 }, Dps = 24 },
			},
		},
		Hearth = {
			Name = "Healing hearth",
			Tiers = {
				[0] = { Name = "Cold stones", Hp = 0 },
				[1] = { Name = "Hearth", Hp = 300, Cost = { Wood = 6, Felt = 2 }, Heal = 2.5, Radius = 13 },
				[2] = { Name = "Warm hearth with herbs", Hp = 500, Cost = { Iron = 6, Felt = 3 }, Heal = 5.5, Radius = 17 },
			},
		},
		Storage = {
			Name = "Storage chest",
			Tiers = {
				[0] = { Name = "Empty corner", Hp = 0 },
				[1] = { Name = "Storage chest", Hp = 300, Cost = { Wood = 8 }, Cap = 200 },
				[2] = { Name = "Storage shed", Hp = 500, Cost = { Wood = 6, Iron = 4 }, Cap = 320 },
				[3] = { Name = "Warehouse", Hp = 800, Cost = { Wood = 10, Iron = 10 }, Cap = 520 },
			},
		},
		Armory = {
			Name = "Armory and anvil",
			Tiers = {
				[0] = { Name = "Empty corner", Hp = 0 },
				[1] = { Name = "Armory", Hp = 300, Cost = { Wood = 6, Iron = 6 }, MaxWeaponTier = 2 },
				[2] = { Name = "Master forge", Hp = 600, Cost = { Iron = 12, Felt = 2 }, MaxWeaponTier = 3 },
			},
		},
	},
	RepairShare = 0.6, -- repairing missing health costs this share of the build price
}

-- Defense rounds. Each group: { delay, side, { type = count, ... } }. Sides: N E S W (S = the gate)
Config.Waves = {
	PrepTime = { 240, 130, 160 }, -- before round 1 (build time), 2 and 3
	ClearTime = 10,
	[1] = {
		Name = "The First Howl",
		Hint = "Lean and fast. They go for you, not the walls.",
		Groups = {
			{ 0, "N", { Stalker = 3 } },
			{ 28, "E", { Stalker = 2 } },
			{ 28, "W", { Stalker = 2 } },
			{ 55, "N", { Brute = 1 } },
		},
		Reward = { Coins = 45, Wood = 22, Iron = 12, Felt = 8 },
	},
	[2] = {
		Name = "The Pincer",
		Hint = "Two directions at once. Brutes break walls, a Screecher calls the pack.",
		Groups = {
			{ 0, "W", { Stalker = 4 } },
			{ 12, "E", { Brute = 1, Stalker = 2 } },
			{ 36, "N", { Screecher = 1, Stalker = 3 } },
			{ 60, "W", { Brute = 1 } },
			{ 85, "S", { Ravager = 1 } },
		},
		Reward = { Coins = 80, Wood = 26, Iron = 22, Felt = 10 },
	},
	[3] = {
		Name = "The Breaking of the Seal",
		Hint = "Everything at once, then the thing under the stone.",
		Groups = {
			{ 0, "N", { Stalker = 4 } },
			{ 0, "S", { Stalker = 3 } },
			{ 14, "E", { Brute = 1, Ravager = 1 } },
			{ 30, "W", { Brute = 1, Screecher = 1 } },
			{ 52, "N", { Screecher = 1, Stalker = 3 } },
			{ 75, "S", { Ravager = 1 } },
		},
		BossDelay = 38, -- seconds after the last group has spawned (or all dead) before the boss
		Reward = { Coins = 220, Wood = 30, Iron = 30, Felt = 10 },
	},
}

Config.Chapter1 = {
	PrepSeconds = 960, -- the village phase ends by itself after this long (the mystery takes a while)
	DepartCountdown = 8,
}

-- Between rounds the caravan votes for one of three of these.
-- Loot that spills out of monsters. Coins: the killer's bounty, split into piles. Materials:
-- chance and amount range. Picked up by walking near; flies to the killer after AutoCollect.
Config.Loot = {
	Magnet = 12, -- studs: drops start flying to a player this close
	AutoCollect = 7, -- seconds; then the drop goes to its owner anyway (siege kills are often outside the walls)
	Despawn = 60,
	CoinPiles = 3,
	Materials = {
		Stalker = { { "Wood", 0.35, 1, 2 } },
		Screecher = { { "Felt", 0.6, 1, 2 } },
		Ravager = { { "Iron", 0.7, 2, 3 }, { "Felt", 0.3, 1, 1 } },
		Brute = { { "Iron", 1, 3, 4 }, { "Wood", 0.5, 2, 3 } },
	},
	ChestAutoOpen = 25, -- seconds after a round ends
}

Config.Perks = {
	Fury = { Name = "War Cry", Desc = "Every weapon hits 25% harder for the rest of the siege." },
	Bulwark = { Name = "Bulwark", Desc = "Every wall, gate and barricade is fully repaired right now." },
	Cache = { Name = "Hidden Cache", Desc = "A buried cache turns up: +30 wood, +20 iron, +10 felt." },
	Rite = { Name = "Healing Rite", Desc = "Everyone is healed and warmed, and anyone down gets back up." },
	Sharpshot = { Name = "Eagle Eye", Desc = "Bows and rifles deal 35% more damage for the rest of the siege." },
	Mender = { Name = "Mender's Pouch", Desc = "Repairs cost half as much for the rest of the siege." },
}
Config.PerkOrder = { "Fury", "Bulwark", "Cache", "Rite", "Sharpshot", "Mender" }

return Config
