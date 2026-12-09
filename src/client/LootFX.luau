-- How loot looks: drops arc out of the dead monster, land, spin and glint; when someone picks
-- one up it flies into them, and you see "+6 coins" over your own head. Purely visual: the
-- server decides who gets what (LootService).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local LootFX = {}

local C, UI
local player = Players.LocalPlayer
local live = {} -- part -> { land, from, t0, seed }

local NAMES = { Coins = "coins", Wood = "wood", Iron = "iron", Felt = "felt", Ammo = "cartridges" }
local COLORS = {
	Coins = Color3.fromRGB(255, 210, 90),
	Wood = Color3.fromRGB(210, 160, 110),
	Iron = Color3.fromRGB(200, 200, 210),
	Felt = Color3.fromRGB(250, 246, 236),
	Ammo = Color3.fromRGB(236, 196, 110),
}

local function sfx(key, volume, pitch)
	local id = C.Config.Sounds[key]
	if not id or id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.Parent = Workspace.CurrentCamera
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
end

local function track(part)
	if part.Name ~= "Drop" or live[part] then
		return
	end
	local from = part:GetAttribute("From")
	live[part] = { land = part.CFrame, from = typeof(from) == "Vector3" and from or part.Position, t0 = os.clock(), seed = math.random() * 6.28 }
	local kind = part:GetAttribute("Kind")
	if kind == "Coins" then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 90)
		light.Range = 7
		light.Brightness = 1.2
		light.Parent = part
		local glint = Instance.new("ParticleEmitter")
		glint.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		glint.Color = ColorSequence.new(Color3.fromRGB(255, 230, 140))
		glint.Rate = 4
		glint.Lifetime = NumberRange.new(0.5, 0.9)
		glint.Speed = NumberRange.new(0.5, 1.5)
		glint.Size = NumberSequence.new(0.25)
		glint.LightEmission = 1
		glint.Parent = part
	end
end

local function popup(text, color)
	local hrp = C.Util.hrp(player)
	if not hrp then
		return
	end
	local holder = Instance.new("Part")
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CFrame = hrp.CFrame + Vector3.new(0, 3.2, 0)
	holder.Parent = Workspace
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 160, 0, 30)
	bb.AlwaysOnTop = true
	bb.Adornee = holder
	bb.Parent = holder
	local l = UI.make("TextLabel", { Size = UDim2.new(1, 0, 1, 0), Font = UI.FontHeavy, TextSize = 22, TextColor3 = color, Text = text, Parent = bb })
	UI.textShadow(l, 0.25)
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.9), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1, function()
		holder:Destroy()
	end)
end

local function flyTo(pos, kind, userId)
	local target = Players:GetPlayerByUserId(userId)
	local char = target and target.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(0.7, 0.7, 0.7)
	orb.Material = Enum.Material.Neon
	orb.Color = COLORS[kind] or Color3.new(1, 1, 1)
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CFrame = CFrame.new(pos)
	orb.Parent = Workspace
	local trail0, trail1 = Instance.new("Attachment"), Instance.new("Attachment")
	trail0.Position = Vector3.new(0, 0.25, 0)
	trail1.Position = Vector3.new(0, -0.25, 0)
	trail0.Parent, trail1.Parent = orb, orb
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = trail0, trail1
	trail.Lifetime = 0.25
	trail.Color = ColorSequence.new(orb.Color)
	trail.LightEmission = 1
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = orb
	local t0 = os.clock()
	local start = pos
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = math.min(1, (os.clock() - t0) / 0.38)
		if not hrp.Parent or k >= 1 then
			conn:Disconnect()
			orb:Destroy()
			return
		end
		-- a quick hop up, then a pull into the chest of whoever picked it up
		local e = k * k
		local p = start:Lerp(hrp.Position + Vector3.new(0, 0.8, 0), e) + Vector3.new(0, math.sin(k * math.pi) * 3, 0)
		orb.CFrame = CFrame.new(p)
	end)
end

function LootFX.init(ctx)
	C = ctx
	UI = ctx.UI
	local folder = Workspace:WaitForChild("Loot", 30)
	if folder then
		for _, d in ipairs(folder:GetChildren()) do
			track(d)
		end
		folder.ChildAdded:Connect(function(d)
			task.defer(track, d)
		end)
		folder.ChildRemoved:Connect(function(d)
			live[d] = nil
		end)
	end

	C.Remotes.get("Loot").OnClientEvent:Connect(function(kind, a, b, c, d)
		if kind == "Picked" then
			-- a = position, b = loot kind, c = amount, d = userId
			flyTo(a, b, d)
			if d == player.UserId then
				popup("+" .. c .. " " .. (NAMES[b] or ""), COLORS[b] or Color3.new(1, 1, 1))
				sfx(b == "Coins" and "UIClick" or "Creak", 0.35, b == "Coins" and (1.6 + math.random() * 0.3) or 1.3)
			end
		elseif kind == "Chest" then
			if C.MonsterFX then
				C.MonsterFX.dust(a, 18, 4, Color3.fromRGB(255, 214, 130))
				C.MonsterFX.ring(a - Vector3.new(0, 1.5, 0), 8, Color3.fromRGB(255, 220, 140), 0.6, 0.3)
			end
			sfx("ClockChime", 0.5, 1.1)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for part, e in pairs(live) do
			if not part.Parent then
				live[part] = nil
			else
				local age = now - e.t0
				local landPos = e.land.Position
				if age < 0.55 then
					-- the arc out of the body
					local k = age / 0.55
					local p = e.from:Lerp(landPos, k) + Vector3.new(0, math.sin(k * math.pi) * 4, 0)
					part.CFrame = CFrame.new(p) * CFrame.Angles(age * 14, age * 9, 0)
				else
					-- lying there: a slow spin and a gentle bob, so it catches the eye
					local bob = math.sin(now * 2.6 + e.seed) * 0.22
					part.CFrame = CFrame.new(landPos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, now * 2 + e.seed, 0)
				end
			end
		end
	end)
end

return LootFX
