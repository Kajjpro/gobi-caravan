-- The Merchant: a ghost that stalks the players inside the merchant's house on night 2.
--
-- The rules are simple and the players learn them by being scared:
--   * It only moves while nobody is looking at it. Look away and it creeps closer.
--   * It walks through walls, so you cannot lock it out.
--   * Keep your lantern lit and stare at it from close by, and it recoils and vanishes for a while.
--   * If it reaches you while you aren't looking, it grabs you and you lose a lot of warmth.
-- Its footsteps and breathing are 3D sounds on the model, so you can hear which way it is coming from.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local GhostService = {}

local S, Config, Util
local model, lift
local mode = "Hidden" -- Hidden | Stalk
local nextAppear = 0
local target
local pos = Vector3.new(0, 0, 0)
local lightTime = 0 -- how long it has been held in lantern light
local announcedOnce = false
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

-- where it can appear, in the house's own coordinates (x, z)
local SPAWNS = {
	Vector3.new(0, 0, -11), -- foyer
	Vector3.new(-13, 0, -6), -- living room
	Vector3.new(13, 0, -11), -- kitchen
	Vector3.new(0, 0, 8), -- hallway
	Vector3.new(-13, 0, 12), -- dining room
	Vector3.new(13, 0, 1), -- study
}

---------------------------------------------------------------- model

local function part(m, size, offset, color, material, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = CFrame.new(offset)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = m
	return p
end

local function buildModel()
	local m = Instance.new("Model")
	m.Name = "MerchantGhost"
	local height = 7
	local mesh = S.Assets.mesh("MerchantGhost")
	if mesh then
		mesh.Anchored = true
		mesh.CanCollide = false
		mesh.CanQuery = false
		mesh.CanTouch = false
		mesh.Name = "Body"
		mesh.Parent = m
		m.PrimaryPart = mesh
		height = mesh.Size.Y
	else
		-- plain fallback: a very tall figure in a long black coat, pale face, dark eyes
		local black = Color3.fromRGB(8, 8, 10)
		local body = part(m, Vector3.new(1.7, 5.2, 0.9), Vector3.new(0, 2.6, 0), black, Enum.Material.Fabric)
		m.PrimaryPart = body
		part(m, Vector3.new(1.05, 1.3, 1), Vector3.new(0, 5.9, 0), Color3.fromRGB(226, 220, 208), Enum.Material.SmoothPlastic)
		part(m, Vector3.new(2, 0.14, 2), Vector3.new(0, 6.65, 0), black, Enum.Material.Fabric, Enum.PartType.Cylinder).Orientation = Vector3.new(0, 0, 90)
		part(m, Vector3.new(0.2, 0.34, 0.1), Vector3.new(-0.25, 6, -0.52), black)
		part(m, Vector3.new(0.2, 0.34, 0.1), Vector3.new(0.25, 6, -0.52), black)
		part(m, Vector3.new(0.3, 4.6, 0.3), Vector3.new(-1.2, 2.9, 0), black, Enum.Material.Fabric)
		part(m, Vector3.new(0.3, 4.6, 0.3), Vector3.new(1.2, 2.9, 0), black, Enum.Material.Fabric)
		height = 7
	end
	local root = m.PrimaryPart
	-- a thin cold glow so it can be seen at the edge of the dark
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(150, 190, 255)
	glow.Range = 9
	glow.Brightness = 0.5
	glow.Parent = root
	-- breathing that you can locate: low, close, wrong
	local breath = Instance.new("Sound")
	breath.Name = "Breath"
	breath.SoundId = Config.Sounds.Wind
	breath.Looped = true
	breath.Volume = 0.9
	breath.PlaybackSpeed = 0.45
	breath.RollOffMode = Enum.RollOffMode.Linear
	breath.RollOffMinDistance = 4
	breath.RollOffMaxDistance = 45
	breath.Parent = root
	breath:Play()
	CollectionService:AddTag(m, "SmoothPose")
	return m, height / 2
end

local function place(p, faceTo)
	local cf = CFrame.lookAt(p, Vector3.new(faceTo.X, p.Y, faceTo.Z)) * CFrame.new(0, 0, 0)
	local pose = cf
	model:SetAttribute("Pose", pose)
	model:PivotTo(pose)
end

---------------------------------------------------------------- helpers

local function insidePlayers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if S.PlayerService.isActive(p) and not p:GetAttribute("Downed") then
			local hrp = Util.hrp(p)
			if hrp and S.HouseService.inside(hrp.Position) then
				table.insert(list, p)
			end
		end
	end
	return list
end

-- is this player looking at the point, with nothing in the way?
local function observedBy(p, point)
	local hrp = Util.hrp(p)
	local char = p.Character
	if not hrp or not char then
		return false, math.huge
	end
	local head = char:FindFirstChild("Head")
	local origin = head and head.Position or (hrp.Position + Vector3.new(0, 1.5, 0))
	local to = point - origin
	local d = to.Magnitude
	if d > 70 or d < 0.1 then
		return false, d
	end
	local flat = Vector3.new(to.X, 0, to.Z)
	if flat.Magnitude < 0.1 then
		return true, d
	end
	if hrp.CFrame.LookVector:Dot(flat.Unit) < 0.35 then
		return false, d
	end
	rayParams.FilterDescendantsInstances = model and { char, model } or { char }
	if Workspace:Raycast(origin, to, rayParams) then
		return false, d
	end
	return true, d
end

local function floorY(frame)
	return frame.Position.Y + 0.4 + lift
end

local function hide()
	mode = "Hidden"
	target = nil
	lightTime = 0
	if model then
		model.Parent = nil
	end
end

local function tellInside(kind)
	for _, p in ipairs(insidePlayers()) do
		S.Remotes.get("House"):FireClient(p, kind)
	end
end

---------------------------------------------------------------- behaviour

local function trySpawn(players, now)
	local frame = S.HouseService.frame()
	if not frame then
		return
	end
	if not model then
		model, lift = buildModel()
	end
	local pick = {}
	for _, s in ipairs(SPAWNS) do
		local world = frame * CFrame.new(s.X, 0, s.Z)
		local p = Vector3.new(world.Position.X, floorY(frame), world.Position.Z)
		local ok = true
		local nearest = math.huge
		for _, pl in ipairs(players) do
			local seen, d = observedBy(pl, p + Vector3.new(0, 3.5, 0))
			local hrp = Util.hrp(pl)
			local flat = hrp and Util.flatDist(hrp.Position, p) or math.huge
			nearest = math.min(nearest, flat)
			if seen then
				ok = false
			end
		end
		if ok and nearest > 18 and nearest < 42 then
			table.insert(pick, p)
		end
	end
	if #pick == 0 then
		return
	end
	local p = pick[math.random(#pick)]
	pos = p
	-- the lights die for a moment, and when they return it is standing there
	tellInside("ghost_appear")
	if not announcedOnce then
		announcedOnce = true
		S.Remotes.get("Notify"):FireAllClients("Something is in the house. It only moves when you aren't looking. Hold your lantern light on it (L) to drive it off.", "warn")
	end
	mode = "Stalk"
	lightTime = 0
	local chosen = players[math.random(#players)]
	target = chosen
	task.delay(1.1, function()
		if mode == "Stalk" and model then
			place(pos, (Util.hrp(chosen) or { Position = pos + Vector3.new(0, 0, -1) }).Position)
			model.Parent = Workspace
		end
	end)
end

local function stalk(dt, players, now)
	if #players == 0 then
		hide()
		nextAppear = now + 6
		return
	end
	if not model or not model.Parent then
		return
	end
	-- it hunts whoever is nearest
	local best, bestD = nil, math.huge
	for _, pl in ipairs(players) do
		local hrp = Util.hrp(pl)
		local d = hrp and Util.flatDist(hrp.Position, pos) or math.huge
		if d < bestD then
			best, bestD = pl, d
		end
	end
	target = best
	local hrp = Util.hrp(target)
	if not hrp then
		return
	end

	local chest = pos + Vector3.new(0, 3.5, 0)
	local watched, litBy = false, nil
	for _, pl in ipairs(players) do
		local seen, d = observedBy(pl, chest)
		if seen then
			watched = true
			if pl:GetAttribute("LanternOn") and d < 24 then
				litBy = pl
			end
		end
	end

	if litBy then
		lightTime = lightTime + dt
		if lightTime >= 1.2 then
			-- recoils from the light
			S.Remotes.get("House"):FireClient(litBy, "ghost_repel")
			hide()
			nextAppear = now + 22 + math.random() * 14
			return
		end
	else
		lightTime = math.max(0, lightTime - dt * 0.5)
	end

	if not watched then
		local stage = S.State:GetAttribute("HouseStage") or 1
		local speed = 3 + math.clamp(stage, 1, 4) * 0.45
		local to = Vector3.new(hrp.Position.X - pos.X, 0, hrp.Position.Z - pos.Z)
		local dist = to.Magnitude
		if dist < 3.4 then
			-- it has you
			-- it takes a lot of warmth, but never the last of it
			local w = target:GetAttribute("Warmth") or 50
			S.PlayerService.addWarmth(target, -math.min(38, math.max(0, w - 8)))
			S.Remotes.get("House"):FireClient(target, "ghost_hit")
			hide()
			nextAppear = now + 30 + math.random() * 15
			return
		end
		pos = pos + to.Unit * speed * dt
	end
	place(pos, hrp.Position)
end

local function tick(dt)
	local now = os.clock()
	if S.State:GetAttribute("NoMonsters") then
		if model and model.Parent then
			hide()
		end
		return
	end
	local stage = S.State:GetAttribute("HouseStage") or 0
	local active = S.State:GetAttribute("HouseActive") == true and stage >= 1 and stage <= 4 and S.State:GetAttribute("Night") == 2
	if not active then
		if model and model.Parent then
			hide()
		end
		announcedOnce = announcedOnce and stage >= 1
		nextAppear = now + 18
		return
	end
	local players = insidePlayers()
	if mode == "Hidden" then
		if #players > 0 and now >= nextAppear then
			trySpawn(players, now)
			if mode == "Hidden" then
				nextAppear = now + 3
			end
		end
	else
		stalk(dt, players, now)
	end
end

function GhostService.hide()
	hide()
end

function GhostService.forceAppear()
	nextAppear = 0
end

function GhostService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	-- clients build the desert "watchers" from the same model, so share a template
	local tpl = S.Assets.mesh("MerchantGhost")
	if tpl then
		tpl.Name = "WatcherTemplate"
		tpl.Parent = game:GetService("ReplicatedStorage")
	end
end

function GhostService.start()
	nextAppear = os.clock() + 25
	while true do
		local dt = task.wait(0.1)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[GhostService] " .. tostring(err))
		end
	end
end

return GhostService
