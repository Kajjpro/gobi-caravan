-- Physical loot. Monsters spill coins and materials when they die; the siege's round rewards come
-- out of a supply chest. Drops sit on the ground (clients animate the arc, the spin and the glint),
-- fly to any player who comes close, and after a few seconds go to their owner anyway so a kill
-- outside the walls is never wasted. Everything is decided here; clients only draw it.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LootService = {}

local S, Config, Util
local folder
local drops = {} -- part -> { kind, amount, owner, t0 }
local chests = {}

local LOOK = {
	Coins = { color = Color3.fromRGB(255, 200, 70), size = Vector3.new(1.1, 0.35, 1.1), material = Enum.Material.Neon },
	Wood = { color = Color3.fromRGB(124, 86, 52), size = Vector3.new(1.6, 0.6, 0.6), material = Enum.Material.Wood },
	Iron = { color = Color3.fromRGB(120, 116, 116), size = Vector3.new(1, 0.7, 1), material = Enum.Material.CorrodedMetal },
	Felt = { color = Color3.fromRGB(234, 228, 212), size = Vector3.new(1.2, 0.8, 0.8), material = Enum.Material.Fabric },
	Ammo = { color = Color3.fromRGB(206, 160, 76), size = Vector3.new(0.9, 0.45, 0.6), material = Enum.Material.Metal },
}

local function groundAt(pos)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local r = Workspace:Raycast(pos + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), params)
	return r and r.Position or pos
end

local function inSiege()
	return S.State:GetAttribute("Siege") == true
end

-- One drop on the ground. owner: the player it flies to after AutoCollect (may be nil).
function LootService.drop(pos, kind, amount, owner)
	local look = LOOK[kind]
	if not look or amount <= 0 then
		return
	end
	local a = math.random() * math.pi * 2
	local r = 1.5 + math.random() * 3.5
	local land = groundAt(pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)) + Vector3.new(0, 0.9, 0)
	local p = Instance.new("Part")
	p.Name = "Drop"
	p.Size = look.size
	p.Color = look.color
	p.Material = look.material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CFrame = CFrame.new(land)
	p:SetAttribute("Kind", kind)
	p:SetAttribute("Amount", amount)
	p:SetAttribute("From", pos + Vector3.new(0, 2, 0))
	p.Parent = folder
	drops[p] = { kind = kind, amount = amount, owner = owner, t0 = os.clock() }
	return p
end

local function anyRifle()
	for _, p in ipairs(Players:GetPlayers()) do
		if S.WeaponService.tier(p, "Rifle") > 0 then
			return true
		end
	end
	return false
end

-- forced: the drop has to go to this player now (it timed out, or the phase is ending)
local function give(player, kind, amount, forced)
	if kind == "Ammo" then
		local put = S.WeaponService.addAmmo(player, amount)
		if put > 0 then
			return put
		end
		if forced then
			-- no rifle (or a full pouch): the smith buys cartridges back
			local coins = amount * Config.Ammo.CoinsPerRound
			S.Economy.addCoins(player, coins)
			return amount
		end
		return 0
	end
	if kind == "Coins" then
		S.Economy.addCoins(player, amount)
		return amount
	elseif inSiege() then
		return S.Economy.addStock(kind, amount) -- at the fort materials go straight to the shared stockpile
	else
		return S.Economy.addPack(player, kind, amount)
	end
end

local function collect(part, d, player, forced)
	local got = give(player, d.kind, d.amount, forced)
	if got <= 0 then
		return false -- pack full: leave it lying there
	end
	S.Remotes.get("Loot"):FireAllClients("Picked", part.Position, d.kind, got, player.UserId)
	drops[part] = nil
	part:Destroy()
	return true
end

-- Called when a monster dies: the killer's bounty spills as coin piles, plus material drops.
function LootService.monsterDied(m, killer)
	local pos = m.pos + Vector3.new(0, (m.def.Height or 4) * 0.4, 0)
	local bounty = m.def.Bounty or 0
	if bounty > 0 and killer and killer.Parent and m.kind ~= "Mangas" then
		local piles = math.min(Config.Loot.CoinPiles, bounty)
		local each = math.floor(bounty / piles)
		local extra = bounty - each * piles
		for i = 1, piles do
			LootService.drop(pos, "Coins", each + (i == 1 and extra or 0), killer)
		end
	end
	for _, spec in ipairs(Config.Loot.Materials[m.kind] or {}) do
		if math.random() < spec[2] then
			LootService.drop(pos, spec[1], math.random(spec[3], spec[4]), killer)
		end
	end
	-- cartridges, when anyone in the caravan carries a rifle
	local a = Config.Ammo.Drops[m.kind]
	if a and anyRifle() and math.random() < a[1] then
		local owner = killer
		if not (owner and owner.Parent and S.WeaponService.tier(owner, "Rifle") > 0) then
			for _, p in ipairs(Players:GetPlayers()) do
				if S.WeaponService.tier(p, "Rifle") > 0 then
					owner = p
					break
				end
			end
		end
		LootService.drop(pos, "Ammo", math.random(a[2], a[3]), owner)
	end
end

---------------------------------------------------------------- the supply chest (siege rounds)

local function buildChest(pos)
	local m = Instance.new("Model")
	m.Name = "SupplyChest"
	local mesh = S.Assets.mesh("Chest")
	local box = Instance.new("Part")
	box.Name = "Anchor"
	box.Size = Vector3.new(3.4, 2.4, 2.2)
	box.Anchored = true
	box.CanCollide = true
	box.CFrame = CFrame.new(groundAt(pos) + Vector3.new(0, 1.2, 0))
	box.Color = Color3.fromRGB(112, 74, 42)
	box.Material = Enum.Material.Wood
	box.Parent = m
	if mesh then
		box.Transparency = 1
		mesh.Size = mesh.Size * (2.4 / mesh.Size.Y)
		mesh.CFrame = box.CFrame
		mesh.Parent = m
	end
	-- a warm beacon so the chest is easy to find in the dark
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 200, 110)
	glow.Range = 16
	glow.Brightness = 2.2
	glow.Parent = box
	local spark = Instance.new("ParticleEmitter")
	spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spark.Color = ColorSequence.new(Color3.fromRGB(255, 214, 120))
	spark.Rate = 8
	spark.Lifetime = NumberRange.new(1, 1.6)
	spark.Speed = NumberRange.new(1, 3)
	spark.Size = NumberSequence.new(0.35)
	spark.LightEmission = 1
	spark.Parent = box
	m.PrimaryPart = box
	m.Parent = folder
	return m, box
end

local function openChest(c)
	if c.opened then
		return
	end
	c.opened = true
	local pos = c.box.Position + Vector3.new(0, 1.5, 0)
	local rw = c.reward
	local players = Players:GetPlayers()
	-- each player's coins come out as their own piles; materials go to the shared stockpile
	for _, p in ipairs(players) do
		local coins = rw.Coins or 0
		local piles = math.clamp(math.floor(coins / 20), 1, 4)
		for i = 1, piles do
			local each = math.floor(coins / piles) + ((i == 1) and (coins % piles) or 0)
			LootService.drop(pos, "Coins", each, p)
		end
	end
	-- every rifle gets a box of cartridges
	for _, p in ipairs(players) do
		if S.WeaponService.tier(p, "Rifle") > 0 then
			LootService.drop(pos, "Ammo", Config.Ammo.ChestGift, p)
		end
	end
	for _, res in ipairs(Config.Econ.Resources) do
		local n = rw[res] or 0
		if n > 0 then
			local piles = math.clamp(math.floor(n / 8), 1, 3)
			for i = 1, piles do
				local each = math.floor(n / piles) + ((i == 1) and (n % piles) or 0)
				LootService.drop(pos, res, each, players[1])
			end
		end
	end
	S.Remotes.get("Loot"):FireAllClients("Chest", pos)
	task.delay(6, function()
		if c.model.Parent then
			c.model:Destroy()
		end
	end)
end

-- A chest with this round's reward appears in the courtyard. Hold E to open (or it opens itself).
function LootService.chest(pos, reward, label)
	local model, box = buildChest(pos)
	local c = { model = model, box = box, reward = reward, opened = false }
	table.insert(chests, c)
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText = "Open"
	pr.ObjectText = label or "Supply chest"
	pr.HoldDuration = 0.8
	pr.MaxActivationDistance = 12
	pr.RequiresLineOfSight = false
	pr.Parent = box
	pr.Triggered:Connect(function()
		pr:Destroy()
		openChest(c)
	end)
	task.delay(Config.Loot.ChestAutoOpen, function()
		if not c.opened and model.Parent then
			openChest(c)
		end
	end)
	return model
end

function LootService.clear()
	for _, c in ipairs(chests) do
		if not c.opened and c.model.Parent then
			openChest(c) -- never lose a reward to a phase change
		end
	end
	chests = {}
	-- whatever is still lying around goes to its owner
	for part, d in pairs(drops) do
		if d.owner and d.owner.Parent then
			give(d.owner, d.kind, d.amount, true)
		end
		part:Destroy()
	end
	drops = {}
end

---------------------------------------------------------------- lifecycle

function LootService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
end

function LootService.start()
	folder = Workspace:FindFirstChild("Loot") or Instance.new("Folder")
	folder.Name = "Loot"
	folder.Parent = Workspace
	S.MonsterService.setOnKilled(function(m, killer)
		LootService.monsterDied(m, killer)
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc = acc + dt
		if acc < 0.1 then
			return
		end
		acc = 0
		local now = os.clock()
		local active = S.PlayerService.activePlayers()
		for part, d in pairs(drops) do
			if not part.Parent then
				drops[part] = nil
			else
				local age = now - d.t0
				local done = false
				if age > 0.6 then -- let it land first
					for _, p in ipairs(active) do
						local hrp = Util.hrp(p)
						if hrp and (hrp.Position - part.Position).Magnitude < Config.Loot.Magnet then
							done = collect(part, d, p)
							if done then
								break
							end
						end
					end
				end
				if not done and age > Config.Loot.AutoCollect and d.owner and d.owner.Parent then
					done = collect(part, d, d.owner, true)
				end
				if not done and age > Config.Loot.Despawn then
					drops[part] = nil
					part:Destroy()
				end
			end
		end
	end)
end

return LootService
