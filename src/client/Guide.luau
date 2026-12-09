-- Guide: always tells the player what to do next.
--  * Objectives checklist (left side): every step of the current night,
--    done steps struck through, the current step highlighted with a
--    "how to do it" line, upcoming steps dimmed.
--  * Banners: "NEW OBJECTIVE" when the next step starts, "OBJECTIVE COMPLETE"
--    when one finishes.
--  * Waypoint: an on-screen marker on the current target (fire pit, ger site,
--    shagai mat, camp...) with distance; it sticks to the screen edge with an
--    arrow when the target is behind you.
-- Travel keeps the Navigator role: only the Navigator gets a marker on the
-- camp, everyone else gets a marker on the Navigator.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")

local Guide = {}

local C, UI
local player = Players.LocalPlayer
local refs = {}
local steps = {}
local currentStep
local lastCurrentId
local lastSignature = ""
local lastNight = 0
local lastUrgent = -100
local lastSafe = -100

local ROMAN = { "I", "II", "III" }

local function spaced(s)
	return s
end

---------------------------------------------------------------- world queries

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

local function navigator()
	for _, p in ipairs(Players:GetPlayers()) do
		if C.Util.hasRole(p, "Navigator") and not p:GetAttribute("Dead") then
			return p
		end
	end
	return nil
end

-- Worm state as the client can see it: "Off", "Wander", "Hunt", "Telegraph", "Cooldown"
local function wormInfo()
	local wm = Workspace:FindFirstChild("WormMarker")
	local hrp = C.Util.hrp(player)
	if not wm or not hrp then
		return "Off", math.huge
	end
	return wm:GetAttribute("State") or "Wander", C.Util.flatDist(wm.Position, hrp.Position)
end

local function inDanger()
	local state, dist = wormInfo()
	return (state == "Hunt" or state == "Telegraph") and dist < 90 and not player:GetAttribute("OnRock"), dist
end

-- Nearest rock / slate (safe from the worm), found by sampling the ground
local safeSpot, safeAt = nil, 0
local function nearestSafe()
	if os.clock() - safeAt < 0.5 then
		return safeSpot
	end
	safeAt = os.clock()
	safeSpot = nil
	local hrp = C.Util.hrp(player)
	if not hrp then
		return nil
	end
	local origin = hrp.Position
	for _, r in ipairs({ 6, 11, 17, 24, 32, 42, 55 }) do
		local best, bestD
		for i = 0, 15 do
			local a = i / 16 * math.pi * 2
			local p = origin + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local g, mat = C.Util.ground(p, 25)
			if C.Util.SafeMaterials[mat] then
				local d = (g - origin).Magnitude
				if not bestD or d < bestD then
					best, bestD = g, d
				end
			end
		end
		if best then
			safeSpot = best
			return best
		end
	end
	return nil
end

---------------------------------------------------------------- step lists

-- Each step: id, text, how, done, target (Vector3 or BasePart), label
local function buildSteps()
	local State = C.State
	local phase = State:GetAttribute("Phase") or "Lobby"
	local night = State:GetAttribute("Night") or 0
	local list = {}
	if (phase ~= "Travel" and phase ~= "Camp") or State:GetAttribute("Siege") == true then
		return list, phase
	end
	local folder = campFolder(night)
	local where = (night == 3) and "the White Monastery" or ("Camp " .. night)
	local isNav = C.Util.hasRole(player, "Navigator")
	local inCamp = phase == "Camp"
	local objective = State:GetAttribute("Objective")
	local wood = State:GetAttribute("Firewood") or 0

	-- 1. reach camp
	local nav = navigator()
	local travel = {
		id = "travel",
		text = (night == 3) and "Reach the White Monastery" or ("Reach " .. where),
		done = inCamp,
	}
	if isNav or not nav then
		travel.how = "Follow the compass. Everyone must arrive together."
		travel.target = objective
		travel.label = string.upper(where)
	else
		travel.how = "Stay close to " .. nav.DisplayName .. ", the Navigator."
		local hrp = C.Util.hrp(nav)
		travel.target = hrp
		travel.label = "NAVIGATOR"
	end
	table.insert(list, travel)

	local pit = folder and folder:FindFirstChild("FirePit")
	local lit = fireLit(folder)
	local fireHow = "Hold E at the fire pit (1 firewood). Without fire you freeze before dawn. Its light draws spirits, though."
	if not lit and wood <= 0 then
		fireHow = "No firewood left! Pick saxaul bushes nearby (hold E), then light the fire."
	end
	local fireStep = {
		id = "fire",
		text = "Light the fire",
		how = fireHow,
		done = lit,
		target = pit,
		label = "FIRE PIT",
	}

	if night == 3 then
		-- get inside the walls, then the fire
		local hrp = C.Util.hrp(player)
		local inside = hrp ~= nil and objective ~= nil and C.Util.flatDist(hrp.Position, objective) < C.Config.Map.MonasteryRadius
		table.insert(list, {
			id = "walls",
			text = "Get inside the monastery walls",
			how = "Keep the drum inside the walls until dawn. Whoever follows you may not be your friend.",
			done = inside and inCamp,
			target = objective,
			label = "MONASTERY",
		})
		table.insert(list, fireStep)
	else
		table.insert(list, fireStep)
		-- 3. build the ger
		local site = folder and folder:FindFirstChild("GerSite")
		local solo = #Players:GetPlayers() <= 1
		table.insert(list, {
			id = "ger",
			text = "Build the ger",
			how = solo and "Hold E at the ger site. Its stove keeps you warm all night, even if the fire dies."
				or "Two players hold E at the ger site together. Its stove keeps you warm all night.",
			done = gerBuilt(folder),
			target = site,
			label = "GER SITE",
		})
		-- night 2: the merchant's house, three linked puzzles
		if night == 2 and State:GetAttribute("HouseActive") then
			local stage = State:GetAttribute("HouseStage") or 0
			local mine = C.Util.hrp(player)
			local insideHouse = mine and C.House and C.House.inside(mine.Position)
			-- locked out while friends are trapped inside: keep the camp alive instead
			local lockedOut = stage >= 1 and stage < 5 and not insideHouse
			local houseSteps = {
				{ "house0", "Enter the merchant's house", "The old trader's house east of camp. The shaman's mirror is hidden inside. You'll need it tomorrow night.", 0 },
				{ "house1", "Set the grandfather clock", "The diary page in the foyer names the hour. Turn the clock's hands: E hour, R minute.", 1 },
				{ "house2", "Open the study", "Take the brass key the clock dropped, then open the locked door off the hallway.", 2 },
				{ "house3", "Find the 4-digit code", "Look behind the 4 study paintings. The fireplace note gives their order. Enter the code on the bookshelf.", 3 },
				{ "house4", "Lay the 3 relics on the pedestal", "Take the relics from the altars and place them on the stone pedestal.", 4 },
			}
			-- the clock step says exactly what to do, and what time to set once the diary is read
			local target = State:GetAttribute("HouseTarget") or ""
			if target ~= "" then
				houseSteps[2][2] = "Set the clock to " .. target
				houseSteps[2][3] = "Turn the grandfather clock's hands until it shows " .. target .. ". E steps the hour hand, R steps the minute hand. A small number on the dial shows the time you've set."
			else
				houseSteps[2][2] = "Find the diary page, then set the clock"
				houseSteps[2][3] = "A torn diary page lies on the small round table in the foyer. Read it (hold E): it tells you what time the grandfather clock must show."
			end
			-- one compact row for the whole house: the current puzzle and how far along you are
			local cur = houseSteps[math.min(stage + 1, #houseSteps)]
			local step = {
				id = "house",
				text = (stage >= 5) and "Escape the merchant's house" or cur[2],
				detail = (stage >= 5) and "done" or ("step " .. math.min(stage + 1, 5) .. " of 5"),
				how = cur[3],
				done = stage >= 5,
			}
			if stage == 4 then
				step.detail = (State:GetAttribute("HouseRelics") or 0) .. " / 3 relics"
			end
			if lockedOut and not step.done then
				step.locked = true
				step.how = "Your friends are locked inside. Keep the fire going until they get out."
			end
			if stage == 0 then
				step.target = C.House and C.House.doorPosition()
				step.label = "MERCHANT'S HOUSE"
			end
			table.insert(list, step)
			-- trapped inside: the camp tasks out there are for the others
			if insideHouse and stage >= 1 and stage < 5 then
				for _, s in ipairs(list) do
					if s.id == "fire" or s.id == "ger" then
						s.locked = true
					end
				end
			end
		end
		-- 4. the haunted ruin: search the dark rooms
		local total = State:GetAttribute("RuinTotal") or 0
		if total > 0 then
			local found = State:GetAttribute("RuinFound") or 0
			table.insert(list, {
				id = "search",
				text = "Search the dark rooms for firewood",
				detail = math.min(found, total) .. " / " .. total,
				how = "Each log burns about 90 seconds, so one fire won't last the night. The rooms around the courtyard hide more wood, but they're pitch dark. Lantern: L. Spirits love light.",
				done = found >= total,
			})
		end
		-- 5. shagai
		local mat = folder and folder:FindFirstChild("ShagaiMat")
		table.insert(list, {
			id = "shagai",
			text = "Roll the shagai",
			how = "Hold E at the shagai mat. The ankle bones warn you what tomorrow night brings. Later on, they can lie.",
			done = C.shagaiNight == night,
			target = mat,
			label = "SHAGAI",
		})
	end

	-- last: survive
	local timeLeft = State:GetAttribute("TimeLeft") or 0
	table.insert(list, {
		id = "survive",
		text = "Survive until dawn",
		detail = C.Util.formatTime(timeLeft),
		how = (night == 3) and "At dawn the drum is home and the worm sleeps. Stay inside the walls, warm and together."
			or "At dawn the caravan moves on. Stay warm by the fire or in the ger, quiet, and together.",
		done = false,
	})

	-- steps only unlock in camp
	if not inCamp then
		for i = 2, #list do
			list[i].locked = true
		end
	end

	-- the worm is hunting you: this jumps to the top and points at safe rock
	local danger, wdist = inDanger()
	if danger then
		local spot = nearestSafe()
		table.insert(list, 1, {
			id = "worm",
			urgent = true,
			text = "THE WORM IS HUNTING  " .. math.floor(wdist) .. "m",
			how = spot and "Get onto the rock (follow the red marker), or crouch (C) and stand still until it gives up. If the sand churns in a ring, get out of it!"
				or "No rock nearby: crouch (C) and stand completely still. Don't sprint, don't beat the drum.",
			done = false,
			target = spot,
			label = "SAFE ROCK",
		})
	end
	return list, phase
end

---------------------------------------------------------------- tracker UI

local function buildTracker(gui)
	local t = UI.make("Frame", {
		Name = "Objectives",
		Position = UDim2.new(0, 18, 0, 186),
		Size = UDim2.new(0, 370, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(6, 6, 12),
		BackgroundTransparency = 0.4,
		Visible = false,
		Parent = gui,
	}, {
		-- dark glass card so the text stays readable over bright gers and sand
		UI.corner(10),
		UI.padding(12, 14),
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 0.45),
			}),
		}),
	})
	refs.trackerScale = UI.responsive(t)
	refs.tracker = t
	refs.trackerTitle = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 16),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = t,
	})
	UI.textShadow(refs.trackerTitle, 0.3)
	-- the whole journey at a glance: where you've been, where you're going tonight
	refs.journey = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 20),
		Size = UDim2.new(1, 0, 0, 18),
		Font = UI.FontSemi,
		TextSize = 14,
		RichText = true,
		TextColor3 = UI.Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = t,
	})
	UI.textShadow(refs.journey, 0.3)
	UI.make("Frame", {
		Position = UDim2.new(0, 0, 0, 44),
		Size = UDim2.new(0, 160, 0, 1),
		BackgroundColor3 = UI.Colors.Gold,
		BackgroundTransparency = 0.4,
		Parent = t,
	}, {
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	refs.list = UI.make("Frame", {
		Position = UDim2.new(0, 0, 0, 54),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = t,
	})
	UI.make("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = refs.list,
	})
	refs.rows = {}

	-- "how to survive the worm" rules, shown while travelling
	refs.rules = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 100,
		Visible = false,
		Parent = refs.list,
	})
	UI.make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = refs.rules })
	local head = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 26),
		Font = UI.FontLabel,
		TextSize = 14,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Danger,
		Text = spaced("SURVIVE THE WORM"),
		LayoutOrder = 0,
		Parent = refs.rules,
	})
	UI.textShadow(head, 0.3)
	refs.ruleLabels = {}
	for i = 1, 6 do
		local l = UI.make("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Font = UI.FontSemi,
			TextSize = 14,
			TextWrapped = true,
			RichText = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = UI.Colors.Text,
			Text = "",
			LayoutOrder = i,
			Parent = refs.rules,
		})
		UI.textShadow(l, 0.3)
		refs.ruleLabels[i] = l
	end

	-- clues collected in the merchant's house
	refs.clues = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 101,
		Visible = false,
		Parent = refs.list,
	})
	UI.make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = refs.clues })
	local ch = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 26),
		Font = UI.FontLabel,
		TextSize = 14,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Gold,
		Text = "CLUES",
		LayoutOrder = 0,
		Parent = refs.clues,
	})
	UI.textShadow(ch, 0.3)
	refs.clueText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = UI.FontJournal,
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Paper,
		Text = "",
		LayoutOrder = 1,
		Parent = refs.clues,
	})
	UI.textShadow(refs.clueText, 0.3)
end

local function ruleList()
	local gold = '<font color="#F6D08C">'
	local list = {
		gold .. "Rock and camp stones are safe.</font> It can't come up through stone.",
		gold .. "On sand:</font> walk or crouch (C). Never sprint.",
		gold .. "A ridge racing at you?</font> Freeze, or get on rock.",
		gold .. "Sand churning in a ring?</font> Get OUT of the ring.",
		gold .. "Caught?</font> Mash Space. Friends: shoot it!",
	}
	if C.Util.hasRole(player, "CamelDriver") then
		table.insert(list, gold .. "Camels carry firewood.</font> Don't sprint. K: kneel.")
	else
		table.insert(list, gold .. "Camels carry firewood.</font> Don't sprint near them.")
	end
	return list
end

local function makeRow(i)
	local row = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 22),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = i,
		Parent = refs.list,
	})
	-- status mark: ring (todo), filled diamond (done)
	local mark = UI.make("Frame", {
		Position = UDim2.new(0, 3, 0, 5),
		Size = UDim2.new(0, 11, 0, 11),
		Rotation = 45,
		BackgroundColor3 = UI.Colors.Gold,
		BackgroundTransparency = 1,
		Parent = row,
	})
	local markStroke = UI.make("UIStroke", { Color = UI.Colors.Gold, Thickness = 1.5, Parent = mark })
	local text = UI.make("TextLabel", {
		Position = UDim2.new(0, 26, 0, 0),
		Size = UDim2.new(1, -26, 0, 22),
		Font = UI.FontBold,
		TextSize = 17,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = row,
	})
	UI.textShadow(text, 0.25)
	local how = UI.make("TextLabel", {
		Position = UDim2.new(0, 26, 0, 22),
		Size = UDim2.new(1, -26, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = UI.FontSemi,
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Sand,
		Text = "",
		Visible = false,
		Parent = row,
	})
	UI.textShadow(how, 0.3)
	return { frame = row, mark = mark, markStroke = markStroke, text = text, how = how }
end

local function renderTracker(list, phase, night)
	local show = #list > 0
	refs.tracker.Visible = show
	if not show then
		return
	end
	local doneCount = 0
	for _, s in ipairs(list) do
		if s.done then
			doneCount = doneCount + 1
		end
	end
	refs.trackerTitle.Text = "NIGHT " .. (ROMAN[night] or tostring(night)) .. " OF III  ·  " .. doneCount .. " OF " .. #list .. " DONE"
	local stops = { "Camp 1", "Camp 2", "White Monastery" }
	local parts = {}
	for i, name in ipairs(stops) do
		if i < night then
			table.insert(parts, '<font color="#78D88E">' .. name .. "</font>")
		elseif i == night then
			table.insert(parts, '<font color="#F6D08C"><b>' .. name .. "</b></font>")
		else
			table.insert(parts, name)
		end
	end
	refs.journey.Text = "Goal: " .. table.concat(parts, "  ›  ")

	-- rebuild rows when the set of steps changes
	local sig = ""
	for _, s in ipairs(list) do
		sig = sig .. s.id .. ","
	end
	if sig ~= lastSignature then
		lastSignature = sig
		for _, r in ipairs(refs.rows) do
			r.frame:Destroy()
		end
		refs.rows = {}
		for i = 1, #list do
			refs.rows[i] = makeRow(i)
		end
	end

	local travelling = phase == "Travel"
	refs.rules.Visible = travelling
	local clues = C.State:GetAttribute("HouseClues") or ""
	refs.clues.Visible = (not travelling) and night == 2 and clues ~= ""
	if refs.clues.Visible then
		local all = {}
		for line in string.gmatch(clues, "[^\n]+") do
			table.insert(all, line)
		end
		local lines = {}
		for i = math.max(1, #all - 3), #all do
			table.insert(lines, "·  " .. all[i])
		end
		refs.clueText.Text = table.concat(lines, "\n")
	end
	if travelling then
		local rl = ruleList()
		-- one rule at a time, rotating, instead of a wall of five
		local shownRule = (math.floor(os.clock() / 14) % #rl) + 1
		for i, l in ipairs(refs.ruleLabels) do
			l.Text = (i == shownRule) and ("·  " .. rl[i]) or ""
			l.Visible = i == shownRule
		end
	end

	local pulse = (math.sin(os.clock() * 4) + 1) / 2
	for i, s in ipairs(list) do
		local r = refs.rows[i]
		local isCurrent = currentStep == s
		if s.done then
			r.text.Text = "<s>" .. s.text .. "</s>"
			r.text.TextColor3 = UI.Colors.Muted
			r.mark.BackgroundTransparency = 0
			r.mark.BackgroundColor3 = UI.Colors.Good
			r.markStroke.Color = UI.Colors.Good
			r.markStroke.Transparency = 0
		elseif s.urgent then
			r.text.Text = s.text
			r.text.TextColor3 = UI.Colors.Danger:Lerp(Color3.new(1, 1, 1), pulse * 0.35)
			r.mark.BackgroundTransparency = 0
			r.mark.BackgroundColor3 = UI.Colors.Danger
			r.markStroke.Color = UI.Colors.Danger
			r.markStroke.Transparency = 0
		elseif isCurrent then
			r.text.Text = s.detail and (s.text .. '  <font color="#F6D08C">' .. s.detail .. "</font>") or s.text
			r.text.TextColor3 = UI.Colors.Text
			r.mark.BackgroundTransparency = 0.2 + 0.6 * pulse
			r.mark.BackgroundColor3 = UI.Colors.Gold
			r.markStroke.Color = UI.Colors.Gold
			r.markStroke.Transparency = 0
		else
			r.text.Text = s.text
			r.text.TextColor3 = s.locked and Color3.fromRGB(176, 168, 156) or UI.Colors.Muted
			r.mark.BackgroundTransparency = 1
			r.markStroke.Color = UI.Colors.Muted
			r.markStroke.Transparency = s.locked and 0.6 or 0.2
		end
		r.how.Visible = isCurrent and s.how ~= nil
		r.how.Text = s.how or ""
		-- only the task you are doing right now; finished and upcoming ones stay out of sight
		r.frame.Visible = isCurrent or s.urgent == true
	end
end

---------------------------------------------------------------- banners

local function banner(kicker, title, color)
	local b = refs.banner
	b.Visible = true
	refs.bannerKicker.Text = spaced(kicker)
	refs.bannerKicker.TextColor3 = color
	refs.bannerTitle.Text = title
	refs.bannerRule.BackgroundColor3 = color
	local stamp = os.clock()
	refs.bannerStamp = stamp
	UI.fadeTree(b, 1, 0)
	refs.bannerScale.Scale = 1.15
	UI.fadeTree(b, 0, 0.3)
	UI.tween(refs.bannerScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
	refs.bannerRule.Size = UDim2.new(0, 0, 0, 1)
	UI.tween(refs.bannerRule, 0.8, { Size = UDim2.new(0, 280, 0, 1) })
	task.delay(3.2, function()
		if refs.bannerStamp == stamp then
			UI.fadeTree(b, 1, 0.5)
			task.wait(0.5)
			if refs.bannerStamp == stamp then
				b.Visible = false
			end
		end
	end)
end

local function buildBanner(gui)
	local b = UI.make("Frame", {
		Name = "ObjectiveBanner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.26, 0),
		Size = UDim2.new(0, 700, 0, 90),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	UI.responsive(b)
	refs.bannerScale = UI.make("UIScale", { Scale = 1, Parent = b })
	refs.banner = b
	refs.bannerKicker = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		Font = UI.FontLabel,
		TextSize = 15,
		Text = "",
		Parent = b,
	})
	UI.textShadow(refs.bannerKicker, 0.5)
	refs.bannerTitle = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 22),
		Size = UDim2.new(1, 0, 0, 40),
		Font = UI.FontDisplay,
		TextSize = 34,
		Text = "",
		Parent = b,
	})
	UI.textShadow(refs.bannerTitle, 0.45)
	refs.bannerRule = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.new(0, 280, 0, 1),
		BackgroundColor3 = UI.Colors.Gold,
		Parent = b,
	}, {
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

---------------------------------------------------------------- waypoint

local function buildWaypoint(gui)
	local w = UI.make("Frame", {
		Name = "Waypoint",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, 160, 0, 64),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	refs.wp = w
	refs.wpDiamond = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.new(0, 14, 0, 14),
		Rotation = 45,
		BackgroundColor3 = UI.Colors.Gold,
		Parent = w,
	}, { UI.stroke(Color3.new(0, 0, 0), 1.5, 0.3) })
	-- arrow shown when the target is off screen
	refs.wpArrow = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.new(0, 30, 0, 30),
		Font = UI.FontBold,
		TextSize = 26,
		Text = ">",
		TextColor3 = UI.Colors.Gold,
		Visible = false,
		Parent = w,
	})
	UI.textShadow(refs.wpArrow, 0.3)
	refs.wpLabel = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 28),
		Size = UDim2.new(1, 0, 0, 16),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Gold,
		Text = "",
		Parent = w,
	})
	UI.textShadow(refs.wpLabel, 0.35)
	refs.wpDist = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 44),
		Size = UDim2.new(1, 0, 0, 14),
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Text,
		Text = "",
		Parent = w,
	})
	UI.textShadow(refs.wpDist, 0.35)
end

local function targetPosition(target)
	if typeof(target) == "Vector3" then
		return target
	elseif typeof(target) == "Instance" and target:IsA("BasePart") and target.Parent then
		return target.Position
	end
	return nil
end

local function overlaps(x, y, w, h, g)
	local p, sz = g.AbsolutePosition, g.AbsoluteSize
	return x < p.X + sz.X and x + w > p.X and y < p.Y + sz.Y and y + h > p.Y
end

-- Hide the marker's words if they would sit on top of other text
local function avoidText(px, py)
	local zones = (C.Panels and C.Panels.textZones) and C.Panels.textZones() or {}
	if refs.banner.Visible then
		table.insert(zones, refs.banner)
	end
	local x, y = px - 80, py - 32
	local clash = false
	for _, g in ipairs(zones) do
		if overlaps(x, y, 160, 64, g) then
			clash = true
		end
	end
	refs.wpLabel.Visible = not clash
	refs.wpDist.Visible = not clash
	-- the diamond never sits on top of the big banner title
	if refs.banner.Visible and overlaps(px - 12, py - 12, 24, 24, refs.banner) then
		refs.wpDiamond.Visible = false
	end
end

local function updateWaypoint()
	local step = currentStep
	local pos = step and targetPosition(step.target)
	local hrp = C.Util.hrp(player)
	local cam = Workspace.CurrentCamera
	if not pos or not hrp or not cam or cam.CameraType ~= Enum.CameraType.Custom or player:GetAttribute("Dead") or (C.Panels and C.Panels.busy and C.Panels.busy()) then
		refs.wp.Visible = false
		return
	end
	local dist = (C.Util.flat(pos - hrp.Position)).Magnitude
	-- close enough: the interaction prompt takes over
	if dist < 7 and step.id ~= "travel" and not step.urgent then
		refs.wp.Visible = false
		return
	end
	refs.wp.Visible = true
	local col = step.urgent and UI.Colors.Danger or UI.Colors.Gold
	refs.wpDiamond.BackgroundColor3 = col
	refs.wpArrow.TextColor3 = col
	refs.wpLabel.TextColor3 = col
	refs.wpLabel.Text = spaced(step.label or "")
	refs.wpDist.Text = math.floor(dist) .. "m"

	local world = pos + Vector3.new(0, 4, 0)
	-- screen coords (minus the top bar inset), matching the HUD ScreenGui
	local sp, onScreen = cam:WorldToScreenPoint(world)
	local inset = GuiService:GetGuiInset()
	local vp = cam.ViewportSize - Vector2.new(0, inset.Y)
	-- safe area: keep the marker clear of the top HUD and the bottom panels
	local left, right = 110, vp.X - 110
	if refs.tracker.Visible then
		left = math.max(left, refs.tracker.AbsolutePosition.X + refs.tracker.AbsoluteSize.X + 40)
	end
	local top, bottom = math.min(250, vp.Y * 0.3), vp.Y - math.min(240, vp.Y * 0.28)
	if onScreen and sp.X > left and sp.X < right and sp.Y > top and sp.Y < bottom then
		refs.wp.Position = UDim2.new(0, sp.X, 0, sp.Y)
		refs.wpDiamond.Visible = true
		avoidText(sp.X, sp.Y)
		refs.wpArrow.Visible = false
		-- far targets get quieter
		refs.wpDiamond.BackgroundTransparency = math.clamp((dist - 40) / 300, 0, 0.5)
	else
		-- direction from the safe-area centre, in camera space (works when behind too)
		local rel = cam.CFrame:PointToObjectSpace(world)
		local dir = Vector2.new(rel.X, -rel.Y)
		if rel.Z > 0 and math.abs(rel.X) < 0.001 then
			dir = Vector2.new(0, 1)
		end
		if dir.Magnitude < 0.001 then
			dir = Vector2.new(0, 1)
		end
		dir = dir.Unit
		local cx, cy = (left + right) / 2, (top + bottom) / 2
		local rx, ry = (right - left) / 2, (bottom - top) / 2
		local k = math.min(rx / math.max(math.abs(dir.X), 0.001), ry / math.max(math.abs(dir.Y), 0.001))
		refs.wp.Position = UDim2.new(0, cx + dir.X * k, 0, cy + dir.Y * k)
		avoidText(cx + dir.X * k, cy + dir.Y * k)
		refs.wpDiamond.Visible = false
		refs.wpArrow.Visible = true
		refs.wpArrow.Rotation = math.deg(math.atan2(dir.Y, dir.X))
		-- the edge arrow also gives way to any text it would cover
		local ax, ay = cx + dir.X * k, cy + dir.Y * k
		local zones = (C.Panels and C.Panels.textZones) and C.Panels.textZones() or {}
		table.insert(zones, refs.banner)
		for _, g in ipairs(zones) do
			if g.Visible and overlaps(ax - 14, ay - 14, 28, 28, g) then
				refs.wpArrow.Visible = false
			end
		end
	end
end

---------------------------------------------------------------- main loop

local function pickCurrent(list)
	for _, s in ipairs(list) do
		if not s.done and not s.locked then
			return s
		end
	end
	return nil
end

local function tick()
	local list, phase = buildSteps()
	local night = C.State:GetAttribute("Night") or 0
	steps = list
	currentStep = pickCurrent(list)
	Guide.current = currentStep

	if night ~= lastNight then
		lastNight = night
		lastCurrentId = nil
	end

	local id = currentStep and currentStep.id or nil
	if id ~= lastCurrentId then
		local prevId = lastCurrentId
		lastCurrentId = id
		-- wait for the title card / role card / shagai card before announcing
		local busy = (not C.gui.Enabled) or (C.Panels and C.Panels.busy and C.Panels.busy())
		if currentStep and currentStep.urgent then
			if os.clock() - lastUrgent > 15 then
				lastUrgent = os.clock()
				banner("DANGER", "The worm is hunting. Get on rock or freeze.", UI.Colors.Danger)
				UI.sfx("whoosh")
			end
		elseif currentStep and not busy then
			local prevDone = false
			for _, s in ipairs(list) do
				if s.id == prevId and s.done then
					prevDone = true
				end
			end
			if prevId == "worm" then
				if os.clock() - lastUrgent < 60 and os.clock() - lastSafe > 10 then
					lastSafe = os.clock()
					banner("YOU'RE SAFE", "Back to it: " .. currentStep.text, UI.Colors.Good)
				end
			elseif prevDone then
				banner("OBJECTIVE COMPLETE", "Next: " .. currentStep.text, UI.Colors.Good)
				UI.sfx("click")
			else
				banner("NEW OBJECTIVE", currentStep.text, UI.Colors.Gold)
				UI.sfx("open")
			end
		elseif currentStep then
			-- title card is up: retry once it's gone
			lastCurrentId = prevId
		end
	end
	renderTracker(list, phase, night)
end

function Guide.init(ctx)
	C = ctx
	UI = ctx.UI
	ctx.Guide = Guide
	buildTracker(ctx.gui)
	buildBanner(ctx.gui)
	buildWaypoint(ctx.gui)
	Guide.banner = banner
	Guide.tracker = refs.tracker
	Guide.waypoint = refs.wp
	Guide.bannerFrame = refs.banner

	task.spawn(function()
		while true do
			local ok, err = pcall(tick)
			if not ok then
				warn("[Guide] " .. tostring(err))
			end
			task.wait(0.2)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local ok, err = pcall(updateWaypoint)
		if not ok then
			warn("[Guide] " .. tostring(err))
		end
	end)
end

return Guide
