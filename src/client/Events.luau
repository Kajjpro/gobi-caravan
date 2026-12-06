-- Route events on the client: a "DISCOVERED" banner the first time you come
-- near one, a small marker over it while it's still open, and the Navigator's
-- gift: mirage lights flicker blue for them.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")

local Events = {}

local C, UI
local player = Players.LocalPlayer
local folder
local discovered = {} -- model -> true
local markers = {} -- model -> ui
local tinted = {} -- model -> true
local layer

local DISCOVER_RANGE = 120
local MARKER_RANGE = 320

local function isNavigator()
	return C.Util.hasRole(player, "Navigator")
end

local function info(model)
	local id = model:GetAttribute("EventId")
	local title = model:GetAttribute("Title") or "Something"
	local blurb = model:GetAttribute("Blurb") or ""
	local color = UI.Colors.Gold
	if id == "Mirage" and isNavigator() then
		title = "Mirage"
		blurb = "Those lights flicker blue at the edges. A mirage. Stay away from it."
		color = UI.Colors.Cold
	end
	return title, blurb, color
end

local function busy()
	if not C.gui.Enabled then
		return true
	end
	if C.Panels and C.Panels.busy and C.Panels.busy() then
		return true
	end
	if C.Guide and C.Guide.current and C.Guide.current.urgent then
		return true
	end
	if C.Guide and C.Guide.bannerFrame and C.Guide.bannerFrame.Visible then
		return true
	end
	return false
end

local function makeMarker()
	local m = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.new(0, 150, 0, 50),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = layer,
	})
	local diamond = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.new(0, 10, 0, 10),
		Rotation = 45,
		BackgroundColor3 = UI.Colors.Gold,
		BackgroundTransparency = 0.15,
		Parent = m,
	}, { UI.stroke(Color3.new(0, 0, 0), 1, 0.4) })
	local label = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Gold,
		Text = "",
		Parent = m,
	})
	UI.textShadow(label, 0.4)
	local dist = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 16),
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = UI.FontLabel,
		TextSize = 14,
		TextColor3 = UI.Colors.Text,
		Text = "",
		Parent = m,
	})
	UI.textShadow(dist, 0.4)
	return { frame = m, diamond = diamond, label = label, dist = dist }
end

local function overlaps(x, y, w, h, g)
	if not g or not g.Visible then
		return false
	end
	local p, sz = g.AbsolutePosition, g.AbsoluteSize
	return x < p.X + sz.X and x + w > p.X and y < p.Y + sz.Y and y + h > p.Y
end

local function clashes(x, y, w, h)
	local zones = (C.Panels and C.Panels.textZones) and C.Panels.textZones() or {}
	if C.Guide then
		table.insert(zones, C.Guide.tracker)
		table.insert(zones, C.Guide.waypoint)
		table.insert(zones, C.Guide.bannerFrame)
	end
	for _, g in ipairs(zones) do
		if overlaps(x, y, w, h, g) then
			return true
		end
	end
	return false
end

local function tintMirage(model)
	if tinted[model] or not isNavigator() then
		return
	end
	tinted[model] = true
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("PointLight") then
			d.Color = Color3.fromRGB(150, 190, 255)
		elseif d:IsA("BasePart") and d.Name == "Flame" then
			d.Color = Color3.fromRGB(140, 180, 255)
		end
	end
end

---------------------------------------------------------------- monastery beacon
-- A pale pillar of light rising from the White Monastery, drawn on screen so the
-- fog never hides it: the final destination is always visible on the horizon.
local MONASTERY = Vector3.new(0, 14, 1260)
local beacon = {}

local function buildBeacon()
	beacon.root = UI.make("Frame", {
		Name = "Beacon",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.new(0, 60, 0, 300),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 0,
		Parent = layer,
	})
	local function shaft(width, alpha)
		local f = UI.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 0),
			Size = UDim2.new(0, width, 1, 0),
			BackgroundColor3 = Color3.fromRGB(255, 226, 160),
			BorderSizePixel = 0,
			ZIndex = 0,
			Parent = beacon.root,
		}, {
			UI.make("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.6, alpha + (1 - alpha) * 0.5),
					NumberSequenceKeypoint.new(1, alpha),
				}),
			}),
		})
		return f
	end
	beacon.glow = shaft(18, 0.86)
	beacon.core = shaft(3, 0.3)
	beacon.label = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 4),
		Size = UDim2.new(0, 220, 0, 18),
		BackgroundTransparency = 1,
		Font = UI.FontBold,
		TextSize = 14,
		TextColor3 = Color3.fromRGB(255, 226, 160),
		Text = "",
		ZIndex = 0,
		Parent = beacon.root,
	})
	UI.textShadow(beacon.label, 0.4)
end

local function updateBeacon(inNight, hrp, cam)
	local root = beacon.root
	if not root then
		return
	end
	if not inNight or not hrp or not cam then
		root.Visible = false
		return
	end
	local d = C.Util.flatDist(MONASTERY, hrp.Position)
	if d < 70 then
		root.Visible = false
		return
	end
	local sp, onScreen = cam:WorldToScreenPoint(MONASTERY)
	if not onScreen or sp.Z <= 0 then
		root.Visible = false
		return
	end
	local inset = GuiService:GetGuiInset()
	-- the pillar rises from the horizon but stops below the top HUD text
	local topY = math.min(250, cam.ViewportSize.Y * 0.3)
	local y = math.clamp(sp.Y - inset.Y, topY + 60, cam.ViewportSize.Y * 0.6)
	root.Position = UDim2.fromOffset(sp.X, y)
	root.Size = UDim2.new(0, 60, 0, y - topY)
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 1.4)
	beacon.core.BackgroundTransparency = 0.1 * pulse
	root.Visible = true
	beacon.label.Text = "WHITE MONASTERY  " .. string.format("%.1f", d / 1000) .. " km"
	local lx, ly = sp.X - 110, y + 4
	beacon.label.Visible = not clashes(lx, ly, 220, 18)
end

local function update()
	local phase = C.State:GetAttribute("Phase")
	local inNight = phase == "Travel" or phase == "Camp"
	local hrp = C.Util.hrp(player)
	local cam = Workspace.CurrentCamera
	local cards = (not C.gui.Enabled) or (C.Panels and C.Panels.busy and C.Panels.busy())
	local hideAll = (not inNight) or not hrp or not cam or cards or player:GetAttribute("Dead")
	local indoors = (C.Scares and C.Scares.indoors) or (hrp and C.House and C.House.inside(hrp.Position))
	-- no monastery beacon while the fort fight is on: the siege has its own panel
	local siege = C.State:GetAttribute("Siege") == true
	updateBeacon(inNight and not siege and not cards and not indoors and not player:GetAttribute("Dead"), hrp, cam)

	local seen = {}
	for _, model in ipairs(folder:GetChildren()) do
		seen[model] = true
		local anchor = model:FindFirstChild("Anchor")
		local open = model:GetAttribute("Status") ~= "Done"
		if model:GetAttribute("EventId") == "Mirage" then
			tintMirage(model)
		end
		local ui = markers[model]
		if anchor and hrp and inNight then
			local d = C.Util.flatDist(anchor.Position, hrp.Position)
			if not discovered[model] and open and d < DISCOVER_RANGE and not busy() then
				discovered[model] = true
				local title, blurb, color = info(model)
				if C.Guide and C.Guide.banner then
					C.Guide.banner("DISCOVERED", title, color)
				end
				if C.Panels then
					C.Panels.notify(blurb, "info")
				end
				UI.sfx("open")
			end
			if discovered[model] and open and d < MARKER_RANGE and not hideAll then
				if not ui then
					ui = makeMarker()
					markers[model] = ui
				end
				local sp, onScreen = cam:WorldToScreenPoint(anchor.Position + Vector3.new(0, 4, 0))
				if onScreen and sp.Z > 0 then
					local inset = GuiService:GetGuiInset()
					local x, y = sp.X, sp.Y - inset.Y
					local title, _, color = info(model)
					ui.frame.Position = UDim2.fromOffset(x, y)
					ui.frame.Visible = true
					ui.diamond.BackgroundColor3 = color
					ui.label.TextColor3 = color
					ui.label.Text = string.upper(title)
					ui.dist.Text = math.floor(d) .. "m"
					-- never on top of any text: the top HUD, the objectives card, banners, toasts
					local topSafe = math.min(260, cam.ViewportSize.Y * 0.3)
					if y < topSafe or clashes(x - 75, y - 50, 150, 50) then
						ui.frame.Visible = false
					end
				else
					ui.frame.Visible = false
				end
			elseif ui then
				ui.frame.Visible = false
			end
		elseif ui then
			ui.frame.Visible = false
		end
	end
	-- events from earlier nights are gone
	for model, ui in pairs(markers) do
		if not seen[model] then
			ui.frame:Destroy()
			markers[model] = nil
			discovered[model] = nil
			tinted[model] = nil
		end
	end
end

function Events.init(ctx)
	C = ctx
	UI = ctx.UI
	ctx.Events = Events
	layer = UI.make("Frame", {
		Name = "EventMarkers",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 0,
		Parent = ctx.gui,
	})
	buildBeacon()
	task.spawn(function()
		folder = Workspace:WaitForChild("GobiEvents")
		RunService.RenderStepped:Connect(function()
			local ok, err = pcall(update)
			if not ok then
				warn("[Events] " .. tostring(err))
			end
		end)
	end)
end

return Events
