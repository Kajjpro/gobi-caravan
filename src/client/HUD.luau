-- Байнгын HUD: шөнө/цаг, луужин, салхи, түлээ, зөн, дулаан, чимээ, үүрэг.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local HUD = {}

local C, UI
local player = Players.LocalPlayer
local refs = {}

local PHASE_NAMES = {
	Lobby = "Лобби",
	Intro = "Шөнө эхэлж байна",
	Travel = "Аялал",
	Camp = "Буудал",
	Day = "Үүр цайлаа",
	Win = "Ялалт",
	Fail = "Цуваа сүйрлээ",
}

local WIND = {
	Calm = { "Салхи: тайван", Color3.fromRGB(170, 160, 145) },
	Warning = { "Салхи: ирж байна...", Color3.fromRGB(240, 180, 60) },
	Gust = { "САЛХИ ШУУРЧ БАЙНА", Color3.fromRGB(110, 210, 130) },
}

local function bar(parent, name, y, color, labelText)
	local holder = UI.make("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.new(0, 0, 0, y),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local label = UI.make("TextLabel", {
		Name = "Label",
		Size = UDim2.new(1, 0, 0, 16),
		Text = labelText,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Muted,
		Parent = holder,
	})
	local back = UI.make("Frame", {
		Name = "Back",
		Size = UDim2.new(1, 0, 0, 10),
		Position = UDim2.new(0, 0, 0, 18),
		BackgroundColor3 = Color3.fromRGB(40, 38, 44),
		Parent = holder,
	}, { UI.corner(5) })
	local fill = UI.make("Frame", {
		Name = "Fill",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = color,
		Parent = back,
	}, { UI.corner(5) })
	return { holder = holder, label = label, fill = fill }
end

function HUD.init(ctx)
	C = ctx
	UI = ctx.UI
	local gui = ctx.gui

	-- дээд төв
	local top = UI.panel({
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0, 300, 0, 74),
		Parent = gui,
	})
	refs.night = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 0, 6),
		Font = UI.FontBold,
		TextSize = 20,
		Text = "",
		Parent = top,
	})
	refs.timer = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.new(0, 0, 0, 28),
		TextSize = 22,
		Font = UI.FontBold,
		TextColor3 = UI.Colors.Sand,
		Text = "",
		Parent = top,
	})
	refs.compass = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 0, 52),
		TextSize = 16,
		TextColor3 = UI.Colors.Muted,
		Text = "",
		Parent = top,
	})
	refs.arrow = UI.make("TextLabel", {
		Name = "Arrow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 112),
		Size = UDim2.new(0, 44, 0, 44),
		Text = "▲",
		TextSize = 40,
		Font = UI.FontBold,
		TextColor3 = UI.Colors.Sand,
		TextStrokeTransparency = 0.5,
		Visible = false,
		Parent = gui,
	})

	-- баруун дээд
	local right = UI.panel({
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 8),
		Size = UDim2.new(0, 230, 0, 80),
		Parent = gui,
	}, { UI.padding(8) })
	UI.make("UIListLayout", { Padding = UDim.new(0, 2), Parent = right })
	refs.wind = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, Text = "", Parent = right })
	refs.wood = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, Text = "", Parent = right })
	refs.prophecy = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = UI.Colors.Sand, Text = "", Parent = right })

	-- зүүн доод
	local left = UI.panel({
		Name = "Vitals",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(0, 260, 0, 104),
		Parent = gui,
	}, { UI.padding(10) })
	refs.warmth = bar(left, "Warmth", 0, UI.Colors.Warm, "Дулаан")
	refs.noise = bar(left, "Noise", 34, UI.Colors.Sand, "Чимээ")
	refs.rock = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 0, 68),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Good,
		Text = "",
		Parent = left,
	})

	-- баруун доод: үүрэг
	refs.role = UI.panel({
		Name = "Role",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -10),
		Size = UDim2.new(0, 260, 0, 120),
		Parent = gui,
	}, { UI.padding(10) })
	refs.roleText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		TextSize = 16,
		Text = "",
		Parent = refs.role,
	})

	RunService.RenderStepped:Connect(HUD.update)
end

local function roleText()
	local Config = C.Config
	local lines = {}
	local roles = player:GetAttribute("Roles") or ""
	local names = {}
	for _, key in ipairs(Config.RoleOrder) do
		if C.Util.hasRole(player, key) then
			table.insert(names, Config.Roles[key].Name)
		end
	end
	if roles == "" then
		table.insert(lines, "<b>Үүрэггүй</b>")
	else
		table.insert(lines, "<b>" .. table.concat(names, " + ") .. "</b>")
	end
	table.insert(lines, "Shift гүйх · C мөлхөх · L дэнлүү")
	if C.Util.hasRole(player, "Navigator") then
		table.insert(lines, "G: газар тэмдэглэх")
	end
	if C.Util.hasRole(player, "CamelDriver") then
		table.insert(lines, "K: тэмээ сөгдүүлэх")
	end
	if C.Util.hasRole(player, "Watchman") then
		local readyAt = player:GetAttribute("WatchReadyAt") or 0
		local left = readyAt - workspace:GetServerTimeNow()
		if left > 0 then
			table.insert(lines, "B: ажиглах (" .. math.ceil(left) .. "с)")
		else
			table.insert(lines, "B: ажиглах (бэлэн)")
		end
	end
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local drum = (char and char:FindFirstChild("Хэнгэрэг")) or (backpack and backpack:FindFirstChild("Хэнгэрэг"))
	if drum then
		local left = (drum:GetAttribute("ReadyAt") or 0) - workspace:GetServerTimeNow()
		if left > 0 then
			table.insert(lines, "Хэнгэрэг: " .. math.ceil(left) .. "с")
		else
			table.insert(lines, "Хэнгэрэг: бэлэн (товшиж цохи)")
		end
	end
	return table.concat(lines, "\n")
end

function HUD.update()
	local State, Config = C.State, C.Config
	local phase = State:GetAttribute("Phase") or "Lobby"
	local night = State:GetAttribute("Night") or 0
	local inGame = phase ~= "Lobby"

	if night > 0 then
		refs.night.Text = night .. "-р шөнө · " .. (PHASE_NAMES[phase] or phase)
	else
		refs.night.Text = PHASE_NAMES[phase] or phase
	end
	if phase == "Travel" or phase == "Camp" then
		refs.timer.Text = "Үүр цайх хүртэл " .. C.Util.formatTime(State:GetAttribute("TimeLeft") or 0)
	else
		refs.timer.Text = ""
	end

	-- луужин
	local hrp = C.Util.hrp(player)
	local isNav = C.Util.hasRole(player, "Navigator")
	refs.arrow.Visible = false
	if (phase == "Travel" or phase == "Camp") and hrp then
		local obj = State:GetAttribute("Objective")
		local dist = C.Util.flatDist(obj, hrp.Position)
		if isNav then
			local cam = workspace.CurrentCamera
			local look = C.Util.flat(cam.CFrame.LookVector)
			local to = C.Util.flat(obj - hrp.Position)
			if look.Magnitude > 0.01 and to.Magnitude > 0.01 then
				look, to = look.Unit, to.Unit
				local angle = math.atan2(look.X * to.Z - look.Z * to.X, look.X * to.X + look.Z * to.Z)
				refs.arrow.Rotation = math.deg(angle)
				refs.arrow.Visible = true
			end
			local where = (night == 3) and "Цагаан хийд" or "Буудал"
			refs.compass.Text = where .. ": " .. math.floor(dist) .. " алхам"
		else
			refs.compass.Text = "Хөтчийг дага · овоонуудыг ажигла"
		end
	else
		refs.compass.Text = ""
	end

	-- баруун дээд
	local wind = WIND[State:GetAttribute("Wind") or "Calm"] or WIND.Calm
	refs.wind.Text = inGame and wind[1] or ""
	refs.wind.TextColor3 = wind[2]
	refs.wood.Text = inGame and ("Түлээ: " .. (State:GetAttribute("Firewood") or 0)) or ""
	local key = State:GetAttribute("Prophecy") or "Calm"
	local res = C.Prophecy.Results[key]
	refs.prophecy.Text = (inGame and res) and ("Зөн: " .. res.Title) or ""

	-- дулаан, чимээ
	local warmth = player:GetAttribute("Warmth") or 100
	refs.warmth.fill.Size = UDim2.new(math.clamp(warmth / Config.Warmth.Max, 0, 1), 0, 1, 0)
	refs.warmth.fill.BackgroundColor3 = UI.Colors.Cold:Lerp(UI.Colors.Warm, math.clamp(warmth / 100, 0, 1))
	refs.warmth.label.Text = "Дулаан " .. math.floor(warmth)
	local noise = player:GetAttribute("Noise") or 0
	refs.noise.fill.Size = UDim2.new(math.clamp(noise / 100, 0, 1), 0, 1, 0)
	refs.noise.fill.BackgroundColor3 = UI.Colors.Good:Lerp(UI.Colors.Danger, math.clamp(noise / 70, 0, 1))
	local noiseWord = "чимээгүй"
	if noise >= 50 then
		noiseWord = "МАШ ЧАНГА"
	elseif noise >= 18 then
		noiseWord = "сонсогдож байна"
	elseif noise > 0 then
		noiseWord = "намуухан"
	end
	refs.noise.label.Text = "Чимээ: " .. noiseWord
	if player:GetAttribute("OnRock") and inGame then
		refs.rock.Text = "Чулуун дээр: хорхой чамайг сонсохгүй"
	elseif State:GetAttribute("Wind") == "Gust" and inGame then
		refs.rock.Text = "Салхи чимээг чинь дарж байна"
		refs.rock.TextColor3 = UI.Colors.Good
	else
		refs.rock.Text = ""
	end

	refs.roleText.Text = roleText()
end

return HUD
