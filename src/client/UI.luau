-- UI theme + small helpers: element factory, panels, buttons with feedback,
-- and responsive scaling so the same layout works on phones and big monitors.
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UI = {}

-- Fonts: Gotham for readable HUD text, Creepster for horror titles,
-- Special Elite (typewriter) for journal pages.
UI.Font = Enum.Font.Gotham
UI.FontSemi = Enum.Font.GothamMedium
UI.FontBold = Enum.Font.GothamBold
UI.FontTitle = Enum.Font.Creepster
UI.FontJournal = Enum.Font.SpecialElite

UI.TextSize = {
	Huge = 64,
	Title = 30,
	Subtitle = 20,
	Body = 16,
	Small = 14,
}

-- Desert-night palette: indigo panels, sand-gold accents, ember warmth, frost blue cold.
UI.Colors = {
	Bg = Color3.fromRGB(10, 10, 18),
	Panel = Color3.fromRGB(18, 17, 28),
	PanelEdge = Color3.fromRGB(120, 98, 66),
	Text = Color3.fromRGB(242, 234, 220),
	Muted = Color3.fromRGB(168, 158, 142),
	Sand = Color3.fromRGB(222, 184, 124),
	Warm = Color3.fromRGB(255, 146, 56),
	Cold = Color3.fromRGB(128, 186, 255),
	Danger = Color3.fromRGB(232, 72, 60),
	Warn = Color3.fromRGB(242, 182, 64),
	Good = Color3.fromRGB(112, 212, 134),
	Info = Color3.fromRGB(196, 198, 214),
	Ember = Color3.fromRGB(176, 64, 40),
	Paper = Color3.fromRGB(226, 212, 178),
	Ink = Color3.fromRGB(52, 38, 28),
}

function UI.make(className, props, children)
	local inst = Instance.new(className)
	if className == "TextLabel" or className == "TextButton" then
		inst.Font = UI.FontSemi
		inst.TextColor3 = UI.Colors.Text
		inst.BackgroundTransparency = 1
		inst.TextSize = UI.TextSize.Body
		inst.BorderSizePixel = 0
	elseif className == "Frame" or className == "ImageLabel" then
		inst.BorderSizePixel = 0
	end
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function UI.corner(r)
	return UI.make("UICorner", { CornerRadius = UDim.new(0, r or 10) })
end

function UI.padding(p)
	return UI.make("UIPadding", {
		PaddingTop = UDim.new(0, p),
		PaddingBottom = UDim.new(0, p),
		PaddingLeft = UDim.new(0, p),
		PaddingRight = UDim.new(0, p),
	})
end

function UI.stroke(color, thickness, transparency)
	return UI.make("UIStroke", {
		Color = color or UI.Colors.PanelEdge,
		Thickness = thickness or 1,
		Transparency = transparency or 0.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- Dark panel with a thin sand-colored edge and a soft vertical gradient
function UI.panel(props, children)
	local p = UI.make("Frame", props, children)
	if props.BackgroundColor3 == nil then
		p.BackgroundColor3 = UI.Colors.Panel
	end
	if props.BackgroundTransparency == nil then
		p.BackgroundTransparency = 0.18
	end
	UI.corner(10).Parent = p
	if not p:FindFirstChildOfClass("UIStroke") then
		UI.stroke().Parent = p
	end
	UI.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 0.15),
		}),
		Parent = p,
	})
	return p
end

-- Button with hover / press feedback (works for mouse, touch and gamepad via Activated)
function UI.button(props, onActivated)
	local base = props.BackgroundColor3 or UI.Colors.Ember
	props.BackgroundColor3 = base
	if props.BackgroundTransparency == nil then
		props.BackgroundTransparency = 0
	end
	if props.Font == nil then
		props.Font = UI.FontBold
	end
	props.AutoButtonColor = false
	local b = UI.make("TextButton", props, { UI.corner(8), UI.stroke(UI.Colors.Sand, 1.5, 0.35) })
	local scale = UI.make("UIScale", { Scale = 1, Parent = b })
	local hover = base:Lerp(Color3.new(1, 1, 1), 0.15)
	local info = TweenInfo.new(0.12, Enum.EasingStyle.Quad)
	b.MouseEnter:Connect(function()
		TweenService:Create(b, info, { BackgroundColor3 = hover }):Play()
		TweenService:Create(scale, info, { Scale = 1.03 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, info, { BackgroundColor3 = base }):Play()
		TweenService:Create(scale, info, { Scale = 1 }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		TweenService:Create(scale, info, { Scale = 0.96 }):Play()
	end)
	b.MouseButton1Up:Connect(function()
		TweenService:Create(scale, info, { Scale = 1.03 }):Play()
	end)
	if onActivated then
		b.Activated:Connect(onActivated)
	end
	return b
end

-- Responsive scaling: panels are authored for a ~1280x760 screen and
-- scaled down on phones / up on big monitors with a UIScale.
-- Call it on individual panels (not on the ScreenGui, or full-screen overlays shrink).
function UI.responsive(guiObject)
	local uiScale = UI.make("UIScale", { Parent = guiObject })
	local function update()
		local cam = Workspace.CurrentCamera
		if not cam then
			return
		end
		local size = cam.ViewportSize
		local s = math.min(size.X / 1280, size.Y / 760)
		uiScale.Scale = math.clamp(s, 0.55, 1.35)
	end
	update()
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	return uiScale
end

return UI
