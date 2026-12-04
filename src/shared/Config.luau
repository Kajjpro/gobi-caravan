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
	BaseDrain = { 1.0, 1.25, 1.5 }, -- warmth lost per second, per night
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
	DownedTime = 45,
	ReviveTime = 3,
	ReviveWarmth = 30,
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
	Camel = 30,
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

-- Sound IDs. Pick sounds from the Creator Store and write "rbxassetid://123...".
-- Empty = no sound, no error.
Config.Sounds = {
	Ambience = "",
	Wind = "",
	WormRumble = "",
	WormEmerge = "",
	Fire = "",
	Drum = "",
	Chotgor = "",
	Almas = "",
	Jumpscare = "",
	Shagai = "",
	Heartbeat = "",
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
