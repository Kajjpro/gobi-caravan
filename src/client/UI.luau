-- Жижиг UI туслах: элемент үүсгэх, өнгө, фонт.
local UI = {}

UI.Font = Enum.Font.SourceSans
UI.FontBold = Enum.Font.SourceSansBold
UI.FontSemi = Enum.Font.SourceSansSemibold

UI.Colors = {
	Bg = Color3.fromRGB(14, 14, 20),
	Panel = Color3.fromRGB(22, 20, 26),
	Text = Color3.fromRGB(240, 232, 218),
	Muted = Color3.fromRGB(170, 160, 145),
	Sand = Color3.fromRGB(214, 176, 120),
	Warm = Color3.fromRGB(255, 150, 60),
	Cold = Color3.fromRGB(120, 180, 255),
	Danger = Color3.fromRGB(230, 70, 60),
	Warn = Color3.fromRGB(240, 180, 60),
	Good = Color3.fromRGB(110, 210, 130),
	Info = Color3.fromRGB(200, 200, 210),
}

function UI.make(className, props, children)
	local inst = Instance.new(className)
	if className == "TextLabel" or className == "TextButton" then
		inst.Font = UI.FontSemi
		inst.TextColor3 = UI.Colors.Text
		inst.BackgroundTransparency = 1
		inst.TextSize = 18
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
	return UI.make("UICorner", { CornerRadius = UDim.new(0, r or 8) })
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
		Color = color or UI.Colors.Sand,
		Thickness = thickness or 1,
		Transparency = transparency or 0.6,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- Хагас тунгалаг харанхуй хайрцаг
function UI.panel(props, children)
	local p = UI.make("Frame", props, children)
	if props.BackgroundColor3 == nil then
		p.BackgroundColor3 = UI.Colors.Panel
	end
	if props.BackgroundTransparency == nil then
		p.BackgroundTransparency = 0.25
	end
	UI.corner(10).Parent = p
	return p
end

return UI
