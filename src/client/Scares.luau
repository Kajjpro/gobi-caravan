-- Scares inside the haunted ruins. They only happen on your screen (a friend
-- standing next to you may not see the same thing), which makes them feel
-- personal and lets friends doubt each other.
-- The first time you step into a dark room each night, there's a chance
-- something happens: a figure at the far wall, a candle snuffed out, footsteps
-- right behind you, or a whisper and a slammed door.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Scares = {}

local C, UI
local player = Players.LocalPlayer
local visited = {} -- zone -> true (this night)
local lastScare = -100
local lastNight = -1
local currentZone

local function inZone(zone, pos)
	local rel = zone.CFrame:PointToObjectSpace(pos)
	local h = zone.Size / 2
	return math.abs(rel.X) <= h.X and math.abs(rel.Y) <= h.Y and math.abs(rel.Z) <= h.Z
end

local function sound(id, at, volume)
	if not id or id == "" then
		return
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = at
	p.Parent = Workspace
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.7
	s.RollOffMaxDistance = 80
	s.Parent = p
	s:Play()
	task.delay(6, function()
		p:Destroy()
	end)
end

-- a tall thin shape at the far end of the room, there for a heartbeat
local function figure(zone, hrp)
	local rel = zone.CFrame:PointToObjectSpace(hrp.Position)
	local h = zone.Size / 2
	-- the point of the room furthest from you
	local far = Vector3.new(rel.X > 0 and -h.X + 2 or h.X - 2, -h.Y, rel.Z > 0 and -h.Z + 2 or h.Z - 2)
	local base = zone.CFrame:PointToWorldSpace(far)
	local look = CFrame.lookAt(base, Vector3.new(hrp.Position.X, base.Y, hrp.Position.Z))
	local m = Instance.new("Model")
	local parts = {}
	local function add(size, offset, color, material, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Size = size
		p.CFrame = look * offset
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.Parent = m
		table.insert(parts, p)
		return p
	end
	local black = Color3.fromRGB(6, 6, 8)
	add(Vector3.new(1.4, 6.5, 0.8), CFrame.new(0, 3.5, 0), black)
	add(Vector3.new(1.1, 1.1, 1.1), CFrame.new(0, 7.3, 0), black, nil, Enum.PartType.Ball)
	add(Vector3.new(0.35, 5.5, 0.35), CFrame.new(-1, 3.8, 0) * CFrame.Angles(0, 0, 0.08), black)
	add(Vector3.new(0.35, 5.5, 0.35), CFrame.new(1, 3.8, 0) * CFrame.Angles(0, 0, -0.08), black)
	for side = -1, 1, 2 do
		add(Vector3.new(0.16, 0.1, 0.05), CFrame.new(side * 0.25, 7.4, -0.55), Color3.fromRGB(255, 220, 190), Enum.Material.Neon)
	end
	m.Parent = Workspace
	sound(C.Config.Sounds.Chotgor, base, 0.35)
	task.delay(0.55, function()
		for _, p in ipairs(parts) do
			TweenService:Create(p, TweenInfo.new(0.25), { Transparency = 1 }):Play()
		end
		task.wait(0.3)
		m:Destroy()
	end)
end

local function snuffCandle(zone)
	for _, flame in ipairs(CollectionService:GetTagged("RuinCandle")) do
		if flame.Parent and inZone(zone, flame.Position) then
			local light = flame:FindFirstChildOfClass("PointLight")
			-- flicker, then out (only for you), then it comes back
			task.spawn(function()
				for _ = 1, 5 do
					flame.Transparency = 1
					if light then
						light.Enabled = false
					end
					task.wait(0.06)
					flame.Transparency = 0
					if light then
						light.Enabled = true
					end
					task.wait(0.09)
				end
				flame.Transparency = 1
				if light then
					light.Enabled = false
				end
				task.wait(8)
				flame.Transparency = 0
				if light then
					light.Enabled = true
				end
			end)
			return true
		end
	end
	return false
end

local function footsteps(hrp)
	local behind = hrp.Position - hrp.CFrame.LookVector * 5
	sound(C.Config.Sounds.Almas, behind, 0.45)
end

local function slam(hrp)
	sound(C.Config.Sounds.NightSting, hrp.Position + hrp.CFrame.RightVector * 8, 0.8)
	C.fovPunch = -10
	task.delay(0.25, function()
		C.fovPunch = 0
	end)
end

local function scare(zone, hrp)
	lastScare = os.clock()
	local roll = math.random()
	if roll < 0.4 then
		figure(zone, hrp)
	elseif roll < 0.6 and snuffCandle(zone) then
		return
	elseif roll < 0.8 then
		footsteps(hrp)
	else
		slam(hrp)
	end
end

local function check()
	local night = C.State:GetAttribute("Night") or 0
	if night ~= lastNight then
		lastNight = night
		visited = {}
	end
	local phase = C.State:GetAttribute("Phase")
	if phase ~= "Travel" and phase ~= "Camp" then
		return
	end
	local hrp = C.Util.hrp(player)
	if not hrp or player:GetAttribute("Dead") or player:GetAttribute("Downed") then
		return
	end
	local zone
	for _, z in ipairs(CollectionService:GetTagged("RuinRoom")) do
		if inZone(z, hrp.Position) then
			zone = z
			break
		end
	end
	Scares.indoors = zone ~= nil
	if zone ~= currentZone then
		currentZone = zone
		if zone and not visited[zone] then
			visited[zone] = true
			-- a pause after stepping in, so it lands when you're looking around
			if os.clock() - lastScare > 25 and math.random() < 0.5 then
				task.delay(1 + math.random() * 1.5, function()
					local h = C.Util.hrp(player)
					if h and currentZone == zone then
						scare(zone, h)
					end
				end)
			end
		end
	end
end

function Scares.init(ctx)
	C = ctx
	UI = ctx.UI
	ctx.Scares = Scares
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(check)
			if not ok then
				warn("[Scares] " .. tostring(err))
			end
		end
	end)
end

return Scares
