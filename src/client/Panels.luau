-- Цонхнууд: мэдэгдэл, гарчиг, лобби, үүргийн карт, шагай, тэмдэглэл, хөлдсөн/үхсэн, ялалт/ялагдал.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Panels = {}

local C, UI
local player = Players.LocalPlayer
local gui
local refs = {}

local KIND_COLORS

---------------------------------------------------------------- мэдэгдэл

local function toast(text, kind)
	local color = KIND_COLORS[kind] or UI.Colors.Info
	local item = UI.panel({
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 0.15,
		Parent = refs.toasts,
	}, { UI.padding(6) })
	UI.make("Frame", {
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = color,
		Parent = item,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, -12, 1, 0),
		Position = UDim2.new(0, 12, 0, 0),
		Text = text,
		TextSize = 18,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = item,
	})
	task.delay(4.5, function()
		if item.Parent then
			TweenService:Create(item, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			for _, d in ipairs(item:GetDescendants()) do
				if d:IsA("TextLabel") then
					TweenService:Create(d, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
				elseif d:IsA("Frame") then
					TweenService:Create(d, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
				end
			end
			task.wait(0.45)
			item:Destroy()
		end
	end)
	-- хэт олон болвол хуучныг устгана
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

local function title(text)
	refs.title.Text = text
	refs.title.TextTransparency = 1
	refs.title.Visible = true
	TweenService:Create(refs.title, TweenInfo.new(0.8), { TextTransparency = 0 }):Play()
	task.delay(3.5, function()
		TweenService:Create(refs.title, TweenInfo.new(1), { TextTransparency = 1 }):Play()
	end)
end

function Panels.notify(text, kind)
	if kind == "title" then
		title(text)
	else
		toast(text, kind)
	end
end

---------------------------------------------------------------- лобби

local function buildLobby()
	local p = UI.panel({
		Name = "Lobby",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 30, 0.5, 0),
		Size = UDim2.new(0, 380, 0, 400),
		BackgroundTransparency = 0.15,
		Parent = gui,
	}, { UI.padding(18), UI.stroke(UI.Colors.Sand, 1, 0.5) })
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 44),
		Text = "ГОВИЙН ЦУВАА",
		Font = UI.FontBold,
		TextSize = 40,
		TextColor3 = UI.Colors.Sand,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = p,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 0, 46),
		Text = "Хэнгэрэгийг 3 шөнийн дотор Цагаан хийдэд хүргэ. Дулаан хэрэгтэй, гэхдээ гэрэл, чимээ мангас татна.",
		TextWrapped = true,
		TextSize = 17,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = p,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 150),
		Position = UDim2.new(0, 0, 0, 100),
		RichText = true,
		Text = "<b>Олгой хорхой</b> элсэн дээрх чимээг сонсоно. Чулуун дээр аюулгүй.\n"
			.. "<b>Чөтгөр</b> гал, дэнлүү рүү ирнэ.\n"
			.. "<b>Алмас</b> ганцаараа хоцорсон хүнийг барина.\n"
			.. "Амнаас нь уур гарахгүй найз бол хуурамч.\n"
			.. "Микрофоноор чанга ярих = чимээ.",
		TextWrapped = true,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = p,
	})
	refs.lobbyCount = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.new(0, 0, 0, 262),
		Text = "",
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = p,
	})
	local button = UI.make("TextButton", {
		Size = UDim2.new(1, 0, 0, 54),
		Position = UDim2.new(0, 0, 1, -54),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromRGB(170, 60, 40),
		Text = "ЭХЛҮҮЛЭХ",
		Font = UI.FontBold,
		TextSize = 26,
		AutoButtonColor = true,
		Parent = p,
	}, { UI.corner(8) })
	button.Activated:Connect(function()
		C.Remotes.get("Action"):FireServer("Start")
	end)
	refs.lobbyButton = button
	refs.lobby = p
end

---------------------------------------------------------------- үүргийн карт

local function showRoleCard()
	local roles = player:GetAttribute("Roles") or ""
	if roles == "" then
		return
	end
	for _, c in ipairs(refs.roleCard:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local lines = {}
	for _, key in ipairs(C.Config.RoleOrder) do
		if C.Util.hasRole(player, key) then
			local r = C.Config.Roles[key]
			table.insert(lines, "<b>" .. r.Name .. "</b>: " .. r.Desc)
		end
	end
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 30),
		Text = "Чиний үүрэг",
		Font = UI.FontBold,
		TextSize = 26,
		TextColor3 = UI.Colors.Sand,
		Parent = refs.roleCard,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, -36),
		Position = UDim2.new(0, 0, 0, 36),
		RichText = true,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = 18,
		Text = table.concat(lines, "\n"),
		Parent = refs.roleCard,
	})
	refs.roleCard.Visible = true
	task.delay(7, function()
		refs.roleCard.Visible = false
	end)
end

---------------------------------------------------------------- шагай

local function showShagai(faces, key, hint, roller)
	local P = C.Prophecy
	local card = refs.shagai
	card.Visible = true
	refs.shagaiTitle.Text = roller .. " шагай шидлээ..."
	refs.shagaiText.Text = ""
	refs.shagaiHint.Text = ""
	-- эргэлдэх анимац
	local t = 0
	while t < 1.4 do
		for i = 1, 4 do
			refs.bones[i].Text = P.FaceNames[P.Faces[math.random(1, 4)]]
		end
		t = t + task.wait(0.08)
	end
	for i = 1, 4 do
		refs.bones[i].Text = P.FaceNames[faces[i]] or "?"
	end
	local res = P.Results[key] or P.Results.Calm
	refs.shagaiTitle.Text = "Зөн: " .. res.Title
	refs.shagaiText.Text = res.Text
	if hint then
		refs.shagaiHint.Text = "Харуулын зөн: энэ шагай худлаа хэлж байх шиг..."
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
		Size = UDim2.new(0, 440, 0, 250),
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = gui,
	}, { UI.padding(16), UI.stroke(UI.Colors.Sand, 1.5, 0.3) })
	refs.shagaiTitle = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 30),
		Font = UI.FontBold,
		TextSize = 24,
		TextColor3 = UI.Colors.Sand,
		Text = "",
		Parent = card,
	})
	local row = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 70),
		Position = UDim2.new(0, 0, 0, 40),
		BackgroundTransparency = 1,
		Parent = card,
	})
	UI.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 10),
		Parent = row,
	})
	refs.bones = {}
	for i = 1, 4 do
		local bone = UI.make("TextLabel", {
			Size = UDim2.new(0, 90, 0, 70),
			BackgroundTransparency = 0,
			BackgroundColor3 = Color3.fromRGB(232, 220, 194),
			TextColor3 = Color3.fromRGB(60, 40, 30),
			Font = UI.FontBold,
			TextSize = 22,
			Text = "",
			Parent = row,
		}, { UI.corner(16) })
		refs.bones[i] = bone
	end
	refs.shagaiText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 60),
		Position = UDim2.new(0, 0, 0, 122),
		TextWrapped = true,
		TextSize = 19,
		Text = "",
		Parent = card,
	})
	refs.shagaiHint = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 0, 188),
		TextSize = 16,
		TextColor3 = UI.Colors.Danger,
		Text = "",
		Parent = card,
	})
	refs.shagai = card
end

---------------------------------------------------------------- тэмдэглэл

local function buildNote()
	local card = UI.panel({
		Name = "Note",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 460, 0, 300),
		BackgroundColor3 = Color3.fromRGB(225, 212, 180),
		BackgroundTransparency = 0,
		Visible = false,
		Parent = gui,
	}, { UI.padding(20) })
	refs.noteTitle = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 30),
		Font = UI.FontBold,
		TextSize = 22,
		TextColor3 = Color3.fromRGB(60, 40, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = card,
	})
	refs.noteText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, -90),
		Position = UDim2.new(0, 0, 0, 40),
		TextWrapped = true,
		TextSize = 19,
		Font = UI.Font,
		TextColor3 = Color3.fromRGB(50, 35, 25),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
		Parent = card,
	})
	local close = UI.make("TextButton", {
		Size = UDim2.new(0, 120, 0, 38),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromRGB(90, 60, 40),
		Text = "Хаах",
		Font = UI.FontBold,
		Parent = card,
	}, { UI.corner(6) })
	close.Activated:Connect(function()
		card.Visible = false
	end)
	refs.note = card
end

---------------------------------------------------------------- бүтэн дэлгэцүүд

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
		Position = UDim2.new(0.5, 0, 0.4, 0),
		Size = UDim2.new(0.9, 0, 0, 70),
		Font = UI.FontBold,
		TextSize = 56,
		Text = "",
		Parent = o,
	})
	local small = UI.make("TextLabel", {
		Name = "Small",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.4, 44),
		Size = UDim2.new(0.8, 0, 0, 60),
		TextWrapped = true,
		TextSize = 22,
		TextColor3 = UI.Colors.Muted,
		Text = "",
		Parent = o,
	})
	return { frame = o, big = big, small = small }
end

local function updateOverlays()
	local phase = C.State:GetAttribute("Phase")
	local now = workspace:GetServerTimeNow()

	-- лобби
	refs.lobby.Visible = (phase == "Lobby")
	if phase == "Lobby" then
		local cd = C.State:GetAttribute("Countdown") or 0
		refs.lobbyCount.Text = "Тоглогч: " .. #Players:GetPlayers() .. "/" .. C.Config.MaxPlayers
		refs.lobbyButton.Text = (cd > 0) and ("ЭХЛЭХЭД " .. cd) or "ЭХЛҮҮЛЭХ"
	end

	-- хөлдсөн
	local downed = player:GetAttribute("Downed") == true
	refs.downed.frame.Visible = downed
	if downed then
		local left = (player:GetAttribute("DownedUntil") or 0) - now
		refs.downed.big.Text = "ЧИ ХӨЛДЛӨӨ"
		local prog = player:GetAttribute("ReviveProgress") or 0
		if prog > 0 then
			refs.downed.small.Text = "Гал дулаацуулж байна... " .. math.floor(prog * 100) .. "%"
		elseif (player:GetAttribute("CarriedBy") or 0) ~= 0 then
			refs.downed.small.Text = "Найз чинь үүрч явна. " .. math.max(0, math.ceil(left)) .. " секунд үлдлээ."
		else
			refs.downed.small.Text = "Найзууд чинь чамайг гал руу үүрч очих ёстой. " .. math.max(0, math.ceil(left)) .. " секунд."
		end
	end

	-- үхсэн
	local dead = player:GetAttribute("Dead") == true and (phase == "Travel" or phase == "Camp" or phase == "Intro")
	refs.dead.frame.Visible = dead
	if dead then
		refs.dead.big.Text = "ЧИ НАС БАРЛАА"
		local who = C.spectating and C.spectating.DisplayName or "..."
		refs.dead.small.Text = "Дараагийн шөнө буцаж ирнэ. Одоо " .. who .. "-г харж байна (дэлгэц дээр дар)."
	end

	-- ялалт / ялагдал
	refs.win.frame.Visible = (phase == "Win")
	refs.fail.frame.Visible = (phase == "Fail")
	if phase == "Fail" then
		refs.fail.small.Text = (C.State:GetAttribute("FailReason") or "") .. " Шөнө дахин эхэлнэ..."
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
		Position = UDim2.new(0.5, 0, 0, 150),
		Size = UDim2.new(0, 440, 0, 200),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	UI.make("UIListLayout", { Padding = UDim.new(0, 4), Parent = refs.toasts })

	refs.title = UI.make("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.3, 0),
		Size = UDim2.new(0.9, 0, 0, 70),
		Font = UI.FontBold,
		TextSize = 52,
		TextColor3 = UI.Colors.Sand,
		TextStrokeTransparency = 0.4,
		Text = "",
		Visible = false,
		Parent = gui,
	})

	refs.roleCard = UI.panel({
		Name = "RoleCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.62, 0),
		Size = UDim2.new(0, 460, 0, 160),
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = gui,
	}, { UI.padding(16), UI.stroke(UI.Colors.Sand, 1.5, 0.3) })

	buildLobby()
	buildShagai()
	buildNote()
	refs.downed = overlay("Downed", Color3.fromRGB(30, 60, 110), 0.55)
	refs.dead = overlay("Dead", Color3.fromRGB(0, 0, 0), 0.65)
	refs.dead.frame.Active = false
	refs.win = overlay("Win", Color3.fromRGB(60, 40, 20), 0.35)
	refs.win.big.Text = "ЯЛАЛТ"
	refs.win.big.TextColor3 = UI.Colors.Sand
	refs.win.small.Text = "Хэнгэрэг Цагаан хийдэд хүрч, олгой хорхой дахин унтлаа. Та нар цуваагаа аварлаа."
	refs.fail = overlay("Fail", Color3.fromRGB(40, 0, 0), 0.4)
	refs.fail.big.Text = "ЦУВАА СҮЙРЛЭЭ"
	refs.fail.big.TextColor3 = UI.Colors.Danger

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

	RunService.Heartbeat:Connect(updateOverlays)
end

return Panels
