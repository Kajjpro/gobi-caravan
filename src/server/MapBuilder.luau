-- Builds the whole map in code: desert, rocks, camps, monastery.
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local MapBuilder = {}

local S, Config, Util
local terrain = Workspace.Terrain
local rng

local SAND = Color3.fromRGB(196, 160, 112)
local FELT = Color3.fromRGB(236, 230, 216)
local ORANGE = Color3.fromRGB(200, 90, 40)
local STONE = Color3.fromRGB(110, 106, 100)

-- Camp centers (Y comes from the ground later)
local CAMP_XZ = {
	[0] = Vector2.new(0, 0),
	[1] = Vector2.new(-20, 420),
	[2] = Vector2.new(30, 840),
	[3] = Vector2.new(0, 1260), -- White Monastery
}

MapBuilder.camps = {}
MapBuilder.saxauls = {}
MapBuilder.notes = {}
MapBuilder.folder = nil

local function v3(xz, y)
	return Vector3.new(xz.X, y or 0, xz.Y)
end

-- Point on the route between two camps (t = 0..1)
function MapBuilder.routePoint(fromIndex, t)
	local a = CAMP_XZ[fromIndex]
	local b = CAMP_XZ[fromIndex + 1]
	local p = a:Lerp(b, t)
	-- slightly curved path
	local bend = math.sin(t * math.pi) * (fromIndex % 2 == 0 and 25 or -25)
	return Vector2.new(p.X + bend, p.Y)
end

local function campRadius(i)
	if i == 3 then
		return 55
	elseif i == 1 then
		return Config.Map.FortCampRadius
	elseif i == 0 then
		return Config.Map.VillageRadius
	end
	return Config.Map.CampRadius
end

local function nearCamp(x, z, extra)
	for i, c in pairs(CAMP_XZ) do
		local r = campRadius(i)
		if (Vector2.new(x, z) - c).Magnitude < r + extra then
			return true
		end
	end
	return false
end

-- The desert carries on to the horizon. Plain parts stop drawing ~1500 studs out (the sky then shows
-- under the world's edge), but terrain draws far further, so the outer desert is terrain too: a thin
-- sand sheet in chunks, then slow rolling dunes, all far enough out that nobody walks there.
function MapBuilder.buildHorizon(half, zMin, zMax)
	local REACH, CHUNK = 2600, 1024
	local cx, cz = 0, (zMin + zMax) / 2
	local x0, x1 = cx - REACH, cx + REACH
	local z0, z1 = cz - REACH - (zMax - zMin) / 2, cz + REACH + (zMax - zMin) / 2
	local function inside(x, z, pad)
		return x > -half - pad and x < half + pad and z > zMin - pad and z < zMax + pad
	end
	local x = x0
	while x < x1 do
		local z = z0
		while z < z1 do
			local w, d = math.min(CHUNK, x1 - x), math.min(CHUNK, z1 - z)
			local mx, mz = x + w / 2, z + d / 2
			-- chunks overlapping the playable strip are skipped where they would cover it entirely
			if not (inside(x, z, 0) and inside(x + w, z + d, 0)) then
				terrain:FillBlock(CFrame.new(mx, -4, mz), Vector3.new(w, 8, d), Enum.Material.Sand)
			end
			z = z + d
		end
		x = x + CHUNK
		task.wait()
	end
	-- rolling dunes, larger the further out they sit, so the skyline is never a flat ruler line
	local drng = Random.new(77)
	for i = 1, 90 do
		local ang = drng:NextNumber(0, math.pi * 2)
		local dist = drng:NextNumber(420, REACH - 200)
		local px, pz = cx + math.cos(ang) * dist, cz + math.sin(ang) * dist * 1.25
		if not inside(px, pz, 120) then
			local r = 30 + dist / REACH * drng:NextNumber(40, 110)
			terrain:FillBall(Vector3.new(px, -r * 0.62, pz), r, Enum.Material.Sand)
		end
		if i % 20 == 0 then
			task.wait()
		end
	end
end

local function buildTerrain()
	local half = Config.Map.HalfWidth + 40
	-- base sand layer: top surface at Y = 0
	terrain:FillBlock(CFrame.new(0, -12, 630), Vector3.new(half * 2, 24, 1620), Enum.Material.Sand)
	MapBuilder.buildHorizon(half, -180, 1440)

	-- dunes
	for _ = 1, 110 do
		local r = rng:NextNumber(14, 38)
		local x = rng:NextNumber(-half, half)
		local z = rng:NextNumber(-140, 1400)
		-- no dunes in the route corridor (keeps safe rocks visible)
		local seg = math.clamp(math.floor(z / 420), 0, 2)
		local route = MapBuilder.routePoint(seg, (z - seg * 420) / 420)
		local nearRoute = math.abs(x - route.X) < 60 + r
		if not nearCamp(x, z, r + 10) and not nearRoute then
			terrain:FillBall(Vector3.new(x, -r * 0.6, z), r, Enum.Material.Sand)
		end
	end

	-- rock islands (safe from the worm)
	for seg = 0, 2 do
		local stepMin, stepMax, rMin, rMax = 30, 55, 5, 11
		if seg == 1 then
			stepMin, stepMax, rMin, rMax = 22, 38, 7, 16 -- Stone Valley
		elseif seg == 2 then
			stepMin, stepMax, rMin, rMax = 45, 70, 5, 9 -- hardest stretch
		end
		local t = 45
		while t < 380 do
			local p = MapBuilder.routePoint(seg, t / 420)
			local off = rng:NextNumber(-38, 38)
			local r = rng:NextNumber(rMin, rMax)
			terrain:FillCylinder(CFrame.new(p.X + off, -0.5, p.Y), 5, r, Enum.Material.Rock)
			t = t + rng:NextNumber(stepMin, stepMax)
		end
		-- random rocks away from the route
		for _ = 1, 10 do
			local p = MapBuilder.routePoint(seg, rng:NextNumber(0.1, 0.9))
			local off = rng:NextNumber(60, 180) * (rng:NextNumber() < 0.5 and -1 or 1)
			terrain:FillCylinder(CFrame.new(p.X + off, -0.5, p.Y), 5, rng:NextNumber(6, 14), Enum.Material.Rock)
		end
	end

	-- camp plateaus (slate)
	for i = 0, 2 do
		terrain:FillCylinder(CFrame.new(CAMP_XZ[i].X, -2.5, CAMP_XZ[i].Y), 8, campRadius(i), Enum.Material.Ground)
	end
	-- monastery plateau
	terrain:FillCylinder(CFrame.new(CAMP_XZ[3].X, -2.5, CAMP_XZ[3].Y), 8, 55, Enum.Material.Basalt)
end

local function buildBounds(parent)
	local h = Config.Map.HalfWidth
	local defs = {
		{ Vector3.new(-h, 30, 630), Vector3.new(4, 80, 1700) },
		{ Vector3.new(h, 30, 630), Vector3.new(4, 80, 1700) },
		{ Vector3.new(0, 30, -150), Vector3.new(h * 2, 80, 4) },
		{ Vector3.new(0, 30, 1410), Vector3.new(h * 2, 80, 4) },
	}
	for _, d in ipairs(defs) do
		Util.part({
			Name = "Boundary",
			Position = d[1],
			Size = d[2],
			Transparency = 1,
			CanQuery = false,
			Parent = parent,
		})
	end
end

-- Ger: wall panels, door gap, roof, stove
local function buildGer(center, parent, visible)
	local model = Instance.new("Model")
	model.Name = "Ger"
	local R = 7.5
	local panels = 14
	local doorIndex = 0 -- door faces -Z
	for i = 0, panels - 1 do
		if i ~= doorIndex then
			local a = (i / panels) * math.pi * 2 - math.pi / 2
			local pos = center + Vector3.new(math.cos(a) * R, 2.6, math.sin(a) * R)
			local w = 2 * R * math.tan(math.pi / panels) + 0.2
			Util.part({
				Name = "Wall",
				Size = Vector3.new(w, 5.2, 0.6),
				CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z)),
				Color = FELT,
				Material = Enum.Material.Fabric,
				Parent = model,
			})
		end
	end
	-- door frame
	local da = -math.pi / 2
	local doorPos = center + Vector3.new(math.cos(da) * R, 2.2, math.sin(da) * R)
	Util.part({
		Name = "Door",
		Size = Vector3.new(3.2, 4.4, 0.3),
		CFrame = CFrame.lookAt(doorPos, Vector3.new(center.X, doorPos.Y, center.Z)) * CFrame.new(0, 0, -0.4),
		Color = ORANGE,
		Material = Enum.Material.Wood,
		Transparency = 0.0,
		CanCollide = false,
		Parent = model,
	})
	-- roof
	Util.part({
		Name = "Roof",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.8, R * 2 + 1.5, R * 2 + 1.5),
		CFrame = CFrame.new(center + Vector3.new(0, 5.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = FELT,
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	Util.part({
		Name = "RoofTop",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, R + 2, R + 2),
		CFrame = CFrame.new(center + Vector3.new(0, 6.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = FELT,
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	Util.part({
		Name = "Toono",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 3, 3),
		CFrame = CFrame.new(center + Vector3.new(0, 7.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = ORANGE,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	-- stove
	local stove = Util.part({
		Name = "Stove",
		Size = Vector3.new(2, 1.6, 2),
		Position = center + Vector3.new(0, 0.8, 0),
		Color = Color3.fromRGB(40, 38, 36),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	Util.part({
		Name = "Chimney",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(6, 0.5, 0.5),
		CFrame = CFrame.new(center + Vector3.new(0, 4.6, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(60, 58, 56),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	-- generated ger mesh: hide the part shell (keep its collision), show the mesh
	local mesh = S.Assets.mesh("Ger")
	if mesh then
		for _, p in ipairs(model:GetChildren()) do
			if p:IsA("BasePart") and (p.Name == "Wall" or p.Name == "Roof" or p.Name == "RoofTop" or p.Name == "Toono" or p.Name == "Door") then
				p.Transparency = 1
			end
		end
		local scale = (R * 2 + 1.2) / math.max(mesh.Size.X, mesh.Size.Z)
		mesh.Size = mesh.Size * scale
		mesh.Name = "GerMesh"
		mesh.CanQuery = true -- lets the camera stop at the felt instead of clipping inside
		mesh.CFrame = CFrame.new(center + Vector3.new(0, mesh.Size.Y / 2 - 0.1, 0))
		mesh.Parent = model
	end
	model.Parent = parent
	MapBuilder.setGerVisible(model, visible)
	return model, stove
end

function MapBuilder.setGerVisible(model, visible)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			if p:GetAttribute("BaseTransparency") == nil then
				p:SetAttribute("BaseTransparency", p.Transparency)
				p:SetAttribute("BaseCollide", p.CanCollide)
			end
			p.Transparency = visible and p:GetAttribute("BaseTransparency") or 1
			p.CanCollide = visible and p:GetAttribute("BaseCollide") or false
		end
	end
end

local function buildFirePit(pos, parent)
	local pit = Util.part({
		Name = "FirePit",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 4, 4),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(50, 46, 44),
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	for i = 1, 3 do
		local a = i * 2.1
		Util.part({
			Name = "Log",
			Size = Vector3.new(0.5, 0.5, 3),
			CFrame = CFrame.new(pos + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, a, 0.35),
			Color = Color3.fromRGB(80, 55, 35),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = parent,
		})
	end
	return pit
end

local function buildShagaiMat(pos, parent)
	local mat = Util.part({
		Name = "ShagaiMat",
		Size = Vector3.new(4, 0.2, 3),
		Position = pos + Vector3.new(0, 0.1, 0),
		Color = Color3.fromRGB(150, 30, 40),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = parent,
	})
	for i = 1, 4 do
		Util.part({
			Name = "Bone",
			Size = Vector3.new(0.5, 0.35, 0.4),
			Position = pos + Vector3.new(-1.2 + i * 0.5, 0.35, (i % 2) * 0.4),
			Color = Color3.fromRGB(235, 225, 200),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = parent,
		})
	end
	return mat
end

local function buildOvoo(pos, parent)
	local mesh = S.Assets.mesh("Ovoo")
	if mesh then
		mesh.CFrame = CFrame.new(pos + Vector3.new(0, mesh.Size.Y / 2 - 0.3, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		mesh.Parent = parent
		Util.part({
			Name = "OvooCollider",
			Size = Vector3.new(mesh.Size.X * 0.7, mesh.Size.Y * 0.45, mesh.Size.Z * 0.7),
			Position = pos + Vector3.new(0, mesh.Size.Y * 0.22, 0),
			Transparency = 1,
			Parent = parent,
		})
		return
	end
	local sizes = { 4, 3, 2 }
	local y = pos.Y
	for i, s in ipairs(sizes) do
		Util.part({
			Name = "Ovoo",
			Size = Vector3.new(s, 1.4, s),
			Position = Vector3.new(pos.X, y + 0.7, pos.Z),
			Orientation = Vector3.new(0, i * 25, 0),
			Color = STONE,
			Material = Enum.Material.Slate,
			Parent = parent,
		})
		y = y + 1.4
	end
	Util.part({
		Name = "OvooPole",
		Size = Vector3.new(0.3, 3, 0.3),
		Position = Vector3.new(pos.X, y + 1.5, pos.Z),
		Color = Color3.fromRGB(90, 70, 50),
		Material = Enum.Material.Wood,
		Parent = parent,
	})
	Util.part({
		Name = "Khadag",
		Size = Vector3.new(0.1, 0.4, 2),
		Position = Vector3.new(pos.X, y + 2.6, pos.Z + 1),
		Color = Color3.fromRGB(40, 110, 200),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = parent,
	})
end

local function buildSaxaul(pos, parent)
	local m = Instance.new("Model")
	m.Name = "Saxaul"
	local mesh = S.Assets.mesh("Saxaul")
	if mesh then
		local scale = rng:NextNumber(0.85, 1.25)
		mesh.Size = mesh.Size * scale
		mesh.Name = "Bush"
		mesh.CFrame = CFrame.new(pos + Vector3.new(0, mesh.Size.Y / 2 - 0.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		mesh.Parent = m
		local base = Util.part({
			Name = "Base",
			Size = Vector3.new(1, 2.2, 1),
			Position = pos + Vector3.new(0, 1.1, 0),
			Transparency = 1,
			Parent = m,
		})
		base:SetAttribute("AlwaysHidden", true)
		m.PrimaryPart = base
		m.Parent = parent
		return m
	end
	local base = Util.part({
		Name = "Base",
		Size = Vector3.new(1, 2.2, 1),
		Position = pos + Vector3.new(0, 1.1, 0),
		Color = Color3.fromRGB(95, 75, 50),
		Material = Enum.Material.Wood,
		Parent = m,
	})
	for i = 1, 4 do
		Util.part({
			Name = "Branch",
			Size = Vector3.new(0.35, 2.4, 0.35),
			CFrame = CFrame.new(pos + Vector3.new(0, 2.2, 0)) * CFrame.Angles(0, i * 1.6, 0.6),
			Color = Color3.fromRGB(110, 90, 60),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = m,
		})
	end
	m.PrimaryPart = base
	m.Parent = parent
	return m
end

local function buildNoteStone(pos, parent)
	local stone = Util.part({
		Name = "NoteStone",
		Size = Vector3.new(2.4, 1.2, 1.8),
		Position = pos + Vector3.new(0, 0.6, 0),
		Color = STONE,
		Material = Enum.Material.Slate,
		Parent = parent,
	})
	Util.part({
		Name = "Paper",
		Size = Vector3.new(1.2, 0.05, 1.5),
		Position = pos + Vector3.new(0, 1.25, 0),
		Orientation = Vector3.new(0, 15, 0),
		Color = Color3.fromRGB(230, 220, 190),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Range = 6
	light.Brightness = 0.4
	light.Color = Color3.fromRGB(255, 230, 180)
	light.Parent = stone
	return stone
end

local function buildMonastery(center, parent)
	local m = Instance.new("Model")
	m.Name = "WhiteMonastery"
	local white = Color3.fromRGB(240, 238, 232)
	local half, h, t = 36, 10, 2
	local walls = {
		{ Vector3.new(0, h / 2, half), Vector3.new(half * 2, h, t) }, -- back wall
		{ Vector3.new(-half, h / 2, 0), Vector3.new(t, h, half * 2) },
		{ Vector3.new(half, h / 2, 0), Vector3.new(t, h, half * 2) },
		-- front wall with a gate gap
		{ Vector3.new(-(half + 6) / 2 - 3, h / 2, -half), Vector3.new(half - 6, h, t) },
		{ Vector3.new((half + 6) / 2 + 3, h / 2, -half), Vector3.new(half - 6, h, t) },
	}
	for _, w in ipairs(walls) do
		Util.part({
			Name = "Wall",
			Position = center + w[1],
			Size = w[2],
			Color = white,
			Material = Enum.Material.Plaster,
			Parent = m,
		})
	end
	-- gate lintel
	Util.part({
		Name = "GateTop",
		Position = center + Vector3.new(0, h + 1, -half),
		Size = Vector3.new(16, 2, 3),
		Color = Color3.fromRGB(170, 40, 35),
		Material = Enum.Material.Wood,
		Parent = m,
	})
	-- temple
	Util.part({
		Name = "Temple",
		Position = center + Vector3.new(0, 6, 18),
		Size = Vector3.new(22, 12, 14),
		Color = white,
		Material = Enum.Material.Plaster,
		Parent = m,
	})
	for side = -1, 1, 2 do
		local roof = Instance.new("WedgePart")
		roof.Anchored = true
		roof.Size = Vector3.new(26, 4, 9)
		roof.CFrame = CFrame.new(center + Vector3.new(0, 14, 18 + side * 4.5)) * CFrame.Angles(0, side == 1 and math.pi or 0, 0)
		roof.Color = Color3.fromRGB(170, 40, 35)
		roof.Material = Enum.Material.Wood
		roof.Parent = m
	end
	-- drum altar
	local altar = Util.part({
		Name = "DrumAltar",
		Position = center + Vector3.new(0, 1.5, 6),
		Size = Vector3.new(4, 3, 4),
		Color = Color3.fromRGB(170, 40, 35),
		Material = Enum.Material.Wood,
		Parent = m,
	})
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 200, 120)
	glow.Range = 16
	glow.Brightness = 1
	glow.Parent = altar

	---- the details that make it read as a monastery from far away
	local red = Color3.fromRGB(170, 40, 35)
	local gold = Color3.fromRGB(235, 185, 70)
	local function add(props)
		props.Parent = m
		return Util.part(props)
	end
	-- gold roof ornaments on the temple
	add({ Name = "RoofGold", Position = center + Vector3.new(0, 17.2, 18), Size = Vector3.new(4, 2, 4), Color = gold, Material = Enum.Material.Metal })
	add({ Name = "Spire", Shape = Enum.PartType.Ball, Position = center + Vector3.new(0, 19, 18), Size = Vector3.new(2.6, 2.6, 2.6), Color = gold, Material = Enum.Material.Metal })
	add({ Name = "SpireTip", Position = center + Vector3.new(0, 21, 18), Size = Vector3.new(0.5, 3, 0.5), Color = gold, Material = Enum.Material.Metal })
	for side = -1, 1, 2 do
		add({ Name = "RoofEnd", Position = center + Vector3.new(side * 13, 14.8, 18), Size = Vector3.new(1.2, 1.2, 1.2), Color = gold, Material = Enum.Material.Metal })
	end
	-- temple door, steps and red columns
	add({ Name = "TempleDoor", Position = center + Vector3.new(0, 4, 10.9), Size = Vector3.new(6, 8, 0.6), Color = Color3.fromRGB(110, 25, 22), Material = Enum.Material.Wood })
	for i = 1, 3 do
		add({ Name = "Step", Position = center + Vector3.new(0, 0.5 * i - 0.2, 9.8 - i * 0.2 - (3 - i) * 0.0), Size = Vector3.new(10 - i, 1, 1.6), Color = Color3.fromRGB(205, 200, 190), Material = Enum.Material.Cobblestone })
	end
	for _, x in ipairs({ -8, -4, 4, 8 }) do
		add({ Name = "Column", Shape = Enum.PartType.Cylinder, CFrame = CFrame.new(center + Vector3.new(x, 5, 10.2)) * CFrame.Angles(0, 0, math.pi / 2), Size = Vector3.new(10, 1.2, 1.2), Color = red, Material = Enum.Material.Wood })
	end
	-- gate pillars with gold caps
	for side = -1, 1, 2 do
		add({ Name = "GatePillar", Position = center + Vector3.new(side * 8.2, 6, -36), Size = Vector3.new(2.4, 12, 2.6), Color = red, Material = Enum.Material.Wood })
		add({ Name = "GateCap", Shape = Enum.PartType.Ball, Position = center + Vector3.new(side * 8.2, 13.2, -36), Size = Vector3.new(2.2, 2.2, 2.2), Color = gold, Material = Enum.Material.Metal })
	end
	-- corner stupas
	for _, c in ipairs({ { -36, -36 }, { 36, -36 }, { -36, 36 }, { 36, 36 } }) do
		local base = center + Vector3.new(c[1], 0, c[2])
		add({ Name = "StupaBase", Position = base + Vector3.new(0, 1.5, 0), Size = Vector3.new(6, 3, 6), Color = white, Material = Enum.Material.Plaster })
		add({ Name = "StupaDome", Shape = Enum.PartType.Ball, Position = base + Vector3.new(0, 5.5, 0), Size = Vector3.new(5.2, 5.2, 5.2), Color = white, Material = Enum.Material.Plaster })
		add({ Name = "StupaTop", Shape = Enum.PartType.Cylinder, CFrame = CFrame.new(base + Vector3.new(0, 9.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Size = Vector3.new(4, 1.2, 1.2), Color = gold, Material = Enum.Material.Metal })
	end
	-- stone path from the gate to the temple, flanked by lanterns
	for z = -32, 6, 4 do
		add({ Name = "Path", Position = center + Vector3.new(0, 0.12, z), Size = Vector3.new(5, 0.3, 3.4), Color = Color3.fromRGB(176, 170, 160), Material = Enum.Material.Cobblestone })
	end
	for i, z in ipairs({ -26, -14, -2 }) do
		for side = -1, 1, 2 do
			local post = add({ Name = "LanternPost", Position = center + Vector3.new(side * 5, 2.4, z), Size = Vector3.new(0.4, 4.8, 0.4), Color = Color3.fromRGB(60, 40, 30), Material = Enum.Material.Wood })
			local lamp = add({ Name = "Lantern", Shape = Enum.PartType.Ball, Position = center + Vector3.new(side * 5, 5.2, z), Size = Vector3.new(1.4, 1.4, 1.4), Color = Color3.fromRGB(255, 190, 90), Material = Enum.Material.Neon, CanCollide = false })
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(255, 190, 110)
			pl.Range = 14
			pl.Brightness = 1.2
			pl.Parent = lamp
		end
	end
	-- prayer flags: five colours strung between poles
	local flagColors = {
		Color3.fromRGB(60, 110, 200), Color3.fromRGB(240, 240, 240), Color3.fromRGB(200, 50, 45),
		Color3.fromRGB(60, 150, 80), Color3.fromRGB(235, 200, 60),
	}
	for _, row in ipairs({ { -20, -10, 12 }, { 20, -10, 12 } }) do
		local x = row[1]
		for _, z in ipairs({ row[2], row[3] }) do
			add({ Name = "FlagPole", Position = center + Vector3.new(x, 5, z), Size = Vector3.new(0.5, 10, 0.5), Color = Color3.fromRGB(90, 62, 40), Material = Enum.Material.Wood })
		end
		for k = 1, 10 do
			local z = row[2] + (row[3] - row[2]) * (k - 0.5) / 10
			local sag = math.sin((k - 0.5) / 10 * math.pi) * 2.2
			add({
				Name = "Flag",
				Position = center + Vector3.new(x, 9 - sag, z),
				Size = Vector3.new(0.12, 1.6, 1.5),
				Color = flagColors[(k - 1) % 5 + 1],
				Material = Enum.Material.Fabric,
				CanCollide = false,
			})
		end
	end
	m.Parent = parent
	return m
end

local function buildCamp(i, parent)
	local center = Util.ground(v3(CAMP_XZ[i], 0))
	local folder = Instance.new("Folder")
	folder.Name = (i == 3) and "Monastery" or ("Camp" .. i)
	folder.Parent = parent

	local camp = {
		index = i,
		center = center,
		radius = (i == 3) and Config.Map.MonasteryRadius or ((i == 1) and Config.Map.FortCampRadius or Config.Map.CampRadius),
		isMonastery = (i == 3),
		folder = folder,
	}

	local pitPos = center + Vector3.new(0, 0, 0)
	local gerPos = center + Vector3.new(14, 0, 8)
	if i == 3 then
		buildMonastery(center, folder)
		pitPos = center + Vector3.new(-12, 0, -6)
		gerPos = center + Vector3.new(14, 0, -8)
	end
	if i == 1 then
		-- Camp 1 is where the fort stands (it fills the middle of the camp), so the fire, the ger
		-- and the shagai mat sit in the yard south of the gate.
		pitPos = center + Vector3.new(-28, 0, -46)
		gerPos = center + Vector3.new(30, 0, -48)
	end
	pitPos = Util.ground(pitPos)
	gerPos = Util.ground(gerPos)

	camp.firePit = buildFirePit(pitPos, folder)

	if i == 0 then
		-- starting village: two finished gers
		buildGer(Util.ground(center + Vector3.new(16, 0, 10)), folder, true)
		buildGer(Util.ground(center + Vector3.new(-16, 0, 12)), folder, true)
	else
		local gerModel, stove = buildGer(gerPos, folder, false)
		local site = Util.part({
			Name = "GerSite",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.2, 16, 16),
			CFrame = CFrame.new(gerPos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = Color3.fromRGB(150, 130, 100),
			Material = Enum.Material.Fabric,
			Transparency = 0.5,
			CanCollide = false,
			Parent = folder,
		})
		camp.ger = { model = gerModel, stove = stove, site = site, center = gerPos, built = false }
	end

	if i == 1 or i == 2 then
		local matOffset = (i == 1) and Vector3.new(-12, 0, -56) or Vector3.new(-9, 0, 5)
		camp.shagaiMat = buildShagaiMat(Util.ground(center + matOffset), folder)
	end

	return camp
end

function MapBuilder.spawnCFrame(campIndex, slot)
	local camp = MapBuilder.camps[campIndex]
	local a = (slot or 1) * 1.7
	local p = camp.center + Vector3.new(math.cos(a) * 6, 0, -10 + math.sin(a) * 4)
	if campIndex == 3 then
		p = camp.center + Vector3.new(math.cos(a) * 6, 0, -20)
	elseif campIndex == 1 then
		-- the yard in front of the fort's gate
		p = camp.center + Vector3.new(math.cos(a) * 8, 0, -42 + math.sin(a) * 2.5)
	end
	local g = Util.ground(p) + Vector3.new(0, 4, 0)
	-- face the next camp so the camera starts pointing the right way
	local nextCamp = MapBuilder.camps[campIndex + 1]
	if nextCamp then
		local lookAt = Vector3.new(nextCamp.center.X, g.Y, nextCamp.center.Z)
		return CFrame.lookAt(g, lookAt)
	end
	return CFrame.new(g)
end

---------------------------------------------------------------- horror dressing
-- The desert should not be empty. Along the route the players pass things that make them
-- wonder what happened to the caravans before them.

local BONE = Color3.fromRGB(214, 204, 182)

local function bp(parent, props)
	props.Parent = parent
	props.Color = props.Color or BONE
	props.Material = props.Material or Enum.Material.Slate
	props.CanCollide = props.CanCollide == true
	return Util.part(props)
end

local function eerieLight(part, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = true
	l.Parent = part
	CollectionService:AddTag(l, "EerieFlicker")
	l:SetAttribute("Base", brightness)
	return l
end

-- a stake topped with a horned skull, hung with bones and rags; a dull red glow in the eyes
local function buildSkullTotem(pos, parent)
	local yaw = rng:NextNumber(0, math.pi * 2)
	local base = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local wood = Color3.fromRGB(88, 66, 48)
	local bone = Color3.fromRGB(196, 186, 164)
	bp(parent, { Name = "TotemPole", Size = Vector3.new(0.7, 8, 0.7), CFrame = base * CFrame.new(0, 4, 0), Color = wood, Material = Enum.Material.Wood, CanCollide = true })
	bp(parent, { Name = "TotemArm", Size = Vector3.new(4.6, 0.4, 0.4), CFrame = base * CFrame.new(0, 5.8, 0) * CFrame.Angles(0, 0, 0.06), Color = wood, Material = Enum.Material.Wood })
	-- the horned skull on top, facing the way you will come from
	local top = base * CFrame.new(0, 8.7, 0)
	local skull = bp(parent, { Name = "Skull", Shape = Enum.PartType.Ball, Size = Vector3.new(1.5, 1.8, 1.6), CFrame = top, Color = bone, Material = Enum.Material.Slate })
	bp(parent, { Name = "SkullJaw", Size = Vector3.new(0.9, 0.5, 1), CFrame = top * CFrame.new(0, -1.0, -0.3), Color = bone, Material = Enum.Material.Slate })
	local glowPart
	for side = -1, 1, 2 do
		bp(parent, { Name = "SkullSocket", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.6, 0.3), CFrame = top * CFrame.new(side * 0.38, 0.1, -0.72), Color = Color3.fromRGB(8, 4, 4), Material = Enum.Material.SmoothPlastic })
		glowPart = bp(parent, { Name = "SkullEye", Shape = Enum.PartType.Ball, Size = Vector3.new(0.2, 0.2, 0.15), CFrame = top * CFrame.new(side * 0.38, 0.1, -0.84), Color = Color3.fromRGB(255, 30, 20), Material = Enum.Material.Neon })
		bp(parent, { Name = "Horn", Size = Vector3.new(0.4, 2.6, 0.4), CFrame = top * CFrame.new(side * 1.6, 0.3, 0) * CFrame.Angles(0, 0, -side * 1.3), Color = Color3.fromRGB(150, 138, 116), Material = Enum.Material.Slate })
	end
	-- long bones and rags swaying from the crossbar
	for _, x in ipairs({ -2.0, -0.9, 0.9, 2.0 }) do
		bp(parent, { Name = "HangingBone", Size = Vector3.new(0.2, 1.9, 0.2), CFrame = base * CFrame.new(x, 4.6, 0) * CFrame.Angles(0, 0, x * 0.03), Color = bone })
	end
	for _, x in ipairs({ -1.5, 0, 1.5 }) do
		bp(parent, { Name = "Rag", Size = Vector3.new(0.7, 2.4, 0.06), CFrame = base * CFrame.new(x, 4.4, 0.1) * CFrame.Angles(0, 0.3, x * 0.04), Color = Color3.fromRGB(100, 24, 20), Material = Enum.Material.Fabric })
	end
	-- skulls half-buried around the foot
	for k = 1, 4 do
		local a = rng:NextNumber(0, math.pi * 2)
		local c = CFrame.new(pos + Vector3.new(math.cos(a) * 2.2, 0.3, math.sin(a) * 2.2)) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), 0)
		bp(parent, { Name = "Skull", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 1, 1), CFrame = c, Color = bone, Material = Enum.Material.Slate })
		bp(parent, { Name = "SkullSocket", Shape = Enum.PartType.Ball, Size = Vector3.new(0.3, 0.3, 0.2), CFrame = c * CFrame.new(0.2, 0.1, -0.42), Color = Color3.fromRGB(8, 4, 4), Material = Enum.Material.SmoothPlastic })
	end
	if glowPart then
		eerieLight(glowPart, Color3.fromRGB(255, 50, 30), 13, 0.35)
	end
end

-- the ribcage and skull of a camel that never reached the other side
local function buildCamelBones(pos, parent)
	local yaw = rng:NextNumber(0, math.pi * 2)
	local base = CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, yaw, rng:NextNumber(-0.06, 0.06))
	bp(parent, { Name = "Spine", Size = Vector3.new(0.4, 0.4, 7), CFrame = base * CFrame.new(0, 2.3, 0) })
	for i = -2, 2 do
		for side = -1, 1, 2 do
			bp(parent, { Name = "Rib", Size = Vector3.new(0.22, 2.6, 0.22), CFrame = base * CFrame.new(side * 1.0, 1.3, i * 1.1) * CFrame.Angles(0, 0, side * 0.55) })
		end
	end
	bp(parent, { Name = "CamelSkull", Size = Vector3.new(0.9, 1, 2), CFrame = base * CFrame.new(0.4, 0.8, -5.2) * CFrame.Angles(0.2, 0.3, 0.1) })
	bp(parent, { Name = "Neck", Size = Vector3.new(0.35, 0.35, 3), CFrame = base * CFrame.new(0.2, 1.5, -3.8) * CFrame.Angles(-0.35, 0.15, 0) })
	for _, z in ipairs({ -2, 2.4 }) do
		bp(parent, { Name = "Leg", Size = Vector3.new(0.3, 2.6, 0.3), CFrame = base * CFrame.new(rng:NextNumber(-1.8, 1.8), 0.3, z) * CFrame.Angles(0, 0, rng:NextNumber(1.1, 1.5)) })
	end
end

-- a ring of standing stones around a dark stain, with red candles burning in it
local function buildRitualCircle(pos, parent)
	local n = 9
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local h = rng:NextNumber(3.2, 5.4)
		bp(parent, { Name = "CircleStone", Size = Vector3.new(1.4, h, 1), CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 7, h / 2 - 0.3, math.sin(a) * 7)) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), -a, rng:NextNumber(-0.1, 0.1)), Color = STONE, Material = Enum.Material.Slate, CanCollide = true })
	end
	bp(parent, { Name = "Stain", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 9, 9), CFrame = CFrame.new(pos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(36, 6, 6), Material = Enum.Material.Slate })
	local last
	for i = 1, 4 do
		local a = (i / 4) * math.pi * 2 + 0.4
		bp(parent, { Name = "RedCandle", Size = Vector3.new(0.3, 0.9, 0.3), CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 2.6, 0.55, math.sin(a) * 2.6)), Color = Color3.fromRGB(120, 12, 12), Material = Enum.Material.SmoothPlastic })
		last = bp(parent, { Name = "RedFlame", Size = Vector3.new(0.2, 0.34, 0.2), CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 2.6, 1.15, math.sin(a) * 2.6)), Color = Color3.fromRGB(255, 70, 40), Material = Enum.Material.Neon })
		if i % 2 == 0 then
			eerieLight(last, Color3.fromRGB(255, 60, 30), 11, 0.5)
		end
	end
	-- a small bundle in the middle
	bp(parent, { Name = "Bundle", Size = Vector3.new(1.6, 0.9, 1), CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0.7, 0), Color = Color3.fromRGB(70, 60, 48), Material = Enum.Material.Fabric })
end

-- a row of leaning stones, each with a ribbon: where a caravan stopped for good
local function buildGraves(pos, parent)
	local yaw = rng:NextNumber(0, math.pi * 2)
	local base = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	for i = -3, 3 do
		local h = rng:NextNumber(1.6, 2.6)
		bp(parent, { Name = "Grave", Size = Vector3.new(1.1, h, 0.35), CFrame = base * CFrame.new(i * 2.2, h / 2 - 0.2, rng:NextNumber(-0.5, 0.5)) * CFrame.Angles(rng:NextNumber(-0.18, 0.18), 0, rng:NextNumber(-0.22, 0.22)), Color = Color3.fromRGB(120, 124, 132), Material = Enum.Material.Slate, CanCollide = true })
		if i % 2 == 0 then
			bp(parent, { Name = "GraveRibbon", Size = Vector3.new(0.1, 1.1, 0.35), CFrame = base * CFrame.new(i * 2.2 + 0.5, h * 0.8, -0.3), Color = Color3.fromRGB(40, 90, 170), Material = Enum.Material.Fabric })
		end
	end
	bp(parent, { Name = "GraveMound", Size = Vector3.new(15, 0.5, 4), CFrame = base * CFrame.new(0, 0, 0.9), Color = Color3.fromRGB(150, 120, 80), Material = Enum.Material.Sand })
end

-- a dead tree hung with faded ribbons (only if the generated model loaded)
local function buildDeadTree(pos, parent)
	local mesh = S.Assets.mesh("DeadTree")
	if not mesh then
		return
	end
	mesh.CFrame = CFrame.new(pos + Vector3.new(0, mesh.Size.Y / 2 - 0.3, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	mesh.Parent = parent
	Util.part({
		Name = "TreeCollider",
		Size = Vector3.new(1, mesh.Size.Y * 0.8, 1),
		Position = pos + Vector3.new(0, mesh.Size.Y * 0.4, 0),
		Transparency = 1,
		CanQuery = false,
		Parent = parent,
	})
end

local function buildHorrorProps(parent)
	local folder = Instance.new("Folder")
	folder.Name = "Horror"
	folder.Parent = parent
	local function spot(seg, tMin, tMax, offMin, offMax)
		local p = MapBuilder.routePoint(seg, rng:NextNumber(tMin, tMax))
		local off = rng:NextNumber(offMin, offMax) * (rng:NextNumber() < 0.5 and -1 or 1)
		local x, z = p.X + off, p.Y
		if nearCamp(x, z, 20) then
			return nil
		end
		return Util.ground(Vector3.new(x, 0, z))
	end
	for seg = 0, 2 do
		for _ = 1, 2 do
			local pos = spot(seg, 0.12, 0.9, 14, 34)
			if pos then
				buildSkullTotem(pos, folder)
			end
		end
		for _ = 1, 3 do
			local pos = spot(seg, 0.08, 0.92, 10, 42)
			if pos then
				buildCamelBones(pos, folder)
			end
		end
		for _ = 1, 3 do
			local pos = spot(seg, 0.05, 0.95, 16, 46)
			if pos then
				buildDeadTree(pos, folder)
			end
		end
		local circle = spot(seg, 0.3, 0.7, 40, 70)
		if circle then
			buildRitualCircle(circle, folder)
		end
		local graves = spot(seg, 0.2, 0.8, 22, 48)
		if graves then
			buildGraves(graves, folder)
		end
	end
end

function MapBuilder.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	rng = Random.new(Config.MapSeed)

	local old = Workspace:FindFirstChild("GobiMap")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "GobiMap"
	folder.Parent = Workspace
	MapBuilder.folder = folder

	buildTerrain()
	buildBounds(folder)

	-- Terrain writes are not raycastable until the physics world updates.
	-- Wait until a ray hits the ground, or every object gets placed inside the terrain.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { terrain }
	for _ = 1, 100 do
		local hitA = Workspace:Raycast(Vector3.new(0, 80, 0), Vector3.new(0, -200, 0), params)
		local hitB = Workspace:Raycast(Vector3.new(0, 80, 1260), Vector3.new(0, -200, 0), params)
		if hitA and hitB then
			break
		end
		task.wait(0.1)
	end

	for i = 0, 3 do
		MapBuilder.camps[i] = buildCamp(i, folder)
	end

	-- ovoo cairns and saxaul bushes
	local deco = Instance.new("Folder")
	deco.Name = "Route"
	deco.Parent = folder
	for seg = 0, 2 do
		for t = 70, 360, 75 do
			local p = MapBuilder.routePoint(seg, t / 420)
			buildOvoo(Util.ground(Vector3.new(p.X + 6, 0, p.Y)), deco)
		end
		for _ = 1, 7 do
			local p = MapBuilder.routePoint(seg, rng:NextNumber(0.1, 0.9))
			local off = rng:NextNumber(12, 50) * (rng:NextNumber() < 0.5 and -1 or 1)
			local pos = Util.ground(Vector3.new(p.X + off, 0, p.Y))
			local m = buildSaxaul(pos, deco)
			table.insert(MapBuilder.saxauls, m)
		end
	end

	buildHorrorProps(deco)
	MapBuilder.buildChapterRoad(deco)

	-- journal pages
	for _, lore in ipairs(S.Lore) do
		local seg = math.clamp(math.floor(lore.Z / 420), 0, 2)
		local t = (lore.Z - seg * 420) / 420
		local p = MapBuilder.routePoint(seg, t)
		local pos = Util.ground(Vector3.new(p.X - 10, 0, p.Y))
		local stone = buildNoteStone(pos, deco)
		table.insert(MapBuilder.notes, { part = stone, lore = lore })
	end
end

---------------------------------------------------------------- chapter 1: the caravan road

-- Where the road's landmarks are (fractions of the way from the village to Camp One). The journey
-- ambushes happen at these two spots (GameManager).
MapBuilder.landmarks = {
	{ t = 0.36, id = "wreck", name = "The overturned caravan" },
	{ t = 0.7, id = "pass", name = "Wolf Teeth pass" },
}

local function roadPoint(t)
	local p = MapBuilder.routePoint(0, t)
	return Vector3.new(p.X, 0, p.Y)
end

local function roadDir(t)
	local a, b = roadPoint(math.max(0, t - 0.01)), roadPoint(math.min(1, t + 0.01))
	local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	return d.Magnitude > 0 and d.Unit or Vector3.new(0, 0, 1)
end

local function waystone(pos, dir, side, parent)
	local cf = CFrame.lookAt(pos, pos + dir) * CFrame.new(side * 7, 0, 0)
	local g = Util.ground(cf.Position)
	local base = CFrame.new(g) * (cf - cf.Position)
	Util.part({ Name = "Waystone", Size = Vector3.new(1.1, 4.6, 0.9), CFrame = base * CFrame.new(0, 2.1, 0) * CFrame.Angles(0, 0, side * 0.06), Color = Color3.fromRGB(122, 104, 86), Material = Enum.Material.Slate, Parent = parent })
	Util.part({ Name = "WaystoneCap", Size = Vector3.new(1.5, 0.5, 1.3), CFrame = base * CFrame.new(0, 4.5, 0), Color = Color3.fromRGB(96, 82, 70), Material = Enum.Material.Slate, Parent = parent })
	-- a blue khadag tied round it: the Ambience module makes it ripple in the wind
	Util.part({ Name = "Khadag", Size = Vector3.new(0.5, 2.2, 0.06), CFrame = base * CFrame.new(side * 0.6, 3.1, 0.2) * CFrame.Angles(0, side * 0.4, 0), Color = Color3.fromRGB(70, 130, 210), Material = Enum.Material.Fabric, CanCollide = false, Parent = parent })
	-- a small lantern, so the road can be followed at night
	local lamp = Util.part({ Name = "WayLantern", Size = Vector3.new(0.6, 0.8, 0.6), CFrame = base * CFrame.new(-side * 0.75, 3.6, 0), Color = Color3.fromRGB(255, 190, 110), Material = Enum.Material.Neon, CanCollide = false, Parent = parent })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 14
	light.Brightness = 1.1
	light.Parent = lamp
end

function MapBuilder.buildChapterRoad(parent)
	local road = Instance.new("Folder")
	road.Name = "CaravanRoad"
	road.Parent = parent
	-- the track itself: packed brown earth worn into the sand (rock it crosses stays rock, so the
	-- worm's safe islands are untouched, and the earth is not safe ground either)
	local steps = 70
	for i = 3, steps - 3 do
		local t = i / steps
		local p = roadPoint(t)
		local _, mat = Util.ground(p + Vector3.new(0, 4, 0), 10)
		if not Util.SafeMaterials[mat] then
			local d = roadDir(t)
			local len = (roadPoint((i + 1) / steps) - p).Magnitude + 2
			terrain:FillBlock(CFrame.lookAt(p + Vector3.new(0, -0.9, 0), p + Vector3.new(0, -0.9, 0) + d), Vector3.new(8, 2, len), Enum.Material.Ground)
		end
	end
	-- waystones, alternating sides, every ~60 studs
	local k = 0
	for t = 0.12, 0.92, 0.14 do
		k = k + 1
		waystone(roadPoint(t), roadDir(t), (k % 2 == 0) and 1 or -1, road)
	end

	-- landmark 1: an overturned caravan, its load spilled across the road
	do
		local lm = MapBuilder.landmarks[1]
		local p = roadPoint(lm.t)
		local d = roadDir(lm.t)
		local side = Vector3.new(-d.Z, 0, d.X)
		local wpos = Util.ground(p + side * 9)
		local cart = S.Assets and S.Assets.mesh("Wagon")
		if cart then
			cart.Size = cart.Size * 1.25
			cart.CFrame = CFrame.new(wpos + Vector3.new(0, cart.Size.X * 0.32, 0)) * CFrame.Angles(0, math.atan2(d.X, d.Z) + 0.4, 1.35)
			cart.Parent = road
		end
		for i = 1, 4 do
			local bales = S.Assets and S.Assets.mesh("FeltBales")
			if bales then
				local bp2 = Util.ground(p + side * (2 + i * 1.6) + d * ((i % 2) * 3 - 1.5))
				bales.CFrame = CFrame.new(bp2 + Vector3.new(0, bales.Size.Y / 2 - 0.2, 0)) * CFrame.Angles(0, i * 1.3, (i % 2) * 1.4)
				bales.Parent = road
			end
		end
		buildCamelBones(Util.ground(p - side * 8 + d * 4), road)
		buildCamelBones(Util.ground(p + side * 15 - d * 6), road)
	end

	-- landmark 2: Wolf Teeth, a narrow pass between leaning rock pillars
	do
		local lm = MapBuilder.landmarks[2]
		local p = roadPoint(lm.t)
		local d = roadDir(lm.t)
		local side = Vector3.new(-d.Z, 0, d.X)
		for i = -3, 3 do
			for _, sgn in ipairs({ -1, 1 }) do
				local c = p + d * (i * 7) + side * sgn * (11 + math.abs(i) * 1.5 + rng:NextNumber(-1, 1))
				local h = 14 + rng:NextNumber(0, 10) - math.abs(i) * 1.5
				local r = rng:NextNumber(3.5, 5.5)
				terrain:FillCylinder(CFrame.new(c.X, h / 2 - 1, c.Z) * CFrame.Angles(rng:NextNumber(-0.12, 0.12), 0, sgn * 0.12), h, r, Enum.Material.Rock)
			end
		end
	end
end

return MapBuilder
