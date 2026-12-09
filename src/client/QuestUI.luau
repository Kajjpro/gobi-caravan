-- The village on this client: coins / pack / stockpile strip, the quest tracker with world markers,
-- NPC dialogue, the blacksmith's shop, notes found in abandoned places, the journal (J: places and
-- bestiary) and the ride-out countdown. Rules and rewards are all decided on the server.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QuestUI = {}

local C, UI, Story
local player = Players.LocalPlayer
local refs = {}
local dialogue = { open = false }
local shopOpen, noteOpen, journalOpen = false, false, false
local markers = {}
local lastTargets = ""

local function sfx(key, volume, pitch)
	local id = C.Config.Sounds[key]
	if not id or id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.4
	s.PlaybackSpeed = pitch or 1
	s.Parent = Workspace.CurrentCamera
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
end

local function split(str)
	local out = {}
	for part in string.gmatch(str or "", "[^,]+") do
		out[part] = true
	end
	return out
end

local function inVillage()
	return C.State:GetAttribute("Prep") == true
end

local function inSiege()
	return C.State:GetAttribute("Siege") == true
end

---------------------------------------------------------------- modal frames

local function modal(name, width)
	local f = UI.panel({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, width, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 20,
		Parent = C.gui,
	})
	UI.padding(16, 20).Parent = f
	UI.make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
	return f
end

---------------------------------------------------------------- resource strip

local function buildStrip()
	-- a small fixed-size chip, bottom right (a panel that sizes itself to a horizontal list grows
	-- without limit because of the panel's full-width sheen line)
	local f = UI.panel({
		Name = "Resources",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -24),
		Size = UDim2.new(0, 420, 0, 34),
		Visible = false,
		Parent = C.gui,
	})
	local row = UI.make("Frame", { Size = UDim2.new(1, -24, 1, 0), Position = UDim2.new(0, 12, 0, 0), BackgroundTransparency = 1, Parent = f })
	UI.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 14), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
	refs.stock = UI.make("TextLabel", { Size = UDim2.new(0, 0, 0, 22), AutomaticSize = Enum.AutomaticSize.X, Font = UI.FontBold, TextSize = 14, TextColor3 = UI.Colors.Text, Text = "", LayoutOrder = 1, Parent = row })
	refs.pack = UI.make("TextLabel", { Size = UDim2.new(0, 0, 0, 22), AutomaticSize = Enum.AutomaticSize.X, Font = UI.FontBold, TextSize = 14, TextColor3 = UI.Colors.Sand, Text = "", LayoutOrder = 2, Parent = row })
	refs.coins = UI.make("TextLabel", { Size = UDim2.new(0, 0, 0, 22), AutomaticSize = Enum.AutomaticSize.X, Font = UI.FontHeavy, TextSize = 17, TextColor3 = UI.Colors.Gold, Text = "", LayoutOrder = 3, Parent = row })
	refs.strip = f
end

local function updateStrip()
	local on = (inVillage() or inSiege()) and not C.State:GetAttribute("CutsceneHide")
	refs.strip.Visible = on
	if not on then
		return
	end
	local cfg = C.Config
	refs.coins.Text = (player:GetAttribute("Coins") or 0) .. " coins"
	local total = 0
	for _, res in ipairs(cfg.Econ.Resources) do
		total = total + (player:GetAttribute("Pack_" .. res) or 0)
	end
	refs.pack.Visible = total > 0 or inVillage()
	local full = total >= cfg.Econ.CarryLimit
	if total == 0 then
		refs.pack.Text = "pack empty"
		refs.pack.TextColor3 = UI.Colors.Muted
	else
		local parts = {}
		for _, res in ipairs(cfg.Econ.Resources) do
			local n = player:GetAttribute("Pack_" .. res) or 0
			if n > 0 then
				table.insert(parts, n .. " " .. string.lower(cfg.Econ.Names[res]))
			end
		end
		refs.pack.Text = (full and "PACK FULL: " or "carrying ") .. table.concat(parts, ", ") .. (inVillage() and "  → wagon" or "")
		refs.pack.TextColor3 = full and UI.Colors.Warm or UI.Colors.Sand
	end
	-- the shared stockpile only matters at the fort, where it pays for building
	refs.stock.Visible = inSiege()
	local parts = {}
	for _, res in ipairs(cfg.Econ.Resources) do
		table.insert(parts, (C.State:GetAttribute("Stock_" .. res) or 0) .. " " .. string.lower(cfg.Econ.Names[res]))
	end
	refs.stock.Text = table.concat(parts, "  ·  ")
end

---------------------------------------------------------------- quest tracker

local function buildTracker()
	local f = UI.panel({
		Name = "QuestTracker",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.38, 0),
		Size = UDim2.new(0, 240, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Parent = C.gui,
	})
	UI.padding(12, 14).Parent = f
	UI.make("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
	refs.qTitle = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.FontDisplay, TextSize = 18, TextColor3 = UI.Colors.Gold, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2, Text = "", Parent = f })
	refs.qList = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 4, Parent = f })
	UI.make("UIListLayout", { Padding = UDim.new(0, 3), Parent = refs.qList })
	refs.qReady = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.FontBold, TextSize = 12, TextColor3 = UI.Colors.Sand, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 6, Text = "", Parent = f })
	refs.tracker = f

	-- big countdown while riding out
	refs.depart = UI.make("TextLabel", { Name = "Depart", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 130), Size = UDim2.new(0, 500, 0, 50), Font = UI.FontHeavy, TextSize = 30, TextColor3 = UI.Colors.Gold, Text = "", Visible = false, Parent = C.gui })
	UI.textShadow(refs.depart, 0.3)
end

local lastQ = ""
local closeDialogue -- defined with the dialogue below

local function updateTracker()
	local on = inVillage() and not C.cardsActive
	refs.tracker.Visible = on and not dialogue.open
	if (C.cardsActive or not inVillage()) and dialogue.open then
		closeDialogue()
	end
	if not inVillage() and shopOpen then
		shopOpen = false
		refs.shop.Visible = false
	end
	if not on then
		refs.depart.Visible = false
		return
	end
	local State = C.State
	refs.qTitle.Text = State:GetAttribute("QuestTitle") or ""
	local raw = State:GetAttribute("QuestObjectives") or "[]"
	if raw ~= lastQ then
		lastQ = raw
		for _, c in ipairs(refs.qList:GetChildren()) do
			if c:IsA("TextLabel") then
				c:Destroy()
			end
		end
		local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok then
			for _, o in ipairs(list) do
				local done = o.have >= o.need
				UI.make("TextLabel", {
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					Font = UI.FontSemi,
					TextSize = 14,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = done and UI.Colors.Good or UI.Colors.Text,
					Text = (done and "✓ " or "○ ") .. o.text .. (o.need > 1 and ("  " .. o.have .. "/" .. o.need) or ""),
					Parent = refs.qList,
				})
			end
		end
	end
	local r, n = State:GetAttribute("PrepReady") or 0, State:GetAttribute("PrepPlayers") or 1
	local finalTask = (State:GetAttribute("QuestIndex") or 0) >= #Story.Quests
	refs.qReady.Visible = r > 0 or finalTask
	refs.qReady.Text = "Ready to ride: " .. r .. "/" .. n .. "  (hold F at the wagon)"
	local cd = State:GetAttribute("PrepCountdown") or 0
	refs.depart.Visible = cd > 0
	if cd > 0 then
		refs.depart.Text = "RIDING OUT IN " .. cd
	end
end

---------------------------------------------------------------- world markers for quest targets

local function rebuildMarkers()
	for _, m in ipairs(markers) do
		m.gui:Destroy()
	end
	markers = {}
	local folder = Workspace:FindFirstChild("Village")
	if not folder then
		return
	end
	for id in pairs(split(C.State:GetAttribute("QuestTargets"))) do
		local anchor = folder:FindFirstChild("T_" .. id)
		if anchor then
			local g = Instance.new("BillboardGui")
			g.Size = UDim2.new(0, 120, 0, 44)
			g.AlwaysOnTop = true
			g.MaxDistance = 600
			g.Adornee = anchor
			g.Parent = anchor
			local d = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 24), Text = "◆", Font = UI.FontHeavy, TextSize = 24, TextColor3 = UI.Colors.Gold, Parent = g })
			UI.textShadow(d, 0.2)
			local t = UI.make("TextLabel", { Position = UDim2.new(0, 0, 0, 24), Size = UDim2.new(1, 0, 0, 18), Font = UI.FontBold, TextSize = 13, TextColor3 = UI.Colors.Gold, Text = "", Parent = g })
			UI.textShadow(t, 0.3)
			local names = { ger = "Abandoned ger", well = "Collapsed well", wreck = "Wrecked caravan", cairn = "Old cairn", wagon = "Supply wagon", trail = "Boot prints", Dorj = "Herder Dorj", Lama = "Lama Tsend", Blacksmith = "Blacksmith" }
			table.insert(markers, { gui = g, anchor = anchor, label = t, name = names[id] or id })
		end
	end
end

local function updateMarkers()
	local hrp = C.Util.hrp(player)
	for _, m in ipairs(markers) do
		if m.anchor.Parent and hrp then
			local d = math.floor((m.anchor.Position - hrp.Position).Magnitude)
			m.label.Text = d > 40 and (m.name .. "  " .. d .. "m") or m.name
			m.gui.Enabled = d > 9 -- right next to it, the prompt says enough
		end
	end
end

---------------------------------------------------------------- resource markers

-- While the wagon still needs supplies, the nearest pile of each missing resource gets a marker,
-- so it is always clear where to go: resource while the pack has room, wagon once it is loaded.
local resMarkers = {} -- res -> { gui, label, anchor }
local RES_WORD = { Wood = "wood", Iron = "iron", Felt = "felt" }
local RES_LABEL = { Wood = "Saxaul (wood)", Iron = "Scrap iron", Felt = "Felt" }

local function neededResources()
	local need = {}
	local raw = C.State:GetAttribute("QuestObjectives") or "[]"
	local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok then
		return need
	end
	for _, o in ipairs(list) do
		if o.have < o.need then
			local text = string.lower(o.text)
			if string.find(text, "deliver") then
				for res, word in pairs(RES_WORD) do
					if string.find(text, word) then
						need[res] = o.need - o.have - (player:GetAttribute("Pack_" .. res) or 0)
					end
				end
			end
		end
	end
	return need
end

local function updateResourceMarkers()
	local folder = Workspace:FindFirstChild("Village")
	local hrp = C.Util.hrp(player)
	local need = (inVillage() and folder and hrp) and neededResources() or {}
	local total = 0
	for _, res in ipairs(C.Config.Econ.Resources) do
		total = total + (player:GetAttribute("Pack_" .. res) or 0)
	end
	local full = total >= C.Config.Econ.CarryLimit
	for _, res in ipairs(C.Config.Econ.Resources) do
		local best, bestD
		if (need[res] or 0) > 0 and not full then
			for _, node in ipairs(folder:GetChildren()) do
				local a = node:FindFirstChild("Anchor") or node:FindFirstChildWhichIsA("BasePart")
				if a and a:GetAttribute("Resource") == res then
					local d = (a.Position - hrp.Position).Magnitude
					if not bestD or d < bestD then
						best, bestD = a, d
					end
				end
			end
		end
		local m = resMarkers[res]
		if best then
			if not m or m.anchor ~= best or not m.gui.Parent then
				if m then
					m.gui:Destroy()
				end
				local g = Instance.new("BillboardGui")
				g.Size = UDim2.new(0, 140, 0, 44)
				g.StudsOffset = Vector3.new(0, 5, 0)
				g.AlwaysOnTop = true
				g.MaxDistance = 500
				g.Adornee = best
				g.Parent = best
				local dia = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 22), Text = "◆", Font = UI.FontHeavy, TextSize = 20, TextColor3 = UI.Colors.Sand, Parent = g })
				UI.textShadow(dia, 0.2)
				local t = UI.make("TextLabel", { Position = UDim2.new(0, 0, 0, 22), Size = UDim2.new(1, 0, 0, 18), Font = UI.FontBold, TextSize = 13, TextColor3 = UI.Colors.Sand, Text = "", Parent = g })
				UI.textShadow(t, 0.3)
				m = { gui = g, label = t, anchor = best }
				resMarkers[res] = m
			end
			m.label.Text = bestD > 14 and (RES_LABEL[res] .. "  " .. math.floor(bestD) .. "m") or (RES_LABEL[res] .. "  [hold E]")
		elseif m then
			m.gui:Destroy()
			resMarkers[res] = nil
		end
	end	-- with an empty pack and supplies still to fetch, the wagon marker would send you the wrong way
	if total == 0 and next(resMarkers) ~= nil then
		for _, mk in ipairs(markers) do
			if mk.name == "Supply wagon" then
				mk.gui.Enabled = false
			end
		end
	end
end

---------------------------------------------------------------- dialogue

closeDialogue = function()
	dialogue.open = false
	refs.dialogue.Visible = false
end

local function openShop()
	shopOpen = true
	refs.shop.Visible = true
end

local function nextLine()
	if dialogue.typing then
		dialogue.skip = true
		return
	end
	dialogue.index = dialogue.index + 1
	if dialogue.index > #dialogue.lines and dialogue.topics and #dialogue.topics > 0 then
		return -- the question buttons are showing; pick one or walk away
	end
	if dialogue.index > #dialogue.lines then
		closeDialogue()
		if dialogue.shop then
			QuestUI.refreshShop()
			openShop()
		end
		return
	end
	local text = dialogue.lines[dialogue.index]
	refs.dText.Text = text
	refs.dText.MaxVisibleGraphemes = 0
	dialogue.typing = true
	dialogue.skip = false
	local last = dialogue.index == #dialogue.lines
	refs.dNext.Text = last and (dialogue.shop and "SEE WARES" or "FAREWELL") or "CONTINUE"
	QuestUI.showTopics(last and dialogue.topics or nil)
	task.spawn(function()
		local n = utf8.len(text) or #text
		local i = 0
		while i < n and not dialogue.skip and dialogue.open do
			i = i + 2
			refs.dText.MaxVisibleGraphemes = i
			task.wait(0.018)
		end
		refs.dText.MaxVisibleGraphemes = -1
		dialogue.typing = false
	end)
end

-- Questions you can ask (clues you hold that this villager reacts to), shown under the last line.
function QuestUI.showTopics(topics)
	for _, c in ipairs(refs.dTopics:GetChildren()) do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
	refs.dTopics.Visible = topics ~= nil and #topics > 0
	if not refs.dTopics.Visible then
		return
	end
	for i, tp in ipairs(topics) do
		local b = UI.button({ Size = UDim2.new(1, 0, 0, 34), Text = "?  " .. tp.text, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = i, BackgroundColor3 = Color3.fromRGB(70, 56, 40), Parent = refs.dTopics }, function()
			local npc = dialogue.npc
			closeDialogue()
			C.Remotes.get("Village"):FireServer("Ask", npc, tp.id)
		end)
		UI.padding(0, 12).Parent = b
	end
end

local function startDialogue(id, name, lines, shop, topics)
	if #lines == 0 then
		return
	end
	if dialogue.open then
		closeDialogue() -- an answer to a question replaces what was showing
	end
	dialogue = { open = true, lines = lines, index = 0, shop = shop, topics = topics, npc = id }
	refs.dName.Text = name
	local def = Story.NPCs[id]
	refs.dTitle.Text = def and string.upper(def.Title) or ""
	refs.dialogue.Visible = true
	sfx("open", 0.3, 1)
	nextLine()
end

local function buildDialogue()
	local f = UI.panel({
		Name = "Dialogue",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -120),
		Size = UDim2.new(0, 640, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 20,
		Parent = C.gui,
	})
	UI.padding(16, 22).Parent = f
	UI.make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
	refs.dTitle = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 14), Font = UI.FontBold, TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = "", LayoutOrder = 1, Parent = f })
	refs.dName = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 26), Font = UI.FontDisplay, TextSize = 22, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "", LayoutOrder = 2, Parent = f })
	refs.dText = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.FontJournal, TextSize = 18, TextColor3 = UI.Colors.Paper, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 3, Text = "", Parent = f })
	refs.dTopics = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false, LayoutOrder = 4, Parent = f })
	UI.make("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = refs.dTopics })
	refs.dNext = UI.button({ Size = UDim2.new(0, 160, 0, 32), Text = "CONTINUE", TextSize = 14, LayoutOrder = 5, Parent = f }, nextLine)
	refs.dialogue = f
end

---------------------------------------------------------------- shop

local function statLine(def)
	local dps = def.Damage / def.Cooldown
	return string.format("%s  ·  %d damage  ·  %.2fs between attacks  ·  about %d per second", def.Kind, def.Damage, def.Cooldown, math.floor(dps + 0.5))
end

function QuestUI.refreshShop()
	local list = refs.shopList
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local coins = player:GetAttribute("Coins") or 0
	refs.shopCoins.Text = "Your coins: " .. coins
	for i, id in ipairs(C.Config.WeaponOrder) do
		local def = C.Config.Weapons[id]
		local owned = (player:GetAttribute("Own_" .. id) or 0) > 0
		local row = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 62), BackgroundColor3 = Color3.fromRGB(24, 22, 32), BackgroundTransparency = 0.2, LayoutOrder = i, Parent = list }, { UI.corner(8) })
		UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 4), Size = UDim2.new(0.6, 0, 0, 20), Text = def.Name, Font = UI.FontBold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 24), Size = UDim2.new(0.68, 0, 0, 16), Text = statLine(def), TextSize = 12, TextColor3 = UI.Colors.Sand, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 41), Size = UDim2.new(0.68, 0, 0, 16), Text = def.Desc or "", TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		if owned then
			UI.make("TextLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0, 100, 0, 22), Text = "OWNED", Font = UI.FontBold, TextColor3 = UI.Colors.Good, Parent = row })
		else
			local ok = coins >= def.Price
			UI.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.new(0, 110, 0, 34),
				Text = def.Price .. " coins",
				TextSize = 14,
				BackgroundTransparency = ok and 0 or 0.55,
				Parent = row,
			}, function()
				C.Remotes.get("Village"):FireServer("Buy", id)
			end)
		end
	end
	-- rifle cartridges
	local A = C.Config.Ammo
	local hasRifle = (player:GetAttribute("Own_Rifle") or 0) > 0
	local ammo = player:GetAttribute("Ammo") or 0
	local row = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 50), BackgroundColor3 = Color3.fromRGB(30, 26, 22), BackgroundTransparency = 0.2, LayoutOrder = #C.Config.WeaponOrder + 1, Parent = list }, { UI.corner(8) })
	UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 4), Size = UDim2.new(0.6, 0, 0, 20), Text = "Rifle cartridges  x" .. A.Pack, Font = UI.FontBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
	UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 25), Size = UDim2.new(0.68, 0, 0, 16), Text = hasRifle and ("You carry " .. ammo .. " of " .. A.Max .. ". Big monsters and supply chests drop more.") or "For the Berdan Rifle. It comes with " .. A.Start .. ".", TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
	if hasRifle then
		local ok = coins >= A.PackPrice and ammo < A.Max
		UI.button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.new(0, 110, 0, 32),
			Text = A.PackPrice .. " coins",
			TextSize = 14,
			BackgroundTransparency = ok and 0 or 0.55,
			Parent = row,
		}, function()
			C.Remotes.get("Village"):FireServer("BuyAmmo")
		end)
	end
end

local function buildShop()
	local f = modal("Shop", 560)
	UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 28), Font = UI.FontDisplay, TextSize = 24, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "SMITH BATBAYAR'S WARES", LayoutOrder = 1, Parent = f })
	refs.shopCoins = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Font = UI.FontBold, TextSize = 14, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "", LayoutOrder = 2, Parent = f })
	refs.shopList = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Parent = f })
	UI.make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = refs.shopList })
	UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 30), Font = UI.Font, TextSize = 12, TextWrapped = true, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = "Weapons can be improved later at the forge in the fort. Coins come from quests, found places and kills. Number keys select a weapon.", LayoutOrder = 4, Parent = f })
	UI.button({ Size = UDim2.new(1, 0, 0, 34), Text = "CLOSE", BackgroundColor3 = Color3.fromRGB(60, 56, 70), LayoutOrder = 5, Parent = f }, function()
		shopOpen = false
		f.Visible = false
	end)
	refs.shop = f
end

---------------------------------------------------------------- notes found in places

local function showNote(id, title, lines, bestiaryKind)
	noteOpen = true
	refs.noteTitle.Text = title
	for _, c in ipairs(refs.noteLines:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	for i, line in ipairs(lines) do
		UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.FontJournal, TextSize = 17, TextWrapped = true, TextColor3 = UI.Colors.Ink, TextXAlignment = Enum.TextXAlignment.Left, Text = line, LayoutOrder = i, Parent = refs.noteLines })
	end
	if bestiaryKind then
		refs.noteNew.Text = "NEW: journal entry on the " .. Story.Bestiary[bestiaryKind].Name .. " (J)"
		refs.noteNew.Visible = true
	else
		refs.noteNew.Visible = false
	end
	refs.note.Visible = true
	sfx("ShelfSlide", 0.4, 1.3)
end

local function buildNote()
	local f = UI.make("Frame", {
		Name = "Note",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 520, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = UI.Colors.Paper,
		Visible = false,
		ZIndex = 22,
		Parent = C.gui,
	}, { UI.corner(6), UI.stroke(Color3.fromRGB(120, 90, 60), 3, 0.2) })
	UI.padding(22, 28).Parent = f
	UI.make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
	refs.noteTitle = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 30), Font = UI.FontDisplay, TextSize = 24, TextColor3 = UI.Colors.Ink, TextXAlignment = Enum.TextXAlignment.Left, Text = "", LayoutOrder = 1, Parent = f })
	refs.noteLines = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = f })
	UI.make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = refs.noteLines })
	refs.noteNew = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Font = UI.FontBold, TextSize = 14, TextColor3 = Color3.fromRGB(140, 40, 30), TextXAlignment = Enum.TextXAlignment.Left, Text = "", LayoutOrder = 3, Parent = f })
	UI.button({ Size = UDim2.new(0, 140, 0, 32), Text = "CLOSE", TextSize = 14, LayoutOrder = 4, Parent = f }, function()
		noteOpen = false
		f.Visible = false
	end)
	refs.note = f
end

---------------------------------------------------------------- journal (J)

local function refreshJournal()
	local list = refs.journalList
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local sites = split(C.State:GetAttribute("Discovered"))
	local beasts = split(C.State:GetAttribute("Bestiary"))
	local order = 0
	local function head(text)
		order = order + 1
		UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 26), Font = UI.FontBold, TextSize = 15, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = text, LayoutOrder = order, Parent = list })
	end
	local function entry(title, lines)
		order = order + 1
		local f = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.fromRGB(24, 22, 32), BackgroundTransparency = 0.2, LayoutOrder = order, Parent = list }, { UI.corner(8) })
		UI.padding(8, 12).Parent = f
		UI.make("UIListLayout", { Padding = UDim.new(0, 3), Parent = f })
		UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 20), Font = UI.FontBold, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, Text = title, Parent = f })
		for _, l in ipairs(lines) do
			UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.Font, TextSize = 13, TextWrapped = true, TextColor3 = UI.Colors.Info, TextXAlignment = Enum.TextXAlignment.Left, Text = l, Parent = f })
		end
	end
	-- the mystery: the question, the clues so far, and the case board once it is time to answer
	local clues = split(C.State:GetAttribute("Clues"))
	local solved = split(C.State:GetAttribute("CaseSolved"))
	local qi = C.State:GetAttribute("QuestIndex") or 0
	local caseQuest = Story.Quests[qi] and Story.Quests[qi].id == "case"
	local caseOver = false
	for i, q in ipairs(Story.Quests) do
		if q.id == "case" and qi > i then
			caseOver = true
		end
	end
	head("THE CASE: WHAT HAPPENED TO TOMOR?")
	local clueLines = {}
	local CASE_CLUES = { "felt", "knot", "spiral", "tracks", "cracked", "picks", "coin", "lid", "amulet", "journal" }
	for _, id in ipairs(CASE_CLUES) do
		if clues[id] then
			local c = Story.Clues[id]
			table.insert(clueLines, "•  " .. c.Title .. ": " .. c.Text)
		end
	end
	local total = #CASE_CLUES
	entry("Clues found  " .. #clueLines .. "/" .. total, #clueLines > 0 and clueLines or { "None yet. Talk to Dorj and search the abandoned places." })
	if caseQuest or caseOver then
		for i, c in ipairs(Story.Case) do
			order = order + 1
			local f = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Color3.fromRGB(40, 32, 24), BackgroundTransparency = 0.1, LayoutOrder = order, Parent = list }, { UI.corner(8) })
			UI.padding(8, 12).Parent = f
			UI.make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
			UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.FontBold, TextSize = 15, TextWrapped = true, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = i .. ".  " .. c.q, LayoutOrder = 0, Parent = f })
			if solved[tostring(i)] or caseOver then
				UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 20), Font = UI.FontBold, TextSize = 14, TextColor3 = UI.Colors.Good, TextXAlignment = Enum.TextXAlignment.Left, Text = "✓  " .. c.options[c.answer], LayoutOrder = 1, Parent = f })
			else
				for k, opt in ipairs(c.options) do
					UI.button({ Size = UDim2.new(1, 0, 0, 30), Text = opt, TextSize = 13, LayoutOrder = k, BackgroundColor3 = Color3.fromRGB(64, 54, 70), Parent = f }, function()
						C.Remotes.get("Village"):FireServer("Deduce", i, k)
					end)
				end
			end
		end
	end
	head("WHAT THE CARAVAN HAS LEARNED")
	local any = false
	for _, kind in ipairs({ "Worm", "Stalker", "Brute", "Screecher", "Ravager", "Mangas" }) do
		if beasts[kind] or (kind == "Mangas" and C.State:GetAttribute("BossName")) then
			any = true
			entry(Story.Bestiary[kind].Name, Story.Bestiary[kind].Lines)
		end
	end
	if not any then
		entry("Nothing yet", { "Search the abandoned places around the village. Talk to the people who stayed." })
	end
	head("PLACES FOUND")
	local anyPlace = false
	for _, id in ipairs({ "ger", "well", "wreck", "cairn" }) do
		if sites[id] then
			anyPlace = true
			entry(Story.Sites[id].Title, Story.Sites[id].Lines)
		end
	end
	if not anyPlace then
		entry("None yet", { "There are four places within a few minutes of the village that people stopped going to." })
	end
end

local function buildJournal()
	local f = modal("Journal", 600)
	UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 28), Font = UI.FontDisplay, TextSize = 24, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "JOURNAL", LayoutOrder = 1, Parent = f })
	local scroll = UI.make("ScrollingFrame", { Size = UDim2.new(1, 0, 0, 380), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(0, 0, 0, 0), LayoutOrder = 2, Parent = f })
	refs.journalList = scroll
	UI.make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	UI.button({ Size = UDim2.new(1, 0, 0, 34), Text = "CLOSE  [J]", BackgroundColor3 = Color3.fromRGB(60, 56, 70), LayoutOrder = 3, Parent = f }, function()
		journalOpen = false
		f.Visible = false
	end)
	refs.journal = f
end

local function toggleJournal()
	journalOpen = not journalOpen
	if journalOpen then
		refreshJournal()
	end
	refs.journal.Visible = journalOpen
end

---------------------------------------------------------------- banners

local function banner(top, bottom, color)
	-- never on top of the story cards: wait until they are done
	if C.cardsActive then
		task.spawn(function()
			while C.cardsActive do
				task.wait(0.3)
			end
			task.wait(0.8)
			banner(top, bottom, color)
		end)
		return
	end
	refs.bTop.Text = top
	refs.bBottom.Text = bottom or ""
	refs.bTop.TextColor3 = color or UI.Colors.Gold
	refs.banner.Visible = true
	refs.banner.Position = UDim2.new(0.5, 0, 0, 120)
	UI.fadeTree(refs.banner, 1, 0)
	UI.fadeTree(refs.banner, 0, 0.4)
	UI.tween(refs.banner, 0.5, { Position = UDim2.new(0.5, 0, 0, 150) }, Enum.EasingStyle.Back)
	refs.bStamp = (refs.bStamp or 0) + 1
	local mine = refs.bStamp
	task.delay(5.5, function()
		if refs.bStamp == mine then
			UI.fadeTree(refs.banner, 1, 0.6)
		end
	end)
end

local function buildBanner()
	local f = UI.panel({ Name = "QuestBanner", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150), Size = UDim2.new(0, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.XY, Visible = false, ZIndex = 18, Parent = C.gui })
	UI.padding(12, 24).Parent = f
	UI.make("UIListLayout", { Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = f })
	refs.bTop = UI.make("TextLabel", { Size = UDim2.new(0, 0, 0, 26), AutomaticSize = Enum.AutomaticSize.X, Font = UI.FontDisplay, TextSize = 22, TextColor3 = UI.Colors.Gold, Text = "", Parent = f })
	refs.bBottom = UI.make("TextLabel", { Size = UDim2.new(0, 520, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = UI.FontSemi, TextSize = 14, TextWrapped = true, TextColor3 = UI.Colors.Text, Text = "", Parent = f })
	refs.banner = f
end

---------------------------------------------------------------- init

function QuestUI.init(ctx)
	C = ctx
	UI = ctx.UI
	Story = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Story"))
	buildStrip()
	buildTracker()
	buildDialogue()
	buildShop()
	buildNote()
	buildJournal()
	buildBanner()

	C.uiBlockers = C.uiBlockers or {}
	C.uiBlockers.village = function()
		return dialogue.open or shopOpen or noteOpen or journalOpen
	end

	C.Remotes.get("Village").OnClientEvent:Connect(function(kind, a, b, c, d, e)
		if kind == "Msg" then
			if C.Panels then
				C.Panels.notify(a, b and nil or "warn")
			end
		elseif kind == "Talk" then
			startDialogue(a, b, c, d, e)
		elseif kind == "Deduced" then
			sfx("ClockChime", 0.45, 1.4)
			if journalOpen then
				refreshJournal()
			end
		elseif kind == "Wrong" then
			-- b = the option, c = a hint toward the clues that answer it
			if C.Panels then
				C.Panels.notify("That doesn't fit what you found. " .. tostring(c), "warn")
			end
			if C.shakeCamera then
				C.shakeCamera(0.25, 0.25)
			end
		elseif kind == "Discovery" then
			showNote(a, b, c, d)
		elseif kind == "Bought" then
			QuestUI.refreshShop()
			sfx("DoorSlam", 0.3, 1.8)
		end
	end)

	C.Remotes.get("Story").OnClientEvent:Connect(function(kind, a, b, c)
		if kind == "QuestDone" then
			local parts = {}
			if b and b.Coins then
				table.insert(parts, "+" .. b.Coins .. " coins each")
			end
			for _, res in ipairs(C.Config.Econ.Resources) do
				if b and b[res] then
					table.insert(parts, "+" .. b[res] .. " " .. string.lower(C.Config.Econ.Names[res]))
				end
			end
			banner("TASK COMPLETE: " .. string.upper(a), table.concat(parts, "   "), UI.Colors.Good)
			sfx("ClockChime", 0.5, 1.2)
		elseif kind == "QuestNew" then
			task.delay(2.5, function()
				if inVillage() then
					banner("NEW TASK: " .. string.upper(a), b, UI.Colors.Gold)
				end
			end)
		elseif kind == "Coins" then
			if C.Panels then
				C.Panels.notify("+" .. a .. " coins  (" .. (b or "") .. ")", "good")
			end
		elseif kind == "Clue" then
			-- a = id, b = title, c = text
			banner("NEW CLUE: " .. string.upper(b), c .. "   (J to review)", Color3.fromRGB(255, 214, 150))
			sfx("ShelfSlide", 0.45, 1.5)
			if journalOpen then
				refreshJournal()
			end
		end
	end)

	for _, res in ipairs(C.Config.Econ.Resources) do
		player:GetAttributeChangedSignal("Pack_" .. res):Connect(function() end)
	end
	player:GetAttributeChangedSignal("Coins"):Connect(function()
		if shopOpen then
			QuestUI.refreshShop()
		end
	end)
	C.State:GetAttributeChangedSignal("Discovered"):Connect(function()
		if journalOpen then
			refreshJournal()
		end
	end)
	C.State:GetAttributeChangedSignal("CaseSolved"):Connect(function()
		if journalOpen then
			refreshJournal()
		end
	end)
	C.State:GetAttributeChangedSignal("Bestiary"):Connect(function()
		if journalOpen then
			refreshJournal()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.J then
			toggleJournal()
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space then
			if dialogue.open then
				nextLine()
			end
		elseif input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.X then
			if dialogue.open then
				closeDialogue()
			end
			if shopOpen then
				shopOpen = false
				refs.shop.Visible = false
			end
			if noteOpen then
				noteOpen = false
				refs.note.Visible = false
			end
			if journalOpen then
				journalOpen = false
				refs.journal.Visible = false
			end
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc = acc + dt
		if acc < 0.2 then
			return
		end
		acc = 0
		updateStrip()
		updateTracker()
		local targets = C.State:GetAttribute("QuestTargets") or ""
		if targets ~= lastTargets or (#markers == 0 and targets ~= "") then
			lastTargets = targets
			rebuildMarkers()
		end
		updateMarkers()
		updateResourceMarkers()
		-- walking away closes conversations and shops
		local hrp = C.Util.hrp(player)
		if hrp and (dialogue.open or shopOpen) then
			local folder = Workspace:FindFirstChild("Village")
			local blacksmith = folder and folder:FindFirstChild("NPC_Blacksmith")
			if shopOpen and blacksmith and (blacksmith:GetPivot().Position - hrp.Position).Magnitude > 28 then
				shopOpen = false
				refs.shop.Visible = false
			end
		end
	end)
end

return QuestUI
