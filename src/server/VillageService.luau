-- Phase 1 of Chapter 1: the village. Everything the caravan needs before it rides out:
--   people to talk to (and quests), a blacksmith, supplies to gather and haul to the wagon,
--   abandoned places that explain what is going on, and a dusk that gets more dangerous by the minute.
-- Built when the phase starts and removed when the caravan departs.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local VillageService = {}

local S, Config, Util, Story
local rng = Random.new(77)
local folder
local center
local token = 0
local running = false
local nodes = {}
local npcs = {}
local readyVotes = {}
local prompts = {}
local nextEncounter = 0
local lastDogs = 0
local ambushedSites = {}
local wormShown = false

-- The abandoned places, well out from the village so each is a short trip of its own.
local SITE_SPOTS = {
	ger = Vector3.new(-92, 0, 64),
	well = Vector3.new(98, 0, -50),
	wreck = Vector3.new(-54, 0, -114),
	cairn = Vector3.new(46, 0, 132),
}

local WOOD = Color3.fromRGB(122, 86, 52)
local WOOD_DARK = Color3.fromRGB(78, 54, 34)
local IRON = Color3.fromRGB(60, 60, 68)
local RUST = Color3.fromRGB(122, 70, 42)
local FELT_RED = Color3.fromRGB(190, 70, 40)
local FELT_PALE = Color3.fromRGB(226, 214, 190)
local STONE = Color3.fromRGB(128, 122, 112)

local function mk(parent, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanQuery = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function ground(pos)
	return (Util.ground(pos))
end

local function remote()
	return S.Remotes.get("Village")
end

-- A generated 3D mesh standing on the ground. The first child is an invisible box that carries the
-- collision and the prompts (meshes do not collide). Returns model, box or nil when the mesh is missing.
local function meshProp(name, pos, yaw, scale, boxSize, boxOffset)
	local mesh = S.Assets.mesh(name)
	if not mesh then
		return nil
	end
	local m = Instance.new("Model")
	if scale and scale ~= 1 then
		mesh.Size = mesh.Size * scale
	end
	local g = ground(pos)
	local cf = CFrame.new(g + Vector3.new(0, mesh.Size.Y / 2 - 0.15, 0)) * CFrame.Angles(0, yaw or 0, 0)
	local box = mk(m, {
		Name = "Anchor",
		Size = boxSize or mesh.Size,
		CFrame = cf * CFrame.new(boxOffset or Vector3.new()),
		Transparency = 1,
		CanCollide = true,
	})
	mesh.CFrame = cf
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.Parent = m
	m.PrimaryPart = box
	return m, box
end

local function toPlayer(player, text, ok)
	remote():FireClient(player, "Msg", text, ok ~= false)
end

local function sfx(key, pos, volume, pitch)
	local id = Config.Sounds[key]
	if not id or id == "" or not folder then
		return
	end
	local part = mk(folder, { Size = Vector3.new(0.2, 0.2, 0.2), Position = pos, Transparency = 1, CanCollide = false, CanQuery = false })
	local snd = Util.playSound(id, part, volume or 0.5, false)
	if snd then
		snd.PlaybackSpeed = pitch or 1
		snd.RollOffMaxDistance = 90
	end
	task.delay(3, function()
		part:Destroy()
	end)
end

local function prompt(parent, text, objectText, key, hold, distance, callback)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = text
	p.ObjectText = objectText or ""
	p.KeyboardKeyCode = key or Enum.KeyCode.E
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = distance or 10
	p.RequiresLineOfSight = false
	p.Parent = parent
	p.Triggered:Connect(callback)
	if game:GetService("RunService"):IsStudio() then
		-- playtest helper: lets a test script trigger the prompt without a real key press
		local be = Instance.new("BindableEvent")
		be.Name = "DebugTrigger"
		be.Event:Connect(callback)
		be.Parent = p
	end
	return p
end

local function target(parent, id, pos, height)
	-- an invisible anchor the client uses for quest markers
	return mk(parent, { Name = "T_" .. id, Size = Vector3.new(1, 1, 1), Position = pos + Vector3.new(0, height or 8, 0), Transparency = 1, CanCollide = false, CanQuery = false })
end

---------------------------------------------------------------- props

local function buildWagon(pos, yaw)
	local cart, box = meshProp("Wagon", pos, yaw, 1.25, Vector3.new(7, 3.4, 9), Vector3.new(0, -1.6, 0))
	if cart then
		cart.Name = "Wagon"
		cart.Parent = folder
		return cart, box
	end
	local m = Instance.new("Model")
	m.Name = "Wagon"
	local base = CFrame.new(pos) * CFrame.Angles(0, math.rad(25), 0)
	local function part(offset, size, color, mat, extra)
		local p = mk(m, { Size = size, CFrame = base * offset, Color = color, Material = mat or Enum.Material.Wood })
		if extra then
			for k, v in pairs(extra) do
				p[k] = v
			end
		end
		return p
	end
	local bed = part(CFrame.new(0, 2.6, 0), Vector3.new(10, 0.8, 5), WOOD, Enum.Material.WoodPlanks)
	part(CFrame.new(0, 3.6, 2.4), Vector3.new(10, 1.6, 0.4), WOOD_DARK)
	part(CFrame.new(0, 3.6, -2.4), Vector3.new(10, 1.6, 0.4), WOOD_DARK)
	part(CFrame.new(5, 3.6, 0), Vector3.new(0.4, 1.6, 5), WOOD_DARK)
	part(CFrame.new(-5, 3.6, 0), Vector3.new(0.4, 1.6, 5), WOOD_DARK)
	for _, sx in ipairs({ -3.2, 3.2 }) do
		for _, sz in ipairs({ -3, 3 }) do
			part(CFrame.new(sx, 2, sz) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.7, 4, 4), WOOD_DARK, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
		end
	end
	-- canvas hoops and cover
	for i = -2, 2 do
		part(CFrame.new(i * 2, 5.2, 0), Vector3.new(0.3, 3.4, 4.8), WOOD_DARK, Enum.Material.Wood, { Transparency = 0.2 })
	end
	part(CFrame.new(0, 6.4, -1.4) * CFrame.Angles(math.rad(35), 0, 0), Vector3.new(10.4, 0.25, 3), FELT_PALE, Enum.Material.Fabric)
	part(CFrame.new(0, 6.4, 1.4) * CFrame.Angles(math.rad(-35), 0, 0), Vector3.new(10.4, 0.25, 3), FELT_PALE, Enum.Material.Fabric)
	-- crates and sacks already on board
	part(CFrame.new(-3.4, 3.7, 0.4), Vector3.new(2, 1.6, 2), WOOD, Enum.Material.WoodPlanks)
	part(CFrame.new(3.4, 3.5, -0.4), Vector3.new(1.8, 1.4, 1.8), RUST, Enum.Material.Metal)
	-- shafts
	part(CFrame.new(-7.5, 2.4, 1.2) * CFrame.Angles(0, 0.05, 0), Vector3.new(5, 0.35, 0.35), WOOD_DARK)
	part(CFrame.new(-7.5, 2.4, -1.2) * CFrame.Angles(0, -0.05, 0), Vector3.new(5, 0.35, 0.35), WOOD_DARK)
	m.PrimaryPart = bed
	m.Parent = folder
	-- a banner so it reads from far away
	mk(m, { Size = Vector3.new(0.3, 9, 0.3), CFrame = base * CFrame.new(5.2, 7, 2.2), Color = WOOD_DARK, Material = Enum.Material.Wood })
	mk(m, { Size = Vector3.new(3, 2, 0.1), CFrame = base * CFrame.new(6.7, 10.2, 2.2), Color = FELT_RED, Material = Enum.Material.Fabric })
	return m, bed
end

local function buildWoodNode(pos)
	local tree = meshProp("Saxaul", pos, rng:NextNumber() * 6.28, 1.5, Vector3.new(2, 5, 2), Vector3.new(0, -0.6, 0))
	if tree then
		tree.Name = "WoodNode"
		return tree
	end
	local m = Instance.new("Model")
	m.Name = "WoodNode"
	for i = 0, 4 do
		local row = (i < 3) and 0 or 1
		local x = (i < 3) and (i - 1) * 0.95 or (i - 3.5) * 0.95
		mk(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(4.6, 0.9, 0.9), CFrame = CFrame.new(pos + Vector3.new(x, 0.5 + row * 0.8, 0)) * CFrame.Angles(0, math.rad(rng:NextNumber() * 14), math.pi / 2 * 0 + 0), Color = WOOD:Lerp(WOOD_DARK, rng:NextNumber() * 0.5), Material = Enum.Material.Wood })
	end
	for _ = 1, 3 do
		mk(m, { Size = Vector3.new(0.25, 0.25, 2.4), CFrame = CFrame.new(pos + Vector3.new((rng:NextNumber() - 0.5) * 3, 0.15, (rng:NextNumber() - 0.5) * 3)) * CFrame.Angles(0, rng:NextNumber() * 3, 0.2), Color = WOOD_DARK, Material = Enum.Material.Wood, CanCollide = false })
	end
	return m
end

local function buildIronNode(pos)
	local pile = meshProp("IronPile", pos, rng:NextNumber() * 6.28, 1.5)
	if pile then
		pile.Name = "IronNode"
		return pile
	end
	local m = Instance.new("Model")
	m.Name = "IronNode"
	for i = 1, 7 do
		local s = Vector3.new(0.8 + rng:NextNumber() * 1.6, 0.4 + rng:NextNumber() * 1.0, 0.6 + rng:NextNumber() * 1.4)
		mk(m, { Size = s, CFrame = CFrame.new(pos + Vector3.new((rng:NextNumber() - 0.5) * 3, s.Y / 2, (rng:NextNumber() - 0.5) * 3)) * CFrame.Angles(rng:NextNumber() * 0.5, rng:NextNumber() * 6, rng:NextNumber() * 0.5), Color = (i % 2 == 0) and RUST or IRON, Material = Enum.Material.Metal })
	end
	mk(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 3.2, 3.2), CFrame = CFrame.new(pos + Vector3.new(0.4, 1.2, 0.2)) * CFrame.Angles(0.5, 0.4, 0), Color = IRON, Material = Enum.Material.Metal })
	return m
end

local function buildFeltNode(pos)
	local bales = meshProp("FeltBales", pos, rng:NextNumber() * 6.28, 1.2)
	if bales then
		bales.Name = "FeltNode"
		return bales
	end
	local m = Instance.new("Model")
	m.Name = "FeltNode"
	for i = 0, 2 do
		local c = (i == 1) and FELT_RED or FELT_PALE
		mk(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.4, 1.4, 1.4), CFrame = CFrame.new(pos + Vector3.new((i - 1) * 1.5, 0.75 + (i == 1 and 1.2 or 0), 0)) * CFrame.Angles(0, math.rad(20 * i), 0), Color = c, Material = Enum.Material.Fabric })
	end
	mk(m, { Size = Vector3.new(4.6, 0.15, 0.15), CFrame = CFrame.new(pos + Vector3.new(0, 1.0, 0)), Color = WOOD_DARK, Material = Enum.Material.Fabric, CanCollide = false })
	return m
end

---------------------------------------------------------------- NPCs

local function buildNPC(id, pos, faceTo)
	local def = Story.NPCs[id]
	local model = Instance.new("Model")
	model.Name = "NPC_" .. id
	local mesh = S.Assets.mesh(def.Mesh)
	local part
	local g = ground(pos)
	if mesh then
		mesh.Anchored = true
		mesh.CanCollide = true
		part = mesh
		part.Name = "Body"
		part.CFrame = CFrame.lookAt(g + Vector3.new(0, mesh.Size.Y / 2 - 0.1, 0), Vector3.new(faceTo.X, g.Y + mesh.Size.Y / 2, faceTo.Z))
		part.Parent = model
	else
		part = mk(model, { Name = "Body", Size = Vector3.new(2.4, 5, 1.8), CFrame = CFrame.lookAt(g + Vector3.new(0, 2.6, 0), Vector3.new(faceTo.X, g.Y + 2.6, faceTo.Z)), Color = Color3.fromRGB(110, 80, 60), Material = Enum.Material.Fabric })
	end
	model.PrimaryPart = part
	model:SetAttribute("Pose", part.CFrame)
	model:SetAttribute("Idle", true)
	CollectionService:AddTag(model, "SmoothPose")
	-- name tag
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 200, 0, 46)
	gui.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 1.8, 0)
	gui.MaxDistance = 60
	gui.AlwaysOnTop = false
	gui.Parent = part
	local a = Instance.new("TextLabel")
	a.Size = UDim2.new(1, 0, 0.55, 0)
	a.BackgroundTransparency = 1
	a.Font = Enum.Font.BuilderSansExtraBold
	a.TextSize = 20
	a.TextColor3 = Color3.fromRGB(246, 208, 140)
	a.TextStrokeTransparency = 0.4
	a.Text = def.Name
	a.Parent = gui
	local b = Instance.new("TextLabel")
	b.Position = UDim2.new(0, 0, 0.55, 0)
	b.Size = UDim2.new(1, 0, 0.45, 0)
	b.BackgroundTransparency = 1
	b.Font = Enum.Font.BuilderSansMedium
	b.TextSize = 14
	b.TextColor3 = Color3.fromRGB(230, 220, 200)
	b.TextStrokeTransparency = 0.5
	b.Text = def.Title
	b.Parent = gui
	model.Parent = folder
	local pr = prompt(part, "Talk", def.Name, Enum.KeyCode.E, 0, 11, function(player)
		VillageService.talk(player, id)
	end)
	table.insert(prompts, pr)
	target(folder, id, part.Position + Vector3.new(0, part.Size.Y / 2, 0), 3)
	npcs[id] = { model = model, part = part, home = part.CFrame }
	return model
end

---------------------------------------------------------------- places

local function buildSites()
	local c = center
	-- 1. the herder's ger, torn open from the inside
	do
		local pos = ground(c + SITE_SPOTS.ger)
		local m = Instance.new("Model")
		m.Name = "Site_ger"
		local mesh = S.Assets.mesh("Ger")
		if mesh then
			mesh.Anchored = true
			mesh.CFrame = CFrame.new(pos + Vector3.new(0, mesh.Size.Y / 2 - 0.4, 0)) * CFrame.Angles(0.07, 0.9, 0.12)
			mesh.Color = Color3.fromRGB(150, 140, 130)
			mesh.Parent = m
		else
			mk(m, { Size = Vector3.new(14, 6, 14), CFrame = CFrame.new(pos + Vector3.new(0, 3, 0)), Color = FELT_PALE, Material = Enum.Material.Fabric })
		end
		for i = 1, 5 do
			mk(m, { Size = Vector3.new(0.15, 2.4, 3.2 + rng:NextNumber() * 2), CFrame = CFrame.new(pos + Vector3.new((rng:NextNumber() - 0.5) * 18, 0.1, (rng:NextNumber() - 0.5) * 18)) * CFrame.Angles(math.rad(80), rng:NextNumber() * 6, 0), Color = FELT_PALE, Material = Enum.Material.Fabric, CanCollide = false })
		end
		local note = mk(m, { Name = "Note", Size = Vector3.new(1.4, 0.1, 1.9), CFrame = CFrame.new(pos + Vector3.new(7.5, 0.5, 2)) * CFrame.Angles(0, 0.4, 0), Color = Color3.fromRGB(226, 212, 178), Material = Enum.Material.Fabric })
		m.Parent = folder
		target(folder, "ger", pos, 10)
		table.insert(prompts, prompt(note, Story.Sites.ger.Prompt, Story.Sites.ger.Name, Enum.KeyCode.E, 1.0, 9, function(player)
			VillageService.discover(player, "ger", pos)
		end))
	end
	-- 2. the well pushed open from below
	do
		local pos = ground(c + SITE_SPOTS.well)
		local m = Instance.new("Model")
		m.Name = "Site_well"
		for i = 0, 11 do
			local a = i / 12 * math.pi * 2
			mk(m, { Size = Vector3.new(1.6, 1.2 + rng:NextNumber() * 0.6, 1.4), CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 3.6, 0.7 + (i % 3) * 0.3, math.sin(a) * 3.6)) * CFrame.Angles(0, -a, (i % 5 == 0) and 0.5 or 0), Color = STONE, Material = Enum.Material.Cobblestone })
		end
		mk(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 6, 6), CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(10, 8, 10), Material = Enum.Material.Slate, CanCollide = false })
		mk(m, { Size = Vector3.new(0.5, 0.5, 8), CFrame = CFrame.new(pos + Vector3.new(2, 4, 0)) * CFrame.Angles(0.3, 0.5, 0.4), Color = WOOD_DARK, Material = Enum.Material.Wood })
		mk(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 1.8, 1.8), CFrame = CFrame.new(pos + Vector3.new(4.6, 0.9, 3)) * CFrame.Angles(0, 0, math.pi / 2 * 0), Color = WOOD, Material = Enum.Material.Wood })
		local anchor = mk(m, { Name = "Mark", Size = Vector3.new(2, 0.2, 2), CFrame = CFrame.new(pos + Vector3.new(-4, 0.2, 3)), Color = STONE, Material = Enum.Material.Slate, CanCollide = false })
		m.Parent = folder
		target(folder, "well", pos, 8)
		table.insert(prompts, prompt(anchor, Story.Sites.well.Prompt, Story.Sites.well.Name, Enum.KeyCode.E, 1.0, 9, function(player)
			VillageService.discover(player, "well", pos)
		end))
	end
	-- 3. the wrecked caravan
	do
		local pos = ground(c + SITE_SPOTS.wreck)
		local m = Instance.new("Model")
		m.Name = "Site_wreck"
		mk(m, { Size = Vector3.new(9, 0.8, 4.4), CFrame = CFrame.new(pos + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0.18, 0.7, 0.3), Color = WOOD_DARK, Material = Enum.Material.WoodPlanks })
		mk(m, { Size = Vector3.new(9, 1.6, 0.4), CFrame = CFrame.new(pos + Vector3.new(0.8, 2.2, 2)) * CFrame.Angles(0.2, 0.7, 0.9), Color = WOOD_DARK, Material = Enum.Material.Wood })
		mk(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 4.2, 4.2), CFrame = CFrame.new(pos + Vector3.new(-5, 2, 3)) * CFrame.Angles(0.5, 0.3, 1.2), Color = WOOD, Material = Enum.Material.Wood })
		mk(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 4.2, 4.2), CFrame = CFrame.new(pos + Vector3.new(5, 0.6, -2)) * CFrame.Angles(0, 0.3, math.pi / 2), Color = WOOD, Material = Enum.Material.Wood })
		for _ = 1, 8 do
			mk(m, { Size = Vector3.new(0.35, 0.35, 1.8), CFrame = CFrame.new(pos + Vector3.new((rng:NextNumber() - 0.5) * 12, 0.3, (rng:NextNumber() - 0.5) * 12)) * CFrame.Angles(rng:NextNumber(), rng:NextNumber() * 6, rng:NextNumber()), Color = Color3.fromRGB(214, 204, 182), Material = Enum.Material.Slate, CanCollide = false })
		end
		local page = mk(m, { Name = "Page", Size = Vector3.new(1.3, 0.1, 1.8), CFrame = CFrame.new(pos + Vector3.new(2.6, 0.45, 3.4)) * CFrame.Angles(0, 0.8, 0), Color = Color3.fromRGB(226, 212, 178), Material = Enum.Material.Fabric })
		mk(m, { Size = Vector3.new(0.8, 0.5, 0.8), CFrame = CFrame.new(pos + Vector3.new(2.6, 0.2, 3.4)), Color = STONE, Material = Enum.Material.Slate, CanCollide = false })
		m.Parent = folder
		target(folder, "wreck", pos, 8)
		table.insert(prompts, prompt(page, Story.Sites.wreck.Prompt, Story.Sites.wreck.Name, Enum.KeyCode.E, 1.0, 9, function(player)
			VillageService.discover(player, "wreck", pos)
		end))
	end
	-- 4. the ovoo on the ridge
	do
		local pos = ground(c + SITE_SPOTS.cairn)
		local m = Instance.new("Model")
		m.Name = "Site_cairn"
		local mesh = S.Assets.mesh("Ovoo")
		local top
		if mesh then
			mesh.Anchored = true
			mesh.CFrame = CFrame.new(pos + Vector3.new(0, mesh.Size.Y / 2 - 0.2, 0))
			mesh.Parent = m
			top = mesh
		else
			for i = 1, 14 do
				mk(m, { Size = Vector3.new(2 - i * 0.1, 0.9, 2 - i * 0.1), CFrame = CFrame.new(pos + Vector3.new(0, i * 0.5, 0)) * CFrame.Angles(0, i, 0), Color = STONE, Material = Enum.Material.Slate })
			end
			top = mk(m, { Size = Vector3.new(1, 1, 1), Position = pos + Vector3.new(0, 7, 0), Transparency = 1, CanCollide = false })
		end
		for i = 1, 4 do
			mk(m, { Size = Vector3.new(0.12, 5.5, 0.9), CFrame = CFrame.new(pos + Vector3.new(math.cos(i * 1.6) * 3, 5, math.sin(i * 1.6) * 3)) * CFrame.Angles(0.15, i, 0.1), Color = Color3.fromRGB(226, 232, 244), Material = Enum.Material.Fabric, CanCollide = false })
		end
		local stone = mk(m, { Name = "Stone", Size = Vector3.new(1.4, 1.1, 1.2), CFrame = CFrame.new(pos + Vector3.new(3.8, 0.55, -1)) * CFrame.Angles(0, 0.6, 0), Color = Color3.fromRGB(80, 78, 84), Material = Enum.Material.Slate })
		m.Parent = folder
		target(folder, "cairn", pos, 12)
		table.insert(prompts, prompt(stone, Story.Sites.cairn.Prompt, Story.Sites.cairn.Name, Enum.KeyCode.E, 1.0, 10, function(player)
			VillageService.discover(player, "cairn", pos)
		end))
	end
end

local function placeNodes()
	local c = center
	local layout = {
		{ "Wood", 7, buildWoodNode, "Cut saxaul", "Saxaul tree", 10 },
		{ "Iron", 6, buildIronNode, "Pull scrap iron", "Scrap heap", 6 },
		{ "Felt", 5, buildFeltNode, "Take felt", "Felt bales", 4 },
	}
	local taken = {}
	for _, sp in pairs(SITE_SPOTS) do
		table.insert(taken, ground(c + sp))
		table.insert(taken, ground(c + sp)) -- counted twice: nothing within 22 studs of a site
	end
	local function free(p)
		for _, q in ipairs(taken) do
			if (p - q).Magnitude < 22 then
				return false
			end
		end
		return true
	end
	for _, spec in ipairs(layout) do
		local res, count, builder, text, objText, yield = spec[1], spec[2], spec[3], spec[4], spec[5], spec[6]
		local placed = 0
		local tries = 0
		while placed < count and tries < 200 do
			tries = tries + 1
			local a = rng:NextNumber() * math.pi * 2
			local r = 38 + rng:NextNumber() * 42
			local p = ground(c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			local flatFromCenter = Util.flatDist(p, c)
			if free(p) and flatFromCenter > 34 then
				table.insert(taken, p)
				placed = placed + 1
				local node = { res = res, pos = p, left = yield, max = yield, builder = builder, text = text, objText = objText }
				local function render()
					if node.model then
						node.model:Destroy()
					end
					node.model = builder(p)
					node.model.Parent = folder
					local anchor = node.model:FindFirstChildWhichIsA("BasePart")
					if node.prompt then
						node.prompt:Destroy()
					end
					anchor:SetAttribute("Resource", res)
					node.prompt = prompt(anchor, text .. " (" .. node.left .. ")", objText, Enum.KeyCode.E, 0.7, 12, function(player)
						VillageService.gather(player, node)
					end)
				end
				node.render = render
				render()
				table.insert(nodes, node)
			end
		end
	end
end

---------------------------------------------------------------- the trail of boot prints

-- Six patches of boot prints from Dorj's ger toward the cairn. Only the next one can be examined,
-- and each appears once the one before it is read, so the trail is followed, not shortcut.
local trail = {}

local function setTrailVisible(step, on)
	local t = trail[step]
	if not t then
		return
	end
	for _, d in ipairs(t.model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Anchor" then
			d.Transparency = on and (d:GetAttribute("BaseTransparency") or 0) or 1
		end
	end
	t.prompt.Enabled = on and not t.done
end

local function refreshTrail()
	local n = S.QuestService.trailCount()
	local started = S.QuestService.hasClue("felt")
	for i, t in ipairs(trail) do
		t.done = i <= n
		setTrailVisible(i, started and i <= n + 1)
	end
	-- the quest marker sits on the next patch to read
	local nextT = trail[n + 1]
	local anchor = folder and folder:FindFirstChild("T_trail")
	if anchor then
		anchor.Position = nextT and (nextT.pos + Vector3.new(0, 4, 0)) or Vector3.new(0, -500, 0)
	end
end
VillageService.refreshTrail = refreshTrail

local function buildTrail()
	trail = {}
	local from = ground(center + SITE_SPOTS.ger)
	local to = ground(center + SITE_SPOTS.cairn)
	local dir = Util.flat(to - from).Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	target(folder, "trail", from, 4)
	for i = 1, 6 do
		local k = i / 7
		local p = ground(from:Lerp(to, k) + side * math.sin(i * 1.3) * 6)
		local m = Instance.new("Model")
		m.Name = "Tracks_" .. i
		local anchor = mk(m, { Name = "Anchor", Size = Vector3.new(3, 1, 3), CFrame = CFrame.new(p + Vector3.new(0, 0.5, 0)), Transparency = 1, CanCollide = false, CanQuery = false })
		-- three men's boot prints walking side by side, and the furrow of a dragged pick
		local yaw = math.atan2(-dir.X, -dir.Z)
		for man = -1, 1 do
			for step = 0, 2 do
				local foot = (step % 2 == 0) and -0.35 or 0.35
				local fp = p + side * (man * 1.6 + foot) + dir * (step * 1.7 - 1.7)
				local print = mk(m, { Name = "Print", Size = Vector3.new(0.6, 0.06, 1.1), CFrame = CFrame.new(ground(fp) + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, yaw + rng:NextNumber(-0.15, 0.15), 0), Color = Color3.fromRGB(120, 86, 50), Material = Enum.Material.Sand, CanCollide = false, CanQuery = false })
				print:SetAttribute("BaseTransparency", 0.15)
			end
		end
		local furrow = mk(m, { Name = "Furrow", Size = Vector3.new(0.25, 0.05, 5), CFrame = CFrame.new(ground(p + side * 2.6) + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, yaw, 0), Color = Color3.fromRGB(100, 72, 44), Material = Enum.Material.Sand, CanCollide = false, CanQuery = false })
		furrow:SetAttribute("BaseTransparency", 0.2)
		m.Parent = folder
		local t = { model = m, pos = p, done = false }
		t.prompt = prompt(anchor, "Examine the tracks", "Boot prints (" .. i .. "/6)", Enum.KeyCode.E, 0.6, 11, function(player)
			if not running or t.done or S.QuestService.trailCount() ~= i - 1 then
				return
			end
			local hrp = Util.hrp(player)
			if not hrp or (hrp.Position - p).Magnitude > 16 then
				return
			end
			t.done = true
			local lines = {
				"Three men, side by side. Walking, not running.",
				"The furrow again: something heavy and iron, dragged.",
				"They stopped here. Sand scraped flat: they rested, then went on.",
				"No claw marks anywhere near them. Nobody was chasing.",
				"The prints get deeper. They were carrying more now.",
				"The trail bends toward the ridge with the old cairn on it.",
			}
			toPlayer(player, lines[i], true)
			S.QuestService.trailStep()
			refreshTrail()
		end)
		t.prompt.Enabled = false
		table.insert(prompts, t.prompt)
		table.insert(trail, t)
		setTrailVisible(i, false)
	end
end

---------------------------------------------------------------- interactions

-- A question put to a villager about a clue (Village remote "Ask").
function VillageService.ask(player, npcId, topicId)
	if not running or type(npcId) ~= "string" or type(topicId) ~= "string" then
		return
	end
	local npc = npcs[npcId]
	local hrp = Util.hrp(player)
	if not npc or not hrp or (hrp.Position - npc.part.Position).Magnitude > 18 then
		return
	end
	local answer = S.QuestService.ask(npcId, topicId)
	if answer then
		remote():FireClient(player, "Talk", npcId, Story.NPCs[npcId].Name, answer, false, S.QuestService.topics(npcId))
	end
end

-- An answer on the case board (Village remote "Deduce").
function VillageService.deduce(player, qIndex, option)
	if not running or type(qIndex) ~= "number" or type(option) ~= "number" then
		return
	end
	local ok = S.QuestService.deduce(math.floor(qIndex), math.floor(option))
	if ok == true then
		remote():FireAllClients("Deduced", qIndex, option, player.Name)
	elseif ok == false then
		local c = Story.Case[qIndex]
		remote():FireClient(player, "Wrong", qIndex, option, c and c.hint or "")
	end
end

function VillageService.talk(player, id)
	if not running then
		return
	end
	local lines = S.QuestService.talk(id)
	remote():FireClient(player, "Talk", id, Story.NPCs[id].Name, lines, id == "Blacksmith", S.QuestService.topics(id))
end

function VillageService.gather(player, node)
	if not running or node.left <= 0 or not node.model then
		return
	end
	local hrp = Util.hrp(player)
	if not hrp or (hrp.Position - node.pos).Magnitude > 16 or player:GetAttribute("Downed") then
		return
	end
	local want = node.left
	local took = S.Economy.addPack(player, node.res, want)
	if took <= 0 then
		toPlayer(player, "Your pack is full. Unload it at the supply wagon (E).", false)
		return
	end
	node.left = node.left - took
	sfx(node.res == "Iron" and "DoorSlam" or "Creak", node.pos, 0.35, node.res == "Iron" and 1.6 or 1.2)
	toPlayer(player, "+" .. took .. " " .. string.lower(Config.Econ.Names[node.res]), true)
	if node.left <= 0 then
		node.model:Destroy()
		node.model = nil
		local my = token
		task.delay(95, function()
			if my == token and running then
				node.left = node.max
				node.render()
			end
		end)
	else
		node.render()
	end
end

function VillageService.deposit(player)
	if not running then
		return
	end
	local hrp = Util.hrp(player)
	if not hrp then
		return
	end
	local stored, any = S.Economy.deposit(player)
	if not any then
		toPlayer(player, "Your pack is empty. Gather saxaul, scrap and felt (the gold markers) and bring them here.", false)
		return
	end
	local parts = {}
	for _, res in ipairs(Config.Econ.Resources) do
		if stored[res] then
			table.insert(parts, stored[res] .. " " .. string.lower(Config.Econ.Names[res]))
		end
	end
	toPlayer(player, "Loaded onto the wagon: " .. table.concat(parts, ", "), true)
	sfx("Creak", hrp.Position, 0.4, 0.9)
	S.QuestService.deposit(stored)
end

function VillageService.discover(player, id, pos)
	if not running then
		return
	end
	local hrp = Util.hrp(player)
	if not hrp or (hrp.Position - pos).Magnitude > 20 then
		return
	end
	local site = Story.Sites[id]
	local first = not S.QuestService.hasDiscovered(id)
	remote():FireClient(player, "Discovery", id, site.Title, site.Lines, first and site.Bestiary or nil)
	if not first then
		return
	end
	-- loot, once
	local loot = site.Loot or {}
	if loot.Coins then
		S.Economy.addCoins(player, loot.Coins)
	end
	for _, res in ipairs(Config.Econ.Resources) do
		if loot[res] then
			S.Economy.addStock(res, loot[res])
		end
	end
	S.QuestService.discover(id)
	-- a place with something still in it
	if site.Ambush and not ambushedSites[id] then
		ambushedSites[id] = true
		task.delay(7, function()
			if not running then
				return
			end
			for kind, n in pairs(site.Ambush) do
				for _ = 1, math.max(1, math.floor(n * S.MonsterService.countScale() + 0.5)) do
					local a = rng:NextNumber() * math.pi * 2
					S.MonsterService.spawn(kind, pos + Vector3.new(math.cos(a) * 34, 0, math.sin(a) * 34), { face = pos, hunt = true })
				end
			end
			S.Remotes.get("Notify"):FireAllClients("Something is coming out of the dust!", "danger")
		end)
	end
end

function VillageService.buy(player, id)
	if not running or type(id) ~= "string" then
		return
	end
	local npc = npcs.Blacksmith
	local hrp = Util.hrp(player)
	if not npc or not hrp or (hrp.Position - npc.part.Position).Magnitude > 22 then
		return
	end
	local ok, msg = S.WeaponService.buy(player, id)
	toPlayer(player, msg, ok)
	if ok then
		remote():FireClient(player, "Bought", id)
		S.QuestService.bought()
		sfx("DoorSlam", npc.part.Position, 0.4, 1.6)
	end
end

function VillageService.buyAmmo(player)
	if not running then
		return
	end
	local npc = npcs.Blacksmith
	local hrp = Util.hrp(player)
	if not npc or not hrp or (hrp.Position - npc.part.Position).Magnitude > 22 then
		return
	end
	local ok, msg = S.WeaponService.buyAmmo(player)
	toPlayer(player, msg, ok)
	if ok then
		remote():FireClient(player, "Bought", "Ammo")
		sfx("DoorSlam", npc.part.Position, 0.3, 2)
	end
end

local function toggleReady(player)
	if not running then
		return
	end
	if readyVotes[player] then
		readyVotes[player] = nil
		S.Remotes.get("Notify"):FireAllClients(player.DisplayName .. " is not ready yet.", "info")
	else
		readyVotes[player] = true
		S.Remotes.get("Notify"):FireAllClients(player.DisplayName .. " is ready to ride out.", "good")
	end
end

---------------------------------------------------------------- build and tear down

local function build()
	center = S.MapBuilder.camps[0].center
	folder = Instance.new("Folder")
	folder.Name = "Village"
	folder.Parent = Workspace
	nodes, npcs, prompts, readyVotes, ambushedSites = {}, {}, {}, {}, {}

	-- the wagon waits at the north edge, on the road to Camp One
	local wagonPos = ground(center + Vector3.new(8, 0, 40))
	local _, bed = buildWagon(wagonPos, math.rad(8))
	table.insert(prompts, prompt(bed, "Load supplies", "Supply wagon", Enum.KeyCode.E, 0, 14, VillageService.deposit))
	table.insert(prompts, prompt(bed, "Ride out (ready)", "Supply wagon", Enum.KeyCode.F, 0.6, 14, toggleReady))
	target(folder, "wagon", wagonPos, 11)

	buildNPC("Dorj", center + Vector3.new(16, 0, -24), center)
	-- blacksmith stall, east side of the village
	local sp = ground(center + Vector3.new(50, 0, -6))
	local stall = meshProp("Forge", sp, math.atan2(sp.X - center.X, sp.Z - center.Z), 1.15, Vector3.new(8, 4, 5), Vector3.new(0, -2.4, 0))
	if stall then
		stall.Name = "Forge"
		stall.Parent = folder
		local glow = mk(folder, { Name = "ForgeGlow", Size = Vector3.new(0.4, 0.4, 0.4), CFrame = CFrame.new(sp + Vector3.new(0, 3.6, 0)), Transparency = 1, CanCollide = false, CanQuery = false })
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 140, 70)
		light.Range = 20
		light.Brightness = 1.6
		light.Parent = glow
		local sparks = Instance.new("Fire")
		sparks.Size = 2
		sparks.Heat = 4
		sparks.Parent = glow
		local toC = Util.flat(center - sp).Unit
		buildNPC("Blacksmith", sp + toC * 6, center)
	end
	if not stall then
		mk(folder, { Size = Vector3.new(8, 0.5, 4), CFrame = CFrame.new(sp + Vector3.new(0, 3.2, 0)), Color = WOOD, Material = Enum.Material.WoodPlanks })
		for _, sx in ipairs({ -3.6, 3.6 }) do
			mk(folder, { Size = Vector3.new(0.5, 6.4, 0.5), CFrame = CFrame.new(sp + Vector3.new(sx, 3.2, -1.7)), Color = WOOD_DARK, Material = Enum.Material.Wood })
		end
		mk(folder, { Size = Vector3.new(9, 0.3, 5), CFrame = CFrame.new(sp + Vector3.new(0, 6.5, -0.5)) * CFrame.Angles(0.15, 0, 0), Color = FELT_RED, Material = Enum.Material.Fabric })
		mk(folder, { Size = Vector3.new(2.4, 1.6, 1.4), CFrame = CFrame.new(sp + Vector3.new(-5.5, 0.8, 1)), Color = IRON, Material = Enum.Material.Metal })
		local forge = mk(folder, { Size = Vector3.new(3, 2.6, 2.6), CFrame = CFrame.new(sp + Vector3.new(6, 1.3, 0.5)), Color = Color3.fromRGB(96, 94, 96), Material = Enum.Material.Cobblestone })
		local coal = mk(folder, { Size = Vector3.new(2.2, 0.3, 1.8), CFrame = CFrame.new(sp + Vector3.new(6, 2.7, 0.5)), Color = Color3.fromRGB(255, 110, 40), Material = Enum.Material.Neon })
		local fire = Instance.new("Fire")
		fire.Size = 4
		fire.Parent = coal
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 140, 70)
		light.Range = 18
		light.Parent = coal
		for i = 0, 4 do
			mk(folder, { Size = Vector3.new(0.18, 2.6, 0.18), CFrame = CFrame.new(sp + Vector3.new(-3 + i * 1.5, 4.7, -1.2)) * CFrame.Angles(0, 0, 0.1 * (i - 2)), Color = (i % 2 == 0) and IRON or WOOD, Material = (i % 2 == 0) and Enum.Material.Metal or Enum.Material.Wood })
		end
		buildNPC("Blacksmith", sp + Vector3.new(0, 0, 3.4), center)
	end
	-- Lama's shrine, west side
	local lp = ground(center + Vector3.new(-50, 0, 20))
	for i = 1, 3 do
		mk(folder, { Size = Vector3.new(0.12, 5, 0.9), CFrame = CFrame.new(lp + Vector3.new(math.cos(i * 2.1) * 4, 4, math.sin(i * 2.1) * 4)) * CFrame.Angles(0.1, i, 0.1), Color = Color3.fromRGB(226, 232, 244), Material = Enum.Material.Fabric, CanCollide = false })
	end
	local ovoo = meshProp("Ovoo", lp, 0, 1, Vector3.new(4, 5, 4))
	if ovoo then
		ovoo.Name = "Shrine"
		ovoo.Parent = folder
	else
		for i = 1, 9 do
			mk(folder, { Size = Vector3.new(3.4 - i * 0.28, 0.8, 3.4 - i * 0.28), CFrame = CFrame.new(lp + Vector3.new(0, i * 0.4, 0)) * CFrame.Angles(0, i, 0), Color = STONE, Material = Enum.Material.Slate })
		end
	end
	buildNPC("Lama", lp + Util.flat(center - lp).Unit * 6, center)

	placeNodes()
	buildSites()
	buildTrail()
end

local function cleanup()
	if folder then
		folder:Destroy()
	end
	folder = nil
	nodes, npcs, prompts = {}, {}, {}
	readyVotes = {}
	trail = {}
end

---------------------------------------------------------------- the phase

local HOWLS = {
	{ 0.30, "Far off, a howl. The village dogs go quiet." },
	{ 0.55, "Something moves out beyond the last fire." },
	{ 0.80, "The light is going. Whatever is out there is closer now." },
}

local function encounters(p, now)
	-- gradual danger: nothing early, then lone stalkers, then pairs that hunt
	if p < 0.18 or now < nextEncounter then
		return
	end
	local alive = S.MonsterService.aliveCount()
	local cap = math.floor(p * 3) + (p > 0.6 and 1 or 0)
	cap = math.max(1, math.floor(cap * math.min(S.MonsterService.countScale(), 2)))
	if alive >= cap then
		return
	end
	nextEncounter = now + (62 - p * 36)
	local count = p > 0.5 and 2 or 1
	local a = rng:NextNumber() * math.pi * 2
	for i = 1, math.max(1, math.floor(count * (S.MonsterService.countScale() > 1.5 and 1.5 or 1) + 0.5)) do
		local pos = center + Vector3.new(math.cos(a + i * 0.4) * (128 + rng:NextNumber() * 14), 0, math.sin(a + i * 0.4) * (128 + rng:NextNumber() * 14))
		S.MonsterService.spawn("Stalker", pos, { face = center, hunt = p > 0.5 })
	end
end

local function safeZone(now)
	for _, m in ipairs(S.MonsterService.list()) do
		if m.alive and Util.flatDist(m.pos, center) < 32 then
			S.MonsterService.kill(m, nil)
			if now - lastDogs > 25 then
				lastDogs = now
				S.Remotes.get("Notify"):FireAllClients("The village dogs drive the creature off.", "info")
			end
		end
	end
end

-- The death worm sleeps under the open sand around the village. The first time someone wanders out
-- past the village stones (or, failing that, a few minutes in) it rears up out of the dunes in front
-- of them, roars and dives. From then on it hunts the outskirts: running, or a rattling pack, out on
-- the sand calls it. The village stones themselves are safe.
local function wormReveal(elapsed, p)
	if wormShown or elapsed < 40 then
		return
	end
	local who, best
	for _, pl in ipairs(S.PlayerService.activePlayers()) do
		local hrp = Util.hrp(pl)
		if hrp then
			local d = Util.flatDist(hrp.Position, center)
			if d > Config.Map.VillageRadius + 14 and (not best or d > best) then
				who, best = hrp, d
			end
		end
	end
	local at, face
	if who then
		local out = Util.flat(who.Position - center).Unit
		local side = Vector3.new(-out.Z, 0, out.X) * rng:NextNumber(-18, 18)
		at = who.Position + out * 58 + side
		face = -out
	elseif p >= 0.25 then
		-- nobody has gone out yet: it shows itself beyond the north edge, where the road leaves
		at = center + Vector3.new(rng:NextNumber(-30, 30), 0, Config.Map.VillageRadius + 70)
		face = Vector3.new(0, 0, -1)
	else
		return
	end
	if not S.WormAI.reveal(at, face) then
		return
	end
	wormShown = true
	S.Remotes.get("Notify"):FireAllClients("OLGOI-KHORKHOI! The death worm rises out of the dunes.", "danger")
	S.QuestService.unlockBestiary("Worm")
	task.delay(4, function()
		if running then
			S.QuestService.addClue("worm")
			S.Remotes.get("Notify"):FireAllClients("It hears footsteps on the sand. Walk, don't run. Rock and the village stones are safe. If the sand churns in a ring under you, get out of the ring!", "warn")
		end
	end)
end

-- Blocks until the caravan has voted (or run out of time) and counted down. Returns true when departing.
function VillageService.run()
	token = token + 1
	local my = token
	running = true
	build()
	S.QuestService.begin()
	wormShown = false
	S.WormAI.beginDay(center, Config.Map.VillageRadius + 6)
	local total = Config.Chapter1.PrepSeconds
	local t0 = os.clock()
	local howled = {}
	local lastLook = -10
	nextEncounter = 40
	S.State:SetAttribute("PrepTotal", total)
	S.State:SetAttribute("PrepCountdown", 0)
	while my == token do
		task.wait(0.5)
		if my ~= token then
			return false
		end
		local now = os.clock()
		local elapsed = now - t0
		local left = math.max(0, total - elapsed)
		local p = math.clamp(elapsed / total, 0, 1)
		S.State:SetAttribute("PrepLeft", math.ceil(left))
		-- ready count
		local players, ready = 0, 0
		for _, pl in ipairs(Players:GetPlayers()) do
			players = players + 1
			if readyVotes[pl] then
				ready = ready + 1
			end
		end
		S.State:SetAttribute("PrepReady", ready)
		S.State:SetAttribute("PrepPlayers", players)
		if elapsed - lastLook > 8 then
			lastLook = elapsed
			S.GameManager.prepLook(p, 9)
		end
		for i, h in ipairs(HOWLS) do
			if p >= h[1] and not howled[i] then
				howled[i] = true
				S.Remotes.get("Notify"):FireAllClients(h[2], "warn")
			end
		end
		encounters(p, elapsed)
		safeZone(elapsed)
		wormReveal(elapsed, p)
		if players == 0 then
			return false
		end
		if left <= 0 or ready >= players then
			-- countdown, cancelled if someone changes their mind
			local cancelled = false
			for i = Config.Chapter1.DepartCountdown, 1, -1 do
				S.State:SetAttribute("PrepCountdown", i)
				task.wait(1)
				if my ~= token then
					return false
				end
				local still = 0
				for _, pl in ipairs(Players:GetPlayers()) do
					if readyVotes[pl] then
						still = still + 1
					end
				end
				if left > 0 and still < #Players:GetPlayers() then
					cancelled = true
					break
				end
			end
			S.State:SetAttribute("PrepCountdown", 0)
			if not cancelled then
				break
			end
		end
	end
	if my ~= token then
		return false
	end
	S.QuestService.departed()
	S.QuestService.finish()
	S.MonsterService.clearAll()
	S.WormAI.stop()
	running = false
	S.Remotes.get("Story"):FireAllClients("Cards", Story.Depart.title, Story.Depart.lines, "depart")
	cleanup()
	return true
end

function VillageService.abort()
	token = token + 1
	running = false
	S.WormAI.stop()
	S.State:SetAttribute("PrepCountdown", 0)
	S.QuestService.finish()
	cleanup()
end

function VillageService.isRunning()
	return running
end

function VillageService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	Story = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Story"))
end

function VillageService.start()
	remote().OnServerEvent:Connect(function(player, action, a, b)
		if action == "Buy" then
			VillageService.buy(player, a)
		elseif action == "BuyAmmo" then
			VillageService.buyAmmo(player)
		elseif action == "Ask" then
			VillageService.ask(player, a, b)
		elseif action == "Deduce" then
			VillageService.deduce(player, a, b)
		elseif action == "Ready" then
			toggleReady(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		readyVotes[p] = nil
	end)
end

return VillageService
