-- Players: warmth, noise, freezing, death, carrying, lantern, breath steam.
local Players = game:GetService("Players")

local PlayerService = {}

local S, Config, Util
local voice = {} -- [player] = { level, time }
local reviveProgress = {} -- [player] = seconds

local function setAttr(player, k, v)
	player:SetAttribute(k, v)
end

local function defaults(player)
	setAttr(player, "Warmth", Config.Warmth.Max)
	setAttr(player, "Noise", 0)
	setAttr(player, "Downed", false)
	setAttr(player, "DownedUntil", 0)
	setAttr(player, "Dead", false)
	setAttr(player, "LanternOn", false)
	setAttr(player, "Carrying", 0)
	setAttr(player, "CarriedBy", 0)
	setAttr(player, "OnRock", false)
	setAttr(player, "ReviveProgress", 0)
	setAttr(player, "Swallowed", false)
	if player:GetAttribute("Roles") == nil then
		setAttr(player, "Roles", "")
	end
end

---------------------------------------------------------------- player lists

-- Alive, not frozen, with a character
function PlayerService.activePlayers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local hum = Util.humanoid(p)
		if hum and hum.Health > 0 and not p:GetAttribute("Dead") and not p:GetAttribute("Downed") and not p:GetAttribute("Swallowed") and Util.hrp(p) then
			table.insert(list, p)
		end
	end
	return list
end

-- Alive players (frozen ones included)
function PlayerService.alivePlayers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local hum = Util.humanoid(p)
		if hum and hum.Health > 0 and not p:GetAttribute("Dead") and Util.hrp(p) then
			table.insert(list, p)
		end
	end
	return list
end

function PlayerService.isActive(p)
	local hum = Util.humanoid(p)
	return hum ~= nil and hum.Health > 0 and not p:GetAttribute("Dead") and not p:GetAttribute("Downed") and not p:GetAttribute("Swallowed") and Util.hrp(p) ~= nil
end

local function byUserId(id)
	if not id or id == 0 then
		return nil
	end
	return Players:GetPlayerByUserId(id)
end

---------------------------------------------------------------- carrying

local function setCarriedPhysics(char, carried)
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if carried then
				if part:GetAttribute("OrigCollide") == nil then
					part:SetAttribute("OrigCollide", part.CanCollide)
				end
				part.Massless = true
				part.CanCollide = false
			else
				part.Massless = false
				local orig = part:GetAttribute("OrigCollide")
				if orig ~= nil then
					part.CanCollide = orig
				end
			end
		end
	end
end

function PlayerService.drop(downed)
	local carrier = byUserId(downed:GetAttribute("CarriedBy"))
	setAttr(downed, "CarriedBy", 0)
	if carrier then
		setAttr(carrier, "Carrying", 0)
	end
	local hrp = Util.hrp(downed)
	if hrp then
		local weld = hrp:FindFirstChild("CarryWeld")
		if weld then
			weld:Destroy()
		end
		local char = downed.Character
		if char then
			setCarriedPhysics(char, false)
		end
		local carrierHrp = Util.hrp(carrier)
		if carrierHrp then
			local g = Util.ground(carrierHrp.Position - carrierHrp.CFrame.LookVector * 3)
			hrp.CFrame = CFrame.new(g + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		end
		pcall(function()
			hrp:SetNetworkOwner(downed)
		end)
		local prompt = hrp:FindFirstChild("CarryPrompt")
		if prompt then
			prompt.ActionText = "Carry"
		end
	end
end

local function pickUp(carrier, downed)
	local cHrp, dHrp = Util.hrp(carrier), Util.hrp(downed)
	if not cHrp or not dHrp or not downed.Character then
		return
	end
	setCarriedPhysics(downed.Character, true)
	dHrp.CFrame = cHrp.CFrame * CFrame.new(0, 0.6, 1.4) * CFrame.Angles(0, 0, math.pi / 2)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld"
	weld.Part0 = cHrp
	weld.Part1 = dHrp
	weld.Parent = dHrp
	pcall(function()
		dHrp:SetNetworkOwner(carrier)
	end)
	setAttr(carrier, "Carrying", downed.UserId)
	setAttr(downed, "CarriedBy", carrier.UserId)
	local prompt = dHrp:FindFirstChild("CarryPrompt")
	if prompt then
		prompt.ActionText = "Put down"
	end
end

local function onCarryPrompt(owner, who)
	if who == owner or not owner:GetAttribute("Downed") then
		return
	end
	local carriedBy = owner:GetAttribute("CarriedBy")
	if carriedBy == who.UserId then
		PlayerService.drop(owner)
	elseif carriedBy == 0 and PlayerService.isActive(who) and (who:GetAttribute("Carrying") or 0) == 0 then
		pickUp(who, owner)
	end
end

local function releaseRelations(player)
	if (player:GetAttribute("CarriedBy") or 0) ~= 0 then
		PlayerService.drop(player)
	end
	local carried = byUserId(player:GetAttribute("Carrying"))
	if carried then
		PlayerService.drop(carried)
	end
	setAttr(player, "Carrying", 0)
end

---------------------------------------------------------------- freezing / death

function PlayerService.down(player, cause)
	if not PlayerService.isActive(player) or not S.GameManager.isNight() then
		return
	end
	releaseRelations(player)
	setAttr(player, "Downed", true)
	setAttr(player, "DownCause", cause or "cold")
	setAttr(player, "DownedUntil", workspace:GetServerTimeNow() + Config.Warmth.DownedTime)
	setAttr(player, "Warmth", 0)
	reviveProgress[player] = 0
	local hum = Util.humanoid(player)
	if hum then
		hum.WalkSpeed = 0
		hum.PlatformStand = true
	end
	local hrp = Util.hrp(player)
	local prompt = hrp and hrp:FindFirstChild("CarryPrompt")
	if prompt then
		prompt.Enabled = true
		prompt.ActionText = "Carry"
	end
	local why = "froze"
	if cause == "chotgor" then
		why = "was frozen by a spirit"
	elseif cause == "almas" then
		why = "was taken down by the Almas"
	elseif cause == "fake" then
		why = "trusted the wrong friend"
	end
	S.Remotes.get("Notify"):FireAllClients(player.DisplayName .. " " .. why .. "! Carry them to a fire.", "danger")
end

function PlayerService.revive(player)
	if not player:GetAttribute("Downed") then
		return
	end
	releaseRelations(player)
	setAttr(player, "Downed", false)
	setAttr(player, "Warmth", Config.Warmth.ReviveWarmth)
	setAttr(player, "ReviveProgress", 0)
	reviveProgress[player] = 0
	local hum = Util.humanoid(player)
	if hum then
		hum.PlatformStand = false
		hum.WalkSpeed = Config.WalkSpeed
		hum.Health = math.max(hum.Health, Config.Combat.ReviveHealth)
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	local hrp = Util.hrp(player)
	local prompt = hrp and hrp:FindFirstChild("CarryPrompt")
	if prompt then
		prompt.Enabled = false
	end
	S.Remotes.get("Notify"):FireAllClients(player.DisplayName .. " is back on their feet.", "good")
end

function PlayerService.kill(player, cause)
	local hum = Util.humanoid(player)
	player:SetAttribute("DeathCause", cause or "")
	if hum and hum.Health > 0 then
		hum.Health = 0
	end
end

local function onDied(player)
	releaseRelations(player)
	S.DrumService.dropFrom(player)
	if S.GameManager.isNight() then
		S.State:SetAttribute("Deaths", (S.State:GetAttribute("Deaths") or 0) + 1)
	end
	setAttr(player, "Dead", true)
	setAttr(player, "Downed", false)
	setAttr(player, "LanternOn", false)
	setAttr(player, "Noise", 0)
	local cause = player:GetAttribute("DeathCause") or ""
	local text = player.DisplayName .. " died."
	if cause == "worm" then
		text = player.DisplayName .. " was swallowed by the worm."
	elseif cause == "cold" then
		text = player.DisplayName .. " froze to death."
	end
	S.Remotes.get("Notify"):FireAllClients(text, "danger")
end

---------------------------------------------------------------- character setup

local function addBreath(char)
	local head = char:WaitForChild("Head", 5)
	if not head then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "BreathAttachment"
	att.Position = Vector3.new(0, -0.2, -0.6)
	att.Parent = head
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Breath"
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Rate = 2
	pe.Lifetime = NumberRange.new(0.8, 1.3)
	pe.Speed = NumberRange.new(1.2, 2.2)
	pe.SpreadAngle = Vector2.new(15, 15)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	pe.Color = ColorSequence.new(Color3.fromRGB(235, 240, 245))
	pe.LightInfluence = 1
	pe.Parent = att
end

local function onCharacterAdded(player, char)
	local hum = char:WaitForChild("Humanoid", 10)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if not hum or not hrp then
		return
	end
	hum.WalkSpeed = Config.WalkSpeed
	hum.BreakJointsOnDeath = false
	hum.MaxHealth = Config.Combat.PlayerHealth
	hum.Health = Config.Combat.PlayerHealth

	local light = Instance.new("PointLight")
	light.Name = "Lantern"
	light.Range = 20
	light.Brightness = 1.4
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Shadows = true
	light.Enabled = player:GetAttribute("LanternOn") == true
	light.Parent = hrp

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CarryPrompt"
	prompt.ActionText = "Carry"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = hrp
	prompt.Triggered:Connect(function(who)
		onCarryPrompt(player, who)
	end)

	hum.Died:Connect(function()
		onDied(player)
	end)

	task.spawn(addBreath, char)
end

-- Respawn a player at a given CFrame
function PlayerService.spawn(player, cframe)
	if not player.Parent then
		return
	end
	releaseRelations(player)
	defaults(player)
	player:SetAttribute("DeathCause", "")
	reviveProgress[player] = 0
	local ok, err = pcall(function()
		player:LoadCharacter()
	end)
	if not ok then
		warn("[PlayerService] LoadCharacter: " .. tostring(err))
		return
	end
	local char = player.Character
	if char then
		local hrp = char:WaitForChild("HumanoidRootPart", 10)
		if hrp then
			char:PivotTo(cframe)
		end
	end
end

function PlayerService.toggleLantern(player)
	if not PlayerService.isActive(player) then
		return
	end
	local on = not player:GetAttribute("LanternOn")
	setAttr(player, "LanternOn", on)
	local hrp = Util.hrp(player)
	local light = hrp and hrp:FindFirstChild("Lantern")
	if light then
		light.Enabled = on
	end
end

---------------------------------------------------------------- combat damage (monsters hurt players here)

local lastHurt = {} -- [player] = os.clock()

-- Health reaching zero never kills outright: at night the player is downed (a teammate can revive
-- them at a fire or the fort hearth); in the village they are carried back to the square.
function PlayerService.damage(player, amount, cause)
	if not PlayerService.isActive(player) or amount <= 0 then
		return
	end
	local hum = Util.humanoid(player)
	if not hum then
		return
	end
	lastHurt[player] = os.clock()
	S.Remotes.get("Combat"):FireClient(player, "Hurt", amount)
	local left = hum.Health - amount
	if left > 0.5 then
		hum.Health = left
		return
	end
	hum.Health = 1
	if S.GameManager.isNight() then
		PlayerService.down(player, cause or "monster")
	else
		S.Remotes.get("Notify"):FireClient(player, "You were knocked out. Someone dragged you back to the village.", "danger")
		task.delay(1.2, function()
			if player.Parent and not player:GetAttribute("Dead") then
				PlayerService.spawn(player, S.MapBuilder.spawnCFrame(0, 1))
			end
		end)
	end
end

function PlayerService.heal(player, amount)
	local hum = Util.humanoid(player)
	if hum and hum.Health > 0 and not player:GetAttribute("Downed") then
		hum.Health = math.min(hum.MaxHealth, hum.Health + amount)
	end
end

function PlayerService.setVoice(player, level)
	if type(level) ~= "number" or level ~= level then
		return
	end
	voice[player] = { level = math.clamp(level, 0, 1), time = os.clock() }
end

function PlayerService.addWarmth(player, amount)
	local w = (player:GetAttribute("Warmth") or 0) + amount
	setAttr(player, "Warmth", math.clamp(w, 0, Config.Warmth.Max))
end

---------------------------------------------------------------- simulation

local function voiceNoise(player)
	local v = voice[player]
	if not v or os.clock() - v.time > 0.6 then
		return 0
	end
	local N = Config.Noise
	local t = (v.level - N.VoiceThreshold) / (N.VoiceFull - N.VoiceThreshold)
	return math.clamp(t, 0, 1) * N.VoiceMax
end

local function tickPlayer(player, dt, night, mods)
	local hrp = Util.hrp(player)
	if not hrp then
		return
	end
	local W, N = Config.Warmth, Config.Noise

	if player:GetAttribute("Downed") then
		setAttr(player, "Noise", 0)
		-- revive next to a fire or stove
		if S.FireService.isReviveZone(hrp.Position) or S.HouseService.isReviveZone(hrp.Position) or (S.BaseService and S.BaseService.isReviveZone(hrp.Position)) then
			reviveProgress[player] = (reviveProgress[player] or 0) + dt
			setAttr(player, "ReviveProgress", reviveProgress[player] / W.ReviveTime)
			if reviveProgress[player] >= W.ReviveTime then
				PlayerService.revive(player)
			end
		else
			reviveProgress[player] = 0
			setAttr(player, "ReviveProgress", 0)
			if workspace:GetServerTimeNow() > (player:GetAttribute("DownedUntil") or 0) then
				PlayerService.kill(player, "cold")
			end
		end
		return
	end

	-- noise
	local vel = hrp.AssemblyLinearVelocity
	local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local onRock = Util.isSafeAt(hrp.Position)
	setAttr(player, "OnRock", onRock)
	local steps = 0
	if speed > 16 then
		steps = N.Sprint
	elseif speed > 8 then
		steps = N.Walk
	elseif speed > 1 then
		steps = N.Crouch
	end
	if onRock then
		steps = 0
	end
	local noise = math.max(steps, voiceNoise(player))
	if (player:GetAttribute("Carrying") or 0) ~= 0 and not onRock then
		noise = noise + N.Carry
	end
	-- a heavy pack of iron and wood rattles with every step
	if steps > 0 and S.Economy and S.Economy.packTotal(player) >= N.HeavyPack then
		noise = noise + N.PackRattle
	end
	noise = noise * S.EventService.noiseMult()
	if S.WindService.isGust() then
		noise = noise * N.GustMult
	end
	setAttr(player, "Noise", math.floor(noise + 0.5))

	-- warmth
	if not night then
		setAttr(player, "Warmth", W.Max)
		return
	end
	local pos = hrp.Position
	local gain = S.FireService.warmthGainAt(pos)
	if S.BaseService then
		gain = math.max(gain, S.BaseService.warmthAt(pos))
	end
	local drain = W.BaseDrain[math.clamp(S.State:GetAttribute("Night"), 1, 3)] * (mods.ColdMult or 1) * S.EventService.coldMult() * S.HouseService.shelterMult(hrp.Position)
	if S.WindService.isGust() then
		drain = drain * W.GustDrainMult
	end
	if speed > 16 then
		drain = drain * W.SprintDrainMult
	end
	local reduce = 0
	if S.CamelService.nearCamel(pos, W.CamelRadius) then
		reduce = reduce + W.CamelReduce
	end
	local friends = 0
	for _, other in ipairs(PlayerService.activePlayers()) do
		if other ~= player then
			local ohrp = Util.hrp(other)
			if ohrp and (ohrp.Position - pos).Magnitude < W.FriendRadius then
				friends = friends + 1
			end
		end
	end
	reduce = reduce + math.min(friends, W.FriendMax) * W.FriendReduce
	if player:GetAttribute("LanternOn") then
		reduce = reduce + W.LanternReduce
	end
	local delta
	if gain > 0 then
		delta = gain
	else
		delta = -math.max(drain - reduce, 0.2)
	end
	delta = delta - S.ChotgorAI.drainAt(pos)
	PlayerService.addWarmth(player, delta * dt)
	if (player:GetAttribute("Warmth") or 0) <= 0 then
		PlayerService.down(player, "cold")
	end
end

function PlayerService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
end

function PlayerService.start()
	local function onPlayerAdded(player)
		defaults(player)
		player.CharacterAdded:Connect(function(char)
			onCharacterAdded(player, char)
		end)
		if S.State:GetAttribute("Phase") == "Lobby" then
			PlayerService.spawn(player, S.MapBuilder.spawnCFrame(0, #Players:GetPlayers()))
		else
			-- joined mid-game: wait for the next night
			setAttr(player, "Dead", true)
			S.Remotes.get("Notify"):FireClient(player, "A game is in progress. You will join next night.", "info")
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player)
		releaseRelations(player)
		S.DrumService.dropFrom(player)
		voice[player] = nil
		reviveProgress[player] = nil
	end)

	local acc = 0
	while true do
		local dt = task.wait(0.2)
		acc = acc + dt
		local night = S.GameManager.isNight()
		local mods = S.GameManager.modifiers()
		for _, player in ipairs(Players:GetPlayers()) do
			local hum = Util.humanoid(player)
			if hum and hum.Health > 0 and not player:GetAttribute("Dead") then
				if not player:GetAttribute("Downed") and hum.Health < hum.MaxHealth and os.clock() - (lastHurt[player] or -99) > Config.Combat.RegenDelay then
					hum.Health = math.min(hum.MaxHealth, hum.Health + Config.Combat.RegenRate * dt)
				end
				local ok, err = pcall(tickPlayer, player, dt, night, mods)
				if not ok then
					warn("[PlayerService] " .. tostring(err))
				end
			end
		end
	end
end

return PlayerService
