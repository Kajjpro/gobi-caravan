-- The fort on this client: pick a structure by looking at it, see a translucent preview of what you would
-- get (the next tier), costs, health, and build / upgrade (Q) or repair (R). Also: impact effects when
-- walls are hit or break, crossbow turret animation and bolts, and the armory (weapon upgrades).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local BaseUI = {}

local C, UI, Fort
local player = Players.LocalPlayer
local refs = {}

local fortRoot, slotsFolder, origin
local target -- the slot model being looked at
local ghost, ghostKey, ghostHighlight
local ghostCache = {}
local fxFolder
local armoryOpen = false

local RADIUS = {
	Wall = 6, Door = 6, Floor2 = 16, Roof = 12, Platform = 5.5, Turret = 4, Barricade = 4, Hearth = 4.5, Storage = 4.5, Armory = 5,
}
local BIG = { Floor2 = true, Roof = true }

---------------------------------------------------------------- helpers

local function sfx(key, volume, pitch, pos)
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

local function flatName(model)
	local id = model:GetAttribute("Id")
	local kind = model:GetAttribute("Kind")
	if kind == "Wall" then
		local dir = ({ N = "North", S = "South", E = "East", W = "West" })[id:sub(1, 1)] or ""
		return dir .. " wall " .. id:sub(2)
	elseif kind == "Door" then
		return "Main gate"
	end
	return model:GetAttribute("Label") or id
end

local function stock(res)
	return C.State:GetAttribute("Stock_" .. res) or 0
end

local function canPay(cost)
	for res, n in pairs(cost) do
		if stock(res) < n then
			return false
		end
	end
	return true
end

local function slotModel(id)
	return slotsFolder and slotsFolder:FindFirstChild(id)
end

-- What Q does on this slot (mirrors the server's plan; the server decides for real)
local function plan(model)
	local kind = model:GetAttribute("Kind")
	local tier = model:GetAttribute("Tier") or 0
	local maxTier = model:GetAttribute("MaxTier") or 0
	local broken = model:GetAttribute("Broken")
	local def = C.Config.Base.Defs[kind]
	if broken and tier >= 1 then
		return "rebuild", tier, def.Tiers[tier].Cost or {}
	end
	if tier >= maxTier then
		return nil, "Fully upgraded."
	end
	local id = model:GetAttribute("Id")
	local slot = Fort.byId[id]
	local reqId = slot.requires or (def.Requires == "Floor2" and "F2") or nil
	if reqId then
		local r = slotModel(reqId)
		if not r or (r:GetAttribute("Tier") or 0) < 1 or r:GetAttribute("Broken") then
			local rdef = C.Config.Base.Defs[Fort.byId[reqId].kind]
			return nil, "Needs " .. string.lower(rdef.Name) .. " first."
		end
	end
	return tier == 0 and "build" or "upgrade", tier + 1, def.Tiers[tier + 1].Cost or {}
end

local function repairCost(model)
	local kind = model:GetAttribute("Kind")
	local tier = model:GetAttribute("Tier") or 0
	local hp, maxHp = model:GetAttribute("Hp") or 0, model:GetAttribute("MaxHp") or 1
	if model:GetAttribute("Broken") or tier < 1 or hp >= maxHp - 0.5 then
		return nil
	end
	local tdef = C.Config.Base.Defs[kind].Tiers[tier]
	if not tdef.Cost then
		return nil
	end
	local out = {}
	for res, n in pairs(tdef.Cost) do
		out[res] = math.max(1, math.ceil(n * C.Config.Base.RepairShare * (1 - hp / maxHp) * (C.State:GetAttribute("RepairMult") or 1)))
	end
	return out
end

local function costString(cost)
	local parts = {}
	for _, res in ipairs(C.Config.Econ.Resources) do
		if cost[res] and cost[res] > 0 then
			table.insert(parts, cost[res] .. " " .. string.lower(C.Config.Econ.Names[res]))
		end
	end
	return #parts > 0 and table.concat(parts, "  ·  ") or "free"
end

---------------------------------------------------------------- effects

local function fx()
	if not fxFolder or not fxFolder.Parent then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "FortFX"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

local function chips(pos, n, color, speed, material)
	for _ = 1, n do
		local p = Instance.new("Part")
		p.Size = Vector3.new(0.3 + math.random() * 0.5, 0.3 + math.random() * 0.4, 0.3 + math.random() * 0.5)
		p.Color = color
		p.Material = material or Enum.Material.Wood
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		p.Parent = fx()
		p.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * speed, math.random() * speed * 0.8 + 3, (math.random() - 0.5) * speed)
		p.AssemblyAngularVelocity = Vector3.new(math.random() * 10, math.random() * 10, math.random() * 10)
		Debris:AddItem(p, 1.6)
	end
end

local function dust(pos, count, size, color)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = pos
	p.Parent = fx()
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color or Color3.fromRGB(186, 164, 128))
	e.LightEmission = 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size or 3), NumberSequenceKeypoint.new(1, (size or 3) * 2.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Speed = NumberRange.new(4, 11)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Drag = 3
	e.Parent = p
	e:Emit(count or 12)
	Debris:AddItem(p, 2)
end

local function spark(pos, count)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Position = pos
	p.Parent = fx()
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(Color3.fromRGB(255, 214, 120), Color3.fromRGB(255, 120, 40))
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.3, 0.7)
	e.Speed = NumberRange.new(10, 24)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -30, 0)
	e.Rate = 0
	e.Parent = p
	e:Emit(count or 14)
	Debris:AddItem(p, 1.2)
end

local function marker(pos, text, color, life)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = pos + Vector3.new(0, 7, 0)
	p.Parent = fx()
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.new(0, 60, 0, 60)
	g.AlwaysOnTop = true
	g.MaxDistance = 220
	g.Parent = p
	local l = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		Text = text,
		Font = UI.FontHeavy,
		TextSize = 44,
		TextColor3 = color or UI.Colors.Danger,
		Parent = g,
	})
	UI.textShadow(l, 0.2)
	TweenService:Create(l, TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { TextTransparency = 0.5 }):Play()
	Debris:AddItem(p, life or 6)
end

local WOODC, STONEC = Color3.fromRGB(122, 86, 52), Color3.fromRGB(132, 126, 114)

local function onHit(id, pos, amount, kind)
	local m = slotModel(id)
	local tier = m and m:GetAttribute("Tier") or 1
	local stone = kind == "Wall" and tier >= 2
	chips(pos, stone and 4 or 5, stone and STONEC or WOODC, 14, stone and Enum.Material.Slate or Enum.Material.Wood)
	dust(pos, 4, 2.2)
	if kind == "Door" or (kind == "Wall" and tier >= 3) then
		spark(pos, 6)
	end
	local cam = Workspace.CurrentCamera
	local d = (cam.CFrame.Position - pos).Magnitude
	if d < 60 and C.shakeCamera then
		C.shakeCamera(0.25 * (1 - d / 60), 0.18)
	end
end

local function onBreak(id, pos, kind)
	chips(pos, 22, kind == "Door" and WOODC or (STONEC:Lerp(WOODC, 0.4)), 34)
	chips(pos, 8, STONEC, 28, Enum.Material.Slate)
	dust(pos, 40, 6)
	dust(pos + Vector3.new(0, 3, 0), 24, 8, Color3.fromRGB(150, 138, 120))
	sfx("DoorSlam", 0.9, 0.7)
	local d = (Workspace.CurrentCamera.CFrame.Position - pos).Magnitude
	if C.shakeCamera and d < 140 then
		C.shakeCamera(1.1 * math.max(0.25, 1 - d / 140), 0.7)
	end
	marker(pos, "!", UI.Colors.Danger, 8)
end

local function onBuilt(id, pos, tier, action)
	local m = slotModel(id)
	dust(pos, 14, 3.2)
	spark(pos, 10)
	chips(pos, 6, WOODC, 12)
	sfx("Hammer", 0.6, 1)
	local d = (Workspace.CurrentCamera.CFrame.Position - pos).Magnitude
	if C.shakeCamera and d < 40 then
		C.shakeCamera(0.2, 0.2)
	end
end

local function onBolt(id, from, to, fire)
	local m = slotModel(id)
	local head = m and m:FindFirstChild("Visual") and m.Visual:FindFirstChild("Head")
	if head and head.PrimaryPart then
		local pivot = head:GetPivot().Position
		local goal = CFrame.lookAt(pivot, Vector3.new(to.X, pivot.Y + (to.Y - pivot.Y) * 0.3, to.Z))
		local cv = Instance.new("CFrameValue")
		cv.Value = head:GetPivot()
		local conn = cv.Changed:Connect(function(v)
			if head.Parent then
				head:PivotTo(v)
			end
		end)
		local tw = TweenService:Create(cv, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Value = goal })
		tw.Completed:Connect(function()
			conn:Disconnect()
			cv:Destroy()
		end)
		tw:Play()
	end
	local len = (to - from).Magnitude
	local bolt = Instance.new("Part")
	bolt.Anchored = true
	bolt.CanCollide = false
	bolt.CanQuery = false
	bolt.Material = Enum.Material.Neon
	bolt.Color = fire and Color3.fromRGB(255, 140, 50) or Color3.fromRGB(230, 220, 190)
	bolt.Size = Vector3.new(0.18, 0.18, fire and 3.6 or 2.6)
	bolt.CFrame = CFrame.lookAt(from, to)
	bolt.Parent = fx()
	if fire then
		local f = Instance.new("Fire")
		f.Size = 3
		f.Parent = bolt
	end
	local tw = TweenService:Create(bolt, TweenInfo.new(math.max(0.05, len / 150), Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + (to - from)) })
	tw:Play()
	tw.Completed:Connect(function()
		bolt:Destroy()
		spark(to, 5)
	end)
	sfx("Bow", 0.4, 0.9)
end

---------------------------------------------------------------- alert banner

local alertStamp = 0
local function showAlert(text)
	if not refs.alert then
		return
	end
	refs.alertText.Text = text
	refs.alert.Visible = true
	refs.alert.Position = UDim2.new(0.5, 0, 0, 40)
	UI.fadeTree(refs.alert, 0, 0.1)
	UI.tween(refs.alert, 0.35, { Position = UDim2.new(0.5, 0, 0, 74) }, Enum.EasingStyle.Back)
	sfx("Screech", 0.2, 1.6)
	alertStamp = alertStamp + 1
	local mine = alertStamp
	task.delay(4.2, function()
		if mine == alertStamp then
			UI.fadeTree(refs.alert, 1, 0.5)
		end
	end)
end

---------------------------------------------------------------- targeting

local function findTarget()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp or not slotsFolder then
		return nil
	end
	local cam = Workspace.CurrentCamera
	local o, d = cam.CFrame.Position, cam.CFrame.LookVector
	local best, bestScore
	for _, m in ipairs(slotsFolder:GetChildren()) do
		local a = m:FindFirstChild("Anchor")
		if a then
			local kind = m:GetAttribute("Kind")
			local p = a.Position
			if (p - hrp.Position).Magnitude <= 38 then
				local v = p - o
				local t = v:Dot(d)
				if t > 1 then
					local perp = (v - d * t).Magnitude
					local radius = RADIUS[kind] or 5
					if kind == "Wall" or kind == "Door" then
						radius = math.max(radius, (m:GetAttribute("Width") or 8) * 0.55)
					end
					local score = perp / radius + (BIG[kind] and 0.35 or 0) + t * 0.002
					if perp <= radius and (not bestScore or score < bestScore) then
						best, bestScore = m, score
					end
				end
			end
		end
	end
	return best
end

local function clearGhost()
	if ghost then
		ghost.Parent = nil
	end
	ghostKey = nil
end

local function showGhost(model, tier)
	local id = model:GetAttribute("Id")
	local key = id .. ":" .. tier
	if ghostKey == key and ghost and ghost.Parent then
		return
	end
	clearGhost()
	local g = ghostCache[key]
	if not g then
		local count = 0
		for _ in pairs(ghostCache) do
			count = count + 1
		end
		if count > 14 then
			for k, v in pairs(ghostCache) do
				v:Destroy()
				ghostCache[k] = nil
			end
		end
		local ok, built = pcall(Fort.build, Fort.byId[id], tier, origin, { preview = true })
		if not ok then
			return
		end
		g = built
		ghostCache[key] = g
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 0.78
		hl.OutlineTransparency = 0.25
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = g
		g:SetAttribute("HL", true)
	end
	ghost = g
	ghostKey = key
	ghost.Parent = fx()
end

local function setGhostColor(good)
	if ghost then
		local hl = ghost:FindFirstChildOfClass("Highlight")
		if hl then
			local c = good and UI.Colors.Good or UI.Colors.Danger
			hl.FillColor = c
			hl.OutlineColor = c
		end
	end
end

---------------------------------------------------------------- the info panel

local function costRow(parent, cost)
	for _, c in ipairs(parent:GetChildren()) do
		if c:IsA("TextLabel") and c.Name == "Chip" then
			c:Destroy()
		end
	end
	local any = false
	for _, res in ipairs(C.Config.Econ.Resources) do
		local n = cost[res]
		if n and n > 0 then
			any = true
			local ok = stock(res) >= n
			UI.make("TextLabel", {
				Name = "Chip",
				Size = UDim2.new(0, 0, 0, 20),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundColor3 = ok and Color3.fromRGB(34, 54, 40) or Color3.fromRGB(70, 28, 26),
				BackgroundTransparency = 0.1,
				Text = " " .. n .. " " .. C.Config.Econ.Names[res] .. " ",
				Font = UI.FontBold,
				TextSize = 13,
				TextColor3 = ok and UI.Colors.Good or UI.Colors.Danger,
				Parent = parent,
			}, { UI.corner(5) })
		end
	end
	if not any then
		UI.make("TextLabel", { Name = "Chip", Size = UDim2.new(0, 40, 0, 20), Text = "free", TextSize = 13, TextColor3 = UI.Colors.Good, Parent = parent })
	end
end

local function buildPanel()
	local p = UI.panel({
		Name = "FortPanel",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.new(0, 250, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Parent = C.gui,
	})
	UI.padding(12, 14).Parent = p
	UI.make("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = p })
	refs.pTitle = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 14), Text = "", Font = UI.FontBold, TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Parent = p })
	refs.pName = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 24), Text = "", Font = UI.FontDisplay, TextSize = 20, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2, Parent = p })
	-- tier pips
	refs.pips = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 8), BackgroundTransparency = 1, LayoutOrder = 3, Parent = p })
	UI.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), Parent = refs.pips })
	-- health
	refs.hpBack = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 12), BackgroundColor3 = Color3.fromRGB(20, 18, 24), LayoutOrder = 4, Parent = p }, { UI.corner(6) })
	refs.hpFill = UI.make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = UI.Colors.Good, Parent = refs.hpBack }, { UI.corner(6) })
	refs.hpText = UI.make("TextLabel", { Size = UDim2.new(1, 0, 1, 0), Text = "", Font = UI.FontBold, TextSize = 10, TextColor3 = Color3.new(1, 1, 1), Parent = refs.hpBack })
	-- Q row
	refs.qRow = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 5, Parent = p })
	UI.make("UIListLayout", { Padding = UDim.new(0, 4), Parent = refs.qRow })
	refs.qHead = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 22), Text = "", Font = UI.FontBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Parent = refs.qRow })
	refs.qCost = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Parent = refs.qRow })
	UI.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), Parent = refs.qCost })
	refs.qBtn = UI.button({ Size = UDim2.new(1, 0, 0, 30), Text = "BUILD  [Q]", TextSize = 14, Parent = refs.qRow }, function()
		BaseUI.press("Build")
	end)
	-- R row
	refs.rRow = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 6, Parent = p })
	UI.make("UIListLayout", { Padding = UDim.new(0, 4), Parent = refs.rRow })
	refs.rHead = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 20), Text = "", Font = UI.FontBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Parent = refs.rRow })
	refs.rCost = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Parent = refs.rRow })
	UI.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), Parent = refs.rCost })
	refs.rBtn = UI.button({ Size = UDim2.new(1, 0, 0, 28), Text = "REPAIR  [R]", TextSize = 14, BackgroundColor3 = Color3.fromRGB(46, 84, 62), Parent = refs.rRow }, function()
		BaseUI.press("Repair")
	end)
	refs.pNote = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = "", TextWrapped = true, TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 7, Parent = p })
	-- the stockpile is already on the resource chip at the bottom right
	refs.pStock = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 16), Text = "", Font = UI.FontBold, TextSize = 12, TextColor3 = UI.Colors.Sand, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 8, Visible = false, Parent = p })
	refs.panel = p
end

local DESCRIBE = {
	Wall = "Monsters go for the weakest wall. Stone and iron hold the Brutes longer.",
	Door = "The gate is the way in. Keep it shut during a round (E).",
	Floor2 = "Unlocks the second floor, the stairs, the platforms and the roof.",
	Roof = "A roof deck with room for two crossbows and a view of every side.",
	Platform = "A raised shooting position. Stand here and shoot over the wall.",
	Turret = "Shoots on its own at the nearest monster. Targets Screechers first.",
	Barricade = "Spikes outside the wall slow and hurt anything that walks through.",
	Hearth = "Heals everyone nearby and keeps the cold away. Downed players are revived here.",
	Storage = "More room for the shared stockpile.",
	Armory = "Improve your weapons. Higher forge tiers unlock higher weapon tiers.",
}

local function refreshPanel()
	local m = target
	if not m or not m.Parent then
		refs.panel.Visible = false
		clearGhost()
		return
	end
	refs.panel.Visible = true
	local kind = m:GetAttribute("Kind")
	local tier = m:GetAttribute("Tier") or 0
	local maxTier = m:GetAttribute("MaxTier") or 0
	local broken = m:GetAttribute("Broken")
	refs.pTitle.Text = string.upper(flatName(m))
	refs.pName.Text = m:GetAttribute("TierName") or ""
	-- pips
	for _, c in ipairs(refs.pips:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i = 1, maxTier do
		UI.make("Frame", { Size = UDim2.new(0, 28, 1, 0), BackgroundColor3 = i <= tier and UI.Colors.Gold or Color3.fromRGB(50, 46, 56), BackgroundTransparency = (i <= tier and not broken) and 0 or 0.3, Parent = refs.pips }, { UI.corner(3) })
	end
	local hasHp = (kind == "Wall" or kind == "Door" or kind == "Turret" or kind == "Barricade") and tier >= 1
	refs.hpBack.Visible = hasHp
	if hasHp then
		local hp, maxHp = m:GetAttribute("Hp") or 0, m:GetAttribute("MaxHp") or 1
		local f = math.clamp(hp / maxHp, 0, 1)
		refs.hpFill.Size = UDim2.new(f, 0, 1, 0)
		refs.hpFill.BackgroundColor3 = f > 0.6 and UI.Colors.Good or (f > 0.3 and UI.Colors.Warn or UI.Colors.Danger)
		refs.hpText.Text = broken and "BROKEN" or (math.floor(hp) .. " / " .. math.floor(maxHp))
	end
	-- Q
	local action, newTier, cost = plan(m)
	if action then
		local def = C.Config.Base.Defs[kind]
		local verb = ({ build = "Build", upgrade = "Upgrade to", rebuild = "Rebuild" })[action]
		refs.qHead.Text = verb .. ": " .. def.Tiers[newTier].Name
		refs.qHead.TextColor3 = UI.Colors.Text
		costRow(refs.qCost, cost)
		refs.qCost.Visible = true
		refs.qBtn.Visible = true
		local ok = canPay(cost)
		refs.qBtn.Text = string.upper(verb == "Upgrade to" and "Upgrade" or verb) .. "  [Q]"
		refs.qBtn.BackgroundTransparency = ok and 0 or 0.55
		showGhost(m, newTier)
		setGhostColor(ok)
		if action == "rebuild" then
			clearGhost()
		end
	else
		refs.qHead.Text = newTier or ""
		refs.qHead.TextColor3 = UI.Colors.Muted
		refs.qCost.Visible = false
		refs.qBtn.Visible = false
		clearGhost()
	end
	-- R
	local rc = repairCost(m)
	refs.rRow.Visible = rc ~= nil
	if rc then
		refs.rHead.Text = "Repair"
		costRow(refs.rCost, rc)
		refs.rBtn.BackgroundTransparency = canPay(rc) and 0 or 0.55
	end
	refs.pNote.Text = DESCRIBE[kind] or ""
	refs.pStock.Text = string.format("STOCKPILE   wood %d   iron %d   felt %d", stock("Wood"), stock("Iron"), stock("Felt"))
end

function BaseUI.press(what)
	if not target or not target.Parent then
		return
	end
	local id = target:GetAttribute("Id")
	C.Remotes.get("Base"):FireServer(what, id)
end

---------------------------------------------------------------- armory

local function closeArmory()
	armoryOpen = false
	if refs.armory then
		refs.armory.Visible = false
	end
end

local function fillArmory(maxTier)
	local list = refs.armoryList
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local coins = player:GetAttribute("Coins") or 0
	refs.armoryInfo.Text = string.format("Coins  %d     Iron in the stockpile  %d     Forge allows tier %d", coins, stock("Iron"), maxTier)
	for i, id in ipairs(C.Config.WeaponOrder) do
		local def = C.Config.Weapons[id]
		local tier = player:GetAttribute("Own_" .. id) or 0
		local row = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Color3.fromRGB(24, 22, 32), BackgroundTransparency = 0.2, LayoutOrder = i, Parent = list }, { UI.corner(8) })
		UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 4), Size = UDim2.new(0.5, 0, 0, 20), Text = def.Name, Font = UI.FontBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		local sub
		if tier == 0 then
			sub = "Not owned (buy it from the blacksmith in the village)"
		else
			sub = "Tier " .. tier .. " of " .. #C.Config.WeaponTierMult
		end
		UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 24), Size = UDim2.new(0.6, 0, 0, 16), Text = sub, TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		if tier >= 1 and tier < #C.Config.WeaponTierMult then
			local cost = C.Config.WeaponUpgrade[tier + 1]
			local locked = tier + 1 > maxTier
			local affordable = coins >= (cost.Coins or 0) and stock("Iron") >= (cost.Iron or 0)
			local b = UI.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.new(0, 150, 0, 32),
				Text = locked and "forge too weak" or (cost.Coins .. " coins + " .. cost.Iron .. " iron"),
				TextSize = 13,
				BackgroundTransparency = (affordable and not locked) and 0 or 0.55,
				Parent = row,
			}, function()
				C.Remotes.get("Base"):FireServer("Armory", id)
			end)
		elseif tier >= #C.Config.WeaponTierMult then
			UI.make("TextLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.new(0, 120, 0, 20), Text = "best tier", TextColor3 = UI.Colors.Gold, Font = UI.FontBold, Parent = row })
		end
	end
	-- cartridges for the rifle
	if (player:GetAttribute("Own_Rifle") or 0) > 0 then
		local A = C.Config.Ammo
		local ammo = player:GetAttribute("Ammo") or 0
		local row = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Color3.fromRGB(30, 26, 22), BackgroundTransparency = 0.2, LayoutOrder = #C.Config.WeaponOrder + 1, Parent = list }, { UI.corner(8) })
		UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 4), Size = UDim2.new(0.6, 0, 0, 20), Text = "Rifle cartridges  x" .. A.Pack, Font = UI.FontBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		UI.make("TextLabel", { Position = UDim2.new(0, 12, 0, 24), Size = UDim2.new(0.6, 0, 0, 16), Text = "In your pouch: " .. ammo .. " / " .. A.Max, TextSize = 12, TextColor3 = UI.Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		local ok = coins >= A.PackPrice and ammo < A.Max
		UI.button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.new(0, 150, 0, 32),
			Text = A.PackPrice .. " coins",
			TextSize = 13,
			BackgroundTransparency = ok and 0 or 0.55,
			Parent = row,
		}, function()
			C.Remotes.get("Base"):FireServer("ArmoryAmmo")
		end)
	end
end

local function buildArmory()
	local f = UI.panel({
		Name = "Armory",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 520, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 20,
		Parent = C.gui,
	})
	UI.padding(16, 18).Parent = f
	UI.make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = f })
	UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 30), Text = "THE FORGE", Font = UI.FontDisplay, TextSize = 24, TextColor3 = UI.Colors.Gold, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Parent = f })
	refs.armoryInfo = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Text = "", TextSize = 13, TextColor3 = UI.Colors.Sand, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2, Parent = f })
	refs.armoryList = UI.make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Parent = f })
	UI.make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = refs.armoryList })
	UI.button({ Size = UDim2.new(1, 0, 0, 34), Text = "CLOSE", LayoutOrder = 4, BackgroundColor3 = Color3.fromRGB(60, 56, 70), Parent = f }, closeArmory)
	refs.armory = f
end

---------------------------------------------------------------- init

function BaseUI.init(ctx)
	C = ctx
	UI = ctx.UI
	Fort = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Fort"))

	buildPanel()
	buildArmory()
	refs.alert = UI.panel({
		Name = "FortAlert",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.new(0, 0, 0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(70, 16, 14),
		Visible = false,
		Parent = C.gui,
	})
	UI.padding(0, 22).Parent = refs.alert
	refs.alertText = UI.make("TextLabel", { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = "", Font = UI.FontHeavy, TextSize = 20, TextColor3 = Color3.fromRGB(255, 210, 190), Parent = refs.alert })
	UI.textShadow(refs.alertText, 0.3)

	C.uiBlockers = C.uiBlockers or {}
	C.uiBlockers.armory = function()
		return armoryOpen
	end

	C.Remotes.get("Base").OnClientEvent:Connect(function(kind, a, b, c, d)
		if kind == "Msg" then
			if C.Panels then
				C.Panels.notify(a, b and nil or "warn")
			end
			if not b then
				sfx("UIHover", 0.4, 0.8)
			end
		elseif kind == "Hit" then
			onHit(a, b, c, d)
		elseif kind == "Break" then
			onBreak(a, b, c)
		elseif kind == "Built" then
			onBuilt(a, b, c, d)
		elseif kind == "Repaired" then
			spark(b, 8)
			sfx("Hammer", 0.5, 1.2)
		elseif kind == "Alert" then
			showAlert(a)
			if c then
				marker(c, "!", UI.Colors.Warn, 5)
			end
		elseif kind == "Bolt" then
			onBolt(a, b, c, d)
		elseif kind == "Spike" then
			chips(a, 2, WOODC, 6)
		elseif kind == "OpenArmory" then
			armoryOpen = true
			refs.armory.Visible = true
			fillArmory(a or 1)
			refs.armoryMax = a
		end
	end)

	player:GetAttributeChangedSignal("Coins"):Connect(function()
		if armoryOpen then
			fillArmory(refs.armoryMax or 1)
		end
	end)
	for _, res in ipairs(C.Config.Econ.Resources) do
		C.State:GetAttributeChangedSignal("Stock_" .. res):Connect(function()
			if armoryOpen then
				fillArmory(refs.armoryMax or 1)
			end
		end)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			BaseUI.press("Build")
		elseif input.KeyCode == Enum.KeyCode.R then
			BaseUI.press("Repair")
		elseif input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.X then
			closeArmory()
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc = acc + dt
		if acc < 0.1 then
			return
		end
		acc = 0
		local voting = (C.State:GetAttribute("PerkA") or "") ~= ""
		if not C.State:GetAttribute("FortOpen") or voting or C.cardsActive then
			if refs.panel.Visible then
				refs.panel.Visible = false
				clearGhost()
			end
			fortRoot, slotsFolder, target = nil, nil, nil
			return
		end
		if not fortRoot or not fortRoot.Parent then
			fortRoot = Workspace:FindFirstChild("Fort")
			slotsFolder = fortRoot and fortRoot:FindFirstChild("Slots")
			origin = fortRoot and fortRoot:GetAttribute("Origin")
			if not slotsFolder or not origin then
				fortRoot = nil
				return
			end
		end
		if armoryOpen then
			local hrp = C.Util.hrp(player)
			local e = slotModel("AR")
			if hrp and e and e:FindFirstChild("Anchor") and (hrp.Position - e.Anchor.Position).Magnitude > 24 then
				closeArmory()
			end
			target = nil
			refreshPanel()
			return
		end
		target = findTarget()
		refreshPanel()
	end)
end

return BaseUI
