-- The merchant's house, on your screen:
--  * keypad for the bookshelf lock (the server checks the code)
--  * scares: the door slam, the hallway apparition, the wardrobe mannequin,
--    the hidden room's heartbeat and footsteps
--  * a rocking chair that rocks only when you look away
--  * portrait eyes that follow you
--  * floorboards that creak under your feet, lamps that flicker, thunder outside
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local House = {}

local C, UI
local player = Players.LocalPlayer
local refs = {}
local houseCf, W2, D2 = nil, 20, 18
local seenHallway, seenSecret = false, false
local firstPerson = false
local lastNight = -1
local dimmed = false
local flashCC
local ghostNear = false
local ghostSeen = false
local ghostBeat
local nextDread = 0

---------------------------------------------------------------- helpers

local function houseModel()
	local map = Workspace:FindFirstChild("GobiMap")
	local camp = map and map:FindFirstChild("Camp2")
	return camp and camp:FindFirstChild("MerchantHouse")
end

local function refreshFrame()
	if houseCf then
		return true
	end
	local m = houseModel()
	local floor = m and m:FindFirstChild("Floor")
	if floor then
		houseCf = floor.CFrame * CFrame.new(0, -0.2, 0)
		return true
	end
	return false
end

function House.inside(pos)
	if not refreshFrame() then
		return false
	end
	local rel = houseCf:PointToObjectSpace(pos)
	return math.abs(rel.X) < W2 and rel.Z > -D2 and rel.Z < D2 and rel.Y > -2 and rel.Y < 13
end

function House.doorPosition()
	if not refreshFrame() then
		return nil
	end
	return (houseCf * CFrame.new(0, 3, -D2 - 4)).Position
end

local function roomAt(pos)
	for _, z in ipairs(CollectionService:GetTagged("HouseRoom")) do
		local rel = z.CFrame:PointToObjectSpace(pos)
		local h = z.Size / 2
		if math.abs(rel.X) <= h.X and math.abs(rel.Y) <= h.Y and math.abs(rel.Z) <= h.Z then
			return z:GetAttribute("Room"), z
		end
	end
	return nil
end

local function play(id, at, volume, pitch)
	if not id or id == "" then
		return
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = at
	p.Parent = Workspace
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.8
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 90
	s.Parent = p
	s:Play()
	task.delay(8, function()
		p:Destroy()
	end)
	return s
end

-- camera shake: shakeVec is applied together with the bob fix in applyCameraOffset below
local shakeVec = Vector3.new(0, 0, 0)
local shakeUntil = 0
local function shake(strength, duration)
	local t0 = os.clock()
	shakeUntil = math.max(shakeUntil, t0 + duration)
	task.spawn(function()
		while os.clock() - t0 < duration do
			local k = 1 - (os.clock() - t0) / duration
			shakeVec = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * strength * k
			RunService.RenderStepped:Wait()
		end
		if os.clock() >= shakeUntil - 0.05 then
			shakeVec = Vector3.new(0, 0, 0)
		end
	end)
end

-- In first person the camera sits on the head, and the walking animation bobs the head up
-- and down on every step. Cancel that bob so the view glides instead of heaving.
local function applyCameraOffset()
	local hum = C.Util.humanoid(player)
	local hrp = C.Util.hrp(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not hum or not hrp then
		return
	end
	local fix = Vector3.new(0, 0, 0)
	if firstPerson and head then
		-- where the head would be with no animation: a steady height above the root
		local steady = hrp.Position.Y + 1.5
		fix = Vector3.new(0, steady - head.Position.Y, 0)
	end
	if os.clock() > shakeUntil then
		shakeVec = Vector3.new(0, 0, 0)
	end
	hum.CameraOffset = fix + shakeVec
end

-- every lamp in the house goes dark for a moment (only on your screen)
local function blackout(duration, includeLantern)
	dimmed = true
	local lights = CollectionService:GetTagged("HouseLight")
	for _, l in ipairs(lights) do
		l.Enabled = false
	end
	local lantern
	local hrp = C.Util.hrp(player)
	if includeLantern and hrp then
		lantern = hrp:FindFirstChild("Lantern")
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < duration do
			if lantern then
				lantern.Brightness = (math.random() < 0.5) and 0 or 1.4
			end
			task.wait(0.07 + math.random() * 0.1)
		end
		for _, l in ipairs(lights) do
			l.Enabled = true
		end
		if lantern then
			lantern.Brightness = 1.4
		end
		dimmed = false
	end)
end

local function silhouette(cf, scale)
	scale = scale or 1
	local m = Instance.new("Model")
	local parts = {}
	local function add(size, offset, color, material, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Size = size * scale
		p.CFrame = cf * CFrame.new(offset * scale)
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.Parent = m
		table.insert(parts, p)
	end
	local black = Color3.fromRGB(6, 6, 8)
	add(Vector3.new(1.5, 6.6, 0.8), Vector3.new(0, 3.5, 0), black)
	add(Vector3.new(1.1, 1.1, 1.1), Vector3.new(0, 7.4, 0), black, nil, Enum.PartType.Ball)
	add(Vector3.new(0.35, 5.8, 0.35), Vector3.new(-1, 3.8, 0), black)
	add(Vector3.new(0.35, 5.8, 0.35), Vector3.new(1, 3.8, 0), black)
	for side = -1, 1, 2 do
		add(Vector3.new(0.16, 0.1, 0.05), Vector3.new(side * 0.25, 7.5, -0.56), Color3.fromRGB(255, 225, 200), Enum.Material.Neon)
	end
	m.Parent = Workspace
	return m, parts
end

local function vanish(m, parts, time)
	for _, p in ipairs(parts) do
		TweenService:Create(p, TweenInfo.new(time or 0.25), { Transparency = 1 }):Play()
	end
	task.delay((time or 0.25) + 0.05, function()
		m:Destroy()
	end)
end

---------------------------------------------------------------- scares

-- Scare 1: hallway. Lights die for 1.5s; a figure stands at the end of the corridor.
local function hallwayScare()
	if not refreshFrame() then
		return
	end
	blackout(1.5, false)
	local hrp = C.Util.hrp(player)
	local endCf = houseCf * CFrame.new(0, 0, D2 - 2.5)
	local look = CFrame.lookAt(endCf.Position, Vector3.new(hrp.Position.X, endCf.Position.Y, hrp.Position.Z))
	local m, parts = silhouette(look)
	play(C.Config.Sounds.NightSting, endCf.Position, 1)
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 4 do
			local h = C.Util.hrp(player)
			-- it's gone when you walk toward it
			if not h or (h.Position - endCf.Position).Magnitude < 10 then
				break
			end
			task.wait(0.05)
		end
		vanish(m, parts, 0.15)
	end)
end

-- Scare 2: the wardrobe. Doors fly open, a pale mannequin lunges at you.
local function wardrobeScare()
	local m = houseModel()
	local w = m and m:FindFirstChild("Wardrobe")
	local cam = Workspace.CurrentCamera
	if not w or not cam then
		return
	end
	for _, d in ipairs(w:GetChildren()) do
		if d.Name == "WardrobeDoor" then
			local side = (d.CFrame:PointToObjectSpace(w:GetPivot().Position).X > 0) and 1 or -1
			local hinge = d.CFrame * CFrame.new(-side * 0.95, 0, 0)
			local rel = hinge:ToObjectSpace(d.CFrame)
			TweenService:Create(d, TweenInfo.new(0.12), { CFrame = hinge * CFrame.Angles(0, side * 1.7, 0) * rel }):Play()
			task.delay(1.6, function()
				TweenService:Create(d, TweenInfo.new(0.1), { CFrame = hinge * rel }):Play()
			end)
		end
	end
	local body = w:FindFirstChild("WardrobeBody")
	local start = body.CFrame * CFrame.new(0, -3.6, 0)
	local towardCam = CFrame.lookAt(start.Position, Vector3.new(cam.CFrame.Position.X, start.Position.Y, cam.CFrame.Position.Z))
	local mm = Instance.new("Model")
	local parts = {}
	local function add(size, offset, color, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Size = size
		p.CFrame = towardCam * CFrame.new(offset)
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.Parent = mm
		table.insert(parts, { p, offset })
	end
	local pale = Color3.fromRGB(214, 206, 196)
	add(Vector3.new(1.6, 3, 0.9), Vector3.new(0, 4, 0), pale)
	add(Vector3.new(1.2, 1.4, 1.1), Vector3.new(0, 6.2, 0), pale)
	add(Vector3.new(0.4, 3, 0.4), Vector3.new(-1.1, 4.6, -0.8), pale)
	add(Vector3.new(0.4, 3, 0.4), Vector3.new(1.1, 4.6, -0.8), pale)
	add(Vector3.new(0.6, 0.1, 0.05), Vector3.new(0, 5.9, -0.56), Color3.fromRGB(20, 0, 0))
	mm.Parent = Workspace
	play(C.Config.Sounds.Screech, start.Position, 1)
	shake(1.1, 0.6)
	C.fovPunch = -14
	-- lunge toward the camera
	local target = CFrame.lookAt(cam.CFrame.Position + cam.CFrame.LookVector * 3 - Vector3.new(0, 5, 0), cam.CFrame.Position - Vector3.new(0, 5, 0))
	local v = Instance.new("CFrameValue")
	v.Value = towardCam
	v.Changed:Connect(function(cf)
		for _, pp in ipairs(parts) do
			pp[1].CFrame = cf * CFrame.new(pp[2])
		end
	end)
	TweenService:Create(v, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = target }):Play()
	task.delay(0.6, function()
		C.fovPunch = 0
		for _, pp in ipairs(parts) do
			TweenService:Create(pp[1], TweenInfo.new(0.2), { Transparency = 1 }):Play()
		end
		task.wait(0.25)
		mm:Destroy()
		v:Destroy()
	end)
end

-- The Merchant appears: every lamp dies, and when they come back it is standing there.
local function ghostAppears()
	local hrp = C.Util.hrp(player)
	blackout(1.2, true)
	shake(0.35, 0.5)
	if hrp then
		play(C.Config.Sounds.NightSting, hrp.Position, 0.8)
		play(C.Config.Sounds.Creak, hrp.Position - hrp.CFrame.LookVector * 5, 0.9, 0.6)
	end
end

-- It recoils from your light.
local function ghostRepelled()
	local hrp = C.Util.hrp(player)
	if hrp then
		play(C.Config.Sounds.Screech, hrp.Position, 0.7, 0.55)
	end
	shake(0.6, 0.5)
	blackout(0.5, false)
end

-- It grabs you: a red flash, a scream, a violent shake.
local function ghostGrabs()
	local hrp = C.Util.hrp(player)
	if hrp then
		play(C.Config.Sounds.Screech, hrp.Position, 1, 0.9)
	end
	shake(1.8, 0.9)
	blackout(1.4, true)
	C.fovPunch = -18
	task.delay(0.5, function()
		C.fovPunch = 0
	end)
	if flashCC then
		flashCC.TintColor = Color3.fromRGB(255, 70, 70)
		flashCC.Brightness = -0.15
		TweenService:Create(flashCC, TweenInfo.new(1.2), { TintColor = Color3.fromRGB(255, 255, 255), Brightness = 0 }):Play()
	end
end

-- Quiet dread while you work: lights that die, a knock, something breathing behind you.
local function dreadTick()
	local hrp = C.Util.hrp(player)
	local stage = C.State:GetAttribute("HouseStage") or 0
	if not hrp or C.State:GetAttribute("Night") ~= 2 or not C.State:GetAttribute("HouseActive") or stage < 1 or stage > 4 or not House.inside(hrp.Position) then
		nextDread = 0
		return
	end
	if nextDread == 0 then
		nextDread = os.clock() + 25 + math.random() * 25
	end
	if os.clock() < nextDread then
		return
	end
	nextDread = os.clock() + 35 + math.random() * 35
	local back = hrp.Position - hrp.CFrame.LookVector * 7
	local pick = math.random(3)
	if pick == 1 then
		blackout(0.9 + math.random() * 0.8, false)
		play(C.Config.Sounds.SlowSteps, back, 0.8, 0.9)
	elseif pick == 2 then
		local a = math.random() * math.pi * 2
		play(C.Config.Sounds.Creak, hrp.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * 14, 1, 0.5)
		shake(0.2, 0.3)
	else
		play(C.Config.Sounds.Wind, back, 0.9, 0.4)
		play(C.Config.Sounds.Howl, hrp.Position + hrp.CFrame.LookVector * 20, 0.35, 0.5)
	end
end

-- Scare 3: the hidden room. Lights out for 2s, lantern flickers, a heartbeat,
-- and footsteps that keep coming from just behind you while you stay in there.
local function secretScare()
	blackout(2, true)
	local hb = Instance.new("Sound")
	hb.SoundId = C.Config.Sounds.Heartbeat
	hb.Looped = true
	hb.Volume = 0.6
	hb.Parent = Workspace.CurrentCamera
	hb:Play()
	task.spawn(function()
		local nextStep = os.clock() + 4
		while true do
			task.wait(0.25)
			local hrp = C.Util.hrp(player)
			if not hrp or roomAt(hrp.Position) ~= "Secret Room" then
				break
			end
			if os.clock() > nextStep then
				nextStep = os.clock() + 5 + math.random() * 4
				play(C.Config.Sounds.SlowSteps, hrp.Position - hrp.CFrame.LookVector * 6, 0.7, 0.9)
			end
		end
		TweenService:Create(hb, TweenInfo.new(2), { Volume = 0 }):Play()
		task.delay(2.1, function()
			hb:Destroy()
		end)
	end)
end

---------------------------------------------------------------- keypad

local function buildKeypad(gui)
	local panel = UI.make("Frame", {
		Name = "Keypad",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(300, 390),
		BackgroundColor3 = Color3.fromRGB(24, 20, 16),
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	}, { UI.corner(12), UI.stroke(C.UI.Colors.PanelEdge, 1.5, 0.3) })
	UI.responsive(panel)
	refs.keypad = panel
	UI.make("TextLabel", {
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Font = UI.FontLabel,
		TextSize = 16,
		TextColor3 = UI.Colors.Gold,
		Text = "BRASS COMBINATION LOCK",
		ZIndex = 21,
		Parent = panel,
	})
	refs.display = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 44),
		Size = UDim2.fromOffset(220, 54),
		BackgroundColor3 = Color3.fromRGB(10, 8, 6),
		Font = UI.FontDisplay,
		TextSize = 36,
		TextColor3 = Color3.fromRGB(240, 210, 150),
		Text = "_ _ _ _",
		ZIndex = 21,
		Parent = panel,
	}, { UI.corner(6) })
	local entered = ""
	local function show()
		local s = ""
		for i = 1, 4 do
			s = s .. (string.sub(entered, i, i) ~= "" and string.sub(entered, i, i) or "_") .. (i < 4 and " " or "")
		end
		refs.display.Text = s
	end
	refs.resetKeypad = function()
		entered = ""
		show()
		refs.display.TextColor3 = Color3.fromRGB(240, 210, 150)
	end
	local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK" }
	for i, k in ipairs(keys) do
		local row, col = math.floor((i - 1) / 3), (i - 1) % 3
		UI.button({
			Position = UDim2.fromOffset(40 + col * 76, 114 + row * 62),
			Size = UDim2.fromOffset(68, 54),
			Text = k,
			TextSize = 24,
			TextColor3 = UI.Colors.Text,
			ZIndex = 21,
			Parent = panel,
		}, function()
			UI.sfx("click")
			if k == "C" then
				entered = ""
			elseif k == "OK" then
				if #entered == 4 then
					C.Remotes.get("House"):FireServer("code", entered)
				end
				return
			elseif #entered < 4 then
				entered = entered .. k
			end
			show()
		end)
	end
	local closeBtn = UI.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.fromOffset(120, 30),
		Text = "Close",
		TextSize = 16,
		TextColor3 = UI.Colors.Text,
		ZIndex = 21,
		Parent = panel,
	}, function()
		panel.Visible = false
	end)
	-- while the keypad is open, a modal button unlocks the mouse (first person locks it)
	closeBtn.Modal = true
end

---------------------------------------------------------------- per-frame details

-- The Merchant, as you feel it: a heartbeat that quickens as it nears, a sting the moment
-- you first see it, and a shiver in the camera when it is close.
local function ghostEffects(cam)
	local ghost = Workspace:FindFirstChild("MerchantGhost")
	if not ghostBeat then
		ghostBeat = Instance.new("Sound")
		ghostBeat.SoundId = C.Config.Sounds.Heartbeat
		ghostBeat.Looped = true
		ghostBeat.Volume = 0
		ghostBeat.Parent = cam
		ghostBeat:Play()
	end
	local root = ghost and ghost.PrimaryPart
	if not root then
		ghostBeat.Volume = ghostBeat.Volume * 0.9
		ghostNear = false
		ghostSeen = false
		return
	end
	local to = root.Position - cam.CFrame.Position
	local d = to.Magnitude
	ghostBeat.Volume = math.clamp((34 - d) / 34, 0, 1) * 1.1
	ghostBeat.PlaybackSpeed = 0.9 + math.clamp((20 - d) / 20, 0, 1) * 0.7
	ghostNear = d < 26
	local seen = d < 60 and to.Unit:Dot(cam.CFrame.LookVector) > 0.5
	if seen and not ghostSeen then
		play(C.Config.Sounds.NightSting, root.Position, 1)
		shake(0.5, 0.4)
	end
	ghostSeen = seen
	if d < 9 then
		shakeUntil = math.max(shakeUntil, os.clock() + 0.15)
		shakeVec = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 0.12 * (9 - d) / 9
	end
end

local rockT = 0
local function tickDetails(dt)
	local cam = Workspace.CurrentCamera
	local hrp = C.Util.hrp(player)
	if not cam or not hrp or not refreshFrame() then
		return
	end
	local near = (hrp.Position - houseCf.Position).Magnitude < 70
	if not near then
		return
	end
	ghostEffects(cam)
	-- eyes that follow you
	for _, pupil in ipairs(CollectionService:GetTagged("HousePupil")) do
		local home = pupil:GetAttribute("Home")
		if typeof(home) == "CFrame" then
			local rel = home:PointToObjectSpace(cam.CFrame.Position)
			local dx = math.clamp(rel.X * 0.02, -0.08, 0.08)
			local dy = math.clamp(rel.Y * 0.02, -0.04, 0.04)
			pupil.CFrame = home * CFrame.new(-dx, dy, 0)
		end
	end
	-- the rocking chair rocks only while you're not looking at it
	for _, chairModel in ipairs(CollectionService:GetTagged("RockingChair")) do
		local seat = chairModel.PrimaryPart
		if seat then
			local home = chairModel:GetAttribute("Home")
			if typeof(home) ~= "CFrame" then
				home = chairModel:GetPivot()
				chairModel:SetAttribute("Home", home)
			end
			local toChair = (seat.Position - cam.CFrame.Position)
			local looking = toChair.Unit:Dot(cam.CFrame.LookVector) > 0.55 and toChair.Magnitude < 40
			chairModel:SetAttribute("Amp", math.clamp((chairModel:GetAttribute("Amp") or 0) + (looking and -dt * 0.4 or dt * 0.6), 0, 0.22))
			rockT = rockT + dt * 2.4
			chairModel:PivotTo(home * CFrame.new(0, 0, 0) * CFrame.Angles(math.sin(rockT) * chairModel:GetAttribute("Amp"), 0, 0))
		end
	end
	-- lamps flicker (unless a blackout is running)
	if not dimmed then
		for _, l in ipairs(CollectionService:GetTagged("HouseFlicker")) do
			local base = l:GetAttribute("Base") or 1
			local r = math.random()
			l.Brightness = base * ((r < (ghostNear and 0.3 or 0.03)) and 0.08 or (0.85 + math.random() * 0.25))
		end
	end
end

-- floorboards that creak under your own feet
local lastCreak = 0
local function watchCreaks()
	for _, plank in ipairs(CollectionService:GetTagged("CreakPlank")) do
		plank.Touched:Connect(function(hit)
			local char = player.Character
			if char and hit:IsDescendantOf(char) and os.clock() - lastCreak > 1.6 then
				lastCreak = os.clock()
				play(C.Config.Sounds.Creak, plank.Position, 0.7, 0.85 + math.random() * 0.3)
			end
		end)
	end
end

-- thunder and lightning while you're in or near the house on night 2
local function weatherLoop()
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "GobiLightning"
	cc.Parent = Lighting
	flashCC = cc
	while true do
		task.wait(35 + math.random() * 40)
		local hrp = C.Util.hrp(player)
		if C.State:GetAttribute("Night") == 2 and hrp and refreshFrame() and (hrp.Position - houseCf.Position).Magnitude < 120 then
			cc.Brightness = 0.35
			TweenService:Create(cc, TweenInfo.new(0.4), { Brightness = 0 }):Play()
			task.wait(0.8 + math.random() * 1.5)
			play(C.Config.Sounds.Thunder, hrp.Position + Vector3.new(0, 40, 0), 0.6)
		end
	end
end

-- Inside the house the camera goes first person: tight rooms, nothing behind you
-- you can see coming. Outside it returns to the normal follow camera.
local function updateCamera()
	local hrp = C.Util.hrp(player)
	local want = hrp ~= nil and House.inside(hrp.Position) and not player:GetAttribute("Downed") and not player:GetAttribute("Dead")
	if want == firstPerson then
		return
	end
	firstPerson = want
	if want then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	else
		player.CameraMode = Enum.CameraMode.Classic
		-- push the camera back out to a normal distance
		player.CameraMinZoomDistance = 11
		task.delay(0.15, function()
			player.CameraMinZoomDistance = 0.5
		end)
	end
end

local function checkTriggers()
	local night = C.State:GetAttribute("Night") or 0
	if night ~= lastNight then
		lastNight = night
		seenHallway, seenSecret = false, false
	end
	if night ~= 2 or player:GetAttribute("Dead") then
		return
	end
	local hrp = C.Util.hrp(player)
	if not hrp then
		return
	end
	local room = roomAt(hrp.Position)
	if room == "Hallway" and not seenHallway then
		for _, t in ipairs(CollectionService:GetTagged("HouseTrigger")) do
			local rel = t.CFrame:PointToObjectSpace(hrp.Position)
			if math.abs(rel.X) < t.Size.X / 2 and math.abs(rel.Z) < t.Size.Z / 2 + 1 then
				seenHallway = true
				hallwayScare()
			end
		end
	elseif room == "Secret Room" and not seenSecret then
		seenSecret = true
		secretScare()
	end
end

---------------------------------------------------------------- init

function House.init(ctx)
	C = ctx
	UI = ctx.UI
	ctx.House = House
	buildKeypad(ctx.gui)
	C.Remotes.get("House").OnClientEvent:Connect(function(kind)
		if kind == "keypad" then
			refs.resetKeypad()
			refs.keypad.Visible = true
		elseif kind == "keypad_ok" then
			refs.display.TextColor3 = UI.Colors.Good
			UI.sfx("open")
			task.delay(0.8, function()
				refs.keypad.Visible = false
			end)
		elseif kind == "keypad_wrong" then
			refs.display.TextColor3 = UI.Colors.Danger
			UI.sfx("whoosh")
			task.delay(0.7, function()
				refs.resetKeypad()
			end)
		elseif kind == "slam" then
			shake(0.8, 0.45)
		elseif kind == "wardrobe" then
			wardrobeScare()
		elseif kind == "ghost_appear" then
			ghostAppears()
		elseif kind == "ghost_repel" then
			ghostRepelled()
		elseif kind == "ghost_hit" then
			ghostGrabs()
		end
	end)
	task.spawn(function()
		-- the house is built by the server; wait for it, then hook its details
		local m
		repeat
			task.wait(1)
			m = houseModel()
		until m
		task.wait(1)
		watchCreaks()
		RunService.RenderStepped:Connect(function(dt)
			local ok, err = pcall(tickDetails, dt)
			if not ok then
				warn("[House] " .. tostring(err))
			end
		end)
	end)
	RunService.RenderStepped:Connect(function()
		pcall(applyCameraOffset)
	end)
	task.spawn(weatherLoop)
	task.spawn(function()
		while true do
			task.wait(0.2)
			pcall(updateCamera)
			pcall(dreadTick)
			local ok, err = pcall(checkTriggers)
			if not ok then
				warn("[House] " .. tostring(err))
			end
			-- close the keypad if you walk away from it
			if refs.keypad.Visible then
				local hrp = C.Util.hrp(player)
				if not hrp or not House.inside(hrp.Position) then
					refs.keypad.Visible = false
				end
			end
		end
	end)
end

return House
