-- Custom interaction prompts: a key cap inside a radial hold ring, with action
-- and object text beside it. Fades and scales in, the ring fills while holding,
-- and it pulses when the action completes. Works with keyboard, gamepad and touch.
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Prompts = {}

local C, UI
local player = Players.LocalPlayer
local folder
local active = {} -- prompt -> ui

local GAMEPAD = {
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
}

local function keyText(prompt, inputType)
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return GAMEPAD[prompt.GamepadKeyCode] or "X"
	end
	local k = prompt.KeyboardKeyCode
	return string.upper(string.sub(k.Name, 1, 3))
end

-- Half of a radial ring. side = "Right" (0..50%) or "Left" (50..100%).
local function halfRing(parent, side, size, color)
	local clip = UI.make("Frame", {
		Name = side,
		Position = side == "Right" and UDim2.new(0.5, 0, 0, 0) or UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(0.5, 0, 1, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 3,
		Parent = parent,
	})
	local inset = 4
	local ring = UI.make("Frame", {
		Position = side == "Right" and UDim2.new(0, inset - (size + inset * 2) / 2, 0, inset) or UDim2.new(0, inset, 0, inset),
		Size = UDim2.new(0, size, 0, size),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = clip,
	}, { UI.make("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local stroke = UI.make("UIStroke", {
		Color = color,
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = ring,
	})
	local grad = UI.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.501, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Rotation = 0,
		Parent = stroke,
	})
	return grad
end

local function setProgress(ui, p)
	p = math.clamp(p, 0, 1)
	ui.right.Rotation = math.clamp(p * 360, 0, 180)
	ui.left.Rotation = math.clamp(p * 360, 180, 360)
end

local function build(prompt, inputType)
	local adornee = prompt.Parent
	if not adornee or not (adornee:IsA("BasePart") or adornee:IsA("Attachment") or adornee:IsA("Model")) then
		return nil
	end
	local bb = UI.make("BillboardGui", {
		Name = "Prompt",
		AlwaysOnTop = true,
		LightInfluence = 0,
		Size = UDim2.new(0, 320, 0, 64),
		SizeOffset = Vector2.new(0.36, 0),
		StudsOffset = Vector3.new(0, 1.2, 0),
		Adornee = adornee,
		Active = true,
		Parent = folder,
	})
	local root = UI.make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Parent = bb,
	})
	local scale = UI.make("UIScale", { Scale = 0.6, Parent = root })

	-- ring holder
	local holder = UI.make("Frame", {
		Position = UDim2.new(0, 6, 0.5, -26),
		Size = UDim2.new(0, 52, 0, 52),
		BackgroundColor3 = Color3.fromRGB(10, 10, 16),
		BackgroundTransparency = 0.25,
		Parent = root,
	}, {
		UI.make("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UI.make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Transparency = 0.75 }),
	})
	-- faint full track
	UI.make("Frame", {
		Position = UDim2.new(0, 4, 0, 4),
		Size = UDim2.new(0, 44, 0, 44),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = holder,
	}, {
		UI.make("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UI.make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, Transparency = 0.82 }),
	})
	local right = halfRing(holder, "Right", 44, UI.Colors.Gold)
	local left = halfRing(holder, "Left", 44, UI.Colors.Gold)

	local key = keyText(prompt, inputType)
	local cap = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, (#key > 1) and 34 or 26, 0, 26),
		BackgroundColor3 = Color3.fromRGB(244, 236, 220),
		Text = key,
		Font = UI.FontBold,
		TextSize = (#key > 1) and 12 or 16,
		TextColor3 = Color3.fromRGB(18, 16, 22),
		ZIndex = 4,
		Parent = holder,
	}, { UI.corner(6) })

	local action = UI.make("TextLabel", {
		Position = UDim2.new(0, 70, 0.5, -20),
		Size = UDim2.new(1, -74, 0, 22),
		Font = UI.FontBold,
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Text,
		Text = prompt.ActionText,
		Parent = root,
	})
	UI.textShadow(action, 0.4)
	local object = UI.make("TextLabel", {
		Position = UDim2.new(0, 70, 0.5, 3),
		Size = UDim2.new(1, -74, 0, 16),
		Font = UI.FontLabel,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UI.Colors.Sand,
		Text = string.upper(prompt.ObjectText),
		Parent = root,
	})
	UI.textShadow(object, 0.5)

	-- touch: the whole prompt is a button
	if inputType == Enum.ProximityPromptInputType.Touch or prompt.ClickablePrompt then
		local btn = UI.make("TextButton", {
			Size = UDim2.new(1, 0, 1, 0),
			Text = "",
			ZIndex = 6,
			Parent = root,
		})
		btn.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				prompt:InputHoldBegin()
			end
		end)
		btn.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				prompt:InputHoldEnd()
			end
		end)
	end

	local ui = {
		bb = bb,
		root = root,
		scale = scale,
		right = right,
		left = left,
		cap = cap,
		action = action,
		object = object,
		holder = holder,
		holding = false,
		holdStart = 0,
		progress = 0,
		conns = {},
	}
	setProgress(ui, 0)

	-- appear
	UI.fadeTree(root, 1, 0)
	UI.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	UI.fadeTree(root, 0, 0.2)

	table.insert(ui.conns, prompt.PromptButtonHoldBegan:Connect(function()
		ui.holding = true
		ui.holdStart = os.clock()
		UI.tween(cap, 0.1, { Size = UDim2.new(0, cap.Size.X.Offset - 4, 0, 22) })
	end))
	table.insert(ui.conns, prompt.PromptButtonHoldEnded:Connect(function()
		ui.holding = false
		UI.tween(cap, 0.15, { Size = UDim2.new(0, (#key > 1) and 34 or 26, 0, 26) })
	end))
	table.insert(ui.conns, prompt.Triggered:Connect(function()
		ui.holding = false
		ui.progress = 1
		setProgress(ui, 1)
		UI.sfx("click")
		scale.Scale = 1.12
		UI.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		holder.BackgroundColor3 = UI.Colors.Gold
		UI.tween(holder, 0.5, { BackgroundColor3 = Color3.fromRGB(10, 10, 16) })
		task.delay(0.35, function()
			ui.progress = 0
			if ui.bb.Parent then
				setProgress(ui, 0)
			end
		end)
	end))
	table.insert(ui.conns, prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
		action.Text = prompt.ActionText
	end))
	table.insert(ui.conns, prompt:GetPropertyChangedSignal("ObjectText"):Connect(function()
		object.Text = string.upper(prompt.ObjectText)
	end))
	return ui
end

local function destroy(prompt)
	local ui = active[prompt]
	if not ui then
		return
	end
	active[prompt] = nil
	for _, c in ipairs(ui.conns) do
		c:Disconnect()
	end
	UI.tween(ui.scale, 0.18, { Scale = 0.7 })
	UI.fadeTree(ui.root, 1, 0.18)
	task.delay(0.2, function()
		ui.bb:Destroy()
	end)
end

local function customize(prompt)
	if prompt:IsA("ProximityPrompt") then
		prompt.Style = Enum.ProximityPromptStyle.Custom
	end
end

function Prompts.init(ctx)
	C = ctx
	UI = ctx.UI
	-- a ScreenGui with ResetOnSpawn off survives respawns (a plain Folder would not)
	folder = UI.make("ScreenGui", {
		Name = "GobiPrompts",
		ResetOnSpawn = false,
		DisplayOrder = 3,
		Parent = player:WaitForChild("PlayerGui"),
	})

	for _, d in ipairs(Workspace:GetDescendants()) do
		customize(d)
	end
	Workspace.DescendantAdded:Connect(customize)

	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		destroy(prompt)
		local ui = build(prompt, inputType)
		if ui then
			active[prompt] = ui
		end
	end)
	ProximityPromptService.PromptHidden:Connect(destroy)

	RunService.RenderStepped:Connect(function()
		for prompt, ui in pairs(active) do
			if ui.holding and prompt.HoldDuration > 0 then
				ui.progress = (os.clock() - ui.holdStart) / prompt.HoldDuration
				setProgress(ui, ui.progress)
			elseif not ui.holding and ui.progress > 0 and ui.progress < 1 then
				ui.progress = math.max(0, ui.progress - 0.08)
				setProgress(ui, ui.progress)
			end
		end
	end)
end

return Prompts
