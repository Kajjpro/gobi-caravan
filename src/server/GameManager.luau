-- Тоглоомын явц: Лобби -> Аялал -> Буудал -> Үүр цайх -> дараагийн шөнө / Ялалт / Дахин эхлэх
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local GameManager = {}

local S, Config, Util
local rng = Random.new()
local currentMods = {}
local snapshot = { loads = { 3, 3 }, pack = 0 }
local starting = false
local token = 0 -- шөнө солигдоход хуучин давталтыг зогсооно
local atmosphere

local function phase()
	return S.State:GetAttribute("Phase")
end

local function setPhase(p)
	S.State:SetAttribute("Phase", p)
end

function GameManager.isNight()
	local p = phase()
	return p == "Travel" or p == "Camp"
end

function GameManager.modifiers()
	return currentMods
end

local function notifyAll(text, kind)
	S.Remotes.get("Notify"):FireAllClients(text, kind or "info")
end

---------------------------------------------------------------- гэрэлтүүлэг

local function tweenLighting(props, atmoProps, time)
	local info = TweenInfo.new(time or 3, Enum.EasingStyle.Sine)
	TweenService:Create(Lighting, info, props):Play()
	if atmoProps then
		TweenService:Create(atmosphere, info, atmoProps):Play()
	end
end

local function lightingNight(time)
	tweenLighting({
		ClockTime = 0.5,
		Brightness = 0.6,
		Ambient = Color3.fromRGB(18, 22, 38),
		OutdoorAmbient = Color3.fromRGB(32, 36, 58),
		FogEnd = 170,
		FogColor = Color3.fromRGB(10, 12, 22),
	}, { Density = 0.45, Color = Color3.fromRGB(40, 45, 70), Haze = 1.5 }, time)
end

local function lightingDawn(time)
	tweenLighting({
		ClockTime = 6.4,
		Brightness = 2,
		Ambient = Color3.fromRGB(90, 70, 60),
		OutdoorAmbient = Color3.fromRGB(150, 120, 100),
		FogEnd = 700,
		FogColor = Color3.fromRGB(220, 170, 130),
	}, { Density = 0.3, Color = Color3.fromRGB(230, 180, 140), Haze = 2 }, time)
end

local function lightingLobby(time)
	tweenLighting({
		ClockTime = 18.6,
		Brightness = 1.2,
		Ambient = Color3.fromRGB(70, 55, 60),
		OutdoorAmbient = Color3.fromRGB(110, 85, 90),
		FogEnd = 400,
		FogColor = Color3.fromRGB(150, 100, 90),
	}, { Density = 0.35, Color = Color3.fromRGB(190, 130, 110), Haze = 2 }, time)
end

---------------------------------------------------------------- туслах

local function stopMonsters()
	S.WormAI.stop()
	S.ChotgorAI.stop()
	S.AlmasAI.stop()
	S.WindService.setActive(false)
	S.NoiseService.clear()
end

local function assignRoles()
	local list = Players:GetPlayers()
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	local n = #list
	local groups
	if n <= 1 then
		groups = { { "Navigator", "CamelDriver", "FireKeeper", "Watchman" } }
	elseif n == 2 then
		groups = { { "Navigator", "Watchman" }, { "CamelDriver", "FireKeeper" } }
	elseif n == 3 then
		groups = { { "Navigator", "Watchman" }, { "CamelDriver" }, { "FireKeeper" } }
	else
		groups = { { "Navigator" }, { "CamelDriver" }, { "FireKeeper" }, { "Watchman" } }
	end
	for i, p in ipairs(list) do
		local g = groups[i] or {}
		p:SetAttribute("Roles", table.concat(g, ","))
	end
end

local function rolesStillCovered()
	for _, role in ipairs(Config.RoleOrder) do
		local found = false
		for _, p in ipairs(Players:GetPlayers()) do
			if Util.hasRole(p, role) then
				found = true
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end

local function spawnAll(campIndex)
	S.DrumService.stash()
	local slot = 0
	for _, p in ipairs(Players:GetPlayers()) do
		slot = slot + 1
		task.spawn(S.PlayerService.spawn, p, S.MapBuilder.spawnCFrame(campIndex, slot))
	end
	-- бүгдийг гарч ирэхийг хүлээнэ
	local t = 0
	while t < 6 do
		local ready = true
		for _, p in ipairs(Players:GetPlayers()) do
			if not Util.hrp(p) or p:GetAttribute("Dead") then
				ready = false
			end
		end
		if ready then
			break
		end
		t = t + task.wait(0.2)
	end
end

local function drumInMonastery()
	local pos = S.DrumService.position()
	if not pos then
		return false
	end
	local m = S.MapBuilder.camps[3]
	return Util.flatDist(pos, m.center) < m.radius
end

local function partyInCamp(camp)
	for _, p in ipairs(S.PlayerService.alivePlayers()) do
		local hrp = Util.hrp(p)
		if hrp and Util.flatDist(hrp.Position, camp.center) < camp.radius then
			return true
		end
	end
	return false
end

---------------------------------------------------------------- шөнө

local runNight -- урьдчилан зарлах

local function toLobby()
	token = token + 1
	stopMonsters()
	S.CamelService.clear()
	S.DrumService.remove()
	S.FireService.extinguishAll()
	S.FireService.resetGers()
	S.FireService.resetSaxauls()
	S.FireService.pack = 0
	S.ShagaiService.reset()
	currentMods = {}
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute("Roles", "")
	end
	S.State:SetAttribute("Night", 0)
	S.State:SetAttribute("TimeLeft", 0)
	S.State:SetAttribute("Objective", S.MapBuilder.camps[0].center)
	setPhase("Lobby")
	lightingLobby(2)
	spawnAll(0)
	S.FireService.lightLobbyFire()
	S.FireService.updateFirewood()
end

local function fail(night, reason)
	token = token + 1
	local my = token
	stopMonsters()
	setPhase("Fail")
	S.State:SetAttribute("FailReason", reason or "")
	notifyAll("Цуваа сүйрлээ. " .. (reason or ""), "danger")
	task.wait(Config.FailScreenTime)
	if my ~= token then
		return
	end
	-- шөнийн эхэн үеийн байдлыг сэргээнэ
	S.FireService.pack = snapshot.pack
	task.spawn(runNight, night, true)
end

local function win()
	token = token + 1
	local my = token
	stopMonsters()
	setPhase("Win")
	lightingDawn(6)
	notifyAll("Хэнгэрэг Цагаан хийдэд хүрлээ. Хорхой дахин унтлаа!", "good")
	task.wait(Config.WinScreenTime)
	if my == token then
		toLobby()
	end
end

local function dayBreak(night)
	token = token + 1
	local my = token
	stopMonsters()
	S.FireService.extinguishAll()
	setPhase("Day")
	lightingDawn(5)
	notifyAll("Үүр цайлаа. " .. night .. "-р шөнийг даван туулав!", "good")
	-- хөлдсөн хүмүүс сэргэнэ
	for _, p in ipairs(S.PlayerService.alivePlayers()) do
		if p:GetAttribute("Downed") then
			S.PlayerService.revive(p)
		end
		p:SetAttribute("Warmth", Config.Warmth.Max)
	end
	task.wait(Config.DayIntermission)
	if my ~= token then
		return
	end
	task.spawn(runNight, night + 1, false)
end

runNight = function(night, isRetry)
	token = token + 1
	local my = token
	local fromCamp = night - 1
	local toCamp = night

	stopMonsters()
	S.FireService.extinguishAll()
	if isRetry then
		S.CamelService.spawn(fromCamp, snapshot.loads)
	else
		-- шинэ шөнийн эхэнд одоогийн ачааг хадгална
		local loads = S.CamelService.loads()
		if night == 1 then
			loads = {}
			for i = 1, Config.Camel.Count do
				loads[i] = Config.Camel.Load
			end
			S.FireService.pack = 0
		end
		snapshot = { loads = loads, pack = S.FireService.pack }
		S.CamelService.spawn(fromCamp, loads)
	end
	-- шөнө бүр гэрүүдийг шинээр барина
	local target = S.MapBuilder.camps[toCamp]
	S.FireService.resetGers()

	-- зөн
	if not isRetry or not currentMods.key then
		local key = S.ShagaiService.consume()
		currentMods = {}
		for k, v in pairs(S.Prophecy.Effects[key] or {}) do
			currentMods[k] = v
		end
		currentMods.key = key
	end
	S.WindService.setCalmMult(currentMods.WindMult or 1)

	S.State:SetAttribute("Night", night)
	S.State:SetAttribute("Objective", target.center)
	S.State:SetAttribute("TimeLeft", Config.NightLength)
	setPhase("Intro")
	lightingNight(isRetry and 1 or 4)

	spawnAll(fromCamp)
	if not rolesStillCovered() then
		assignRoles()
	end
	S.DrumService.ensure(nil)
	S.FireService.updateFirewood()

	local title = night .. "-р шөнө: " .. Config.NightNames[night]
	if isRetry then
		title = title .. " (дахин)"
	end
	notifyAll(title, "title")
	task.wait(4)
	if my ~= token then
		return
	end

	setPhase("Travel")
	S.WindService.setActive(true)
	S.WormAI.begin(night, currentMods)
	S.ChotgorAI.begin(night)
	S.AlmasAI.begin(night, currentMods)

	local timeLeft = Config.NightLength
	local reached = false
	while my == token do
		local dt = task.wait(0.25)
		if my ~= token then
			return
		end
		timeLeft = timeLeft - dt
		S.State:SetAttribute("TimeLeft", timeLeft)

		if #S.PlayerService.alivePlayers() == 0 and #Players:GetPlayers() > 0 then
			fail(night, "Бүгд нас барлаа.")
			return
		end
		if #Players:GetPlayers() == 0 then
			toLobby()
			return
		end

		if not reached and partyInCamp(target) then
			reached = true
			setPhase("Camp")
			if target.isMonastery then
				notifyAll("Цагаан хийдэд хүрлээ! Хэнгэрэгийг хашаанд байлгаж үүр цайлга.", "good")
			else
				notifyAll("Буудалд хүрлээ! Гал асааж, гэр барь, шагай шид. Үүр цайтал тэс.", "good")
			end
		end

		if timeLeft <= 0 then
			if not partyInCamp(target) then
				fail(night, "Үүр цайхад буудалд хүрсэнгүй.")
				return
			end
			if target.isMonastery then
				if drumInMonastery() then
					win()
				else
					fail(night, "Хэнгэрэг хийдэд хүрсэнгүй.")
				end
				return
			end
			dayBreak(night)
			return
		end
	end
end

---------------------------------------------------------------- эхлүүлэх

function GameManager.requestStart(player)
	if phase() ~= "Lobby" or starting then
		return
	end
	starting = true
	for i = Config.LobbyCountdown, 1, -1 do
		S.State:SetAttribute("Countdown", i)
		task.wait(1)
		if phase() ~= "Lobby" then
			starting = false
			S.State:SetAttribute("Countdown", 0)
			return
		end
	end
	S.State:SetAttribute("Countdown", 0)
	starting = false
	assignRoles()
	S.ShagaiService.reset()
	currentMods = {}
	task.spawn(runNight, 1, false)
end

function GameManager.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.3
	Lighting.EnvironmentSpecularScale = 0.3
end

function GameManager.start()
	S.State:SetAttribute("Objective", S.MapBuilder.camps[0].center)
	lightingLobby(0.1)
	S.FireService.lightLobbyFire()

	-- тоглоом дундуур тоглогч гарвал үүрэг дахин хуваана
	Players.PlayerRemoving:Connect(function()
		task.wait(0.5)
		if GameManager.isNight() and #Players:GetPlayers() > 0 and not rolesStillCovered() then
			assignRoles()
			notifyAll("Нэг хүн гарсан тул үүргийг дахин хуваалаа.", "info")
		end
	end)
end

return GameManager
