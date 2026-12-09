-- The siege on this client: round / build-time panel, enemy counter, fort integrity, incoming-direction
-- arrows, boss health bar, reward and perk-vote cards, and the story cutscenes (arrival, boss intro,
-- boss death, the revelation). Everything is driven by GameState attributes and the "Story" remote.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local WaveHUD = {}

local C, UI
local player = Players.LocalPlayer
local refs = {}
local cutsceneActive = false
local cardsActive = false
local incoming = {}
local voteOptions
local myVote
local lastPhase = ""

local function sfx(key, volume, pitch)
	local id = C.Config.Sounds[key]
	if not id or id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.5
	s.PlaybackSpeed = pitch or 1
	s.Parent = Workspace.CurrentCamera
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
end

local function fortOrigin()
	local f = Workspace:FindFirstChild("Fort")
	return f and f:GetAttribute("Origin")
end

local ROMAN = { "I", "II", "III" }

---------------------------------------------------------------- letterbox and text cards

local function setBars(on, time)
	local h = on and 0.12 or 0
	-- the top bar also covers the strip under Roblox's top bar (the GUI inset), so the frame is even
	UI.tween(refs.barTop, time or 0.8, { Size = UDim2.new(1, 0, h, on and 64 or 0) })
	UI.tween(refs.barBottom, time or 0.8, { Size = UDim2.new(1, 0, h, 0) })
end

local function fadeLabel(l, to, t)
	UI.tween(l, t or 0.6, { TextTransparency = to, TextStrokeTransparency = to == 0 and 0.6 or 1 }, Enum.EasingStyle.Sine)
end

local function showTitle(text, sub, hold)
	refs.titleMain.Text = text
	refs.titleSub.Text = sub or ""
	refs.titleMain.TextTransparency = 1
	refs.titleSub.TextTransparency = 1
	fadeLabel(refs.titleMain, 0, 1.2)
	fadeLabel(refs.titleSub, 0, 1.6)
	task.delay(hold, function()
		fadeLabel(refs.titleMain, 1, 1)
		fadeLabel(refs.titleSub, 1, 1)
	end)
end

local cardToken = 0
local function playCards(title, lines, kind, closing, nextTitle)
	cardToken = cardToken + 1
	local my = cardToken
	cardsActive = true
	C.cardsActive = true -- other panels (dialogue, task banners, tracker) step aside
	setBars(true, 1.2)
	local per = (kind == "victory" or kind == "case") and 5.6 or 3.4
	local text = refs.cardText
	text.TextTransparency = 1
	task.spawn(function()
		showTitle(title, kind == "arrival" and "CAMP ONE" or "", 3.4)
		task.wait(kind == "victory" and 1 or 3)
		for _, line in ipairs(lines) do
			if my ~= cardToken then
				return
			end
			text.Text = line
			text.TextTransparency = 1
			fadeLabel(text, 0, 0.7)
			sfx("UIHover", 0.15, 0.7)
			task.wait(per - 0.7)
			fadeLabel(text, 1, 0.7)
			task.wait(0.7)
		end
		if my ~= cardToken then
			return
		end
		if closing then
			refs.titleMain.Text = closing
			refs.titleSub.Text = nextTitle or ""
			refs.titleMain.TextTransparency = 1
			refs.titleSub.TextTransparency = 1
			fadeLabel(refs.titleMain, 0, 1.6)
			task.wait(2)
			fadeLabel(refs.titleSub, 0, 1.6)
			task.wait(5)
			fadeLabel(refs.titleMain, 1, 1.2)
			fadeLabel(refs.titleSub, 1, 1.2)
			task.wait(1.2)
		end
		if my == cardToken then
			setBars(false, 1)
			cardsActive = false
			C.cardsActive = false
		end
	end)
end

---------------------------------------------------------------- camera cutscenes

local function runCutscene(duration, step, fov)
	local camera = Workspace.CurrentCamera
	local saved = { type = camera.CameraType, fov = camera.FieldOfView }
	cutsceneActive = true
	setBars(true, 0.8)
	local t0 = os.clock()
	camera.CameraType = Enum.CameraType.Scriptable
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - t0
		if t >= duration then
			conn:Disconnect()
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = saved.fov
			local hum = C.Util.humanoid(player)
			if hum then
				camera.CameraSubject = hum
			end
			cutsceneActive = false
			if not cardsActive then
				setBars(false, 1)
			end
			return
		end
		local cf, f = step(t, dt)
		if cf then
			camera.CFrame = cf
		end
		camera.FieldOfView = f or fov or 70
	end)
end

local function bossPos()
	local folder = Workspace:FindFirstChild("Monsters")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:GetAttribute("Boss") then
				local pose = m:GetAttribute("Pose")
				if pose then
					return pose.Position, m
				end
			end
		end
	end
	local o = fortOrigin()
	return o and (o.Position + Vector3.new(0, 0, 78)) or Vector3.new(0, 0, 0), nil
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function dustAt(pos, n, size)
	local mfx = C.MonsterFX
	if mfx and mfx.dust then
		mfx.dust(pos, n, size)
	end
end

local function bossIntro(data)
	local o = fortOrigin()
	if not o then
		return
	end
	local P = o.Position + Vector3.new(0, 0, 78)
	local gp = P
	local nextDust = 0
	task.delay(5.2, function()
		showTitle(data.title, data.subtitle, 4)
	end)
	task.delay(7.6, function()
		if data.lines and data.lines[1] then
			refs.cardText.Text = data.lines[1]
			refs.cardText.TextTransparency = 1
			fadeLabel(refs.cardText, 0, 0.8)
			task.delay(3.4, function()
				fadeLabel(refs.cardText, 1, 0.8)
			end)
		end
	end)
	sfx("Thunder", 0.8, 0.6)
	runCutscene(10.2, function(t)
		local cam
		local look
		local fov = 68
		if t < 2.6 then
			-- the ground cracks open
			local k = t / 2.6
			cam = P + Vector3.new(-28 + k * 6, 5 + k * 2, -38 + k * 6)
			look = P + Vector3.new(0, 2 + k * 3, 0)
			if t > nextDust then
				nextDust = t + 0.25
				dustAt(P + Vector3.new((math.random() - 0.5) * 18, 0.5, (math.random() - 0.5) * 18), 10, 5)
			end
			if C.shakeCamera and math.random() < 0.15 then
				C.shakeCamera(0.12 + k * 0.4, 0.2)
			end
		elseif t < 7 then
			-- it rises: the camera climbs with it
			local bp = bossPos()
			local k = ease((t - 2.6) / 4.4)
			cam = bp + Vector3.new(lerp(-26, -34, k), lerp(5, 21, k), lerp(-36, -44, k))
			look = bp + Vector3.new(0, lerp(4, 17, k), 0)
			fov = lerp(66, 50, k)
			if t > nextDust and t < 4.2 then
				nextDust = t + 0.2
				dustAt(bp + Vector3.new((math.random() - 0.5) * 16, 0.5, (math.random() - 0.5) * 16), 12, 6)
			end
		else
			-- pull back to the fort's point of view
			local bp = bossPos()
			local k = ease((t - 7) / 3.2)
			local from = bp + Vector3.new(-34, 21, -44)
			local to = o.Position + Vector3.new(6, 17, 22)
			cam = from:Lerp(to, k)
			look = bp + Vector3.new(0, lerp(17, 12, k), 0)
			fov = lerp(50, 62, k)
		end
		return CFrame.lookAt(cam, look), fov
	end)
end

local function bossDeath()
	local center = bossPos()
	local flashDone = false
	sfx("Thunder", 0.9, 0.5)
	runCutscene(8, function(t)
		local bp = center
		local pos, m = bossPos()
		if m then
			bp = pos
		end
		local ang = math.rad(205 + t * 14)
		local r = lerp(60, 44, ease(t / 8))
		local cam = bp + Vector3.new(math.cos(ang) * r, lerp(12, 26, ease(t / 8)), math.sin(ang) * r)
		local look = bp + Vector3.new(0, lerp(14, 8, ease(t / 8)), 0)
		if t > 3.4 and not flashDone then
			flashDone = true
			refs.flash.BackgroundTransparency = 0.1
			UI.tween(refs.flash, 1.6, { BackgroundTransparency = 1 })
			dustAt(bp + Vector3.new(0, 2, 0), 50, 9)
			if C.shakeCamera then
				C.shakeCamera(1, 1)
			end
		end
		return CFrame.lookAt(cam, look), lerp(55, 48, ease(t / 8))
	end)
end

---------------------------------------------------------------- panels

local function chipLine(parent, rw, lost)
	for _, c in ipairs(parent:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local function chip(text, color)
		UI.make("TextLabel", {
			Size = UDim2.new(0, 0, 0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = Color3.fromRGB(30, 28, 38),
			BackgroundTransparency = 0.1,
			Text = "  " .. text .. "  ",
			Font = UI.FontBold,
			TextSize = 15,
			TextColor3 = color,
			Parent = parent,
		}, { UI.corner(6) })
	end
	if rw.Coins and rw.Coins > 0 then
		chip("+" .. rw.Coins .. " coins each", UI.Colors.Gold)
	end
	for _, res in ipairs(C.Config.Econ.Resources) do
		if rw[res] and rw[res] > 0 then
			local l = lost and lost[res] or 0
			chip("+" .. (rw[res] - l) .. " " .. string.lower(C.Config.Econ.Names[res]) .. (l > 0 and (" (" .. l .. " lost: storage full)") or ""), l > 0 and UI.Colors.Warn or UI.Colors.Good)
		end
	end
end

local function showReward(r, rw, lost)
	refs.rewardTitle.Text = "ROUND " .. r .. " CLEARED  ·  A SUPPLY CHEST WAITS INSIDE THE GATE"
	chipLine(refs.rewardChips, rw, lost)
	refs.reward.Visible = true
	refs.reward.Position = UDim2.new(0.5, 0, 0, 120)
	UI.fadeTree(refs.reward, 1, 0)
	UI.fadeTree(refs.reward, 0, 0.4)
	UI.tween(refs.reward, 0.5, { Position = UDim2.new(0.5, 0, 0, 150) }, Enum.EasingStyle.Back)
	sfx("ClockChime", 0.5, 1.1)
	task.delay(7, function()
		UI.fadeTree(refs.reward, 1, 0.6)
	end)
end

local function castVote(i)
	if not voteOptions or not voteOptions[i] then
		return
	end
	myVote = i
	C.Remotes.get("Story"):FireServer("Vote", i)
	for k, card in ipairs(refs.perkCards) do
		local sel = k == i
		UI.tween(card, 0.2, { BackgroundTransparency = sel and 0.02 or 0.35 })
		local st = card:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = sel and UI.Colors.Gold or UI.Colors.PanelEdge
			st.Thickness = sel and 3 or 1
			st.Transparency = sel and 0 or 0.7
		end
	end
	sfx("UIClick", 0.4, 1)
end

local function showVote(options, seconds)
	voteOptions = options
	myVote = nil
	refs.perk.Visible = true
	UI.fadeTree(refs.perk, 1, 0)
	UI.fadeTree(refs.perk, 0, 0.4)
	for i, card in ipairs(refs.perkCards) do
		local id = options[i]
		card.Visible = id ~= nil
		if id then
			local def = C.Config.Perks[id]
			card:FindFirstChild("Name").Text = def.Name
			card:FindFirstChild("Desc").Text = def.Desc
			card.BackgroundTransparency = 0.2
			local st = card:FindFirstChildOfClass("UIStroke")
			if st then
				st.Color = UI.Colors.PanelEdge
				st.Thickness = 1
				st.Transparency = 0.7
			end
		end
	end
	refs.perkEnds = os.clock() + seconds
	refs.perkTotal = seconds
	sfx("open", 0.4, 1)
end

local function hideVote()
	refs.perkEnds = nil
	UI.fadeTree(refs.perk, 1, 0.5)
	task.delay(0.55, function()
		if not refs.perkEnds then
			refs.perk.Visible = false
		end
	end)
end

---------------------------------------------------------------- incoming arrows

local function addIncoming(side, summary)
	local dirs = { N = Vector3.new(0, 0, 1), S = Vector3.new(0, 0, -1), E = Vector3.new(1, 0, 0), W = Vector3.new(-1, 0, 0) }
	local parts = {}
	for kind, n in pairs(summary) do
		table.insert(parts, n .. " " .. C.Config.Monsters[kind].Name)
	end
	table.sort(parts)
	local f = UI.make("Frame", { Size = UDim2.new(0, 150, 0, 54), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = refs.arrows })
	local arrow = UI.make("TextLabel", { Name = "Arrow", Size = UDim2.new(0, 34, 0, 34), Position = UDim2.new(0.5, -17, 0, 0), Text = "▲", Font = UI.FontHeavy, TextSize = 34, TextColor3 = UI.Colors.Danger, Parent = f })
	UI.textShadow(arrow, 0.3)
	local label = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0, 36), Text = table.concat(parts, ", "), TextSize = 13, Font = UI.FontBold, TextColor3 = Color3.fromRGB(255, 210, 190), Parent = f })
	UI.textShadow(label, 0.3)
	table.insert(incoming, { frame = f, arrow = arrow, dir = dirs[side] or dirs.N, untilT = os.clock() + 9 })
	sfx("Whoosh", 0.4, 0.7)
end

local function updateArrows()
	local cam = Workspace.CurrentCamera
	local vp = cam.ViewportSize
	local now = os.clock()
	for i = #incoming, 1, -1 do
		local a = incoming[i]
		if now > a.untilT then
			a.frame:Destroy()
			table.remove(incoming, i)
		else
			local rel = cam.CFrame:VectorToObjectSpace(a.dir)
			local ang = math.atan2(rel.X, -rel.Z)
			a.frame.Position = UDim2.new(0.5, math.sin(ang) * vp.X * 0.36, 0.5, -math.cos(ang) * vp.Y * 0.32)
			a.arrow.Rotation = math.deg(ang)
			local left = a.untilT - now
			a.arrow.TextTransparency = left < 1.5 and (1 - left / 1.5) or (0.15 + 0.35 * math.abs(math.sin(now * 5)))
		end
	end
end

---------------------------------------------------------------- build the gui

local function buildGui()
	local gui = C.gui
	-- letterbox
	refs.barTop = UI.make("Frame", { Name = "BarTop", Position = UDim2.new(0, 0, 0, -64), Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 50, Parent = gui })
	refs.barBottom = UI.make("Frame", { Name = "BarBottom", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Color3.new(0, 0, 0), ZIndex = 50, Parent = gui })
	refs.titleMain = UI.make("TextLabel", { Name = "CineTitle", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.36, 0), Size = UDim2.new(0.9, 0, 0, 64), Text = "", Font = UI.FontDisplay, TextSize = 52, TextColor3 = UI.Colors.Gold, TextTransparency = 1, ZIndex = 52, Parent = gui })
	UI.textShadow(refs.titleMain, 0.5)
	refs.titleSub = UI.make("TextLabel", { Name = "CineSub", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.36, 48), Size = UDim2.new(0.9, 0, 0, 30), Text = "", Font = UI.FontLabel, TextSize = 22, TextColor3 = UI.Colors.Sand, TextTransparency = 1, ZIndex = 52, Parent = gui })
	UI.textShadow(refs.titleSub, 0.5)
	refs.cardText = UI.make("TextLabel", { Name = "CineText", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.86, 0), Size = UDim2.new(0.62, 0, 0, 90), Text = "", Font = UI.FontJournal, TextSize = 22, TextWrapped = true, TextColor3 = UI.Colors.Paper, TextTransparency = 1, ZIndex = 52, Parent = gui })
	UI.textShadow(refs.cardText, 0.3)
	refs.flash = UI.make("Frame", { Name = "Flash", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 55, Active = false, Parent = gui })

	-- siege panel (left)
	local p = UI.panel({
		Name = "SiegePanel",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.38, 0),
		Size = UDim2.new(0, 220, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Parent = gui,
	})
	UI.padding(12, 14).Parent = p
	UI.make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = p })
	refs.sTitle = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 14), Font = UI.FontBold, TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Text = "", Parent = p })
	refs.sName = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 24), Font = UI.FontDisplay, TextSize = 19, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2, Text = "", Parent = p })
	refs.sBig = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 40), Font = UI.FontHeavy, TextSize = 34, TextColor3 = UI.Colors.Text, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 3, Text = "", Parent = p })
	refs.sSub = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.Font, TextSize = 13, TextWrapped = true, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 4, Text = "", Parent = p })
	local fortBack = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 12), BackgroundColor3 = Color3.fromRGB(20, 18, 24), LayoutOrder = 5, Parent = p }, { UI.corner(6) })
	refs.fortFill = UI.make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = UI.Colors.Good, Parent = fortBack }, { UI.corner(6) })
	refs.fortText = UI.make("TextLabel", { Size = UDim2.new(1, 0, 1, 0), Font = UI.FontBold, TextSize = 10, Text = "", TextColor3 = Color3.new(1, 1, 1), Parent = fortBack })
	refs.sGate = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 16), Font = UI.FontBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 6, Text = "", Parent = p })
	refs.sHelp = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.Font, TextSize = 12, TextWrapped = true, TextColor3 = UI.Colors.Sand, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 7, Text = "", Parent = p })
	refs.siege = p

	-- boss bar
	local b = UI.make("Frame", { Name = "BossBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 112), Size = UDim2.new(0, 560, 0, 54), BackgroundTransparency = 1, Visible = false, Parent = gui })
	refs.bossName = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 22), Font = UI.FontDisplay, TextSize = 20, TextColor3 = Color3.fromRGB(255, 214, 190), Text = "", Parent = b })
	UI.textShadow(refs.bossName, 0.3)
	local back = UI.make("Frame", { Position = UDim2.new(0, 0, 0, 26), Size = UDim2.new(1, 0, 0, 18), BackgroundColor3 = Color3.fromRGB(14, 10, 12), BackgroundTransparency = 0.1, Parent = b }, { UI.corner(4), UI.stroke(Color3.fromRGB(255, 120, 90), 1.5, 0.3) })
	refs.bossFill = UI.make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(196, 44, 40), Parent = back }, { UI.corner(4), UI.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 120, 100), Color3.fromRGB(120, 20, 24)) }) })
	refs.bossGhost = UI.make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(255, 220, 200), BackgroundTransparency = 0.5, ZIndex = 0, Parent = back }, { UI.corner(4) })
	for _, f in ipairs({ 0.33, 0.66 }) do
		UI.make("Frame", { Position = UDim2.new(f, 0, 0, -3), Size = UDim2.new(0, 2, 1, 6), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.2, ZIndex = 3, Parent = back })
	end
	refs.bossText = UI.make("TextLabel", { Size = UDim2.new(1, 0, 1, 0), Font = UI.FontBold, TextSize = 12, ZIndex = 4, Text = "", TextColor3 = Color3.new(1, 1, 1), Parent = back })
	refs.boss = b

	-- reward
	local r = UI.panel({ Name = "Reward", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150), Size = UDim2.new(0, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.XY, Visible = false, Parent = gui })
	UI.padding(14, 22).Parent = r
	UI.make("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = r })
	refs.rewardTitle = UI.make("TextLabel", { Size = UDim2.new(0, 360, 0, 28), Font = UI.FontDisplay, TextSize = 24, TextColor3 = UI.Colors.Gold, Text = "", Parent = r })
	refs.rewardChips = UI.make("Frame", { Size = UDim2.new(0, 0, 0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Parent = r })
	UI.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = refs.rewardChips })
	refs.reward = r

	-- perk vote
	local pv = UI.make("Frame", { Name = "PerkVote", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -110), Size = UDim2.new(0, 760, 0, 190), BackgroundTransparency = 1, Visible = false, Parent = gui })
	UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 26), Text = "THE CARAVAN CHOOSES  ·  press 1, 2 or 3", Font = UI.FontBold, TextSize = 16, TextColor3 = UI.Colors.Gold, Parent = pv })
	refs.perkTimer = UI.make("Frame", { Position = UDim2.new(0, 0, 0, 28), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = UI.Colors.Gold, BorderSizePixel = 0, Parent = pv })
	refs.perkCards = {}
	for i = 1, 3 do
		local card = UI.panel({ Name = "Card" .. i, Position = UDim2.new((i - 1) / 3, i == 1 and 0 or 6, 0, 40), Size = UDim2.new(1 / 3, -8, 0, 148), Parent = pv })
		UI.padding(12, 14).Parent = card
		UI.make("UIListLayout", { Padding = UDim.new(0, 6), Parent = card })
		UI.make("TextLabel", { Name = "Key", Size = UDim2.new(1, 0, 0, 16), Text = "[" .. i .. "]", Font = UI.FontBold, TextSize = 13, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		UI.make("TextLabel", { Name = "Name", Size = UDim2.new(1, 0, 0, 24), Font = UI.FontDisplay, TextSize = 19, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		UI.make("TextLabel", { Name = "Desc", Size = UDim2.new(1, 0, 0, 70), Font = UI.Font, TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = card })
		local hit = UI.make("TextButton", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 5, Parent = card })
		hit.Activated:Connect(function()
			castVote(i)
		end)
		refs.perkCards[i] = card
	end
	refs.perkVotes = UI.make("TextLabel", { Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 16), Text = "", TextSize = 12, TextColor3 = UI.Colors.Muted, Parent = pv })
	refs.perk = pv

	-- incoming arrows and defeat overlay
	refs.arrows = UI.make("Frame", { Name = "Arrows", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, ZIndex = 8, Parent = gui })
	refs.defeat = UI.make("Frame", { Name = "Defeat", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(20, 4, 4), BackgroundTransparency = 1, Visible = false, ZIndex = 45, Parent = gui })
	refs.defeatTitle = UI.make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.42, 0), Size = UDim2.new(0.9, 0, 0, 70), Text = "THE WALLS HAVE FALLEN", Font = UI.FontDisplay, TextSize = 52, TextColor3 = Color3.fromRGB(240, 90, 70), ZIndex = 46, TextTransparency = 1, Parent = refs.defeat })
	refs.defeatSub = UI.make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.42, 56), Size = UDim2.new(0.8, 0, 0, 60), Text = "", Font = UI.FontSemi, TextSize = 20, TextWrapped = true, TextColor3 = UI.Colors.Text, ZIndex = 46, TextTransparency = 1, Parent = refs.defeat })
end

---------------------------------------------------------------- per-frame state

local function fmtTime(s)
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function updatePanel()
	local State = C.State
	local siege = State:GetAttribute("Siege")
	refs.siege.Visible = siege == true and not cutsceneActive
	if not siege then
		refs.boss.Visible = false
		return
	end
	local phase = State:GetAttribute("SiegePhase") or ""
	local r = State:GetAttribute("SiegeRound") or 1
	refs.sTitle.Text = "ROUND " .. r .. " OF 3"
	refs.sName.Text = State:GetAttribute("RoundName") or ""
	local integrity = State:GetAttribute("FortIntegrity") or 0
	refs.fortFill.Size = UDim2.new(integrity / 100, 0, 1, 0)
	refs.fortFill.BackgroundColor3 = integrity > 60 and UI.Colors.Good or (integrity > 30 and UI.Colors.Warn or UI.Colors.Danger)
	refs.fortText.Text = "WALLS  " .. integrity .. "%"
	local gate = State:GetAttribute("GateOpen")
	refs.sGate.Visible = gate == true -- only worth a line when it is a problem
	refs.sGate.Text = "GATE OPEN (E to shut)"
	refs.sGate.TextColor3 = gate and UI.Colors.Warn or UI.Colors.Good
	if phase == "Build" then
		local left = State:GetAttribute("SiegeTimer") or 0
		refs.sBig.Text = fmtTime(left)
		refs.sBig.TextColor3 = left < 20 and UI.Colors.Danger or UI.Colors.Text
		refs.sSub.Text = State:GetAttribute("RoundHint") or ""
		local ready, total = State:GetAttribute("SiegeReady") or 0, State:GetAttribute("SiegePlayers") or 1
		refs.sHelp.Text = "Q build · R repair · bell when ready (" .. ready .. "/" .. total .. ")"
	elseif phase == "Round" then
		local total = State:GetAttribute("SiegeTotal") or 0
		local kills = State:GetAttribute("SiegeKills") or 0
		refs.sBig.Text = math.max(0, total - kills) .. " left"
		refs.sBig.TextColor3 = UI.Colors.Danger
		refs.sSub.Text = ""
		refs.sHelp.Text = "Shoot from the platforms · R repair"
	elseif phase == "Boss" then
		refs.sBig.Text = "BOSS"
		refs.sBig.TextColor3 = UI.Colors.Danger
		refs.sSub.Text = ""
		refs.sHelp.Text = "Everyone shoot it. Get high when it slams."
	else
		refs.sBig.Text = ""
		refs.sSub.Text = ""
		refs.sHelp.Text = ""
	end
	-- boss bar
	local bossHp, bossMax = State:GetAttribute("BossHp") or 0, State:GetAttribute("BossMax") or 1
	local showBoss = phase == "Boss" and bossHp > 0 and not cutsceneActive
	refs.boss.Visible = showBoss
	if showBoss then
		local f = math.clamp(bossHp / bossMax, 0, 1)
		refs.bossName.Text = string.upper(State:GetAttribute("BossName") or "") .. "  —  " .. (State:GetAttribute("BossTitle") or "")
		UI.tween(refs.bossFill, 0.15, { Size = UDim2.new(f, 0, 1, 0) })
		UI.tween(refs.bossGhost, 0.9, { Size = UDim2.new(f, 0, 1, 0) })
		refs.bossText.Text = math.floor(bossHp) .. " / " .. math.floor(bossMax)
	end
end

function WaveHUD.init(ctx)
	C = ctx
	UI = ctx.UI
	buildGui()
	C.uiBlockers = C.uiBlockers or {}
	C.uiBlockers.cutscene = function()
		return cutsceneActive
	end

	C.Remotes.get("Story").OnClientEvent:Connect(function(kind, a, b, c, d, e)
		if kind == "Cards" then
			playCards(a, b, c, d, e)
		elseif kind == "Incoming" then
			addIncoming(a, b)
		elseif kind == "RoundStart" then
			showTitle("ROUND " .. a .. ": " .. string.upper(b), c, 4)
			if d and d ~= "" then
				refs.cardText.Text = d
				refs.cardText.TextTransparency = 1
				fadeLabel(refs.cardText, 0, 0.8)
				task.delay(4.5, function()
					fadeLabel(refs.cardText, 1, 0.8)
				end)
			end
			sfx("Howl", 0.6, 0.8)
			if C.shakeCamera then
				C.shakeCamera(0.3, 0.6)
			end
		elseif kind == "RoundClear" then
			sfx("ClockChime", 0.6, 0.9)
		elseif kind == "Reward" then
			showReward(a, b, c)
		elseif kind == "PerkVote" then
			showVote(a, b)
		elseif kind == "PerkResult" then
			hideVote()
			local def = C.Config.Perks[a]
			if def and C.Panels then
				C.Panels.notify("Chosen: " .. def.Name .. ". " .. def.Desc, "good")
			end
		elseif kind == "BossIntro" then
			bossIntro(a)
		elseif kind == "BossDeath" then
			bossDeath()
		elseif kind == "BossPhase" then
			if C.Panels then
				C.Panels.notify(a == 2 and "The Warden roars. Stalkers pour out of the cracks." or "The Warden is enraged!", "danger")
			end
			if C.shakeCamera then
				C.shakeCamera(0.8, 0.8)
			end
			sfx("Screech", 0.4, 0.5)
		elseif kind == "Defeat" then
			refs.defeat.Visible = true
			refs.defeatSub.Text = "The siege begins again from this round, with the walls and supplies you had when it started."
			UI.tween(refs.defeat, 1.2, { BackgroundTransparency = 0.25 })
			fadeLabel(refs.defeatTitle, 0, 1.2)
			fadeLabel(refs.defeatSub, 0, 1.6)
			task.delay((a or 9) - 1.2, function()
				UI.tween(refs.defeat, 1.2, { BackgroundTransparency = 1 })
				fadeLabel(refs.defeatTitle, 1, 1)
				fadeLabel(refs.defeatSub, 1, 1)
				task.delay(1.3, function()
					refs.defeat.Visible = false
				end)
			end)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not refs.perkEnds then
			return
		end
		if input.KeyCode == Enum.KeyCode.One then
			castVote(1)
		elseif input.KeyCode == Enum.KeyCode.Two then
			castVote(2)
		elseif input.KeyCode == Enum.KeyCode.Three then
			castVote(3)
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		updateArrows()
		if refs.perkEnds then
			local left = refs.perkEnds - os.clock()
			refs.perkTimer.Size = UDim2.new(math.clamp(left / refs.perkTotal, 0, 1), 0, 0, 4)
			refs.perkVotes.Text = "votes: " .. (C.State:GetAttribute("PerkVotes") or "")
			if left <= 0 then
				refs.perkEnds = nil
			end
		end
		acc = acc + dt
		if acc >= 0.2 then
			acc = 0
			updatePanel()
		end
	end)
end

return WaveHUD
