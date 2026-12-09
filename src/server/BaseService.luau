-- The fort at Camp 1: every structure, its tier, health and state. Server-authoritative:
-- clients only ask ("Build", "Repair", ...) and the server checks distance, cost, requirements and cooldowns.
--
-- Monsters talk to this module through a small API (blockedBy, damage, openingTowards, nearestIntactWall,
-- heartPosition, barricadeEffect). Nothing here runs until SiegeService calls setup().
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseService = {}

local S, Config, Util, Fort

local origin -- CFrame at the middle of the fort floor
local root, slotsFolder
local entries = {} -- id -> entry
local order = {} -- entries in layout order
local blockers = {} -- walls and the gate
local barricades = {}
local turrets = {}
local burning = {} -- monster -> { untilT, dps }
local built = false
local lastAction = {}
local lastHitFx = {}
local lastAlert = {}

-- What the ruins look like when the players arrive: the back and sides still stand, the road side has
-- collapsed. Everything else is theirs to build.
local START = {
	S1 = 0, S2 = 0, D = 1,
	N1 = 1, N2 = 1, N3 = 1, N4 = 1,
	E1 = 1, E2 = 1, E3 = 1, W1 = 1, W2 = 1, W3 = 1,
}

local DAMAGEABLE = { Wall = true, Door = true, Turret = true, Barricade = true }

local function tierDef(e, tier)
	return e.def.Tiers[tier or e.tier]
end

local function hpFor(e, tier)
	local t = e.def.Tiers[tier]
	return t and t.Hp or 0
end

---------------------------------------------------------------- remotes and effects

local function remote()
	return S.Remotes.get("Base")
end

local function toPlayer(player, kind, text, ok)
	remote():FireClient(player, "Msg", text, ok ~= false, kind)
end

local function broadcast(...)
	remote():FireAllClients(...)
end

local function sfx(key, pos, volume, pitch)
	local id = Config.Sounds[key]
	if not id or id == "" or not root then
		return
	end
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = pos
	part.Parent = root
	local s = Util.playSound(id, part, volume or 0.7, false)
	if s then
		s.PlaybackSpeed = pitch or (0.9 + math.random() * 0.2)
		s.RollOffMaxDistance = 140
		s.RollOffMinDistance = 10
	end
	task.delay(4, function()
		part:Destroy()
	end)
end

---------------------------------------------------------------- entries

local function publish(e)
	local m = e.model
	if not m then
		return
	end
	local t = tierDef(e)
	m:SetAttribute("Tier", e.tier)
	m:SetAttribute("Hp", math.floor(e.hp + 0.5))
	m:SetAttribute("MaxHp", e.maxHp)
	m:SetAttribute("Broken", e.broken)
	m:SetAttribute("Open", e.open)
	m:SetAttribute("TierName", e.broken and ("Broken " .. string.lower(t and t.Name or "")) or (t and t.Name or ""))
end

local function worldPos(e)
	return Fort.anchor(e.slot, origin)
end

local function groundCenter(e)
	return (origin * CFrame.new(e.slot.x, 0, e.slot.z)).Position
end

local function getReq(e)
	-- the thing that must stand before this can be built
	local req = e.slot.requires
	if req then
		return entries[req], entries[req] and entries[req].def.Name or req
	end
	if e.def.Requires == "Floor2" then
		return entries.F2, "the second floor"
	end
	return nil
end

local function reqMet(e)
	local r, name = getReq(e)
	if not r then
		return true
	end
	return r.tier >= 1 and not r.broken, name
end

local function swingLeaf(e, leaf, open)
	local home = e.leafHome[leaf]
	if not home then
		return
	end
	local side = leaf.Name == "LeafL" and -1 or 1
	local target = open and (home * CFrame.Angles(0, -side * 1.6, 0)) or home
	local cv = Instance.new("CFrameValue")
	cv.Value = leaf:GetPivot()
	local conn = cv.Changed:Connect(function(v)
		if leaf.Parent then
			leaf:PivotTo(v)
		end
	end)
	local tw = TweenService:Create(cv, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = target })
	tw.Completed:Connect(function()
		conn:Disconnect()
		cv:Destroy()
		if leaf.Parent then
			leaf:PivotTo(target)
		end
	end)
	tw:Play()
end

local function setupPrompt(e)
	if e.prompt then
		e.prompt:Destroy()
		e.prompt = nil
	end
	if not e.anchor then
		return
	end
	local kind = e.kind
	local text, action
	if kind == "Door" and e.tier >= 1 and not e.broken then
		text, action = e.open and "Close gate" or "Open gate", "Door"
	elseif kind == "Storage" and e.tier >= 1 then
		text, action = "Deposit supplies", "Deposit"
	elseif kind == "Armory" and e.tier >= 1 then
		text, action = "Use forge", "Armory"
	end
	if not text then
		return
	end
	local p = Instance.new("ProximityPrompt")
	p.ActionText = text
	p.ObjectText = e.def.Name
	p.HoldDuration = 0
	p.MaxActivationDistance = kind == "Door" and 13 or 10
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.Parent = e.anchor
	p.Triggered:Connect(function(player)
		if action == "Door" then
			BaseService.toggleDoor(player)
		elseif action == "Deposit" then
			local stored, any = S.Economy.deposit(player)
			if any then
				toPlayer(player, "deposit", "Supplies stored in the chest.", true)
			else
				toPlayer(player, "deposit", "You are not carrying anything.", false)
			end
		elseif action == "Armory" then
			remote():FireClient(player, "OpenArmory", tierDef(e).MaxWeaponTier or 1)
		end
	end)
	e.prompt = p
end

local function render(e)
	if e.visual then
		e.visual:Destroy()
		e.visual = nil
	end
	local vt = e.broken and 0 or e.tier
	local slot = e.slot
	local needsVisual = slot.kind == "Wall" or slot.kind == "Door" or vt > 0
	if needsVisual then
		local ok, model = pcall(Fort.build, slot, vt, origin)
		if ok and model then
			model.Name = "Visual"
			model.Parent = e.model
			e.visual = model
			if slot.kind == "Door" and vt >= 1 then
				e.leafHome = {}
				for _, leaf in ipairs(model:GetChildren()) do
					if leaf:IsA("Model") and (leaf.Name == "LeafL" or leaf.Name == "LeafR") then
						e.leafHome[leaf] = leaf:GetPivot()
						if e.open then
							local side = leaf.Name == "LeafL" and -1 or 1
							leaf:PivotTo(leaf:GetPivot() * CFrame.Angles(0, -side * 1.6, 0))
						end
					end
				end
			end
		else
			warn("[BaseService] could not build " .. slot.id .. ": " .. tostring(model))
		end
	end
	publish(e)
	setupPrompt(e)
end

local function newEntry(slot)
	local def = Config.Base.Defs[slot.kind]
	local e = {
		id = slot.id,
		slot = slot,
		kind = slot.kind,
		def = def,
		tier = 0,
		hp = 0,
		maxHp = 0,
		broken = false,
		open = false,
		cf = Fort.slotCFrame(slot, origin),
		center = groundCenter({ slot = slot }),
		outward = slot.out and origin:VectorToWorldSpace(slot.out) or nil,
	}
	local m = Instance.new("Model")
	m.Name = slot.id
	m:SetAttribute("Id", slot.id)
	m:SetAttribute("Kind", slot.kind)
	m:SetAttribute("MaxTier", Fort.maxTier(slot.kind))
	m:SetAttribute("Label", slot.label or def.Name)
	m:SetAttribute("Width", slot.w or 0)
	local a = Instance.new("Part")
	a.Name = "Anchor"
	a.Anchored = true
	a.CanCollide = false
	a.CanTouch = false
	a.Transparency = 1
	a.Size = Vector3.new(1, 1, 1)
	a.Position = Fort.anchor(slot, origin)
	a.Parent = m
	m.PrimaryPart = a
	m.Parent = slotsFolder
	e.model = m
	e.anchor = a
	entries[slot.id] = e
	table.insert(order, e)
	if slot.kind == "Wall" or slot.kind == "Door" then
		table.insert(blockers, e)
	elseif slot.kind == "Barricade" then
		table.insert(barricades, e)
	elseif slot.kind == "Turret" then
		table.insert(turrets, e)
	end
	return e
end

local function setTier(e, tier, keepHp)
	e.tier = tier
	e.maxHp = hpFor(e, tier)
	if not keepHp then
		e.hp = e.maxHp
	end
	e.broken = false
	if e.kind == "Door" then
		e.open = false
	end
	e.nextShot = 0
end

local function applyGlobalEffects()
	local st = entries.ST
	local cap = Config.Econ.StockCap[1]
	if st and st.tier >= 1 then
		cap = math.max(cap, tierDef(st).Cap or cap)
	end
	S.Economy.setCap(cap)
end

---------------------------------------------------------------- public: setup / reset

local function startTierOf(slot)
	return START[slot.id] or 0
end

function BaseService.setup(centerPos)
	if built then
		BaseService.teardown()
	end
	local ground = Util.ground(centerPos + Vector3.new(0, 20, 0))
	origin = CFrame.new(centerPos.X, ground.Y, centerPos.Z)
	root = Instance.new("Folder")
	root.Name = "Fort"
	root:SetAttribute("Origin", origin)
	slotsFolder = Instance.new("Folder")
	slotsFolder.Name = "Slots"
	slotsFolder.Parent = root
	entries, order, blockers, barricades, turrets, burning = {}, {}, {}, {}, {}, {}
	root.Parent = Workspace
	local static = Fort.buildStatic(origin, root)
	local bellPart = static:FindFirstChild("BellAnchor")
	if bellPart then
		local p = Instance.new("ProximityPrompt")
		p.ActionText = "Ring the war bell"
		p.ObjectText = "Call the next round now"
		p.HoldDuration = 0.4
		p.MaxActivationDistance = 11
		p.RequiresLineOfSight = false
		p.KeyboardKeyCode = Enum.KeyCode.E
		p.Parent = bellPart
		p.Triggered:Connect(function(player)
			if S.SiegeService then
				S.SiegeService.ringBell(player)
			end
		end)
	end
	for i, slot in ipairs(Fort.slots) do
		local e = newEntry(slot)
		setTier(e, startTierOf(slot))
		render(e)
		if i % 4 == 0 then
			task.wait()
		end
	end
	built = true
	applyGlobalEffects()
	S.State:SetAttribute("FortBuilt", true)
	S.State:SetAttribute("GateOpen", false)
	BaseService.refreshStats()
end

function BaseService.isBuilt()
	return built
end

function BaseService.origin()
	return origin
end

function BaseService.teardown()
	if root then
		root:Destroy()
	end
	root, slotsFolder = nil, nil
	entries, order, blockers, barricades, turrets, burning = {}, {}, {}, {}, {}, {}
	built = false
	S.State:SetAttribute("FortBuilt", false)
end

-- Back to the state the players first found it in
function BaseService.reset()
	for _, e in ipairs(order) do
		setTier(e, startTierOf(e.slot))
		render(e)
	end
	burning = {}
	applyGlobalEffects()
	BaseService.refreshStats()
end

function BaseService.snapshot()
	local snap = {}
	for _, e in ipairs(order) do
		snap[e.id] = { tier = e.tier, hp = e.hp, broken = e.broken, open = e.open }
	end
	return snap
end

function BaseService.restore(snap)
	for _, e in ipairs(order) do
		local s = snap[e.id]
		if s then
			setTier(e, s.tier)
			e.hp = s.hp
			e.broken = s.broken
			e.open = s.open
			render(e)
		end
	end
	applyGlobalEffects()
	BaseService.refreshStats()
end

---------------------------------------------------------------- stats for the HUD

function BaseService.refreshStats()
	if not built then
		return
	end
	local hp, max = 0, 0
	local broken = 0
	for _, e in ipairs(blockers) do
		local mx = hpFor(e, math.max(e.tier, 1))
		if e.kind == "Wall" or e.tier >= 1 then
			max = max + mx
			if not e.broken then
				hp = hp + math.min(e.hp, mx)
			else
				broken = broken + 1
			end
		end
	end
	S.State:SetAttribute("FortIntegrity", max > 0 and math.floor(hp / max * 100 + 0.5) or 0)
	S.State:SetAttribute("FortBreaches", broken)
	local door = entries.D
	S.State:SetAttribute("GateOpen", door ~= nil and (door.open or door.broken or door.tier == 0))
end

---------------------------------------------------------------- building, upgrading and repairing

local function nearEnough(player, e, range)
	local hrp = Util.hrp(player)
	if not hrp then
		return false
	end
	return (hrp.Position - worldPos(e)).Magnitude <= range
end

local function playerOk(player)
	if not built or not S.State:GetAttribute("FortOpen") then
		return false, "The fort is not ready yet."
	end
	if player:GetAttribute("Downed") then
		return false, "You are down."
	end
	local now = os.clock()
	if lastAction[player] and now - lastAction[player] < 0.35 then
		return false, nil
	end
	lastAction[player] = now
	return true
end

-- What pressing Q on this slot would do. Returns kind ("build", "upgrade", "rebuild"), new tier, cost, or nil + reason
function BaseService.plan(e)
	local max = Fort.maxTier(e.kind)
	if e.broken and e.tier >= 1 then
		return "rebuild", e.tier, tierDef(e).Cost or {}
	end
	if e.tier >= max then
		return nil, "Already the strongest it can be."
	end
	local ok, name = reqMet(e)
	if not ok then
		return nil, "Needs " .. tostring(name) .. " first."
	end
	local nt = e.def.Tiers[e.tier + 1]
	return e.tier == 0 and "build" or "upgrade", e.tier + 1, nt.Cost or {}
end

function BaseService.repairCost(e)
	local t = tierDef(e)
	if e.broken or e.tier < 1 or not t.Cost or e.hp >= e.maxHp - 0.5 then
		return nil
	end
	local frac = 1 - e.hp / e.maxHp
	local out = {}
	for res, n in pairs(t.Cost) do
		out[res] = math.max(1, math.ceil(n * Config.Base.RepairShare * frac * (S.State:GetAttribute("RepairMult") or 1)))
	end
	return out
end

local function costText(cost)
	local parts = {}
	for _, res in ipairs(Config.Econ.Resources) do
		if cost[res] and cost[res] > 0 then
			table.insert(parts, cost[res] .. " " .. string.lower(Config.Econ.Names[res]))
		end
	end
	return #parts > 0 and table.concat(parts, ", ") or "nothing"
end

function BaseService.costText(cost)
	return costText(cost)
end

function BaseService.build(player, id)
	local ok, why = playerOk(player)
	if not ok then
		if why then
			toPlayer(player, "build", why, false)
		end
		return
	end
	local e = entries[id]
	if not e then
		return
	end
	if not nearEnough(player, e, 40) then
		toPlayer(player, "build", "Too far away.", false)
		return
	end
	local action, newTier, cost = BaseService.plan(e)
	if not action then
		toPlayer(player, "build", newTier, false)
		return
	end
	if not S.Economy.canAfford(cost, player) then
		toPlayer(player, "build", "Not enough supplies: " .. e.def.Name .. " needs " .. costText(cost) .. ".", false)
		return
	end
	if not S.Economy.pay(cost, player) then
		toPlayer(player, "build", "Not enough supplies.", false)
		return
	end
	local wasOpen = e.open
	setTier(e, newTier)
	render(e)
	applyGlobalEffects()
	BaseService.refreshStats()
	local t = tierDef(e)
	toPlayer(player, "build", (action == "rebuild" and "Rebuilt: " or "Built: ") .. t.Name, true)
	broadcast("Built", e.id, worldPos(e), newTier, action)
	sfx("Hammer", worldPos(e), 0.8, 1)
	player:SetAttribute("Built", (player:GetAttribute("Built") or 0) + 1)
	S.State:SetAttribute("StructuresBuilt", (S.State:GetAttribute("StructuresBuilt") or 0) + 1)
	if e.id == "D" and wasOpen then
		e.open = false
	end
end

function BaseService.repair(player, id)
	local ok, why = playerOk(player)
	if not ok then
		if why then
			toPlayer(player, "repair", why, false)
		end
		return
	end
	local e = entries[id]
	if not e or not DAMAGEABLE[e.kind] then
		return
	end
	if not nearEnough(player, e, 40) then
		toPlayer(player, "repair", "Too far away.", false)
		return
	end
	if e.broken then
		-- repairing a broken piece is rebuilding it (playerOk already stamped the cooldown, so release it first)
		lastAction[player] = nil
		return BaseService.build(player, id)
	end
	local cost = BaseService.repairCost(e)
	if not cost then
		toPlayer(player, "repair", "Nothing to repair.", false)
		return
	end
	if not S.Economy.canAfford(cost, player) then
		toPlayer(player, "repair", "Repair needs " .. costText(cost) .. ".", false)
		return
	end
	S.Economy.pay(cost, player)
	e.hp = e.maxHp
	publish(e)
	BaseService.refreshStats()
	toPlayer(player, "repair", "Repaired: " .. tierDef(e).Name, true)
	broadcast("Repaired", e.id, worldPos(e))
	sfx("Hammer", worldPos(e), 0.7, 1.15)
	player:SetAttribute("Repairs", (player:GetAttribute("Repairs") or 0) + 1)
end

function BaseService.toggleDoor(player)
	local e = entries.D
	if not e or not built then
		return
	end
	if player:GetAttribute("Downed") or not nearEnough(player, e, 16) then
		return
	end
	if e.tier < 1 or e.broken then
		return
	end
	e.open = not e.open
	for leaf in pairs(e.leafHome or {}) do
		swingLeaf(e, leaf, e.open)
	end
	publish(e)
	setupPrompt(e)
	BaseService.refreshStats()
	sfx(e.open and "Creak" or "DoorSlam", worldPos(e), e.open and 0.6 or 0.5, e.open and 0.9 or 1.3)
end

function BaseService.closeGate()
	local e = entries.D
	if e and e.open and not e.broken and e.tier >= 1 then
		e.open = false
		for leaf in pairs(e.leafHome or {}) do
			swingLeaf(e, leaf, false)
		end
		publish(e)
		setupPrompt(e)
		BaseService.refreshStats()
	end
end

function BaseService.armoryUpgrade(player, weaponId)
	local e = entries.AR
	if not e or e.tier < 1 or not built then
		return
	end
	if type(weaponId) ~= "string" or not nearEnough(player, e, 18) then
		return
	end
	local ok, msg = S.WeaponService.upgrade(player, weaponId, tierDef(e).MaxWeaponTier or 1)
	toPlayer(player, "armory", msg, ok)
	if ok then
		sfx("Hammer", worldPos(e), 0.8, 0.9)
		remote():FireClient(player, "OpenArmory", tierDef(e).MaxWeaponTier or 1)
	end
end

function BaseService.armoryAmmo(player)
	local e = entries.AR
	if not e or e.tier < 1 or not built then
		return
	end
	if not nearEnough(player, e, 18) then
		return
	end
	local ok, msg = S.WeaponService.buyAmmo(player)
	toPlayer(player, "armory", msg, ok)
	if ok then
		sfx("Hammer", worldPos(e), 0.5, 1.4)
		remote():FireClient(player, "OpenArmory", tierDef(e).MaxWeaponTier or 1)
	end
end

-- Free healing between rounds (a share of what is missing)
function BaseService.restoreFraction(f)
	for _, e in ipairs(order) do
		if DAMAGEABLE[e.kind] and not e.broken and e.tier >= 1 and e.hp < e.maxHp then
			e.hp = math.min(e.maxHp, e.hp + e.maxHp * f)
			publish(e)
		end
	end
	BaseService.refreshStats()
end

-- A reward: raise one thing a tier for free (the best candidate is chosen by the caller)
function BaseService.freeUpgrade(id)
	local e = entries[id]
	if not e then
		return false
	end
	local action, newTier = BaseService.plan(e)
	if not action then
		return false
	end
	setTier(e, newTier)
	render(e)
	applyGlobalEffects()
	BaseService.refreshStats()
	broadcast("Built", e.id, worldPos(e), newTier, action)
	return true
end

function BaseService.get(id)
	return entries[id]
end

function BaseService.entries()
	return order
end

---------------------------------------------------------------- damage

local function breakEntry(e)
	e.broken = true
	e.hp = 0
	local pos = e.kind == "Barricade" and groundCenter(e) or worldPos(e)
	if e.kind == "Door" then
		e.open = false
	end
	render(e)
	BaseService.refreshStats()
	S.State:SetAttribute("BreachCount", (S.State:GetAttribute("BreachCount") or 0) + 1)
	broadcast("Break", e.id, pos, e.kind)
	sfx("DoorSlam", pos, 1, 0.65)
	local label = e.kind == "Door" and "The gate has fallen!" or (e.kind == "Wall" and "A wall has been breached!") or (tierDef(e).Name .. " destroyed!")
	if e.kind == "Wall" or e.kind == "Door" then
		broadcast("Alert", label, e.id, pos)
	end
end

function BaseService.damage(e, amount, source, fromPos)
	if not e or not built or e.broken or e.hp <= 0 or amount <= 0 then
		return
	end
	e.hp = e.hp - amount
	local now = os.clock()
	if not lastHitFx[e] or now - lastHitFx[e] > 0.12 then
		lastHitFx[e] = now
		local p = fromPos and (groundCenter(e) + (Util.flat(fromPos - groundCenter(e))).Unit * 1.2 + Vector3.new(0, 4, 0)) or worldPos(e)
		if e.kind == "Barricade" then
			p = groundCenter(e) + Vector3.new(0, 2, 0)
		end
		broadcast("Hit", e.id, p, amount, e.kind)
	end
	if e.hp <= 0 then
		breakEntry(e)
		return
	end
	e.model:SetAttribute("Hp", math.floor(e.hp + 0.5))
	if (e.kind == "Wall" or e.kind == "Door") and e.hp < e.maxHp * 0.35 and e.tier >= 1 then
		if not lastAlert[e] or now - lastAlert[e] > 9 then
			lastAlert[e] = now
			broadcast("Alert", (e.kind == "Door" and "The gate is about to give way!" or "A wall is about to break!"), e.id, worldPos(e))
		end
	end
end

-- Area damage (boss slam, boulders): hits anything damageable within radius of a point
function BaseService.damageArea(pos, radius, amount, source)
	if not built then
		return
	end
	for _, e in ipairs(order) do
		if DAMAGEABLE[e.kind] and not e.broken and e.hp > 0 and e.kind ~= "Barricade" then
			local c = e.kind == "Wall" and e.center or groundCenter(e)
			local reach = radius + (e.slot.w or 2) * 0.5
			local d = Util.flatDist(pos, c)
			if d < reach then
				BaseService.damage(e, amount * (1 - 0.5 * d / reach), source, pos)
			end
		end
	end
end

---------------------------------------------------------------- API used by monsters

local function segBox(e, a, b, pad)
	local cf = e.cf
	local la, lb = cf:PointToObjectSpace(a), cf:PointToObjectSpace(b)
	local hx, hz = e.slot.w / 2 + pad, Fort.T / 2 + pad
	local t0, t1 = 0, 1
	local function slab(p, d, h)
		if math.abs(d) < 1e-6 then
			return math.abs(p) <= h
		end
		local ta, tb = (-h - p) / d, (h - p) / d
		if ta > tb then
			ta, tb = tb, ta
		end
		t0 = math.max(t0, ta)
		t1 = math.min(t1, tb)
		return t0 <= t1
	end
	if not slab(la.X, lb.X - la.X, hx) then
		return false
	end
	if not slab(la.Z, lb.Z - la.Z, hz) then
		return false
	end
	return true
end

local function standing(e)
	if e.broken or e.hp <= 0 then
		return false
	end
	if e.kind == "Door" then
		return e.tier >= 1 and not e.open
	end
	return true
end

function BaseService.blockedBy(from, to, radius)
	if not built then
		return nil
	end
	local pad = math.min((radius or 1) * 0.5, 2)
	for _, e in ipairs(blockers) do
		if standing(e) and segBox(e, from, to, pad) then
			return e
		end
	end
	return nil
end

-- Does a standing wall or gate stop a shot from a to b? Unlike blockedBy this looks at height:
-- a shot that crosses the wall line above its top (from the floor above, a platform or the roof)
-- goes over it.
function BaseService.shotBlocked(a, b)
	if not built then
		return false
	end
	for _, e in ipairs(blockers) do
		if standing(e) and segBox(e, a, b, 0.2) then
			local la, lb = e.cf:PointToObjectSpace(a), e.cf:PointToObjectSpace(b)
			local dz = lb.Z - la.Z
			local t = math.abs(dz) > 1e-4 and math.clamp(-la.Z / dz, 0, 1) or 0
			local y = la.Y + (lb.Y - la.Y) * t
			local top = e.kind == "Door" and 8.4 or Fort.H
			if y < top + 0.3 then
				return true
			end
		end
	end
	return false
end

function BaseService.nearestIntactWall(pos)
	if not built then
		return nil
	end
	local best, bestD
	for _, e in ipairs(blockers) do
		if standing(e) then
			local out = (pos - e.center):Dot(e.outward)
			if out > -2 then
				local d = Util.flatDist(pos, e.center) * (e.kind == "Door" and 0.85 or 1)
				if not bestD or d < bestD then
					best, bestD = e, d
				end
			end
		end
	end
	return best
end

function BaseService.heartPosition()
	if not built then
		return Vector3.new(0, 0, 0)
	end
	return (origin * CFrame.new(0, 0.5, 2)).Position
end

-- If the straight line to dest is blocked and there is a gap (broken wall, open or missing gate),
-- returns the point outside the gap and the point inside it.
function BaseService.openingTowards(pos, dest)
	if not built or not BaseService.blockedBy(pos, dest, 1.5) then
		return nil
	end
	local best, bestCost
	for _, e in ipairs(blockers) do
		local gap = e.broken or (e.kind == "Door" and (e.open or e.tier == 0))
		if gap then
			local outer = e.center + e.outward * 5.5
			local inner = e.center - e.outward * 5.5
			local cost = Util.flatDist(pos, outer) + 11 + Util.flatDist(inner, dest)
			if not bestCost or cost < bestCost then
				bestCost = cost
				best = { outer = outer, inner = inner, entry = e }
			end
		end
	end
	return best
end

-- Spike barricades hurt and slow what crosses them. Returns true if the monster is slowed.
function BaseService.barricadeEffect(m, dt)
	if not built then
		return false
	end
	local slowed = false
	for _, e in ipairs(barricades) do
		if e.tier >= 1 and not e.broken then
			local c = groundCenter(e)
			if Util.flatDist(m.pos, c) < 3.6 then
				slowed = true
				local dps = tierDef(e).Dps or 10
				S.MonsterService.damage(m, dps * dt, "barricade", { pos = m.pos + Vector3.new(0, 1, 0) })
				e.hp = e.hp - math.max(4, (m.def.StructDamage or 0) * 0.15) * dt
				if e.hp <= 0 then
					breakEntry(e)
				else
					e.model:SetAttribute("Hp", math.floor(e.hp))
				end
				if not m.barricadeFx or os.clock() - m.barricadeFx > 0.6 then
					m.barricadeFx = os.clock()
					broadcast("Spike", c + Vector3.new(0, 1.5, 0))
				end
			end
		end
	end
	return slowed
end

---------------------------------------------------------------- zones for players

local function isInside(pos)
	if not built then
		return false
	end
	local lp = origin:PointToObjectSpace(pos)
	return math.abs(lp.X) < Fort.W / 2 + 0.5 and math.abs(lp.Z) < Fort.D / 2 + 0.5 and lp.Y > -3 and lp.Y < 26
end

function BaseService.isInside(pos)
	return isInside(pos)
end

local function hearthAt(pos)
	local e = entries.HE
	if not e or e.tier < 1 then
		return nil
	end
	local t = tierDef(e)
	local c = (origin * CFrame.new(e.slot.x, 0, e.slot.z)).Position
	if Util.flatDist(pos, c) <= t.Radius and math.abs(pos.Y - c.Y) < 16 then
		return t
	end
	return nil
end

-- Warmth per second at a position (the same scale as a campfire)
function BaseService.warmthAt(pos)
	if not built then
		return 0
	end
	local W = Config.Warmth
	local gain = 0
	if isInside(pos) then
		gain = W.FireGain * 0.35
	end
	local h = hearthAt(pos)
	if h then
		gain = math.max(gain, W.FireGain * (h.Heal > 4 and 1 or 0.8))
	end
	return gain
end

function BaseService.isReviveZone(pos)
	if not built then
		return false
	end
	return hearthAt(pos) ~= nil or isInside(pos)
end

---------------------------------------------------------------- turrets and the hearth

local function bodyPos(m)
	return m.pos + Vector3.new(0, m.def.Height * 0.55, 0)
end

local function pickTarget(e, range)
	local from = worldPos(e)
	local best, bestScore
	for _, m in ipairs(S.MonsterService.list()) do
		if m.alive and not m.spawning then
			local d = (bodyPos(m) - from).Magnitude
			if d <= range then
				local score = d
				if m.kind == "Screecher" then
					score = score - 60
				elseif m.kind == "Mangas" then
					score = score - 25
				end
				if not bestScore or score < bestScore then
					best, bestScore = m, score
				end
			end
		end
	end
	return best
end

local function turretTick(now)
	for _, e in ipairs(turrets) do
		if e.tier >= 1 and not e.broken and reqMet(e) and now >= (e.nextShot or 0) then
			local t = tierDef(e)
			local m = pickTarget(e, t.Range)
			if m then
				e.nextShot = now + t.Cooldown
				local from = worldPos(e) + Vector3.new(0, 0.6, 0)
				local to = bodyPos(m)
				local flight = (to - from).Magnitude / 150
				broadcast("Bolt", e.id, from, to, t.Burn ~= nil)
				sfx("Bow", from, 0.6, 0.85)
				local dmg = t.Damage * (S.State:GetAttribute("TurretMult") or 1)
				task.delay(flight, function()
					if m.alive then
						S.MonsterService.damage(m, dmg, "turret", { pos = to })
						if t.Burn then
							burning[m] = { untilT = os.clock() + t.Burn, dps = 9 }
						end
					end
				end)
			end
		end
	end
end

local function burnTick(dt)
	local now = os.clock()
	for m, b in pairs(burning) do
		if not m.alive or now > b.untilT then
			burning[m] = nil
		else
			S.MonsterService.damage(m, b.dps * dt, "fire", { pos = bodyPos(m) })
		end
	end
end

local function hearthTick(dt)
	local e = entries.HE
	if not e or e.tier < 1 then
		return
	end
	local t = tierDef(e)
	for _, player in ipairs(Players:GetPlayers()) do
		local hrp = Util.hrp(player)
		if hrp and not player:GetAttribute("Downed") then
			local h = hearthAt(hrp.Position)
			if h then
				S.PlayerService.heal(player, h.Heal * dt)
			end
		end
	end
end

---------------------------------------------------------------- wiring

function BaseService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	Fort = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Fort"))
	Fort.meshProvider = function(name)
		return S.Assets.mesh(name)
	end
end

function BaseService.start()
	local r = remote()
	r.OnServerEvent:Connect(function(player, action, a)
		if type(action) ~= "string" then
			return
		end
		if action == "Build" and type(a) == "string" then
			BaseService.build(player, a)
		elseif action == "Repair" and type(a) == "string" then
			BaseService.repair(player, a)
		elseif action == "Armory" and type(a) == "string" then
			BaseService.armoryUpgrade(player, a)
		elseif action == "ArmoryAmmo" then
			BaseService.armoryAmmo(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		lastAction[p] = nil
	end)
	local acc, accSlow = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		if not built then
			return
		end
		acc = acc + dt
		if acc >= 0.2 then
			local step = acc
			acc = 0
			if not S.MonsterService.paused then
				turretTick(os.clock())
				burnTick(step)
			end
		end
		accSlow = accSlow + dt
		if accSlow >= 0.5 then
			hearthTick(accSlow)
			accSlow = 0
		end
	end)
end

return BaseService
