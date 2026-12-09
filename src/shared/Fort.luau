-- The fort: layout (where every wall, door, platform and station goes) and how each one looks at
-- every tier. Shared on purpose: the server builds the real thing from this, and every client builds
-- see-through previews from it ("this is what you get if you build or upgrade it").
--
-- Local frame: the origin is the middle of the floor at ground level. +X east, +Z north, +Y up.
-- The gate is on the south side (-Z), facing the road from the village.
-- Wall pieces are built facing +Z locally and rotated into place (rot).
local Config = require(script.Parent:WaitForChild("Config"))

local Fort = {}

Fort.W, Fort.D, Fort.T = 52, 40, 1.6 -- inner footprint and wall thickness (the waystation is big)
Fort.H = 11 -- ground-floor wall height
Fort.H2 = 8 -- second-floor wall height
Fort.FloorY = 12 -- top of the second-floor slab
Fort.RoofY = 21 -- top of the roof deck

---------------------------------------------------------------- layout

local slots = {}
Fort.slots = slots
Fort.byId = {}

local function add(t)
	t.x = t.x or 0
	t.z = t.z or 0
	t.y = t.y or 0
	table.insert(slots, t)
	Fort.byId[t.id] = t
	return t
end

local PI = math.pi
local function wall(id, x, z, w, rot, out, window)
	add({ id = id, kind = "Wall", x = x, z = z, w = w, rot = rot, out = out, window = window, anchorY = 5 })
end

local HW, HD = Fort.W / 2, Fort.D / 2
local sideW = HW - 4 -- each south wall piece runs from the gate to the corner
wall("S1", -(4 + sideW / 2), -HD, sideW, PI, Vector3.new(0, 0, -1), true)
wall("S2", 4 + sideW / 2, -HD, sideW, PI, Vector3.new(0, 0, -1), true)
add({ id = "D", kind = "Door", x = 0, z = -HD, w = 8, rot = PI, out = Vector3.new(0, 0, -1), anchorY = 4 })
for i = 1, 4 do
	wall("N" .. i, -HW + Fort.W / 8 + (i - 1) * Fort.W / 4, HD, Fort.W / 4, 0, Vector3.new(0, 0, 1), i == 2 or i == 3)
end
for i = 1, 3 do
	local z = -HD + Fort.D / 6 + (i - 1) * Fort.D / 3
	wall("E" .. i, HW, z, Fort.D / 3, PI / 2, Vector3.new(1, 0, 0), i == 2)
	wall("W" .. i, -HW, z, Fort.D / 3, -PI / 2, Vector3.new(-1, 0, 0), i == 2)
end

add({ id = "F2", kind = "Floor2", anchorY = 12, label = "Second floor" })
add({ id = "RF", kind = "Roof", anchorY = 21, label = "Roof deck", x = 6, z = -5 })

local corners = { { "NE", 1, 1 }, { "NW", -1, 1 }, { "SE", 1, -1 }, { "SW", -1, -1 } }
for _, c in ipairs(corners) do
	add({ id = "P_" .. c[1], kind = "Platform", x = c[2] * (HW + 2), z = c[3] * (HD + 2), sx = c[2], sz = c[3], anchorY = 12, label = c[1] .. " platform" })
end
-- No automatic turrets: the platforms and the roof are where players stand to shoot.

local barricades = {
	{ -HW * 0.75, -HD - 7 }, { -HW * 0.42, -HD - 9 }, { HW * 0.42, -HD - 9 }, { HW * 0.75, -HD - 7 },
	{ -HW * 0.5, HD + 8 }, { HW * 0.5, HD + 8 },
	{ HW + 8, -HD * 0.4 }, { HW + 8, HD * 0.4 },
	{ -HW - 8, -HD * 0.4 }, { -HW - 8, HD * 0.4 },
}
for i, b in ipairs(barricades) do
	add({ id = "B" .. i, kind = "Barricade", x = b[1], z = b[2], anchorY = 1.5, label = "Barricade " .. i })
end

add({ id = "HE", kind = "Hearth", x = 0, z = 2, anchorY = 2, label = "Hearth" })
add({ id = "ST", kind = "Storage", x = -HW * 0.72, z = HD * 0.62, anchorY = 2, label = "Storage" })
add({ id = "AR", kind = "Armory", x = HW * 0.72, z = HD * 0.62, anchorY = 3, label = "Armory" })

function Fort.slotCFrame(slot, origin)
	return origin * CFrame.new(slot.x, slot.y or 0, slot.z) * CFrame.Angles(0, slot.rot or 0, 0)
end

function Fort.anchor(slot, origin)
	return (origin * CFrame.new(slot.x, slot.anchorY or 2, slot.z)).Position
end

function Fort.tiers(kind)
	return Config.Base.Defs[kind].Tiers
end

function Fort.maxTier(kind)
	local t = Config.Base.Defs[kind].Tiers
	local n = 0
	while t[n + 1] do
		n = n + 1
	end
	return n
end

---------------------------------------------------------------- building blocks

local PREVIEW = false
local rngSeed = 1

local function srand()
	rngSeed = (rngSeed * 1103515245 + 12345) % 2147483648
	return rngSeed / 2147483648
end

local function mk(parent, cf, size, color, material, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = not PREVIEW
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Plastic
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	if PREVIEW then
		p.CastShadow = false
	end
	p.Parent = parent
	return p
end

local function vlog(parent, base, x, z, h, d, color)
	-- a vertical log (Roblox cylinders lie along X)
	return mk(parent, base * CFrame.new(x, h / 2, z) * CFrame.Angles(0, 0, PI / 2), Vector3.new(h, d, d), color, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
end

local WOOD = Color3.fromRGB(122, 86, 52)
local WOOD_DARK = Color3.fromRGB(78, 54, 34)
local STONE = Color3.fromRGB(132, 126, 114)
local STONE_DARK = Color3.fromRGB(96, 94, 96)
-- the upper storey matches the sandstone of the wall meshes below it
local SANDSTONE = Color3.fromRGB(206, 150, 118)
local IRON = Color3.fromRGB(54, 56, 64)
local IRON_LIGHT = Color3.fromRGB(110, 114, 124)
local FELT = Color3.fromRGB(196, 74, 38)
local FELT_PALE = Color3.fromRGB(226, 214, 190)

local function tint(c, k)
	return c:Lerp(Color3.new(0, 0, 0), k)
end

-- A wall run with openings cut out. openings = { { c = centerX, w = width, lo = y0, hi = y1 } }
local function wallRun(parent, base, length, height, thick, color, mat, openings, bottom)
	bottom = bottom or 0
	local x = -length / 2
	local function block(x0, x1, y0, y1)
		if x1 - x0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		mk(parent, base * CFrame.new((x0 + x1) / 2, bottom + (y0 + y1) / 2, 0), Vector3.new(x1 - x0, y1 - y0, thick), color, mat)
	end
	table.sort(openings, function(a, b)
		return a.c < b.c
	end)
	for _, o in ipairs(openings) do
		local a, b = o.c - o.w / 2, o.c + o.w / 2
		block(x, a, 0, height)
		block(a, b, 0, o.lo)
		block(a, b, o.hi, height)
		x = b
	end
	block(x, length / 2, 0, height)
end

---------------------------------------------------------------- walls

local function wallRubble(model, base, w)
	for i = 1, 7 do
		local x = (srand() - 0.5) * (w - 1)
		local s = Vector3.new(0.8 + srand() * 1.6, 0.5 + srand() * 1.3, 0.8 + srand() * 1.4)
		mk(model, base * CFrame.new(x, s.Y / 2 - 0.1, (srand() - 0.5) * 1.4) * CFrame.Angles(0, srand() * 3, (srand() - 0.5) * 0.4), s, STONE_DARK, Enum.Material.Slate)
	end
	-- two broken posts
	for _, sx in ipairs({ -1, 1 }) do
		local h = 2 + srand() * 1.8
		vlog(model, base, sx * (w / 2 - 0.6), 0, h, 0.7, tint(WOOD, 0.35))
	end
	mk(model, base * CFrame.new(0, 0.6, 0.3) * CFrame.Angles(0, 0.2, 0.15), Vector3.new(w * 0.6, 0.4, 0.5), tint(WOOD, 0.3), Enum.Material.Wood)
end

local function wallPalisade(model, base, w, windowed)
	local H, T = Fort.H, Fort.T
	local n = math.floor(w / 0.95)
	local step = w / n
	for i = 1, n do
		local x = -w / 2 + step * (i - 0.5)
		local h = H - 0.3 + srand() * 0.9
		local c = WOOD:Lerp(WOOD_DARK, srand() * 0.5)
		if windowed and math.abs(x) < 1.8 then
			vlog(model, base, x, 0, 5.4, 0.98, c)
			vlog(model, base, x, 0, 0.01, 0.01, c).Transparency = 1
			mk(model, base * CFrame.new(x, 9.8 + (h - 8.8) / 2, 0), Vector3.new(0.98, h - 8.8, 0.98), c, Enum.Material.Wood)
		else
			vlog(model, base, x, 0, h, 0.98, c)
			-- sharpened tip
			mk(model, base * CFrame.new(x, h + 0.35, 0), Vector3.new(0.7, 0.7, 0.7), tint(c, 0.15), Enum.Material.Wood, { Shape = Enum.PartType.Ball })
		end
	end
	for _, y in ipairs({ 2.6, 8 }) do
		mk(model, base * CFrame.new(0, y, T / 2 - 0.2), Vector3.new(w, 0.5, 0.45), WOOD_DARK, Enum.Material.Wood)
	end
	if srand() > 0.55 then
		mk(model, base * CFrame.new((srand() - 0.5) * (w - 3), 6.2, T / 2 + 0.05), Vector3.new(1.4, 2.6, 0.12), FELT, Enum.Material.Fabric)
	end
end

local function wallStone(model, base, w, windowed, tier)
	local H, T = Fort.H, Fort.T
	local color = tier == 3 and STONE_DARK or STONE
	local mat = tier == 3 and Enum.Material.Slate or Enum.Material.Cobblestone
	local openings = {}
	if windowed then
		table.insert(openings, { c = 0, w = 3.4, lo = 5.4, hi = 8.6 })
	end
	wallRun(model, base, w, H, T, color, mat, openings)
	-- timber frame
	for _, sx in ipairs({ -1, 1 }) do
		mk(model, base * CFrame.new(sx * (w / 2 - 0.35), H / 2, 0), Vector3.new(0.7, H, T + 0.5), WOOD_DARK, Enum.Material.Wood)
	end
	mk(model, base * CFrame.new(0, H - 0.4, 0), Vector3.new(w, 0.8, T + 0.5), WOOD_DARK, Enum.Material.Wood)
	mk(model, base * CFrame.new(0, 0.5, 0), Vector3.new(w, 1, T + 0.4), tint(color, 0.2), mat)
	if windowed then
		mk(model, base * CFrame.new(0, 5.3, T / 2 + 0.1), Vector3.new(4.2, 0.4, 0.5), WOOD_DARK, Enum.Material.Wood)
		mk(model, base * CFrame.new(0, 8.7, T / 2 + 0.1), Vector3.new(4.2, 0.4, 0.5), WOOD_DARK, Enum.Material.Wood)
	end
	-- crenellations
	local n = math.max(2, math.floor(w / 2.6))
	for i = 1, n do
		local x = -w / 2 + (w / n) * (i - 0.5)
		mk(model, base * CFrame.new(x, H + 0.6, 0), Vector3.new(w / n * 0.62, 1.2, T), color, mat)
	end
	if tier == 3 then
		for i = 0, math.floor(w / 3) do
			local x = -w / 2 + 1.5 + i * 3
			if x < w / 2 - 0.8 and not (windowed and math.abs(x) < 2.4) then
				mk(model, base * CFrame.new(x, H / 2 + 0.3, T / 2 + 0.12), Vector3.new(0.55, H - 0.8, 0.24), IRON, Enum.Material.Metal)
				for j = 1, 4 do
					mk(model, base * CFrame.new(x, 1.2 + j * 2.1, T / 2 + 0.28), Vector3.new(0.32, 0.32, 0.2), IRON_LIGHT, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
				end
			end
		end
		mk(model, base * CFrame.new(0, H + 1.5, T / 2 - 0.2), Vector3.new(w, 0.3, 0.3), IRON, Enum.Material.Metal)
		for i = 1, math.floor(w / 1.4) do
			local x = -w / 2 + (i - 0.5) * (w / math.floor(w / 1.4))
			mk(model, base * CFrame.new(x, H + 1.9, T / 2 - 0.2) * CFrame.Angles(0, 0, 0), Vector3.new(0.18, 0.9, 0.18), IRON_LIGHT, Enum.Material.Metal)
		end
		if windowed then
			for i = -3, 3 do
				mk(model, base * CFrame.new(i * 0.45, 7, T / 2 + 0.05), Vector3.new(0.12, 3.2, 0.12), IRON, Enum.Material.Metal)
			end
		end
	end
end

---------------------------------------------------------------- the gate

local function doorFrame(model, base, tier)
	local H, T = Fort.H, Fort.T
	local color = tier >= 2 and STONE or WOOD
	for _, sx in ipairs({ -1, 1 }) do
		mk(model, base * CFrame.new(sx * 4.2, 5.5, 0), Vector3.new(1.0, H, T + 0.6), WOOD_DARK, Enum.Material.Wood)
	end
	-- lintel over the doorway
	mk(model, base * CFrame.new(0, 9.7, 0), Vector3.new(8.4, 2.6, T), tier >= 2 and STONE or WOOD, tier >= 2 and Enum.Material.Cobblestone or Enum.Material.WoodPlanks)
	mk(model, base * CFrame.new(0, 8.3, T / 2 + 0.15), Vector3.new(8.6, 0.5, 0.5), WOOD_DARK, Enum.Material.Wood)
	-- crenellations over the lintel
	for i = -1, 1 do
		mk(model, base * CFrame.new(i * 2.8, H + 0.6, 0), Vector3.new(1.7, 1.2, T), color, tier >= 2 and Enum.Material.Cobblestone or Enum.Material.Wood)
	end
end

local function leaf(parent, base, side, tier)
	-- hinge at the outer edge; the leaf extends toward the middle
	local m = Instance.new("Model")
	m.Name = side < 0 and "LeafL" or "LeafR"
	local hingeCF = base * CFrame.new(side * 3.95, 0, 0)
	local hinge = mk(m, hingeCF * CFrame.new(0, 4, 0), Vector3.new(0.2, 0.2, 0.2), IRON, Enum.Material.Metal, { Transparency = 1, CanCollide = false })
	m.PrimaryPart = hinge
	local thick = tier == 1 and 0.55 or 0.9
	local w, h = 3.9, 8.1
	local lc = hingeCF -- local frame of the leaf
	if tier == 3 then
		-- iron gate: frame and bars
		mk(m, lc * CFrame.new(-side * w / 2, h / 2, 0), Vector3.new(w, 0.5, thick), IRON, Enum.Material.Metal, { CFrame = lc * CFrame.new(-side * w / 2, 0.3, 0) })
		mk(m, lc * CFrame.new(-side * w / 2, h - 0.3, 0), Vector3.new(w, 0.6, thick), IRON, Enum.Material.Metal)
		mk(m, lc * CFrame.new(-side * w / 2, h / 2, 0), Vector3.new(w, 0.5, thick), IRON, Enum.Material.Metal)
		for i = 0, 7 do
			local x = -side * (0.25 + i * 0.52)
			mk(m, lc * CFrame.new(x, h / 2, 0), Vector3.new(0.22, h, 0.22), IRON_LIGHT, Enum.Material.Metal)
			mk(m, lc * CFrame.new(x, h + 0.25, 0), Vector3.new(0.3, 0.5, 0.3), IRON_LIGHT, Enum.Material.Metal)
		end
		mk(m, lc * CFrame.new(-side * w / 2, h / 2, 0), Vector3.new(0.3, h, 0.3), IRON, Enum.Material.Metal, { CFrame = lc * CFrame.new(-side * (w - 0.15), h / 2, 0) })
	else
		local planks = tier == 1 and 6 or 7
		for i = 1, planks do
			local x = -side * (w / planks) * (i - 0.5)
			mk(m, lc * CFrame.new(x, h / 2, 0), Vector3.new(w / planks - 0.04, h, thick), tier == 1 and WOOD or tint(WOOD, 0.15), Enum.Material.WoodPlanks)
		end
		local straps = tier == 1 and 2 or 4
		for i = 1, straps do
			local y = h * i / (straps + 1)
			mk(m, lc * CFrame.new(-side * w / 2, y, thick / 2 + 0.08), Vector3.new(w, 0.45, 0.16), tier == 1 and WOOD_DARK or IRON, tier == 1 and Enum.Material.Wood or Enum.Material.Metal)
			if tier == 2 then
				for j = 1, 4 do
					mk(m, lc * CFrame.new(-side * (j * 0.8), y, thick / 2 + 0.2), Vector3.new(0.3, 0.3, 0.2), IRON_LIGHT, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
				end
			end
		end
	end
	-- handle ring
	mk(m, lc * CFrame.new(-side * (w - 0.7), 3.8, thick / 2 + 0.2), Vector3.new(0.5, 0.5, 0.15), IRON_LIGHT, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
	m.Parent = parent
	return m
end

local function buildDoor(model, base, tier)
	doorFrame(model, base, math.max(tier, 1))
	if tier >= 1 then
		leaf(model, base, -1, tier)
		leaf(model, base, 1, tier)
	end
end

---------------------------------------------------------------- upper levels

local function torch(parent, cf, preview)
	mk(parent, cf, Vector3.new(0.3, 1.4, 0.3), WOOD_DARK, Enum.Material.Wood)
	local head = mk(parent, cf * CFrame.new(0, 0.85, 0), Vector3.new(0.5, 0.4, 0.5), IRON, Enum.Material.Metal)
	if not PREVIEW then
		local f = Instance.new("Fire")
		f.Size = 3
		f.Heat = 6
		f.Color = Color3.fromRGB(255, 160, 60)
		f.SecondaryColor = Color3.fromRGB(255, 80, 20)
		f.Parent = head
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 170, 90)
		l.Range = 14
		l.Brightness = 0.7
		l.Shadows = false
		l.Parent = head
	end
end

local function buildFloor2(model, origin)
	local FY = Fort.FloorY
	local IW, ID = Fort.W / 2 - Fort.T / 2 - 0.1, Fort.D / 2 - Fort.T / 2 - 0.1
	local slabColor = Color3.fromRGB(128, 94, 60)
	-- slab with a stair opening on the west side
	local x0, x1 = -IW + 3.9, IW
	mk(model, origin * CFrame.new((x0 + x1) / 2, FY - 0.5, 0), Vector3.new(x1 - x0, 1, ID * 2), slabColor, Enum.Material.WoodPlanks)
	mk(model, origin * CFrame.new(-IW + 1.95, FY - 0.5, (6.4 + ID) / 2), Vector3.new(3.9, 1, ID - 6.4), slabColor, Enum.Material.WoodPlanks)
	-- joists underneath
	for i = -3, 3 do
		mk(model, origin * CFrame.new(i * Fort.W / 7.5, FY - 1.4, 0), Vector3.new(0.7, 0.8, ID * 2), WOOD_DARK, Enum.Material.Wood)
	end
	-- stairs along the west wall: 12 solid steps of height 1
	local run = (6.4 + ID) / 12
	for i = 1, 12 do
		local top = FY * i / 12
		mk(model, origin * CFrame.new(-IW + 1.95, top / 2, -ID + run * (i - 0.5)), Vector3.new(3.9, top, run), tint(WOOD, 0.1), Enum.Material.WoodPlanks)
	end
	-- stair rail
	mk(model, origin * CFrame.new(-IW + 3.95, FY / 2 + 1.2, (-ID + 6.4) / 2), Vector3.new(0.25, 0.25, ID + 6.4), WOOD_DARK, Enum.Material.Wood, { CFrame = origin * CFrame.new(-IW + 3.95, 6.6, (-ID + 6.4) / 2) * CFrame.Angles(math.atan2(-FY, ID + 6.4) * -1, 0, 0) })
	-- upper walls: arrow slits, open corners (the platforms attach there)
	local wallColor, wallMat = SANDSTONE, Enum.Material.Sandstone
	local y0 = FY
	local function run(cf, length, openings)
		wallRun(model, cf, length, Fort.H2, 1.2, wallColor, wallMat, openings, 0)
	end
	local function slits(n, span)
		local o = {}
		for i = 1, n do
			table.insert(o, { c = -span / 2 + span * (i - 0.5) / n, w = 1.0, lo = 3.8, hi = 6.6 })
		end
		return o
	end
	local LW, LD = Fort.W - 12, Fort.D - 12 -- the corners stay open for the platforms
	run(origin * CFrame.new(0, y0, Fort.D / 2), LW, slits(math.floor(LW / 6), LW)) -- north
	run(origin * CFrame.new(0, y0, -Fort.D / 2) * CFrame.Angles(0, PI, 0), LW, slits(math.floor(LW / 6), LW)) -- south
	run(origin * CFrame.new(Fort.W / 2, y0, 0) * CFrame.Angles(0, PI / 2, 0), LD, slits(math.floor(LD / 5.5), LD)) -- east
	run(origin * CFrame.new(-Fort.W / 2, y0, 0) * CFrame.Angles(0, -PI / 2, 0), LD, slits(math.floor(LD / 5.5), LD)) -- west
	-- ceiling beams and torches
	local tx, tz = Fort.W / 3, Fort.D / 2 - 3
	for _, p in ipairs({ { -tx, -tz }, { tx, -tz }, { -tx, tz }, { tx, tz }, { 0, Fort.D / 2 - 1.5 }, { 0, -Fort.D / 2 + 1.5 } }) do
		torch(model, origin * CFrame.new(p[1], FY + 0.7, p[2]), PREVIEW)
	end
	-- hanging banner
	mk(model, origin * CFrame.new(0, FY + 5, Fort.D / 2 - 0.7), Vector3.new(3, 4, 0.15), FELT, Enum.Material.Fabric)
	-- the ladder to the roof
	local truss = Instance.new("TrussPart")
	truss.Anchored = true
	truss.Size = Vector3.new(2, 9, 2)
	truss.CFrame = origin * CFrame.new(Fort.W / 2 - 1.8, FY + 4.5, -4.8)
	truss.Color = WOOD_DARK
	truss.Material = Enum.Material.Wood
	truss.CanCollide = not PREVIEW
	truss.Parent = model
end

local function buildRoof(model, origin)
	local RY = Fort.RoofY
	local W2, D2 = Fort.W / 2 + 0.8, Fort.D / 2 + 0.8
	local col = Color3.fromRGB(118, 88, 58)
	-- deck with a hatch above the ladder (x from W/2-3 to the edge, z -6.2..-3.4)
	local function deck(x0, x1, z0, z1)
		mk(model, origin * CFrame.new((x0 + x1) / 2, RY - 0.5, (z0 + z1) / 2), Vector3.new(x1 - x0, 1, z1 - z0), col, Enum.Material.WoodPlanks)
	end
	local hx = Fort.W / 2 - 3
	deck(-W2, hx, -D2, D2)
	deck(hx, W2, -D2, -6.2)
	deck(hx, W2, -3.4, D2)
	-- merlons all round
	local function merlons(cf, length)
		local n = math.floor(length / 3.2)
		for i = 1, n do
			local x = -length / 2 + (length / n) * (i - 0.5)
			mk(model, cf * CFrame.new(x, 1.3, 0), Vector3.new(length / n * 0.6, 2.6, 1), SANDSTONE, Enum.Material.Sandstone)
		end
		mk(model, cf * CFrame.new(0, 0.3, 0), Vector3.new(length, 0.6, 1.2), tint(SANDSTONE, 0.15), Enum.Material.Sandstone)
	end
	merlons(origin * CFrame.new(0, RY, D2 - 0.5), W2 * 2)
	merlons(origin * CFrame.new(0, RY, -D2 + 0.5), W2 * 2)
	merlons(origin * CFrame.new(W2 - 0.5, RY, 0) * CFrame.Angles(0, PI / 2, 0), D2 * 2)
	merlons(origin * CFrame.new(-W2 + 0.5, RY, 0) * CFrame.Angles(0, PI / 2, 0), D2 * 2)
	-- standards at the four corners
	for _, c in ipairs(corners) do
		local px, pz = c[2] * (W2 - 1.2), c[3] * (D2 - 1.2)
		mk(model, origin * CFrame.new(px, RY + 4, pz), Vector3.new(0.3, 8, 0.3), WOOD_DARK, Enum.Material.Wood)
		mk(model, origin * CFrame.new(px + c[2] * 1.2, RY + 6.8, pz), Vector3.new(2.4, 1.8, 0.1), FELT, Enum.Material.Fabric)
	end
	torch(model, origin * CFrame.new(-(Fort.W / 2 - 5), RY + 0.7, 0), PREVIEW)
	torch(model, origin * CFrame.new(Fort.W / 2 - 5, RY + 0.7, 5), PREVIEW)
end

-- A corner watchtower: a timber tower (tier 1) or a sandstone tower (tier 2) rising from the
-- sand to the shooting deck, which sits level with the upper floor so players step straight out
-- onto it. A felt canopy keeps the sun off; a pennant on top shows the wind.
local function buildPlatform(model, origin, slot, tier)
	local FY = Fort.FloorY
	local sx, sz = slot.sx, slot.sz
	local base = origin * CFrame.new(slot.x, 0, slot.z)
	local col = tier >= 2 and tint(WOOD, 0.1) or WOOD
	-- deck (same size and height as before: gameplay is unchanged)
	mk(model, base * CFrame.new(0, FY - 0.5, 0), Vector3.new(8, 1, 8), col, Enum.Material.WoodPlanks)
	if tier >= 2 then
		-- stone tower body, slightly tapered, with arrow slits and a darker plinth
		mk(model, base * CFrame.new(0, (FY - 1) / 2, 0), Vector3.new(8.4, FY - 1, 8.4), SANDSTONE, Enum.Material.Sandstone)
		mk(model, base * CFrame.new(0, 0.9, 0), Vector3.new(9.4, 1.8, 9.4), tint(SANDSTONE, 0.25), Enum.Material.Sandstone)
		for _, y in ipairs({ FY * 0.35, FY * 0.7 }) do
			mk(model, base * CFrame.new(sx * 4.22, y, 0), Vector3.new(0.1, 1.6, 0.4), Color3.fromRGB(30, 24, 20), Enum.Material.Slate, { CanCollide = false })
			mk(model, base * CFrame.new(0, y, sz * 4.22), Vector3.new(0.4, 1.6, 0.1), Color3.fromRGB(30, 24, 20), Enum.Material.Slate, { CanCollide = false })
		end
		-- crenellated parapet on the two outer sides
		for i = -1, 1 do
			mk(model, base * CFrame.new(sx * 3.8, FY + 1.4, i * 2.7), Vector3.new(0.8, 2.8, 1.8), SANDSTONE, Enum.Material.Sandstone)
			mk(model, base * CFrame.new(i * 2.7, FY + 1.4, sz * 3.8), Vector3.new(1.8, 2.8, 0.8), SANDSTONE, Enum.Material.Sandstone)
		end
		mk(model, base * CFrame.new(sx * 3.8, FY + 0.5, 0), Vector3.new(0.8, 1, 8), tint(SANDSTONE, 0.1), Enum.Material.Sandstone)
		mk(model, base * CFrame.new(0, FY + 0.5, sz * 3.8), Vector3.new(8, 1, 0.8), tint(SANDSTONE, 0.1), Enum.Material.Sandstone)
	else
		-- timber tower: four corner posts, cross-braces on the outer faces, a plank skirt
		for _, c in ipairs({ { -3.6, -3.6 }, { 3.6, -3.6 }, { -3.6, 3.6 }, { 3.6, 3.6 } }) do
			vlog(model, base, c[1], c[2], FY + 0.2, 0.9, WOOD_DARK)
		end
		local braceLen = math.sqrt(7.2 * 7.2 + (FY * 0.45) ^ 2)
		local ang = math.atan2(FY * 0.45, 7.2)
		for _, y in ipairs({ FY * 0.25, FY * 0.7 }) do
			for _, sgn in ipairs({ -1, 1 }) do
				mk(model, base * CFrame.new(sx * 3.7, y, 0) * CFrame.Angles(sgn * ang, 0, 0), Vector3.new(0.35, 0.45, braceLen), WOOD, Enum.Material.Wood)
				mk(model, base * CFrame.new(0, y, sz * 3.7) * CFrame.Angles(0, 0, sgn * ang), Vector3.new(braceLen, 0.45, 0.35), WOOD, Enum.Material.Wood)
			end
		end
		mk(model, base * CFrame.new(sx * 3.75, 1.6, 0), Vector3.new(0.3, 3.2, 7.4), tint(WOOD, 0.15), Enum.Material.WoodPlanks)
		mk(model, base * CFrame.new(0, 1.6, sz * 3.75), Vector3.new(7.4, 3.2, 0.3), tint(WOOD, 0.15), Enum.Material.WoodPlanks)
		-- railings of sharpened stakes on the two outer sides
		mk(model, base * CFrame.new(sx * 3.75, FY + 1.2, 0), Vector3.new(0.45, 2.4, 8), col, Enum.Material.WoodPlanks)
		mk(model, base * CFrame.new(0, FY + 1.2, sz * 3.75), Vector3.new(8, 2.4, 0.45), col, Enum.Material.WoodPlanks)
		for i = -3, 3, 2 do
			mk(model, base * CFrame.new(sx * 3.75, FY + 2.8, i), Vector3.new(0.3, 1, 0.3), WOOD_DARK, Enum.Material.Wood)
			mk(model, base * CFrame.new(i, FY + 2.8, sz * 3.75), Vector3.new(0.3, 1, 0.3), WOOD_DARK, Enum.Material.Wood)
		end
	end
	-- felt canopy on four poles, and a pennant above it (it ripples in the wind on clients)
	for _, c in ipairs({ { -3.4, -3.4 }, { 3.4, -3.4 }, { -3.4, 3.4 }, { 3.4, 3.4 } }) do
		mk(model, base * CFrame.new(c[1], FY + 3.6, c[2]), Vector3.new(0.3, 7.2, 0.3), WOOD_DARK, Enum.Material.Wood)
	end
	mk(model, base * CFrame.new(0, FY + 7.3, 0) * CFrame.Angles(sz * 0.08, 0, -sx * 0.08), Vector3.new(8.6, 0.25, 8.6), tier >= 2 and FELT or FELT_PALE, Enum.Material.Fabric, { CanCollide = false })
	mk(model, base * CFrame.new(sx * 3.4, FY + 9.4, sz * 3.4), Vector3.new(0.25, 4.2, 0.25), WOOD_DARK, Enum.Material.Wood)
	mk(model, base * CFrame.new(sx * 3.4, FY + 10.6, sz * 3.4 + 0.9), Vector3.new(0.06, 1.2, 1.8), FELT, Enum.Material.Fabric, { Name = "Pennant", CanCollide = false })
	if tier >= 1 then
		torch(model, base * CFrame.new(-sx * 3, FY + 0.7, -sz * 3), PREVIEW)
	end
end

---------------------------------------------------------------- turrets

local function buildTurret(model, origin, slot, tier)
	local base = origin * CFrame.new(slot.x, slot.y, slot.z)
	-- fixed mount
	mk(model, base * CFrame.new(0, 0.8, 0), Vector3.new(2.2, 1.6, 2.2), STONE_DARK, Enum.Material.Cobblestone, { Shape = Enum.PartType.Cylinder, CFrame = base * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, PI / 2), Size = Vector3.new(1.6, 2.4, 2.4) })
	-- rotating head (faces -Z at rest)
	local head = Instance.new("Model")
	head.Name = "Head"
	local pivotCF = base * CFrame.new(0, 2.1, 0)
	local pivot = mk(head, pivotCF, Vector3.new(0.4, 0.4, 0.4), IRON, Enum.Material.Metal, { Transparency = 1, CanCollide = false })
	head.PrimaryPart = pivot
	local wood = tier >= 3 and WOOD_DARK or WOOD
	mk(head, pivotCF * CFrame.new(0, 0.3, 0), Vector3.new(0.9, 0.7, 3.2), wood, Enum.Material.Wood) -- stock
	local limbLen = tier == 1 and 3.2 or 4.2
	mk(head, pivotCF * CFrame.new(-limbLen / 2 + 0.2, 0.55, -1.4) * CFrame.Angles(0, -0.28, 0), Vector3.new(limbLen, 0.32, 0.32), tint(WOOD, 0.2), Enum.Material.Wood)
	mk(head, pivotCF * CFrame.new(limbLen / 2 - 0.2, 0.55, -1.4) * CFrame.Angles(0, 0.28, 0), Vector3.new(limbLen, 0.32, 0.32), tint(WOOD, 0.2), Enum.Material.Wood)
	mk(head, pivotCF * CFrame.new(0, 0.55, -0.6), Vector3.new(limbLen * 0.95, 0.06, 0.06), FELT_PALE, Enum.Material.Fabric)
	-- the bolt, resting on the stock
	mk(head, pivotCF * CFrame.new(0, 0.8, -1.3), Vector3.new(0.12, 0.12, 2.2), IRON_LIGHT, Enum.Material.Metal, { Name = "Bolt" })
	if tier >= 2 then
		mk(head, pivotCF * CFrame.new(0.9, 0.9, 0.7), Vector3.new(0.8, 0.8, 1.2), IRON, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	end
	if tier >= 3 then
		-- fire basin on the bolt
		local basin = mk(head, pivotCF * CFrame.new(0, 1.0, -2.3), Vector3.new(0.7, 0.4, 0.7), IRON, Enum.Material.Metal)
		if not PREVIEW then
			local f = Instance.new("Fire")
			f.Size = 4
			f.Heat = 8
			f.Parent = basin
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 140, 60)
			l.Range = 12
			l.Brightness = 0.8
			l.Parent = basin
		end
	end
	head.Parent = model
end

---------------------------------------------------------------- barricades

local function buildBarricade(model, origin, slot, tier)
	local base = origin * CFrame.new(slot.x, 0, slot.z) * CFrame.Angles(0, (slot.x * 0.37) % 1, 0)
	local logCol = tier >= 2 and tint(WOOD, 0.25) or WOOD
	for _, rot in ipairs({ 0, PI / 3, -PI / 3 }) do
		mk(model, base * CFrame.Angles(0, rot, 0) * CFrame.new(0, 1.9, 0) * CFrame.Angles(0, 0, 0.9), Vector3.new(0.7, 5.2, 0.7), logCol, Enum.Material.Wood)
		mk(model, base * CFrame.Angles(0, rot, 0) * CFrame.new(0, 1.9, 0) * CFrame.Angles(0, 0, -0.9), Vector3.new(0.7, 5.2, 0.7), logCol, Enum.Material.Wood)
	end
	mk(model, base * CFrame.new(0, 1.7, 0), Vector3.new(4.4, 0.5, 0.5), WOOD_DARK, Enum.Material.Wood)
	for i = 0, 5 do
		local a = i / 6 * PI * 2
		local tip = mk(model, base * CFrame.new(math.cos(a) * 2.2, 2.5, math.sin(a) * 2.2) * CFrame.Angles(0, -a, math.pi / 2 - 0.7), Vector3.new(0.4, 1.2, 0.4), tier >= 2 and IRON_LIGHT or tint(WOOD, 0.1), tier >= 2 and Enum.Material.Metal or Enum.Material.Wood)
		tip.Shape = Enum.PartType.Block
	end
end

---------------------------------------------------------------- stations

local function buildHearth(model, origin, slot, tier)
	local base = origin * CFrame.new(slot.x, 0, slot.z)
	for i = 0, 9 do
		local a = i / 10 * PI * 2
		mk(model, base * CFrame.new(math.cos(a) * 2.6, 0.6, math.sin(a) * 2.6) * CFrame.Angles(0, -a, 0), Vector3.new(1.3, 1.2, 1.1), STONE_DARK, Enum.Material.Slate)
	end
	local ember = mk(model, base * CFrame.new(0, 0.5, 0), Vector3.new(3.8, 0.4, 3.8), Color3.fromRGB(255, 120, 50), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, CFrame = base * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, PI / 2), Size = Vector3.new(0.3, 3.6, 3.6) })
	if not PREVIEW then
		local f = Instance.new("Fire")
		f.Size = tier >= 2 and 8 or 6
		f.Heat = 10
		f.Parent = ember
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 160, 80)
		l.Range = tier >= 2 and 26 or 22
		l.Brightness = 1.2
		l.Shadows = true
		l.Parent = ember
	end
	-- cooking pot on a tripod
	for i = 0, 2 do
		local a = i / 3 * PI * 2
		mk(model, base * CFrame.new(math.cos(a) * 0.9, 2.2, math.sin(a) * 0.9) * CFrame.Angles(math.sin(a) * 0.35, 0, -math.cos(a) * 0.35), Vector3.new(0.18, 4.6, 0.18), IRON, Enum.Material.Metal)
	end
	mk(model, base * CFrame.new(0, 2.5, 0), Vector3.new(1.6, 1.2, 1.6), IRON, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
	if tier >= 2 then
		-- herb bundles and bedrolls
		for i = 1, 4 do
			local a = i / 4 * PI * 2 + 0.4
			mk(model, base * CFrame.new(math.cos(a) * 4.6, 1.4, math.sin(a) * 4.6), Vector3.new(0.6, 1.4, 0.6), Color3.fromRGB(96, 140, 76), Enum.Material.Grass)
			mk(model, base * CFrame.new(math.cos(a + 0.8) * 5, 0.3, math.sin(a + 0.8) * 5) * CFrame.Angles(0, -a, 0), Vector3.new(3.4, 0.6, 1.4), FELT_PALE, Enum.Material.Fabric)
		end
	end
end

local function buildStorage(model, origin, slot, tier)
	local base = origin * CFrame.new(slot.x, 0, slot.z)
	local function crate(x, y, z, s, rot)
		mk(model, base * CFrame.new(x, y + s / 2, z) * CFrame.Angles(0, rot or 0, 0), Vector3.new(s, s, s), WOOD, Enum.Material.WoodPlanks)
		mk(model, base * CFrame.new(x, y + s / 2, z) * CFrame.Angles(0, rot or 0, 0), Vector3.new(s + 0.12, 0.3, s + 0.12), IRON, Enum.Material.Metal)
	end
	crate(0, 0, 0, 2.4, 0.1)
	mk(model, base * CFrame.new(2.4, 1.0, 0.3), Vector3.new(2.6, 2, 1.8), WOOD_DARK, Enum.Material.WoodPlanks)
	mk(model, base * CFrame.new(2.4, 2.1, 0.3), Vector3.new(2.7, 0.35, 1.9), IRON, Enum.Material.Metal)
	mk(model, base * CFrame.new(-2.5, 0.7, 0), Vector3.new(1.8, 1.4, 1.8), Color3.fromRGB(150, 120, 80), Enum.Material.Fabric, { Shape = Enum.PartType.Ball })
	if tier >= 2 then
		crate(-0.3, 2.4, 0.2, 1.8, 0.4)
		crate(0, 0, 3, 2.2, 0.2)
		mk(model, base * CFrame.new(0, 6.2, 1.5), Vector3.new(8, 0.4, 7), WOOD_DARK, Enum.Material.WoodPlanks, { CFrame = base * CFrame.new(0, 6.4, 1.5) * CFrame.Angles(-0.12, 0, 0) })
		for _, p in ipairs({ { -3.8, -1.8 }, { 3.8, -1.8 }, { -3.8, 4.6 }, { 3.8, 4.6 } }) do
			mk(model, base * CFrame.new(p[1], 3.1, p[2]), Vector3.new(0.4, 6.2, 0.4), WOOD_DARK, Enum.Material.Wood)
		end
	end
	if tier >= 3 then
		for i = 0, 2 do
			crate(-4.5 + i * 2.5, 0, -3, 2.3, i * 0.2)
			crate(-3.3 + i * 2.5, 2.3, -3, 1.9, 0.5)
		end
	end
end

local function buildArmory(model, origin, slot, tier)
	local base = origin * CFrame.new(slot.x, 0, slot.z)
	-- anvil on a stump
	mk(model, base * CFrame.new(-3, 0.9, 0), Vector3.new(1.8, 1.8, 1.8), WOOD_DARK, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder, CFrame = base * CFrame.new(-3, 0.9, 0) * CFrame.Angles(0, 0, PI / 2), Size = Vector3.new(1.8, 1.9, 1.9) })
	mk(model, base * CFrame.new(-3, 2.1, 0), Vector3.new(2.6, 0.7, 1.1), IRON, Enum.Material.Metal)
	mk(model, base * CFrame.new(-3, 1.8, 0), Vector3.new(1.0, 0.7, 0.8), IRON, Enum.Material.Metal)
	mk(model, base * CFrame.new(-4.4, 2.15, 0), Vector3.new(0.9, 0.35, 0.6), IRON, Enum.Material.Metal)
	-- the forge
	local forge = mk(model, base * CFrame.new(2.5, 1.2, -0.5), Vector3.new(3, 2.4, 2.4), STONE_DARK, Enum.Material.Cobblestone)
	local coals = mk(model, base * CFrame.new(2.5, 2.45, -0.5), Vector3.new(2.2, 0.3, 1.8), Color3.fromRGB(255, 110, 40), Enum.Material.Neon)
	if not PREVIEW then
		local f = Instance.new("Fire")
		f.Size = tier >= 2 and 5 or 3
		f.Heat = 8
		f.Parent = coals
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 130, 60)
		l.Range = 12
		l.Brightness = 0.8
		l.Parent = coals
	end
	mk(model, base * CFrame.new(2.5, 4.4, 0.4), Vector3.new(1.2, 4, 1.2), STONE_DARK, Enum.Material.Cobblestone) -- chimney
	-- weapon rack on the back
	mk(model, base * CFrame.new(0, 3, 3.3), Vector3.new(7, 0.35, 0.35), WOOD_DARK, Enum.Material.Wood)
	mk(model, base * CFrame.new(0, 1.2, 3.3), Vector3.new(7, 0.35, 0.35), WOOD_DARK, Enum.Material.Wood)
	for i = -2, 2 do
		mk(model, base * CFrame.new(i * 1.3, 2.1, 3.3), Vector3.new(0.22, 3.2, 0.22), i % 2 == 0 and WOOD or IRON_LIGHT, i % 2 == 0 and Enum.Material.Wood or Enum.Material.Metal)
	end
	if tier >= 2 then
		mk(model, base * CFrame.new(-1, 5.5, 3.4), Vector3.new(4, 2.4, 0.15), FELT, Enum.Material.Fabric)
		mk(model, base * CFrame.new(5.2, 1.5, 1), Vector3.new(1.2, 3, 1.2), IRON, Enum.Material.DiamondPlate)
	end
end

---------------------------------------------------------------- the whole fort's fixed parts

function Fort.buildStatic(origin, parent)
	PREVIEW = false
	local m = Instance.new("Model")
	m.Name = "Static"
	-- footing and floor
	mk(m, origin * CFrame.new(0, -1.5, 0), Vector3.new(Fort.W + 4.4, 3, Fort.D + 4.4), STONE_DARK, Enum.Material.Slate)
	mk(m, origin * CFrame.new(0, 0.1, 0), Vector3.new(Fort.W + 1.6, 0.3, Fort.D + 1.6), Color3.fromRGB(150, 132, 108), Enum.Material.Cobblestone)
	-- gatehouse: sandstone pillars and a carved lintel over the gate, with two long felt banners
	local gz = -Fort.D / 2
	for _, sgn in ipairs({ -1, 1 }) do
		mk(m, origin * CFrame.new(sgn * 5.4, Fort.H / 2 + 1, gz), Vector3.new(2.6, Fort.H + 2, 3.2), SANDSTONE, Enum.Material.Sandstone)
		mk(m, origin * CFrame.new(sgn * 5.4, Fort.H + 2.4, gz), Vector3.new(3.2, 0.8, 3.8), tint(SANDSTONE, 0.15), Enum.Material.Sandstone)
		mk(m, origin * CFrame.new(sgn * 5.4, Fort.H - 2.2, gz - 1.7), Vector3.new(1.6, 6, 0.08), FELT, Enum.Material.Fabric, { Name = "Banner", CanCollide = false })
		mk(m, origin * CFrame.new(sgn * 5.4, Fort.H - 4.4, gz - 1.74), Vector3.new(0.9, 0.9, 0.06), Color3.fromRGB(240, 200, 90), Enum.Material.Neon, { CanCollide = false, Transparency = 0.2 })
	end
	mk(m, origin * CFrame.new(0, Fort.H + 1.4, gz), Vector3.new(13.4, 1.6, 3.4), tint(SANDSTONE, 0.1), Enum.Material.Sandstone)
	mk(m, origin * CFrame.new(0, Fort.H + 2.6, gz), Vector3.new(4, 1.4, 3), FELT, Enum.Material.Sandstone, { Color = tint(SANDSTONE, 0.3) })
	-- a flagstone path from the gate
	for i = 1, 6 do
		mk(m, origin * CFrame.new(0 + math.sin(i) * 0.5, 0.15, -Fort.D / 2 - 1 - i * 2.4) * CFrame.Angles(0, i * 0.4, 0), Vector3.new(3.4, 0.3, 2.2), STONE, Enum.Material.Slate)
	end
	-- braziers inside
	local bxs, bzs = Fort.W / 2 - 3, Fort.D / 2
	for _, p in ipairs({ { -bxs, -bzs * 0.64 }, { bxs, -bzs * 0.64 }, { -bxs, 0 }, { bxs, 0 }, { -Fort.W * 0.19, bzs * 0.78 }, { Fort.W * 0.19, bzs * 0.78 } }) do
		local legCF = origin * CFrame.new(p[1], 0, p[2])
		for i = 0, 2 do
			local a = i / 3 * PI * 2
			mk(m, legCF * CFrame.new(math.cos(a) * 0.5, 1.2, math.sin(a) * 0.5) * CFrame.Angles(math.sin(a) * 0.2, 0, -math.cos(a) * 0.2), Vector3.new(0.2, 2.6, 0.2), IRON, Enum.Material.Metal)
		end
		local bowl = mk(m, legCF * CFrame.new(0, 2.6, 0), Vector3.new(1.4, 0.5, 1.4), IRON, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CFrame = legCF * CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, PI / 2), Size = Vector3.new(0.5, 1.5, 1.5) })
		local f = Instance.new("Fire")
		f.Size = 4
		f.Heat = 6
		f.Parent = bowl
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 170, 90)
		l.Range = 16
		l.Brightness = 0.75
		l.Parent = bowl
	end
	-- sign at the gate
	mk(m, origin * CFrame.new(-7.5, 3.2, -Fort.D / 2 - 3.5), Vector3.new(0.4, 6.4, 0.4), WOOD_DARK, Enum.Material.Wood)
	local sign = mk(m, origin * CFrame.new(-7.5, 5.8, -Fort.D / 2 - 3.5), Vector3.new(5, 1.6, 0.3), WOOD, Enum.Material.WoodPlanks)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(400, 128)
	gui.Parent = sign
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 1, 0)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.Fondamento
	t.TextScaled = true
	t.Text = "THE OLD WAYSTATION"
	t.TextColor3 = Color3.fromRGB(240, 222, 180)
	t.Parent = gui
	-- the war bell: ring it to call the next round early
	local bx, bz = Fort.W * 0.3, -(Fort.D / 2 - 4)
	for _, sx in ipairs({ -1, 1 }) do
		mk(m, origin * CFrame.new(bx + sx * 1.6, 3, bz), Vector3.new(0.5, 6, 0.5), WOOD_DARK, Enum.Material.Wood)
	end
	mk(m, origin * CFrame.new(bx, 6, bz), Vector3.new(4, 0.5, 0.6), WOOD_DARK, Enum.Material.Wood)
	mk(m, origin * CFrame.new(bx, 4.6, bz), Vector3.new(1.8, 2, 1.8), Color3.fromRGB(176, 140, 60), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CFrame = origin * CFrame.new(bx, 4.6, bz) * CFrame.Angles(0, 0, PI / 2), Size = Vector3.new(2, 1.8, 1.8) })
	mk(m, origin * CFrame.new(bx, 5.7, bz), Vector3.new(1, 1, 1), Color3.fromRGB(176, 140, 60), Enum.Material.Metal, { Shape = Enum.PartType.Ball })
	mk(m, origin * CFrame.new(bx, 3.4, bz), Vector3.new(0.5, 0.5, 0.5), IRON, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
	mk(m, origin * CFrame.new(bx, 3, bz), Vector3.new(1, 1, 1), IRON, Enum.Material.Metal, { Name = "BellAnchor", Transparency = 1, CanCollide = false })
	m.Parent = parent
	return m
end

---------------------------------------------------------------- public: build one slot at one tier

-- Returns a Model (anchored parts). For walls and doors a part named "Hit" is added: an invisible box
-- the monsters collide with (turned on only while the structure stands).
-- Real 3D meshes. The server sets Fort.meshProvider (name -> fresh MeshPart or nil). When a mesh is
-- available it is shown and the block parts underneath turn invisible but keep their collision, so
-- walking, shooting and monster blocking all stay exactly as before. Previews stay see-through blocks.
Fort.meshProvider = nil

local function dress(model, meshName, cf, size, tiles)
	if PREVIEW or not Fort.meshProvider then
		return false
	end
	local mesh = Fort.meshProvider(meshName)
	if not mesh then
		return false
	end
	tiles = tiles or 1
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Hit" then
			d.Transparency = 1
			d.CastShadow = false
		end
	end
	-- long pieces are several tiles side by side, so the texture is not stretched
	local tileW = size.X / tiles
	for i = 1, tiles do
		local m = (i == 1) and mesh or mesh:Clone()
		m.Name = "Mesh"
		m.Size = Vector3.new(tileW + 0.15, size.Y, size.Z)
		m.CFrame = cf * CFrame.new(-size.X / 2 + tileW * (i - 0.5), 0, 0)
		m.Anchored = true
		m.CanCollide = false
		m.CanQuery = false
		m.CanTouch = false
		m.Parent = model
	end
	return true
end

function Fort.build(slot, tier, origin, opts)
	PREVIEW = opts and opts.preview == true
	rngSeed = (slot.x * 131 + slot.z * 17 + 7) % 2147483648
	local model = Instance.new("Model")
	model.Name = slot.id
	local kind = slot.kind
	if kind == "Wall" then
		local base = Fort.slotCFrame(slot, origin)
		if tier == 0 then
			wallRubble(model, base, slot.w)
		elseif tier == 1 then
			wallPalisade(model, base, slot.w, slot.window)
		else
			wallStone(model, base, slot.w, slot.window, tier)
		end
		if tier >= 1 then
			local thick = tier == 1 and 1.8 or 2.4
			local tiles = math.max(1, math.floor(slot.w / (tier == 1 and 10 or 9) + 0.5))
			local dressed = dress(model, tier == 1 and "PalisadeWall" or "StoneWall", base * CFrame.new(0, Fort.H / 2, 0), Vector3.new(slot.w + 0.4, Fort.H, thick), tiles)
			if dressed and tier == 3 then
				-- ironbound: dark iron straps across both faces of the stone
				for _, y in ipairs({ 2.2, 7.6 }) do
					for _, side in ipairs({ -1, 1 }) do
						mk(model, base * CFrame.new(0, y, side * (thick / 2 + 0.05)), Vector3.new(slot.w + 0.2, 0.5, 0.12), IRON, Enum.Material.Metal, { CanCollide = false })
					end
				end
			end
		end
		local hit = Instance.new("Part")
		hit.Name = "Hit"
		hit.Size = Vector3.new(slot.w, Fort.H, Fort.T + 0.6)
		hit.CFrame = base * CFrame.new(0, Fort.H / 2, 0)
		hit.Transparency = 1
		hit.Anchored = true
		hit.CanCollide = false
		hit.CanQuery = false
		hit.CanTouch = false
		hit.Parent = model
	elseif kind == "Door" then
		local base = Fort.slotCFrame(slot, origin)
		buildDoor(model, base, tier)
		local hit = Instance.new("Part")
		hit.Name = "Hit"
		hit.Size = Vector3.new(8.4, 8.2, Fort.T + 0.6)
		hit.CFrame = base * CFrame.new(0, 4.1, 0)
		hit.Transparency = 1
		hit.Anchored = true
		hit.CanCollide = false
		hit.CanQuery = false
		hit.CanTouch = false
		hit.Parent = model
	elseif kind == "Floor2" then
		buildFloor2(model, origin)
	elseif kind == "Roof" then
		buildRoof(model, origin)
	elseif kind == "Platform" then
		buildPlatform(model, origin, slot, tier)
	elseif kind == "Turret" then
		buildTurret(model, origin, slot, tier)
	elseif kind == "Barricade" then
		buildBarricade(model, origin, slot, tier)
		if tier >= 1 then
			local base = origin * CFrame.new(slot.x, 0, slot.z) * CFrame.Angles(0, (slot.x * 0.37) % 1, 0)
			dress(model, "Barricade", base * CFrame.new(0, 1.6, 0), Vector3.new(5.6, 3.2, 2.4))
		end
	elseif kind == "Hearth" then
		buildHearth(model, origin, slot, tier)
	elseif kind == "Storage" then
		buildStorage(model, origin, slot, tier)
	elseif kind == "Armory" then
		buildArmory(model, origin, slot, tier)
	end
	if PREVIEW then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "Hit" then
				d.Transparency = math.max(d.Transparency, 0.55)
				d.CanCollide = false
				if d.Material ~= Enum.Material.Neon then
					d.Material = Enum.Material.ForceField
				end
			end
		end
	end
	PREVIEW = false
	return model
end

return Fort
