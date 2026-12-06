-- Camels: follow the Camel Driver, carry firewood, give warmth, make noise.
local CamelService = {}

local S, Config, Util
local camels = {}
local folder

local TAN = Color3.fromRGB(176, 140, 96)
local DARK = Color3.fromRGB(130, 100, 68)

local function buildPartCamel()
	local m = Instance.new("Model")
	m.Name = "Camel"
	local function p(name, size, offset, color, shape)
		local part = Util.part({
			Name = name,
			Size = size,
			CFrame = CFrame.new(offset),
			Color = color or TAN,
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CanQuery = false,
			Parent = m,
		})
		if shape then
			part.Shape = shape
		end
		return part
	end
	local body = p("Body", Vector3.new(2.4, 2.6, 5.5), Vector3.new(0, 4.6, 0))
	p("Hump1", Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 6.1, -1.1), TAN, Enum.PartType.Ball)
	p("Hump2", Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 6.1, 1.1), TAN, Enum.PartType.Ball)
	p("Neck", Vector3.new(0.9, 3, 0.9), Vector3.new(0, 6.2, -3.1))
	p("Head", Vector3.new(1, 1, 2), Vector3.new(0, 7.6, -3.7))
	for _, xz in ipairs({ { -0.8, -2 }, { 0.8, -2 }, { -0.8, 2 }, { 0.8, 2 } }) do
		p("Leg", Vector3.new(0.5, 3.4, 0.5), Vector3.new(xz[1], 1.7, xz[2]), DARK)
	end
	-- firewood bundle
	p("Pack", Vector3.new(3, 0.8, 1.2), Vector3.new(0, 5.4, 0), Color3.fromRGB(110, 80, 50))
	m.PrimaryPart = body
	return m, 4.6
end

-- Returns model and the height of its pivot above the ground
local function buildCamelModel()
	local mesh = S.Assets.mesh("Camel")
	if not mesh then
		return buildPartCamel()
	end
	local m = Instance.new("Model")
	m.Name = "Camel"
	mesh.Name = "Body"
	mesh.Parent = m
	m.PrimaryPart = mesh
	return m, mesh.Size.Y / 2
end

-- Procedural gait: a camel paces (both legs on one side), so the body rolls
-- side to side while it bobs and the neck end nods. Phase follows distance
-- walked, so the stride matches the ground speed instead of the clock.
local function setPose(camel, dt)
	dt = dt or 0.05
	local target = camel.kneeling and 1 or 0
	camel.kneelAmt = (camel.kneelAmt or 0) + (target - (camel.kneelAmt or 0)) * math.min(1, dt * 4)
	local kneel = -camel.lift * 0.42 * camel.kneelAmt

	-- smoothed speed: no flicker between walking and standing
	camel.smoothSpeed = (camel.smoothSpeed or 0) + (camel.speed - (camel.smoothSpeed or 0)) * math.min(1, dt * 5)
	local moving = camel.smoothSpeed > 1.5 and not camel.kneeling
	camel.gait = (camel.gait or 0) + ((moving and 1 or 0) - (camel.gait or 0)) * math.min(1, dt * 6)
	camel.phase = (camel.phase or camel.index) + camel.smoothSpeed * dt * 0.62

	local g = camel.gait
	local bob = math.abs(math.sin(camel.phase)) * 0.28 * g
	local roll = math.sin(camel.phase) * 0.055 * g
	local pitch = math.sin(camel.phase * 2 + 1.2) * 0.035 * g
	local yaw = math.sin(camel.phase) * 0.025 * g
	-- idle breathing so a standing camel never looks frozen
	local breathe = math.sin(os.clock() * 1.6 + camel.index * 2) * 0.05 * (1 - g) * (1 - camel.kneelAmt)

	local cf = CFrame.lookAt(camel.position, camel.position + camel.facing)
	local pose = cf * CFrame.new(0, camel.lift + kneel + bob + breathe, 0) * CFrame.Angles(pitch, yaw, roll)
	-- clients glide the model to this pose every frame (see client Smooth.luau)
	camel.model:SetAttribute("Pose", pose)
	if not camel.placed then
		camel.placed = true
		camel.model:PivotTo(pose)
	end

	if camel.dust then
		camel.dust.Rate = (moving and not Util.isSafeAt(camel.position)) and 14 or 0
	end
end

function CamelService.clear()
	for _, c in ipairs(camels) do
		if c.model then
			c.model:Destroy()
		end
	end
	camels = {}
end

local function makeCamel(index, pos, load)
	local model, lift = buildCamelModel()
	local camel = {
		index = index,
		model = model,
		lift = lift,
		position = pos,
		facing = Vector3.new(0, 0, 1),
		load = load,
		kneeling = false,
		lastAttended = os.clock(),
		speed = 0,
	}
	game:GetService("CollectionService"):AddTag(camel.model, "SmoothPose")
	camel.model.Parent = folder
	-- sand kicked up by the feet
	local body = camel.model.PrimaryPart
	local att = Instance.new("Attachment")
	att.Position = Vector3.new(0, -lift + 0.4, 0)
	att.Parent = body
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(170, 140, 100))
	dust.Rate = 0
	dust.Lifetime = NumberRange.new(0.6, 1.2)
	dust.Speed = NumberRange.new(1, 3)
	dust.SpreadAngle = Vector2.new(50, 50)
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.6) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	dust.Parent = att
	camel.dust = dust
	setPose(camel)
	return camel
end

-- loads: firewood per camel, e.g. {3, 3}
function CamelService.spawn(campIndex, loads)
	CamelService.clear()
	local camp = S.MapBuilder.camps[campIndex]
	for i, load in ipairs(loads) do
		local pos = Util.ground(camp.center + Vector3.new(14 + i * 7, 0, 8))
		table.insert(camels, makeCamel(i, pos, load))
	end
	S.FireService.updateFirewood()
end

-- Event: a camel from another caravan, alone in the dark. It groans (noise) until
-- someone calms it, then it joins the caravan with its load.
function CamelService.addLost(pos, load)
	local camel = makeCamel(#camels + 1, Util.ground(pos), 0)
	camel.lost = true
	camel.lostLoad = load or 2
	camel.facing = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit
	setPose(camel)
	table.insert(camels, camel)
	return camel
end

function CamelService.rescue(camel)
	if not camel.lost then
		return false
	end
	camel.lost = false
	camel.load = camel.lostLoad or 2
	local n = 0
	for _, c in ipairs(camels) do
		if not c.lost then
			n = n + 1
		end
	end
	camel.index = n
	camel.lastAttended = os.clock()
	S.FireService.updateFirewood()
	return true
end

function CamelService.isAlive(camel)
	for _, c in ipairs(camels) do
		if c == camel then
			return true
		end
	end
	return false
end

-- Returns a copy (safe to remove camels while iterating)
function CamelService.list()
	local copy = {}
	for i, c in ipairs(camels) do
		copy[i] = c
	end
	return copy
end

function CamelService.loads()
	local l = {}
	for _, c in ipairs(camels) do
		if not c.lost then
			table.insert(l, c.load)
		end
	end
	return l
end

function CamelService.count()
	local n = 0
	for _, c in ipairs(camels) do
		if not c.lost then
			n = n + 1
		end
	end
	return n
end

function CamelService.totalLoad()
	local t = 0
	for _, c in ipairs(camels) do
		t = t + c.load
	end
	return t
end

function CamelService.takeLoad()
	local best
	for _, c in ipairs(camels) do
		if c.load > 0 and (not best or c.load > best.load) then
			best = c
		end
	end
	if best then
		best.load = best.load - 1
		return true
	end
	return false
end

function CamelService.kill(camel, reason)
	for i, c in ipairs(camels) do
		if c == camel then
			table.remove(camels, i)
			break
		end
	end
	if camel.model then
		camel.model:Destroy()
	end
	S.FireService.updateFirewood()
	local text = "A camel is gone, and its load with it!"
	if camel.lost then
		text = (reason == "almas") and "The Almas took the lost camel." or "The worm took the lost camel."
	elseif reason == "worm" then
		text = "The worm swallowed a camel! Lost " .. camel.load .. " firewood."
	elseif reason == "almas" then
		text = "The Almas stole a camel! Lost " .. camel.load .. " firewood."
	end
	S.Remotes.get("Notify"):FireAllClients(text, "danger")
end

function CamelService.noiseOf(camel)
	if camel.lost then
		-- frightened groans every few seconds
		if Util.isSafeAt(camel.position) then
			return 0
		end
		return (math.sin(os.clock() * 0.9 + camel.index) > 0.55) and 22 or 0
	end
	if camel.kneeling or camel.speed < 1 then
		return 0
	end
	if Util.isSafeAt(camel.position) then
		return 0
	end
	local mult = S.GameManager.modifiers().CamelNoiseMult or 1
	-- walking camels are quiet; running camels (you sprinted ahead) are loud
	local base = (camel.speed > 13) and Config.Noise.Camel or Config.Noise.CamelWalk
	return base * mult
end

function CamelService.nearCamel(pos, radius)
	for _, c in ipairs(camels) do
		if (c.position - pos).Magnitude < radius + 2 then
			return true
		end
	end
	return false
end

function CamelService.unattendedFor(camel)
	return os.clock() - camel.lastAttended
end

function CamelService.toggleKneel(player)
	if not Util.hasRole(player, "CamelDriver") or not S.PlayerService.isActive(player) then
		return
	end
	local kneel = true
	for _, c in ipairs(camels) do
		if not c.lost then
			kneel = not c.kneeling
			break
		end
	end
	for _, c in ipairs(camels) do
		if not c.lost then
			c.kneeling = kneel
			setPose(c)
		end
	end
	S.Remotes.get("Notify"):FireClient(player, kneel and "The camels kneel (silent)." or "The camels stand up.", "info")
end

local function leaderFor(camel)
	local active = S.PlayerService.activePlayers()
	for _, p in ipairs(active) do
		if Util.hasRole(p, "CamelDriver") then
			return p
		end
	end
	local best, bestD
	for _, p in ipairs(active) do
		local hrp = Util.hrp(p)
		if hrp then
			local d = (hrp.Position - camel.position).Magnitude
			if not bestD or d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best
end

-- A spot on grey rock near the leader, different for each camel. Cached so we
-- don't raycast every frame.
local function safeSpotNear(camel, center)
	if camel.safeSpot and camel.safeCenter and Util.flatDist(camel.safeCenter, center) < 3 and os.clock() - camel.safeAt < 1.5 then
		return camel.safeSpot
	end
	camel.safeCenter = center
	camel.safeAt = os.clock()
	camel.safeSpot = nil
	local seed = camel.index * 2.1
	for _, r in ipairs({ 3.5, 5.5, 7.5, 10 }) do
		for k = 0, 9 do
			local a = seed + k * 0.63
			local p = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			if Util.isSafeAt(p) then
				camel.safeSpot = Util.ground(p)
				return camel.safeSpot
			end
		end
	end
	return nil
end

local lastFearNote = 0

local function tick(dt)
	local active = S.PlayerService.activePlayers()
	local wormPos, wormState = S.WormAI.position()
	local wormHunting = wormState == "Hunt" or wormState == "Telegraph"
	for _, camel in ipairs(camels) do
		-- is anyone nearby?
		for _, p in ipairs(active) do
			local hrp = Util.hrp(p)
			if hrp and (hrp.Position - camel.position).Magnitude < Config.Almas.StealRadius then
				camel.lastAttended = os.clock()
				break
			end
		end

		camel.speed = 0
		-- at camp the camels settle down near the fire instead of following you indoors
		local restAt
		if S.State:GetAttribute("Phase") == "Camp" and not camel.lost then
			local camp = S.MapBuilder.camps[S.State:GetAttribute("Night") or 0]
			if camp then
				local side = (camel.index % 2 == 1) and -1 or 1
				restAt = Util.ground(camp.center + Vector3.new(side * (8 + camel.index * 2), 0, -18))
				-- walled ruins: walk in through the south gate, not through the walls
				if S.RuinService.hasRuin(camp.index) then
					local rel = camel.position - camp.center
					local inside = math.abs(rel.X) < 28 and math.abs(rel.Z) < 28
					if not inside then
						if rel.Z < -27 and math.abs(rel.X) < 4 then
							restAt = Util.ground(camp.center + Vector3.new(0, 0, -22))
						else
							restAt = Util.ground(camp.center + Vector3.new(0, 0, -54))
							if Util.flatDist(restAt, camel.position) < 2 then
								restAt = Util.ground(camp.center + Vector3.new(0, 0, -22))
							end
						end
					end
				end
			end
		end
		if restAt then
			local diff = Util.flat(restAt - camel.position)
			if diff.Magnitude > 1 then
				camel.kneeling = false
				local step = math.min(Config.Camel.MaxSpeed * 0.7 * dt, diff.Magnitude)
				local dir = diff.Unit
				camel.position = Util.ground(camel.position + dir * step)
				local turned = camel.facing:Lerp(dir, math.min(1, dt * 5))
				camel.facing = turned.Magnitude > 0.01 and turned.Unit or dir
				camel.speed = step / dt
			else
				camel.resting = true
				camel.kneeling = true
			end
			setPose(camel, dt)
		elseif camel.resting then
			-- a new night: get up and follow again
			camel.resting = false
			camel.kneeling = false
		end
		if not restAt and not camel.kneeling and not camel.lost then
			local leader = leaderFor(camel)
			local hrp = Util.hrp(leader)
			if hrp then
				local back = Util.flat(hrp.CFrame.LookVector)
				if back.Magnitude < 0.01 then
					back = Vector3.new(0, 0, 1)
				end
				back = back.Unit
				-- staggered file off to the side, so the camels don't fill the camera
				local right = Vector3.new(-back.Z, 0, back.X)
				local side = (camel.index % 2 == 1) and 6 or -6
				local target = hrp.Position - back * (Config.Camel.FollowDistance * camel.index) + right * side
				local arrive = 3
				-- leader is on grey rock: the camels climb onto the rock too
				local spot
				if leader:GetAttribute("OnRock") then
					spot = safeSpotNear(camel, hrp.Position)
					if spot then
						target = spot
						arrive = 0.8
					end
				end
				-- the worm is hunting close by: camels on sand freeze in fear (standing camels are
				-- silent), unless safe rock is only a few steps away
				local camelSafe = Util.isSafeAt(camel.position)
				local afraid = wormHunting and not camelSafe and Util.flatDist(wormPos, camel.position) < 70
					and not (spot and Util.flatDist(spot, camel.position) < 10)
				if afraid and not camel.afraid and os.clock() - lastFearNote > 25 then
					lastFearNote = os.clock()
					S.Remotes.get("Notify"):FireAllClients("The camels freeze in fear. Standing camels are silent; let the worm pass.", "info")
				end
				camel.afraid = afraid
				local diff = Util.flat(target - camel.position)
				local dist = diff.Magnitude
				if dist > arrive and not afraid then
					local ease = math.clamp((dist - arrive) / 5, 0.3, 1)
					local step = math.min(Config.Camel.MaxSpeed * ease * dt, dist - arrive)
					-- catch up faster when far behind
					if dist > 40 then
						step = math.min(Config.Camel.MaxSpeed * 1.6 * dt, dist - arrive)
					end
					local dir = diff.Unit
					local newPos = Util.ground(camel.position + dir * step)
					camel.position = newPos
					local turned = camel.facing:Lerp(dir, math.min(1, dt * 6))
					camel.facing = turned.Magnitude > 0.01 and turned.Unit or dir
					camel.speed = step / dt
					setPose(camel, dt)
				end
			end
		end
		if camel.speed == 0 then
			setPose(camel, dt)
		end
	end
end

function CamelService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	folder = Instance.new("Folder")
	folder.Name = "Camels"
	folder.Parent = workspace
end

function CamelService.start()
	while true do
		local dt = task.wait(0.05)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[CamelService] " .. tostring(err))
		end
	end
end

return CamelService
