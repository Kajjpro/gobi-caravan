-- HUD: cinematic and minimal. Floating text over soft screen-edge shades, no heavy boxes.
--  top:          night title, dawn progress line, Navigator compass strip, objective
--  top right:    wind / firewood / prophecy
--  bottom left:  warmth (smooth bar + ghost trail + low pulse), noise meter, status
--  bottom right: role and keys (dims when nothing changes)
-- Values animate toward their targets every frame; parts of the HUD fade back
-- when there is nothing to worry about, so the desert does the talking.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local HUD = {}

local C, UI
local player = Players.LocalPlayer
local refs = {}
local shown = { warmth = 1, noise = 0, ghost = 1, night = 0 }
local lastObjective = ""
local calmSince = 0
local vitalsDim = false
local roleKey = ""
local roleChanged = 0
local roleDim = false
local lastWind = "Calm"

local ROMAN = { "I", "II", "III" }

local PHASE_NAMES = {
	Lobby = "LOBBY",
	Prep = "THE LAST VILLAGE",
	Intro = "NIGHT IS FALLING",
	Travel = "DAWN IN",
	Camp = "DAWN IN",
	Day = "DAWN",
	Win = "VICTORY",
	Fail = "CARAVAN LOST",
}

local WIND = {
	Calm = { "CALM", Color3.fromRGB(168, 160, 148) },
	Warning = { "RISING", Color3.fromRGB(244, 186, 70) },
	Gust = { "SANDSTORM · MOVE", Color3.fromRGB(120, 216, 142) },
}

local function spaced(s)
	-- light letter-spacing for small caps labels
	return s
end

---------------------------------------------------------------- objective logic

local function campFolder(night)
	local map = Workspace:FindFirstChild("GobiMap")
	if not map then
		return nil
	end
	if night == 3 then
		return map:FindFirstChild("Monastery")
	end
	return map:FindFirstChild("Camp" .. night)
end

local function fireLit(folder)
	local pit = folder and folder:FindFirstChild("FirePit")
	local fire = pit and pit:FindFirstChildOfClass("Fire")
	return fire ~= nil and fire.Enabled
end

local function gerBuilt(folder)
	local site = folder and folder:FindFirstChild("GerSite")
	return site ~= nil and site.Transparency >= 0.99
end

local SIEGE_HINTS = {
	Build = "Build and repair the fort. Ring the war bell when ready",
	Round = "Hold the fort. Defend the walls and the gate",
	Boss = "Defeat the Warden",
	Clear = "The wave is broken. Catch your breath",
	Victory = "The Warden is down",
	Defeat = "The fort has fallen. Regroup",
}

local function objective(phase, night, dist)
	if C.State:GetAttribute("Prep") == true then
		local o = C.State:GetAttribute("QuestTitle") or ""
		return o ~= "" and ("Task: " .. o) or "Prepare the caravan before dusk"
	elseif C.State:GetAttribute("Siege") == true then
		local sp = C.State:GetAttribute("SiegePhase") or ""
		local hint = SIEGE_HINTS[sp] or "Camp One: hold the waystation"
		local r = C.State:GetAttribute("SiegeRound") or 0
		if (sp == "Build" or sp == "Round") and r > 0 then
			hint = "Round " .. r .. ": " .. hint
		end
		return hint
	elseif phase == "Lobby" then
		return "Press START when your group is ready"
	elseif phase == "Intro" then
		return "Night is falling. Stay together."
	elseif phase == "Day" then
		return "Dawn. Catch your breath before the next night."
	elseif phase == "Win" then
		return "The worm sleeps again."
	elseif phase == "Fail" then
		return "Regroup. The night starts again."
	end
	local isNav = C.Util.hasRole(player, "Navigator")
	local step = C.Guide and C.Guide.current
	if step then
		if step.id == "travel" and isNav then
			return step.text .. "  ·  " .. math.floor(dist) .. "m"
		end
		return step.text
	end
	if phase == "Travel" then
		local where = (night == 3) and "the White Monastery" or ("Camp " .. night)
		if isNav then
			return "Lead the caravan to " .. where .. "  ·  " .. math.floor(dist) .. "m"
		end
		return "Follow the Navigator to " .. where
	end
	if night == 3 then
		return "Keep the drum inside the monastery walls until dawn"
	end
	local folder = campFolder(night)
	if not fireLit(folder) then
		return "Light the fire at the fire pit"
	elseif not gerBuilt(folder) then
		return "Build the ger together"
	elseif C.shagaiNight ~= night then
		return "Roll the shagai for tomorrow's prophecy"
	end
	return "Survive until dawn. Keep the fire alive."
end

---------------------------------------------------------------- builders

local function label(props)
	local l = UI.make("TextLabel", props)
	UI.textShadow(l, props.TextStrokeTransparency or 0.6)
	return l
end

local function buildTop(gui)
	-- soft top shade across the whole screen
	refs.topShade = UI.shade({
		Name = "TopShade",
		Size = UDim2.new(1, 0, 0, 150),
		Position = UDim2.new(0, 0, 0, -40),
		BackgroundTransparency = 0.45,
		ZIndex = 0,
		Parent = gui,
	}, 90)

	local top = UI.make("Frame", {
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0, 560, 0, 140),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	refs.topScale = UI.responsive(top)
	refs.top = top

	refs.night = label({
		Size = UDim2.new(1, 0, 0, 20),
		Font = UI.FontLabel,
		TextSize = 16,
		TextColor3 = UI.Colors.Gold,
		Text = "",
		Parent = top,
	})
	refs.timer = label({
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.new(0, 0, 0, 21),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Muted,
		Text = "",
		Parent = top,
	})
	-- dawn progress line
	local line = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 41),
		Size = UDim2.new(0, 200, 0, 2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.85,
		Parent = top,
	})
	refs.dawnFill = UI.make("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Gold,
		Parent = line,
	})
	refs.dawnLine = line

	-- compass strip (Navigator only)
	local strip = UI.make("Frame", {
		Name = "Compass",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 50),
		Size = UDim2.new(0, 520, 0, 40),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Visible = false,
		Parent = top,
	})
	refs.compass = strip
	refs.compassItems = {}
	local names = { [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }
	for deg = 0, 345, 15 do
		local nm = names[deg]
		local item = UI.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Size = UDim2.new(0, 40, 1, 0),
			BackgroundTransparency = 1,
			Parent = strip,
		})
		if nm then
			label({
				Size = UDim2.new(1, 0, 0, 18),
				Position = UDim2.new(0, 0, 0, 22),
				Font = UI.FontLabel,
				TextSize = (#nm == 1) and 17 or 13,
				TextColor3 = (nm == "N") and UI.Colors.Gold or UI.Colors.Text,
				Text = nm,
				Parent = item,
			})
		end
		UI.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 12),
			Size = UDim2.new(0, nm and 2 or 1, 0, nm and 9 or 5),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = nm and 0.2 or 0.55,
			Parent = item,
		})
		table.insert(refs.compassItems, { deg = deg, frame = item })
	end
	-- objective marker on the strip
	refs.compassGoal = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 60, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = strip,
	})
	UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0, 9, 0, 9),
		Rotation = 45,
		BackgroundColor3 = UI.Colors.Warm,
		ZIndex = 3,
		Parent = refs.compassGoal,
	}, { UI.stroke(Color3.new(0, 0, 0), 1, 0.4) })
	-- edges fade out
	UI.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0),
			NumberSequenceKeypoint.new(0.8, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = strip,
	})
	-- centre notch
	UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 60),
		Size = UDim2.new(0, 2, 0, 6),
		BackgroundColor3 = UI.Colors.Gold,
		Parent = top,
	})

	-- objective line
	local obj = UI.make("Frame", {
		Name = "Objective",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 92),
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		Parent = top,
	})
	refs.objFrame = obj
	refs.objective = label({
		Size = UDim2.new(1, 0, 1, 0),
		Font = UI.FontBold,
		TextSize = 18,
		TextColor3 = UI.Colors.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		TextStrokeTransparency = 0.45,
		Parent = obj,
	})
	refs.objDiamond = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 7, 0, 7),
		Rotation = 45,
		BackgroundColor3 = UI.Colors.Gold,
		Parent = obj,
	}, { UI.stroke(Color3.new(0, 0, 0), 1, 0.5) })
end

local function buildRight(gui)
	local right = UI.make("Frame", {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -22, 0, 12),
		Size = UDim2.new(0, 260, 0, 126),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	UI.responsive(right)
	UI.make("UIListLayout", { Padding = UDim.new(0, 2), HorizontalAlignment = Enum.HorizontalAlignment.Right, Parent = right })
	local function row(name)
		local f = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, Parent = right })
		label({
			Size = UDim2.new(1, 0, 0, 12),
			Font = UI.FontLabel,
			TextSize = 14,
			TextColor3 = UI.Colors.Muted,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = spaced(name),
			Parent = f,
		})
		local v = label({
			Size = UDim2.new(1, 0, 0, 16),
			Position = UDim2.new(0, 0, 0, 12),
			Font = UI.FontLabel,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "",
			Parent = f,
		})
		return v, f
	end
	refs.wind, refs.windRow = row("WIND")
	refs.wood = row("FIREWOOD")
	refs.prophecy, refs.prophecyRow = row("PROPHECY")
	refs.prophecy.TextColor3 = UI.Colors.Sand
	refs.blessing, refs.blessingRow = row("BLESSING")
	refs.blessing.TextColor3 = UI.Colors.Cold
	refs.right = right
end

local function buildVitals(gui)
	refs.vitalsShade = UI.shade({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 230),
		BackgroundTransparency = 0.4,
		ZIndex = 0,
		Parent = gui,
	}, -90)
	local v = UI.make("Frame", {
		Name = "Vitals",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 26, 1, -24),
		Size = UDim2.new(0, 300, 0, 128),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	UI.responsive(v)
	refs.vitals = v

	-- warmth
	refs.warmthIcon = label({
		Size = UDim2.new(0, 70, 0, 14),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = spaced("WARMTH"),
		Parent = v,
	})
	refs.warmthNum = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, -10),
		Size = UDim2.new(0, 80, 0, 30),
		Font = UI.FontLabel,
		TextSize = 28,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "100",
		Parent = v,
	})
	local back = UI.make("Frame", {
		Position = UDim2.new(0, 0, 0, 24),
		Size = UDim2.new(1, 0, 0, 7),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.86,
		Parent = v,
	}, { UI.corner(4) })
	refs.warmthGhost = UI.make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(255, 236, 210),
		BackgroundTransparency = 0.55,
		Parent = back,
	}, { UI.corner(4) })
	refs.warmthFill = UI.make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Warm,
		Parent = back,
	}, { UI.corner(4) })
	refs.warmthGrad = UI.make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 220, 180)),
		Parent = refs.warmthFill,
	})
	-- glow under the bar when it's cold
	refs.warmthGlow = UI.make("UIStroke", {
		Color = UI.Colors.Cold,
		Thickness = 2,
		Transparency = 1,
		Parent = back,
	})
	-- 10% ticks
	for i = 1, 9 do
		UI.make("Frame", {
			Position = UDim2.new(i / 10, 0, 0, 0),
			Size = UDim2.new(0, 1, 1, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.6,
			ZIndex = 3,
			Parent = back,
		})
	end
	refs.warmthBack = back

	-- noise meter: 14 bars, like a recorder level meter
	label({
		Position = UDim2.new(0, 0, 0, 44),
		Size = UDim2.new(0, 70, 0, 14),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = spaced("NOISE"),
		Parent = v,
	})
	refs.noiseWord = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 44),
		Size = UDim2.new(0, 140, 0, 14),
		Font = UI.FontLabel,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "SILENT",
		Parent = v,
	})
	refs.noiseBars = {}
	local meter = UI.make("Frame", {
		Position = UDim2.new(0, 0, 0, 62),
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Parent = v,
	})
	local n = 20
	for i = 1, n do
		local b = UI.make("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new((i - 1) / n, 1, 1, 0),
			Size = UDim2.new(1 / n, -3, 0.35 + 0.65 * (i / n), 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.85,
			Parent = meter,
		}, { UI.corner(1) })
		refs.noiseBars[i] = b
	end

	-- worm awareness: what the worm is doing and how close it is
	label({
		Position = UDim2.new(0, 0, 0, 86),
		Size = UDim2.new(0, 70, 0, 14),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = spaced("WORM"),
		Parent = v,
	})
	refs.wormWord = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 86),
		Size = UDim2.new(0, 220, 0, 14),
		Font = UI.FontLabel,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = v,
	})
	refs.status = label({
		Position = UDim2.new(0, 0, 0, 106),
		Size = UDim2.new(1, 0, 0, 18),
		Font = UI.FontSemi,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Good,
		Text = "",
		Parent = v,
	})	-- noise, worm and status rows: travel-only information
	refs.travelVitals = {}
	for _, c in ipairs(v:GetChildren()) do
		if c:IsA("GuiObject") and c.Position.Y.Offset >= 44 then
			table.insert(refs.travelVitals, c)
		end
	end
end

local function buildRole(gui)
	local r = UI.make("Frame", {
		Name = "Role",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.new(0, 260, 0, 160),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	UI.responsive(r)
	refs.role = r
	refs.roleName = label({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, -4),
		Size = UDim2.new(1, 0, 0, 18),
		Font = UI.FontLabel,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = UI.Colors.Gold,
		Text = "",
		Parent = r,
	})
	refs.keyList = UI.make("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, -28),
		Size = UDim2.new(1, 0, 0, 130),
		BackgroundTransparency = 1,
		Parent = r,
	})
	UI.make("UIListLayout", {
		Padding = UDim.new(0, 5),
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = refs.keyList,
	})
end

local function keyRow(order, key, text)
	local row = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = refs.keyList,
	})
	UI.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
		Parent = row,
	})
	local t = label({
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = UI.FontSemi,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = UI.Colors.Text,
		Text = text,
		LayoutOrder = 1,
		Parent = row,
	})
	local k = UI.keycap(key, row, 20)
	k.LayoutOrder = 2
	return t
end

-- Rebuild the key list only when the set of keys changes
local function roleKeys()
	local list = {}
	table.insert(list, { "Shift", "Sprint" })
	table.insert(list, { "C", "Crouch" })
	table.insert(list, { "L", "Lantern" })
	if C.Util.hasRole(player, "Navigator") then
		table.insert(list, { "G", "Mark a spot" })
	end
	if C.Util.hasRole(player, "CamelDriver") then
		table.insert(list, { "K", "Camels kneel" })
	end
	if C.Util.hasRole(player, "Watchman") then
		table.insert(list, { "B", "Scan", "watch" })
	end
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local drum = (char and char:FindFirstChild("Drum")) or (backpack and backpack:FindFirstChild("Drum"))
	if drum then
		table.insert(list, { "Click", "Beat the drum", "drum" })
	end
	return list, drum
end

local function updateRole()
	local list, drum = roleKeys()
	local names = {}
	for _, k in ipairs(C.Config.RoleOrder) do
		if C.Util.hasRole(player, k) then
			table.insert(names, string.upper(C.Config.Roles[k].Name))
		end
	end
	local keyStr = table.concat(names, "+")
	for _, e in ipairs(list) do
		keyStr = keyStr .. "|" .. e[1]
	end
	if keyStr ~= roleKey then
		roleKey = keyStr
		roleChanged = os.clock()
		refs.roleName.Text = (#names > 0) and spaced(table.concat(names, " + ")) or ""
		for _, c in ipairs(refs.keyList:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		refs.cooldownLabels = {}
		for i, e in ipairs(list) do
			local t = keyRow(i, e[1], e[2])
			if e[3] then
				refs.cooldownLabels[e[3]] = { label = t, text = e[2] }
			end
		end
		if roleDim then
			roleDim = false
			UI.fadeTree(refs.role, 0, 0.3)
		end
	end
	-- live cooldowns
	local now = Workspace:GetServerTimeNow()
	local cd = refs.cooldownLabels or {}
	local anyCooling = false
	if cd.watch then
		local left = (player:GetAttribute("WatchReadyAt") or 0) - now
		cd.watch.label.Text = left > 0 and (cd.watch.text .. "  " .. math.ceil(left) .. "s") or cd.watch.text
		cd.watch.label.TextColor3 = left > 0 and UI.Colors.Faint or UI.Colors.Text
		anyCooling = anyCooling or left > 0
	end
	if cd.drum and drum then
		local left = (drum:GetAttribute("ReadyAt") or 0) - now
		cd.drum.label.Text = left > 0 and (cd.drum.text .. "  " .. math.ceil(left) .. "s") or cd.drum.text
		cd.drum.label.TextColor3 = left > 0 and UI.Colors.Faint or UI.Colors.Text
		anyCooling = anyCooling or left > 0
	end
	-- dim after 12s of nothing new; wake while something is cooling down
	local wantDim = (os.clock() - roleChanged > 12) and not anyCooling
	if wantDim ~= roleDim then
		roleDim = wantDim
		UI.fadeTree(refs.role, wantDim and 0.65 or 0, 0.6)
	end
end

function HUD.init(ctx)
	C = ctx
	UI = ctx.UI
	local gui = ctx.gui
	buildTop(gui)
	buildRight(gui)
	buildVitals(gui)
	buildRole(gui)
	RunService.RenderStepped:Connect(HUD.update)
end

---------------------------------------------------------------- per frame

local function wrap(a)
	a = a % 360
	if a > 180 then
		a = a - 360
	end
	return a
end

local function bearing(v)
	-- 0 = north (+Z, toward the monastery), 90 = east
	return math.deg(math.atan2(-v.X, v.Z))
end

local function updateCompass(obj, hrp, show)
	refs.compass.Visible = show
	if not show then
		return
	end
	local cam = Workspace.CurrentCamera
	local look = C.Util.flat(cam.CFrame.LookVector)
	if look.Magnitude < 0.01 then
		return
	end
	local camB = bearing(look)
	local ppd = 520 / 150 -- 150 degrees visible across the strip
	for _, it in ipairs(refs.compassItems) do
		local d = wrap(it.deg - camB)
		it.frame.Position = UDim2.new(0.5, d * ppd, 0, 0)
		it.frame.Visible = math.abs(d) < 80
	end
	local to = C.Util.flat(obj - hrp.Position)
	if to.Magnitude > 1 then
		local d = wrap(bearing(to) - camB)
		local clamped = math.clamp(d, -70, 70)
		refs.compassGoal.Position = UDim2.new(0.5, clamped * ppd, 0, 0)
	end
end

function HUD.update(dt)
	local State, Config = C.State, C.Config
	local phase = State:GetAttribute("Phase") or "Lobby"
	local night = State:GetAttribute("Night") or 0
	local inGame = phase ~= "Lobby"
	local siege = State:GetAttribute("Siege") == true
	local prep = phase == "Prep"
	local inNight = (phase == "Travel" or phase == "Camp") and not siege
	local hrp = C.Util.hrp(player)
	local k = math.min(1, (dt or 0.016) * 8)

	-- title + dawn line
	if phase == "Prep" then
		refs.night.Text = spaced("CHAPTER ONE") .. "   ·   " .. spaced("THE LAST VILLAGE")
	elseif siege then
		refs.night.Text = spaced("NIGHT I") .. "   ·   " .. spaced("THE OLD WAYSTATION")
	elseif night > 0 then
		refs.night.Text = spaced("NIGHT " .. (ROMAN[night] or night)) .. "   ·   " .. spaced(string.upper(Config.NightNames[night] or ""))
	else
		refs.night.Text = spaced("GOBI CARAVAN")
	end
	local timeLeft = State:GetAttribute("TimeLeft") or 0
	if inNight then
		refs.timer.Text = PHASE_NAMES[phase] .. "  " .. C.Util.formatTime(timeLeft)
		local p = 1 - math.clamp(timeLeft / Config.NightLength, 0, 1)
		shown.night = shown.night + (p - shown.night) * k
		refs.dawnFill.Size = UDim2.new(shown.night, 0, 1, 0)
	elseif siege then
		local r = State:GetAttribute("SiegeRound") or 0
		refs.timer.Text = r > 0 and ("SIEGE  ROUND " .. r .. " OF 3") or "SIEGE"
	elseif phase == "Prep" then
		local left = State:GetAttribute("PrepLeft") or 0
		refs.timer.Text = "DUSK IN  " .. C.Util.formatTime(left)
	else
		refs.timer.Text = PHASE_NAMES[phase] or phase
	end
	refs.dawnLine.Visible = inNight
	refs.top.Visible = inGame
	refs.topShade.Visible = inGame

	-- objective with change flash
	local obj = State:GetAttribute("Objective")
	local dist = (obj and hrp) and C.Util.flatDist(obj, hrp.Position) or 0
	local text = objective(phase, night, dist)
	local base = string.gsub(text, "%d+m$", "")
	local isNav = C.Util.hasRole(player, "Navigator")
	local showCompass = inNight and hrp ~= nil and obj ~= nil and isNav
	local objY = showCompass and 96 or 50
	if base ~= lastObjective then
		lastObjective = base
		refs.objective.TextColor3 = UI.Colors.Gold
		refs.objFrame.Position = UDim2.new(0.5, 0, 0, objY + 8)
		refs.objective.TextTransparency = 1
		UI.tween(refs.objFrame, 0.5, { Position = UDim2.new(0.5, 0, 0, objY) })
		UI.tween(refs.objective, 0.5, { TextTransparency = 0 })
		UI.tween(refs.objective, 2.2, { TextColor3 = UI.Colors.Text }, Enum.EasingStyle.Sine)
		if inGame then
			UI.sfx("open")
		end
	end
	refs.objective.Text = text
	-- the village has its own task list and the siege its own panel: no duplicate line up here
	refs.objFrame.Visible = not (prep or siege)
	local sc = (refs.topScale and refs.topScale.Scale > 0) and refs.topScale.Scale or 1
	refs.objDiamond.Position = UDim2.new(0.5, -refs.objective.TextBounds.X / sc / 2 - 12, 0.5, 0)
	if refs.compass.Visible ~= showCompass then
		refs.objFrame.Position = UDim2.new(0.5, 0, 0, objY)
	end
	updateCompass(obj, hrp, showCompass)

	-- top right
	refs.right.Visible = inGame and not prep and not siege
	local windKey = State:GetAttribute("Wind") or "Calm"
	local wind = WIND[windKey] or WIND.Calm
	refs.windRow.Visible = windKey ~= "Calm"
	refs.wind.Text = wind[1]
	refs.wind.TextColor3 = wind[2]
	if windKey ~= lastWind then
		lastWind = windKey
		refs.wind.TextSize = 22
		UI.tween(refs.wind, 0.6, { TextSize = 16 }, Enum.EasingStyle.Back)
	end
	local camelsLeft = State:GetAttribute("Camels") or 0
	refs.wood.Text = tostring(State:GetAttribute("Firewood") or 0) .. "   ·   " .. camelsLeft .. (camelsLeft == 1 and " CAMEL" or " CAMELS")
	local res = C.Prophecy.Results[State:GetAttribute("Prophecy") or "Calm"]
	refs.prophecy.Text = string.upper(res and res.Title or "Calm")
	refs.prophecyRow.Visible = (State:GetAttribute("Prophecy") or "Calm") ~= "Calm"
	local blessText = State:GetAttribute("Blessing") or ""
	refs.blessingRow.Visible = blessText ~= ""
	refs.blessing.Text = string.upper(blessText)

	-- vitals (in the village only once the death worm is awake: then your noise matters)
	local wmk = Workspace:FindFirstChild("WormMarker")
	local wormAwake = wmk ~= nil and wmk:GetAttribute("State") ~= "Off" and wmk:GetAttribute("State") ~= "Dormant"
	refs.vitals.Visible = inGame and (not prep or wormAwake)
	refs.vitalsShade.Visible = inGame and (not prep or wormAwake)
	for _, c in ipairs(refs.travelVitals or {}) do
		c.Visible = not siege
	end
	local warmth = player:GetAttribute("Warmth") or 100
	local w = math.clamp(warmth / Config.Warmth.Max, 0, 1)
	shown.warmth = shown.warmth + (w - shown.warmth) * k
	-- ghost trail catches up slowly (shows what you just lost)
	if shown.ghost < shown.warmth then
		shown.ghost = shown.warmth
	else
		shown.ghost = shown.ghost + (shown.warmth - shown.ghost) * math.min(1, (dt or 0.016) * 1.5)
	end
	refs.warmthFill.Size = UDim2.new(shown.warmth, 0, 1, 0)
	refs.warmthGhost.Size = UDim2.new(shown.ghost, 0, 1, 0)
	local col = UI.Colors.Cold:Lerp(UI.Colors.Warm, math.clamp((shown.warmth - 0.15) / 0.6, 0, 1))
	refs.warmthFill.BackgroundColor3 = col
	refs.warmthNum.Text = tostring(math.floor(warmth + 0.5))
	local cold = w < 0.35
	if cold then
		local pulse = (math.sin(os.clock() * (w < 0.18 and 9 or 5)) + 1) / 2
		refs.warmthGlow.Transparency = 0.2 + 0.6 * pulse
		refs.warmthNum.TextColor3 = UI.Colors.Cold:Lerp(Color3.new(1, 1, 1), pulse * 0.4)
		refs.warmthIcon.TextColor3 = UI.Colors.Cold
	else
		refs.warmthGlow.Transparency = 1
		refs.warmthNum.TextColor3 = UI.Colors.Text
		refs.warmthIcon.TextColor3 = UI.Colors.Muted
	end

	local noise = player:GetAttribute("Noise") or 0
	shown.noise = shown.noise + (noise - shown.noise) * math.min(1, (dt or 0.016) * 12)
	local lit = math.floor(math.clamp(shown.noise / 100, 0, 1) * #refs.noiseBars + 0.5)
	for i, b in ipairs(refs.noiseBars) do
		local on = i <= lit
		local t = (i - 1) / (#refs.noiseBars - 1)
		b.BackgroundColor3 = on and UI.Colors.Good:Lerp(UI.Colors.Danger, math.clamp(t * 1.4, 0, 1)) or Color3.new(1, 1, 1)
		b.BackgroundTransparency = on and 0.05 or 0.86
	end
	local word, wcol = "SILENT", UI.Colors.Muted
	if noise >= 50 then
		word, wcol = "VERY LOUD", UI.Colors.Danger
	elseif noise >= 18 then
		word, wcol = "AUDIBLE", UI.Colors.Warn
	elseif noise > 0 then
		word, wcol = "QUIET", UI.Colors.Good
	end
	refs.noiseWord.Text = spaced(word)
	refs.noiseWord.TextColor3 = wcol

	-- worm line
	local wm = Workspace:FindFirstChild("WormMarker")
	local wState = wm and (wm:GetAttribute("State") or "Wander") or "Off"
	local wDist = (wm and hrp) and math.floor(C.Util.flatDist(wm.Position, hrp.Position)) or nil
	local wText, wCol = "ASLEEP", UI.Colors.Muted
	if wState == "Hunt" then
		wText, wCol = "HUNTING", UI.Colors.Danger
	elseif wState == "Telegraph" or wState == "Strike" then
		wText, wCol = "STRIKING", UI.Colors.Danger
	elseif wState == "Cooldown" then
		wText, wCol = "SINKING AWAY", UI.Colors.Good
	elseif wState == "Wander" then
		wText, wCol = "LISTENING", UI.Colors.Warn
	end
	if wDist and wState ~= "Off" then
		wText = wText .. "  " .. wDist .. "m"
	end
	refs.wormWord.Text = spaced(wText)
	refs.wormWord.TextColor3 = wCol

	local status = ""
	if player:GetAttribute("OnRock") then
		status = "On rock: the worm can't hear you"
		refs.status.TextColor3 = UI.Colors.Good
	elseif windKey == "Gust" then
		status = "The storm is covering your noise"
		refs.status.TextColor3 = UI.Colors.Good
	elseif player:GetAttribute("LanternOn") then
		status = "Lantern on: spirits can see you"
		refs.status.TextColor3 = UI.Colors.Warn
	end
	refs.status.Text = status

	-- dynamic HUD: vitals fade back when warm, silent and calm
	local calm = w > 0.8 and noise < 1 and status == "" and inNight and wState ~= "Hunt" and wState ~= "Telegraph"
	if not calm then
		calmSince = os.clock()
	end
	local wantDim = calm and os.clock() - calmSince > 4
	if wantDim ~= vitalsDim then
		vitalsDim = wantDim
		UI.fadeTree(refs.vitals, wantDim and 0.6 or 0, wantDim and 1.2 or 0.25)
	end

	-- night roles and their keys mean nothing in the village or behind the fort walls
	refs.role.Visible = inGame and not prep and not siege
	updateRole()
end

return HUD
