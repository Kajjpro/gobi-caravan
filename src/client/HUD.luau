-- Always-on HUD: night + objective, compass, wind/firewood/prophecy, warmth/noise, role card.
-- Design rules (from the roblox-game skill): one clear objective at all times,
-- minimal text, responsive panels, consistent theme.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local HUD = {}

local C, UI
local player = Players.LocalPlayer
local refs = {}

local PHASE_NAMES = {
	Lobby = "Lobby",
	Intro = "Night is falling",
	Travel = "Travel",
	Camp = "Camp",
	Day = "Dawn",
	Win = "Victory",
	Fail = "Caravan lost",
}

local WIND = {
	Calm = { "WIND  calm", Color3.fromRGB(168, 158, 142) },
	Warning = { "WIND  rising...", Color3.fromRGB(242, 182, 64) },
	Gust = { "SANDSTORM  move now", Color3.fromRGB(112, 212, 134) },
}

local function bar(parent, name, y, color, labelText)
	local holder = UI.make("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.new(0, 0, 0, y),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local label = UI.make("TextLabel", {
		Name = "Label",
		Size = UDim2.new(1, 0, 0, 16),
		Text = labelText,
		Font = UI.FontBold,
		TextSize = UI.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Muted,
		Parent = holder,
	})
	local back = UI.make("Frame", {
		Name = "Back",
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.new(0, 0, 0, 20),
		BackgroundColor3 = Color3.fromRGB(36, 34, 46),
		Parent = holder,
	}, { UI.corner(6) })
	local fill = UI.make("Frame", {
		Name = "Fill",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = color,
		Parent = back,
	}, { UI.corner(6) })
	return { holder = holder, label = label, fill = fill, back = back }
end

-- Objective text depends on phase, role and camp progress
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

local function objective(phase, night, dist)
	if phase == "Lobby" then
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
	if phase == "Travel" then
		local where = (night == 3) and "the White Monastery" or ("Camp " .. night)
		if isNav then
			return "Lead the caravan to " .. where .. "  ·  " .. math.floor(dist) .. " studs"
		end
		return "Follow the Navigator to " .. where
	end
	-- Camp
	if night == 3 then
		return "Keep the drum inside the monastery walls until dawn"
	end
	local folder = campFolder(night)
	if not fireLit(folder) then
		return "Light the fire  (hold E at the fire pit)"
	elseif not gerBuilt(folder) then
		return "Build the ger with a friend  (hold E together)"
	elseif C.shagaiNight ~= night then
		return "Roll the shagai for tomorrow's prophecy"
	end
	return "Survive until dawn. Keep the fire alive."
end

function HUD.init(ctx)
	C = ctx
	UI = ctx.UI
	local gui = ctx.gui

	-- top center: night title, phase + timer, objective
	local top = UI.panel({
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.new(0, 460, 0, 86),
		Parent = gui,
	})
	UI.responsive(top)
	refs.night = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.new(0, 0, 0, 8),
		Font = UI.FontBold,
		TextSize = 18,
		TextColor3 = UI.Colors.Sand,
		Text = "",
		Parent = top,
	})
	refs.timer = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.new(0, 0, 0, 32),
		TextSize = 16,
		TextColor3 = UI.Colors.Muted,
		Text = "",
		Parent = top,
	})
	refs.objective = UI.make("TextLabel", {
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.new(0, 10, 0, 56),
		Font = UI.FontBold,
		TextSize = 16,
		TextColor3 = UI.Colors.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Parent = top,
	})
	refs.arrow = UI.make("TextLabel", {
		Name = "Arrow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 128),
		Size = UDim2.new(0, 48, 0, 48),
		Text = "^",
		TextSize = 48,
		Font = UI.FontBold,
		TextColor3 = UI.Colors.Sand,
		TextStrokeTransparency = 0.3,
		Visible = false,
		Parent = gui,
	})
	UI.responsive(refs.arrow)

	-- top right: wind, firewood, prophecy
	local right = UI.panel({
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.new(0, 240, 0, 86),
		Parent = gui,
	}, { UI.padding(10) })
	UI.responsive(right)
	UI.make("UIListLayout", { Padding = UDim.new(0, 4), Parent = right })
	local function row(color)
		return UI.make("TextLabel", {
			Size = UDim2.new(1, 0, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = UI.FontBold,
			TextSize = UI.TextSize.Small,
			TextColor3 = color or UI.Colors.Text,
			Text = "",
			Parent = right,
		})
	end
	refs.wind = row()
	refs.wood = row()
	refs.prophecy = row(UI.Colors.Sand)
	refs.right = right

	-- bottom left: vitals
	local left = UI.panel({
		Name = "Vitals",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -12),
		Size = UDim2.new(0, 280, 0, 112),
		Parent = gui,
	}, { UI.padding(12) })
	UI.responsive(left)
	refs.warmth = bar(left, "Warmth", 0, UI.Colors.Warm, "WARMTH")
	refs.noise = bar(left, "Noise", 40, UI.Colors.Sand, "NOISE")
	refs.status = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.new(0, 0, 0, 78),
		TextSize = UI.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Good,
		Text = "",
		Parent = left,
	})
	refs.vitals = left

	-- bottom right: role + controls
	refs.role = UI.panel({
		Name = "Role",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.new(0, 270, 0, 128),
		Parent = gui,
	}, { UI.padding(12) })
	UI.responsive(refs.role)
	refs.roleText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		TextSize = UI.TextSize.Small,
		LineHeight = 1.15,
		Text = "",
		Parent = refs.role,
	})

	RunService.RenderStepped:Connect(HUD.update)
end

local function key(k)
	return '<font color="#DEB87C"><b>[' .. k .. "]</b></font>"
end

local function roleText()
	local Config = C.Config
	local lines = {}
	local names = {}
	for _, k in ipairs(Config.RoleOrder) do
		if C.Util.hasRole(player, k) then
			table.insert(names, string.upper(Config.Roles[k].Name))
		end
	end
	if #names == 0 then
		table.insert(lines, '<font color="#A89E8E"><b>NO ROLE YET</b></font>')
	else
		table.insert(lines, '<font color="#DEB87C" size="16"><b>' .. table.concat(names, " + ") .. "</b></font>")
	end
	table.insert(lines, key("Shift") .. " sprint  " .. key("C") .. " crouch  " .. key("L") .. " lantern")
	if C.Util.hasRole(player, "Navigator") then
		table.insert(lines, key("G") .. " mark a spot for everyone")
	end
	if C.Util.hasRole(player, "CamelDriver") then
		table.insert(lines, key("K") .. " camels kneel (silent)")
	end
	if C.Util.hasRole(player, "Watchman") then
		local left = (player:GetAttribute("WatchReadyAt") or 0) - Workspace:GetServerTimeNow()
		if left > 0 then
			table.insert(lines, key("B") .. " scan  (" .. math.ceil(left) .. "s)")
		else
			table.insert(lines, key("B") .. " scan for monsters")
		end
	end
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local drum = (char and char:FindFirstChild("Drum")) or (backpack and backpack:FindFirstChild("Drum"))
	if drum then
		local left = (drum:GetAttribute("ReadyAt") or 0) - Workspace:GetServerTimeNow()
		if left > 0 then
			table.insert(lines, key("Click") .. " drum  (" .. math.ceil(left) .. "s)")
		else
			table.insert(lines, key("Click") .. " beat the drum")
		end
	end
	return table.concat(lines, "\n")
end

function HUD.update()
	local State, Config = C.State, C.Config
	local phase = State:GetAttribute("Phase") or "Lobby"
	local night = State:GetAttribute("Night") or 0
	local inGame = phase ~= "Lobby"
	local hrp = C.Util.hrp(player)

	if night > 0 then
		refs.night.Text = "NIGHT " .. night .. "  ·  " .. string.upper(Config.NightNames[night] or "")
	else
		refs.night.Text = "GOBI CARAVAN"
	end
	if phase == "Travel" or phase == "Camp" then
		refs.timer.Text = (PHASE_NAMES[phase] or phase) .. "  ·  dawn in " .. C.Util.formatTime(State:GetAttribute("TimeLeft") or 0)
	else
		refs.timer.Text = PHASE_NAMES[phase] or phase
	end

	local obj = State:GetAttribute("Objective")
	local dist = (obj and hrp) and C.Util.flatDist(obj, hrp.Position) or 0
	refs.objective.Text = "> " .. objective(phase, night, dist)

	-- compass arrow (Navigator only)
	refs.arrow.Visible = false
	if (phase == "Travel" or phase == "Camp") and hrp and obj and C.Util.hasRole(player, "Navigator") then
		local cam = Workspace.CurrentCamera
		local look = C.Util.flat(cam.CFrame.LookVector)
		local to = C.Util.flat(obj - hrp.Position)
		if look.Magnitude > 0.01 and to.Magnitude > 4 then
			look, to = look.Unit, to.Unit
			local angle = math.atan2(look.X * to.Z - look.Z * to.X, look.X * to.X + look.Z * to.Z)
			refs.arrow.Rotation = math.deg(angle)
			refs.arrow.Visible = true
		end
	end

	-- top right
	refs.right.Visible = inGame
	local wind = WIND[State:GetAttribute("Wind") or "Calm"] or WIND.Calm
	refs.wind.Text = wind[1]
	refs.wind.TextColor3 = wind[2]
	refs.wood.Text = "FIREWOOD  " .. (State:GetAttribute("Firewood") or 0)
	local res = C.Prophecy.Results[State:GetAttribute("Prophecy") or "Calm"]
	refs.prophecy.Text = "PROPHECY  " .. string.upper(res and res.Title or "Calm")

	-- vitals
	refs.vitals.Visible = inGame
	local warmth = player:GetAttribute("Warmth") or 100
	local w = math.clamp(warmth / Config.Warmth.Max, 0, 1)
	refs.warmth.fill.Size = UDim2.new(w, 0, 1, 0)
	refs.warmth.fill.BackgroundColor3 = UI.Colors.Cold:Lerp(UI.Colors.Warm, w)
	refs.warmth.label.Text = "WARMTH  " .. math.floor(warmth)
	refs.warmth.label.TextColor3 = (w < 0.35) and UI.Colors.Cold or UI.Colors.Muted
	local noise = player:GetAttribute("Noise") or 0
	refs.noise.fill.Size = UDim2.new(math.clamp(noise / 100, 0, 1), 0, 1, 0)
	refs.noise.fill.BackgroundColor3 = UI.Colors.Good:Lerp(UI.Colors.Danger, math.clamp(noise / 70, 0, 1))
	local word = "silent"
	if noise >= 50 then
		word = "VERY LOUD"
	elseif noise >= 18 then
		word = "audible"
	elseif noise > 0 then
		word = "quiet"
	end
	refs.noise.label.Text = "NOISE  " .. word
	if player:GetAttribute("OnRock") then
		refs.status.Text = "On rock: the worm can't hear you"
		refs.status.TextColor3 = UI.Colors.Good
	elseif State:GetAttribute("Wind") == "Gust" then
		refs.status.Text = "The storm is covering your noise"
		refs.status.TextColor3 = UI.Colors.Good
	elseif player:GetAttribute("LanternOn") then
		refs.status.Text = "Lantern on: spirits can see you"
		refs.status.TextColor3 = UI.Colors.Warn
	else
		refs.status.Text = ""
	end

	refs.role.Visible = inGame
	refs.roleText.Text = roleText()
end

return HUD
