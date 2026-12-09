-- The world in motion, drawn on each client only (nothing here touches gameplay):
--   * saxaul and dead trees sway with the wind (pivot at the base, stronger in gusts)
--   * prayer flags, khadag scarves, rags and banners ripple
--   * every warm light (torches, braziers, campfires, the forge) flickers like a flame
--   * vultures circle overhead by day, bats flit at night
--   * dust devils wander across the dunes in daylight
-- Only things near the camera are animated, so cost stays flat however big the map gets.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Ambience = {}

local C
local NEAR = 240 -- studs from the camera
local sway, flutter, flicker = {}, {}, {}

local SWAY_NAMES = { Saxaul = 1, DeadTree = 0.6, Tree = 1, Shrub = 1.4 }
local FLUTTER_NAMES = { Flag = true, Khadag = true, Rag = true, Banner = true, Cloth = true, Pennant = true }

local function wind()
	local w = C.State:GetAttribute("Wind")
	return math.clamp(tonumber(w) or 0.4, 0, 1.5)
end

---------------------------------------------------------------- classification

local function classify(d)
	if d:IsA("BasePart") then
		local amp = SWAY_NAMES[d.Name]
		if amp and not d.CanCollide then
			sway[d] = { base = d.CFrame, amp = amp, h = d.Size.Y, seed = (d.Position.X * 0.13 + d.Position.Z * 0.07) % 6.28 }
			return
		end
		if FLUTTER_NAMES[d.Name] or (d.Material == Enum.Material.Fabric and math.min(d.Size.X, d.Size.Y, d.Size.Z) < 0.25 and d.Size.Magnitude < 9) then
			-- hang from the top edge of the cloth
			local top = d.CFrame * CFrame.new(0, d.Size.Y / 2, 0)
			flutter[d] = { base = d.CFrame, hinge = top, hingeToPart = top:ToObjectSpace(d.CFrame), seed = (d.Position.X * 0.31 + d.Position.Z * 0.17) % 6.28 }
		end
	elseif d:IsA("PointLight") or d:IsA("SpotLight") then
		local c = d.Color
		if c.R > c.B * 1.4 and c.R > 0.5 then
			local e = { base = d.Brightness, range = d.Range, seed = math.random() * 100, writing = false }
			flicker[d] = e
			-- the server may change a light (a fire burning down): follow its new value
			d:GetPropertyChangedSignal("Brightness"):Connect(function()
				if not e.writing then
					e.base = d.Brightness
				end
			end)
		end
	end
end

local function forget(d)
	sway[d], flutter[d], flicker[d] = nil, nil, nil
end

---------------------------------------------------------------- creatures in the sky

local birds = {}

local function makeBird(kind)
	local m = Instance.new("Model")
	m.Name = "AmbientBird"
	local dark = kind == "bat" and Color3.fromRGB(28, 24, 26) or Color3.fromRGB(46, 36, 30)
	local scale = kind == "bat" and 0.5 or 1.3
	local function part(size, color)
		local p = Instance.new("Part")
		p.Size = size * scale
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = true
		p.Parent = m
		return p
	end
	local body = part(Vector3.new(0.7, 0.5, 2.2), dark)
	local head = part(Vector3.new(0.4, 0.4, 0.5), kind == "bat" and dark or Color3.fromRGB(150, 120, 110))
	local wl = part(Vector3.new(3.2, 0.12, 1.1), dark)
	local wr = part(Vector3.new(3.2, 0.12, 1.1), dark)
	m.Parent = Workspace
	return { model = m, body = body, head = head, wl = wl, wr = wr, kind = kind, scale = scale, phase = math.random() * 6.28, radius = 40 + math.random() * 60, height = kind == "bat" and (14 + math.random() * 10) or (55 + math.random() * 35), speed = kind == "bat" and (1.2 + math.random() * 0.6) or (0.18 + math.random() * 0.08), center = nil, dir = math.random() < 0.5 and 1 or -1 }
end

local function updateBirds(dt, camPos, clock)
	local day = clock > 6.3 and clock < 18.4
	local want = day and "vulture" or "bat"
	local count = day and 3 or 5
	-- swap the flock when day turns to night and back
	if #birds > 0 and birds[1].kind ~= want then
		for _, b in ipairs(birds) do
			b.model:Destroy()
		end
		birds = {}
	end
	while #birds < count do
		table.insert(birds, makeBird(want))
	end
	local t = os.clock()
	for i, b in ipairs(birds) do
		if not b.center or (b.center - camPos).Magnitude > 160 then
			b.center = camPos + Vector3.new(math.random(-50, 50), 0, math.random(-50, 50))
		end
		b.phase = b.phase + b.speed * dt * b.dir
		local wob = b.kind == "bat" and math.sin(t * 3 + i) * 3 or math.sin(t * 0.4 + i) * 4
		-- vultures ride the thermals high over the dunes; bats stay just above head height
		local baseY = b.kind == "bat" and camPos.Y or 5
		local pos = Vector3.new(b.center.X + math.cos(b.phase) * b.radius, baseY + b.height + wob, b.center.Z + math.sin(b.phase) * b.radius)
		local ahead = Vector3.new(b.center.X + math.cos(b.phase + 0.05 * b.dir) * b.radius, pos.Y, b.center.Z + math.sin(b.phase + 0.05 * b.dir) * b.radius)
		local bank = b.dir * (b.kind == "bat" and 0.5 or 0.3)
		local cf = CFrame.lookAt(pos, ahead) * CFrame.Angles(0, 0, bank)
		-- vultures soar with a slow flap now and then; bats flap fast all the time
		local flap
		if b.kind == "bat" then
			flap = math.sin(t * 18 + i) * 0.9
		else
			local burst = math.max(0, math.sin(t * 0.35 + i * 1.7))
			flap = math.sin(t * 5 + i) * 0.45 * burst + 0.08
		end
		local s = b.scale
		b.body.CFrame = cf
		b.head.CFrame = cf * CFrame.new(0, 0.1 * s, -1.3 * s)
		b.wl.CFrame = cf * CFrame.new(-0.35 * s, 0, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(-1.6 * s, 0, 0)
		b.wr.CFrame = cf * CFrame.new(0.35 * s, 0, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(1.6 * s, 0, 0)
	end
end

---------------------------------------------------------------- dust devils

local devils = {}

local function makeDevil(pos)
	local p = Instance.new("Part")
	p.Name = "DustDevil"
	p.Size = Vector3.new(1, 1, 1)
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CFrame = CFrame.new(pos)
	local a0 = Instance.new("Attachment")
	a0.Parent = p
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(214, 176, 120))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.55), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 6) })
	e.Lifetime = NumberRange.new(2.5, 3.5)
	e.Rate = 26
	e.Speed = NumberRange.new(5, 8)
	e.SpreadAngle = Vector2.new(8, 8)
	e.EmissionDirection = Enum.NormalId.Top
	e.RotSpeed = NumberRange.new(160, 260)
	e.Rotation = NumberRange.new(0, 360)
	e.LightInfluence = 1
	e.Acceleration = Vector3.new(0, 2, 0)
	e.Parent = a0
	p.Parent = Workspace
	return { part = p, emitter = e, vel = Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)), life = 18 + math.random() * 14 }
end

local function updateDevils(dt, camPos, clock)
	local day = clock > 8 and clock < 17.5
	if day and #devils < 2 and math.random() < dt * 0.05 then
		local a = math.random() * math.pi * 2
		local r = 90 + math.random() * 70
		local ray = Workspace:Raycast(camPos + Vector3.new(math.cos(a) * r, 80, math.sin(a) * r), Vector3.new(0, -200, 0))
		if ray and ray.Instance == Workspace.Terrain then
			table.insert(devils, makeDevil(ray.Position))
		end
	end
	for i = #devils, 1, -1 do
		local d = devils[i]
		d.life = d.life - dt
		d.part.CFrame = d.part.CFrame + d.vel * dt
		if d.life < 3 or not day then
			d.emitter.Rate = 0
		end
		if d.life <= 0 then
			d.part:Destroy()
			table.remove(devils, i)
		end
	end
end

---------------------------------------------------------------- init

function Ambience.init(ctx)
	C = ctx
	for _, d in ipairs(Workspace:GetDescendants()) do
		classify(d)
	end
	Workspace.DescendantAdded:Connect(function(d)
		task.defer(classify, d) -- after the server has set its position and size
	end)
	Workspace.DescendantRemoving:Connect(forget)

	RunService.RenderStepped:Connect(function(dt)
		local cam = Workspace.CurrentCamera
		if not cam then
			return
		end
		local camPos = cam.CFrame.Position
		local t = os.clock()
		local w = wind()

		for part, e in pairs(sway) do
			if part.Parent and (part.Position - camPos).Magnitude < NEAR then
				-- two slow waves plus a gust wave: never a metronome
				local a = (math.sin(t * 0.9 + e.seed) * 0.6 + math.sin(t * 2.3 + e.seed * 1.7) * 0.25) * (0.02 + 0.05 * w) * e.amp
				local b = math.sin(t * 1.3 + e.seed * 0.5) * (0.012 + 0.03 * w) * e.amp
				local pivot = e.base * CFrame.new(0, -e.h / 2, 0)
				part.CFrame = pivot * CFrame.Angles(b, 0, a) * CFrame.new(0, e.h / 2, 0)
			end
		end

		for part, e in pairs(flutter) do
			if part.Parent and (part.Position - camPos).Magnitude < NEAR then
				local a = math.sin(t * (3 + 4 * w) + e.seed) * (0.08 + 0.25 * w)
				local b = math.sin(t * (5.3 + 3 * w) + e.seed * 2) * (0.05 + 0.12 * w)
				part.CFrame = e.hinge * CFrame.Angles(a, b * 0.5, b) * e.hingeToPart
			end
		end

		for light, e in pairs(flicker) do
			local parent = light.Parent
			if parent and parent:IsA("BasePart") and (parent.Position - camPos).Magnitude < NEAR and light.Enabled then
				-- layered noise: a slow breath, a faster lick, and a rare gutter
				local n = math.noise(t * 1.3, e.seed) * 0.5 + math.noise(t * 7, e.seed + 9) * 0.35 + math.noise(t * 19, e.seed + 3) * 0.15
				e.writing = true
				light.Brightness = math.max(0, e.base * (1 + n * 0.45))
				light.Range = e.range * (1 + n * 0.08)
				e.writing = false
			end
		end

		local clock = Lighting.ClockTime
		updateBirds(dt, camPos, clock)
		updateDevils(dt, camPos, clock)
	end)
end

return Ambience
