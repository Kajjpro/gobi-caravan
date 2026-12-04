-- Panels: loading screen, toasts, contextual hint card, title card, lobby, role card,
-- shagai, journal, frozen / dead screens (with cause + advice), win screen with stats, fail screen.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Panels = {}

local C, UI
local player = Players.LocalPlayer
local gui
local refs = {}
local KIND_COLORS

-- What got you, and what to do differently (clear failure feedback)
local CAUSE_TEXT = {
	worm = { "The Death Worm got you.", "It hears footsteps on sand. Crouch, move during sandstorms, and rest on grey rock." },
	cold = { "The cold got you.", "Stay near friends, camels and fire. Sprinting keeps you a little warmer." },
	chotgor = { "A Chotgor spirit touched you.", "Spirits hunt light. Put out the fire or beat the drum when one comes." },
	almas = { "The Almas took you.", "It takes whoever is alone. Stay within sight of the group." },
	fake = { "That was not your friend.", "A 'friend' whose breath doesn't steam is the Almas. The Watchman's scan exposes it." },
}

local LOADING_TIPS = {
	"The Death Worm cannot rise through stone.",
	"A sandstorm swallows every footstep.",
	"Fire keeps you alive. Fire also calls the spirits.",
	"Never walk alone in the dark.",
	"In this cold, every friend's breath steams.",
}

---------------------------------------------------------------- toasts + hints

local function toast(text, kind)
	local color = KIND_COLORS[kind] or UI.Colors.Info
	local item = UI.panel({
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 0.12,
		Parent = refs.toasts,
	}, { UI.padding(8) })
	UI.make("Frame", {
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = color,
		Parent = item,
	}, { UI.corner(2) })
	UI.make("TextLabel", {
		Size = UDim2.new(1, -14, 1, 0),
		Position = UDim2.new(0, 14, 0, 0),
		Text = text,
		TextSize = UI.TextSize.Body,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = item,
	})
	task.delay(4.5, function()
		if item.Parent then
			local info = TweenInfo.new(0.4)
			TweenService:Create(item, info, { BackgroundTransparency = 1 }):Play()
			for _, d in ipairs(item:GetDescendants()) do
				if d:IsA("TextLabel") then
					TweenService:Create(d, info, { TextTransparency = 1 }):Play()
				elseif d:IsA("Frame") then
					TweenService:Create(d, info, { BackgroundTransparency = 1 }):Play()
				elseif d:IsA("UIStroke") then
					TweenService:Create(d, info, { Transparency = 1 }):Play()
				end
			end
			task.wait(0.45)
			item:Destroy()
		end
	end)
	local items = {}
	for _, c in ipairs(refs.toasts:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(items, c)
		end
	end
	if #items > 4 then
		items[1]:Destroy()
	end
end

-- Contextual hint card (bottom center). Shown by Tips.luau when a mechanic first matters.
function Panels.hint(text)
	refs.hintText.Text = text
	refs.hint.Visible = true
	refs.hint.Position = UDim2.new(0.5, 0, 1, -130)
	TweenService:Create(refs.hint, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 1, -150) }):Play()
	local stamp = os.clock()
	refs.hintStamp = stamp
	task.delay(7, function()
		if refs.hintStamp == stamp then
			refs.hint.Visible = false
		end
	end)
end

local function title(text)
	refs.title.Text = text
	refs.title.TextTransparency = 1
	refs.title.TextStrokeTransparency = 1
	refs.title.Visible = true
	TweenService:Create(refs.title, TweenInfo.new(0.8), { TextTransparency = 0, TextStrokeTransparency = 0.5 }):Play()
	task.delay(3.5, function()
		TweenService:Create(refs.title, TweenInfo.new(1), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
end

function Panels.notify(text, kind)
	if kind == "title" then
		title(text)
	else
		toast(text, kind)
	end
end

---------------------------------------------------------------- loading screen

local function buildLoading()
	local f = UI.make("Frame", {
		Name = "Loading",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Bg,
		ZIndex = 40,
		Parent = refs.fullGui,
	})
	UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 0),
		Size = UDim2.new(0.9, 0, 0, 90),
		Font = UI.FontTitle,
		TextSize = 84,
		TextColor3 = UI.Colors.Sand,
		Text = "GOBI CARAVAN",
		ZIndex = 41,
		Parent = f,
	})
	refs.loadingTip = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.52, 0),
		Size = UDim2.new(0.8, 0, 0, 30),
		Font = UI.FontJournal,
		TextSize = 20,
		TextColor3 = UI.Colors.Muted,
		Text = LOADING_TIPS[1],
		ZIndex = 41,
		Parent = f,
	})
	refs.loadingStatus = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.new(0.8, 0, 0, 24),
		TextSize = UI.TextSize.Small,
		TextColor3 = UI.Colors.Muted,
		Text = "Building the desert...",
		ZIndex = 41,
		Parent = f,
	})
	refs.loading = f
	task.spawn(function()
		local i = 1
		while f.Parent and f.Visible do
			task.wait(2.5)
			i = i % #LOADING_TIPS + 1
			refs.loadingTip.Text = LOADING_TIPS[i]
		end
	end)
	-- hide once the server has built the map and our character exists
	task.spawn(function()
		local t = 0
		while t < 30 do
			if C.State:GetAttribute("MapReady") and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
				break
			end
			t = t + task.wait(0.2)
		end
		task.wait(0.5)
		TweenService:Create(f, TweenInfo.new(1), { BackgroundTransparency = 1 }):Play()
		for _, d in ipairs(f:GetDescendants()) do
			if d:IsA("TextLabel") then
				TweenService:Create(d, TweenInfo.new(0.8), { TextTransparency = 1 }):Play()
			end
		end
		task.wait(1)
		f.Visible = false
	end)
end

---------------------------------------------------------------- lobby

local function buildLobby()
	local p = UI.panel({
		Name = "Lobby",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 36, 0.5, 0),
		Size = UDim2.new(0, 400, 0, 430),
		BackgroundTransparency = 0.1,
		Parent = gui,
	}, { UI.padding(22) })
	UI.responsive(p)
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 58),
		Text = "GOBI CARAVAN",
		Font = UI.FontTitle,
		TextSize = 56,
		TextColor3 = UI.Colors.Sand,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = p,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.new(0, 0, 0, 60),
		Text = "Carry the shaman drum across the Gobi to the White Monastery. Three nights. Stay warm. Stay quiet.",
		TextWrapped = true,
		TextSize = 15,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = p,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 112),
		Position = UDim2.new(0, 0, 0, 112),
		RichText = true,
		LineHeight = 1.2,
		Text = '<font color="#DEB87C"><b>DEATH WORM</b></font>  hears noise on sand. Rock is safe.\n'
			.. '<font color="#DEB87C"><b>CHOTGOR</b></font>  spirits drift toward fire and light.\n'
			.. '<font color="#DEB87C"><b>ALMAS</b></font>  takes whoever falls behind alone.\n'
			.. '<font color="#A89E8E">Talking loudly on voice chat makes noise too.</font>',
		TextWrapped = true,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = p,
	})
	refs.lobbyPlayers = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 80),
		Position = UDim2.new(0, 0, 0, 234),
		RichText = true,
		Text = "",
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = p,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 1, -80),
		Text = "Shift sprint  ·  C crouch  ·  L lantern  ·  E interact",
		TextSize = UI.TextSize.Small,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = p,
	})
	refs.lobbyButton = UI.button({
		Size = UDim2.new(1, 0, 0, 52),
		Position = UDim2.new(0, 0, 1, -52),
		Text = "START",
		TextSize = 24,
		TextColor3 = UI.Colors.Text,
		Parent = p,
	}, function()
		C.Remotes.get("Action"):FireServer("Start")
	end)
	refs.lobby = p
end

---------------------------------------------------------------- role card

local function showRoleCard()
	local roles = player:GetAttribute("Roles") or ""
	if roles == "" then
		return
	end
	local lines = {}
	for _, k in ipairs(C.Config.RoleOrder) do
		if C.Util.hasRole(player, k) then
			local r = C.Config.Roles[k]
			table.insert(lines, '<font color="#DEB87C"><b>' .. string.upper(r.Name) .. "</b></font>\n" .. r.Desc)
		end
	end
	refs.roleCardText.Text = table.concat(lines, "\n\n")
	refs.roleCard.Visible = true
	task.delay(8, function()
		refs.roleCard.Visible = false
	end)
end

---------------------------------------------------------------- shagai

local function showShagai(faces, key, hint, roller)
	local P = C.Prophecy
	local card = refs.shagai
	card.Visible = true
	refs.shagaiTitle.Text = roller .. " rolls the shagai..."
	refs.shagaiText.Text = ""
	refs.shagaiHint.Text = ""
	C.shagaiNight = C.State:GetAttribute("Night")
	local t = 0
	while t < 1.4 do
		for i = 1, 4 do
			refs.bones[i].Text = string.upper(P.FaceNames[P.Faces[math.random(1, 4)]])
			refs.bones[i].Rotation = math.random(-12, 12)
		end
		t = t + task.wait(0.08)
	end
	for i = 1, 4 do
		refs.bones[i].Text = string.upper(P.FaceNames[faces[i]] or "?")
		refs.bones[i].Rotation = 0
	end
	local res = P.Results[key] or P.Results.Calm
	refs.shagaiTitle.Text = "PROPHECY: " .. string.upper(res.Title)
	refs.shagaiText.Text = res.Text
	if hint then
		refs.shagaiHint.Text = "Watchman's instinct: these bones feel wrong..."
	end
	local my = os.clock()
	refs.shagaiStamp = my
	task.delay(9, function()
		if refs.shagaiStamp == my then
			card.Visible = false
		end
	end)
end

local function buildShagai()
	local card = UI.panel({
		Name = "Shagai",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 0),
		Size = UDim2.new(0, 460, 0, 260),
		BackgroundTransparency = 0.06,
		Visible = false,
		Parent = gui,
	}, { UI.padding(18) })
	UI.responsive(card)
	refs.shagaiTitle = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 30),
		Font = UI.FontBold,
		TextSize = 22,
		TextColor3 = UI.Colors.Sand,
		Text = "",
		Parent = card,
	})
	local row = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 74),
		Position = UDim2.new(0, 0, 0, 42),
		BackgroundTransparency = 1,
		Parent = card,
	})
	UI.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
		Parent = row,
	})
	refs.bones = {}
	for i = 1, 4 do
		refs.bones[i] = UI.make("TextLabel", {
			Size = UDim2.new(0, 92, 0, 70),
			BackgroundTransparency = 0,
			BackgroundColor3 = UI.Colors.Paper,
			TextColor3 = UI.Colors.Ink,
			Font = UI.FontBold,
			TextSize = 18,
			Text = "",
			Parent = row,
		}, { UI.corner(22), UI.stroke(UI.Colors.Ink, 1.5, 0.6) })
	end
	refs.shagaiText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 56),
		Position = UDim2.new(0, 0, 0, 128),
		TextWrapped = true,
		TextSize = 17,
		Text = "",
		Parent = card,
	})
	refs.shagaiHint = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.new(0, 0, 0, 192),
		TextSize = UI.TextSize.Small,
		TextColor3 = UI.Colors.Danger,
		Text = "",
		Parent = card,
	})
	refs.shagai = card
end

---------------------------------------------------------------- journal

local function buildNote()
	local card = UI.panel({
		Name = "Note",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 480, 0, 320),
		BackgroundColor3 = UI.Colors.Paper,
		BackgroundTransparency = 0,
		Visible = false,
		Parent = gui,
	}, { UI.padding(24) })
	UI.responsive(card)
	refs.noteTitle = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 28),
		Font = UI.FontJournal,
		TextSize = 22,
		TextColor3 = UI.Colors.Ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = card,
	})
	refs.noteText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, -90),
		Position = UDim2.new(0, 0, 0, 40),
		TextWrapped = true,
		TextSize = 18,
		Font = UI.FontJournal,
		LineHeight = 1.2,
		TextColor3 = UI.Colors.Ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
		Parent = card,
	})
	UI.button({
		Size = UDim2.new(0, 120, 0, 38),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(96, 66, 44),
		Text = "Close",
		TextSize = 16,
		TextColor3 = UI.Colors.Text,
		Parent = card,
	}, function()
		card.Visible = false
	end)
	refs.note = card
end

---------------------------------------------------------------- full-screen overlays

local function overlay(name, color, transparency)
	local o = UI.make("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		Visible = false,
		Parent = refs.fullGui,
	})
	local big = UI.make("TextLabel", {
		Name = "Big",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.38, 0),
		Size = UDim2.new(0.9, 0, 0, 80),
		Font = UI.FontTitle,
		TextSize = 72,
		Text = "",
		Parent = o,
	})
	local small = UI.make("TextLabel", {
		Name = "Small",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.38, 50),
		Size = UDim2.new(0.7, 0, 0, 30),
		Font = UI.FontBold,
		TextWrapped = true,
		TextSize = 20,
		Text = "",
		Parent = o,
	})
	local tip = UI.make("TextLabel", {
		Name = "Tip",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.38, 88),
		Size = UDim2.new(0.6, 0, 0, 60),
		TextWrapped = true,
		TextSize = 17,
		TextColor3 = UI.Colors.Muted,
		Text = "",
		Parent = o,
	})
	return { frame = o, big = big, small = small, tip = tip }
end

local function updateOverlays()
	local phase = C.State:GetAttribute("Phase")
	local now = Workspace:GetServerTimeNow()

	-- lobby
	refs.lobby.Visible = (phase == "Lobby")
	if phase == "Lobby" then
		local cd = C.State:GetAttribute("Countdown") or 0
		local names = {}
		for _, p in ipairs(Players:GetPlayers()) do
			table.insert(names, p.DisplayName)
		end
		refs.lobbyPlayers.Text = '<font color="#A89E8E"><b>CARAVAN  ' .. #names .. "/" .. C.Config.MaxPlayers .. "</b></font>\n" .. table.concat(names, "  ·  ")
		refs.lobbyButton.Text = (cd > 0) and ("STARTING IN " .. cd) or "START"
	end

	-- frozen
	local inNight = phase == "Travel" or phase == "Camp"
	local downed = player:GetAttribute("Downed") == true and inNight
	refs.downed.frame.Visible = downed
	if downed then
		local left = math.max(0, math.ceil((player:GetAttribute("DownedUntil") or 0) - now))
		local cause = CAUSE_TEXT[player:GetAttribute("DownCause") or "cold"] or CAUSE_TEXT.cold
		refs.downed.big.Text = "YOU ARE FREEZING"
		local prog = player:GetAttribute("ReviveProgress") or 0
		if prog > 0 then
			refs.downed.small.Text = "The fire is thawing you...  " .. math.floor(prog * 100) .. "%"
		elseif (player:GetAttribute("CarriedBy") or 0) ~= 0 then
			refs.downed.small.Text = "A friend is carrying you to the fire.  " .. left .. "s"
		else
			refs.downed.small.Text = "Your friends must carry you to a fire.  " .. left .. "s"
		end
		refs.downed.tip.Text = cause[1] .. " " .. cause[2]
	end

	-- dead
	local dead = player:GetAttribute("Dead") == true and (phase == "Travel" or phase == "Camp" or phase == "Intro")
	refs.dead.frame.Visible = dead
	if dead then
		local cause = CAUSE_TEXT[player:GetAttribute("DeathCause") or ""] or CAUSE_TEXT.cold
		refs.dead.big.Text = "YOU DIED"
		local who = C.spectating and C.spectating.DisplayName or "..."
		refs.dead.small.Text = cause[1] .. "  Watching " .. who .. " (click to switch)."
		refs.dead.tip.Text = cause[2] .. " You'll return next night."
	end

	-- win / fail
	refs.win.frame.Visible = (phase == "Win")
	if phase == "Win" then
		local st = C.State
		local runTime = (st:GetAttribute("RunEnd") or now) - (st:GetAttribute("RunStart") or now)
		refs.win.tip.Text = "Time " .. C.Util.formatTime(runTime)
			.. "   ·   Deaths " .. (st:GetAttribute("Deaths") or 0)
			.. "   ·   Retries " .. (st:GetAttribute("Retries") or 0)
			.. "   ·   Camels saved " .. (st:GetAttribute("CamelsLeft") or 0)
	end
	refs.fail.frame.Visible = (phase == "Fail")
	if phase == "Fail" then
		refs.fail.small.Text = C.State:GetAttribute("FailReason") or ""
		refs.fail.tip.Text = "Restarting the night..."
	end
end

function Panels.init(ctx)
	C = ctx
	UI = ctx.UI
	gui = ctx.gui
	KIND_COLORS = {
		danger = UI.Colors.Danger,
		warn = UI.Colors.Warn,
		good = UI.Colors.Good,
		info = UI.Colors.Info,
	}

	refs.fullGui = UI.make("ScreenGui", {
		Name = "GobiOverlay",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})

	refs.toasts = UI.make("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 160),
		Size = UDim2.new(0, 460, 0, 210),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	UI.responsive(refs.toasts)
	UI.make("UIListLayout", { Padding = UDim.new(0, 6), Parent = refs.toasts })

	refs.hint = UI.panel({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -150),
		Size = UDim2.new(0, 520, 0, 56),
		BackgroundTransparency = 0.05,
		Visible = false,
		Parent = gui,
	}, { UI.padding(12), UI.stroke(UI.Colors.Sand, 1.5, 0.2) })
	UI.responsive(refs.hint)
	UI.make("TextLabel", {
		Size = UDim2.new(0, 26, 1, 0),
		Text = "!",
		Font = UI.FontBold,
		TextSize = 26,
		TextColor3 = UI.Colors.Sand,
		Parent = refs.hint,
	})
	refs.hintText = UI.make("TextLabel", {
		Size = UDim2.new(1, -34, 1, 0),
		Position = UDim2.new(0, 34, 0, 0),
		TextWrapped = true,
		TextSize = UI.TextSize.Body,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = refs.hint,
	})

	refs.title = UI.make("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.3, 0),
		Size = UDim2.new(0.9, 0, 0, 80),
		Font = UI.FontTitle,
		TextSize = 64,
		TextColor3 = UI.Colors.Sand,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		TextStrokeTransparency = 0.5,
		Text = "",
		Visible = false,
		Parent = gui,
	})

	refs.roleCard = UI.panel({
		Name = "RoleCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.6, 0),
		Size = UDim2.new(0, 480, 0, 190),
		BackgroundTransparency = 0.06,
		Visible = false,
		Parent = gui,
	}, { UI.padding(18), UI.stroke(UI.Colors.Sand, 1.5, 0.25) })
	UI.responsive(refs.roleCard)
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 28),
		Text = "YOUR ROLE",
		Font = UI.FontBold,
		TextSize = 14,
		TextColor3 = UI.Colors.Muted,
		Parent = refs.roleCard,
	})
	refs.roleCardText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, -32),
		Position = UDim2.new(0, 0, 0, 32),
		RichText = true,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = 16,
		Text = "",
		Parent = refs.roleCard,
	})

	buildLobby()
	buildShagai()
	buildNote()
	refs.downed = overlay("Downed", Color3.fromRGB(26, 52, 96), 0.5)
	refs.downed.big.TextColor3 = UI.Colors.Cold
	refs.dead = overlay("Dead", Color3.fromRGB(0, 0, 0), 0.6)
	refs.dead.big.TextColor3 = UI.Colors.Danger
	refs.win = overlay("Win", Color3.fromRGB(56, 36, 18), 0.3)
	refs.win.big.Text = "THE WORM SLEEPS"
	refs.win.big.TextColor3 = UI.Colors.Sand
	refs.win.small.Text = "The drum reached the White Monastery. You saved the caravan."
	refs.fail = overlay("Fail", Color3.fromRGB(40, 0, 0), 0.4)
	refs.fail.big.Text = "CARAVAN LOST"
	refs.fail.big.TextColor3 = UI.Colors.Danger
	buildLoading()

	C.Remotes.get("Notify").OnClientEvent:Connect(Panels.notify)
	C.Remotes.get("Note").OnClientEvent:Connect(function(t, text)
		refs.noteTitle.Text = t
		refs.noteText.Text = text
		refs.note.Visible = true
	end)
	C.Remotes.get("Shagai").OnClientEvent:Connect(function(faces, key, hint, roller)
		task.spawn(showShagai, faces, key, hint, roller)
	end)

	player:GetAttributeChangedSignal("Roles"):Connect(showRoleCard)
	ctx.Panels = Panels

	RunService.Heartbeat:Connect(updateOverlays)
end

return Panels
