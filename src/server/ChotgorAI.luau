-- Chotgor spirit: drawn to fires, stoves and lanterns. Its touch freezes you; it snuffs out fires.
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local ChotgorAI = {}

local S, Config, Util
local rng = Random.new()
local spirits = {}
local active = false
local night = 1
local nextSpawn = 0
local folder

local function buildSpirit(at)
	local m = Instance.new("Model")
	m.Name = "Chotgor"
	local core = Util.part({
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3.2, 3.2, 3.2),
		Color = Color3.fromRGB(10, 10, 14),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.25,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CFrame = CFrame.new(at),
		Parent = m,
	})
	for side = -1, 1, 2 do
		local eye = Util.part({
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.4, 0.4, 0.4),
			Color = Color3.fromRGB(255, 40, 30),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CFrame = core.CFrame * CFrame.new(side * 0.6, 0.4, -1.45),
			Parent = m,
		})
		eye:SetAttribute("Offset", CFrame.new(side * 0.6, 0.4, -1.45))
	end
	-- cold ghost light and a pale wisp trail so it reads across the dunes
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(120, 170, 255)
	glow.Brightness = 1.4
	glow.Range = 20
	glow.Parent = core
	local att = Instance.new("Attachment")
	att.Parent = core
	local wisp = Instance.new("ParticleEmitter")
	wisp.Texture = "rbxasset://textures/particles/smoke_main.dds"
	wisp.Color = ColorSequence.new(Color3.fromRGB(150, 190, 255))
	wisp.LightEmission = 0.8
	wisp.LightInfluence = 0
	wisp.Rate = 14
	wisp.Lifetime = NumberRange.new(1.4, 2.4)
	wisp.Speed = NumberRange.new(0.5, 2)
	wisp.SpreadAngle = Vector2.new(25, 25)
	wisp.EmissionDirection = Enum.NormalId.Back
	wisp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0.4) })
	wisp.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	wisp.Parent = att
	-- hanging tatters: a ragged cloak below the core
	for i = 1, 4 do
		local rag = Util.part({
			Name = "Rag",
			Size = Vector3.new(1.4 - i * 0.2, 2.2, 0.15),
			Color = Color3.fromRGB(14, 14, 22),
			Material = Enum.Material.Fabric,
			Transparency = 0.35 + i * 0.1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CFrame = CFrame.new(at),
			Parent = m,
		})
		rag:SetAttribute("Index", i)
	end
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(5, 5, 10))
	smoke.Rate = 25
	smoke.Lifetime = NumberRange.new(1, 2)
	smoke.Speed = NumberRange.new(0.5, 1.5)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 6) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.LightInfluence = 0
	smoke.Parent = att
	m.PrimaryPart = core
	m.Parent = folder
	Util.playSound(Config.Sounds.Chotgor, core, 0.7, true)
	return m
end

local function moveModel(sp)
	local core = sp.model.PrimaryPart
	local t = os.clock()
	-- drifting hover, a slow turn of the body, eyes that pulse
	local hover = Vector3.new(0, math.sin(t * 1.7 + sp.pos.X) * 0.5, 0)
	local cf = CFrame.lookAt(sp.pos + hover, sp.pos + hover + sp.facing) * CFrame.Angles(0, 0, math.sin(t * 0.9) * 0.12)
	core.CFrame = cf
	local pulse = 0.5 + 0.5 * math.sin(t * 5)
	for _, child in ipairs(sp.model:GetChildren()) do
		if child.Name == "Eye" then
			child.CFrame = cf * child:GetAttribute("Offset")
			child.Size = Vector3.new(0.4, 0.4, 0.4) * (0.8 + pulse * 0.5)
		elseif child.Name == "Rag" then
			local i = child:GetAttribute("Index")
			local swing = math.sin(t * 2.4 + i * 1.3) * 0.35
			child.CFrame = cf * CFrame.new((i - 2.5) * 0.7, -2.2, 0.4 + i * 0.1) * CFrame.Angles(swing, 0, swing * 0.5)
		end
	end
end

local function removeSpirit(sp, flash)
	for i, s in ipairs(spirits) do
		if s == sp then
			table.remove(spirits, i)
			break
		end
	end
	if sp.model then
		local model = sp.model
		if flash then
			for _, p in ipairs(model:GetDescendants()) do
				if p:IsA("BasePart") then
					TweenService:Create(p, TweenInfo.new(0.5), { Transparency = 1 }):Play()
				elseif p:IsA("ParticleEmitter") then
					p.Enabled = false
				end
			end
			task.delay(0.6, function()
				model:Destroy()
			end)
		else
			model:Destroy()
		end
	end
end

-- Light sources: { pos, fire?, player? }
local function lightSources()
	local list = {}
	for _, e in ipairs(S.FireService.litFires()) do
		table.insert(list, { pos = e.center + Vector3.new(0, 2, 0), fire = e })
	end
	for _, p in ipairs(S.PlayerService.activePlayers()) do
		if p:GetAttribute("LanternOn") then
			local hrp = Util.hrp(p)
			if hrp then
				table.insert(list, { pos = hrp.Position, player = p })
			end
		end
	end
	return list
end

local function maxSpirits()
	local phase = S.State:GetAttribute("Phase")
	if night == 1 and phase ~= "Camp" then
		return 0 -- night 1: only at camp
	end
	return Config.Chotgor.MaxPerNight[night] or 1
end

local function trySpawn(sources)
	if #spirits >= maxSpirits() or #sources == 0 then
		return
	end
	local phase = S.State:GetAttribute("Phase")
	-- while travelling it only comes for lantern carriers
	local candidates = {}
	for _, src in ipairs(sources) do
		if phase == "Camp" or src.player then
			table.insert(candidates, src)
		end
	end
	if #candidates == 0 then
		return
	end
	local src = candidates[rng:NextInteger(1, #candidates)]
	local a = rng:NextNumber(0, math.pi * 2)
	local d = Config.Chotgor.SpawnDistance
	local at = Util.ground(src.pos + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)) + Vector3.new(0, 3.5, 0)
	local sp = {
		pos = at,
		facing = Vector3.new(0, 0, 1),
		model = buildSpirit(at),
		noLightSince = nil,
		atFireSince = nil,
	}
	table.insert(spirits, sp)
end

local function tick(dt)
	if not active then
		return
	end
	-- Studio test switch: ServerStorage:SetAttribute("NoMonsters", true)
	if game:GetService("ServerStorage"):GetAttribute("NoMonsters") then
		return
	end
	local C = Config.Chotgor
	local now = os.clock()
	local sources = lightSources()

	if now >= nextSpawn then
		trySpawn(sources)
		local mirror = (night == 3 and S.State:GetAttribute("HasMirror")) and 1.8 or 1
		nextSpawn = now + rng:NextNumber(C.SpawnMin, C.SpawnMax) * (night == 3 and 0.7 or 1) * mirror
	end

	for i = #spirits, 1, -1 do
		local sp = spirits[i]
		-- nearest light
		local best, bestD
		for _, src in ipairs(sources) do
			local d = (src.pos - sp.pos).Magnitude
			if not bestD or d < bestD then
				best, bestD = src, d
			end
		end
		if not best then
			sp.noLightSince = sp.noLightSince or now
			if now - sp.noLightSince > C.FadeTime then
				removeSpirit(sp, true)
			end
		else
			sp.noLightSince = nil
			local diff = best.pos - sp.pos
			if diff.Magnitude > 0.5 then
				local dir = diff.Unit
				sp.pos = sp.pos + dir * math.min(C.Speed * dt, diff.Magnitude)
				local flatDir = Util.flat(dir)
				if flatDir.Magnitude > 0.01 then
					sp.facing = flatDir.Unit
				end
			end
			-- float above the ground
			local g = Util.ground(sp.pos)
			if sp.pos.Y < g.Y + 2.5 then
				sp.pos = Vector3.new(sp.pos.X, g.Y + 2.5, sp.pos.Z)
			end
			moveModel(sp)

			-- touch a player
			local struck = false
			for _, p in ipairs(S.PlayerService.activePlayers()) do
				local hrp = Util.hrp(p)
				if hrp and (hrp.Position - sp.pos).Magnitude < C.TouchRadius then
					S.Remotes.get("Jumpscare"):FireClient(p, "chotgor")
					S.PlayerService.down(p, "chotgor")
					struck = true
					break
				end
			end
			if struck then
				removeSpirit(sp, true)
			elseif best.fire and (best.pos - sp.pos).Magnitude < C.FireReach + 2 then
				sp.atFireSince = sp.atFireSince or now
				if now - sp.atFireSince > 2 then
					S.FireService.extinguish(best.fire)
					S.Remotes.get("Notify"):FireAllClients("A Chotgor spirit snuffed out the fire!", "danger")
					removeSpirit(sp, true)
				end
			else
				sp.atFireSince = nil
			end
		end
	end
end

-- Being near a spirit drains extra warmth
function ChotgorAI.drainAt(pos)
	local C = Config.Warmth
	for _, sp in ipairs(spirits) do
		if (sp.pos - pos).Magnitude < C.ChotgorDrainRadius then
			return C.ChotgorDrain
		end
	end
	return 0
end

function ChotgorAI.banishNear(pos, radius)
	local count = 0
	for i = #spirits, 1, -1 do
		local sp = spirits[i]
		if (sp.pos - pos).Magnitude < radius then
			removeSpirit(sp, true)
			count = count + 1
		end
	end
	return count
end

-- Event trap: a spirit rises at this spot
function ChotgorAI.spawnAt(at)
	if not active then
		return false
	end
	local p = Util.ground(at) + Vector3.new(0, 3.5, 0)
	table.insert(spirits, {
		pos = p,
		facing = Vector3.new(0, 0, 1),
		model = buildSpirit(p),
		noLightSince = nil,
		atFireSince = nil,
	})
	return true
end

function ChotgorAI.revealables()
	local list = {}
	for _, sp in ipairs(spirits) do
		table.insert(list, sp.model)
	end
	return list
end

function ChotgorAI.begin(n)
	night = n
	active = true
	nextSpawn = os.clock() + rng:NextNumber(Config.Chotgor.SpawnMin * 0.5, Config.Chotgor.SpawnMax * 0.5)
end

function ChotgorAI.stop()
	active = false
	for i = #spirits, 1, -1 do
		removeSpirit(spirits[i], false)
	end
end

function ChotgorAI.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	folder = Instance.new("Folder")
	folder.Name = "Spirits"
	folder.Parent = Workspace
end

function ChotgorAI.start()
	while true do
		local dt = task.wait(0.05)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[ChotgorAI] " .. tostring(err))
		end
	end
end

return ChotgorAI
