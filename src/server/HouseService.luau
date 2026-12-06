-- Night 2: the Merchant's House. A dark wooden house built by a Russian trader a
-- hundred years ago, east of the second camp. The shaman's bronze mirror (toli) is
-- hidden inside, and the house does not give it up easily.
--
--   Task 1  Foyer: the front door slams and locks behind you. A torn diary page
--           names the hour the house died. Set the grandfather clock to it; a
--           brass key drops out.
--   Task 2  Study: the brass key opens the study. Four crooked paintings hide one
--           digit each. A note in the living-room fireplace gives their order.
--           Enter the code on the bookshelf lock and the shelf slides away.
--   Task 3  Secret room: take the three curse relics and lay them on the pedestal.
--           The mirror is yours, and the front door unlocks.
--
-- Everything is decided here on the server: clients only send a keypad code,
-- which is checked (and rate-limited) against the real answer.
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local HouseService = {}

local S, Config, Util
local rng = Random.new()

local CAMP = 2
local W2, D2, WALL_H = 20, 18, 11 -- half width (x), half depth (z), wall height
local DOOR_W, DOOR_H = 5, 8

local C = {
	wall = Color3.fromRGB(98, 80, 64), -- dark taupe planks
	inner = Color3.fromRGB(60, 47, 38),
	floor = Color3.fromRGB(56, 42, 32),
	beam = Color3.fromRGB(36, 27, 21), -- pine cone
	roof = Color3.fromRGB(40, 38, 42),
	stone = Color3.fromRGB(92, 86, 80),
	fabric = Color3.fromRGB(96, 30, 32),
	brass = Color3.fromRGB(176, 140, 70),
}

local house -- { model, cf, zones = {}, ... }
local state = {}
local doors = {}
local handlers = {} -- "Action|Object" -> handler (used by the Studio test hook)

---------------------------------------------------------------- building helpers

local function P(name, localCf, size, color, material, props)
	local p = Util.part({
		Name = name,
		CFrame = house.cf * localCf,
		Size = size,
		Color = color or C.inner,
		Material = material or Enum.Material.WoodPlanks,
		CanCollide = true,
		Parent = (props and props.Parent) or house.model,
	})
	if props then
		for k, v in pairs(props) do
			if k ~= "Parent" then
				p[k] = v
			end
		end
	end
	return p
end

local function at(x, y, z, yaw)
	return CFrame.new(x, y, z) * CFrame.Angles(0, yaw or 0, 0)
end

-- straight wall along x (fixed z) or along z (fixed x), with door gaps
local function wall(axis, fixed, from, to, gaps, color, material)
	gaps = gaps or {}
	table.sort(gaps, function(a, b)
		return a[1] < b[1]
	end)
	local function seg(a, b, y0, y1)
		if b - a < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local mid, len = (a + b) / 2, b - a
		if axis == "x" then
			P("Wall", at(mid, (y0 + y1) / 2, fixed), Vector3.new(len, y1 - y0, 1), color or C.wall, material)
		else
			P("Wall", at(fixed, (y0 + y1) / 2, mid), Vector3.new(1, y1 - y0, len), color or C.wall, material)
		end
	end
	local cursor = from
	for _, g in ipairs(gaps) do
		local a, b = g[1] - g[2] / 2, g[1] + g[2] / 2
		seg(cursor, a, 0, WALL_H)
		seg(a, b, g[3] or DOOR_H, WALL_H)
		cursor = b
	end
	seg(cursor, to, 0, WALL_H)
end

local function sound(id, parent, volume)
	return Util.playSound(id, parent, volume or 0.8)
end

local function notifyAll(text, kind)
	S.Remotes.get("Notify"):FireAllClients(text, kind or "info")
end

local function prompt(parent, action, object, hold, key, onTrigger)
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText = action
	pr.ObjectText = object or ""
	pr.HoldDuration = hold or 0
	pr.MaxActivationDistance = 8
	pr.RequiresLineOfSight = false
	if key then
		pr.KeyboardKeyCode = key
		pr.GamepadKeyCode = Enum.KeyCode.ButtonY
	end
	pr.Parent = parent
	pr.Triggered:Connect(function(player)
		if S.PlayerService.isActive(player) then
			onTrigger(player, pr)
		end
	end)
	handlers[action .. "|" .. (object or "")] = function(player)
		onTrigger(player, pr)
	end
	return pr
end

-- clues with a key replace the earlier clue of the same key (so the list stays short)
local function addClue(text, key)
	state.clues = state.clues or {}
	local replaced = false
	if key then
		for _, c in ipairs(state.clues) do
			if c.key == key then
				c.text = text
				replaced = true
				break
			end
		end
	end
	if not replaced then
		table.insert(state.clues, { key = key, text = text })
	end
	local lines = {}
	for _, c in ipairs(state.clues) do
		table.insert(lines, c.text)
	end
	S.State:SetAttribute("HouseClues", table.concat(lines, "\n"))
end

local function setStage(n)
	state.stage = n
	S.State:SetAttribute("HouseStage", n)
end

-- Animate a whole model between two pivots (server tween, replicated)
local function glide(model, toCf, time, style)
	local v = Instance.new("CFrameValue")
	v.Value = model:GetPivot()
	v.Changed:Connect(function(cf)
		model:PivotTo(cf)
	end)
	local tw = TweenService:Create(v, TweenInfo.new(time or 0.6, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = toCf })
	tw:Play()
	tw.Completed:Connect(function()
		v:Destroy()
	end)
end

local function light(parent, color, range, brightness, flicker)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = true
	l.Parent = parent
	if flicker then
		l:SetAttribute("Base", brightness)
		CollectionService:AddTag(l, "HouseFlicker")
	end
	CollectionService:AddTag(l, "HouseLight")
	return l
end

---------------------------------------------------------------- doors

-- A hinged door. axis "x": the wall runs along x, door spans +x from the hinge.
-- axis "z": the wall runs along z, door spans +z from the hinge.
local function makeDoor(id, hinge, axis, width, swing, opts)
	opts = opts or {}
	local yaw = (axis == "z") and -math.pi / 2 or 0
	local hingeCf = house.cf * CFrame.new(hinge) * CFrame.Angles(0, yaw, 0)
	local model = Instance.new("Model")
	model.Name = "Door_" .. id
	local offset = CFrame.new(width / 2, DOOR_H / 2 - 0.05, 0)
	local panel = Util.part({
		Name = "Panel",
		CFrame = hingeCf * offset,
		Size = Vector3.new(width - 0.15, DOOR_H - 0.15, opts.front and 0.6 or 0.35),
		Color = opts.front and Color3.fromRGB(52, 36, 26) or Color3.fromRGB(66, 48, 36),
		Material = Enum.Material.WoodPlanks,
		CanCollide = true,
		Parent = model,
	})
	-- raised frame panels and a brass knob
	for k = -1, 1, 2 do
		Util.part({ Name = "Inset", CFrame = panel.CFrame * CFrame.new(0, k * 1.8, 0), Size = Vector3.new(width - 1.4, 2.8, (opts.front and 0.6 or 0.35) + 0.1), Color = Color3.fromRGB(48, 34, 26), Material = Enum.Material.Wood, CanCollide = false, Parent = model })
	end
	Util.part({ Name = "Knob", Shape = Enum.PartType.Ball, CFrame = panel.CFrame * CFrame.new(width / 2 - 0.7, -0.4, 0), Size = Vector3.new(0.45, 0.45, (opts.front and 0.9 or 0.7)), Color = C.brass, Material = Enum.Material.Metal, CanCollide = false, Parent = model })
	if opts.front then
		-- iron straps on the reinforced front door
		for k = -1, 1 do
			Util.part({ Name = "Strap", CFrame = panel.CFrame * CFrame.new(0, k * 2.6, 0), Size = Vector3.new(width - 0.3, 0.35, 0.75), Color = Color3.fromRGB(30, 30, 32), Material = Enum.Material.Metal, CanCollide = false, Parent = model })
		end
	end
	model.PrimaryPart = panel
	model.Parent = house.model
	local door = {
		id = id,
		model = model,
		closed = hingeCf * offset,
		open = hingeCf * CFrame.Angles(0, swing * math.rad(100), 0) * offset,
		isOpen = false,
		locked = opts.locked or false,
		key = opts.key,
		lockText = opts.lockText,
		busy = false,
	}
	door.prompt = prompt(panel, "Open", opts.label or "Door", 0, nil, function(player)
		HouseService.useDoor(door, player)
	end)
	door.prompt.MaxActivationDistance = 6
	doors[id] = door
	return door
end

function HouseService.setDoor(door, open, slam)
	if door.isOpen == open then
		return
	end
	door.isOpen = open
	door.prompt.ActionText = open and "Close" or "Open"
	glide(door.model, open and door.open or door.closed, slam and 0.18 or 0.7, slam and Enum.EasingStyle.Quad or Enum.EasingStyle.Sine)
	if slam then
		sound(Config.Sounds.DoorSlam, door.model.PrimaryPart, 1)
	else
		sound(Config.Sounds.Creak, door.model.PrimaryPart, 0.5)
	end
end

function HouseService.useDoor(door, player)
	if door.busy then
		return
	end
	door.busy = true
	task.delay(0.8, function()
		door.busy = false
	end)
	if door.locked then
		if door.key and state.keys and state.keys[door.key] then
			door.locked = false
			notifyAll(player.DisplayName .. " unlocked the " .. door.lockName .. " with the " .. (door.keyName or door.key) .. ".", "good")
			if door.onUnlock then
				door.onUnlock()
			end
		else
			S.Remotes.get("Notify"):FireClient(player, door.lockText or "It's locked.", "warn")
			sound(Config.Sounds.Creak, door.model.PrimaryPart, 0.4)
			return
		end
	end
	HouseService.setDoor(door, not door.isOpen)
end

---------------------------------------------------------------- the house

local function buildShell()
	local cf = house.cf
	local solid = Workspace:FindFirstChild("MapSolid")
	if not solid then
		solid = Instance.new("Folder")
		solid.Name = "MapSolid"
		solid.Parent = Workspace
	end
	-- clear any dune that pokes into the house
	Workspace.Terrain:FillBlock(cf * CFrame.new(0, 14, -3), Vector3.new(W2 * 2 + 8, 26, D2 * 2 + 20), Enum.Material.Air)
	-- stone plinth (in MapSolid: grey stone, so the worm can't rise under the house)
	Util.part({ Name = "HousePlinth", CFrame = cf * CFrame.new(0, -2.5, -3), Size = Vector3.new(W2 * 2 + 2, 5, D2 * 2 + 9), Color = C.stone, Material = Enum.Material.Cobblestone, CanCollide = true, Parent = solid })
	-- floorboards: whole house plus the porch
	P("Floor", at(0, 0.2, 0), Vector3.new(W2 * 2, 0.4, D2 * 2), C.floor, Enum.Material.WoodPlanks)
	P("Porch", at(0, 0.2, -D2 - 3.5), Vector3.new(22, 0.4, 7), C.floor, Enum.Material.WoodPlanks)
	for i = 1, 3 do
		P("Step", at(0, -0.6 * i + 0.1, -D2 - 7 - i * 1.1), Vector3.new(8, 0.6, 1.2), C.floor, Enum.Material.WoodPlanks)
	end
	-- porch roof on two posts, with a railing
	for _, x in ipairs({ -10, 10 }) do
		P("PorchPost", at(x, 4.5, -D2 - 6.5), Vector3.new(0.8, 9, 0.8), C.beam, Enum.Material.Wood)
		P("Rail", at(x / 2 + (x > 0 and 2.5 or -2.5), 2.4, -D2 - 6.6), Vector3.new(7, 0.4, 0.3), C.beam, Enum.Material.Wood)
	end
	P("PorchRoof", at(0, 9.4, -D2 - 3.8) * CFrame.Angles(math.rad(12), 0, 0), Vector3.new(23, 0.5, 8.5), C.roof, Enum.Material.Slate)
	-- a hanging oil lamp by the door: the only warm light for a mile
	P("LampChain", at(3.6, 8.2, -D2 - 2.2), Vector3.new(0.1, 1.6, 0.1), C.beam, Enum.Material.Metal, { CanCollide = false })
	local porchLamp = P("PorchLamp", at(3.6, 7, -D2 - 2.2), Vector3.new(0.7, 1, 0.7), Color3.fromRGB(255, 190, 110), Enum.Material.Neon, { CanCollide = false })
	light(porchLamp, Color3.fromRGB(255, 170, 90), 22, 1.6, true)

	-- exterior walls; the front door is in the middle of the front (-Z) wall
	wall("x", -D2, -W2, W2, { { 0, DOOR_W } })
	wall("x", D2, -W2, W2, {})
	wall("z", -W2, -D2, D2, {})
	wall("z", W2, -D2, D2, {})
	-- interior walls (rooms on a 3 x 3 grid)
	wall("x", -4, -6, 6, { { 0, 6, 9 } }, C.inner) -- foyer to hallway: wide archway
	wall("x", -4, 6, W2, {}, C.inner) -- kitchen | study
	wall("x", 6, -W2, -6, {}, C.inner) -- living | dining
	wall("x", 6, 6, W2, { { 13, 6 } }, C.inner) -- study | secret room (the bookshelf fills the gap)
	wall("z", -6, -D2, -4, { { -11, DOOR_W } }, C.inner) -- foyer | living
	wall("z", -6, -4, 6, {}, C.inner)
	wall("z", -6, 6, D2, { { 12, DOOR_W } }, C.inner) -- hallway | dining
	wall("z", 6, -D2, -4, { { -11, DOOR_W } }, C.inner) -- foyer | kitchen
	wall("z", 6, -4, 6, { { 1, DOOR_W } }, C.inner) -- hallway | study (locked)
	wall("z", 6, 6, D2, {}, C.inner) -- hallway | secret room: no way through
	-- the secret room is lined with old stone
	for _, s in ipairs({ { "x", 17.4, 6.6, 19.4 }, { "z", 19.4, 6.6, 17.4 }, { "z", 6.6, 6.6, 17.4 } }) do
		if s[1] == "x" then
			P("StoneLining", at((s[3] + s[4]) / 2, WALL_H / 2, s[2]), Vector3.new(s[4] - s[3], WALL_H, 0.3), C.stone, Enum.Material.Cobblestone, { CanCollide = false })
		else
			P("StoneLining", at(s[2], WALL_H / 2, (s[3] + s[4]) / 2), Vector3.new(0.3, WALL_H, s[4] - s[3]), C.stone, Enum.Material.Cobblestone, { CanCollide = false })
		end
	end

	-- dark corner and mid beams outside, so the walls never look flat
	for _, x in ipairs({ -W2, -6, 6, W2 }) do
		for _, z in ipairs({ -D2, D2 }) do
			P("Beam", at(x, WALL_H / 2, z), Vector3.new(1.4, WALL_H + 0.4, 1.4), C.beam, Enum.Material.Wood)
		end
	end
	for _, z in ipairs({ -4, 6 }) do
		for _, x in ipairs({ -W2, W2 }) do
			P("Beam", at(x, WALL_H / 2, z), Vector3.new(1.4, WALL_H + 0.4, 1.4), C.beam, Enum.Material.Wood)
		end
	end
	-- ceiling and rafters
	P("Ceiling", at(0, WALL_H + 0.2, 0), Vector3.new(W2 * 2, 0.4, D2 * 2), C.beam, Enum.Material.WoodPlanks)
	for z = -D2 + 3, D2 - 3, 4 do
		P("Rafter", at(0, WALL_H - 0.4, z), Vector3.new(W2 * 2 - 1, 0.7, 0.6), C.beam, Enum.Material.Wood, { CanCollide = false })
	end

	-- steep pitched roof, slate shingles, gable ends
	local rise, run = 9, D2 + 1.5
	local len = math.sqrt(rise * rise + run * run)
	local ang = math.atan2(rise, run)
	for side = -1, 1, 2 do
		P("Roof", at(0, WALL_H + rise / 2 + 0.4, side * run / 2) * CFrame.Angles(side * ang, 0, 0), Vector3.new(W2 * 2 + 3, 0.6, len), C.roof, Enum.Material.Slate)
	end
	P("Ridge", at(0, WALL_H + rise + 0.5, 0), Vector3.new(W2 * 2 + 3.4, 0.7, 0.9), C.beam, Enum.Material.Wood)
	for _, x in ipairs({ -W2, W2 }) do
		for side = -1, 1, 2 do
			local g = Instance.new("WedgePart")
			g.Anchored = true
			g.Size = Vector3.new(1, rise, D2)
			g.CFrame = house.cf * at(x, WALL_H + rise / 2, -side * D2 / 2) * CFrame.Angles(0, side == 1 and 0 or math.pi, 0)
			g.Color = C.wall
			g.Material = Enum.Material.WoodPlanks
			g.Parent = house.model
		end
	end
	P("Chimney", at(-13, WALL_H + 7, 6), Vector3.new(3, 12, 3), C.stone, Enum.Material.Cobblestone)

	-- boarded windows: glass behind crooked planks, both faces of the outer walls
	-- (none in the secret room or where furniture stands against the wall)
	local windows = {
		{ "x", -D2, -14 }, { "x", -D2, 13 }, { "z", -W2, -3 }, { "x", D2, -13 },
	}
	for _, w in ipairs(windows) do
		for side = -1, 1, 2 do
			local base
			if w[1] == "x" then
				base = at(w[3], 5.5, w[2] + side * 0.62)
			else
				base = at(w[2] + side * 0.62, 5.5, w[3], math.pi / 2)
			end
			P("Glass", base, Vector3.new(4, 3.6, 0.1), Color3.fromRGB(60, 70, 64), Enum.Material.Glass, { Transparency = 0.35, CanCollide = false })
			P("WindowFrame", base * CFrame.new(0, -2, 0), Vector3.new(4.6, 0.3, 0.3), C.beam, Enum.Material.Wood, { CanCollide = false })
			for k = 1, 3 do
				P("Board", base * CFrame.new(0, -1.2 + k * 0.8, side * 0.12) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-14, 14))), Vector3.new(4.8, 0.55, 0.15), Color3.fromRGB(92, 72, 52), Enum.Material.WoodPlanks, { CanCollide = false })
			end
		end
	end
end

-- invisible room volumes (for scares, shelter and "who is inside")
local ROOMS = {
	{ "Foyer", -6, 6, -D2, -4 },
	{ "Living Room", -W2, -6, -D2, 6 },
	{ "Kitchen", 6, W2, -D2, -4 },
	{ "Hallway", -6, 6, -4, D2 },
	{ "Dining Room", -W2, -6, 6, D2 },
	{ "Study", 6, W2, -4, 6 },
	{ "Secret Room", 6, W2, 6, D2 },
}

local function buildZones()
	house.zones = {}
	local folder = Instance.new("Folder")
	folder.Name = "Rooms"
	folder.Parent = house.model
	for _, r in ipairs(ROOMS) do
		local z = P("RoomZone", at((r[2] + r[3]) / 2, WALL_H / 2, (r[4] + r[5]) / 2), Vector3.new(r[3] - r[2], WALL_H, r[5] - r[4]), C.inner, Enum.Material.SmoothPlastic, { Parent = folder, Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		z:SetAttribute("Room", r[1])
		CollectionService:AddTag(z, "HouseRoom")
		house.zones[r[1]] = z
	end
	-- the hallway scare trigger, halfway down the corridor
	local trig = P("ScareTrigger", at(0, 3, 4), Vector3.new(10, 6, 2), C.inner, Enum.Material.SmoothPlastic, { Parent = folder, Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true })
	trig:SetAttribute("Scare", "Hallway")
	CollectionService:AddTag(trig, "HouseTrigger")
end

---------------------------------------------------------------- furniture

local function candle(cf)
	P("Candle", cf * CFrame.new(0, 0.4, 0), Vector3.new(0.25, 0.8, 0.25), Color3.fromRGB(226, 214, 186), Enum.Material.SmoothPlastic, { CanCollide = false })
	local f = P("Flame", cf * CFrame.new(0, 0.95, 0), Vector3.new(0.16, 0.28, 0.16), Color3.fromRGB(255, 170, 80), Enum.Material.Neon, { CanCollide = false })
	return f
end

local function candelabra(cf)
	P("CandelabraBase", cf * CFrame.new(0, 0.5, 0), Vector3.new(0.3, 1, 0.3), C.brass, Enum.Material.Metal, { CanCollide = false })
	P("CandelabraArm", cf * CFrame.new(0, 1, 0), Vector3.new(1.6, 0.15, 0.15), C.brass, Enum.Material.Metal, { CanCollide = false })
	local f
	for k = -1, 1 do
		f = candle(cf * CFrame.new(k * 0.75, 1.05, 0))
	end
	light(f, Color3.fromRGB(255, 160, 80), 12, 0.9, true)
end

local function table_(cf, w, d, h)
	P("TableTop", cf * CFrame.new(0, h, 0), Vector3.new(w, 0.3, d), Color3.fromRGB(70, 50, 36), Enum.Material.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			P("TableLeg", cf * CFrame.new(sx * (w / 2 - 0.3), h / 2, sz * (d / 2 - 0.3)), Vector3.new(0.3, h, 0.3), Color3.fromRGB(58, 40, 28), Enum.Material.Wood)
		end
	end
end

local function chair(cf, color)
	P("ChairSeat", cf * CFrame.new(0, 1.6, 0), Vector3.new(1.6, 0.25, 1.6), color or Color3.fromRGB(70, 50, 36), Enum.Material.Wood)
	P("ChairBack", cf * CFrame.new(0, 3, 0.7), Vector3.new(1.6, 2.6, 0.2), color or Color3.fromRGB(70, 50, 36), Enum.Material.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			P("ChairLeg", cf * CFrame.new(sx * 0.65, 0.8, sz * 0.65), Vector3.new(0.18, 1.6, 0.18), Color3.fromRGB(50, 36, 26), Enum.Material.Wood, { CanCollide = false })
		end
	end
end

local function bookshelf(cf, w, h, parent)
	local props = parent and { Parent = parent } or nil
	P("Shelf", cf * CFrame.new(0, h / 2, 0), Vector3.new(w, h, 1.4), Color3.fromRGB(52, 38, 28), Enum.Material.Wood, props)
	for row = 1, math.floor(h / 1.8) do
		local y = row * 1.8 - 0.5
		local x = -w / 2 + 0.3
		while x < w / 2 - 0.5 do
			local bw = rng:NextNumber(0.25, 0.5)
			local bh = rng:NextNumber(1, 1.5)
			local col = Color3.fromHSV(rng:NextNumber(0, 1), rng:NextNumber(0.3, 0.6), rng:NextNumber(0.18, 0.35))
			P("Book", cf * CFrame.new(x + bw / 2, y + bh / 2, -0.45) * CFrame.Angles(0, 0, rng:NextNumber() < 0.1 and 0.3 or 0), Vector3.new(bw, bh, 0.9), col, Enum.Material.Fabric, { CanCollide = false, Parent = props and parent or nil })
			x = x + bw + 0.03
		end
	end
end

local function rug(cf, w, d, color)
	P("Rug", cf * CFrame.new(0, 0.42, 0), Vector3.new(w, 0.05, d), color or C.fabric, Enum.Material.Fabric, { CanCollide = false })
end

local function sconce(cf)
	P("Sconce", cf, Vector3.new(0.4, 0.8, 0.4), C.brass, Enum.Material.Metal, { CanCollide = false })
	local f = P("SconceFlame", cf * CFrame.new(0, 0.6, -0.1), Vector3.new(0.18, 0.3, 0.18), Color3.fromRGB(255, 170, 80), Enum.Material.Neon, { CanCollide = false })
	light(f, Color3.fromRGB(255, 150, 70), 12, 0.55, true)
end

-- a portrait whose eyes follow you (the client moves the pupils)
local function portrait(cf)
	P("PortraitFrame", cf, Vector3.new(3.4, 4.2, 0.3), Color3.fromRGB(110, 84, 40), Enum.Material.Wood, { CanCollide = false })
	P("PortraitCanvas", cf * CFrame.new(0, 0, -0.12), Vector3.new(2.8, 3.6, 0.1), Color3.fromRGB(34, 30, 26), Enum.Material.Fabric, { CanCollide = false })
	P("PortraitFace", cf * CFrame.new(0, 0.5, -0.2), Vector3.new(1.4, 1.8, 0.1), Color3.fromRGB(150, 120, 96), Enum.Material.SmoothPlastic, { CanCollide = false })
	P("PortraitCoat", cf * CFrame.new(0, -1.1, -0.2), Vector3.new(2.4, 1.4, 0.1), Color3.fromRGB(26, 24, 28), Enum.Material.Fabric, { CanCollide = false })
	for side = -1, 1, 2 do
		local eye = P("PortraitEye", cf * CFrame.new(side * 0.3, 0.75, -0.27), Vector3.new(0.3, 0.16, 0.05), Color3.fromRGB(220, 214, 200), Enum.Material.SmoothPlastic, { CanCollide = false })
		local pupil = P("PortraitPupil", cf * CFrame.new(side * 0.3, 0.75, -0.31), Vector3.new(0.1, 0.1, 0.04), Color3.fromRGB(10, 10, 10), Enum.Material.SmoothPlastic, { CanCollide = false })
		pupil:SetAttribute("Home", eye.CFrame * CFrame.new(0, 0, -0.04))
		CollectionService:AddTag(pupil, "HousePupil")
	end
end

-- A generated 3D model standing on the floor at a local CFrame (front = -Z), or nil.
local function prop(name, localCf, opts)
	local m = S.Assets.mesh(name)
	if not m then
		return nil
	end
	opts = opts or {}
	if opts.scale then
		m.Size = m.Size * opts.scale
	end
	m.Name = opts.name or name
	m.CFrame = house.cf * localCf * CFrame.new(0, m.Size.Y / 2 + (opts.lift or 0), 0)
	m.CanCollide = opts.collide ~= false
	m.CanQuery = true
	m.Parent = opts.parent or house.model
	if name == "Candelabra" then
		-- the mesh carries no light of its own: a warm candle glow just above it
		local glow = P("CandleGlow", localCf * CFrame.new(0, m.Size.Y + 0.2 + (opts.lift or 0), 0), Vector3.new(0.2, 0.2, 0.2), Color3.fromRGB(255, 170, 80), Enum.Material.Neon, { CanCollide = false, CanQuery = false, Transparency = 1 })
		light(glow, Color3.fromRGB(255, 160, 80), 16, 1.1, true)
	end
	return m
end

-- against a wall: push the model out from the wall by half its depth
local function onWall(name, x, z, yaw, opts)
	local m = S.Assets.mesh(name)
	if not m then
		return nil
	end
	local depth = m.Size.Z * ((opts and opts.scale) or 1)
	m:Destroy()
	local out = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(0, 0, -1))
	return prop(name, at(x + out.X * depth / 2, 0, z + out.Z * depth / 2, yaw), opts)
end

local function furnish()
	local wood = Color3.fromRGB(70, 50, 36)
	-- rooms are kept sparse on purpose: a few real pieces, deep shadows between them

	---- Foyer: torn carpet, coat rack, a small round table with the diary, two sconces
	rug(at(0, 0, -11), 4, 12, Color3.fromRGB(110, 26, 28))
	P("CoatRack", at(-4.6, 3.2, -16.6), Vector3.new(0.3, 6.4, 0.3), C.beam, Enum.Material.Wood)
	for k = 1, 3 do
		P("CoatHook", at(-4.6, 6, -16.6) * CFrame.Angles(0, k * 2.1, 0) * CFrame.new(0, 0, -0.5), Vector3.new(0.12, 0.12, 1), C.brass, Enum.Material.Metal, { CanCollide = false })
	end
	local side = prop("SideTable", at(4.4, 0.4, -7))
	if side then
		house.diaryAt = at(4.4, 0.4 + side.Size.Y + 0.05, -7)
	else
		table_(at(4.4, 0, -7), 1.4, 2.4, 2.6)
		house.diaryAt = at(4.4, 2.9, -7)
	end
	sconce(at(-5.4, 6.5, -12, math.pi / 2))
	sconce(at(5.4, 6.5, -14.5, -math.pi / 2))

	---- Living room: sofa, one armchair by the fire, a small table, fireplace, wardrobe
	rug(at(-13, 0, -7), 8, 9, Color3.fromRGB(70, 34, 30))
	if not prop("Sofa", at(-13, 0.4, -0.6, 0)) then
		P("Sofa", at(-13, 1, -1.8), Vector3.new(7, 2, 2.4), Color3.fromRGB(78, 52, 50), Enum.Material.Fabric)
		P("SofaBack", at(-13, 2.6, -0.8), Vector3.new(7, 2.4, 0.6), Color3.fromRGB(70, 46, 44), Enum.Material.Fabric)
	end
	if not prop("Armchair", at(-10.5, 0.4, -13, math.pi / 2)) then
		P("Armchair", at(-10.5, 1, -13), Vector3.new(2.4, 2, 2.4), Color3.fromRGB(60, 40, 44), Enum.Material.Fabric)
	end
	local ct = prop("SideTable", at(-13, 0.4, -6.5))
	if ct and not prop("Candelabra", at(-13, 0.4 + ct.Size.Y, -6.5), { collide = false }) then
		candelabra(at(-13, 0.4 + ct.Size.Y, -6.5))
	end
	local fire = onWall("Fireplace", -19.5, -12, -math.pi / 2)
	local hearthFront = -18.15
	if fire then
		hearthFront = -19.5 + fire.Size.Z
	else
		P("Hearth", at(-19, 2.2, -12), Vector3.new(1.6, 4.4, 5), C.stone, Enum.Material.Cobblestone)
		P("HearthOpening", at(-18.15, 1.3, -12), Vector3.new(0.2, 2.2, 3), Color3.fromRGB(12, 10, 10), Enum.Material.SmoothPlastic, { CanCollide = false })
		P("Mantel", at(-18.6, 4.5, -12), Vector3.new(2.2, 0.4, 6), Color3.fromRGB(56, 40, 30), Enum.Material.Wood)
	end
	-- dying embers: a low real flame and a glow, not a glowing block
	local embers = P("Embers", at(hearthFront - 0.9, 0.7, -12), Vector3.new(0.8, 0.2, 1.4), Color3.fromRGB(120, 40, 20), Enum.Material.Neon, { CanCollide = false, Transparency = 0.6 })
	local flame = Instance.new("Fire")
	flame.Size = 2.2
	flame.Heat = 4
	flame.Color = Color3.fromRGB(255, 120, 40)
	flame.SecondaryColor = Color3.fromRGB(120, 20, 10)
	flame.Parent = embers
	light(embers, Color3.fromRGB(255, 110, 40), 12, 1.2, true)
	house.grateAt = at(hearthFront + 0.4, 0.5, -12)
	house.hearthFront = hearthFront
	local wardrobe = Instance.new("Model")
	wardrobe.Name = "Wardrobe"
	if not onWall("Wardrobe", -15, 5.5, 0, { parent = wardrobe, name = "WardrobeBody" }) then
		P("WardrobeBody", at(-15, 4, 4.8), Vector3.new(4, 8, 2), Color3.fromRGB(50, 36, 28), Enum.Material.WoodPlanks, { Parent = wardrobe })
		for s2 = -1, 1, 2 do
			P("WardrobeDoor", at(-15 + s2 * 1, 4, 3.7), Vector3.new(1.9, 7.6, 0.2), Color3.fromRGB(62, 44, 32), Enum.Material.Wood, { Parent = wardrobe, CanCollide = false })
		end
	end
	wardrobe.Parent = house.model
	house.wardrobe = wardrobe

	---- Kitchen: table and two chairs, iron stove, a shelf of jars, a woodbox
	local kt = prop("DiningTable", at(13, 0.4, -11), { scale = 0.65 })
	if kt then
		prop("Chair", at(13, 0.4, -13.6, math.pi))
		prop("Chair", at(13, 0.4, -8.4, 0))
		candle(at(13, 0.4 + kt.Size.Y, -11))
	else
		table_(at(13, 0, -11), 5, 3, 2.8)
		chair(at(13, 0, -14.2))
		candle(at(13, 2.95, -11))
	end
	if not onWall("IronStove", 19.5, -16.5, math.pi / 2) then
		P("Stove", at(18.6, 2, -16.5), Vector3.new(2.4, 4, 2.4), Color3.fromRGB(30, 30, 32), Enum.Material.Metal)
	end
	P("KitchenShelf", at(19.2, 6, -9), Vector3.new(1.2, 0.3, 5), wood, Enum.Material.Wood)
	for k = 0, 2 do
		P("Jar", at(19.2, 6.7, -10.6 + k * 1.6), Vector3.new(0.6, 1, 0.6), Color3.fromRGB(90, 110, 80), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, CFrame = house.cf * at(19.2, 6.65, -10.6 + k * 1.6) * CFrame.Angles(0, 0, math.pi / 2), Transparency = 0.3, CanCollide = false })
	end
	house.woodbox = onWall("Chest", 19.5, -6, math.pi / 2, { name = "Woodbox" })
	if not house.woodbox then
		house.woodbox = P("Woodbox", at(17.8, 1, -6), Vector3.new(3, 2, 2), wood, Enum.Material.WoodPlanks)
	end
	for k = 1, 3 do
		P("WoodboxLog", at(16.4, 0.7, -8.6 + k * 0.6) * CFrame.Angles(0, 0.3, math.pi / 2), Vector3.new(2.6, 0.5, 0.5), Color3.fromRGB(110, 76, 46), Enum.Material.Wood, { Shape = Enum.PartType.Cylinder, CanCollide = false })
	end

	---- Hallway: runner, portraits with eyes, one small table with a candelabra, a green lamp
	rug(at(0, 0, 7), 3, 20, Color3.fromRGB(80, 30, 30))
	portrait(at(-5.4, 5.6, 1, math.pi / 2))
	portrait(at(5.4, 5.6, 12, -math.pi / 2))
	portrait(at(0, 5.6, 17.4, 0))
	local ht = prop("SideTable", at(-4.4, 0.4, 15))
	if ht then
		if not prop("Candelabra", at(-4.4, 0.4 + ht.Size.Y, 15), { collide = false }) then
			candelabra(at(-4.4, 0.4 + ht.Size.Y, 15))
		end
	else
		table_(at(-4.6, 0, 15), 1.8, 1.4, 2.6)
		candelabra(at(-4.6, 2.75, 15))
	end
	local lamp = P("HallLamp", at(0, WALL_H - 1.4, 3), Vector3.new(0.7, 0.7, 0.7), Color3.fromRGB(190, 230, 160), Enum.Material.Neon, { Shape = Enum.PartType.Ball, CanCollide = false })
	P("HallLampChain", at(0, WALL_H - 0.6, 3), Vector3.new(0.1, 1.2, 0.1), C.beam, Enum.Material.Metal, { CanCollide = false })
	light(lamp, Color3.fromRGB(170, 220, 140), 16, 0.7, true) -- sickly green
	for _, z in ipairs({ -1, 5, 11 }) do
		local plank = P("CreakPlank", at(rng:NextNumber(-1, 1), 0.42, z), Vector3.new(1.4, 0.04, 3.4), Color3.fromRGB(64, 48, 36), Enum.Material.WoodPlanks, { CanCollide = false, CanTouch = true, Transparency = 1 })
		CollectionService:AddTag(plank, "CreakPlank")
	end
	for _, z in ipairs({ -15, -9 }) do
		local plank = P("CreakPlank", at(2, 0.42, z), Vector3.new(1.4, 0.04, 3.4), Color3.fromRGB(64, 48, 36), Enum.Material.WoodPlanks, { CanCollide = false, CanTouch = true, Transparency = 1 })
		CollectionService:AddTag(plank, "CreakPlank")
	end

	---- Dining room: long table, four chairs, two candelabras, a locked chest
	local dt = prop("DiningTable", at(-13, 0.4, 12))
	if dt then
		for k = -1, 1, 2 do
			prop("Chair", at(-13 + k * 1.8, 0.4, 9.8, math.pi))
			prop("Chair", at(-13 + k * 1.8, 0.4, 14.2, 0))
		end
		for k = -1, 1, 2 do
			if not prop("Candelabra", at(-13 + k * 2, 0.4 + dt.Size.Y, 12), { collide = false }) then
				candelabra(at(-13 + k * 2, 0.4 + dt.Size.Y, 12))
			end
		end
	else
		table_(at(-13, 0, 12), 8, 3, 2.8)
		for k = -1, 1, 2 do
			chair(at(-13 + k * 2, 0, 9.6))
			chair(at(-13 + k * 2, 0, 14.4, math.pi))
		end
		candelabra(at(-15, 2.95, 12))
		candelabra(at(-11, 2.95, 12))
	end
	if not onWall("Chest", -8.6, 17.5, 0) then
		P("Chest", at(-8.6, 1, 16.4), Vector3.new(3, 2, 1.8), Color3.fromRGB(62, 44, 30), Enum.Material.WoodPlanks)
	end

	---- Dread: words in blood on the walls, and a trail of bare footprints through the foyer and hall
	local function bloodWords(text, localCf, w, h)
		local plate = P("BloodWords", localCf, Vector3.new(w, h, 0.1), Color3.fromRGB(0, 0, 0), Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false, Transparency = 1 })
		local g = Instance.new("SurfaceGui")
		g.Face = Enum.NormalId.Front
		g.CanvasSize = Vector2.new(600, 150)
		g.LightInfluence = 0.6
		g.Parent = plate
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.TextScaled = true
		l.Font = Enum.Font.Creepster
		l.TextColor3 = Color3.fromRGB(150, 14, 14)
		l.Text = text
		l.Parent = g
	end
	bloodWords("HE WATCHES", at(-9.5, 6.5, 5.55, 0), 6, 1.6)
	bloodWords("DON'T LOOK BACK", at(13, 6.5, -3.55, 0), 9, 1.8)
	bloodWords("LET ME OUT", at(19.45, 6, 12, math.pi / 2), 7, 1.8)
	for i = 0, 17 do
		local z = -15 + i * 1.75
		local x = (i % 2 == 0) and -0.45 or 0.45
		P("Footprint", at(x, 0.43, z, 0.12 * ((i % 2 == 0) and 1 or -1)), Vector3.new(0.5, 0.03, 1.1), Color3.fromRGB(70, 6, 6), Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false })
	end

	---- Study: two bookshelves, a desk with a green lamp and its chair, the rocking chair
	for _, x in ipairs({ 9, 17 }) do
		if not onWall("Bookshelf", x, -3.5, math.pi) then
			bookshelf(at(x, 0, -3.2, math.pi), 5, 8.5)
		end
	end
	local desk = prop("Desk", at(12, 0.4, 1, math.pi))
	local deskTop = desk and (0.4 + desk.Size.Y) or 3.1
	if desk then
		prop("Chair", at(12, 0.4, 3.2, 0))
	else
		table_(at(12, 0, 1), 4, 2.2, 2.8)
		chair(at(12, 0, 2.8, math.pi))
	end
	local lamp2 = P("BankersLamp", at(13.2, deskTop + 0.2, 0.7), Vector3.new(0.3, 0.3, 0.3), Color3.fromRGB(40, 110, 60), Enum.Material.Neon, { CanCollide = false, Transparency = desk and 1 or 0 })
	light(lamp2, Color3.fromRGB(150, 230, 150), 11, 0.9, true)
	local rocker = Instance.new("Model")
	rocker.Name = "RockingChair"
	local rm = prop("RockingChair", at(17.6, 0.4, 3.8, math.pi / 2), { parent = rocker })
	if not rm then
		P("RockerSeat", at(18, 1.7, 4.2), Vector3.new(1.8, 0.25, 1.8), wood, Enum.Material.Wood, { Parent = rocker })
		P("RockerBack", at(18, 3.3, 5), Vector3.new(1.8, 3, 0.2), wood, Enum.Material.Wood, { Parent = rocker })
		for s2 = -1, 1, 2 do
			P("Rocker", at(18 + s2 * 0.8, 0.5, 4.2), Vector3.new(0.2, 0.25, 2.8), wood, Enum.Material.Wood, { Parent = rocker })
		end
		rocker.PrimaryPart = rocker:FindFirstChild("RockerSeat")
	else
		rocker.PrimaryPart = rm
	end
	rocker.Parent = house.model
	CollectionService:AddTag(rocker, "RockingChair")
	rug(at(13, 0, 1), 6, 6, Color3.fromRGB(40, 50, 60))

	---- Secret room: two crates, chains, the pedestal, three altars, a red bulb
	for _, c in ipairs({ { 7.8, 17 }, { 19, 9.2 } }) do
		P("Crate", at(c[1], 1, c[2]) * CFrame.Angles(0, rng:NextNumber(0, 1), 0), Vector3.new(2, 2, 2), wood, Enum.Material.WoodPlanks)
	end
	for k = 1, 3 do
		P("Chain", at(9 + k * 3, 8, 17.6), Vector3.new(0.15, 4 + k % 2 * 2, 0.15), Color3.fromRGB(60, 60, 62), Enum.Material.Metal, { CanCollide = false })
	end
	local bulb = P("RedBulb", at(13, WALL_H - 1.5, 12), Vector3.new(0.6, 0.6, 0.6), Color3.fromRGB(255, 40, 40), Enum.Material.Neon, { Shape = Enum.PartType.Ball, CanCollide = false })
	light(bulb, Color3.fromRGB(255, 40, 40), 14, 1.2, true)
	local ped = prop("Pedestal", at(13, 0.4, 12), { name = "Pedestal" })
	if ped then
		house.pedestal = ped
		house.pedestalTop = 0.4 + ped.Size.Y
	else
		house.pedestal = P("Pedestal", at(13, 1.6, 12), Vector3.new(3, 3.2, 3), C.stone, Enum.Material.Cobblestone)
		P("PedestalTop", at(13, 3.3, 12), Vector3.new(3.6, 0.3, 3.6), Color3.fromRGB(70, 20, 20), Enum.Material.Fabric)
		house.pedestalTop = 3.45
	end
	house.altars = {}
	for i, a2 in ipairs({ { 8, 15.6 }, { 18, 15.6 }, { 18.2, 8.2 } }) do
		local alt = prop("SideTable", at(a2[1], 0.4, a2[2]))
		local top = alt and (0.4 + alt.Size.Y) or 2.6
		if not alt then
			P("Altar", at(a2[1], 1.3, a2[2]), Vector3.new(2, 2.6, 2), Color3.fromRGB(50, 40, 34), Enum.Material.Wood)
		end
		house.altars[i] = at(a2[1], top + 0.4, a2[2])
	end
end

---------------------------------------------------------------- puzzle pieces

local ANIMALS = { "camel", "horse", "eagle", "wolf" }
local ANIMAL_ICON = { camel = "🐪", horse = "🐎", eagle = "🦅", wolf = "🐺" }
local NUMBER_WORDS = { "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve" }

local function timeWords(h, m)
	if m == 0 then
		return NUMBER_WORDS[h] .. " o'clock"
	elseif m == 15 then
		return "a quarter past " .. NUMBER_WORDS[h]
	elseif m == 30 then
		return "half past " .. NUMBER_WORDS[h]
	end
	return "a quarter to " .. NUMBER_WORDS[h % 12 + 1]
end

local function timeDigits(h, m)
	return string.format("%d:%02d", h, m)
end

local function surfaceText(part, text, color, font, face)
	local g = Instance.new("SurfaceGui")
	g.Face = face or Enum.NormalId.Front
	g.CanvasSize = Vector2.new(200, 200)
	g.LightInfluence = 1
	g.Parent = part
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.TextScaled = true
	l.Font = font or Enum.Font.Merriweather
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.Text = text
	l.Parent = g
	return l
end

-- Grandfather clock: two hands the players turn
local function buildClock()
	-- against the back wall of the foyer, beside the hallway arch, facing the front door
	local base = at(-4.5, 0, -5.2, math.pi)
	-- a generated clock case if we have one; our own dial goes on its front so the
	-- hands can turn
	local case = onWall("HouseClock", -4.5, -4.6, 0)
	local dialY, frontZ, dialSize = 7, -5.2 - 0.72, 2
	if case then
		-- sits exactly over the generated clock's own round dial
		dialY = 0.4 + case.Size.Y * 0.71
		frontZ = -4.6 - case.Size.Z - 0.04
		dialSize = math.min(case.Size.X * 0.6, 1.5)
		base = at(-4.5, 0, frontZ + 0.72, math.pi)
	else
		P("ClockCase", base * CFrame.new(0, 4.2, 0), Vector3.new(2.4, 8.4, 1.4), Color3.fromRGB(58, 38, 26), Enum.Material.Wood)
		P("ClockHood", base * CFrame.new(0, 8.8, 0), Vector3.new(2.8, 1, 1.6), Color3.fromRGB(48, 32, 22), Enum.Material.Wood)
		P("ClockWindow", base * CFrame.new(0, 3.6, 0.72), Vector3.new(1.2, 3.6, 0.05), Color3.fromRGB(30, 26, 22), Enum.Material.Glass, { Transparency = 0.4, CanCollide = false })
		local pend = P("Pendulum", base * CFrame.new(0, 3, 0.62), Vector3.new(0.6, 0.6, 0.1), C.brass, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CanCollide = false })
		pend:SetAttribute("Home", pend.CFrame)
		house.pendulum = pend
	end
	-- the dial faces the foyer (the house's -Z)
	-- an invisible plate carrying a round, aged enamel dial (no square "sticker")
	local face = P("ClockFace", at(-4.5, dialY, frontZ), Vector3.new(dialSize, dialSize, 0.05), Color3.fromRGB(222, 210, 180), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.CanvasSize = Vector2.new(200, 200)
	g.LightInfluence = 1
	g.Parent = face
	local enamel = Instance.new("Frame")
	enamel.Size = UDim2.fromScale(1, 1)
	enamel.BackgroundColor3 = Color3.fromRGB(196, 180, 146)
	enamel.BorderSizePixel = 0
	enamel.ZIndex = 0
	enamel.Parent = g
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = enamel
	local rim = Instance.new("UIStroke")
	rim.Color = C.brass
	rim.Thickness = 7
	rim.Parent = enamel
	for n = 1, 12 do
		local a = math.rad(n * 30)
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromOffset(100 + math.sin(a) * 74, 100 - math.cos(a) * 74)
		l.Size = UDim2.fromOffset(30, 26)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Merriweather
		l.TextSize = 22
		l.TextColor3 = Color3.fromRGB(30, 24, 20)
		l.Text = tostring(n)
		l.Parent = g
	end
	local function hand(len, width)
		-- a frame twice as long as the hand, centred on the dial; only the top half is drawn,
		-- so rotating it turns the hand around the centre
		local holder = Instance.new("Frame")
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromOffset(100, 100)
		holder.Size = UDim2.fromOffset(width, len * 2)
		holder.BackgroundTransparency = 1
		holder.Parent = g
		local f = Instance.new("Frame")
		f.Size = UDim2.new(1, 0, 0.5, 0)
		f.BackgroundColor3 = Color3.fromRGB(20, 16, 14)
		f.BorderSizePixel = 0
		f.Parent = holder
		return holder
	end
	house.hourHand = hand(44, 8)
	house.minuteHand = hand(64, 5)
	local hub = Instance.new("Frame")
	hub.AnchorPoint = Vector2.new(0.5, 0.5)
	hub.Position = UDim2.fromOffset(100, 100)
	hub.Size = UDim2.fromOffset(12, 12)
	hub.BackgroundColor3 = C.brass
	hub.Parent = g
	-- a small brass readout so players can see exactly what the clock is set to
	local readout = Instance.new("TextLabel")
	readout.AnchorPoint = Vector2.new(0.5, 0.5)
	readout.Position = UDim2.fromOffset(100, 150)
	readout.Size = UDim2.fromOffset(70, 22)
	readout.BackgroundTransparency = 1
	readout.Font = Enum.Font.Merriweather
	readout.TextSize = 18
	readout.TextColor3 = Color3.fromRGB(110, 40, 30)
	readout.Text = ""
	readout.Parent = g
	house.clockReadout = readout
	house.clockFace = face
	local hourBtn = P("ClockHourKnob", at(-5.3, dialY - dialSize / 2 - 0.5, frontZ - 0.1), Vector3.new(0.35, 0.35, 0.25), C.brass, Enum.Material.Metal, { CanCollide = false })
	local minBtn = P("ClockMinuteKnob", at(-3.7, dialY - dialSize / 2 - 0.5, frontZ - 0.1), Vector3.new(0.35, 0.35, 0.25), C.brass, Enum.Material.Metal, { CanCollide = false })
	house.hourPrompt = prompt(hourBtn, "Turn hour hand", "Grandfather clock", 0.25, Enum.KeyCode.E, function(player)
		HouseService.turnClock(player, "hour")
	end)
	house.minutePrompt = prompt(minBtn, "Turn minute hand", "Grandfather clock", 0.25, Enum.KeyCode.R, function(player)
		HouseService.turnClock(player, "minute")
	end)
end

local function showClock()
	house.hourHand.Rotation = (state.hour % 12) * 30 + state.minute * 0.5
	house.minuteHand.Rotation = state.minute * 6
	if house.clockReadout then
		house.clockReadout.Text = timeDigits(state.hour, state.minute)
	end
end

function HouseService.turnClock(player, which)
	if state.stage ~= 1 or state.clockDone then
		return
	end
	if which == "hour" then
		state.hour = state.hour % 12 + 1
	else
		state.minute = (state.minute + 15) % 60
	end
	showClock()
	sound(Config.Sounds.UIClick, house.clockFace, 0.6)
	if state.hour == state.answerHour and state.minute == state.answerMinute then
		state.clockDone = true
		sound(Config.Sounds.ClockChime, house.clockFace, 1)
		notifyAll("The clock chimes " .. timeWords(state.hour, state.minute) .. ". Something drops inside the case.", "good")
		task.delay(1.6, function()
			local key = P("BrassKey", at(-4.5, 0.6, -7.4) * CFrame.Angles(0, 0.6, math.pi / 2), Vector3.new(0.25, 1.4, 0.5), C.brass, Enum.Material.Metal, { CanCollide = false })
			light(key, Color3.fromRGB(255, 210, 120), 5, 0.6, false)
			state.loot = state.loot or {}
			table.insert(state.loot, key)
			prompt(key, "Take the brass key", "Rusty brass key", 0.3, nil, function(who)
				if state.keys.brass then
					return
				end
				state.keys.brass = true
				key:Destroy()
				addClue("Rusty brass key: \"STUDY\" scratched on the bow.")
				notifyAll(who.DisplayName .. " took the rusty brass key. It says STUDY.", "good")
				setStage(2)
			end)
		end)
	end
end

-- Four crooked paintings in the study, each hiding one digit
local PAINTING_SPOTS = {
	at(19.4, 6, -1.6, math.pi / 2),
	at(19.4, 6, 3.4, math.pi / 2),
	at(13, 5.6, -3.4, math.pi), -- in the gap between the two shelves
	at(17, 9.7, -3.4, math.pi), -- high up, above a shelf
}

local function buildPaintings()
	house.paintings = {}
	for i, spot in ipairs(PAINTING_SPOTS) do
		-- the digit, scrawled on the wall behind the canvas
		local behind = P("HiddenDigit", spot * CFrame.new(0, 0, 0.05), Vector3.new(2, 2, 0.05), Color3.fromRGB(70, 56, 46), Enum.Material.WoodPlanks, { CanCollide = false })
		local digitLabel = surfaceText(behind, "?", Color3.fromRGB(150, 20, 20), Enum.Font.Creepster)
		local m = Instance.new("Model")
		m.Name = "Painting" .. i
		local hingeCf = house.cf * spot * CFrame.new(0, 1.5, 0)
		local frame = Util.part({ Name = "Frame", CFrame = hingeCf * CFrame.new(0, -1.5, -0.12) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-9, 9))), Size = Vector3.new(2.6, 2.6, 0.2), Color = Color3.fromRGB(120, 92, 44), Material = Enum.Material.Wood, CanCollide = false, Parent = m })
		local canvas = Util.part({ Name = "Canvas", CFrame = frame.CFrame * CFrame.new(0, 0, -0.08), Size = Vector3.new(2.2, 2.2, 0.1), Color = Color3.fromRGB(46, 40, 34), Material = Enum.Material.Fabric, CanCollide = false, Parent = m })
		-- a dark, faded oil painting of the animal, not a bright sticker
		local icon = surfaceText(canvas, "?", Color3.fromRGB(150, 120, 90), Enum.Font.SourceSans)
		icon.TextTransparency = 0.45
		icon.Size = UDim2.new(0.8, 0, 0.8, 0)
		icon.Position = UDim2.new(0.1, 0, 0.1, 0)
		local varnish = Instance.new("Frame")
		varnish.Size = UDim2.new(1, 0, 1, 0)
		varnish.BackgroundColor3 = Color3.fromRGB(40, 26, 14)
		varnish.BackgroundTransparency = 0.45
		varnish.ZIndex = 2
		varnish.Parent = icon.Parent
		local plaque = Util.part({ Name = "Plaque", CFrame = frame.CFrame * CFrame.new(0, -1.5, -0.06), Size = Vector3.new(1.6, 0.35, 0.05), Color = C.brass, Material = Enum.Material.Metal, CanCollide = false, Parent = m })
		local plaqueText = surfaceText(plaque, "", Color3.fromRGB(40, 30, 20), Enum.Font.Merriweather)
		m.PrimaryPart = frame
		m.Parent = house.model
		local p = { model = m, closed = frame.CFrame, hinge = hingeCf, digitLabel = digitLabel, icon = icon, plaqueText = plaqueText }
		p.prompt = prompt(frame, "Look behind the painting", "Crooked painting", 0.6, nil, function(player)
			HouseService.liftPainting(i, player)
		end)
		house.paintings[i] = p
	end
end

function HouseService.liftPainting(i, player)
	local p = house.paintings[i]
	if state.stage < 3 or p.open then
		if state.stage < 3 then
			S.Remotes.get("Notify"):FireClient(player, "It won't move. Not yet.", "info")
		end
		return
	end
	p.open = true
	p.prompt.Enabled = false
	-- swing up on its top edge
	local frame = p.model.PrimaryPart
	local rel = p.hinge:ToObjectSpace(frame.CFrame)
	glide(p.model, p.hinge * CFrame.Angles(math.rad(-75), 0, 0) * rel, 0.6)
	sound(Config.Sounds.Creak, frame, 0.6)
	local animal = state.paintingAnimal[i]
	state.foundDigits = state.foundDigits or {}
	table.insert(state.foundDigits, animal .. " " .. state.digits[animal])
	addClue("Behind the paintings: " .. table.concat(state.foundDigits, ", "), "digits")
	notifyAll(player.DisplayName .. " found a number behind the " .. animal .. " painting: " .. state.digits[animal], "good")
end

-- Bookshelf that hides the secret room, with a 4-digit lock
local function buildBookshelfDoor()
	local m = Instance.new("Model")
	m.Name = "SecretBookshelf"
	local shelfMesh = prop("Bookshelf", at(13, 0.4, 5.6, 0), { parent = m, name = "Shelf", scale = 1.12 })
	local lockX, lockZ = 15.3, 4.5
	if shelfMesh then
		lockX = 13 + shelfMesh.Size.X / 2 - 0.6
		lockZ = 5.6 - shelfMesh.Size.Z / 2 - 0.15
	else
		bookshelf(at(13, 0, 5.4, 0), 6, 9.5, m)
	end
	local lock = P("CodeLock", at(lockX, 4, lockZ, 0), Vector3.new(0.8, 1.1, 0.25), Color3.fromRGB(40, 40, 42), Enum.Material.Metal, { Parent = m, CanCollide = false })
	surfaceText(lock, "#", C.brass, Enum.Font.Merriweather)
	m.PrimaryPart = m:FindFirstChild("Shelf")
	m.Parent = house.model
	house.shelf = m
	house.shelfClosed = m:GetPivot()
	house.shelfHinge = house.cf * CFrame.new(shelfMesh and (13 + shelfMesh.Size.X / 2) or 16, 0, 5.4)
	house.keypadPrompt = prompt(lock, "Enter code", "Brass combination lock", 0, nil, function(player)
		if state.stage < 3 then
			S.Remotes.get("Notify"):FireClient(player, "A combination lock, four digits. You'll need a code.", "info")
		end
		if state.stage == 3 then
			S.Remotes.get("House"):FireClient(player, "keypad")
		end
	end)
end

local function openShelf()
	sound(Config.Sounds.ShelfSlide, house.shelf.PrimaryPart, 1)
	-- swing into the study on its right-hand edge, like a door
	local rel = house.shelfHinge:ToObjectSpace(house.shelfClosed)
	glide(house.shelf, house.shelfHinge * CFrame.Angles(0, math.rad(-88), 0) * rel, 2.4, Enum.EasingStyle.Sine)
	setStage(4)
	notifyAll("The bookshelf grinds aside. A cold stone room behind it.", "danger")
end

-- Three curse relics on altars, one stone pedestal
local RELICS = {
	{ "Cracked bronze mirror", Color3.fromRGB(170, 130, 70), Enum.PartType.Cylinder, Vector3.new(0.2, 1.4, 1.4) },
	{ "Black prayer beads", Color3.fromRGB(20, 20, 24), Enum.PartType.Ball, Vector3.new(1, 1, 1) },
	{ "Wolf-tooth amulet", Color3.fromRGB(220, 210, 190), Enum.PartType.Block, Vector3.new(0.5, 1.2, 0.3) },
}

local function placeRelics()
	for i, r in ipairs(RELICS) do
		local relic = P("Relic", house.altars[i] * CFrame.Angles(0, 0, r[3] == Enum.PartType.Cylinder and math.pi / 2 or 0), r[4], r[2], Enum.Material.Metal, { Shape = r[3], CanCollide = false })
		light(relic, Color3.fromRGB(200, 60, 60), 6, 0.6, true)
		table.insert(state.loot, relic)
		prompt(relic, "Take", r[1], 0.8, nil, function(player)
			if state.stage ~= 4 or relic.Parent == nil then
				return
			end
			relic:Destroy()
			state.carried = state.carried + 1
			S.State:SetAttribute("HouseRelics", state.carried + state.placed)
			notifyAll(player.DisplayName .. " took the " .. string.lower(r[1]) .. ".", "info")
			-- the third relic wakes something
			if state.carried + state.placed == 3 then
				task.delay(2, function()
					local spot = house.cf * CFrame.new(0, 2, 10)
					if S.ChotgorAI.spawnAt(spot.Position) then
						notifyAll("Something followed the relics out of the dark. Lanterns off, and hurry.", "danger")
					end
				end)
			end
		end)
	end
end

local function finish()
	setStage(5)
	notifyAll("The relics sink into the pedestal. Behind it, the shaman's bronze mirror. Out in the foyer, the front door unlocks.", "good")
	S.State:SetAttribute("HasMirror", true)
	local mirror = P("ShamanMirror", at(13, (house.pedestalTop or 3.45) + 1, 12) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.2, 1.8, 1.8), Color3.fromRGB(230, 190, 110), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CanCollide = false })
	light(mirror, Color3.fromRGB(255, 220, 150), 18, 2, false)
	table.insert(state.loot, mirror)
	local front = doors.front
	front.locked = false
	HouseService.setDoor(front, true, false)
	addClue("The shaman's mirror: spirits will keep their distance tomorrow night.")
	task.delay(3, function()
		notifyAll("You recovered the shaman's mirror (toli). Tomorrow night, fewer spirits will come.", "good")
	end)
end

---------------------------------------------------------------- night flow

local function inside(pos)
	if not house then
		return false
	end
	local rel = house.cf:PointToObjectSpace(pos)
	return math.abs(rel.X) < W2 and rel.Z > -D2 and rel.Z < D2 and rel.Y > -2 and rel.Y < WALL_H + 2
end

function HouseService.frame()
	return house and house.cf
end

function HouseService.inside(pos)
	return inside(pos)
end

-- the living-room hearth still holds some heat: a frozen friend can be carried
-- there and revived, so being trapped inside is never an automatic death
function HouseService.isReviveZone(pos)
	if not house or not inside(pos) then
		return false
	end
	local hearth = (house.cf * CFrame.new((house.hearthFront or -18) + 1.5, 0, -12)).Position
	return (pos - hearth).Magnitude < 7
end

-- warmth drain multiplier: the house keeps the wind out
function HouseService.shelterMult(pos)
	if inside(pos) then
		return 0.45
	end
	return 1
end

local function resetPuzzle()
	for _, l in ipairs(state.loot or {}) do
		if l.Parent then
			l:Destroy()
		end
	end
	state = {
		stage = 0,
		keys = {},
		loot = {},
		clues = {},
		carried = 0,
		placed = 0,
		answerHour = rng:NextInteger(1, 12),
		answerMinute = ({ 0, 15, 30, 45 })[rng:NextInteger(1, 4)],
		hour = 12,
		minute = 0,
		attempts = {},
	}
	-- the hands never start on the answer
	if state.answerHour == 12 and state.answerMinute == 0 then
		state.answerHour = 3
	end
	showClock()
	-- paintings: which animal hangs where, which digit each hides, the order to read them
	local animals = { "camel", "horse", "eagle", "wolf" }
	for i = #animals, 2, -1 do
		local j = rng:NextInteger(1, i)
		animals[i], animals[j] = animals[j], animals[i]
	end
	state.paintingAnimal = animals
	state.digits = {}
	for _, a in ipairs(ANIMALS) do
		state.digits[a] = tostring(rng:NextInteger(0, 9))
	end
	local order = { "camel", "horse", "eagle", "wolf" }
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	state.order = order
	state.code = ""
	for _, a in ipairs(order) do
		state.code = state.code .. state.digits[a]
	end
	for i, p in ipairs(house.paintings) do
		local animal = animals[i]
		p.open = false
		p.prompt.Enabled = true
		p.model:PivotTo(p.closed)
		p.icon.Text = ANIMAL_ICON[animal]
		p.plaqueText.Text = "THE " .. string.upper(animal)
		p.digitLabel.Text = state.digits[animal]
	end
	house.shelf:PivotTo(house.shelfClosed)
	-- doors: everything shut, the study locked, the front door open (it's waiting)
	for id, d in pairs(doors) do
		d.isOpen = false
		d.prompt.ActionText = "Open"
		d.model:PivotTo(d.closed)
		if id == "study" then
			d.locked = true
		elseif id == "front" then
			d.locked = false
			d.lockText = nil
		end
	end
	HouseService.setDoor(doors.front, true, false)
	-- the notes
	local diary = P("DiaryPage", house.diaryAt * CFrame.Angles(0, 0.3, 0), Vector3.new(1, 0.05, 1.4), Color3.fromRGB(226, 214, 180), Enum.Material.SmoothPlastic, { CanCollide = false })
	table.insert(state.loot, diary)
	local diaryText = "Torn diary page: \"Every clock in this house stopped the moment he died: " .. timeDigits(state.answerHour, state.answerMinute) .. " (" .. timeWords(state.answerHour, state.answerMinute) .. "). Set the grandfather clock to that time, and the house will let you pass.\""
	prompt(diary, "Read", "Torn diary page", 0.3, nil, function(player)
		S.Remotes.get("Notify"):FireClient(player, diaryText, "lore")
		if not state.readDiary then
			state.readDiary = true
			addClue("Set the grandfather clock to " .. timeDigits(state.answerHour, state.answerMinute) .. ".")
			S.State:SetAttribute("HouseTarget", timeDigits(state.answerHour, state.answerMinute))
		end
	end)
	local note = P("AshNote", house.grateAt * CFrame.Angles(0, 0.8, 0.1), Vector3.new(0.9, 0.05, 1.1), Color3.fromRGB(190, 170, 130), Enum.Material.SmoothPlastic, { CanCollide = false })
	table.insert(state.loot, note)
	local orderText = "Half-burnt note: \"He loved his beasts in this order: first the " .. order[1] .. ", then the " .. order[2] .. ", then the " .. order[3] .. ", and last the " .. order[4] .. ".\""
	prompt(note, "Pull the note from the ashes", "Fireplace grate", 0.8, nil, function(player)
		S.Remotes.get("Notify"):FireClient(player, orderText, "lore")
		if not state.readNote then
			state.readNote = true
			addClue("Order of the beasts: " .. order[1] .. ", " .. order[2] .. ", " .. order[3] .. ", " .. order[4] .. ".")
		end
	end)
	-- kitchen woodbox: two logs, once
	local woodTaken = false
	local wp = prompt(house.woodbox, "Take firewood", "+2 firewood", 1, nil, function(player)
		if woodTaken then
			return
		end
		woodTaken = true
		S.FireService.pack = S.FireService.pack + 2
		S.FireService.updateFirewood()
		notifyAll(player.DisplayName .. " found 2 firewood in the kitchen.", "good")
	end)
	table.insert(state.loot, wp)
	placeRelics()
	S.State:SetAttribute("HouseClues", "")
	S.State:SetAttribute("HouseTarget", "")
	S.State:SetAttribute("HouseRelics", 0)
	setStage(0)
end

-- Called when a night starts (also on retries)
function HouseService.begin(night)
	if not house then
		return
	end
	state.wardrobeUsed = {}
	if night == CAMP then
		resetPuzzle()
		state.wardrobeUsed = {}
		S.State:SetAttribute("HouseActive", true)
	else
		S.State:SetAttribute("HouseActive", false)
		S.State:SetAttribute("HouseStage", night > CAMP and 5 or 0)
	end
end

-- Dawn, a failed night or the lobby: never leave anyone locked in
function HouseService.release()
	if house and doors.front then
		doors.front.locked = false
		HouseService.setDoor(doors.front, true, false)
	end
end

function HouseService.resetRun()
	S.State:SetAttribute("HasMirror", false)
end

local function tick()
	if not house or S.State:GetAttribute("Night") ~= CAMP then
		return
	end
	local phase = S.State:GetAttribute("Phase")
	if phase ~= "Travel" and phase ~= "Camp" then
		return
	end
	-- the door slams 3 seconds after the first player steps into the foyer
	if state.stage == 0 and not state.slamming then
		for _, p in ipairs(S.PlayerService.activePlayers()) do
			local hrp = Util.hrp(p)
			if hrp and inside(hrp.Position) then
				state.slamming = true
				task.delay(3, function()
					if state.stage ~= 0 then
						return
					end
					local front = doors.front
					HouseService.setDoor(front, false, true)
					front.locked = true
					front.lockText = "The door won't move. Something holds it shut from outside."
					setStage(1)
					S.Remotes.get("House"):FireAllClients("slam")
					notifyAll("The front door slams shut. It won't open.", "danger")
				end)
				break
			end
		end
	end
	-- the pendulum swings (and stops once the clock is solved... no: it starts)
	if house.pendulum then
		local swing = state.clockDone and math.sin(os.clock() * 3) * 0.35 or 0
		house.pendulum.CFrame = house.pendulum:GetAttribute("Home") * CFrame.Angles(0, 0, swing)
	end
end

---------------------------------------------------------------- remotes

local lastTry = {}

local function onRemote(player, kind, payload)
	if kind == "code" then
		if state.stage ~= 3 or type(payload) ~= "string" or #payload ~= 4 or not string.match(payload, "^%d%d%d%d$") then
			return
		end
		local now = os.clock()
		if lastTry[player] and now - lastTry[player] < 1 then
			return
		end
		lastTry[player] = now
		local hrp = Util.hrp(player)
		local lock = house.shelf and house.shelf:FindFirstChild("CodeLock")
		if not hrp or not lock or (hrp.Position - lock.Position).Magnitude > 14 or not S.PlayerService.isActive(player) then
			return
		end
		if payload == state.code then
			S.Remotes.get("House"):FireClient(player, "keypad_ok")
			openShelf()
		else
			S.Remotes.get("House"):FireClient(player, "keypad_wrong")
		end
	elseif kind == "wardrobe" then
		-- one fright per player per night; the client plays the scare
		local w = house.wardrobe
		local hrp = Util.hrp(player)
		if not w or not hrp or (hrp.Position - w:GetPivot().Position).Magnitude > 12 then
			return
		end
		if state.wardrobeUsed and not state.wardrobeUsed[player] then
			state.wardrobeUsed[player] = true
			S.Remotes.get("House"):FireClient(player, "wardrobe")
		end
	end
end

---------------------------------------------------------------- init

function HouseService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	local camp = S.MapBuilder.camps[CAMP]
	if not camp then
		return
	end
	-- east of the camp, front door facing the fire
	local pos = Util.ground(camp.center + Vector3.new(50, 0, 0))
	local floorY = math.max(pos.Y, camp.center.Y) + 1.2
	local origin = Vector3.new(pos.X, floorY, pos.Z)
	house = {
		cf = CFrame.lookAt(origin, Vector3.new(camp.center.X, floorY, camp.center.Z)),
		model = Instance.new("Model"),
	}
	house.model.Name = "MerchantHouse"
	buildShell()
	buildZones()
	furnish()
	buildClock()
	buildPaintings()
	buildBookshelfDoor()
	makeDoor("front", Vector3.new(-DOOR_W / 2, 0, -D2), "x", DOOR_W, -1, { front = true, label = "Front door" })
	makeDoor("living", Vector3.new(-6, 0, -11 - DOOR_W / 2), "z", DOOR_W, 1, { label = "Living room" })
	makeDoor("kitchen", Vector3.new(6, 0, -11 - DOOR_W / 2), "z", DOOR_W, -1, { label = "Kitchen" })
	makeDoor("dining", Vector3.new(-6, 0, 12 - DOOR_W / 2), "z", DOOR_W, 1, { label = "Dining room" })
	local study = makeDoor("study", Vector3.new(6, 0, 1 - DOOR_W / 2), "z", DOOR_W, -1, { label = "Study", locked = true, key = "brass key", lockText = "Locked. The keyhole is brass and very old." })
	study.key = "brass"
	study.keyName = "brass key"
	study.lockName = "study"
	study.onUnlock = function()
		setStage(3)
	end
	house.model.Parent = camp.folder
	-- the wardrobe prompt: the client asks, the server decides
	local wbody = house.wardrobe:FindFirstChild("WardrobeBody")
	prompt(wbody, "Open wardrobe", "Old wardrobe", 0.4, nil, function(player)
		onRemote(player, "wardrobe")
	end)
	-- the pedestal
	prompt(house.pedestal, "Place the relics", "Stone pedestal", 1, nil, function(player)
		if state.stage ~= 4 then
			return
		end
		if state.carried == 0 then
			S.Remotes.get("Notify"):FireClient(player, "Three hollows in the stone. Something belongs in each.", "info")
			return
		end
		state.placed = state.placed + state.carried
		state.carried = 0
		sound(Config.Sounds.Drum, house.pedestal, 0.6)
		if state.placed >= 3 then
			finish()
		else
			notifyAll((3 - state.placed) .. " more relic" .. (state.placed == 2 and "" or "s") .. " to go.", "info")
		end
	end)
	S.Remotes.get("House").OnServerEvent:Connect(onRemote)
	-- Studio only: ServerStorage.HouseDebug:Invoke(cmd, arg) drives the puzzles for testing
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "HouseDebug"
		bf.OnInvoke = function(cmd, arg)
			local player = game:GetService("Players"):GetPlayers()[1]
			if cmd == "state" then
				return string.format("stage %d  answer %d:%02d  clock %d:%02d  code %s  carried %d placed %d", state.stage or -1, state.answerHour or 0, state.answerMinute or 0, state.hour or 0, state.minute or 0, tostring(state.code), state.carried or 0, state.placed or 0)
			elseif cmd == "press" then
				local h = handlers[arg]
				if not h then
					return "no handler " .. tostring(arg)
				end
				h(player)
				return "ok"
			elseif cmd == "painting" then
				HouseService.liftPainting(arg, player)
				return "ok"
			elseif cmd == "door" then
				HouseService.useDoor(doors[arg], player)
				return "ok"
			elseif cmd == "code" then
				onRemote(player, "code", arg)
				return "sent"
			end
			return "?"
		end
		bf.Parent = game:GetService("ServerStorage")
	end
	state = { stage = 0, loot = {}, keys = {}, carried = 0, placed = 0, hour = 12, minute = 0 }
	S.State:SetAttribute("HouseStage", 0)
	S.State:SetAttribute("HouseActive", false)
	S.State:SetAttribute("HasMirror", false)
end

function HouseService.start()
	while true do
		task.wait(0.1)
		local ok, err = pcall(tick)
		if not ok then
			warn("[HouseService] " .. tostring(err))
		end
	end
end

return HouseService
