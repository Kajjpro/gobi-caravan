-- Gobi Caravan: server entry point.
-- Loads every module, calls init(S), then start().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

Players.CharacterAutoLoads = false
StarterPlayer.EnableMouseLockOption = false -- Shift is used for sprinting
StarterPlayer.CharacterWalkSpeed = 12
StarterPlayer.CharacterUseJumpPower = false

local Shared = ReplicatedStorage:WaitForChild("Shared")

-- Game state (clients read these attributes)
local state = ReplicatedStorage:FindFirstChild("GameState") or Instance.new("Configuration")
state.Name = "GameState"
state:SetAttribute("Phase", "Lobby")
state:SetAttribute("Night", 0)
state:SetAttribute("TimeLeft", 0)
state:SetAttribute("Wind", "Calm")
state:SetAttribute("Firewood", 0)
state:SetAttribute("Prophecy", "Calm")
state:SetAttribute("Objective", Vector3.new(0, 0, 0))
state:SetAttribute("Countdown", 0)
state:SetAttribute("MapReady", false)
state:SetAttribute("Deaths", 0)
state:SetAttribute("Retries", 0)
state.Parent = ReplicatedStorage

local S = {
	Config = require(Shared:WaitForChild("Config")),
	Util = require(Shared:WaitForChild("Util")),
	Remotes = require(Shared:WaitForChild("Remotes")),
	Prophecy = require(Shared:WaitForChild("Prophecy")),
	Lore = require(Shared:WaitForChild("Lore")),
	State = state,
}

local ORDER = {
	"Assets",
	"MapBuilder",
	"NoiseService",
	"WindService",
	"PlayerService",
	"FireService",
	"CamelService",
	"WormAI",
	"ChotgorAI",
	"AlmasAI",
	"ShagaiService",
	"DrumService",
	"EventService",
	"RuinService",
	"HouseService",
	"GhostService",
	"EconomyService",
	"WeaponService",
	"MonsterService",
	"LootService",
	"BaseService",
	"BossService",
	"SiegeService",
	"QuestService",
	"VillageService",
	"GameManager",
}

for _, name in ipairs(ORDER) do
	S[name] = require(script:WaitForChild(name))
end
S.Economy = S.EconomyService -- short alias used by the chapter-1 services

for _, name in ipairs(ORDER) do
	local mod = S[name]
	if mod.init then
		mod.init(S)
	end
end

state:SetAttribute("MapReady", true)

for _, name in ipairs(ORDER) do
	local mod = S[name]
	if mod.start then
		task.spawn(mod.start)
	end
end

-- Studio only: ServerStorage.DebugCall:Invoke("BaseService", "build", player, "N1") calls a service function
-- on the real running module (a plain require() from a test script would get a separate copy).
if game:GetService("RunService"):IsStudio() then
	local bf = Instance.new("BindableFunction")
	bf.Name = "DebugCall"
	bf.OnInvoke = function(service, fn, ...)
		local mod = S[service]
		if not mod or type(mod[fn]) ~= "function" then
			return "no such function " .. tostring(service) .. "." .. tostring(fn)
		end
		return mod[fn](...)
	end
	bf.Parent = game:GetService("ServerStorage")
end

-- Key actions sent by clients
local lastAction = {}
S.Remotes.get("Action").OnServerEvent:Connect(function(player, action, arg)
	if type(action) ~= "string" then
		return
	end
	-- spam protection (except Voice)
	local mine = lastAction[player]
	if not mine then
		mine = {}
		lastAction[player] = mine
	end
	local now = os.clock()
	if action ~= "Voice" then
		if mine[action] and now - mine[action] < 0.25 then
			return
		end
	end
	mine[action] = now

	if action == "Voice" then
		S.PlayerService.setVoice(player, arg)
	elseif action == "Lantern" then
		S.PlayerService.toggleLantern(player)
	elseif action == "Watch" then
		S.DrumService.watch(player)
	elseif action == "Ping" then
		S.DrumService.ping(player, arg)
	elseif action == "Kneel" then
		S.CamelService.toggleKneel(player)
	elseif action == "Start" then
		S.GameManager.requestStart(player)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastAction[player] = nil
end)

print("[Gobi Caravan] server ready")
