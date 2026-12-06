-- Death Worm: moves under the sand and hunts by sound. Cannot surface through rock.
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local WormAI = {}

local S, Config, Util
local rng = Random.new()

local state = "Off" -- Off, Wander, Hunt, Telegraph, Cooldown
local pos = Vector3.new(0, 0, 0)
local goal
local goalSince = 0
local lastHeard = 0
local target -- the noise source it is chasing
local lockPos
local stateUntil = 0
local marker
local mods = {}
local lastCamelWarn = -100
local W -- worm numbers for the current night (base config plus per-night overrides)

local function setState(s)
	state = s
	if marker then
		marker:SetAttribute("State", s)
	end
end

local function makeMarker()
	local m = Util.part({
		Name = "WormMarker",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 10, 10),
		Color = Color3.fromRGB(170, 135, 90),
		Material = Enum.Material.Sand,
		Transparency = 0.35,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	local att = Instance.new("Attachment")
	att.Parent = m
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(190, 155, 110))
	dust.Rate = 12
	dust.Lifetime = NumberRange.new(0.8, 1.5)
	dust.Speed = NumberRange.new(2, 5)
	dust.SpreadAngle = Vector2.new(60, 60)
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	dust.Parent = att
	return m
end

local function placeMarker()
	if marker and marker.Parent then
		marker.CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	end
end

local function partyCenter()
	local sum, n = Vector3.new(0, 0, 0), 0
	for _, p in ipairs(S.PlayerService.activePlayers()) do
		local hrp = Util.hrp(p)
		if hrp then
			sum = sum + hrp.Position
			n = n + 1
		end
	end
	if n == 0 then
		return nil
	end
	return sum / n
end

local function clampToMap(p)
	local h = Config.Map.HalfWidth - 12
	return Vector3.new(math.clamp(p.X, -h, h), p.Y, math.clamp(p.Z, -130, 1390))
end

local function canBe(p)
	return not Util.isSafeAt(p)
end

local function stepToward(g, speed, dt)
	local diff = Util.flat(g - pos)
	local dist = diff.Magnitude
	if dist < 0.5 then
		return true
	end
	local dir = diff.Unit
	local step = math.min(speed * dt, dist)
	for _, ang in ipairs({ 0, 35, -35, 70, -70, 110, -110 }) do
		local d = CFrame.Angles(0, math.rad(ang), 0) * dir
		local np = clampToMap(pos + d * step)
		if canBe(np + d * 3) then
			pos = Util.ground(np)
			return false
		end
	end
	return false -- rock in every direction: wait
end

local function pickWanderGoal()
	local c = partyCenter() or pos
	for _ = 1, 8 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(45, 90)
		local g = clampToMap(c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		if canBe(g) then
			goal = Util.ground(g)
			goalSince = os.clock()
			return
		end
	end
	goal = pos
	goalSince = os.clock()
end

local function sourceOnRock(src)
	if src.kind == "player" then
		return src.player:GetAttribute("OnRock") == true
	end
	return Util.isSafeAt(src.pos)
end

local function listen()
	local best, bestScore = nil, 0
	for _, src in ipairs(S.NoiseService.getSources()) do
		if not sourceOnRock(src) then
			local d = Util.flatDist(src.pos, pos)
			if d < W.HearRange then
				local perceived = src.level * (1 - d / W.HearRange)
				if src.kind ~= "event" then
					perceived = perceived * S.EventService.wormHearMult()
				end
				if perceived >= W.HearThreshold and perceived > bestScore then
					best, bestScore = src, perceived
				end
			end
		end
	end
	return best
end

local function emergeVisual(at)
	local folder = Instance.new("Model")
	folder.Name = "WormBody"
	local parts = {}
	local sizes = { 8, 7.4, 6.8, 6.2, 5.6, 5 }
	for i, s in ipairs(sizes) do
		local seg = Util.part({
			Name = "Segment",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(s, s, s),
			Position = at + Vector3.new(0, -34 + i * 4.5, 0),
			Color = Color3.fromRGB(178 - i * 6, 92 - i * 3, 88 - i * 3),
			Material = Enum.Material.Plastic,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
		table.insert(parts, seg)
	end
	local topY = -34 + #sizes * 4.5
	local head = S.Assets.mesh("Worm")
	if head then
		-- face the nearest player, mouth tilted up and toward them
		local look = Vector3.new(0, 0, -1)
		local nearest, nd
		for _, p in ipairs(S.PlayerService.alivePlayers()) do
			local hrp = Util.hrp(p)
			if hrp then
				local d = Util.flatDist(hrp.Position, at)
				if not nd or d < nd then
					nearest, nd = hrp, d
				end
			end
		end
		if nearest then
			local f = Util.flat(nearest.Position - at)
			if f.Magnitude > 0.1 then
				look = f.Unit
			end
		end
		local base = CFrame.lookAt(at, at + look)
		head.CFrame = base * CFrame.new(0, topY + head.Size.Y * 0.45, 0) * CFrame.Angles(math.rad(35), 0, 0)
		head.Parent = folder
		table.insert(parts, head)
		local maw = Instance.new("PointLight")
		maw.Color = Color3.fromRGB(255, 60, 40)
		maw.Brightness = 3
		maw.Range = 16
		maw.Parent = head
	else
		local mouth = Util.part({
			Name = "Mouth",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(3.6, 3.6, 3.6),
			Position = at + Vector3.new(0, topY + 2, 0),
			Color = Color3.fromRGB(40, 0, 0),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
		table.insert(parts, mouth)
	end
	folder.Parent = Workspace

	-- sand burst
	local burst = Util.part({
		Name = "SandBurst",
		Size = Vector3.new(1, 1, 1),
		Position = at,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = Workspace,
	})
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(195, 160, 110))
	pe.Rate = 0
	pe.Speed = NumberRange.new(15, 30)
	pe.SpreadAngle = Vector2.new(80, 80)
	pe.Lifetime = NumberRange.new(1, 2)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.Acceleration = Vector3.new(0, -20, 0)
	pe.Parent = burst
	pe:Emit(90)
	local chunks = Instance.new("ParticleEmitter")
	chunks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	chunks.Color = ColorSequence.new(Color3.fromRGB(150, 120, 80))
	chunks.Rate = 0
	chunks.Speed = NumberRange.new(30, 55)
	chunks.SpreadAngle = Vector2.new(35, 35)
	chunks.EmissionDirection = Enum.NormalId.Top
	chunks.Lifetime = NumberRange.new(1.2, 1.8)
	chunks.Size = NumberSequence.new(0.6)
	chunks.Acceleration = Vector3.new(0, -60, 0)
	chunks.Parent = burst
	chunks:Emit(40)
	Util.playSound(Config.Sounds.WormEmerge, burst, 1)

	-- shockwave ring racing outward over the sand
	local ring = Util.part({
		Name = "Shockwave",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 6, 6),
		CFrame = CFrame.new(at + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(200, 165, 115),
		Material = Enum.Material.Sand,
		Transparency = 0.3,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = Workspace,
	})
	TweenService:Create(ring, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.4, 70, 70),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 1.2)

	-- the body whips up from the base to the head in a wave, not all at once
	local n = #parts
	for i, p in ipairs(parts) do
		local delay = (i - 1) * 0.045
		task.delay(delay, function()
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					CFrame = p.CFrame + Vector3.new(0, 30, 0),
				}):Play()
			end
		end)
	end
	-- the head snaps down toward its prey at the top of the rise
	if head then
		task.delay(0.85, function()
			if head.Parent then
				TweenService:Create(head, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					CFrame = head.CFrame * CFrame.Angles(math.rad(-50), 0, 0) + Vector3.new(0, -2, 0),
				}):Play()
			end
		end)
	end
	task.delay(1.5, function()
		for i, p in ipairs(parts) do
			task.delay((n - i) * 0.035, function()
				if p.Parent then
					TweenService:Create(p, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						CFrame = p.CFrame - Vector3.new(0, 40, 0),
					}):Play()
				end
			end)
		end
		task.wait(1.1)
		folder:Destroy()
		task.wait(2)
		burst:Destroy()
	end)
end

local function emerge(at)
	emergeVisual(at)
	local R = W.KillRadius
	for _, p in ipairs(S.PlayerService.alivePlayers()) do
		local hrp = Util.hrp(p)
		if hrp and Util.flatDist(hrp.Position, at) < R and not p:GetAttribute("OnRock") and not Util.isSafeAt(hrp.Position) then
			S.Remotes.get("Jumpscare"):FireClient(p, "worm")
			S.PlayerService.kill(p, "worm")
		end
	end
	for _, camel in ipairs(S.CamelService.list()) do
		if Util.flatDist(camel.position, at) < R + 2 and not Util.isSafeAt(camel.position) then
			S.CamelService.kill(camel, "worm")
		end
	end
end

local function targetPos(src)
	if not src then
		return nil
	end
	if src.kind == "player" then
		local hrp = Util.hrp(src.player)
		return hrp and hrp.Position
	elseif src.kind == "camel" then
		return src.camel.position
	end
	return src.pos
end

local function tick(dt)
	if state == "Off" then
		return
	end
	local now = os.clock()

	if state == "Telegraph" then
		-- ground is shaking: players can still escape
		pos = pos:Lerp(lockPos, math.min(1, dt * 4))
		placeMarker()
		-- the mound swells and churns as the strike gets closer
		if marker and marker.Parent then
			local t = 1 - math.clamp((stateUntil - now) / W.TelegraphTime, 0, 1)
			local s = 10 + t * 8 + math.sin(now * 28) * 0.8
			marker.Size = Vector3.new(0.6 + t * 1.4, s, s)
			local dust = marker:FindFirstChild("Attachment") and marker.Attachment:FindFirstChild("Dust")
			if dust then
				dust.Rate = 12 + t * 90
			end
		end
		if now >= stateUntil then
			emerge(lockPos)
			setState("Cooldown")
			stateUntil = now + W.Cooldown
		end
		return
	end

	if state == "Cooldown" then
		if now >= stateUntil then
			local a = rng:NextNumber(0, math.pi * 2)
			local np = clampToMap(pos + Vector3.new(math.cos(a) * 25, 0, math.sin(a) * 25))
			if canBe(np) then
				pos = Util.ground(np)
			end
			target = nil
			pickWanderGoal()
			setState("Wander")
		end
		if marker then
			marker.Size = Vector3.new(0.6, 10, 10)
			local dust = marker:FindFirstChild("Attachment") and marker.Attachment:FindFirstChild("Dust")
			if dust then
				dust.Rate = 12
			end
		end
		placeMarker()
		return
	end

	local heard = listen()
	if heard then
		if state == "Wander" and mods.WormVision then
			S.Remotes.get("WormVision"):FireAllClients(pos)
		end
		if heard.kind == "camel" and not heard.camel.lost and (state ~= "Hunt" or target == nil or target.kind ~= "camel") and now - lastCamelWarn > 20 then
			lastCamelWarn = now
			S.Remotes.get("Notify"):FireAllClients("The worm hears your camels! Lead them onto grey rock, or press K so they kneel (silent).", "warn")
		end
		target = heard
		goal = heard.pos
		lastHeard = now
		if state ~= "Hunt" then
			setState("Hunt")
		end
	end

	if state == "Hunt" then
		local tp = targetPos(target)
		if tp and now - lastHeard < W.MemoryTime then
			goal = tp
		end
		stepToward(goal, W.Speed, dt)
		-- strike
		if tp then
			local onRock = sourceOnRock({ kind = target.kind, player = target.player, pos = tp })
			local close = Util.flatDist(tp, pos) < W.LungeDistance
			if target.kind == "event" then
				close = Util.flatDist(tp, pos) < 4
			end
			if close and not onRock and now - lastHeard < 1.5 then
				lockPos = Util.ground(tp)
				setState("Telegraph")
				stateUntil = now + W.TelegraphTime
				Util.playSound(Config.Sounds.WormRumble, marker, 1)
				placeMarker()
				return
			end
		end
		if now - lastHeard > W.MemoryTime and Util.flatDist(goal, pos) < 3 then
			target = nil
			pickWanderGoal()
			setState("Wander")
		end
	elseif state == "Wander" then
		if not goal or now - goalSince > 10 or stepToward(goal, W.WanderSpeed, dt) then
			pickWanderGoal()
		end
	end
	placeMarker()
end

function WormAI.begin(night, modifiers)
	mods = modifiers or {}
	W = {}
	for k, v in pairs(Config.Worm) do
		W[k] = v
	end
	for k, v in pairs(Config.WormByNight[night] or {}) do
		W[k] = v
	end
	local c = partyCenter() or S.MapBuilder.camps[math.max(night - 1, 0)].center
	-- start ahead of the party, on the route
	local start = clampToMap(c + Vector3.new(rng:NextNumber(-60, 60), 0, W.StartDistance))
	pos = Util.ground(start)
	target = nil
	pickWanderGoal()
	marker.Parent = Workspace
	setState("Wander")
	placeMarker()
end

function WormAI.stop()
	setState("Off")
	target = nil
	if marker then
		marker.Parent = nil
	end
end

function WormAI.revealables()
	if state ~= "Off" and marker and marker.Parent then
		return { marker }
	end
	return {}
end

function WormAI.position()
	return pos, state
end

function WormAI.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	W = Config.Worm
	marker = makeMarker()
end

function WormAI.start()
	while true do
		local dt = task.wait(0.1)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[WormAI] " .. tostring(err))
		end
	end
end

return WormAI
