-- The caravan's quest chain in the village, the journal (places found) and the bestiary (what the
-- caravan has learned about each monster). Quests are shared by the whole party; every objective is a
-- count computed from run-wide totals, so doing things in any order still counts and nothing is lost.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local QuestService = {}

local S, Config, Story

local index = 0 -- 0 = not started, #quests + 1 = all done
local totals -- run-wide counters
local discovered, bestiary, talked, targets

local function setS(k, v)
	S.State:SetAttribute(k, v)
end

local function notifyAll(text, kind)
	S.Remotes.get("Notify"):FireAllClients(text, kind or "info")
end

local function fresh()
	totals = { deposit = { Wood = 0, Iron = 0, Felt = 0 }, kill = {}, bought = false, departed = false }
	discovered, bestiary, talked = {}, {}, {}
end

local function have(obj)
	local t = obj.type
	if t == "deposit" then
		return totals.deposit[obj.res] or 0
	elseif t == "discover" then
		return discovered[obj.site] and 1 or 0
	elseif t == "kill" then
		return totals.kill[obj.kind] or 0
	elseif t == "talk" then
		return talked[obj.npc] and 1 or 0
	elseif t == "buy" then
		return totals.bought and 1 or 0
	elseif t == "depart" then
		return totals.departed and 1 or 0
	end
	return 0
end

local function need(obj)
	return obj.count or 1
end

local function csv(set)
	local list = {}
	for k in pairs(set) do
		table.insert(list, k)
	end
	table.sort(list)
	return table.concat(list, ",")
end

local function publish()
	local q = Story.Quests[index]
	if not q then
		setS("QuestIndex", index)
		setS("QuestTitle", index > 0 and "All tasks done" or "")
		setS("QuestIntro", "")
		setS("QuestObjectives", "[]")
		setS("QuestTargets", "")
	else
		setS("QuestIndex", index)
		setS("QuestTitle", q.title)
		setS("QuestIntro", q.intro)
		local list = {}
		local tg = {}
		for _, o in ipairs(q.objectives) do
			table.insert(list, { text = o.text, have = math.min(have(o), need(o)), need = need(o) })
			if have(o) < need(o) then
				if o.type == "discover" then
					table.insert(tg, o.site)
				elseif o.type == "talk" then
					table.insert(tg, o.npc)
				elseif o.type == "buy" then
					table.insert(tg, "Blacksmith")
				elseif o.type == "deposit" or o.type == "depart" then
					table.insert(tg, "wagon")
				end
			end
		end
		setS("QuestObjectives", HttpService:JSONEncode(list))
		setS("QuestTargets", table.concat(tg, ","))
	end
	setS("Discovered", csv(discovered))
	setS("Bestiary", csv(bestiary))
end

local function complete(q)
	local rw = q.reward or {}
	for _, p in ipairs(Players:GetPlayers()) do
		S.Economy.addCoins(p, rw.Coins or 0)
	end
	for _, res in ipairs(Config.Econ.Resources) do
		if rw[res] then
			S.Economy.addStock(res, rw[res])
		end
	end
	S.Remotes.get("Story"):FireAllClients("QuestDone", q.title, rw, q.done)
end

local function check()
	while index >= 1 and index <= #Story.Quests do
		local q = Story.Quests[index]
		local all = true
		for _, o in ipairs(q.objectives) do
			if have(o) < need(o) then
				all = false
				break
			end
		end
		if not all then
			break
		end
		complete(q)
		index = index + 1
		local nq = Story.Quests[index]
		if nq then
			S.Remotes.get("Story"):FireAllClients("QuestNew", nq.title, nq.intro)
		end
	end
	publish()
end

---------------------------------------------------------------- events from the rest of the game

function QuestService.deposit(stored)
	if not S.State:GetAttribute("Prep") then
		return
	end
	for res, n in pairs(stored) do
		totals.deposit[res] = (totals.deposit[res] or 0) + n
	end
	check()
end

function QuestService.discover(site)
	discovered[site] = true
	local s = Story.Sites[site]
	if s and s.Bestiary then
		bestiary[s.Bestiary] = true
	end
	check()
end

function QuestService.hasDiscovered(site)
	return discovered[site] == true
end

function QuestService.killed(kind)
	if not S.State:GetAttribute("Prep") then
		return
	end
	totals.kill[kind] = (totals.kill[kind] or 0) + 1
	check()
end

function QuestService.bought()
	totals.bought = true
	check()
end

function QuestService.departed()
	totals.departed = true
	check()
end

function QuestService.unlockBestiary(kind)
	bestiary[kind] = true
	publish()
end

-- What an NPC says right now. Returns lines.
function QuestService.talk(npc)
	local D = Story.Dialogue[npc]
	if not D then
		return {}
	end
	local lines
	if npc == "Dorj" then
		local order = { "supplies", "clues", "hunt", "lama", "ready", "done" }
		if not talked.Dorj then
			lines = D.start
		else
			lines = D[order[math.clamp(index, 1, 6)]] or D.supplies
		end
		talked.Dorj = true
	elseif npc == "Blacksmith" then
		lines = talked.Blacksmith and D.shop or D.start
		talked.Blacksmith = true
	elseif npc == "Lama" then
		if index >= 4 then
			lines = talked.Lama and D.warn or D.mid
			talked.Lama = true
			bestiary.Ravager = true
		else
			lines = D.start
		end
	end
	check()
	return lines or {}
end

---------------------------------------------------------------- lifecycle

function QuestService.begin()
	fresh()
	index = 1
	S.State:SetAttribute("Prep", true)
	check()
	local q = Story.Quests[1]
	S.Remotes.get("Story"):FireAllClients("QuestNew", q.title, q.intro)
end

function QuestService.finish()
	S.State:SetAttribute("Prep", false)
end

function QuestService.reset()
	fresh()
	index = 0
	S.State:SetAttribute("Prep", false)
	setS("QuestIndex", 0)
	setS("QuestTitle", "")
	setS("QuestObjectives", "[]")
	setS("QuestTargets", "")
	setS("Discovered", "")
	setS("Bestiary", "")
end

function QuestService.init(services)
	S = services
	Config = S.Config
	Story = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Story"))
	fresh()
end

function QuestService.start()
	S.MonsterService.setOnKilled(function(m)
		QuestService.killed(m.kind)
	end)
	QuestService.reset()
end

return QuestService
