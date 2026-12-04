-- Говийн Цуваа: бүх тоо, тохиргоо энд байна.
-- Тоглоом хэт хэцүү / хэт амархан байвал эндээс л тохируулна.

local Config = {}

Config.MaxPlayers = 4
Config.Nights = 3
Config.NightLength = 420 -- секунд (7 минут)
Config.LobbyCountdown = 5
Config.DayIntermission = 10 -- шөнө хооронд амрах хугацаа
Config.FailScreenTime = 7
Config.WinScreenTime = 25
Config.MapSeed = 2026

-- Хөдөлгөөн
Config.WalkSpeed = 12
Config.SprintSpeed = 20
Config.CrouchSpeed = 6
Config.CarrySpeed = 8

-- Дулаан
Config.Warmth = {
	Max = 100,
	BaseDrain = { 1.0, 1.25, 1.5 }, -- шөнө бүрийн секунд тутмын буурах хурд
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
	SprintDrainMult = 0.5, -- гүйхэд бие дулаацдаг
	GustDrainMult = 1.5,
	ChotgorDrain = 2.0, -- чөтгөрийн ойр байхад нэмэлт буурна
	ChotgorDrainRadius = 25,
	DownedTime = 45,
	ReviveTime = 3,
	ReviveWarmth = 30,
}

-- Чимээ (0-100)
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
	VoiceThreshold = 0.015, -- микрофоны RmsLevel үүнээс доош бол чимээгүй гэж үзнэ
	VoiceFull = 0.25, -- энэ түвшинд VoiceMax чимээ гарна
}

-- Салхи
Config.Wind = {
	CalmMin = 20,
	CalmMax = 35,
	GustMin = 8,
	GustMax = 14,
	Warning = 3,
}

-- Олгой хорхой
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

-- Чөтгөр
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

-- Алмас
Config.Almas = {
	FirstNight = 2,
	ActivateAfter = 60, -- шөнө эхэлснээс хойш (Ямаа зөнтэй бол 0)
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
	FakeNight = 3, -- Ямаа зөнтэй бол 2-р шөнө ч гарна
	FakeDelay = 90,
	FakeAloneRadius = 22,
	FakeNearRadius = 14,
	FakeAloneTime = 5,
}

-- Гал, гэр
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

-- Газрын зураг (Z тэнхлэгийн дагуу урагшилна)
Config.Map = {
	NightLength = 420, -- шөнө бүрийн аялах зай (studs)
	HalfWidth = 240,
	CampRadius = 36,
	MonasteryRadius = 34, -- хийдийн хашааны дотор тал
}

-- Дууны ID. Roblox Creator Store-оос сонгоод "rbxassetid://123..." гэж бичнэ.
-- Хоосон байвал дуу тоглохгүй, алдаа гарахгүй.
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
}

-- Үүрэг
Config.Roles = {
	Navigator = { Name = "Хөтч", Desc = "Луужин чамд л харагдана. G дарж газар тэмдэглэ." },
	CamelDriver = { Name = "Тэмээчин", Desc = "Тэмээнүүд чамайг дагана. K дарж сөгдүүл." },
	FireKeeper = { Name = "Галч", Desc = "Гал хурдан асааж, удаан шатаана." },
	Watchman = { Name = "Харуул", Desc = "B дарж ойрын мангасуудыг бүгдэд харуул." },
}
Config.RoleOrder = { "Navigator", "CamelDriver", "FireKeeper", "Watchman" }

Config.NightNames = {
	"Хар Элс",
	"Чулуун Хөндий",
	"Хийдийн зам",
}

return Config
