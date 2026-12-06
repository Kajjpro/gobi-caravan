-- Mangas, the Warden of the First Seal. Registered as the behavior of the "Mangas" monster.
--
-- Three phases, driven by health:
--   1  (100-66%)  walks to the walls; wide swing at anyone close; ground slam that breaks stone.
--   2  (66-33%)   adds boulders thrown at turrets and walls, and a roar that calls Stalkers.
--   3  (33-0%)    enraged: faster, shorter cooldowns, shockwave rings, heavier summons.
-- Every attack is telegraphed on the ground first, so the player who watches the floor can dodge.
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local BossService = {}

local S, Config, Util
local rng = Random.new()
local MS -- MonsterService

local function combat()
	return S.Remotes.get("Combat")
end

local function everyone(...)
	combat():FireAllClients(...)
end

local function phaseOf(m)
	local f = m.hp / m.maxHp
	if f > 0.66 then
		return 1
	elseif f > 0.33 then
		return 2
	end
	return 3
end

local function hurtPlayersInRadius(m, center, radius, damage, knock)
	for _, e in ipairs(MS.players()) do
		if Util.flatDist(e.pos, center) < radius and math.abs(e.pos.Y - center.Y) < 12 then
			S.PlayerService.damage(e.player, damage, "monster")
			local away = Util.flat(e.pos - center)
			if away.Magnitude < 0.1 then
				away = Vector3.new(0, 0, 1)
			end
			combat():FireClient(e.player, "Knock", away.Unit * knock + Vector3.new(0, knock * 0.45, 0))
		end
	end
end

local function shakeNear(center, radius, amp, dur)
	for _, e in ipairs(MS.players()) do
		local d = (e.pos - center).Magnitude
		if d < radius then
			combat():FireClient(e.player, "Shake", amp * (1 - d / radius), dur)
		end
	end
end

local function spawnPack(m, kinds)
	local base = S.BaseService.origin().Position
	for _, kind in ipairs(kinds) do
		local a = rng:NextNumber() * math.pi * 2
		local p = m.pos + Vector3.new(math.cos(a) * 16, 0, math.sin(a) * 16)
		MS.spawn(kind, p, { face = base })
	end
end

---------------------------------------------------------------- attacks

local function startAttack(m, kind, duration)
	m.attack = { kind = kind, t0 = os.clock(), dur = duration }
	m.speed = 0
end

local function beginSwing(m, entry)
	local def = m.def
	startAttack(m, "swing", 1.0)
	m.attack.dir = Util.flat(entry.pos - m.pos)
	MS.setAnim(m, "Windup")
	MS.event(m, "Windup")
	everyone("Telegraph", m.pos + m.yaw * (def.AttackRange * 0.55), def.AttackRange * 0.75, 1.0, Color3.fromRGB(255, 60, 40))
end

local function finishSwing(m)
	local def = m.def
	MS.setAnim(m, "Idle")
	MS.event(m, "Attack")
	MS.sound(m, "DoorSlam", 1, 0.6)
	local c = m.pos + m.yaw * (def.AttackRange * 0.55)
	hurtPlayersInRadius(m, c, def.AttackRange * 0.75, def.Damage * (phaseOf(m) == 3 and 1.15 or 1), 70)
	S.BaseService.damageArea(c, def.AttackRange * 0.75, def.StructDamage, "monster")
	shakeNear(m.pos, 50, 0.7, 0.4)
end

local function beginSlam(m)
	local radius = phaseOf(m) == 3 and 26 or 22
	startAttack(m, "slam", phaseOf(m) == 3 and 1.15 or 1.4)
	m.attack.radius = radius
	MS.setAnim(m, "Windup")
	MS.event(m, "Windup")
	everyone("Telegraph", m.pos, radius, m.attack.dur, Color3.fromRGB(255, 120, 40))
end

local function finishSlam(m)
	local radius = m.attack.radius
	MS.setAnim(m, "Idle")
	MS.event(m, "Slam")
	MS.sound(m, "DoorSlam", 1, 0.5)
	everyone("Ring", m.pos, radius, Color3.fromRGB(255, 150, 70), 0.7, 0.8)
	everyone("Dust", m.pos + Vector3.new(0, 1, 0), 30, 8)
	hurtPlayersInRadius(m, m.pos, radius, 42, 90)
	S.BaseService.damageArea(m.pos, radius, m.def.StructDamage * 1.8, "monster")
	shakeNear(m.pos, 110, 1.3, 0.8)
	if phaseOf(m) == 3 then
		-- a second, wider ring rolling out after the first
		task.delay(0.45, function()
			if m.alive then
				everyone("Ring", m.pos, radius * 1.6, Color3.fromRGB(255, 90, 40), 0.9, 0.5)
				hurtPlayersInRadius(m, m.pos, radius * 1.6, 22, 60)
			end
		end)
	end
end

local function boulderTarget(m)
	-- prefer a turret or the nearest wall; otherwise a player
	local best
	if math.random() < 0.55 then
		for _, e in ipairs(S.BaseService.entries()) do
			if (e.kind == "Turret" and e.tier >= 1 and not e.broken) or (e.kind == "Wall" and not e.broken and e.tier >= 1) then
				local d = Util.flatDist(m.pos, e.center)
				if d < 85 and (not best or d < best.d) then
					best = { pos = e.center + Vector3.new(0, 0, 0), d = d }
				end
			end
		end
	end
	if best then
		return best.pos
	end
	local e = MS.nearestPlayer(m.pos, 90)
	return e and e.pos or nil
end

local function beginBoulder(m)
	local target = boulderTarget(m)
	if not target then
		return false
	end
	startAttack(m, "boulder", 2.0)
	m.attack.target = Util.ground(target)
	MS.setAnim(m, "Windup")
	MS.event(m, "Windup")
	everyone("Telegraph", m.attack.target, 9, 1.9, Color3.fromRGB(255, 200, 60))
	-- the boulder: lifted, carried over, dropped
	local rock = Instance.new("Part")
	rock.Shape = Enum.PartType.Ball
	rock.Size = Vector3.new(7, 7, 7)
	rock.Material = Enum.Material.Slate
	rock.Color = Color3.fromRGB(96, 90, 88)
	rock.Anchored = true
	rock.CanCollide = false
	rock.CanQuery = false
	rock.Position = m.pos + Vector3.new(0, 20, 0)
	rock.Parent = Workspace
	Debris:AddItem(rock, 5)
	m.attack.rock = rock
	local mid = (m.pos + m.attack.target) / 2 + Vector3.new(0, 42, 0)
	TweenService:Create(rock, TweenInfo.new(1.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Position = mid }):Play()
	task.delay(1.0, function()
		if rock.Parent then
			TweenService:Create(rock, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = m.attack.target + Vector3.new(0, 3, 0) }):Play()
		end
	end)
	return true
end

local function finishBoulder(m)
	local target = m.attack.target
	MS.setAnim(m, "Idle")
	MS.event(m, "Slam")
	if m.attack.rock then
		m.attack.rock:Destroy()
	end
	everyone("Ring", target, 9, Color3.fromRGB(255, 200, 80), 0.6, 0.6)
	everyone("Dust", target + Vector3.new(0, 1, 0), 30, 7)
	MS.sound(m, "DoorSlam", 1, 0.8)
	hurtPlayersInRadius(m, target, 9, 38, 70)
	S.BaseService.damageArea(target, 9, 340, "monster")
	shakeNear(target, 80, 0.9, 0.5)
end

local function beginRoar(m)
	local p = phaseOf(m)
	startAttack(m, "roar", 2.0)
	MS.setAnim(m, "Scream")
	MS.event(m, "Roar")
	MS.sound(m, "Screech", 1, 0.45)
	everyone("Scream", m.pos, 60)
	shakeNear(m.pos, 140, 0.9, 1.4)
end

local function finishRoar(m)
	MS.setAnim(m, "Idle")
	local p = phaseOf(m)
	local pack = p >= 3 and { "Stalker", "Stalker", "Stalker", "Ravager" } or { "Stalker", "Stalker", "Stalker" }
	local scale = math.max(1, math.floor(MS.countScale() * 0.75 + 0.5))
	local list = {}
	for _ = 1, scale do
		for _, k in ipairs(pack) do
			table.insert(list, k)
		end
	end
	if #list > 8 then
		for i = #list, 9, -1 do
			list[i] = nil
		end
	end
	spawnPack(m, list)
	for _, o in ipairs(MS.list()) do
		if o.alive and o ~= m then
			o.enragedUntil = os.clock() + 7
			o.hunt = true
		end
	end
end

local function finishAttack(m)
	local a = m.attack
	m.attack = nil
	local p = phaseOf(m)
	local mult = p == 3 and 0.7 or 1
	if a.kind == "swing" then
		m.nextSwing = os.clock() + m.def.AttackCooldown * mult
	elseif a.kind == "slam" then
		m.nextSlam = os.clock() + 8.5 * mult
		m.nextSwing = os.clock() + 1.2
	elseif a.kind == "boulder" then
		m.nextBoulder = os.clock() + 9.5 * mult
	elseif a.kind == "roar" then
		m.nextRoar = os.clock() + 26 * mult
	end
end

---------------------------------------------------------------- the behavior

local function tick(m, dt)
	local def = m.def
	local now = os.clock()
	local p = phaseOf(m)
	if m.phase ~= p then
		local first = m.phase == nil
		m.phase = p
		S.State:SetAttribute("BossPhase", p)
		if not first then
			-- a new phase: stop whatever it was doing and roar
			if m.attack and m.attack.rock then
				m.attack.rock:Destroy()
			end
			m.attack = nil
			m.nextRoar = 0
			if p == 3 then
				m.enragedUntil = math.huge
				MS.event(m, "Roar")
			end
			S.Remotes.get("Story"):FireAllClients("BossPhase", p)
		else
			m.nextSlam = now + 5
			m.nextSwing = now + 1
			m.nextBoulder = now + 12
			m.nextRoar = now + 20
		end
	end

	-- current attack
	if m.attack then
		local a = m.attack
		m.speed = 0
		if a.kind == "swing" and a.dir and a.dir.Magnitude > 0.1 then
			MS.turn(m, a.dir, dt, 5)
		end
		if now - a.t0 >= a.dur then
			if a.kind == "swing" then
				finishSwing(m)
			elseif a.kind == "slam" then
				finishSlam(m)
			elseif a.kind == "boulder" then
				finishBoulder(m)
			elseif a.kind == "roar" then
				finishRoar(m)
			end
			finishAttack(m)
		end
		return
	end

	local entry, d = MS.nearestPlayer(m.pos, math.huge)
	local wall = S.BaseService.nearestIntactWall(m.pos)

	-- choose an attack
	if p >= 2 and now >= m.nextRoar and MS.aliveCount() < 9 then
		beginRoar(m)
		return
	end
	if p >= 2 and now >= m.nextBoulder and (wall == nil or Util.flatDist(m.pos, wall.center) > 30) then
		if beginBoulder(m) then
			return
		end
		m.nextBoulder = now + 3
	end
	local nearPlayers = 0
	for _, e in ipairs(MS.players()) do
		if Util.flatDist(e.pos, m.pos) < 24 then
			nearPlayers = nearPlayers + 1
		end
	end
	local nearWall = wall and Util.flatDist(m.pos, wall.center) < 20
	if now >= m.nextSlam and (nearPlayers > 0 or nearWall) then
		beginSlam(m)
		return
	end
	if entry and d <= def.AttackRange and now >= m.nextSwing and not S.BaseService.blockedBy(m.pos, entry.pos, 0.3) then
		beginSwing(m, entry)
		return
	end

	-- move: at a wall, hit it; otherwise go for the weakest approach
	local goal
	if wall then
		goal = wall.center + wall.outward * (def.Radius + 1.5)
	else
		goal = S.BaseService.heartPosition()
	end
	if entry and d < 28 and not S.BaseService.blockedBy(m.pos, entry.pos, 0.5) then
		goal = entry.pos
	end
	local speed = (now < m.enragedUntil or p == 3) and def.Run or def.Walk
	local blocker = MS.moveToward(m, goal, speed, dt)
	MS.setAnim(m, speed == def.Run and "Run" or "Walk")
	if blocker then
		MS.setAnim(m, "Idle")
		if now >= m.nextSwing then
			-- smash the thing in the way
			m.nextSwing = now + def.AttackCooldown
			MS.event(m, "Attack")
			MS.sound(m, "DoorSlam", 1, 0.6)
			S.BaseService.damage(blocker, def.StructDamage * 1.3, "monster", m.pos)
			shakeNear(m.pos, 50, 0.5, 0.35)
		end
	end
end

---------------------------------------------------------------- public

function BossService.spawn(face)
	local base = S.BaseService.origin().Position
	local pos = base + Vector3.new(0, 0, 78)
	local m = MS.spawn("Mangas", pos, { face = base })
	if m then
		m.nextSwing, m.nextSlam, m.nextBoulder, m.nextRoar = 0, 0, 0, 0
		m.model:SetAttribute("Boss", true)
		S.State:SetAttribute("BossName", m.def.Name)
		S.State:SetAttribute("BossTitle", m.def.Title)
		S.State:SetAttribute("BossMax", m.maxHp)
		S.State:SetAttribute("BossHp", m.hp)
		S.State:SetAttribute("BossPhase", 1)
	end
	return m
end

function BossService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	MS = S.MonsterService
	MS.behaviors.Mangas = {
		tick = tick,
		init = function(m)
			m.attack = nil
			m.hitMult = function()
				return 1
			end
		end,
	}
end

return BossService
