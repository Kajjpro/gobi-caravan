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
Config.Worm = {
	Speed = 18,
	WanderSpeed = 7,
	HearRange = 140,
	HearThreshold = 6,
	LungeDistance = 10,
	TelegraphTime = 1.3,
	KillRadius = 9,
	Cooldown = 6,
	MemoryTime = 4,
	StartDistance = 110,
}

-- Night 1 teaches the rules: a slower, shorter-eared worm that gives you time
-- to react. Night 2 is in between. Night 3 uses the base numbers above.
Config.WormByNight = {
	[1] = { Speed = 13, WanderSpeed = 5, HearRange = 90, TelegraphTime = 2.0, Cooldown = 10, StartDistance = 140 },
	[2] = { Speed = 16, WanderSpeed = 6, HearRange = 115, TelegraphTime = 1.6, Cooldown = 8, StartDistance = 120 },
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
	MonasteryRadius = 34, -- inside the monastery walls
}

-- Sound IDs (Creator Store, licensed library sounds). Empty = no sound.
Config.Sounds = {
	Ambience = "rbxassetid://9114244977",
	Wind = "rbxassetid://9125742262",
	WormRumble = "rbxassetid://9125615158",
	WormEmerge = "rbxassetid://9113980319",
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

return Config
