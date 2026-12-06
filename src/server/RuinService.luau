-- Haunted ruins: each night's camp is an abandoned place to explore.
-- Night 1: the Old Caravanserai, a walled travellers' inn. The courtyard holds the
-- fire pit, the ger site and the shagai mat; around it are nine pitch-dark rooms.
-- Each night some rooms hide firewood (you need it to keep the fire alive until
-- dawn) and a journal page. Taking from the dark can wake what sleeps there.
--
-- The whole floor is stone, so the worm can't strike inside: in here the danger is
-- the dark, the spirits drawn to your lantern, and whatever walks the corridors.
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local RuinService = {}

local S, Config, Util
local rng = Random.new()
local ruins = {} -- [campIndex] = { model, rooms = { {id, cf, size} }, center }
local loot = {}

local STONE = Color3.fromRGB(184, 158, 122)
local DARK_STONE = Color3.fromRGB(120, 102, 80)
local WOOD = Color3.fromRGB(84, 58, 38)

local O, I, H, T = 46, 30, 14, 2 -- outer half, inner half (courtyard), wall height, thickness
local DOOR_W, DOOR_H = 6, 9

local function solidFolder()
	local f = Workspace:FindFirstChild("MapSolid")
	if not f then
		f = Instance.new("Folder")
		f.Name = "MapSolid"
		f.Parent = Workspace
	end
	return f
end

local function block(parent, name, cf, size, color, material, props)
	local p = Util.part({
		Name = name,
		CFrame = cf,
		Size = size,
		Color = color or STONE,
		Material = material or Enum.Material.Sandstone,
		CanCollide = true,
		Parent = parent,
	})
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	return p
end

-- A straight wall from a to b (along X or Z), with door gaps { {center, width}, ... }
local function wall(parent, base, axis, fixed, from, to, gaps, height)
	height = height or H
	table.sort(gaps, function(a, b)
		return a[1] < b[1]
	end)
	local cursor = from
	local function seg(a, b, y0, y1)
		if b - a < 0.05 then
			return
		end
		local mid, len = (a + b) / 2, b - a
		local cf, size
		if axis == "x" then
			cf = CFrame.new(base + Vector3.new(mid, (y0 + y1) / 2, fixed))
			size = Vector3.new(len, y1 - y0, T)
		else
			cf = CFrame.new(base + Vector3.new(fixed, (y0 + y1) / 2, mid))
			size = Vector3.new(T, y1 - y0, len)
		end
		block(parent, "Wall", cf, size)
	end
	for _, g in ipairs(gaps) do
		local a, b = g[1] - g[2] / 2, g[1] + g[2] / 2
		seg(cursor, a, 0, height)
		seg(a, b, DOOR_H, height) -- lintel above the doorway
		cursor = b
	end
	seg(cursor, to, 0, height)
end

---------------------------------------------------------------- room dressing

local function dressRoom(parent, room, seed)
	local r = Random.new(seed)
	local cf, size = room.cf, room.size
	local function spot(margin)
		return cf * CFrame.new(r:NextNumber(-size.X / 2 + margin, size.X / 2 - margin), 0, r:NextNumber(-size.Z / 2 + margin, size.Z / 2 - margin))
	end
	-- crates against the walls
	for _ = 1, r:NextInteger(2, 4) do
		local s = r:NextNumber(2, 3.4)
		local c = spot(3)
		block(parent, "Crate", c * CFrame.new(0, s / 2, 0) * CFrame.Angles(0, r:NextNumber(0, 1.5), 0), Vector3.new(s, s, s), WOOD, Enum.Material.WoodPlanks)
	end
	-- clay pots, some broken
	for _ = 1, r:NextInteger(2, 5) do
		local h = r:NextNumber(1.2, 2.4)
		local pot = block(parent, "Pot", spot(2) * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(h, h * 0.8, h * 0.8), Color3.fromRGB(150, 86, 52), Enum.Material.Slate, { Shape = Enum.PartType.Cylinder, CanCollide = false })
		if r:NextNumber() < 0.4 then
			pot.CFrame = pot.CFrame * CFrame.Angles(0, 0, 1.2) - Vector3.new(0, h * 0.3, 0)
		end
	end
	-- a sleeping mat and a torn hanging cloth
	block(parent, "Mat", spot(3) * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, r:NextNumber(0, 3), 0), Vector3.new(3, 0.2, 6), Color3.fromRGB(120, 40, 36), Enum.Material.Fabric, { CanCollide = false })
	block(parent, "Cloth", spot(2) * CFrame.new(0, 6, 0) * CFrame.Angles(0.1, r:NextNumber(0, 3), 0), Vector3.new(4, 5, 0.1), Color3.fromRGB(70, 60, 54), Enum.Material.Fabric, { CanCollide = false, Transparency = 0.15 })
	-- old bones
	if r:NextNumber() < 0.5 then
		local b = spot(3)
		for k = 1, 5 do
			block(parent, "Bone", b * CFrame.new(r:NextNumber(-1.5, 1.5), 0.15, r:NextNumber(-1.5, 1.5)) * CFrame.Angles(0, r:NextNumber(0, 3), 0), Vector3.new(0.3, 0.3, r:NextNumber(0.8, 1.8)), Color3.fromRGB(214, 204, 182), Enum.Material.SmoothPlastic, { CanCollide = false })
		end
		block(parent, "Skull", b * CFrame.new(0, 0.5, 0), Vector3.new(1, 1, 1), Color3.fromRGB(214, 204, 182), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Ball, CanCollide = false })
	end
	-- a guttering candle in some rooms (barely lights anything)
	if r:NextNumber() < 0.35 then
		local cpos = spot(2)
		local candle = block(parent, "Candle", cpos * CFrame.new(0, 0.4, 0), Vector3.new(0.3, 0.8, 0.3), Color3.fromRGB(230, 220, 190), Enum.Material.SmoothPlastic, { CanCollide = false })
		local flame = block(parent, "Flame", cpos * CFrame.new(0, 0.95, 0), Vector3.new(0.18, 0.3, 0.18), Color3.fromRGB(255, 170, 80), Enum.Material.Neon, { CanCollide = false })
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 150, 70)
		pl.Range = 9
		pl.Brightness = 0.9
		pl.Parent = flame
		CollectionService:AddTag(flame, "RuinCandle")
	end
end

---------------------------------------------------------------- the caravanserai

local function buildCaravanserai(camp)
	local model = Instance.new("Model")
	model.Name = "Ruin"
	local c = camp.center
	local base = Vector3.new(c.X, c.Y - 0.05, c.Z)
	local solid = solidFolder()

	-- stone floor under everything (worm-proof)
	block(solid, "RuinFloor", CFrame.new(base + Vector3.new(0, -1.5, 0)), Vector3.new(O * 2 + 2, 3, O * 2 + 2), Color3.fromRGB(150, 132, 108), Enum.Material.Cobblestone)

	-- outer walls; the gate is in the south (the way you arrive)
	wall(model, base, "x", O, -O, O, {})
	wall(model, base, "x", -O, -O, O, { { 0, 10 } })
	wall(model, base, "z", O, -O, O, {})
	wall(model, base, "z", -O, -O, O, {})
	-- inner courtyard walls with a doorway into every room
	wall(model, base, "x", I, -I, I, { { -22, DOOR_W }, { 0, DOOR_W }, { 22, DOOR_W } })
	wall(model, base, "x", -I, -I, I, { { 0, 10 }, { -18, DOOR_W }, { 18, DOOR_W } })
	wall(model, base, "z", I, -I, I, { { -15, DOOR_W }, { 15, DOOR_W } })
	wall(model, base, "z", -I, -I, I, { { -15, DOOR_W }, { 15, DOOR_W } })
	-- dividers between rooms
	local third = O / 3
	wall(model, base, "z", -third, I, O, {})
	wall(model, base, "z", third, I, O, {})
	wall(model, base, "x", I, I, O, {})
	wall(model, base, "x", I, -O, -I, {})
	wall(model, base, "x", 0, I, O, {})
	wall(model, base, "x", 0, -O, -I, {})
	wall(model, base, "x", -I, I, O, {})
	wall(model, base, "x", -I, -O, -I, {})
	wall(model, base, "z", -5, -O, -I, {})
	wall(model, base, "z", 5, -O, -I, {})

	-- rooms: centre and size (local to base)
	local defs = {
		{ "North-west hall", Vector3.new(-(O + third) / 2, 0, (I + O) / 2), Vector3.new(O - third, 0, O - I) },
		{ "North hall", Vector3.new(0, 0, (I + O) / 2), Vector3.new(third * 2, 0, O - I) },
		{ "North-east hall", Vector3.new((O + third) / 2, 0, (I + O) / 2), Vector3.new(O - third, 0, O - I) },
		{ "East storeroom", Vector3.new((I + O) / 2, 0, I / 2), Vector3.new(O - I, 0, I) },
		{ "East stable", Vector3.new((I + O) / 2, 0, -I / 2), Vector3.new(O - I, 0, I) },
		{ "West storeroom", Vector3.new(-(I + O) / 2, 0, I / 2), Vector3.new(O - I, 0, I) },
		{ "West stable", Vector3.new(-(I + O) / 2, 0, -I / 2), Vector3.new(O - I, 0, I) },
		{ "South-west cell", Vector3.new(-(O + 5) / 2, 0, -(I + O) / 2), Vector3.new(O - 5, 0, O - I) },
		{ "South-east cell", Vector3.new((O + 5) / 2, 0, -(I + O) / 2), Vector3.new(O - 5, 0, O - I) },
	}
	local rooms = {}
	local roomFolder = Instance.new("Folder")
	roomFolder.Name = "Rooms"
	roomFolder.Parent = model
	for i, d in ipairs(defs) do
		local room = { id = i, name = d[1], cf = CFrame.new(base + d[2]), size = d[3] }
		table.insert(rooms, room)
		-- roof: mostly whole, sometimes broken so a shaft of moonlight falls in
		local broken = (i % 3 == 0)
		local roofSize = Vector3.new(d[3].X + T, 1, d[3].Z + T)
		if broken then
			local half = Vector3.new(roofSize.X, 1, roofSize.Z * 0.55)
			block(model, "Roof", room.cf * CFrame.new(0, H + 0.5, roofSize.Z * 0.225), half, WOOD, Enum.Material.WoodPlanks)
			block(model, "RoofBeam", room.cf * CFrame.new(0, H + 0.2, -roofSize.Z * 0.3) * CFrame.Angles(0, 0, 0.3), Vector3.new(roofSize.X, 0.6, 0.6), WOOD, Enum.Material.Wood)
		else
			block(model, "Roof", room.cf * CFrame.new(0, H + 0.5, 0), roofSize, WOOD, Enum.Material.WoodPlanks)
		end
		-- room zone the clients use to know which room they're in
		local zone = Util.part({
			Name = "RoomZone",
			CFrame = room.cf * CFrame.new(0, H / 2, 0),
			Size = Vector3.new(d[3].X, H, d[3].Z),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = roomFolder,
		})
		zone:SetAttribute("RoomName", d[1])
		CollectionService:AddTag(zone, "RuinRoom")
		dressRoom(model, room, 1000 + i * 77)
	end
	-- gate passage roof (a dark tunnel into the courtyard) and the broken gate doors
	block(model, "Roof", CFrame.new(base + Vector3.new(0, H + 0.5, -(I + O) / 2)), Vector3.new(12, 1, O - I + T), WOOD, Enum.Material.WoodPlanks)
	for side = -1, 1, 2 do
		block(model, "GateDoor", CFrame.new(base + Vector3.new(side * 6.5, 5, -O - 3)) * CFrame.Angles(0, side * 1.1, 0), Vector3.new(5, 10, 0.6), Color3.fromRGB(70, 44, 28), Enum.Material.WoodPlanks)
	end
	-- crumbling: a few fallen stones in the courtyard and at the walls
	local r = Random.new(42)
	for _ = 1, 14 do
		local s = r:NextNumber(1.2, 3)
		local edge = r:NextNumber() < 0.5 and I - 2 or O + 2
		local a = r:NextNumber(0, math.pi * 2)
		local p = base + Vector3.new(math.cos(a) * edge, s / 2 - 0.4, math.sin(a) * edge)
		block(model, "Rubble", CFrame.new(p) * CFrame.Angles(r:NextNumber(0, 1), r:NextNumber(0, 3), 0), Vector3.new(s, s * 0.7, s), DARK_STONE, Enum.Material.Sandstone)
	end
	-- a name over the gate
	local sign = block(model, "Sign", CFrame.new(base + Vector3.new(0, H + 2.2, -O - 1.4)), Vector3.new(14, 2.6, 0.4), WOOD, Enum.Material.Wood)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(700, 130)
	gui.LightInfluence = 0.6
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Merriweather
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(230, 200, 150)
	label.Text = "OLD CARAVANSERAI"
	label.Parent = gui
	-- the sign is on the outside face (toward -Z)
	sign.CFrame = sign.CFrame * CFrame.Angles(0, math.pi, 0)

	model.Parent = camp.folder
	return { model = model, rooms = rooms, center = c, base = base }
end

---------------------------------------------------------------- loot per night

local function clearLoot()
	for _, l in ipairs(loot) do
		if l.model then
			l.model:Destroy()
		end
	end
	loot = {}
end

local function randomSpot(room, margin)
	local cf, size = room.cf, room.size
	return (cf * CFrame.new(rng:NextNumber(-size.X / 2 + margin, size.X / 2 - margin), 0, rng:NextNumber(-size.Z / 2 + margin, size.Z / 2 - margin))).Position
end

local function placeFirewood(ruin, room)
	local at = randomSpot(room, 3)
	local m = Instance.new("Model")
	m.Name = "FirewoodBundle"
	for k = 1, 4 do
		block(m, "Log", CFrame.new(at + Vector3.new(0, 0.4 + (k > 2 and 0.6 or 0), (k % 2) * 0.7 - 0.35)) * CFrame.Angles(0, 0.3 * k, math.pi / 2), Vector3.new(3, 0.6, 0.6), Color3.fromRGB(110, 76, 46), Enum.Material.Wood, { Shape = Enum.PartType.Cylinder, CanCollide = false })
	end
	local rope = block(m, "Rope", CFrame.new(at + Vector3.new(0, 0.8, 0)), Vector3.new(0.3, 1.4, 1.6), Color3.fromRGB(170, 140, 90), Enum.Material.Fabric, { CanCollide = false })
	local entry = { model = m, room = room }
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take firewood"
	prompt.ObjectText = "+1 firewood"
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = rope
	prompt.Triggered:Connect(function(player)
		if entry.taken or not S.PlayerService.isActive(player) then
			return
		end
		entry.taken = true
		m:Destroy()
		S.FireService.pack = S.FireService.pack + 1
		S.FireService.updateFirewood()
		S.State:SetAttribute("RuinFound", (S.State:GetAttribute("RuinFound") or 0) + 1)
		S.Remotes.get("Notify"):FireAllClients(player.DisplayName .. " found firewood in the " .. string.lower(room.name) .. ".", "good")
		-- something was sleeping in the woodpile
		if rng:NextNumber() < 0.35 then
			task.delay(1.5, function()
				local door = room.cf.Position
				if S.ChotgorAI.spawnAt(door + Vector3.new(0, 0, 0)) then
					S.Remotes.get("Notify"):FireAllClients("Something was sleeping in the woodpile...", "danger")
				end
			end)
		end
	end)
	m.Parent = ruin.model
	table.insert(loot, entry)
end

local PAGES = {
	"Scratched into the wall: \"We barred the gate. It did not matter. The cold came in through the roof.\"",
	"A trader's note: \"Never carry a lit lamp into the storerooms. Something there loves the light.\"",
	"A child's drawing: a camel, a fire, and a tall thin shape standing just outside the light.",
}

local function placePage(ruin, room, text)
	local at = randomSpot(room, 3)
	local m = Instance.new("Model")
	m.Name = "JournalPage"
	local paper = block(m, "Paper", CFrame.new(at + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Vector3.new(1.2, 0.06, 1.6), Color3.fromRGB(232, 222, 192), Enum.Material.SmoothPlastic, { CanCollide = false })
	local glow = Instance.new("PointLight")
	glow.Range = 4
	glow.Brightness = 0.35
	glow.Color = Color3.fromRGB(255, 230, 180)
	glow.Parent = paper
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Read"
	prompt.ObjectText = "Torn page"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = paper
	prompt.Triggered:Connect(function(player)
		S.Remotes.get("Notify"):FireClient(player, text, "lore")
	end)
	m.Parent = ruin.model
	table.insert(loot, { model = m, room = room })
end

---------------------------------------------------------------- public

function RuinService.hasRuin(campIndex)
	return ruins[campIndex] ~= nil
end

function RuinService.begin(night)
	clearLoot()
	local ruin = ruins[night]
	if not ruin then
		S.State:SetAttribute("RuinTotal", 0)
		S.State:SetAttribute("RuinFound", 0)
		return
	end
	-- shuffle rooms; firewood in three, a page in a fourth
	local order = {}
	for i = 1, #ruin.rooms do
		order[i] = ruin.rooms[i]
	end
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	local total = 3
	for k = 1, total do
		placeFirewood(ruin, order[k])
	end
	placePage(ruin, order[total + 1], PAGES[rng:NextInteger(1, #PAGES)])
	S.State:SetAttribute("RuinTotal", total)
	S.State:SetAttribute("RuinFound", 0)
end

function RuinService.stop()
	clearLoot()
end

function RuinService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	-- Camp One is the waystation fort now (BaseService builds it). The old caravanserai stood on the
	-- same ground, so it is no longer built; this service stays for any camp that gets a ruin later.
	local _ = buildCaravanserai
	S.State:SetAttribute("RuinTotal", 0)
	S.State:SetAttribute("RuinFound", 0)
end

return RuinService
