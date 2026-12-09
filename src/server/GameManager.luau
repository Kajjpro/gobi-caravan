-- Game flow: Lobby -> Travel -> Camp -> Dawn -> next night / Win / Retry
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")

local GameManager = {}

local S, Config, Util
local rng = Random.new()
local currentMods = {}
local snapshot = { loads = { 3, 3 }, pack = 0 }
local starting = false
local token = 0 -- bumping this stops stale night loops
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

---------------------------------------------------------------- lighting

-- The sky clock. The server never sets Lighting.ClockTime directly: it publishes a "sky leg"
-- (from-hour, to-hour, seconds, start time) and every client moves the sun, the moon and the
-- shadows along it smoothly each frame. Hours past 24 wrap into the next morning.
local function skyNow()
	local st = S.State
	local from, to = st:GetAttribute("SkyFrom"), st:GetAttribute("SkyTo")
	local dur, t0 = st:GetAttribute("SkyDur"), st:GetAttribute("SkyT0")
	if not from then
		return Lighting.ClockTime
	end
	local k = math.clamp((workspace:GetServerTimeNow() - t0) / math.max(dur, 0.01), 0, 1)
	return from + (to - from) * k
end

-- Moves the sky from where it is now (or `from`) to hour `to` over `seconds`.
local function sky(to, seconds, from)
	local now = from or (skyNow() % 24)
	while to < now do
		to = to + 24
	end
	S.State:SetAttribute("SkyFrom", now)
	S.State:SetAttribute("SkyTo", to)
	S.State:SetAttribute("SkyDur", seconds)
	S.State:SetAttribute("SkyT0", workspace:GetServerTimeNow())
	Lighting.ClockTime = now % 24 -- for anyone who joins before their client takes over
end
GameManager.sky = sky

-- The look itself (light colour, haze, clouds, grade) is drawn on each client by Grade, from the
-- clock this file sets. The server only adds how grim the night is: Gloom 0 on the first night,
-- 1 on the third, so later nights come in darker, foggier and colder.
local function setGloom(g)
	S.State:SetAttribute("Gloom", g)
end

local function lightingNight(_time, night)
	-- dusk to the small hours across the whole night: the moon rises, crosses and sinks
	sky(4.4, Config.NightLength + 30, 19.4)
	setGloom((math.clamp(night or 1, 1, 3) - 1) / 2)
end

local function lightingDawn(time)
	-- the sun comes up over the dunes, then the morning moves on slowly
	sky(6.6, (time or 5) + 6)
	local leg = S.State:GetAttribute("SkyT0")
	task.delay((time or 5) + 6, function()
		if S.State:GetAttribute("SkyT0") == leg then
			sky(8.5, 300) -- nothing else took over the sky: let the morning drift on
		end
	end)
	setGloom(0)
end

local function lightingLobby(_time)
	-- the last minutes of sunset, drawn out while the caravan gathers
	sky(18.95, 900, 18.35)
	setGloom(0)
end

-- The village afternoon slides into dusk while the caravan prepares. progress is 0..1.
function GameManager.prepLook(progress, _time)
	local p = math.clamp(progress or 0, 0, 1)
	if p <= 0.001 then
		-- afternoon to sunset across the whole village phase
		sky(18.7, Config.Chapter1.PrepSeconds, 15.2)
	end
	setGloom(0)
end

---------------------------------------------------------------- helpers

local function stopMonsters()
	S.MonsterService.clearAll()
	S.WormAI.stop()
	S.ChotgorAI.stop()
	S.AlmasAI.stop()
	S.EventService.stop()
	S.HouseService.release()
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
	local list = Players:GetPlayers()
	local done = 0
	for slot, p in ipairs(list) do
		task.spawn(function()
			S.PlayerService.spawn(p, S.MapBuilder.spawnCFrame(campIndex, slot))
			done = done + 1
		end)
	end
	-- wait until every LoadCharacter has finished (LoadCharacter replaces the Backpack)
	local t = 0
	while done < #list and t < 10 do
		t = t + task.wait(0.1)
	end
	task.wait(0.2)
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
		-- the merchant's house counts as part of the second camp
		if hrp and camp.index == 2 and S.HouseService.inside(hrp.Position) then
			return true
		end
	end
	return false
end

---------------------------------------------------------------- journey ambushes (chapter 1)

-- On the way to Camp One the pack that has been following the caravan strikes twice, at the road's
-- two landmarks (MapBuilder.landmarks): out from behind the overturned caravan, then from both
-- sides of the Wolf Teeth pass. Small, fair fights well before the siege.
local AMBUSH_SIZE = { 3, 4 }
local AMBUSH_TEXT = {
	"Something moves behind the overturned wagon. Weapons out!",
	"Eyes on both sides of the pass. Stay together!",
}

local function landmarkPos(i)
	local lm = S.MapBuilder.landmarks[i]
	local p = S.MapBuilder.routePoint(0, lm.t)
	local a = S.MapBuilder.routePoint(0, lm.t - 0.01)
	local b = S.MapBuilder.routePoint(0, lm.t + 0.01)
	local d = Vector3.new(b.X - a.X, 0, b.Y - a.Y).Unit
	return Vector3.new(p.X, 0, p.Y), d
end

local function ambush(index)
	local center, d = landmarkPos(index)
	local side = Vector3.new(-d.Z, 0, d.X)
	local n = math.max(1, math.ceil(AMBUSH_SIZE[index] * S.MonsterService.countScale()))
	notifyAll(AMBUSH_TEXT[index], "warn")
	for i = 1, n do
		local pos
		if index == 1 then
			-- out from behind the wreck, a little ahead on the road
			pos = center + side * (16 + i * 2) + d * (i * 4 - 6)
		else
			-- alternate sides of the pass, ahead of the party
			local sgn = (i % 2 == 0) and 1 or -1
			pos = center + side * sgn * 24 + d * (8 + i * 3)
		end
		S.MonsterService.spawn("Stalker", Util.ground(pos), { hunt = true })
	end
end

---------------------------------------------------------------- nights

local runNight -- forward declaration
local runPrep

-- Everything chapter 1 owns goes back to its starting state (coins, weapons, quests, fort, monsters).
local function resetChapter()
	S.VillageService.abort()
	S.SiegeService.abort()
	S.MonsterService.clearAll()
	S.LootService.clear()
	S.EconomyService.resetRun()
	S.WeaponService.resetRun()
	S.QuestService.reset()
	for _, p in ipairs(Players:GetPlayers()) do
		S.WeaponService.giveLoadout(p)
	end
end

local function toLobby()
	token = token + 1
	resetChapter()
	stopMonsters()
	S.CamelService.clear()
	S.DrumService.remove()
	S.FireService.extinguishAll()
	S.FireService.resetGers()
	S.FireService.resetSaxauls()
	S.FireService.pack = 0
	S.ShagaiService.reset()
	S.EventService.resetRun()
	S.RuinService.stop()
	S.HouseService.resetRun()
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
	S.State:SetAttribute("Retries", (S.State:GetAttribute("Retries") or 0) + 1)
	notifyAll("The caravan is lost. " .. (reason or ""), "danger")
	task.wait(Config.FailScreenTime)
	if my ~= token then
		return
	end
	-- restore the state from the start of the night
	S.FireService.pack = snapshot.pack
	task.spawn(runNight, night, true)
end

local function win()
	token = token + 1
	local my = token
	stopMonsters()
	for _, p in ipairs(S.PlayerService.alivePlayers()) do
		if p:GetAttribute("Downed") then
			S.PlayerService.revive(p)
		end
	end
	S.State:SetAttribute("RunEnd", workspace:GetServerTimeNow())
	S.State:SetAttribute("CamelsLeft", #S.CamelService.list())
	setPhase("Win")
	lightingDawn(6)
	notifyAll("The drum reached the White Monastery. The worm sleeps again!", "good")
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
	notifyAll("Dawn breaks. You survived night " .. night .. "!", "good")
	-- frozen players recover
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
		-- remember the current loads at the start of a new night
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
	-- gers are rebuilt every night
	local target = S.MapBuilder.camps[toCamp]
	S.FireService.resetGers()

	-- prophecy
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
	lightingNight(isRetry and 1 or 4, night)

	spawnAll(fromCamp)
	S.RuinService.begin(night)
	S.HouseService.begin(night)
	if not rolesStillCovered() then
		assignRoles()
	end
	S.DrumService.ensure(nil)
	S.FireService.updateFirewood()

	local title = "Night " .. night .. ": " .. Config.NightNames[night]
	if isRetry then
		title = title .. " (retry)"
	end
	notifyAll(title, "title")
	-- the very first night opens with the story card
	task.wait(4)
	if my ~= token then
		return
	end

	setPhase("Travel")
	S.WindService.setActive(true)
	S.WormAI.begin(night, currentMods)
	S.ChotgorAI.begin(night)
	S.AlmasAI.begin(night, currentMods)
	S.EventService.begin(night)
	if night == 3 and S.State:GetAttribute("HasMirror") then
		task.delay(6, function()
			notifyAll("The shaman's mirror is with you. Fewer spirits will come tonight.", "good")
		end)
	end

	local timeLeft = Config.NightLength
	local reached = false
	local ambushed = {}
	while my == token do
		local dt = task.wait(0.25)
		if my ~= token then
			return
		end
		timeLeft = timeLeft - dt
		S.State:SetAttribute("TimeLeft", timeLeft)

		if #S.PlayerService.alivePlayers() == 0 and #Players:GetPlayers() > 0 then
			fail(night, "Everyone died.")
			return
		end
		if #Players:GetPlayers() == 0 then
			toLobby()
			return
		end

		if night == 1 and not reached then
			-- the first player to reach a landmark springs its ambush
			for i = 1, #S.MapBuilder.landmarks do
				if not ambushed[i] then
					local lp = landmarkPos(i)
					for _, p in ipairs(S.PlayerService.alivePlayers()) do
						local hrp = Util.hrp(p)
						if hrp and Util.flatDist(hrp.Position, lp) < 42 then
							ambushed[i] = true
							ambush(i)
							break
						end
					end
				end
			end
		end

		if not reached and partyInCamp(target) then
			reached = true
			setPhase("Camp")
			if night == 1 then
				-- Camp One is the siege: the night timer stops, the fort fight takes over
				stopMonsters()
				S.State:SetAttribute("TimeLeft", Config.NightLength)
				-- the siege takes the rest of the night: the moon crawls toward dawn
				sky(4.3, 1500)
				notifyAll("Camp One. The waystation.", "good")
				local result = S.SiegeService.run()
				if my ~= token then
					return
				end
				if result == "won" then
					dayBreak(1)
				else
					toLobby()
				end
				return
			end
			if target.isMonastery then
				notifyAll("You reached the White Monastery! Keep the drum inside the walls until dawn.", "good")
			else
				notifyAll("Camp reached! Light the fire, build the ger, roll the shagai. Survive until dawn.", "good")
			end
		end

		if timeLeft <= 0 then
			if not partyInCamp(target) then
				fail(night, "Dawn came before you reached camp.")
				return
			end
			if target.isMonastery then
				if drumInMonastery() then
					win()
				else
					fail(night, "The drum never reached the monastery.")
				end
				return
			end
			dayBreak(night)
			return
		end
	end
end

---------------------------------------------------------------- the village (chapter 1, phase 1)

runPrep = function()
	token = token + 1
	local my = token
	stopMonsters()
	S.CamelService.clear()
	S.FireService.extinguishAll()
	resetChapter()
	S.State:SetAttribute("Night", 0)
	S.State:SetAttribute("TimeLeft", 0)
	S.State:SetAttribute("Objective", S.MapBuilder.camps[0].center)
	setPhase("Prep")
	GameManager.prepLook(0, 0.5)
	spawnAll(0)
	S.FireService.lightLobbyFire()
	notifyAll("Chapter 1: The Last Village", "title")
	task.wait(14.5)
	if my ~= token then
		return
	end
	local departed = S.VillageService.run()
	if my ~= token then
		return
	end
	if not departed then
		toLobby()
		return
	end
	runNight(1, false)
end

---------------------------------------------------------------- start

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
	S.State:SetAttribute("RunStart", workspace:GetServerTimeNow())
	S.State:SetAttribute("Deaths", 0)
	S.State:SetAttribute("Retries", 0)
	S.WormAI.resetStats()
	task.spawn(runPrep)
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
	atmosphere.Name = "Atmosphere"
	for _, extra in ipairs(Lighting:GetChildren()) do
		if extra:IsA("Atmosphere") and extra ~= atmosphere then
			extra:Destroy() -- two atmospheres blend unpredictably: keep exactly one
		end
	end
	atmosphere.Color = Color3.fromRGB(222, 184, 146)
	atmosphere.Decay = Color3.fromRGB(136, 104, 86)
	Lighting.GlobalShadows = true
	Lighting.GeographicLatitude = 43 -- the Gobi: the sun and moon cross low in the south
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.ShadowSoftness = 0.12
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(40, 36, 42)
	Lighting.OutdoorAmbient = Color3.fromRGB(104, 92, 92)
	atmosphere.Density = 0.32
	atmosphere.Offset = 0.17
	atmosphere.Haze = 1.8

	-- post effects: Grade (client) drives their values through the day
	for className, name in pairs({ ColorCorrectionEffect = "GobiGrade", BloomEffect = "GobiBloom", SunRaysEffect = "GobiRays" }) do
		if not Lighting:FindFirstChild(name) then
			local e = Instance.new(className)
			e.Name = name
			e.Parent = Lighting
		end
	end

	-- a clean, cloudless photographic sky: the real clouds are volumetric (below), lit by the sun
	local skyBox = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
	local SIDE, DOWN, UP = "rbxassetid://91458024", "rbxassetid://91457980", "rbxassetid://91458002"
	skyBox.SkyboxBk, skyBox.SkyboxFt, skyBox.SkyboxLf, skyBox.SkyboxRt = SIDE, SIDE, SIDE, SIDE
	skyBox.SkyboxDn, skyBox.SkyboxUp = DOWN, UP
	skyBox.MoonAngularSize = 7
	skyBox.SunAngularSize = 14
	skyBox.StarCount = 6000
	skyBox.CelestialBodiesShown = true
	skyBox.Parent = Lighting

	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.42
	clouds.Density = 0.55
	clouds.Color = Color3.fromRGB(255, 244, 230)
	clouds.Enabled = true
	clouds.Parent = workspace.Terrain
	S.State:SetAttribute("Gloom", 0)

	-- terrain palette, taken from the real Gobi: honey sand, rust-brown rock, packed ochre earth,
	-- near-black volcanic basalt. Warm everywhere, so the cold only comes from the night light.
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(206, 162, 106))
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(132, 98, 76))
	terrain:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(156, 122, 88)) -- camp stones: warm, so they read as packed earth and stone
	terrain:SetMaterialColor(Enum.Material.Basalt, Color3.fromRGB(64, 58, 60))
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(150, 116, 82))
end

function GameManager.start()
	-- Studio only: ServerStorage.DebugNight:Invoke(n) jumps straight to night n
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "DebugNight"
		bf.OnInvoke = function(n)
			if #Players:GetPlayers() > 0 and not Players:GetPlayers()[1]:GetAttribute("Roles") then
				assignRoles()
			end
			assignRoles()
			task.spawn(runNight, n, false)
			return true
		end
		bf.Parent = game:GetService("ServerStorage")

		-- ServerStorage.DebugPrep:Invoke() starts the village; DebugSiege:Invoke(skipTo) jumps straight to the fort
		local bp = Instance.new("BindableFunction")
		bp.Name = "DebugPrep"
		bp.OnInvoke = function()
			assignRoles()
			task.spawn(runPrep)
			return true
		end
		bp.Parent = game:GetService("ServerStorage")

		local bs = Instance.new("BindableFunction")
		bs.Name = "DebugSiege"
		bs.OnInvoke = function()
			token = token + 1
			local my = token
			assignRoles()
			stopMonsters()
			resetChapter()
			S.State:SetAttribute("Night", 1)
			S.State:SetAttribute("Objective", S.MapBuilder.camps[1].center)
			setPhase("Camp")
			lightingNight(2, 1)
			sky(4.3, 1500, 22.5)
			spawnAll(1)
			S.DrumService.ensure(nil)
			task.spawn(function()
				local result = S.SiegeService.run()
				if my ~= token then
					return
				end
				if result == "won" then
					dayBreak(1)
				else
					toLobby()
				end
			end)
			return true
		end
		bs.Parent = game:GetService("ServerStorage")
	end
	S.State:SetAttribute("Objective", S.MapBuilder.camps[0].center)
	lightingLobby(0.1)
	S.FireService.lightLobbyFire()

	-- reassign roles if someone leaves mid-game
	Players.PlayerRemoving:Connect(function()
		task.wait(0.5)
		if GameManager.isNight() and #Players:GetPlayers() > 0 and not rolesStillCovered() then
			assignRoles()
			notifyAll("A player left, so roles were reassigned.", "info")
		end
	end)
end

return GameManager
