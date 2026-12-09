-- Weapons: ownership, tools, and every hit. The client only says "I swung / I shot in this direction";
-- the server decides whether that was allowed and what it hit, from the player's real position.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local WeaponService = {}

local S, Config, Util

local nextAttack = {} -- [player] = os.clock() when they may attack again

---------------------------------------------------------------- tool models (built from parts)

local STEEL = Color3.fromRGB(176, 182, 192)
local DARK_STEEL = Color3.fromRGB(90, 96, 108)
local WOOD = Color3.fromRGB(110, 76, 46)
local LEATHER = Color3.fromRGB(78, 52, 36)
local GOLD = Color3.fromRGB(226, 182, 80)
local BRONZE = Color3.fromRGB(184, 120, 60)

local function piece(tool, handle, name, size, offset, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.Metal
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CFrame = handle.CFrame * offset
	p.Parent = tool
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = p
	w.Parent = p
	return p
end

local function accent(tier)
	if tier >= 3 then
		return GOLD
	elseif tier == 2 then
		return Color3.fromRGB(214, 220, 232)
	end
	return BRONZE
end

-- All weapons are built along the handle's -Z axis (that is "forward" in the hand).
local BUILD = {}

function BUILD.Knife(tool, h, tier)
	h.Size = Vector3.new(0.34, 0.34, 1.1)
	h.Color = LEATHER
	h.Material = Enum.Material.Fabric
	piece(tool, h, "Guard", Vector3.new(0.9, 0.2, 0.18), CFrame.new(0, 0, -0.62), accent(tier))
	piece(tool, h, "Blade", Vector3.new(0.1, 0.52, 1.7), CFrame.new(0, 0, -1.5), STEEL)
	piece(tool, h, "Tip", Vector3.new(0.1, 0.3, 0.5), CFrame.new(0, 0, -2.5) * CFrame.Angles(0, 0, 0), STEEL)
	tool.Grip = CFrame.new(0, -0.1, 0.1) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(math.rad(90), 0, 0)
end

function BUILD.Saber(tool, h, tier)
	h.Size = Vector3.new(0.34, 0.34, 1.3)
	h.Color = LEATHER
	h.Material = Enum.Material.Fabric
	piece(tool, h, "Guard", Vector3.new(1.3, 0.2, 0.22), CFrame.new(0, 0, -0.74), accent(tier))
	piece(tool, h, "Pommel", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 0, 0.75), accent(tier), nil, Enum.PartType.Ball)
	piece(tool, h, "Blade1", Vector3.new(0.1, 0.62, 2.2), CFrame.new(0, 0, -1.9), STEEL)
	piece(tool, h, "Blade2", Vector3.new(0.1, 0.5, 1.5), CFrame.new(0, -0.14, -3.55) * CFrame.Angles(math.rad(-9), 0, 0), STEEL)
	tool.Grip = CFrame.new(0, -0.1, 0.1) * CFrame.Angles(math.rad(90), 0, 0)
end

function BUILD.Axe(tool, h, tier)
	h.Size = Vector3.new(0.4, 0.4, 3.8)
	h.Color = WOOD
	h.Material = Enum.Material.Wood
	piece(tool, h, "Head", Vector3.new(0.35, 1.9, 1.3), CFrame.new(0, 0.35, -1.55), DARK_STEEL)
	piece(tool, h, "Edge", Vector3.new(0.18, 2.3, 0.35), CFrame.new(0, 0.35, -2.25), STEEL)
	piece(tool, h, "Spike", Vector3.new(0.3, 0.3, 0.9), CFrame.new(0, 0.2, -0.75), accent(tier))
	piece(tool, h, "Band", Vector3.new(0.5, 0.5, 0.25), CFrame.new(0, 0, 0.9), accent(tier))
	tool.Grip = CFrame.new(0, 0, 1.2) * CFrame.Angles(math.rad(90), 0, 0)
end

function BUILD.Bow(tool, h, tier)
	h.Size = Vector3.new(0.34, 0.34, 0.9)
	h.Color = LEATHER
	h.Material = Enum.Material.Fabric
	local lim = Color3.fromRGB(120, 80, 48)
	piece(tool, h, "LimbUp1", Vector3.new(0.26, 1.7, 0.26), CFrame.new(0, 1.15, -0.1) * CFrame.Angles(math.rad(10), 0, 0), lim, Enum.Material.Wood)
	piece(tool, h, "LimbUp2", Vector3.new(0.22, 1.2, 0.22), CFrame.new(0, 2.5, -0.5) * CFrame.Angles(math.rad(-26), 0, 0), lim, Enum.Material.Wood)
	piece(tool, h, "LimbDn1", Vector3.new(0.26, 1.7, 0.26), CFrame.new(0, -1.15, -0.1) * CFrame.Angles(math.rad(-10), 0, 0), lim, Enum.Material.Wood)
	piece(tool, h, "LimbDn2", Vector3.new(0.22, 1.2, 0.22), CFrame.new(0, -2.5, -0.5) * CFrame.Angles(math.rad(26), 0, 0), lim, Enum.Material.Wood)
	piece(tool, h, "String", Vector3.new(0.05, 5.5, 0.05), CFrame.new(0, 0, 0.55), Color3.fromRGB(230, 224, 200), Enum.Material.Fabric)
	piece(tool, h, "Trim", Vector3.new(0.4, 0.4, 0.3), CFrame.new(0, 0, 0), accent(tier))
	tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
end

function BUILD.Rifle(tool, h, tier)
	h.Size = Vector3.new(0.4, 0.5, 1.6)
	h.Color = WOOD
	h.Material = Enum.Material.Wood
	piece(tool, h, "Barrel", Vector3.new(0.26, 0.26, 4.6), CFrame.new(0, 0.12, -3.0), DARK_STEEL)
	piece(tool, h, "Muzzle", Vector3.new(0.34, 0.34, 0.3), CFrame.new(0, 0.12, -5.35), accent(tier))
	piece(tool, h, "Stock", Vector3.new(0.4, 0.8, 1.7), CFrame.new(0, -0.2, 1.4) * CFrame.Angles(math.rad(-8), 0, 0), WOOD, Enum.Material.Wood)
	piece(tool, h, "Fore", Vector3.new(0.4, 0.4, 2.2), CFrame.new(0, -0.02, -2.1), WOOD, Enum.Material.Wood)
	piece(tool, h, "Bolt", Vector3.new(0.3, 0.3, 0.7), CFrame.new(0.25, 0.3, -0.2), accent(tier))
	tool.Grip = CFrame.new(0, -0.2, 0.2)
end

local function makeTool(id, tier)
	local def = Config.Weapons[id]
	local tool = Instance.new("Tool")
	tool.Name = def.Name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = def.Name .. " (tier " .. tier .. ")"
	tool:SetAttribute("WeaponId", id)
	tool:SetAttribute("Tier", tier)
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.CanCollide = false
	h.CanQuery = false
	h.CanTouch = false
	h.Massless = true
	h.Parent = tool
	BUILD[id](tool, h, tier)
	-- every piece was positioned relative to the handle before Grip was set; weld offsets are kept
	return tool
end

---------------------------------------------------------------- ownership

function WeaponService.tier(player, id)
	return player:GetAttribute("Own_" .. id) or 0
end

local function stripTools(player)
	local function strip(container)
		if not container then
			return
		end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") and t:GetAttribute("WeaponId") then
				t:Destroy()
			end
		end
	end
	strip(player:FindFirstChildOfClass("Backpack"))
	strip(player.Character)
end

function WeaponService.giveLoadout(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	local holding = player.Character and player.Character:FindFirstChildOfClass("Tool")
	local heldId = holding and holding:GetAttribute("WeaponId")
	stripTools(player)
	for _, id in ipairs(Config.WeaponOrder) do
		local tier = WeaponService.tier(player, id)
		if tier > 0 then
			local tool = makeTool(id, tier)
			tool.Parent = backpack
			if heldId == id then
				local hum = Util.humanoid(player)
				if hum then
					hum:EquipTool(tool)
				end
			end
		end
	end
end

function WeaponService.resetRun()
	for _, p in ipairs(Players:GetPlayers()) do
		for _, id in ipairs(Config.WeaponOrder) do
			p:SetAttribute("Own_" .. id, (id == "Knife" or id == "Bow") and 1 or 0)
		end
		p:SetAttribute("Ammo", 0)
	end
end

---------------------------------------------------------------- rifle cartridges

function WeaponService.ammo(player)
	return player:GetAttribute("Ammo") or 0
end

-- Adds cartridges (up to the pouch's limit). Returns how many went in.
function WeaponService.addAmmo(player, n)
	if WeaponService.tier(player, "Rifle") == 0 then
		return 0
	end
	local have = WeaponService.ammo(player)
	local put = math.max(0, math.min(n, Config.Ammo.Max - have))
	if put > 0 then
		player:SetAttribute("Ammo", have + put)
	end
	return put
end

function WeaponService.buyAmmo(player)
	if WeaponService.tier(player, "Rifle") == 0 then
		return false, "You need a rifle first."
	end
	if WeaponService.ammo(player) >= Config.Ammo.Max then
		return false, "Your cartridge pouch is full."
	end
	if not S.Economy.spendCoins(player, Config.Ammo.PackPrice) then
		return false, "Not enough coins."
	end
	local got = WeaponService.addAmmo(player, Config.Ammo.Pack)
	return true, "+" .. got .. " cartridges (" .. WeaponService.ammo(player) .. " in your pouch)."
end

-- Buying and upgrading. `maxTier` is what this place allows (the blacksmith: 2, a fort Armory: its tier).
-- Returns ok, message
function WeaponService.buy(player, id)
	local def = Config.Weapons[id]
	if not def or WeaponService.tier(player, id) > 0 then
		return false, "You already own that."
	end
	if not S.Economy.spendCoins(player, def.Price) then
		return false, "Not enough coins."
	end
	player:SetAttribute("Own_" .. id, 1)
	if id == "Rifle" then
		player:SetAttribute("Ammo", math.max(WeaponService.ammo(player), Config.Ammo.Start))
	end
	WeaponService.giveLoadout(player)
	if id == "Rifle" then
		return true, def.Name .. " bought, with " .. Config.Ammo.Start .. " cartridges. More at the smith or the fort's armory."
	end
	return true, def.Name .. " bought."
end

function WeaponService.upgrade(player, id, maxTier)
	local def = Config.Weapons[id]
	local tier = WeaponService.tier(player, id)
	if not def or tier == 0 then
		return false, "Buy it first."
	end
	if tier >= #Config.WeaponTierMult then
		return false, "Already at the highest tier."
	end
	if tier + 1 > (maxTier or 2) then
		return false, "Your forge cannot make it any better. Build or upgrade the Armory."
	end
	local cost = Config.WeaponUpgrade[tier + 1]
	if not S.Economy.pay(cost, player) then
		return false, "You need " .. (cost.Coins or 0) .. " coins and " .. (cost.Iron or 0) .. " iron scrap in the stockpile."
	end
	player:SetAttribute("Own_" .. id, tier + 1)
	WeaponService.giveLoadout(player)
	return true, def.Name .. " improved to tier " .. (tier + 1) .. "."
end

function WeaponService.damageOf(player, id)
	local def = Config.Weapons[id]
	local tier = math.max(1, WeaponService.tier(player, id))
	local mult = Config.WeaponTierMult[tier] or 1
	local ranged = def.Kind == "ranged" and (S.State:GetAttribute("RangedMult") or 1) or 1
	return def.Damage * mult * ranged * (S.State:GetAttribute("DamageMult") or 1)
end

---------------------------------------------------------------- attacks

local function headPos(player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if head then
		return head.Position
	end
	local hrp = Util.hrp(player)
	return hrp and hrp.Position + Vector3.new(0, 1.5, 0)
end

local function toolAnim(tool, kind)
	local v = Instance.new("StringValue")
	v.Name = "toolanim"
	v.Value = kind
	v.Parent = tool
end

local function meleeAttack(player, def, id, dir, origin)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.05 then
		return
	end
	flat = flat.Unit
	local cosArc = math.cos(math.rad(def.Arc / 2))
	local hits = {}
	for _, m in ipairs(S.MonsterService.list()) do
		if m.alive then
			local to = Vector3.new(m.pos.X - origin.X, 0, m.pos.Z - origin.Z)
			local dist = to.Magnitude
			local reach = def.Range + m.def.Radius
			if dist <= reach and math.abs(m.pos.Y - origin.Y) < m.def.Height + 4 then
				local dot = dist < 0.1 and 1 or flat:Dot(to.Unit)
				-- big monsters can be hit from the side too: widen the arc with their size
				if dot >= cosArc - math.min(0.35, m.def.Radius * 0.05) then
					table.insert(hits, { m = m, d = dist })
				end
			end
		end
	end
	table.sort(hits, function(a, b)
		return a.d < b.d
	end)
	local dmg = WeaponService.damageOf(player, id)
	for i = 1, math.min(def.Targets or 1, #hits) do
		local m = hits[i].m
		S.MonsterService.damage(m, dmg, player, { pos = m.pos + Vector3.new(0, m.def.Height * 0.55, 0), melee = true })
	end
	-- hacking at the death worm's body while it holds someone (or rears over you)
	if S.WormAI.meleeHit(origin, def.Range) then
		S.WormAI.hurt(player, dmg, origin + flat * def.Range * 0.7)
	end
	S.Remotes.get("Combat"):FireAllClients("Swing", player.UserId, id, origin, flat)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

-- Ranged hits are worked out from the monsters' real positions (their server models are only
-- placeholders; clients draw them where the "Pose" attribute says). Each monster is a vertical
-- capsule. Terrain, map solids and standing fort walls stop arrows; firing over a wall from the
-- second floor, a platform or the roof is the whole point of climbing up there.
local function rangedAttack(player, def, id, dir, origin)
	local dmg = WeaponService.damageOf(player, id)
	local include = { Workspace.Terrain }
	local solid = Workspace:FindFirstChild("MapSolid")
	if solid then
		table.insert(include, solid)
	end
	rayParams.FilterDescendantsInstances = include
	local range = def.Range
	local block = Workspace:Raycast(origin, dir * range, rayParams)
	local maxT = block and (block.Position - origin).Magnitude or range
	local dflat = Vector3.new(dir.X, 0, dir.Z)
	local hits = {}
	for _, m in ipairs(S.MonsterService.list()) do
		if m.alive then
			local base = m.pos + Vector3.new(0, m.hover or 0, 0)
			local rel = base - origin
			local t
			if dflat.Magnitude < 1e-3 then
				t = rel:Dot(dir)
			else
				t = Vector3.new(rel.X, 0, rel.Z):Dot(dflat) / dflat:Dot(dflat)
			end
			t = math.clamp(t, 0, maxT)
			local p = origin + dir * t
			local flatD = Vector3.new(p.X - base.X, 0, p.Z - base.Z).Magnitude
			local h = m.def.Height
			if flatD <= m.def.Radius * 0.85 + 0.9 and p.Y >= base.Y - 1.2 and p.Y <= base.Y + h + 1.2 then
				table.insert(hits, { m = m, t = t, pos = p, head = p.Y > base.Y + h * 0.72 })
			end
		end
	end
	-- the death worm, when it is out of the sand, stands in the way like anything else
	local wormHit = S.WormAI.rayHit(origin, dir, maxT)
	local wormT = wormHit and (wormHit - origin):Dot(dir) or math.huge
	table.sort(hits, function(a, b)
		return a.t < b.t
	end)
	local endPoint = origin + dir * maxT
	local pierce = def.Pierce or 1
	for _, hit in ipairs(hits) do
		if hit.t > wormT then
			break
		end
		if S.BaseService and S.BaseService.shotBlocked and S.BaseService.shotBlocked(origin, hit.pos) then
			endPoint = hit.pos
			break
		end
		local mult = hit.head and 1.5 or 1
		if hit.m.hitMult then
			mult = hit.m.hitMult(hit.m, nil)
		end
		S.MonsterService.damage(hit.m, dmg * mult, player, { pos = hit.pos, crit = mult > 1 })
		endPoint = hit.pos
		pierce = pierce - 1
		if pierce <= 0 then
			break
		end
	end
	if wormHit and pierce > 0 and not (S.BaseService and S.BaseService.shotBlocked and S.BaseService.shotBlocked(origin, wormHit)) then
		S.WormAI.hurt(player, dmg, wormHit)
		endPoint = wormHit
	end
	S.Remotes.get("Combat"):FireAllClients("Shot", player.UserId, id, origin, endPoint)
end

local function onAttack(player, dir)
	if typeof(dir) ~= "Vector3" or dir.Magnitude < 0.5 or dir.Magnitude > 1.5 or dir ~= dir then
		return
	end
	if not S.PlayerService.isActive(player) then
		return
	end
	local char = player.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	local id = tool and tool:GetAttribute("WeaponId")
	local def = id and Config.Weapons[id]
	if not def or WeaponService.tier(player, id) == 0 then
		return
	end
	local now = os.clock()
	if now < (nextAttack[player] or 0) then
		return
	end
	-- the rifle needs a cartridge for every shot
	if id == "Rifle" then
		if WeaponService.ammo(player) <= 0 then
			nextAttack[player] = now + 0.4
			S.Remotes.get("Combat"):FireClient(player, "Empty")
			return
		end
		player:SetAttribute("Ammo", WeaponService.ammo(player) - 1)
	end
	nextAttack[player] = now + def.Cooldown * 0.92 -- a little slack for latency
	dir = dir.Unit
	local origin = headPos(player)
	if not origin then
		return
	end
	toolAnim(tool, def.Kind == "melee" and "Slash" or "Lunge")
	if def.Kind == "melee" then
		meleeAttack(player, def, id, dir, origin)
	else
		rangedAttack(player, def, id, dir, origin)
	end
	-- a rifle shot carries across the sand: the death worm listens
	S.NoiseService.addEvent(origin, id == "Rifle" and 70 or (def.Kind == "ranged" and 30 or 25), 1.5)
end

---------------------------------------------------------------- init

function WeaponService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
end

function WeaponService.start()
	S.Remotes.get("Combat").OnServerEvent:Connect(function(player, kind, arg)
		if kind == "Attack" then
			onAttack(player, arg)
		end
	end)
	local function hook(player)
		for _, id in ipairs(Config.WeaponOrder) do
			if player:GetAttribute("Own_" .. id) == nil then
				player:SetAttribute("Own_" .. id, (id == "Knife" or id == "Bow") and 1 or 0)
			end
		end
		if player:GetAttribute("Ammo") == nil then
			player:SetAttribute("Ammo", 0)
		end
		player.CharacterAdded:Connect(function()
			player:WaitForChild("Backpack", 5)
			task.wait(0.15)
			WeaponService.giveLoadout(player)
		end)
		if player.Character then
			task.spawn(WeaponService.giveLoadout, player)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in ipairs(Players:GetPlayers()) do
		hook(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		nextAttack[p] = nil
	end)
end

return WeaponService
