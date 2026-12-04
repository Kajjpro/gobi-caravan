-- Дэлгэцийн эффект: хүйтний хүрээ, өнгө, хорхойн чичрэл, элсэн шуурга,
-- тодруулалт, хөтчийн тэмдэг, хорхойн зөн, айлгах дэлгэц, үхсэн үед ажиглах камер.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Effects = {}

local C, UI
local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera
local frost = {}
local cc
local sandPart, sandEmitter
local rumble
local shake = 0
local jumpscareGui

---------------------------------------------------------------- хүйтэн

local function buildFrost(gui)
	local holder = UI.make("Frame", {
		Name = "Frost",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 0,
		Parent = gui,
	})
	local dirs = {
		{ UDim2.new(1, 0, 0.35, 0), UDim2.new(0, 0, 0, 0), 90 },
		{ UDim2.new(1, 0, 0.35, 0), UDim2.new(0, 0, 0.65, 0), -90 },
		{ UDim2.new(0.3, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0 },
		{ UDim2.new(0.3, 0, 1, 0), UDim2.new(0.7, 0, 0, 0), 180 },
	}
	for _, d in ipairs(dirs) do
		local f = UI.make("Frame", {
			Size = d[1],
			Position = d[2],
			BackgroundColor3 = Color3.fromRGB(200, 225, 255),
			BackgroundTransparency = 0,
			Parent = holder,
		})
		UI.make("UIGradient", {
			Rotation = d[3],
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = f,
		})
		table.insert(frost, f)
	end
	return holder
end

---------------------------------------------------------------- айлгах дэлгэц

local function playLocal(id)
	if id and id ~= "" then
		local snd = Instance.new("Sound")
		snd.SoundId = id
		snd.Volume = 1
		snd.Parent = Workspace.CurrentCamera
		snd:Play()
		snd.Ended:Connect(function()
			snd:Destroy()
		end)
	end
end

local function jumpscare(kind)
	local f = jumpscareGui
	f.Visible = true
	f.BackgroundTransparency = 0
	local eyes = f:FindFirstChild("Eyes")
	local color = Color3.fromRGB(255, 40, 30)
	if kind == "almas" or kind == "fake" then
		color = Color3.fromRGB(255, 220, 150)
	elseif kind == "worm" then
		color = Color3.fromRGB(120, 0, 0)
	end
	for _, e in ipairs(eyes:GetChildren()) do
		if e:IsA("Frame") then
			e.BackgroundColor3 = color
		end
	end
	local word = f:FindFirstChild("Word")
	word.Text = (kind == "fake") and "ЭНЭ ЧИНИЙ НАЙЗ БИШ" or ""
	playLocal(C.Config.Sounds.Jumpscare)
	shake = 3
	task.delay(0.9, function()
		TweenService:Create(f, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		task.wait(0.6)
		f.Visible = false
	end)
end

local function buildJumpscare(fullGui)
	local f = UI.make("Frame", {
		Name = "Jumpscare",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		Visible = false,
		ZIndex = 50,
		Parent = fullGui,
	})
	local eyes = UI.make("Frame", {
		Name = "Eyes",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 0),
		Size = UDim2.new(0, 360, 0, 90),
		BackgroundTransparency = 1,
		ZIndex = 51,
		Parent = f,
	})
	for i = 0, 1 do
		UI.make("Frame", {
			Position = UDim2.new(i * 0.62, 0, 0, 0),
			Size = UDim2.new(0.38, 0, 1, 0),
			BackgroundColor3 = Color3.fromRGB(255, 40, 30),
			ZIndex = 52,
			Parent = eyes,
		}, { UI.corner(60) })
	end
	UI.make("TextLabel", {
		Name = "Word",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.62, 0),
		Size = UDim2.new(0.9, 0, 0, 60),
		Font = UI.FontBold,
		TextSize = 46,
		TextColor3 = Color3.fromRGB(230, 220, 200),
		Text = "",
		ZIndex = 52,
		Parent = f,
	})
	jumpscareGui = f
end

---------------------------------------------------------------- тодруулалт, тэмдэг

local function reveal(list, duration)
	for _, inst in ipairs(list or {}) do
		if typeof(inst) == "Instance" and inst.Parent then
			local h = Instance.new("Highlight")
			h.FillColor = Color3.fromRGB(255, 60, 40)
			h.FillTransparency = 0.5
			h.OutlineColor = Color3.fromRGB(255, 220, 200)
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.Adornee = inst
			h.Parent = inst
			task.delay(duration or 6, function()
				h:Destroy()
			end)
		end
	end
	-- богино zoom
	local fov = camera.FieldOfView
	if C.Util.hasRole(player, "Watchman") then
		TweenService:Create(camera, TweenInfo.new(0.25), { FieldOfView = 45 }):Play()
		task.delay(1.2, function()
			TweenService:Create(camera, TweenInfo.new(0.4), { FieldOfView = fov }):Play()
		end)
	end
end

local function marker(pos, duration, color, text)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(60, 1.2, 1.2)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.35
	p.Parent = Workspace
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 200, 0, 40)
	bb.StudsOffset = Vector3.new(0, 4, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = p
	bb.Parent = p
	UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		Font = UI.FontBold,
		TextSize = 22,
		TextColor3 = color,
		TextStrokeTransparency = 0.3,
		Text = text,
		Parent = bb,
	})
	task.delay(duration, function()
		p:Destroy()
	end)
end

---------------------------------------------------------------- ажиглах камер

Effects.spectating = nil
local function aliveOthers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and not p:GetAttribute("Dead") then
			local hum = C.Util.humanoid(p)
			if hum and hum.Health > 0 then
				table.insert(list, p)
			end
		end
	end
	return list
end

local function nextSpectate()
	local list = aliveOthers()
	if #list == 0 then
		Effects.spectating = nil
		return
	end
	local idx = 1
	for i, p in ipairs(list) do
		if p == Effects.spectating then
			idx = i % #list + 1
		end
	end
	Effects.spectating = list[idx]
end

---------------------------------------------------------------- шинэчлэл

local function update(dt)
	local phase = C.State:GetAttribute("Phase")
	local inNight = phase == "Travel" or phase == "Camp"

	-- хүйтэн
	local warmth = player:GetAttribute("Warmth") or 100
	local cold = 0
	if inNight then
		cold = math.clamp(1 - warmth / 60, 0, 1)
	end
	if player:GetAttribute("Downed") then
		cold = 1
	end
	for _, f in ipairs(frost) do
		f.BackgroundTransparency = 1 - cold * 0.75
	end
	cc.Saturation = -0.6 * cold
	cc.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(190, 215, 255), cold)

	-- хорхойн чичрэл
	local wormShake = 0
	local wm = Workspace:FindFirstChild("WormMarker")
	local hrp = C.Util.hrp(player)
	if wm and hrp then
		local d = C.Util.flatDist(wm.Position, hrp.Position)
		local st = wm:GetAttribute("State")
		local range = (st == "Hunt") and 70 or 45
		wormShake = math.clamp(1 - d / range, 0, 1) * 0.5
		if st == "Telegraph" and d < 30 then
			wormShake = 2
		end
	end
	shake = math.max(shake - dt * 3, wormShake)
	if rumble then
		rumble.Volume = math.clamp(wormShake, 0, 1)
	end

	-- элсэн шуурга
	local gust = C.State:GetAttribute("Wind") == "Gust" and inNight
	if sandEmitter then
		sandEmitter.Enabled = gust
		sandPart.CFrame = camera.CFrame * CFrame.new(0, 0, -10)
	end

	-- үхсэн үед ажиглах
	local dead = player:GetAttribute("Dead") == true and inNight
	C.spectating = Effects.spectating
	if dead then
		if not Effects.spectating or Effects.spectating:GetAttribute("Dead") or not Effects.spectating.Parent then
			nextSpectate()
		end
		local hum = C.Util.humanoid(Effects.spectating)
		if hum then
			camera.CameraSubject = hum
		end
	elseif Effects.spectating then
		Effects.spectating = nil
		local myHum = C.Util.humanoid(player)
		if myHum then
			camera.CameraSubject = myHum
		end
	end
end

function Effects.init(ctx)
	C = ctx
	UI = ctx.UI

	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "GobiCold"
	cc.Parent = Lighting

	buildFrost(ctx.gui)
	local fullGui = player:WaitForChild("PlayerGui"):WaitForChild("GobiOverlay")
	buildJumpscare(fullGui)

	-- элсэн шуурганы бөөм
	sandPart = Instance.new("Part")
	sandPart.Name = "SandStorm"
	sandPart.Anchored = true
	sandPart.CanCollide = false
	sandPart.CanQuery = false
	sandPart.CanTouch = false
	sandPart.Transparency = 1
	sandPart.Size = Vector3.new(60, 30, 4)
	sandPart.Parent = Workspace
	sandEmitter = Instance.new("ParticleEmitter")
	sandEmitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	sandEmitter.Color = ColorSequence.new(Color3.fromRGB(200, 165, 115))
	sandEmitter.Rate = 120
	sandEmitter.Lifetime = NumberRange.new(1, 2)
	sandEmitter.Speed = NumberRange.new(30, 45)
	sandEmitter.EmissionDirection = Enum.NormalId.Right
	sandEmitter.SpreadAngle = Vector2.new(15, 15)
	sandEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 8) })
	sandEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	sandEmitter.Enabled = false
	sandEmitter.Parent = sandPart

	if C.Config.Sounds.WormRumble ~= "" then
		rumble = Instance.new("Sound")
		rumble.SoundId = C.Config.Sounds.WormRumble
		rumble.Looped = true
		rumble.Volume = 0
		rumble.Parent = Workspace.CurrentCamera
		rumble:Play()
	end
	if C.Config.Sounds.Ambience ~= "" then
		local amb = Instance.new("Sound")
		amb.SoundId = C.Config.Sounds.Ambience
		amb.Looped = true
		amb.Volume = 0.4
		amb.Parent = Workspace.CurrentCamera
		amb:Play()
	end

	C.Remotes.get("Reveal").OnClientEvent:Connect(reveal)
	C.Remotes.get("Ping").OnClientEvent:Connect(function(pos, duration, who)
		marker(pos, duration or 8, Color3.fromRGB(90, 170, 255), "Хөтч: энд!")
	end)
	C.Remotes.get("WormVision").OnClientEvent:Connect(function(pos)
		marker(pos, 3, Color3.fromRGB(255, 50, 40), "ХОРХОЙ")
	end)
	C.Remotes.get("Jumpscare").OnClientEvent:Connect(jumpscare)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if player:GetAttribute("Dead") and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			nextSpectate()
		end
	end)

	RunService.Heartbeat:Connect(update)
	-- камер чичрэл: камер шинэчлэгдсэний дараа
	RunService:BindToRenderStep("GobiShake", Enum.RenderPriority.Camera.Value + 1, function()
		if shake > 0.01 then
			local s = shake * 0.02
			camera.CFrame = camera.CFrame * CFrame.Angles(
				(math.random() - 0.5) * s,
				(math.random() - 0.5) * s,
				(math.random() - 0.5) * s * 0.5
			)
		end
	end)
end

return Effects
