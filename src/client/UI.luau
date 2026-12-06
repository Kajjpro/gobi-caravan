-- UI theme + helpers.
-- Look: cinematic and minimal. Thin type and soft dark glass instead of heavy boxes.
-- Gold accents for the caravan, ember for warmth, frost blue for cold.
-- Every interactive element gets hover/press motion and a sound.
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UI = {}

-- Typography
--  Display: Merriweather (serif, for title cards and big moments)
--  Label:   Oswald (condensed caps, for HUD labels and numbers)
--  Body:    Builder Sans (clean, readable)
--  Journal: Special Elite (typewriter)
UI.FontDisplay = Enum.Font.Merriweather
UI.FontLabel = Enum.Font.BuilderSansBold
UI.Font = Enum.Font.BuilderSans
UI.FontSemi = Enum.Font.BuilderSansMedium
UI.FontBold = Enum.Font.BuilderSansBold
UI.FontHeavy = Enum.Font.BuilderSansExtraBold
UI.FontTitle = UI.FontDisplay
UI.FontJournal = Enum.Font.Merriweather

UI.TextSize = {
	Huge = 64,
	Title = 30,
	Subtitle = 20,
	Body = 16,
	Small = 14,
	Tiny = 12,
}

UI.Colors = {
	Bg = Color3.fromRGB(7, 7, 12),
	Panel = Color3.fromRGB(12, 12, 20),
	PanelEdge = Color3.fromRGB(214, 178, 118),
	Text = Color3.fromRGB(244, 238, 226),
	Muted = Color3.fromRGB(160, 152, 140),
	Faint = Color3.fromRGB(102, 98, 94),
	Sand = Color3.fromRGB(230, 192, 128),
	Gold = Color3.fromRGB(246, 208, 140),
	Warm = Color3.fromRGB(255, 150, 62),
	Cold = Color3.fromRGB(132, 190, 255),
	Danger = Color3.fromRGB(236, 74, 60),
	Warn = Color3.fromRGB(244, 186, 70),
	Good = Color3.fromRGB(120, 216, 142),
	Info = Color3.fromRGB(198, 200, 216),
	Ember = Color3.fromRGB(168, 58, 36),
	Paper = Color3.fromRGB(226, 212, 178),
	Ink = Color3.fromRGB(52, 38, 28),
}

-- Set by Audio.luau. UI.sfx("click") etc. is silent until then.
UI.sfx = function() end

function UI.make(className, props, children)
	local inst = Instance.new(className)
	if className == "TextLabel" or className == "TextButton" or className == "TextBox" then
		inst.Font = UI.FontSemi
		inst.TextColor3 = UI.Colors.Text
		inst.BackgroundTransparency = 1
		inst.TextSize = UI.TextSize.Body
		inst.BorderSizePixel = 0
	elseif className == "Frame" or className == "ImageLabel" or className == "ImageButton" then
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

function UI.tween(inst, time, props, style, dir)
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

function UI.corner(r)
	return UI.make("UICorner", { CornerRadius = UDim.new(0, r or 10) })
end

function UI.padding(p, px)
	return UI.make("UIPadding", {
		PaddingTop = UDim.new(0, p),
		PaddingBottom = UDim.new(0, p),
		PaddingLeft = UDim.new(0, px or p),
		PaddingRight = UDim.new(0, px or p),
	})
end

function UI.stroke(color, thickness, transparency)
	return UI.make("UIStroke", {
		Color = color or UI.Colors.PanelEdge,
		Thickness = thickness or 1,
		Transparency = transparency or 0.72,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- Text stroke for floating HUD text (readable over bright sand without a box)
function UI.textShadow(label, t)
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = t or 0.55
	return label
end

-- Dark "glass" panel: deep gradient, hairline gold edge, faint top sheen.
function UI.panel(props, children)
	local p = UI.make("Frame", props, children)
	if props.BackgroundColor3 == nil then
		p.BackgroundColor3 = UI.Colors.Panel
	end
	if props.BackgroundTransparency == nil then
		p.BackgroundTransparency = 0.22
	end
	UI.corner(12).Parent = p
	if not p:FindFirstChildOfClass("UIStroke") then
		UI.stroke().Parent = p
	end
	-- lit from above: brighter top, darker bottom, so the panel reads as a raised slab
	UI.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.12, Color3.fromRGB(215, 212, 222)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(105, 102, 118)),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 0.08),
		}),
		Parent = p,
	})
	-- bevel: the edge stroke is lit on top and falls into shadow at the bottom (no extra frames, so
	-- panels that use a list layout are not disturbed)
	local edge = p:FindFirstChildOfClass("UIStroke")
	if edge and not edge:FindFirstChildOfClass("UIGradient") then
		edge.Thickness = math.max(edge.Thickness, 1.6)
		edge.Transparency = math.min(edge.Transparency, 0.45)
		UI.make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 196)),
				ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 122, 80)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 16, 14)),
			}),
			Parent = edge,
		})
	end
	-- sheen line along the top edge
	UI.make("Frame", {
		Name = "Sheen",
		Size = UDim2.new(1, -24, 0, 1),
		Position = UDim2.new(0, 12, 0, 0),
		BackgroundColor3 = UI.Colors.Gold,
		BackgroundTransparency = 0.6,
		ZIndex = p.ZIndex + 1,
		Parent = p,
	}, {
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	return p
end

-- Soft vignette-style shade behind floating HUD text (screen-edge gradients)
function UI.shade(props, rotation)
	local f = UI.make("Frame", props)
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	if props.BackgroundTransparency == nil then
		f.BackgroundTransparency = 0.35
	end
	UI.make("UIGradient", {
		Rotation = rotation or 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = f,
	})
	return f
end

-- Small key cap, e.g. [E]
function UI.keycap(text, parent, size)
	size = size or 22
	local w = math.max(size, 10 + #text * 8)
	local k = UI.make("TextLabel", {
		Name = "Key",
		Size = UDim2.new(0, w, 0, size),
		BackgroundColor3 = Color3.fromRGB(240, 232, 214),
		BackgroundTransparency = 0.05,
		Text = text,
		Font = UI.FontBold,
		TextSize = math.floor(size * 0.6),
		TextColor3 = Color3.fromRGB(20, 18, 24),
		Parent = parent,
	}, { UI.corner(5) })
	return k
end

-- Primary button: ember gradient, gold hairline, light sweep on hover, sound.
function UI.button(props, onActivated)
	local base = props.BackgroundColor3 or UI.Colors.Ember
	props.BackgroundColor3 = base
	if props.BackgroundTransparency == nil then
		props.BackgroundTransparency = 0
	end
	if props.Font == nil then
		props.Font = UI.FontLabel
	end
	props.AutoButtonColor = false
	props.ClipsDescendants = true
	local b = UI.make("TextButton", props, { UI.corner(8), UI.stroke(UI.Colors.Gold, 1.2, 0.35) })
	UI.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(215, 196, 186)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(130, 110, 100)),
		}),
		Parent = b,
	})
	-- raised key: a darker lip along the bottom edge and a highlight along the top
	UI.make("Frame", {
		Name = "Lip",
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.new(1, 0, 0, 4),
		Position = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		ZIndex = b.ZIndex,
		Parent = b,
	})
	UI.make("Frame", {
		Name = "Shine",
		Size = UDim2.new(1, -8, 0, 1),
		Position = UDim2.new(0, 4, 0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		ZIndex = b.ZIndex,
		Parent = b,
	})
	local scale = UI.make("UIScale", { Scale = 1, Parent = b })
	-- light sweep
	local sweep = UI.make("Frame", {
		Name = "Sweep",
		Size = UDim2.new(0.35, 0, 2, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(-0.4, 0, 0.5, 0),
		Rotation = 20,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.82,
		ZIndex = b.ZIndex + 1,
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
	local hover = base:Lerp(Color3.fromRGB(255, 170, 110), 0.25)
	local info = TweenInfo.new(0.14, Enum.EasingStyle.Quad)
	b.MouseEnter:Connect(function()
		UI.sfx("hover")
		TweenService:Create(b, info, { BackgroundColor3 = hover }):Play()
		TweenService:Create(scale, info, { Scale = 1.03 }):Play()
		sweep.Position = UDim2.new(-0.4, 0, 0.5, 0)
		TweenService:Create(sweep, TweenInfo.new(0.55, Enum.EasingStyle.Quad), { Position = UDim2.new(1.4, 0, 0.5, 0) }):Play()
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
	b.Activated:Connect(function()
		UI.sfx("click")
		if onActivated then
			onActivated()
		end
	end)
	return b
end

-- Fade every visible element of a tree to alpha (0 = shown, 1 = hidden).
-- Remembers each element's own resting transparency.
function UI.fadeTree(root, alpha, time)
	local function base(inst, prop)
		local key = "Base" .. prop
		local v = inst:GetAttribute(key)
		if v == nil then
			v = inst[prop]
			inst:SetAttribute(key, v)
		end
		return v
	end
	local function apply(inst)
		local props = {}
		if inst:IsA("TextLabel") or inst:IsA("TextButton") then
			props.TextTransparency = base(inst, "TextTransparency") + (1 - base(inst, "TextTransparency")) * alpha
			props.TextStrokeTransparency = base(inst, "TextStrokeTransparency") + (1 - base(inst, "TextStrokeTransparency")) * alpha
		end
		if inst:IsA("GuiObject") then
			props.BackgroundTransparency = base(inst, "BackgroundTransparency") + (1 - base(inst, "BackgroundTransparency")) * alpha
		end
		if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
			props.ImageTransparency = base(inst, "ImageTransparency") + (1 - base(inst, "ImageTransparency")) * alpha
		end
		if inst:IsA("UIStroke") then
			props.Transparency = base(inst, "Transparency") + (1 - base(inst, "Transparency")) * alpha
		end
		if next(props) then
			TweenService:Create(inst, TweenInfo.new(time or 0.4, Enum.EasingStyle.Quad), props):Play()
		end
	end
	apply(root)
	for _, d in ipairs(root:GetDescendants()) do
		apply(d)
	end
end

-- Responsive scaling: panels are authored for ~1280x760 and scaled per screen.
-- Call it on individual panels (not on the ScreenGui).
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
