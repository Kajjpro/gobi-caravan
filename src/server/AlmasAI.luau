-- Almas: stalks from a distance, attacks anyone left alone, steals unattended camels.
-- On night 3 (or night 2 with the Goat prophecy) it sends a fake friend disguised as a player.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local AlmasAI = {}

local S, Config, Util
local rng = Random.new()

local state = "Off" -- Off, Waiting, Stalk, Approach, Away
local night = 0
local mods = {}
local nightStart = 0
local model
local pos = Vector3.new(0, 0, 0)
local facing = Vector3.new(0, 0, 1)
local target
local awayUntil = 0
local nextSteal = 0
local isoTime = {}

local fake -- { model, humanoid, root, aloneTime = {} }
local fakeSpawned = false

---------------------------------------------------------------- model

local function buildPartModel()
	local m = Instance.new("Model")
	m.Name = "Almas"
	local fur = Color3.fromRGB(70, 52, 40)
	local function p(name, size, offset)
		return Util.part({
			Name = name,
			Size = size,
			CFrame = CFrame.new(offset),
			Color = fur,
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = m,
		})
	end
	local torso = p("Torso", Vector3.new(2.6, 3.4, 1.6), Vector3.new(0, 5.4, 0))
	p("Head", Vector3.new(1.6, 1.8, 1.6), Vector3.new(0, 8, -0.2))
	p("ArmL", Vector3.new(0.8, 4.6, 0.8), Vector3.new(-1.8, 4.6, 0))
	p("ArmR", Vector3.new(0.8, 4.6, 0.8), Vector3.new(1.8, 4.6, 0))
	p("LegL", Vector3.new(0.9, 3.7, 0.9), Vector3.new(-0.6, 1.85, 0))
	p("LegR", Vector3.new(0.9, 3.7, 0.9), Vector3.new(0.6, 1.85, 0))
	for side = -1, 1, 2 do
		local eye = p("Eye", Vector3.new(0.25, 0.15, 0.1), Vector3.new(side * 0.4, 8.2, -1.02))
		eye.Color = Color3.fromRGB(255, 220, 150)
		eye.Material = Enum.Material.Neon
	end
	m.PrimaryPart = torso
	return m, 5.4
end

local modelLift = 5.4

-- Generated mesh if available, else parts. Returns model and pivot height.
local function buildModel()
	local mesh = S.Assets.mesh("Almas")
	if not mesh then
		return buildPartModel()
	end
	local m = Instance.new("Model")
	m.Name = "Almas"
	mesh.Name = "Torso"
	mesh.Parent = m
	-- faint eye glow so it reads in the dark
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 170, 110)
	glow.Brightness = 0.6
	glow.Range = 7
	glow.Parent = mesh
	m.PrimaryPart = mesh
	return m, mesh.Size.Y / 2
end

local lastPlacePos, lastPlaceTime, strideT = nil, 0, 0
local leanSmooth = 0

local function placeModel()
	if model and model.Parent then
		local now = os.clock()
		local dt = math.clamp(now - lastPlaceTime, 0.001, 0.2)
		local speed = 0
		if lastPlacePos then
			speed = Util.flatDist(pos, lastPlacePos) / dt
		end
		lastPlacePos, lastPlaceTime = pos, now
		-- lean into a run, lurch with each heavy stride, otherwise a slow menacing sway
		local run = math.clamp(speed / 14, 0, 1.3)
		leanSmooth = leanSmooth + (run - leanSmooth) * math.min(1, dt * 6)
		strideT = strideT + speed * dt * 0.45
		local bob = math.abs(math.sin(strideT)) * 0.5 * leanSmooth
		local lean = -0.28 * leanSmooth + math.sin(now * 1.3) * 0.02
		local roll = math.sin(strideT) * 0.07 * leanSmooth + math.sin(now * 2.2) * 0.04 * (1 - leanSmooth)
		local twitch = (math.sin(now * 17) > 0.97) and 0.06 or 0
		local cf = CFrame.lookAt(pos, pos + facing)
		local pose = cf * CFrame.new(0, modelLift + bob, 0) * CFrame.Angles(lean + twitch, 0, roll)
		model:SetAttribute("Pose", pose)
		model:PivotTo(pose)
	end
end

local function show(visible)
	if not model then
		return
	end
	model.Parent = visible and Workspace or nil
	if visible then
		placeModel()
	end
end

---------------------------------------------------------------- helpers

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

local function forwardDir(center)
	local obj = S.State:GetAttribute("Objective") or Vector3.new(0, 0, 1000)
	local d = Util.flat(obj - center)
	if d.Magnitude < 1 then
		return Vector3.new(0, 0, 1)
	end
	return d.Unit
end

local function moveToward(g, speed, dt)
	local diff = Util.flat(g - pos)
	local dist = diff.Magnitude
	if dist < 0.5 then
		return dist
	end
	local dir = diff.Unit
	pos = Util.ground(pos + dir * math.min(speed * dt, dist))
	facing = dir
	placeModel()
	return dist
end

local function isIsolated(p, active)
	local hrp = Util.hrp(p)
	if not hrp then
		return false
	end
	-- the merchant's house is locked from outside: the Almas can't get in
	if S.HouseService.inside(hrp.Position) then
		return false
	end
	local R = Config.Almas.IsolationRadius
	if #active >= 2 then
		for _, other in ipairs(active) do
			if other ~= p then
				local ohrp = Util.hrp(other)
				if ohrp and (ohrp.Position - hrp.Position).Magnitude < R then
					return false
				end
			end
		end
		return true
	end
	-- solo game: isolated when far from camels and fire
	if S.CamelService.nearCamel(hrp.Position, R) then
		return false
	end
	if S.FireService.warmthGainAt(hrp.Position) > 0 then
		return false
	end
	return true
end

local function goAway(seconds)
	state = "Away"
	awayUntil = os.clock() + (seconds or Config.Almas.Cooldown)
	target = nil
	isoTime = {}
	show(false)
end

local function respawnBehind()
	local c = partyCenter()
	if not c then
		return
	end
	local fwd = forwardDir(c)
	local side = Vector3.new(-fwd.Z, 0, fwd.X) * rng:NextNumber(-30, 30)
	pos = Util.ground(c - fwd * Config.Almas.StalkDistance + side)
	facing = fwd
end

---------------------------------------------------------------- fake friend

local function removeFake(scared)
	if not fake then
		return
	end
	local f = fake
	fake = nil
	if scared and f.humanoid and f.root then
		S.Remotes.get("Notify"):FireAllClients("The fake friend is exposed! It was the Almas all along.", "danger")
		Util.playSound(Config.Sounds.Almas, f.root, 1)
		f.humanoid.WalkSpeed = 30
		f.humanoid:MoveTo(f.root.Position - f.root.CFrame.LookVector * 80)
		task.delay(2, function()
			f.model:Destroy()
		end)
	else
		f.model:Destroy()
	end
end

local function spawnFake()
	local active = S.PlayerService.activePlayers()
	if #active == 0 then
		return
	end
	local victim = active[rng:NextInteger(1, #active)]
	local hum = Util.humanoid(victim)
	local hrp = Util.hrp(victim)
	if not hum or not hrp then
		return
	end
	local ok, m = pcall(function()
		local desc = hum:GetAppliedDescription()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not m then
		warn("[AlmasAI] could not create the fake friend: " .. tostring(m))
		return
	end
	m.Name = victim.Name
	local fh = m:FindFirstChildOfClass("Humanoid")
	local root = m:FindFirstChild("HumanoidRootPart")
	if not fh or not root then
		m:Destroy()
		return
	end
	fh.DisplayName = victim.DisplayName
	fh.WalkSpeed = 13
	local c = partyCenter() or hrp.Position
	local fwd = forwardDir(c)
	local spawnAt = Util.ground(c - fwd * 18 + Vector3.new(-fwd.Z, 0, fwd.X) * 10)
	m:PivotTo(CFrame.new(spawnAt + Vector3.new(0, 3, 0)) * CFrame.Angles(0, math.atan2(-fwd.X, -fwd.Z), 0))
	m.Parent = Workspace
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	fake = { model = m, humanoid = fh, root = root, aloneTime = {}, nextMove = 0, side = (rng:NextNumber() < 0.5) and -1 or 1 }
	fakeSpawned = true
end

local function tickFake(dt)
	if not fake then
		return
	end
	if not fake.model.Parent or fake.humanoid.Health <= 0 then
		fake = nil
		return
	end
	local now = os.clock()
	local c = partyCenter()
	if c and now >= fake.nextMove then
		fake.nextMove = now + 0.5
		-- walks alongside the caravan, 16 studs out
		local fwd = forwardDir(c)
		local side = Vector3.new(-fwd.Z, 0, fwd.X) * 16 * fake.side
		local goal = c + side - fwd * 4
		if (Util.flat(goal - fake.root.Position)).Magnitude > 4 then
			fake.humanoid:MoveTo(goal)
		end
	end
	-- attacks anyone who comes close while alone
	local A = Config.Almas
	local active = S.PlayerService.activePlayers()
	for _, p in ipairs(active) do
		local hrp = Util.hrp(p)
		if hrp then
			local near = (hrp.Position - fake.root.Position).Magnitude < A.FakeNearRadius
			local alone = true
			for _, other in ipairs(active) do
				if other ~= p then
					local ohrp = Util.hrp(other)
					if ohrp and (ohrp.Position - hrp.Position).Magnitude < A.FakeAloneRadius then
						alone = false
						break
					end
				end
			end
			if near and alone then
				fake.aloneTime[p] = (fake.aloneTime[p] or 0) + dt
				if fake.aloneTime[p] > A.FakeAloneTime then
					S.Remotes.get("Jumpscare"):FireClient(p, "fake")
					S.PlayerService.down(p, "fake")
					removeFake(false)
					return
				end
			else
				fake.aloneTime[p] = 0
			end
		end
	end
end

---------------------------------------------------------------- main

local function tick(dt)
	if state == "Off" then
		return
	end
	-- Studio test switch: ServerStorage:SetAttribute("NoMonsters", true)
	if game:GetService("ServerStorage"):GetAttribute("NoMonsters") then
		return
	end
	local A = Config.Almas
	local now = os.clock()
	local phase = S.State:GetAttribute("Phase")
	if phase ~= "Travel" and phase ~= "Camp" then
		return
	end

	-- fake friend
	local canFake = night >= A.FakeNight or (mods.AlmasEarly and night >= 2)
	if canFake and not fakeSpawned and now - nightStart > A.FakeDelay then
		spawnFake()
		fakeSpawned = true
	end
	tickFake(dt)

	if state == "Waiting" then
		local delay = mods.AlmasEarly and 5 or A.ActivateAfter
		if now - nightStart > delay then
			respawnBehind()
			state = "Stalk"
			show(true)
		end
		return
	end

	if state == "Away" then
		if now >= awayUntil then
			respawnBehind()
			state = "Stalk"
			show(true)
		end
		return
	end

	local active = S.PlayerService.activePlayers()
	local c = partyCenter()
	if not c then
		return
	end

	-- measure isolation
	local worst, worstT = nil, 0
	for _, p in ipairs(active) do
		if isIsolated(p, active) then
			isoTime[p] = (isoTime[p] or 0) + dt
		else
			isoTime[p] = 0
		end
		if isoTime[p] > worstT then
			worst, worstT = p, isoTime[p]
		end
	end

	if state == "Stalk" then
		local fwd = forwardDir(c)
		local goal = c - fwd * A.StalkDistance
		local d = Util.flatDist(pos, c)
		if d > A.StalkDistance * 2 then
			respawnBehind()
			placeModel()
		else
			moveToward(goal, A.StalkSpeed, dt)
		end
		if worst and worstT > A.IsolationTime then
			target = worst
			state = "Approach"
			S.Remotes.get("Notify"):FireClient(worst, "Footsteps behind you... Get back to your friends!", "danger")
		end
		-- steal camels
		if now >= nextSteal then
			for _, camel in ipairs(S.CamelService.list()) do
				if S.CamelService.unattendedFor(camel) > A.StealTime then
					S.CamelService.kill(camel, "almas")
					nextSteal = now + A.StealCooldown
					break
				end
			end
		end
	elseif state == "Approach" then
		if not target or not S.PlayerService.isActive(target) or (isoTime[target] or 0) == 0 then
			target = nil
			state = "Stalk"
			return
		end
		local hrp = Util.hrp(target)
		local dist = moveToward(hrp.Position, A.ApproachSpeed, dt)
		if dist < A.GrabRadius then
			S.Remotes.get("Jumpscare"):FireClient(target, "almas")
			S.PlayerService.down(target, "almas")
			Util.playSound(Config.Sounds.Almas, model.PrimaryPart, 1)
			goAway()
		end
	end
end

-- Drum: flees if close
function AlmasAI.repelNear(at, radius)
	local hit = false
	if fake and (fake.root.Position - at).Magnitude < radius then
		removeFake(true)
		hit = true
	end
	if (state == "Stalk" or state == "Approach") and Util.flatDist(pos, at) < radius * 1.5 then
		goAway()
		S.Remotes.get("Notify"):FireAllClients("The Almas fled from the drum.", "good")
		hit = true
	end
	return hit
end

-- Watchman scan: exposes the fake friend, makes the Almas back off
function AlmasAI.onWatched(at, radius)
	if fake and (fake.root.Position - at).Magnitude < radius then
		task.delay(1.5, function()
			removeFake(true)
		end)
	end
	if state == "Approach" then
		state = "Stalk"
		isoTime = {}
	end
end

-- Event trap: the Almas was waiting at this spot. Returns false on nights it doesn't hunt.
function AlmasAI.ambush(at)
	if state == "Off" then
		return false
	end
	local a = rng:NextNumber(0, math.pi * 2)
	pos = Util.ground(at + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22))
	local f = Util.flat(at - pos)
	if f.Magnitude > 0.1 then
		facing = f.Unit
	end
	isoTime = {}
	target = nil
	state = "Stalk"
	show(true)
	Util.playSound(Config.Sounds.Almas, model and model.PrimaryPart, 1)
	return true
end

function AlmasAI.revealables()
	local list = {}
	if model and model.Parent and (state == "Stalk" or state == "Approach") then
		table.insert(list, model)
	end
	if fake and fake.model.Parent then
		table.insert(list, fake.model)
	end
	return list
end

function AlmasAI.begin(n, modifiers)
	night = n
	mods = modifiers or {}
	nightStart = os.clock()
	nextSteal = os.clock() + 30
	isoTime = {}
	target = nil
	fakeSpawned = false
	removeFake(false)
	show(false)
	if n >= Config.Almas.FirstNight or mods.AlmasEarly then
		state = "Waiting"
	else
		state = "Off"
	end
end

function AlmasAI.stop()
	state = "Off"
	target = nil
	show(false)
	removeFake(false)
end

function AlmasAI.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	model, modelLift = buildModel()
	game:GetService("CollectionService"):AddTag(model, "SmoothPose")
end

function AlmasAI.start()
	while true do
		local dt = task.wait(0.05)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[AlmasAI] " .. tostring(err))
		end
	end
end

return AlmasAI
