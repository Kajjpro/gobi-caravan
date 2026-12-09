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
	worm = { "The Death Worm swallowed you.", "It hears footsteps on sand. Walk or crouch, rest on rock, get out of the churning ring, and mash Space if it catches you." },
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

local toastOrder = 0
local function toast(text, kind)
	local color = KIND_COLORS[kind] or UI.Colors.Info
	toastOrder = toastOrder + 1
	local holder = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = toastOrder,
		Parent = refs.toasts,
	})
	local item = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.new(0, 20, 0, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Parent = holder,
	}, {
		UI.corner(6),
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.35, 0),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})
	UI.make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = color,
		Parent = item,
	})
	UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -1),
		Size = UDim2.new(0.6, 0, 0, 1),
		BackgroundColor3 = color,
		Parent = item,
	}, {
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	UI.padding(8, 14).Parent = item
	local label = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = text,
		Font = (kind == "lore") and UI.FontJournal or UI.FontSemi,
		TextSize = (kind == "lore") and 15 or 16,
		TextColor3 = (kind == "danger") and Color3.fromRGB(255, 190, 180) or ((kind == "lore") and UI.Colors.Paper or UI.Colors.Text),
		TextWrapped = true,
		Parent = item,
	})
	UI.textShadow(label, 0.6)
	UI.fadeTree(item, 1, 0)
	UI.fadeTree(item, 0, 0.35)
	UI.tween(item, 0.45, { Position = UDim2.new(0, 0, 0, 0) }, Enum.EasingStyle.Back)
	if kind == "danger" then
		UI.sfx("whoosh")
	end
	task.delay((kind == "lore") and 8 or 4.5, function()
		if item.Parent then
			UI.fadeTree(item, 1, 0.5)
			task.wait(0.55)
			holder:Destroy()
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
	UI.fadeTree(refs.hint, 1, 0)
	UI.fadeTree(refs.hint, 0, 0.35)
	UI.sfx("open")
	TweenService:Create(refs.hint, TweenInfo.new(0.45, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 1, -150) }):Play()
	local stamp = os.clock()
	refs.hintStamp = stamp
	task.delay(7, function()
		if refs.hintStamp == stamp then
			UI.fadeTree(refs.hint, 1, 0.5)
			task.wait(0.5)
			if refs.hintStamp == stamp then
				refs.hint.Visible = false
			end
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

-- True while a centre card is up (role card, shagai, journal), so other
-- centre messages wait instead of stacking on top of it.
function Panels.busy()
	return (refs.roleCard and refs.roleCard.Visible)
		or (refs.shagai and refs.shagai.Visible)
		or (refs.note and refs.note.Visible)
		or false
end

-- On-screen text blocks other UI (like the waypoint) should not cover
function Panels.textZones()
	local zones = {}
	local function add(g)
		if g and g.Visible then
			table.insert(zones, g)
		end
	end
	add(refs.hint)
	add(refs.roleCard)
	add(refs.shagai)
	add(refs.note)
	if refs.toasts then
		for _, c in ipairs(refs.toasts:GetChildren()) do
			if c:IsA("GuiObject") then
				add(c)
			end
		end
	end
	return zones
end

function Panels.notify(text, kind)
	if kind == "title" then
		if C.Cinematic then
			C.Cinematic.title(text)
		else
			title(text)
		end
	else
		toast(text, kind)
	end
end

---------------------------------------------------------------- loading screen

local function spaced(str)
	return str
end

local function buildLoading()
	local f = UI.make("Frame", {
		Name = "Loading",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Bg,
		ZIndex = 40,
		Parent = refs.fullGui,
	})
	-- warm horizon glow at the bottom, like dusk over the dunes
	UI.make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0.55, 0),
		BackgroundColor3 = Color3.fromRGB(120, 52, 24),
		BackgroundTransparency = 0.2,
		ZIndex = 40,
		Parent = f,
	}, {
		UI.make("UIGradient", {
			Rotation = -90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.3),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	local center = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.45, 0),
		Size = UDim2.new(0, 900, 0, 260),
		BackgroundTransparency = 1,
		ZIndex = 41,
		Parent = f,
	})
	UI.responsive(center)
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		Font = UI.FontLabel,
		TextSize = 16,
		TextColor3 = UI.Colors.Sand,
		Text = spaced("THREE NIGHTS ACROSS THE GOBI"),
		ZIndex = 41,
		Parent = center,
	})
	UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 30),
		Size = UDim2.new(1, 0, 0, 90),
		Font = UI.FontDisplay,
		TextSize = 80,
		TextColor3 = UI.Colors.Text,
		Text = "GOBI CARAVAN",
		ZIndex = 41,
		Parent = center,
	})
	local track = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 140),
		Size = UDim2.new(0, 320, 0, 2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.85,
		ZIndex = 41,
		Parent = center,
	})
	local fill = UI.make("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Gold,
		ZIndex = 42,
		Parent = track,
	})
	refs.loadingTip = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 160),
		Size = UDim2.new(1, 0, 0, 30),
		Font = UI.FontDisplay,
		TextSize = 20,
		TextColor3 = UI.Colors.Muted,
		Text = LOADING_TIPS[1],
		ZIndex = 41,
		Parent = center,
	})
	refs.loadingStatus = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.new(0.8, 0, 0, 24),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Faint,
		Text = spaced("BUILDING THE DESERT"),
		ZIndex = 41,
		Parent = f,
	})
	refs.loading = f
	task.spawn(function()
		local i = 1
		while f.Parent and f.Visible do
			task.wait(3.2)
			if not f.Visible then
				break
			end
			i = i % #LOADING_TIPS + 1
			UI.tween(refs.loadingTip, 0.4, { TextTransparency = 1 })
			task.wait(0.4)
			refs.loadingTip.Text = LOADING_TIPS[i]
			UI.tween(refs.loadingTip, 0.6, { TextTransparency = 0 })
		end
	end)
	-- hide once the server has built the map and our character exists
	task.spawn(function()
		local t = 0
		while t < 30 do
			local ready = C.State:GetAttribute("MapReady")
			local char = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local target = (ready and 0.6 or 0.25) + (char and 0.4 or 0) + math.min(0.15, t / 60)
			fill.Size = fill.Size:Lerp(UDim2.new(math.min(1, target), 0, 1, 0), 0.25)
			if ready and char then
				break
			end
			t = t + task.wait(0.1)
		end
		UI.tween(fill, 0.4, { Size = UDim2.new(1, 0, 1, 0) })
		task.wait(0.6)
		UI.fadeTree(f, 1, 1.2)
		task.wait(1.25)
		f.Visible = false
	end)
end

---------------------------------------------------------------- lobby

local thumbCache = {}
local function thumbFor(p)
	if thumbCache[p.UserId] == nil then
		thumbCache[p.UserId] = ""
		task.spawn(function()
			local ok, img = pcall(function()
				return Players:GetUserThumbnailAsync(p.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			end)
			if ok and img then
				thumbCache[p.UserId] = img
			end
		end)
	end
	return thumbCache[p.UserId]
end

local function buildLobby()
	local p = UI.make("Frame", {
		Name = "Lobby",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 56, 0.5, 0),
		Size = UDim2.new(0, 440, 0, 560),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	UI.responsive(p)
	-- left screen shade so text reads over the campfire scene
	refs.lobbyShade = UI.shade({
		Size = UDim2.new(0, 760, 1, 0),
		BackgroundTransparency = 0.15,
		ZIndex = 0,
		Parent = gui,
	}, 0)

	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		Font = UI.FontLabel,
		TextSize = 15,
		TextColor3 = UI.Colors.Sand,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = spaced("A CO-OP HORROR JOURNEY"),
		Parent = p,
	})
	UI.textShadow(UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 22),
		Size = UDim2.new(1, 0, 0, 130),
		Text = "GOBI\nCARAVAN",
		Font = UI.FontDisplay,
		TextSize = 62,
		LineHeight = 0.95,
		TextColor3 = UI.Colors.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = p,
	}), 0.6)
	UI.make("Frame", {
		Position = UDim2.new(0, 0, 0, 162),
		Size = UDim2.new(0, 120, 0, 1),
		BackgroundColor3 = UI.Colors.Gold,
		Parent = p,
	})
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 0, 176),
		Text = "Carry the shaman drum to the White Monastery. Three nights. Stay warm. Stay quiet. Stay together.",
		TextWrapped = true,
		Font = UI.FontDisplay,
		TextSize = 16,
		LineHeight = 1.15,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = p,
	})

	-- threats
	local threats = {
		{ "DEATH WORM", "Hears noise on sand. Rock is safe." },
		{ "CHOTGOR", "Spirits drift toward fire and light." },
		{ "ALMAS", "Takes whoever falls behind alone." },
	}
	for i, th in ipairs(threats) do
		local y = 236 + (i - 1) * 40
		UI.make("Frame", {
			Position = UDim2.new(0, 0, 0, y + 4),
			Size = UDim2.new(0, 2, 0, 28),
			BackgroundColor3 = UI.Colors.Ember,
			Parent = p,
		})
		UI.make("TextLabel", {
			Position = UDim2.new(0, 14, 0, y),
			Size = UDim2.new(1, -14, 0, 16),
			Font = UI.FontLabel,
			TextSize = 14,
			TextColor3 = UI.Colors.Gold,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = spaced(th[1]),
			Parent = p,
		})
		UI.make("TextLabel", {
			Position = UDim2.new(0, 14, 0, y + 17),
			Size = UDim2.new(1, -14, 0, 18),
			Font = UI.Font,
			TextSize = 15,
			TextColor3 = UI.Colors.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = th[2],
			Parent = p,
		})
	end

	-- caravan slots
	refs.lobbyCount = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 362),
		Size = UDim2.new(1, 0, 0, 16),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = p,
	})
	refs.slots = {}
	for i = 1, 4 do
		local slot = UI.make("Frame", {
			Position = UDim2.new(0, (i - 1) * 104, 0, 384),
			Size = UDim2.new(0, 96, 0, 70),
			BackgroundColor3 = Color3.fromRGB(14, 14, 22),
			BackgroundTransparency = 0.35,
			Parent = p,
		}, { UI.corner(8), UI.stroke(UI.Colors.Gold, 1, 0.8) })
		local img = UI.make("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 6),
			Size = UDim2.new(0, 38, 0, 38),
			BackgroundColor3 = Color3.fromRGB(40, 38, 50),
			Image = "",
			Parent = slot,
		}, { UI.make("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local name = UI.make("TextLabel", {
			Position = UDim2.new(0, 4, 0, 48),
			Size = UDim2.new(1, -8, 0, 16),
			Font = UI.FontSemi,
			TextSize = 14,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = "",
			Parent = slot,
		})
		refs.slots[i] = { frame = slot, img = img, name = name, user = -1 }
	end

	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 1, -86),
		Text = "Shift sprint   ·   C crouch   ·   L lantern   ·   E interact",
		Font = UI.FontSemi,
		TextSize = UI.TextSize.Small,
		TextColor3 = UI.Colors.Faint,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = p,
	})
	refs.lobbyButton = UI.button({
		Size = UDim2.new(0, 280, 0, 54),
		Position = UDim2.new(0, 0, 1, -56),
		Text = spaced("BEGIN THE JOURNEY"),
		TextSize = 20,
		TextColor3 = UI.Colors.Text,
		Parent = p,
	}, function()
		C.Remotes.get("Action"):FireServer("Start")
	end)
	refs.lobby = p
end

local function updateLobby()
	local list = Players:GetPlayers()
	refs.lobbyCount.Text = spaced("CARAVAN  " .. #list .. " / " .. C.Config.MaxPlayers)
	for i, slot in ipairs(refs.slots) do
		local p = list[i]
		if p then
			slot.name.Text = p.DisplayName
			slot.name.TextColor3 = UI.Colors.Text
			slot.img.Image = thumbFor(p)
			slot.img.ImageTransparency = 0
			if slot.user ~= p.UserId then
				slot.user = p.UserId
				slot.frame.Size = UDim2.new(0, 80, 0, 60)
				UI.tween(slot.frame, 0.4, { Size = UDim2.new(0, 96, 0, 70) }, Enum.EasingStyle.Back)
			end
		else
			slot.user = -1
			slot.name.Text = "waiting..."
			slot.name.TextColor3 = UI.Colors.Faint
			slot.img.Image = ""
		end
	end
	local cd = C.State:GetAttribute("Countdown") or 0
	refs.lobbyButton.Text = (cd > 0) and spaced("DEPARTING IN " .. cd) or spaced("BEGIN THE JOURNEY")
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
	refs.roleCard.Size = UDim2.new(0, 500, 0, 64 + #lines * 60)
	-- wait for the night title card to finish
	local t = 0
	while not gui.Enabled and t < 8 do
		t = t + task.wait(0.2)
	end
	refs.roleCard.Visible = true
	UI.sfx("open")
	UI.fadeTree(refs.roleCard, 1, 0)
	UI.fadeTree(refs.roleCard, 0, 0.5)
	task.delay(8, function()
		UI.fadeTree(refs.roleCard, 1, 0.6)
		task.wait(0.6)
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
		TextSize = 60,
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
	-- darker edges (vignette) and a thin gold rule under the title
	UI.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0.35),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = o,
	})
	UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.38, 42),
		Size = UDim2.new(0, 300, 0, 1),
		BackgroundColor3 = UI.Colors.Gold,
		BackgroundTransparency = 0.3,
		Parent = o,
	}, {
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	UI.textShadow(big, 0.5)
	small.Position = UDim2.new(0.5, 0, 0.38, 56)
	tip.Position = UDim2.new(0.5, 0, 0.38, 96)
	return { frame = o, big = big, small = small, tip = tip, shown = false }
end

-- Fade overlays in/out instead of popping
local function setOverlay(ov, visible)
	if ov.shown == visible then
		return
	end
	ov.shown = visible
	ov.stamp = os.clock()
	local stamp = ov.stamp
	if visible then
		ov.frame.Visible = true
		UI.fadeTree(ov.frame, 1, 0)
		UI.fadeTree(ov.frame, 0, 0.8)
		ov.big.Position = UDim2.new(0.5, 0, 0.36, 0)
		UI.tween(ov.big, 1.2, { Position = UDim2.new(0.5, 0, 0.38, 0) })
	else
		UI.fadeTree(ov.frame, 1, 0.5)
		task.delay(0.5, function()
			if ov.stamp == stamp then
				ov.frame.Visible = false
			end
		end)
	end
end

local function updateOverlays()
	local phase = C.State:GetAttribute("Phase")
	local now = Workspace:GetServerTimeNow()

	-- lobby
	refs.lobby.Visible = (phase == "Lobby")
	refs.lobbyShade.Visible = (phase == "Lobby")
	if phase == "Lobby" then
		updateLobby()
	end

	-- frozen
	local inNight = phase == "Travel" or phase == "Camp"
	local downed = player:GetAttribute("Downed") == true and inNight
	setOverlay(refs.downed, downed)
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
	setOverlay(refs.dead, dead)
	if dead then
		local cause = CAUSE_TEXT[player:GetAttribute("DeathCause") or ""] or CAUSE_TEXT.cold
		refs.dead.big.Text = "YOU DIED"
		local who = C.spectating and C.spectating.DisplayName or "..."
		refs.dead.small.Text = cause[1] .. "  Watching " .. who .. " (click to switch)."
		refs.dead.tip.Text = cause[2] .. " You'll return next night."
	end

	-- win / fail
	setOverlay(refs.win, (phase == "Win"))
	if phase == "Win" then
		local st = C.State
		local runTime = (st:GetAttribute("RunEnd") or now) - (st:GetAttribute("RunStart") or now)
		refs.win.tip.Text = "Time " .. C.Util.formatTime(runTime)
			.. "   ·   Deaths " .. (st:GetAttribute("Deaths") or 0)
			.. "   ·   Retries " .. (st:GetAttribute("Retries") or 0)
			.. "   ·   Camels saved " .. (st:GetAttribute("CamelsLeft") or 0)
			.. "\nThe worm: dodged " .. (st:GetAttribute("WormDodges") or 0)
			.. "   ·   pulled from its jaws " .. (st:GetAttribute("WormRescues") or 0)
			.. "   ·   swallowed " .. (st:GetAttribute("WormEaten") or 0)
			.. "   ·   monsters it ate " .. (st:GetAttribute("WormMonsters") or 0)
	end
	setOverlay(refs.fail, (phase == "Fail"))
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
		lore = UI.Colors.Paper,
	}

	refs.fullGui = UI.make("ScreenGui", {
		Name = "GobiOverlay",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- toasts live on the right, under the wind/firewood readout, so they
	-- never sit on top of the objective line or the centre banners
	refs.toasts = UI.make("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 175),
		Size = UDim2.new(0, 380, 0, 240),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	UI.responsive(refs.toasts)
	UI.make("UIListLayout", {
		Padding = UDim.new(0, 6),
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = refs.toasts,
	})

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
		Position = UDim2.new(0.5, 0, 0.44, 0),
		Size = UDim2.new(0, 500, 0, 190),
		BackgroundTransparency = 0.12,
		Visible = false,
		Parent = gui,
	}, { UI.padding(18), UI.stroke(UI.Colors.Sand, 1.5, 0.25) })
	UI.responsive(refs.roleCard)
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 28),
		Text = spaced("YOUR ROLE"),
		Font = UI.FontLabel,
		TextSize = 15,
		TextColor3 = UI.Colors.Gold,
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
	refs.win.big.Text = spaced("THE WORM SLEEPS")
	refs.win.big.TextColor3 = UI.Colors.Sand
	refs.win.small.Text = "The drum reached the White Monastery. You saved the caravan."
	refs.fail = overlay("Fail", Color3.fromRGB(40, 0, 0), 0.4)
	refs.fail.big.Text = spaced("CARAVAN LOST")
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

	-- no big role card: the key list shows your roles and tips teach each one when it matters
	ctx.Panels = Panels

	RunService.Heartbeat:Connect(updateOverlays)
end

return Panels
