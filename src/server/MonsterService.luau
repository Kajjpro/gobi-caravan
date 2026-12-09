-- Siege monsters: framework + the four regular types (Stalker, Brute, Screecher, Ravager).
-- The boss lives in BossService and plugs in through MonsterService.behaviors.
--
-- Monsters are anchored rigs moved by the server (10 times a second). Clients smooth the motion and
-- play every animation themselves from the attributes written here (MonsterFX.luau):
--   Pose (CFrame)     where the feet are, facing forward
--   Anim              the locomotion state: Idle / Walk / Run / Windup / Stunned / Scream / Dead
--   EvName + EvId     a one-shot trigger: Attack, Hit, Slam, Roar, Charge ... (EvId changes each time)
--   Health, MaxHealth, Enraged
-- Steering: straight lines with an obstacle test against the fort (BaseService). Open ground has no
-- obstacles worth a navmesh, and the fort is the only thing that matters: monsters walk to a gap in
-- the walls if there is one (flankers), or break the wall in their way (Brute, Ravager, Mangas).
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local MonsterService = {}
MonsterService.behaviors = {}

local S, Config, Util
local folder
local monsters = {} -- active list
local byModel = {} -- [Model] = monster
local nextId = 1
local evCounter = 0
local rng = Random.new()
local killedHooks = {} -- functions(m, killer)
local playerCache = {} -- refreshed every tick: { { player, hrp, pos } }

MonsterService.paused = false

---------------------------------------------------------------- queries

function MonsterService.list()
	return monsters
end

-- Studio playtests only (called through ServerStorage.DebugCall): hurt a monster by id
function MonsterService.debugDamage(id, amount, player)
	if not game:GetService("RunService"):IsStudio() then
		return
	end
	for _, m in ipairs(monsters) do
		if m.id == id then
			MonsterService.damage(m, amount, player)
			return m.hp
		end
	end
end

function MonsterService.fromModel(model)
	return byModel[model]
end

function MonsterService.aliveCount()
	local n = 0
	for _, m in ipairs(monsters) do
		if m.alive then
			n = n + 1
		end
	end
	return n
end

function MonsterService.setOnKilled(fn)
	table.insert(killedHooks, fn)
end

function MonsterService.hitMultiplier(m, part)
	if m.hitMult then
		return m.hitMult(m, part)
	end
	return 1
end

local function refreshPlayers()
	playerCache = {}
	for _, p in ipairs(S.PlayerService.activePlayers()) do
		local hrp = Util.hrp(p)
		if hrp then
			table.insert(playerCache, { player = p, hrp = hrp, pos = hrp.Position })
		end
	end
end

function MonsterService.players()
	return playerCache
end

-- Nearest active player within maxDist (flat distance). Returns entry, distance
function MonsterService.nearestPlayer(pos, maxDist)
	local best, bestD = nil, maxDist or math.huge
	for _, e in ipairs(playerCache) do
		local d = Util.flatDist(pos, e.pos)
		if d < bestD then
			best, bestD = e, d
		end
	end
	return best, bestD
end

---------------------------------------------------------------- one-shot events and sound

function MonsterService.event(m, name)
	evCounter = evCounter + 1
	m.model:SetAttribute("EvName", name)
	m.model:SetAttribute("EvId", evCounter)
end

function MonsterService.setAnim(m, name)
	if m.anim ~= name then
		m.anim = name
		m.model:SetAttribute("Anim", name)
	end
end

function MonsterService.sound(m, key, volume, pitch)
	local id = Config.Sounds[key]
	if not id or id == "" then
		return
	end
	local s = Util.playSound(id, m.root, volume or 0.7, false)
	if s then
		s.PlaybackSpeed = pitch or (0.9 + rng:NextNumber() * 0.25)
		s.RollOffMaxDistance = 160
		s.RollOffMinDistance = 12
	end
end

---------------------------------------------------------------- building the rig

local function fallbackBody(def, color)
	local p = Instance.new("Part")
	p.Size = Vector3.new(def.Radius * 1.4, def.Height * 0.8, def.Radius * 2)
	p.Color = color
	p.Material = Enum.Material.Slate
	return p
end

local FALLBACK_COLOR = {
	Stalker = Color3.fromRGB(30, 30, 36),
	Brute = Color3.fromRGB(110, 106, 100),
	Screecher = Color3.fromRGB(40, 36, 44),
	Ravager = Color3.fromRGB(60, 34, 34),
	Mangas = Color3.fromRGB(60, 30, 70),
}

local function buildModel(kind, def, id)
	local model = Instance.new("Model")
	model.Name = "Monster_" .. kind .. "_" .. id
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 2, 2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = model
	model.PrimaryPart = root

	local body = S.Assets.mesh(kind)
	if not body then
		body = fallbackBody(def, FALLBACK_COLOR[kind] or Color3.fromRGB(60, 60, 60))
	end
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.CanTouch = false
	body.CanQuery = true
	body.Massless = true
	body.CastShadow = true
	body:SetAttribute("BaseY", body.Size.Y / 2)
	body.Parent = model

	-- red-eyed glow so they read in the dark
	local eye = Instance.new("PointLight")
	eye.Name = "Glow"
	eye.Color = kind == "Brute" and Color3.fromRGB(255, 140, 60) or Color3.fromRGB(255, 70, 50)
	eye.Range = kind == "Mangas" and 40 or 12
	eye.Brightness = kind == "Mangas" and 1.6 or 0.8
	eye.Parent = body
	return model, root, body
end

---------------------------------------------------------------- spawning

local function scaleIndex()
	local n = math.clamp(#Players:GetPlayers(), 1, 4)
	return n
end

function MonsterService.healthScale()
	return Config.Scale.Health[scaleIndex()]
end

function MonsterService.countScale()
	return Config.Scale.Count[scaleIndex()]
end

function MonsterService.spawn(kind, pos, opts)
	local def = Config.Monsters[kind]
	if not def then
		return nil
	end
	opts = opts or {}
	local id = nextId
	nextId = nextId + 1
	local model, root, body = buildModel(kind, def, id)
	local g = Util.ground(pos)
	local hp = def.Health * (opts.noScale and 1 or MonsterService.healthScale())
	local m = {
		id = id,
		kind = kind,
		def = def,
		model = model,
		root = root,
		body = body,
		pos = g,
		yaw = Vector3.new(0, 0, -1),
		hp = hp,
		maxHp = hp,
		alive = true,
		anim = "",
		state = "advance",
		stateT = 0,
		nextAttack = os.clock() + 1,
		spawnedAt = os.clock(),
		flank = rng:NextNumber() < 0.5 and -1 or 1,
		damagers = {},
		hunt = opts.hunt == true, -- ignore the fort and hunt the nearest player
		enragedUntil = 0,
		hover = def.Hover or 0,
	}
	if opts.face then
		local d = Util.flat(opts.face - g)
		if d.Magnitude > 0.1 then
			m.yaw = d.Unit
		end
	end
	model:SetAttribute("Type", kind)
	model:SetAttribute("Title", def.Title)
	model:SetAttribute("Name", def.Name)
	model:SetAttribute("Health", hp)
	model:SetAttribute("MaxHealth", hp)
	model:SetAttribute("Height", def.Height)
	model:SetAttribute("Boss", kind == "Mangas")
	model:SetAttribute("SpawnT", workspace:GetServerTimeNow())
	model:SetAttribute("Pose", CFrame.lookAt(g, g + m.yaw))
	MonsterService.setAnim(m, "Idle")
	CollectionService:AddTag(model, "Monster")
	model.Parent = folder
	byModel[model] = m
	table.insert(monsters, m)
	local init = MonsterService.behaviors[kind] and MonsterService.behaviors[kind].init
	if init then
		init(m)
	end
	return m
end

---------------------------------------------------------------- movement

local function publish(m)
	m.model:SetAttribute("Pose", CFrame.lookAt(m.pos + Vector3.new(0, m.hover, 0), m.pos + Vector3.new(0, m.hover, 0) + m.yaw))
	m.model:SetAttribute("Speed", m.speed or 0)
end

local function turn(m, dir, dt, rate)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit
	local k = 1 - math.exp(-dt * (rate or 9))
	local v = m.yaw:Lerp(flat, k)
	if v.Magnitude > 0.01 then
		m.yaw = v.Unit
	end
end

MonsterService.turn = turn

function MonsterService.speedMult(m)
	local mult = 1
	if os.clock() < m.enragedUntil then
		mult = mult * 1.35
	end
	if m.slowUntil and os.clock() < m.slowUntil then
		mult = mult * 0.55
	end
	return mult
end

-- Walk toward a point. Returns the structure blocking the way (or nil) and the distance left.
function MonsterService.moveToward(m, target, speed, dt)
	local to = Vector3.new(target.X - m.pos.X, 0, target.Z - m.pos.Z)
	local dist = to.Magnitude
	if dist < 0.05 then
		m.speed = 0
		return nil, 0
	end
	local dir = to.Unit
	turn(m, dir, dt, 10)
	-- momentum: speed builds up and bleeds off instead of switching on and off, heavy bodies more
	-- slowly, and nobody runs at full speed while still turning around
	local now = os.clock()
	if not m.moveT or now - m.moveT > 0.35 then
		m.vel = 0
	end
	m.moveT = now
	local want = speed * MonsterService.speedMult(m)
	local accel = m.def.Accel or (m.def.Radius >= 5 and 12 or (m.def.Radius >= 4 and 22 or 38))
	m.vel = m.vel or 0
	if m.vel < want then
		m.vel = math.min(want, m.vel + accel * dt)
	else
		m.vel = math.max(want, m.vel - accel * 2.5 * dt)
	end
	local align = math.clamp((m.yaw:Dot(dir) + 1) / 2, 0.3, 1)
	-- travel along a blend of where it faces and where it wants to go: curves, not zig-zags
	local moveDir = (m.yaw * 0.45 + dir * 0.55)
	moveDir = moveDir.Magnitude > 0.05 and moveDir.Unit or dir
	local stepLen = math.min(dist, m.vel * align * dt)
	local nextPos = m.pos + moveDir * stepLen
	-- the fort is solid
	local blocker = S.BaseService and S.BaseService.blockedBy(m.pos, nextPos + dir * (m.def.Radius * 0.6), m.def.Radius)
	if blocker then
		m.speed = 0
		m.vel = 0
		return blocker, dist
	end
	-- burning, slowing barricades
	if S.BaseService then
		local slow = S.BaseService.barricadeEffect(m, dt)
		if slow then
			m.slowUntil = os.clock() + 0.5
		end
	end
	m.pos = Util.ground(nextPos)
	m.speed = stepLen / dt
	return nil, dist - stepLen
end

---------------------------------------------------------------- damage

function MonsterService.damage(m, amount, source, info)
	if not m.alive or amount <= 0 then
		return
	end
	m.hp = m.hp - amount
	if source and typeof(source) == "Instance" and source:IsA("Player") then
		m.damagers[source] = (m.damagers[source] or 0) + amount
	end
	m.model:SetAttribute("Health", math.max(0, m.hp))
	local killed = m.hp <= 0
	-- feedback to the shooter: hit marker, damage number
	if source and typeof(source) == "Instance" and source:IsA("Player") then
		S.Remotes.get("Combat"):FireClient(source, "Hit", m.model, math.floor(amount + 0.5), killed, info and info.pos or m.pos, info and info.crit or false)
	end
	if m.onHurt then
		m.onHurt(m, amount, source)
	end
	if killed then
		MonsterService.kill(m, source)
		return
	end
	-- a flinch every so often, never a stun-lock on the big ones
	if os.clock() - (m.lastFlinch or 0) > (m.def.Radius > 4 and 1.8 or 0.55) then
		m.lastFlinch = os.clock()
		MonsterService.event(m, "Hit")
	end
end

function MonsterService.kill(m, killer)
	if not m.alive then
		return
	end
	m.alive = false
	m.hp = 0
	m.model:SetAttribute("Health", 0)
	MonsterService.setAnim(m, "Dead")
	MonsterService.event(m, "Death")
	MonsterService.sound(m, m.kind == "Screecher" and "Screech" or "Howl", 0.6, 0.7)
	-- bounty: killer gets full, everyone who helped gets a share
	local bounty = m.def.Bounty
	if bounty and bounty > 0 then
		for p, dealt in pairs(m.damagers) do
			if p.Parent then
				-- the killer's bounty spills on the ground as coins (LootService); helpers get their cut now
				local share = (p == killer) and ((S.LootService and m.kind ~= "Mangas") and 0 or bounty) or math.floor(bounty * 0.4)
				if share > 0 then
					S.Economy.addCoins(p, share)
					S.Remotes.get("Story"):FireClient(p, "Coins", share, m.def.Name)
				end
			end
		end
	end
	for _, hook in ipairs(killedHooks) do
		task.spawn(hook, m, killer)
	end
	task.delay(4, function()
		for i, o in ipairs(monsters) do
			if o == m then
				table.remove(monsters, i)
				break
			end
		end
		byModel[m.model] = nil
		m.model:Destroy()
	end)
end

function MonsterService.clearAll()
	for _, m in ipairs(monsters) do
		byModel[m.model] = nil
		if m.model.Parent then
			m.model:Destroy()
		end
	end
	monsters = {}
end

function MonsterService.hurtPlayer(m, entry, damage, knock)
	S.PlayerService.damage(entry.player, damage, "monster")
	if knock and knock > 0 then
		local away = Util.flat(entry.pos - m.pos)
		if away.Magnitude < 0.1 then
			away = m.yaw
		end
		S.Remotes.get("Combat"):FireClient(entry.player, "Knock", away.Unit * knock + Vector3.new(0, knock * 0.35, 0))
	end
end

---------------------------------------------------------------- shared behaviour helpers

-- Attack a structure that is blocking the way. Returns true while busy.
local function chewStructure(m, s, dt)
	local def = m.def
	local now = os.clock()
	if now < m.nextAttack then
		return true
	end
	if def.Windup and not m.windupStarted then
		m.windupStarted = now
		MonsterService.setAnim(m, "Windup")
		return true
	end
	if def.Windup and now - m.windupStarted < def.Windup then
		return true
	end
	m.windupStarted = nil
	m.nextAttack = now + def.AttackCooldown
	MonsterService.setAnim(m, "Idle")
	MonsterService.event(m, "Attack")
	S.BaseService.damage(s, def.StructDamage * (os.clock() < m.enragedUntil and 1.25 or 1), "monster", m.pos)
	MonsterService.sound(m, m.kind == "Brute" and "DoorSlam" or "Creak", 0.6)
	if m.kind == "Brute" then
		-- the slam shakes the ground under anyone close
		for _, e in ipairs(playerCache) do
			local d = (e.pos - m.pos).Magnitude
			if d < 14 then
				S.Remotes.get("Combat"):FireClient(e.player, "Shake", 0.6 * (1 - d / 14), 0.45)
			end
		end
	end
	return true
end

-- Attack a player in reach; handles the wind-up for slow hitters. Returns true while busy.
local function meleePlayer(m, entry, dt)
	local def = m.def
	local now = os.clock()
	if now < m.nextAttack then
		return false
	end
	local reach = def.AttackRange + 1.5
	-- no hitting through walls, or up onto the second floor
	if S.BaseService and (math.abs(entry.pos.Y - m.pos.Y) > 8 or S.BaseService.blockedBy(m.pos, entry.pos, 0.2)) then
		m.windupStarted = nil
		return false
	end
	if def.Windup and not m.windupStarted then
		m.windupStarted = now
		MonsterService.setAnim(m, "Windup")
		return true
	end
	if def.Windup and now - m.windupStarted < def.Windup then
		return true
	end
	m.windupStarted = nil
	m.nextAttack = now + def.AttackCooldown
	MonsterService.setAnim(m, "Idle")
	MonsterService.event(m, "Attack")
	if Util.flatDist(m.pos, entry.pos) <= reach then
		MonsterService.hurtPlayer(m, entry, def.Damage * (os.clock() < m.enragedUntil and 1.2 or 1), m.kind == "Brute" and 55 or 0)
		if m.kind == "Brute" then
			MonsterService.sound(m, "DoorSlam", 0.5, 0.8)
		end
	end
	return true
end

-- Go around the wall through a gap, if there is one; otherwise returns nil
local function pathThroughGap(m, dest)
	local gap = S.BaseService.openingTowards(m.pos, dest)
	if not gap then
		return nil
	end
	-- outside the gap first, then through it
	if Util.flatDist(m.pos, gap.outer) > 3.5 and not m.passedGap then
		return gap.outer
	end
	m.passedGap = true
	return gap.inner
end

---------------------------------------------------------------- Stalker: fast, weak, goes for people

MonsterService.behaviors.Stalker = {
	tick = function(m, dt)
		local def = m.def
		local entry, d = MonsterService.nearestPlayer(m.pos, m.hunt and math.huge or def.Aggro)
		local dest
		if entry then
			-- flank: swing wide, then converge
			local to = Util.flat(entry.pos - m.pos)
			if d > 16 and to.Magnitude > 0.1 then
				local side = Vector3.new(-to.Unit.Z, 0, to.Unit.X) * m.flank * math.min(10, d * 0.3)
				dest = entry.pos + side
			else
				dest = entry.pos
			end
			if d <= def.AttackRange then
				MonsterService.setAnim(m, "Idle")
				turn(m, Util.flat(entry.pos - m.pos), dt, 14)
				local wall = S.BaseService and S.BaseService.blockedBy(m.pos, entry.pos, 0.3)
				if wall then
					chewStructure(m, wall, dt)
				else
					meleePlayer(m, entry, dt)
				end
				m.speed = 0
				return
			end
		else
			dest = S.BaseService and S.BaseService.heartPosition() or m.pos
		end
		-- walls in the way: use a gap if one exists, otherwise gnaw (weakly)
		local via = S.BaseService and pathThroughGap(m, dest)
		local goal = via or dest
		local speed = (entry and d < 34) and def.Run or def.Walk
		local blocker = MonsterService.moveToward(m, goal, speed, dt)
		MonsterService.setAnim(m, speed == def.Run and "Run" or "Walk")
		if blocker then
			MonsterService.setAnim(m, "Idle")
			chewStructure(m, blocker, dt)
		end
	end,
}

---------------------------------------------------------------- Brute: slow, breaks walls

MonsterService.behaviors.Brute = {
	tick = function(m, dt)
		local def = m.def
		local entry, d = MonsterService.nearestPlayer(m.pos, def.Aggro)
		if entry and d <= def.AttackRange then
			MonsterService.setAnim(m, "Idle")
			turn(m, Util.flat(entry.pos - m.pos), dt, 8)
			if meleePlayer(m, entry, dt) then
				m.speed = 0
				return
			end
		end
		if m.windupStarted then
			-- finish a started swing even if the target moved
			if entry then
				meleePlayer(m, entry, dt)
			else
				m.windupStarted = nil
			end
			return
		end
		-- the objective is the nearest intact wall: walk to its outer face and break it
		local wall = S.BaseService and S.BaseService.nearestIntactWall(m.pos)
		local goal
		if wall then
			goal = wall.center + wall.outward * (def.Radius * 0.55 + 2)
		else
			goal = S.BaseService and S.BaseService.heartPosition() or m.pos
		end
		if entry and d < def.Aggro then
			goal = entry.pos
		end
		local blocker = MonsterService.moveToward(m, goal, os.clock() < m.enragedUntil and def.Run or def.Walk, dt)
		MonsterService.setAnim(m, "Walk")
		if blocker then
			MonsterService.setAnim(m, "Idle")
			chewStructure(m, blocker, dt)
		elseif wall and Util.flatDist(m.pos, goal) < 2.5 then
			-- standing at the wall: hit it
			MonsterService.setAnim(m, "Idle")
			turn(m, -wall.outward, dt, 8)
			chewStructure(m, wall, dt)
		end
	end,
}

---------------------------------------------------------------- Screecher: keeps away, calls the pack

MonsterService.behaviors.Screecher = {
	init = function(m)
		m.hover = 3.2
		m.nextScream = os.clock() + 4
		m.orbit = rng:NextNumber() * math.pi * 2
		m.orbitDir = m.flank
	end,
	tick = function(m, dt)
		local def = m.def
		local now = os.clock()
		if m.state == "scream" then
			MonsterService.setAnim(m, "Scream")
			m.speed = 0
			if now - m.stateT >= def.ScreamWindup then
				m.state = "advance"
				m.nextScream = now + def.ScreamCooldown
				MonsterService.setAnim(m, "Idle")
				MonsterService.event(m, "Roar")
				MonsterService.sound(m, "Screech", 1, 1)
				-- rally every monster in earshot
				for _, o in ipairs(monsters) do
					if o.alive and o ~= m and (o.pos - m.pos).Magnitude < def.ScreamRadius then
						o.enragedUntil = now + 8
						o.hunt = true
					end
				end
				for _, e in ipairs(playerCache) do
					local pd = (e.pos - m.pos).Magnitude
					S.Remotes.get("Combat"):FireClient(e.player, "Scream", m.pos, def.ScreamHurtRadius)
					if pd < def.ScreamHurtRadius then
						S.PlayerService.damage(e.player, 7, "monster")
						e.player:SetAttribute("SlowUntil", workspace:GetServerTimeNow() + 3)
					end
				end
			end
			return
		end
		if now >= m.nextScream then
			m.state = "scream"
			m.stateT = now
			MonsterService.event(m, "Windup")
			return
		end
		-- circle the fort at a distance, closer to the nearest threat
		local heart = S.BaseService and S.BaseService.heartPosition() or m.pos
		local entry, d = MonsterService.nearestPlayer(m.pos, 90)
		local anchor = entry and entry.pos or heart
		local away = Util.flat(m.pos - anchor)
		local dist = away.Magnitude
		local goal
		if dist < def.KeepDistance - 6 then
			goal = m.pos + away.Unit * 20 -- back off
		elseif dist > def.KeepDistance + 10 then
			goal = anchor + away.Unit * def.KeepDistance
		else
			local tang = Vector3.new(-away.Unit.Z, 0, away.Unit.X) * m.orbitDir
			goal = m.pos + tang * 12
		end
		MonsterService.moveToward(m, goal, def.Run, dt)
		MonsterService.setAnim(m, "Walk")
	end,
}

---------------------------------------------------------------- Ravager: charges the gate

MonsterService.behaviors.Ravager = {
	init = function(m)
		m.nextCharge = os.clock() + 6
	end,
	tick = function(m, dt)
		local def = m.def
		local now = os.clock()
		if m.state == "stunned" then
			MonsterService.setAnim(m, "Stunned")
			m.speed = 0
			if now - m.stateT >= m.stunFor then
				m.state = "advance"
				MonsterService.setAnim(m, "Idle")
			end
			return
		elseif m.state == "windup" then
			m.speed = 0
			MonsterService.setAnim(m, "Windup")
			turn(m, m.chargeDir, dt, 12)
			if now - m.stateT >= def.ChargeWindup then
				m.state = "charge"
				m.stateT = now
				m.chargeFrom = m.pos
				MonsterService.setAnim(m, "Run")
				MonsterService.event(m, "Charge")
				MonsterService.sound(m, "Almas", 0.9, 0.7)
			end
			return
		elseif m.state == "charge" then
			local dir = m.chargeDir
			turn(m, dir, dt, 20)
			local nextPos = m.pos + dir * def.ChargeSpeed * dt
			-- trample players on the way
			for _, e in ipairs(playerCache) do
				if not m.hitInCharge or not m.hitInCharge[e.player] then
					if Util.flatDist(nextPos, e.pos) < def.Radius + 1.5 then
						m.hitInCharge = m.hitInCharge or {}
						m.hitInCharge[e.player] = true
						MonsterService.hurtPlayer(m, e, def.Damage, 70)
					end
				end
			end
			local blocker = S.BaseService.blockedBy(m.pos, nextPos + dir * def.Radius, def.Radius)
			if blocker then
				S.BaseService.damage(blocker, def.ChargeDamage, "monster", m.pos)
				MonsterService.event(m, "Slam")
				MonsterService.sound(m, "DoorSlam", 1, 0.7)
				for _, e in ipairs(playerCache) do
					local d = (e.pos - m.pos).Magnitude
					if d < 30 then
						S.Remotes.get("Combat"):FireClient(e.player, "Shake", 1.0 * (1 - d / 30), 0.6)
					end
				end
				m.state = "stunned"
				m.stateT = now
				m.stunFor = def.ChargeStun
				m.nextCharge = now + def.ChargeCooldown
				m.hitInCharge = nil
				m.speed = 0
				return
			end
			m.pos = Util.ground(nextPos)
			m.speed = def.ChargeSpeed
			if (m.pos - m.chargeFrom).Magnitude > def.ChargeRange then
				m.state = "stunned"
				m.stateT = now
				m.stunFor = 0.9
				m.nextCharge = now + def.ChargeCooldown
				m.hitInCharge = nil
			end
			return
		end
		-- normal: pick the gate, a wall or a player
		local entry, d = MonsterService.nearestPlayer(m.pos, def.Aggro)
		if entry and d <= def.AttackRange then
			turn(m, Util.flat(entry.pos - m.pos), dt, 12)
			MonsterService.setAnim(m, "Idle")
			meleePlayer(m, entry, dt)
			m.speed = 0
			return
		end
		local wall = S.BaseService.nearestIntactWall(m.pos)
		local goal = entry and entry.pos or (wall and (wall.center + wall.outward * 6)) or S.BaseService.heartPosition()
		-- start a charge when there is a long clear run at the target
		if now >= m.nextCharge then
			local aim = entry and entry.pos or (wall and wall.center)
			if aim then
				local dist = Util.flatDist(m.pos, aim)
				if dist > 16 and dist < def.ChargeRange + 14 then
					m.state = "windup"
					m.stateT = now
					m.chargeDir = Util.flat(aim - m.pos).Unit
					m.hitInCharge = nil
					MonsterService.event(m, "Windup")
					return
				end
			end
		end
		local blocker = MonsterService.moveToward(m, goal, os.clock() < m.enragedUntil and def.Run * 1.3 or def.Run, dt)
		MonsterService.setAnim(m, "Run")
		if blocker then
			MonsterService.setAnim(m, "Idle")
			chewStructure(m, blocker, dt)
		end
	end,
}

---------------------------------------------------------------- main loop

local function tickAll(dt)
	if MonsterService.paused or S.State:GetAttribute("FreezeMonsters") then
		return
	end
	refreshPlayers()
	for i = #monsters, 1, -1 do
		local m = monsters[i]
		if m.alive then
			-- rising out of the ground when summoned
			local b = MonsterService.behaviors[m.kind]
			if os.clock() - m.spawnedAt > 0.9 and b and b.tick then
				local ok, err = pcall(b.tick, m, dt)
				if not ok then
					warn("[Monster:" .. m.kind .. "] " .. tostring(err))
				end
			end
			publish(m)
		end
	end
end

function MonsterService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	folder = Workspace:FindFirstChild("Monsters")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Monsters"
		folder.Parent = Workspace
	end
end

function MonsterService.start()
	if game:GetService("RunService"):IsStudio() then
		-- playtest helpers: ServerStorage.DebugSpawn:Invoke("Brute", Vector3, {hunt = true}) and DebugKill:Invoke()
		local sp = Instance.new("BindableFunction")
		sp.Name = "DebugSpawn"
		sp.OnInvoke = function(kind, pos, opts)
			local m = MonsterService.spawn(kind, pos, opts)
			return m and m.id
		end
		sp.Parent = game:GetService("ServerStorage")
		local kl = Instance.new("BindableFunction")
		kl.Name = "DebugKill"
		kl.OnInvoke = function()
			MonsterService.clearAll()
			return true
		end
		kl.Parent = game:GetService("ServerStorage")
		local st = Instance.new("BindableFunction")
		st.Name = "DebugMonsters"
		st.OnInvoke = function()
			local out = {}
			for _, m in ipairs(MonsterService.list()) do
				table.insert(out, string.format("%s#%d hp=%d/%d anim=%s state=%s pos=(%d,%d,%d)", m.kind, m.id, m.hp, m.maxHp, tostring(m.anim), tostring(m.state), m.pos.X, m.pos.Y, m.pos.Z))
			end
			return table.concat(out, "\n")
		end
		st.Parent = game:GetService("ServerStorage")
	end
	local last = os.clock()
	while true do
		task.wait(0.1)
		local now = os.clock()
		local dt = math.min(now - last, 0.25)
		last = now
		local ok, err = pcall(tickAll, dt)
		if not ok then
			warn("[MonsterService] " .. tostring(err))
		end
	end
end

return MonsterService
