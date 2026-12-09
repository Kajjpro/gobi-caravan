-- The defense of Camp One. Runs the whole siege as one story:
--   arrival -> [build time -> round -> reward -> vote] x3, with a boss at the end of round 3 -> revelation.
-- Everything is server-side: spawning, counting, rewards, perk voting, defeat and restart. Clients only
-- read GameState attributes and listen to the "Story" remote to show it.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local SiegeService = {}

local S, Config, Util, Story
local rng = Random.new()

local token = 0
local active = false
local bellVotes = {}
local snapshotData
local takenPerks = {}
local pending = 0 -- monsters scheduled but not yet spawned
local bossModel
local votes = {}
local voteOpen = false

local DIRS = {
	N = Vector3.new(0, 0, 1),
	S = Vector3.new(0, 0, -1),
	E = Vector3.new(1, 0, 0),
	W = Vector3.new(-1, 0, 0),
}
local SIDE_NAMES = { N = "the north", S = "the south", E = "the east", W = "the west" }

local function setS(k, v)
	S.State:SetAttribute(k, v)
end

local function story(...)
	S.Remotes.get("Story"):FireAllClients(...)
end

local function notifyAll(text, kind)
	S.Remotes.get("Notify"):FireAllClients(text, kind or "info")
end

local function stale(my)
	return my ~= token or not active
end

-- Waits seconds, returns false if the siege was aborted meanwhile
local function pause(seconds, my)
	local t = 0
	while t < seconds do
		t = t + task.wait(0.1)
		if stale(my) then
			return false
		end
	end
	return true
end

---------------------------------------------------------------- players

local function aliveStanding()
	local n = 0
	for _, p in ipairs(Players:GetPlayers()) do
		local hum = Util.humanoid(p)
		if hum and hum.Health > 0 and not p:GetAttribute("Dead") and not p:GetAttribute("Downed") and Util.hrp(p) then
			n = n + 1
		end
	end
	return n
end

local function everyoneLost()
	return #Players:GetPlayers() > 0 and aliveStanding() == 0
end

-- Dead players come back at the start of every phase; everyone is put in the yard when asked
local function reviveEveryone(healFull)
	local slot = 0
	for _, p in ipairs(Players:GetPlayers()) do
		slot = slot + 1
		if p:GetAttribute("Dead") or not Util.hrp(p) then
			S.DrumService.stash()
			S.PlayerService.spawn(p, S.MapBuilder.spawnCFrame(1, slot))
			S.DrumService.ensure(nil)
		elseif p:GetAttribute("Downed") then
			S.PlayerService.revive(p)
		end
		if healFull then
			local hum = Util.humanoid(p)
			if hum then
				hum.Health = hum.MaxHealth
			end
			p:SetAttribute("Warmth", Config.Warmth.Max)
		end
	end
end

local function toYard()
	local slot = 0
	for _, p in ipairs(Players:GetPlayers()) do
		slot = slot + 1
		local char = p.Character
		if char and Util.hrp(p) and not p:GetAttribute("Dead") then
			char:PivotTo(S.MapBuilder.spawnCFrame(1, slot))
		end
	end
end

---------------------------------------------------------------- spawning

local function sidePoint(side)
	local o = S.BaseService.origin().Position
	local d = DIRS[side] or DIRS.N
	local perp = Vector3.new(-d.Z, 0, d.X)
	local dist = (side == "E" or side == "W") and 84 or 92
	return o + d * (dist + rng:NextNumber() * 10) + perp * (rng:NextNumber() - 0.5) * 36
end

local function scaledCount(n)
	return math.max(1, math.floor(n * S.MonsterService.countScale() + 0.5))
end

-- Starts a group: it spawns one monster at a time so they do not stack on one point
local function spawnGroup(group, my)
	local side, kinds = group[2], group[3]
	local list = {}
	local summary = {}
	for kind, n in pairs(kinds) do
		local c = scaledCount(n)
		summary[kind] = c
		for _ = 1, c do
			table.insert(list, kind)
		end
	end
	-- big ones first
	table.sort(list, function(a, b)
		return S.Config.Monsters[a].Radius > S.Config.Monsters[b].Radius
	end)
	pending = pending + #list
	story("Incoming", side, summary)
	task.spawn(function()
		for _, kind in ipairs(list) do
			if stale(my) then
				pending = 0
				return
			end
			local pos = sidePoint(side)
			S.MonsterService.spawn(kind, pos, { face = S.BaseService.origin().Position })
			pending = pending - 1
			task.wait(0.55)
		end
	end)
end

local function totalFor(round)
	local n = 0
	for _, g in ipairs(Config.Waves[round].Groups) do
		for _, c in pairs(g[3]) do
			n = n + scaledCount(c)
		end
	end
	return n
end

---------------------------------------------------------------- rewards and perks

local function giveReward(r)
	local rw = Config.Waves[r].Reward
	local lost = {}
	-- the reward is a chest in the courtyard: open it and it bursts into coins and supplies
	local cap = S.Economy.cap()
	for _, res in ipairs(Config.Econ.Resources) do
		local n = rw[res] or 0
		local room = cap - S.Economy.stock(res)
		if n > room then
			lost[res] = n - math.max(0, room)
		end
	end
	S.LootService.chest(S.BaseService.heartPosition() + Vector3.new(0, 0, -9), rw, "Round " .. r .. " supply chest")
	story("Reward", r, rw, lost)
end

local function applyPerk(id)
	if id == "Fury" then
		setS("DamageMult", (S.State:GetAttribute("DamageMult") or 1) * 1.25)
	elseif id == "Bulwark" then
		S.BaseService.restoreFraction(1)
	elseif id == "Cache" then
		S.Economy.addStock("Wood", 30)
		S.Economy.addStock("Iron", 20)
		S.Economy.addStock("Felt", 10)
	elseif id == "Rite" then
		reviveEveryone(true)
	elseif id == "Sharpshot" then
		setS("RangedMult", (S.State:GetAttribute("RangedMult") or 1) * 1.35)
	elseif id == "Mender" then
		setS("RepairMult", 0.5)
	end
	table.insert(takenPerks, id)
end

local function runVote(my)
	local pool = {}
	for _, id in ipairs(Config.PerkOrder) do
		if not table.find(takenPerks, id) then
			table.insert(pool, id)
		end
	end
	if #pool == 0 then
		return
	end
	local options = {}
	while #options < 3 and #pool > 0 do
		table.insert(options, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	votes = {}
	voteOpen = true
	local seconds = 22
	setS("PerkA", options[1] or "")
	setS("PerkB", options[2] or "")
	setS("PerkC", options[3] or "")
	story("PerkVote", options, seconds)
	local t = 0
	while t < seconds do
		t = t + task.wait(0.25)
		if stale(my) then
			voteOpen = false
			return
		end
		local cast, total = 0, 0
		for _, p in ipairs(Players:GetPlayers()) do
			total = total + 1
			if votes[p] then
				cast = cast + 1
			end
		end
		setS("PerkVotes", cast .. "/" .. total)
		if total > 0 and cast >= total then
			break
		end
	end
	voteOpen = false
	local tally = {}
	for _, idx in pairs(votes) do
		tally[idx] = (tally[idx] or 0) + 1
	end
	local bestN, bestList = 0, {}
	for i = 1, #options do
		local n = tally[i] or 0
		if n > bestN then
			bestN, bestList = n, { i }
		elseif n == bestN then
			table.insert(bestList, i)
		end
	end
	local pick = bestList[rng:NextInteger(1, #bestList)]
	local id = options[pick]
	applyPerk(id)
	setS("PerkA", "")
	setS("PerkB", "")
	setS("PerkC", "")
	story("PerkResult", id)
	pause(3.5, my)
end

---------------------------------------------------------------- phases

local function takeSnapshot(r)
	snapshotData = {
		round = r,
		base = S.BaseService.snapshot(),
		eco = S.Economy.snapshot(),
		perks = table.clone(takenPerks),
		dmg = S.State:GetAttribute("DamageMult"),
		ranged = S.State:GetAttribute("RangedMult"),
		repair = S.State:GetAttribute("RepairMult"),
	}
end

local function restoreSnapshot()
	if not snapshotData then
		return
	end
	S.BaseService.restore(snapshotData.base)
	S.Economy.restore(snapshotData.eco)
	takenPerks = table.clone(snapshotData.perks)
	setS("DamageMult", snapshotData.dmg)
	setS("RangedMult", snapshotData.ranged)
	setS("RepairMult", snapshotData.repair)
end

local function buildPhase(r, my)
	setS("SiegePhase", "Build")
	setS("SiegeRound", r)
	setS("RoundName", Config.Waves[r].Name)
	setS("RoundHint", Config.Waves[r].Hint)
	setS("SiegeTotal", totalFor(r))
	setS("SiegeAlive", 0)
	bellVotes = {}
	setS("SiegeReady", 0)
	local timer = Config.Waves.PrepTime[r]
	local total = timer
	setS("SiegeTimerMax", total)
	setS("SiegeTimer", timer)
	if r == 1 then
		notifyAll("Build time. Look at a wall, press Q to build or upgrade, R to repair. Ring the bell when you are ready.", "info")
	else
		notifyAll("Round " .. r .. " is coming. Repair, upgrade, spend what you earned.", "info")
	end
	local last = os.clock()
	while timer > 0 do
		task.wait(0.25)
		if stale(my) then
			return false
		end
		local now = os.clock()
		timer = timer - (now - last)
		last = now
		-- everyone ready: shorten the wait
		local players = #Players:GetPlayers()
		local ready = 0
		for p in pairs(bellVotes) do
			if p.Parent then
				ready = ready + 1
			end
		end
		setS("SiegeReady", ready)
		setS("SiegePlayers", players)
		if players > 0 and ready >= players and timer > 6 then
			timer = 6
			notifyAll("Everyone is ready. The round begins in 6 seconds.", "warn")
		end
		setS("SiegeTimer", math.max(0, math.ceil(timer)))
		if everyoneLost() then
			return "lost"
		end
	end
	return true
end

local function roundPhase(r, my)
	local W = Config.Waves[r]
	setS("SiegePhase", "Round")
	setS("SiegeRound", r)
	setS("SiegeTimer", 0)
	local total = totalFor(r)
	setS("SiegeTotal", total)
	S.State:SetAttribute("SiegeKills", 0)
	story("RoundStart", r, W.Name, W.Hint, Story.RoundStart[r])
	pending = 0
	local t0 = os.clock()
	local gi = 1
	local lastGroupT = W.Groups[#W.Groups][1]
	local bossStarted = false
	local nextBoss = (r == 3) and (lastGroupT + (W.BossDelay or 35)) or math.huge
	local wormOn = false
	while true do
		task.wait(0.25)
		if stale(my) then
			return false
		end
		local now = os.clock() - t0
		-- a while into each round the noise of the battle wakes the death worm: it circles the fort
		-- under the sand and takes whatever runs out there, monster or man
		if not wormOn and now > 20 + (3 - r) * 8 and not bossStarted then
			wormOn = true
			S.WormAI.beginSiege(S.MapBuilder.camps[1].center, Config.Map.FortCampRadius)
		end
		while gi <= #W.Groups and now >= W.Groups[gi][1] do
			spawnGroup(W.Groups[gi], my)
			gi = gi + 1
		end
		local alive = S.MonsterService.aliveCount()
		local spawnedAll = gi > #W.Groups and pending <= 0
		setS("SiegeAlive", alive + pending)
		setS("SiegeFort", S.State:GetAttribute("FortIntegrity") or 0)

		if everyoneLost() then
			return "lost"
		end

		if r == 3 and not bossStarted and spawnedAll and (alive == 0 or now >= nextBoss) then
			bossStarted = true
			S.WormAI.stop() -- the Warden's fight is its own
			local res = SiegeService.bossFight(my)
			if res == "lost" or res == false then
				return res
			end
			return true
		end

		if r < 3 and spawnedAll and alive == 0 then
			return true
		end

		-- nothing gets stuck: late stragglers are told to hunt, and finally removed
		if spawnedAll and now > lastGroupT + 150 then
			for _, m in ipairs(S.MonsterService.list()) do
				if m.alive then
					m.hunt = true
				end
			end
		end
		if spawnedAll and now > lastGroupT + 260 and r < 3 then
			for _, m in ipairs(S.MonsterService.list()) do
				if m.alive then
					S.MonsterService.kill(m, nil)
				end
			end
		end
	end
end

function SiegeService.bossFight(my)
	setS("SiegePhase", "Boss")
	setS("FreezeMonsters", true)
	-- the intro: the ground opens, everything holds its breath
	story("BossIntro", Story.BossIntro)
	if not pause(2.6, my) then
		setS("FreezeMonsters", false)
		return false
	end
	local boss = S.BossService.spawn()
	bossModel = boss and boss.model
	if not boss then
		setS("FreezeMonsters", false)
		return true
	end
	if not pause(7.6, my) then
		setS("FreezeMonsters", false)
		return false
	end
	setS("FreezeMonsters", false)
	notifyAll("The Warden has risen. Watch the ground: every attack is marked before it lands.", "warn")
	while boss.alive do
		task.wait(0.2)
		if stale(my) then
			return false
		end
		setS("BossHp", math.max(0, math.floor(boss.hp)))
		setS("SiegeAlive", S.MonsterService.aliveCount())
		if everyoneLost() then
			return "lost"
		end
	end
	setS("BossHp", 0)
	return true
end

local function victory(my)
	setS("SiegePhase", "Victory")
	setS("FreezeMonsters", true)
	story("BossDeath")
	for _, m in ipairs(S.MonsterService.list()) do
		if m.alive and m.kind ~= "Mangas" then
			S.MonsterService.kill(m, nil)
		end
	end
	if not pause(8, my) then
		return false
	end
	setS("FreezeMonsters", false)
	S.MonsterService.clearAll()
	reviveEveryone(true)
	giveReward(3)
	pause(5, my)
	story("Cards", Story.Victory.title, Story.Victory.cards, "victory", Story.Victory.closing, Story.Victory.next)
	local secs = #Story.Victory.cards * 6.2 + 9
	return pause(secs, my)
end

local function defeat(my, r)
	setS("SiegePhase", "Defeat")
	S.State:SetAttribute("Retries", (S.State:GetAttribute("Retries") or 0) + 1)
	setS("FreezeMonsters", false)
	story("Defeat", 9)
	pause(9, my)
	if stale(my) then
		return false
	end
	S.MonsterService.clearAll()
	restoreSnapshot()
	reviveEveryone(true)
	toYard()
	S.DrumService.ensure(nil)
	pending = 0
	return true
end

---------------------------------------------------------------- public

function SiegeService.ringBell(player)
	if not active or voteOpen or S.State:GetAttribute("SiegePhase") ~= "Build" then
		return
	end
	if bellVotes[player] then
		bellVotes[player] = nil
		notifyAll(player.DisplayName .. " is not ready yet.", "info")
	else
		bellVotes[player] = true
		notifyAll(player.DisplayName .. " rang the war bell: ready.", "info")
	end
end

function SiegeService.isActive()
	return active
end

function SiegeService.abort()
	token = token + 1
	active = false
	S.WormAI.stop()
	setS("Siege", false)
	setS("FortOpen", false)
	setS("SiegePhase", "")
	setS("FreezeMonsters", false)
	voteOpen = false
	pending = 0
	bellVotes = {}
	if S.BaseService.isBuilt() then
		S.BaseService.teardown()
	end
end

-- Returns "won" or nil if aborted
function SiegeService.run()
	token = token + 1
	local my = token
	active = true
	takenPerks = {}
	setS("Siege", true)
	setS("FortOpen", false)
	setS("FreezeMonsters", false)
	setS("DamageMult", 1)
	setS("RangedMult", 1)
	setS("RepairMult", 1)
	setS("BreachCount", 0)
	setS("StructuresBuilt", 0)
	S.MonsterService.clearAll()

	S.BaseService.setup(S.MapBuilder.camps[1].center)
	toYard()

	-- arrival: the story reveal, with the fort visible behind it
	story("Cards", Story.Arrival.title, Story.Arrival.lines, "arrival")
	if not pause(#Story.Arrival.lines * 3.4 + 3, my) then
		return nil
	end
	setS("FortOpen", true)

	local r = 1
	while r <= 3 do
		if stale(my) then
			return nil
		end
		takeSnapshot(r)
		reviveEveryone(false)
		local res = buildPhase(r, my)
		if res == false then
			return nil
		end
		if res == "lost" then
			if defeat(my, r) == false then
				return nil
			end
			-- same round again
		else
			res = roundPhase(r, my)
			S.WormAI.stop()
			if res == false then
				return nil
			end
			if res == "lost" then
				if defeat(my, r) == false then
					return nil
				end
			else
				-- cleared (the boss is cleared away after its death scene)
				if r < 3 then
					S.MonsterService.clearAll()
				end
				setS("SiegePhase", "Clear")
				if r < 3 then
					story("RoundClear", r)
					if not pause(Config.Waves.ClearTime, my) then
						return nil
					end
					giveReward(r)
					S.BaseService.restoreFraction(0.2)
					reviveEveryone(false)
					pause(4, my)
					runVote(my)
					r = r + 1
				else
					if victory(my) == false then
						return nil
					end
					break
				end
			end
		end
	end

	setS("FortOpen", false)
	setS("Siege", false)
	setS("SiegePhase", "")
	active = false
	return "won"
end

function SiegeService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	Story = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Story"))
	S.State:SetAttribute("Siege", false)
	S.State:SetAttribute("FortOpen", false)
	S.State:SetAttribute("SiegePhase", "")
end

function SiegeService.start()
	S.Remotes.get("Story").OnServerEvent:Connect(function(player, action, a)
		if action == "Vote" and voteOpen and type(a) == "number" and a >= 1 and a <= 3 and a == math.floor(a) then
			local id = S.State:GetAttribute(({ "PerkA", "PerkB", "PerkC" })[a])
			if id and id ~= "" then
				votes[player] = a
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		bellVotes[p] = nil
		votes[p] = nil
	end)
	S.MonsterService.setOnKilled(function(m)
		if m.kind == "Mangas" then
			S.State:SetAttribute("BossHp", 0)
		end
		if active and S.State:GetAttribute("SiegePhase") == "Round" then
			S.State:SetAttribute("SiegeKills", (S.State:GetAttribute("SiegeKills") or 0) + 1)
		end
	end)
end

return SiegeService
