-- Dread: the desert is not empty.
--  * Watchers: tall black figures that stand far off, facing you. They vanish the moment
--    you stare at them for a second. Sometimes one is much closer than it should be.
--  * Wandering lights that drift just out of reach and fade as you walk toward them.
--  * Whispers and a distant howl from directions where nothing is.
--  * The red candles and skull eyes along the route flicker.
-- Everything here is on your own screen only, so friends can't confirm what you saw.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Dread = {}

local C
local player = Players.LocalPlayer
local watcher -- { model, parts, born, lookT, close }
local nextWatcher = 0
local nextWhisper = 0
local wisps = {}
local flickerT = 0
local lastNight = -1

local function night()
	return C.State:GetAttribute("Night") or 0
end

local function outside(hrp)
	if C.House and C.House.inside(hrp.Position) then
		return false
	end
	if C.Scares and C.Scares.indoors then
		return false
	end
	return true
end

local function active()
	local phase = C.State:GetAttribute("Phase")
	if phase ~= "Travel" and phase ~= "Camp" then
		return false
	end
	if player:GetAttribute("Dead") or player:GetAttribute("Downed") then
		return false
	end
	return true
end

local function sound(id, at, volume, pitch)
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
	s.Volume = volume or 0.6
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 120
	s.Parent = p
	s:Play()
	task.delay(8, function()
		p:Destroy()
	end)
end

---------------------------------------------------------------- watchers

local function buildWatcher(cf)
	local m = Instance.new("Model")
	m.Name = "Watcher"
	local parts = {}
	-- the Merchant himself, dark against the sky, when the model is available
	local tpl = ReplicatedStorage:FindFirstChild("WatcherTemplate")
	if tpl then
		local mp = tpl:Clone()
		mp.Name = "WatcherBody"
		mp.Size = mp.Size * 1.2
		mp.Color = Color3.fromRGB(78, 78, 92)
		mp.CastShadow = false
		mp.CFrame = cf * CFrame.new(0, mp.Size.Y / 2, 0)
		mp.Parent = m
		m.Parent = Workspace
		return m, { mp }
	end
	local black = Color3.fromRGB(5, 5, 7)
	local function add(size, offset, color, material, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = cf * CFrame.new(offset)
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.Parent = m
		table.insert(parts, p)
		return p
	end
	-- twice a person's height, arms too long, no face
	add(Vector3.new(1.6, 7, 0.9), Vector3.new(0, 3.5, 0), black)
	add(Vector3.new(1.1, 1.3, 1.1), Vector3.new(0, 7.6, 0), black, nil, Enum.PartType.Ball)
	add(Vector3.new(0.3, 6.5, 0.3), Vector3.new(-1.1, 3.4, 0), black)
	add(Vector3.new(0.3, 6.5, 0.3), Vector3.new(1.1, 3.4, 0), black)
	for side = -1, 1, 2 do
		add(Vector3.new(0.16, 0.08, 0.05), Vector3.new(side * 0.22, 7.7, -0.56), Color3.fromRGB(255, 235, 215), Enum.Material.Neon)
	end
	m.Parent = Workspace
	return m, parts
end

local function removeWatcher(fade)
	if not watcher then
		return
	end
	local w = watcher
	watcher = nil
	if fade then
		for _, p in ipairs(w.parts) do
			TweenService:Create(p, TweenInfo.new(fade), { Transparency = 1 }):Play()
		end
		task.delay(fade + 0.1, function()
			w.model:Destroy()
		end)
	else
		w.model:Destroy()
	end
end

local function spawnWatcher(hrp, cam)
	local close = night() >= 2 and math.random() < 0.12
	local look = cam.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.1 then
		flatLook = Vector3.new(0, 0, -1)
	end
	flatLook = flatLook.Unit
	local angle, dist
	if close then
		-- much closer than it should be, and behind you
		angle = math.pi + (math.random() - 0.5) * 0.8
		dist = 26
	else
		-- most of the time in the half you can see, so you notice it
		angle = (math.random() - 0.5) * (math.random() < 0.7 and 1.6 or 5)
		dist = 90 + math.random() * 30
	end
	local dir = CFrame.Angles(0, angle, 0):VectorToWorldSpace(flatLook)
	local p = hrp.Position + dir * dist
	local g = C.Util.ground(Vector3.new(p.X, 0, p.Z))
	if (g.Y - hrp.Position.Y) > 25 or (g.Y - hrp.Position.Y) < -35 then
		return
	end
	local cf = CFrame.lookAt(g, Vector3.new(hrp.Position.X, g.Y, hrp.Position.Z))
	local m, parts = buildWatcher(cf)
	watcher = { model = m, parts = parts, born = os.clock(), lookT = 0, close = close, pos = g }
end

local function tickWatcher(dt, hrp, cam)
	local n = night()
	if n ~= lastNight then
		lastNight = n
		nextWatcher = os.clock() + 45
	end
	if watcher then
		local to = watcher.pos + Vector3.new(0, 4, 0) - cam.CFrame.Position
		local d = to.Magnitude
		local seen = to.Unit:Dot(cam.CFrame.LookVector) > (watcher.close and 0.8 or 0.93)
		if seen then
			watcher.lookT = watcher.lookT + dt
		end
		local need = watcher.close and 0.35 or 1.4
		if watcher.lookT >= need then
			if watcher.close then
				sound(C.Config.Sounds.NightSting, watcher.pos, 0.9)
			end
			removeWatcher(watcher.close and 0.05 or 0.3)
			nextWatcher = os.clock() + (n >= 3 and 40 or 60) + math.random() * 40
		elseif d < 40 and not watcher.close or os.clock() - watcher.born > 45 then
			removeWatcher(0.5)
			nextWatcher = os.clock() + 50 + math.random() * 40
		end
	elseif os.clock() >= nextWatcher then
		spawnWatcher(hrp, cam)
		nextWatcher = os.clock() + 8
	end
end

---------------------------------------------------------------- wandering lights

local function newWisp()
	local p = Instance.new("Part")
	p.Name = "Wisp"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(0.9, 0.9, 0.9)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(150, 210, 255)
	p.Transparency = 0.25
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(130, 200, 255)
	l.Range = 16
	l.Brightness = 1.6
	l.Parent = p
	p.Parent = Workspace
	return { part = p, light = l, pos = Vector3.zero, vel = Vector3.zero, seed = math.random() * 100, alpha = 0 }
end

local function placeWisp(w, hrp)
	local a = math.random() * math.pi * 2
	local d = 50 + math.random() * 30
	local g = C.Util.ground(Vector3.new(hrp.Position.X + math.cos(a) * d, 0, hrp.Position.Z + math.sin(a) * d))
	w.pos = g + Vector3.new(0, 3, 0)
	local drift = a + (math.random() - 0.5) * 1.2
	w.vel = Vector3.new(math.cos(drift), 0, math.sin(drift)) * (1.5 + math.random() * 1.5)
	w.alpha = 0
end

local function tickWisps(dt, hrp, enabled)
	local want = enabled and (night() >= 3 and 3 or 2) or 0
	while #wisps < want do
		local w = newWisp()
		placeWisp(w, hrp)
		table.insert(wisps, w)
	end
	for i = #wisps, 1, -1 do
		local w = wisps[i]
		if i > want then
			w.part:Destroy()
			table.remove(wisps, i)
		else
			local t = os.clock() + w.seed
			w.pos = w.pos + w.vel * dt
			local d = (Vector3.new(w.pos.X, 0, w.pos.Z) - Vector3.new(hrp.Position.X, 0, hrp.Position.Z)).Magnitude
			-- it slips away as you approach, and returns somewhere else
			local target = (d > 26 and d < 130) and 1 or 0
			w.alpha = w.alpha + (target - w.alpha) * math.min(1, dt * 1.6)
			if (d <= 26 and w.alpha < 0.05) or d > 140 then
				placeWisp(w, hrp)
			end
			local g = C.Util.ground(Vector3.new(w.pos.X, 0, w.pos.Z))
			w.part.Position = Vector3.new(w.pos.X, g.Y + 3 + math.sin(t * 1.3) * 0.6, w.pos.Z)
			w.part.Transparency = 1 - 0.75 * w.alpha
			w.light.Brightness = (1.2 + math.sin(t * 7) * 0.3 + (math.random() < 0.04 and -0.9 or 0)) * w.alpha
		end
	end
end

---------------------------------------------------------------- whispers

local function tickWhispers(hrp)
	if os.clock() < nextWhisper then
		return
	end
	local n = night()
	nextWhisper = os.clock() + math.max(14, 55 - n * 10) + math.random() * 25
	local a = math.random() * math.pi * 2
	local at = hrp.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * (14 + math.random() * 8)
	if math.random() < 0.65 then
		sound(C.Config.Sounds.Wind, at, 0.7, 0.4 + math.random() * 0.1)
	else
		sound(C.Config.Sounds.Howl, hrp.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * 90, 0.35, 0.6)
	end
end

---------------------------------------------------------------- flicker

local function tickFlicker(hrp)
	for _, l in ipairs(CollectionService:GetTagged("EerieFlicker")) do
		local parent = l.Parent
		if parent and parent:IsA("BasePart") and (parent.Position - hrp.Position).Magnitude < 90 then
			local base = l:GetAttribute("Base") or 1
			local r = math.random()
			l.Brightness = base * ((r < 0.06) and 0.1 or (0.8 + math.random() * 0.35))
		end
	end
end

---------------------------------------------------------------- init

function Dread.init(ctx)
	C = ctx
	RunService.Heartbeat:Connect(function(dt)
		local hrp = C.Util.hrp(player)
		local cam = Workspace.CurrentCamera
		if not hrp or not cam then
			return
		end
		local ok = active() and outside(hrp)
		if not ok then
			if watcher then
				removeWatcher(0.2)
			end
			tickWisps(dt, hrp, false)
			return
		end
		local good, err = pcall(function()
			tickWatcher(dt, hrp, cam)
			tickWisps(dt, hrp, C.State:GetAttribute("Phase") == "Travel")
			tickWhispers(hrp)
			flickerT = flickerT + dt
			if flickerT > 0.09 then
				flickerT = 0
				tickFlicker(hrp)
			end
		end)
		if not good then
			warn("[Dread] " .. tostring(err))
		end
	end)
end

return Dread
