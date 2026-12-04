-- Shaman drum (Tool), Watchman scan, Navigator marker.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")

local DrumService = {}

local S, Config, Util
local drum -- Tool
local readyAt = 0
local watchReady = {}
local pingReady = {}
local lastHolder

local function buildDrum()
	local tool = Instance.new("Tool")
	tool.Name = "Drum"
	tool.ToolTip = "Scares off spirits and the Almas. But the worm hears it!"
	tool.CanBeDropped = true
	tool.RequiresHandle = true
	tool.GripPos = Vector3.new(0, 0, -0.6)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Cylinder
	handle.Size = Vector3.new(0.5, 2.6, 2.6)
	handle.Color = Color3.fromRGB(150, 35, 30)
	handle.Material = Enum.Material.Fabric
	handle.CanCollide = true
	handle.Massless = true
	handle.Parent = tool

	local skin = Instance.new("Part")
	skin.Name = "Skin"
	skin.Shape = Enum.PartType.Cylinder
	skin.Size = Vector3.new(0.52, 2.3, 2.3)
	skin.Color = Color3.fromRGB(225, 205, 160)
	skin.Material = Enum.Material.SmoothPlastic
	skin.CanCollide = false
	skin.Massless = true
	skin.CFrame = handle.CFrame
	skin.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = skin
	weld.Parent = handle

	-- generated drum mesh replaces the simple cylinder look
	local mesh = S.Assets.mesh("DrumMesh")
	if mesh then
		handle.Transparency = 1
		skin.Transparency = 1
		mesh.Name = "DrumModel"
		mesh.Anchored = false
		mesh.Massless = true
		mesh.CFrame = handle.CFrame * CFrame.Angles(0, math.rad(90), 0)
		mesh.Parent = tool
		local w = Instance.new("WeldConstraint")
		w.Part0 = handle
		w.Part1 = mesh
		w.Parent = handle
	end

	local glow = Instance.new("PointLight")
	glow.Range = 6
	glow.Brightness = 0.3
	glow.Color = Color3.fromRGB(255, 200, 140)
	glow.Parent = handle

	tool:SetAttribute("ReadyAt", 0)

	tool.Activated:Connect(function()
		local char = tool.Parent
		local player = char and Players:GetPlayerFromCharacter(char)
		if not player or not S.PlayerService.isActive(player) then
			return
		end
		local now = os.clock()
		if now < readyAt then
			return
		end
		readyAt = now + Config.Drum.Cooldown
		tool:SetAttribute("ReadyAt", workspace:GetServerTimeNow() + Config.Drum.Cooldown)
		local at = handle.Position
		Util.playSound(Config.Sounds.Drum, handle, 1)
		S.NoiseService.addEvent(at, Config.Noise.Drum, Config.Drum.NoiseDuration)
		local banished = S.ChotgorAI.banishNear(at, Config.Drum.Radius)
		S.AlmasAI.repelNear(at, Config.Drum.Radius)
		local text = player.DisplayName .. " beat the drum!"
		if banished > 0 then
			text = text .. " A spirit fled."
		end
		S.Remotes.get("Notify"):FireAllClients(text .. " The worm probably heard that...", "warn")
	end)
	return tool
end

-- Current drum position
function DrumService.position()
	if not drum or not drum.Parent then
		return nil
	end
	local handle = drum:FindFirstChild("Handle")
	if drum.Parent:IsA("Backpack") then
		local player = drum.Parent.Parent
		local hrp = Util.hrp(player)
		return hrp and hrp.Position
	end
	return handle and handle.Position
end

function DrumService.holder()
	if not drum or not drum.Parent then
		return nil
	end
	if drum.Parent:IsA("Backpack") then
		return drum.Parent.Parent
	end
	return Players:GetPlayerFromCharacter(drum.Parent)
end

-- Drop the drum when its holder dies or leaves
function DrumService.dropFrom(player)
	if not drum or not drum.Parent then
		return
	end
	if DrumService.holder() ~= player then
		return
	end
	local hrp = Util.hrp(player)
	local at = hrp and hrp.Position or Vector3.new(0, 5, 0)
	drum.Parent = Workspace
	local handle = drum:FindFirstChild("Handle")
	if handle then
		handle.CFrame = CFrame.new(Util.ground(at) + Vector3.new(0, 2, 0))
	end
	S.Remotes.get("Notify"):FireAllClients("The drum fell on the ground! Someone has to pick it up.", "warn")
end

-- Stash the drum before respawning players
-- (LoadCharacter clears the Backpack)
function DrumService.stash()
	local h = DrumService.holder()
	if h then
		lastHolder = h
	end
	if drum and drum.Parent then
		drum.Parent = ServerStorage
	end
end

-- At the start of each night someone must hold the drum
function DrumService.ensure(preferred)
	preferred = preferred or lastHolder
	if drum and drum.Parent == nil then
		drum = nil -- rebuild it if it was destroyed
	end
	local holder = DrumService.holder()
	if holder and holder.Parent and S.PlayerService.isActive(holder) then
		return
	end
	if not drum then
		drum = buildDrum()
	end
	local target = preferred
	if not target or not S.PlayerService.isActive(target) then
		for _, p in ipairs(S.PlayerService.activePlayers()) do
			if Util.hasRole(p, "Watchman") then
				target = p
				break
			end
		end
	end
	if not target or not S.PlayerService.isActive(target) then
		target = S.PlayerService.activePlayers()[1]
	end
	if target then
		drum.Parent = target:WaitForChild("Backpack")
	end
end

function DrumService.remove()
	if drum then
		drum:Destroy()
		drum = nil
	end
	lastHolder = nil
	readyAt = 0
end

function DrumService.watch(player)
	if not Util.hasRole(player, "Watchman") or not S.PlayerService.isActive(player) then
		return
	end
	if not S.GameManager.isNight() then
		return
	end
	local now = os.clock()
	if watchReady[player] and now < watchReady[player] then
		return
	end
	watchReady[player] = now + Config.Watch.Cooldown
	player:SetAttribute("WatchReadyAt", workspace:GetServerTimeNow() + Config.Watch.Cooldown)
	local hrp = Util.hrp(player)
	local at = hrp.Position
	local R = Config.Watch.Radius
	local list = {}
	local function addAll(items)
		for _, inst in ipairs(items) do
			local p = inst:IsA("Model") and inst:GetPivot().Position or inst.Position
			if (p - at).Magnitude < R then
				table.insert(list, inst)
			end
		end
	end
	addAll(S.WormAI.revealables())
	addAll(S.ChotgorAI.revealables())
	addAll(S.AlmasAI.revealables())
	S.AlmasAI.onWatched(at, R)
	S.Remotes.get("Reveal"):FireAllClients(list, Config.Watch.Duration)
	if #list == 0 then
		S.Remotes.get("Notify"):FireAllClients(player.DisplayName .. ": nothing out there... for now.", "info")
	else
		S.Remotes.get("Notify"):FireAllClients(player.DisplayName .. " spotted " .. #list .. " threat(s)!", "warn")
	end
end

function DrumService.ping(player, position)
	if typeof(position) ~= "Vector3" then
		return
	end
	if not Util.hasRole(player, "Navigator") or not S.PlayerService.isActive(player) then
		return
	end
	local now = os.clock()
	if pingReady[player] and now < pingReady[player] then
		return
	end
	pingReady[player] = now + Config.Ping.Cooldown
	local hrp = Util.hrp(player)
	if hrp and (position - hrp.Position).Magnitude > 400 then
		return
	end
	S.Remotes.get("Ping"):FireAllClients(position, Config.Ping.Duration, player.DisplayName)
end

function DrumService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	Players.PlayerRemoving:Connect(function(p)
		watchReady[p] = nil
		pingReady[p] = nil
	end)
end

return DrumService
