-- The Death Worm (olgoi-khorkhoi). It lives under the sand and hunts by vibration: footsteps,
-- running camels, gunshots, drums, monsters on the move. It cannot come up through rock or stone.
--
-- What the worm does, and when it eats someone:
--   Wander     deep under the sand, listening. A faint ridge, a tremor underfoot.
--   Hunt       it heard something loud enough and swims at it, shallow: a racing ridge of sand,
--              and now and then it breaches like a whale to look. Freeze, or get onto rock.
--   Telegraph  it is right under its prey: the sand churns in a ring. Get OUT of the ring (or onto
--              rock) before it closes. Standing still in it is death.
--   Strike     it erupts. Whoever is still in the ring is caught in its jaws; anyone at the edge
--              is thrown aside. Camels and monsters caught are simply eaten.
--   Hold       a caught player struggles (mash Space). Friends can shoot or hack at the worm to
--              help. Free in time: spat out, hurt. Not: swallowed (in the village the worm spits
--              you out near the fires without your pack; at night it is death).
--   Cooldown   it dives and swims away. Then it starts listening again.
--
-- Where it hunts: the village outskirts by day (after the first sighting), the open desert every
-- night, and the sand outside the fort walls during the siege, where it hunts the monsters' noise.
-- The motion itself lives in WormPath (shared) and is drawn by WormFX on every client.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local WormAI = {}

local S, Config, Util, WormPath
local rng = Random.new()

local mode = "off" -- off | day | night | siege
local state = "Off" -- Off, Dormant, Wander, Hunt, Telegraph, Strike, Cooldown
local pos = Vector3.new(0, 0, 0)
local heading = Vector3.new(0, 0, -1)
local goal
local goalSince = 0
local target
local lastHeard = 0
local lockPos
local stateUntil = 0
local marker
local W -- numbers for the current mode
local mods = {}
local zone = {} -- day: center + avoid radius; siege: center + radius
local act -- the running action (erupt or breach), see WormPath
local actionId = 0
local grab -- { player, need, got, untilT }
local pain = 0
local nextBreach = 0
local lastCamelWarn = -100
local lastStruggle = {}
local siegeNotified = false
local revealDone = false

local function serverNow()
	return Workspace:GetServerTimeNow()
end

-- run stats for the end screen
local function stat(name, n)
	S.State:SetAttribute(name, (S.State:GetAttribute(name) or 0) + (n or 1))
end

function WormAI.resetStats()
	for _, k in ipairs({ "WormDodges", "WormRescues", "WormEaten", "WormMonsters" }) do
		S.State:SetAttribute(k, 0)
	end
end

local function remote()
	return S.Remotes.get("Worm")
end

local function setState(s)
	state = s
	if marker then
		marker:SetAttribute("State", s)
	end
end

local function publish()
	if marker and marker.Parent then
		marker.CFrame = CFrame.lookAt(pos + Vector3.new(0, 0.2, 0), pos + Vector3.new(0, 0.2, 0) + heading)
	end
end

---------------------------------------------------------------- where it may go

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
	return Vector3.new(math.clamp(p.X, -h, h), p.Y, math.clamp(p.Z, -170, 1420))
end

local function inZone(p)
	if mode == "day" then
		return Util.flatDist(p, zone.center) > zone.avoid
	elseif mode == "siege" then
		return Util.flatDist(p, zone.center) > zone.radius + 4
	end
	return true
end

local function canBe(p)
	return inZone(p) and not Util.isSafeAt(p)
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
			heading = heading:Lerp(d, math.min(1, dt * 4))
			if heading.Magnitude > 0.01 then
				heading = Util.flat(heading).Unit
			end
			return false
		end
	end
	return false -- rock in every direction: wait
end

local function pickWanderGoal()
	local c
	if mode == "siege" then
		local a = rng:NextNumber(0, math.pi * 2)
		local r = zone.radius + rng:NextNumber(18, 60)
		c = zone.center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		goal = Util.ground(clampToMap(c))
		goalSince = os.clock()
		return
	end
	c = partyCenter() or pos
	for _ = 1, 10 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(W.WanderMin or 45, W.WanderMax or 90)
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

---------------------------------------------------------------- hearing

local function sourceSafe(src)
	if src.kind == "player" then
		return src.player:GetAttribute("OnRock") == true or not inZone(src.pos)
	end
	return Util.isSafeAt(src.pos) or not inZone(src.pos)
end

local function listen()
	local best, bestScore = nil, 0
	for _, src in ipairs(S.NoiseService.getSources()) do
		local ok = true
		if src.kind == "monster" and (mode == "day" or (src.monster and src.monster.kind == "Mangas")) then
			ok = false
		end
		if ok and not sourceSafe(src) then
			local d = Util.flatDist(src.pos, pos)
			if d < W.HearRange then
				local perceived = src.level * (1 - d / W.HearRange)
				if src.kind ~= "event" and mode == "night" then
					perceived = perceived * S.EventService.wormHearMult()
				end
				-- in the siege the worm is drawn to the monsters' noise far more than to people
				if mode == "siege" and src.kind == "player" then
					perceived = perceived * 0.5
				end
				if perceived >= W.HearThreshold and perceived > bestScore then
					best, bestScore = src, perceived
				end
			end
		end
	end
	return best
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
	elseif src.kind == "monster" then
		return src.monster.alive and src.monster.pos or nil
	end
	return src.pos
end

---------------------------------------------------------------- actions (what every client draws)

local function sendAction(a)
	actionId = actionId + 1
	a.id = actionId
	a.t0 = serverNow() + 0.12 -- a moment of lead so every client starts on the same frame
	act = a
	pain = 0
	remote():FireAllClients("Act", a)
end

local function actionT()
	return act and (serverNow() - act.t0) or 0
end

local function pathClear(a)
	-- a breach or a dive must not come up through rock or out of its zone
	for k = 0, 1, 0.125 do
		local p = WormPath.headAt(a, (a.dur or 1) * k)
		if not canBe(Vector3.new(p.X, 0, p.Z)) then
			return false
		end
	end
	return true
end

local function breach(dir, len, height)
	local d = Util.flat(dir)
	if d.Magnitude < 0.1 then
		return false
	end
	d = d.Unit
	local a = {
		kind = "Breach",
		from = Util.ground(pos),
		dir = d,
		len = len,
		height = height,
		dur = 2.1 + len / 42,
		under = W.Speed * 1.4,
	}
	if not pathClear(a) then
		return false
	end
	sendAction(a)
	heading = d
	return true
end

-- A clear direction to dive in, starting from `at`
local function diveDir(at, prefer)
	local base = Util.flat(prefer or heading)
	if base.Magnitude < 0.1 then
		base = Vector3.new(0, 0, 1)
	end
	base = base.Unit
	local arc = Config.WormStrike.Arc
	for _, ang in ipairs({ 0, 40, -40, 80, -80, 130, -130, 180 }) do
		local d = CFrame.Angles(0, math.rad(ang), 0) * base
		if canBe(at + d * arc) and canBe(at + d * arc * 0.5) then
			return d
		end
	end
	return base
end

local function erupt(at, opts)
	opts = opts or {}
	local ST = Config.WormStrike
	local g = Util.ground(at)
	local a = {
		kind = "Erupt",
		at = g,
		dir = diveDir(g, opts.dir),
		height = opts.height or ST.Height,
		rise = opts.rise or ST.Rise,
		hold = opts.hold or ST.MissHold,
		fall = ST.Fall,
		arc = ST.Arc,
		under = ST.Under,
		roar = opts.roar == true,
		grab = false,
	}
	sendAction(a)
	setState("Strike")
	marker:SetAttribute("Lock", nil)
	pos = g
	publish()
	return a
end

---------------------------------------------------------------- the jaws

local function hideCharacter(player, hide)
	local hrp = Util.hrp(player)
	if not hrp then
		return
	end
	if hide then
		hrp.Anchored = true
		-- inside the worm: far under the sand, where nothing can reach or see it
		hrp.CFrame = CFrame.new(act.at - Vector3.new(0, 45, 0))
	else
		hrp.Anchored = false
	end
end

local function releaseVictim(outcome)
	if not grab then
		return
	end
	local p = grab.player
	grab = nil
	if not p.Parent then
		return
	end
	p:SetAttribute("Swallowed", false)
	p:SetAttribute("SwallowNeed", nil)
	p:SetAttribute("SwallowGot", nil)
	p:SetAttribute("SwallowUntil", nil)
	local hrp = Util.hrp(p)
	local SG = Config.WormStruggle
	if outcome == "spit" or outcome == "release" then
		if hrp and act then
			-- thrown clear, behind the way the worm is about to dive
			local spot = Util.ground(act.at - act.dir * 9) + Vector3.new(0, 7, 0)
			hrp.CFrame = CFrame.lookAt(spot, spot + act.dir)
			hrp.Anchored = false
			hrp.AssemblyLinearVelocity = -act.dir * 26 + Vector3.new(0, 24, 0)
		elseif hrp then
			hrp.Anchored = false
		end
		if outcome == "spit" then
			stat("WormRescues")
			S.PlayerService.damage(p, mode == "day" and SG.SpitDamageDay or SG.SpitDamage, "worm")
			S.Remotes.get("Notify"):FireAllClients(p.DisplayName .. " tore free of the worm's jaws!", "good")
		end
		return
	end
	-- swallowed
	stat("WormEaten")
	if mode == "day" then
		S.Economy.clearPack(p)
		if hrp then
			hrp.Anchored = false
		end
		S.PlayerService.spawn(p, S.MapBuilder.spawnCFrame(0, 1))
		local hum = Util.humanoid(p)
		if hum then
			hum.Health = math.max(1, hum.MaxHealth * 0.35)
		end
		S.Remotes.get("Notify"):FireAllClients(p.DisplayName .. " was swallowed... and spat back up by the village fires. Their pack is gone.", "danger")
	else
		if hrp then
			hrp.Anchored = false
		end
		S.PlayerService.kill(p, "worm")
	end
end

local function startGrab(p)
	local SG = Config.WormStruggle
	local need = SG.Presses[mode == "day" and "Day" or (mode == "siege" and 2 or math.clamp(S.State:GetAttribute("Night") or 1, 1, 3))]
	need = math.max(4, math.floor(need * (mods.StruggleMult or 1) + 0.5))
	grab = { player = p, need = need, got = 0, untilT = os.clock() + SG.Time }
	-- let go of whatever they held: the drum falls, a carried friend drops
	S.DrumService.dropFrom(p)
	local carried = p:GetAttribute("Carrying")
	if carried and carried ~= 0 then
		local other = Players:GetPlayerByUserId(carried)
		if other then
			S.PlayerService.drop(other)
		end
	end
	p:SetAttribute("Swallowed", true)
	p:SetAttribute("SwallowNeed", need)
	p:SetAttribute("SwallowGot", 0)
	p:SetAttribute("SwallowUntil", serverNow() + SG.Time)
	hideCharacter(p, true)
	act.grab = true
	remote():FireAllClients("Grab", act.id, p.UserId, need, serverNow() + SG.Time)
	S.Remotes.get("Notify"):FireAllClients(p.DisplayName .. " is in the worm's jaws! Shoot it, hit it, get them out!", "danger")
end

local function endHold(outcome)
	if not act or act.kind ~= "Erupt" or act.holdEnd then
		return
	end
	act.holdEnd = math.max(act.rise, actionT())
	act.outcome = outcome
	local victimId = grab and grab.player.UserId or 0
	remote():FireAllClients("End", act.id, act.holdEnd, outcome, victimId)
	if grab then
		releaseVictim(outcome)
	end
end

local function graze(p, at)
	local hrp = Util.hrp(p)
	if not hrp then
		return
	end
	local away = Util.flat(hrp.Position - at)
	if away.Magnitude < 0.1 then
		away = Vector3.new(1, 0, 0)
	end
	hrp.AssemblyLinearVelocity = away.Unit * 34 + Vector3.new(0, 26, 0)
	S.PlayerService.damage(p, Config.WormStruggle.GrazeDamage, "worm")
	S.Remotes.get("Combat"):FireClient(p, "Knock", away.Unit * 34 + Vector3.new(0, 26, 0))
end

local function bite()
	local at = act.at
	local R = W.KillRadius
	-- people: the nearest one is caught, everyone else in reach is thrown aside
	local caught, cd
	local near = {}
	for _, p in ipairs(S.PlayerService.activePlayers()) do
		local hrp = Util.hrp(p)
		if hrp and not p:GetAttribute("OnRock") and not Util.isSafeAt(hrp.Position) then
			local d = Util.flatDist(hrp.Position, at)
			if d < R and hrp.Position.Y < at.Y + 14 then
				table.insert(near, p)
				if not cd or d < cd then
					caught, cd = p, d
				end
			end
		end
	end
	for _, p in ipairs(near) do
		if p ~= caught then
			graze(p, at)
		end
	end
	for _, camel in ipairs(S.CamelService.list()) do
		if Util.flatDist(camel.position, at) < R + 2 and not Util.isSafeAt(camel.position) then
			S.CamelService.kill(camel, "worm")
		end
	end
	local ate = 0
	for _, m in ipairs(S.MonsterService.list()) do
		if m.alive and m.kind ~= "Mangas" and Util.flatDist(m.pos, at) < R + m.def.Radius then
			m.model:SetAttribute("Eaten", true)
			S.MonsterService.kill(m, nil)
			ate = ate + 1
		end
	end
	if ate > 0 then
		stat("WormMonsters", ate)
	end
	-- it came up under someone and they were already out of the ring: a dodge
	if not caught and act.targetKind == "player" then
		stat("WormDodges")
	end
	if ate > 0 and mode == "siege" and not siegeNotified then
		siegeNotified = true
		S.Remotes.get("Notify"):FireAllClients("The death worm hunts the noise of the battle. It just ate one of them. Stay inside the yard.", "warn")
	end
	if caught then
		startGrab(caught)
	end
end

---------------------------------------------------------------- hits from players

-- Capsules along the part of the worm that is out of the sand right now
local function exposedCapsules()
	if not act then
		return nil
	end
	local t = actionT()
	if t < 0 then
		return nil
	end
	local pts = {}
	if act.kind == "Erupt" then
		local he = WormPath.holdEnd(act)
		if t <= he then
			table.insert(pts, WormPath.headAt(act, t))
			table.insert(pts, act.at + Vector3.new(0, act.height * 0.5, 0))
			table.insert(pts, act.at)
		else
			for k = 0, 8 do
				table.insert(pts, WormPath.headAt(act, t - k * 0.11))
			end
		end
	else
		for k = 0, 8 do
			table.insert(pts, WormPath.headAt(act, t - k * 0.16))
		end
	end
	local caps = {}
	for i = 1, #pts - 1 do
		table.insert(caps, { pts[i], pts[i + 1] })
	end
	return caps
end

local function closestOnSegment(p, a, b)
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return a
	end
	local k = math.clamp((p - a):Dot(ab) / len2, 0, 1)
	return a + ab * k
end

-- A ray (origin, unit dir, max length) against the exposed worm. Returns the hit point or nil.
function WormAI.rayHit(origin, dir, maxT)
	local caps = exposedCapsules()
	if not caps then
		return nil
	end
	local best
	for _, c in ipairs(caps) do
		-- sample along the ray near the capsule; cheap and plenty precise for a 4.5-stud body
		local a, b = c[1], c[2]
		local mid = (a + b) / 2
		local tMid = math.clamp((mid - origin):Dot(dir), 0, maxT)
		for _, dt in ipairs({ -6, -3, 0, 3, 6 }) do
			local tt = math.clamp(tMid + dt, 0, maxT)
			local p = origin + dir * tt
			local q = closestOnSegment(p, a, b)
			if (p - q).Magnitude <= 4.6 and q.Y > (act.at and act.at.Y or 0) - 2 then
				if not best or tt < best.t then
					best = { t = tt, pos = p }
				end
			end
		end
	end
	return best and best.pos or nil
end

-- A melee swing from `origin` reaching `range`: true when it lands on the worm
function WormAI.meleeHit(origin, range)
	local caps = exposedCapsules()
	if not caps then
		return false
	end
	for _, c in ipairs(caps) do
		local q = closestOnSegment(origin, c[1], c[2])
		if (q - origin).Magnitude <= range + 4.5 then
			return true
		end
	end
	return false
end

-- Damage from a player's weapon. Helps whoever is in the jaws; enough of it makes the worm recoil.
function WormAI.hurt(player, amount, hitPos)
	if not act then
		return
	end
	pain = pain + amount
	remote():FireAllClients("Hurt", act.id, hitPos)
	if grab and grab.player ~= player then
		grab.got = grab.got + amount / Config.WormStruggle.DamagePerPress
		grab.player:SetAttribute("SwallowGot", math.floor(grab.got))
		if grab.got >= grab.need then
			endHold("spit")
		end
	elseif not grab and act.kind == "Erupt" and act.roar and pain >= W.FlinchAt then
		endHold("flinch")
		stateUntil = os.clock() + W.Cooldown + 6
		S.Remotes.get("Notify"):FireAllClients("The worm recoils from your weapons and dives!", "good")
	end
end

local function onStruggle(player)
	if not grab or grab.player ~= player then
		return
	end
	local now = os.clock()
	local last = lastStruggle[player] or 0
	if now - last < 1 / 15 then
		return
	end
	lastStruggle[player] = now
	grab.got = grab.got + 1
	player:SetAttribute("SwallowGot", math.floor(grab.got))
	if grab.got >= grab.need then
		endHold("spit")
	end
end

---------------------------------------------------------------- the loop

local function updateAction()
	local t = actionT()
	if act.kind == "Breach" then
		-- the worm is where its head is
		local h = WormPath.headAt(act, t)
		pos = Util.ground(Vector3.new(h.X, 0, h.Z))
		heading = act.dir
		publish()
		if t > act.dur + 0.3 then
			act = nil
		end
		return
	end
	-- erupt
	if not act.bit and t >= act.rise * 0.82 then
		act.bit = true
		if not act.roar then
			bite()
		end
	end
	if grab then
		if not grab.player.Parent or grab.player:GetAttribute("Dead") then
			grab = nil
			endHold("release")
		elseif os.clock() >= grab.untilT then
			endHold("gulp")
		end
	end
	local he = WormPath.holdEnd(act)
	if he < WormPath.GRAB_HOLD and t >= he + act.fall and state == "Strike" then
		-- underground again: swim away along the dive
		pos = Util.ground(WormPath.diveAt(act))
		heading = act.dir
		setState("Cooldown")
		local extra = (act.outcome == "spit" or act.outcome == "flinch") and 8 or 0
		stateUntil = os.clock() + W.Cooldown + extra
		goal = clampToMap(pos + act.dir * 40)
	end
	if he < WormPath.GRAB_HOLD and t > WormPath.duration(act) then
		act = nil
	end
end

local function tick(dt)
	if mode == "off" or state == "Off" or state == "Dormant" then
		return
	end
	local now = os.clock()
	if act then
		updateAction()
		if state == "Strike" then
			return
		end
	end

	if state == "Telegraph" then
		if lockPos and Util.isSafeAt(lockPos) then
			-- its prey made it onto stone: it hits rock and turns away
			marker:SetAttribute("Lock", nil)
			setState("Cooldown")
			stateUntil = now + W.Cooldown * 0.5
			return
		end
		pos = pos:Lerp(lockPos, math.min(1, dt * 4))
		publish()
		if now >= stateUntil then
			local a = erupt(lockPos, { dir = heading })
			a.targetKind = target and target.kind or nil
		end
		return
	end

	if state == "Cooldown" then
		if act == nil or act.kind ~= "Breach" then
			stepToward(goal or pos, W.WanderSpeed, dt)
		end
		publish()
		if now >= stateUntil then
			target = nil
			pickWanderGoal()
			setState("Wander")
		end
		return
	end

	local heard = listen()
	if heard then
		if state == "Wander" and mods.WormVision then
			S.Remotes.get("WormVision"):FireAllClients(pos)
		end
		if heard.kind == "camel" and not heard.camel.lost and (state ~= "Hunt" or target == nil or target.kind ~= "camel") and now - lastCamelWarn > 20 then
			lastCamelWarn = now
			S.Remotes.get("Notify"):FireAllClients("The worm hears your camels! Lead them onto rock, or press K so they kneel (silent).", "warn")
		end
		target = heard
		goal = heard.pos
		lastHeard = now
		if state ~= "Hunt" then
			setState("Hunt")
			marker:SetAttribute("Target", heard.kind == "player" and heard.player.UserId or 0)
		end
	end

	if act then
		-- mid-breach: the path carries it
		return
	end

	if state == "Hunt" then
		local tp = targetPos(target)
		if tp and now - lastHeard < W.MemoryTime then
			goal = tp
		end
		local d = tp and Util.flatDist(tp, pos) or math.huge
		-- far off: breach toward the prey now and then, so it can be seen coming
		if tp and d > 36 and d < 140 and now > nextBreach then
			nextBreach = now + W.BreachEvery * rng:NextNumber(0.8, 1.25)
			if breach(tp - pos, math.min(46, d - 12), 8 + rng:NextNumber() * 4) then
				return
			end
		end
		stepToward(goal, W.Speed, dt)
		if tp then
			local onRock = sourceSafe({ kind = target.kind, player = target.player, pos = tp })
			local close = d < W.LungeDistance
			if target.kind == "event" then
				close = d < 4
			end
			if close and not onRock and now - lastHeard < 1.5 then
				lockPos = Util.ground(tp)
				-- a running monster does not stop to look down: strike where it will be
				if target.kind == "monster" and target.monster.alive then
					local lead = tp + target.monster.yaw * (target.monster.speed or 0) * W.TelegraphTime * 0.85
					if canBe(lead) then
						lockPos = Util.ground(lead)
					end
				end
				setState("Telegraph")
				stateUntil = now + W.TelegraphTime
				marker:SetAttribute("Lock", lockPos)
				marker:SetAttribute("LockR", W.KillRadius)
				marker:SetAttribute("LockT0", serverNow())
				marker:SetAttribute("LockDur", W.TelegraphTime)
				marker:SetAttribute("Target", target.kind == "player" and target.player.UserId or 0)
				publish()
				return
			end
		end
		if now - lastHeard > W.MemoryTime and Util.flatDist(goal, pos) < 3 then
			target = nil
			marker:SetAttribute("Target", 0)
			pickWanderGoal()
			setState("Wander")
		end
	elseif state == "Wander" then
		-- a glimpse now and then: a long back rolling out of the dunes, far from everyone
		local c = partyCenter()
		if c and now > nextBreach then
			local d = Util.flatDist(c, pos)
			if d > 45 and d < 130 then
				nextBreach = now + W.WanderBreachEvery * rng:NextNumber(0.8, 1.3)
				if breach(heading, 40, 6 + rng:NextNumber() * 3) then
					return
				end
			end
		end
		if not goal or now - goalSince > 10 or stepToward(goal, W.WanderSpeed, dt) then
			pickWanderGoal()
		end
	end
	publish()
end

---------------------------------------------------------------- modes

local function numbers(base, overrides)
	local t = {}
	for k, v in pairs(Config.Worm) do
		t[k] = v
	end
	for k, v in pairs(base or {}) do
		t[k] = v
	end
	for k, v in pairs(overrides or {}) do
		t[k] = v
	end
	return t
end

local function reset()
	if grab then
		endHold("release")
	end
	grab = nil
	act = nil
	target = nil
	lockPos = nil
	pain = 0
	if marker then
		marker:SetAttribute("Lock", nil)
		marker:SetAttribute("Target", 0)
	end
	remote():FireAllClients("Stop")
end

local function activate(m, numbersTable, start)
	reset()
	mode = m
	W = numbersTable
	pos = Util.ground(clampToMap(start))
	heading = Vector3.new(0, 0, 1)
	target = nil
	nextBreach = os.clock() + 8
	pickWanderGoal()
	marker.Parent = Workspace
	marker:SetAttribute("Mode", m)
	setState("Wander")
	publish()
end

-- Nights: the open desert
function WormAI.begin(night, modifiers)
	mods = modifiers or {}
	local W2 = numbers(nil, Config.WormByNight[night])
	local c = partyCenter() or S.MapBuilder.camps[math.max(night - 1, 0)].center
	activate("night", W2, c + Vector3.new(rng:NextNumber(-60, 60), 0, W2.StartDistance))
	-- the first night opens with the worm itself: it rears up on the road ahead, roars, and dives
	if night == 1 then
		task.delay(22, function()
			if mode == "night" and state == "Wander" and not act then
				local cc = partyCenter()
				if cc then
					local ahead = S.MapBuilder.camps[1].center - cc
					ahead = Util.flat(ahead).Magnitude > 1 and Util.flat(ahead).Unit or Vector3.new(0, 0, 1)
					if WormAI.reveal(cc + ahead * 85, -ahead) then
						S.QuestService.unlockBestiary("Worm")
						S.Remotes.get("Notify"):FireAllClients("The dunes ahead heave. Something enormous rises out of the sand.", "danger")
						task.delay(5, function()
							S.Remotes.get("Notify"):FireAllClients("The death worm hunts by sound. Walk, don't run, stay off open sand when it is near, and rest on rock.", "warn")
						end)
					end
				end
			end
		end)
	end
end

-- The village by day: the outskirts only, and only once it has shown itself (VillageService decides)
function WormAI.beginDay(center, avoid)
	reset()
	mods = {}
	mode = "day"
	W = numbers(Config.WormDay)
	zone = { center = center, avoid = avoid }
	pos = Util.ground(center + Vector3.new(0, 0, -(avoid + 60)))
	revealDone = false
	marker.Parent = Workspace
	marker:SetAttribute("Mode", "day")
	setState("Dormant")
	publish()
end

-- The siege: the sand outside the fort, hunting the monsters' noise
function WormAI.beginSiege(center, radius)
	mods = {}
	zone = { center = center, radius = radius }
	local a = rng:NextNumber(0, math.pi * 2)
	activate("siege", numbers(Config.WormSiege), center + Vector3.new(math.cos(a), 0, math.sin(a)) * (radius + 45))
end

-- The worm shows itself: it rises at `at`, roars, and dives (facing `face` if given)
function WormAI.reveal(at, face)
	if mode == "off" then
		return false
	end
	local g = Util.ground(at)
	if not canBe(g) then
		-- find sand nearby
		local found
		for r = 8, 40, 8 do
			for k = 0, 7 do
				local a = k / 8 * math.pi * 2
				local p = g + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
				if canBe(p) then
					found = Util.ground(p)
					break
				end
			end
			if found then
				break
			end
		end
		if not found then
			return false
		end
		g = found
	end
	reset()
	pos = g
	revealDone = true
	local dir = face and Util.flat(face) or heading
	erupt(g, { roar = true, hold = Config.WormStrike.RoarHold, height = Config.WormStrike.Height + 6, rise = 1.4, dir = dir })
	return true
end

-- After the reveal in the village: start hunting the outskirts
function WormAI.wake()
	if mode ~= "off" and state == "Dormant" then
		setState("Wander")
		pickWanderGoal()
	end
end

function WormAI.revealed()
	return revealDone
end

function WormAI.stop()
	reset()
	mode = "off"
	setState("Off")
	target = nil
	if marker then
		marker.Parent = nil
	end
end

function WormAI.mode()
	return mode
end

function WormAI.revealables()
	if state ~= "Off" and state ~= "Dormant" and marker and marker.Parent then
		return { marker }
	end
	return {}
end

function WormAI.position()
	if state == "Dormant" then
		return pos, "Off"
	end
	return pos, state
end

-- Studio test hook: make it strike right here
function WormAI.debugStrike(at)
	if mode == "off" then
		activate("night", numbers(nil, Config.WormByNight[1]), at)
	end
	if state == "Dormant" then
		setState("Wander")
	end
	lockPos = Util.ground(at)
	setState("Telegraph")
	W.TelegraphTime = W.TelegraphTime or 1.5
	stateUntil = os.clock() + W.TelegraphTime
	marker:SetAttribute("Lock", lockPos)
	marker:SetAttribute("LockR", W.KillRadius)
	marker:SetAttribute("LockT0", serverNow())
	marker:SetAttribute("LockDur", W.TelegraphTime)
end

-- The worm's skin and mouth materials (generated). The place file has them; if it does not, make them.
local function ensureMaterials()
	local MS = game:GetService("MaterialService")
	local defs = {
		{ "WormHide", Enum.Material.Leather, "rbxassetid://91440437302859", "rbxassetid://86557262628798", "rbxassetid://95529904972875", "rbxassetid://123892148143655" },
		{ "WormGullet", Enum.Material.Rubber, "rbxassetid://88281040930945", "rbxassetid://104691102102593", "rbxassetid://122761060054813", "rbxassetid://104958839937851" },
	}
	for _, d in ipairs(defs) do
		local found = false
		for _, v in ipairs(MS:GetDescendants()) do
			if v:IsA("MaterialVariant") and v.Name == d[1] then
				found = true
				break
			end
		end
		if not found then
			pcall(function()
				local v = Instance.new("MaterialVariant")
				v.Name = d[1]
				v.BaseMaterial = d[2]
				v.ColorMap = d[3]
				v.NormalMap = d[4]
				v.MetalnessMap = d[5]
				v.RoughnessMap = d[6]
				v.MaterialPattern = Enum.MaterialPattern.Organic
				v.StudsPerTile = 10
				v.Parent = MS
			end)
		end
	end
end

function WormAI.init(services)
	S = services
	ensureMaterials()
	Config = S.Config
	Util = S.Util
	WormPath = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WormPath"))
	W = numbers()
	-- the logical anchor clients read (position, state, the strike ring); the worm itself is drawn by WormFX
	marker = Instance.new("Part")
	marker.Name = "WormMarker"
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 1
	marker.Size = Vector3.new(1, 1, 1)
	marker:SetAttribute("State", "Off")
end

function WormAI.start()
	remote().OnServerEvent:Connect(function(player, kind)
		if kind == "Struggle" then
			onStruggle(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		lastStruggle[p] = nil
		if grab and grab.player == p then
			grab = nil
			endHold("release")
		end
	end)
	while true do
		local dt = task.wait(0.1)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[WormAI] " .. tostring(err))
		end
	end
end

return WormAI
