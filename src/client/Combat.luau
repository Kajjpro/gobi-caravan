-- Combat on this client: aim and attack input, weapon effects, hit feedback, damage numbers,
-- screen shake, damage flash, health bar. The server decides what was hit; this only asks and shows.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Combat = {}

local C, UI
local player = Players.LocalPlayer
local refs = {}

local holding = false
local nextLocal = 0 -- when the equipped weapon may swing again (client side, for spam control)
local shakeAmp, shakeUntil, shakeTotal = 0, 0, 1
local lastHealth = 100

---------------------------------------------------------------- helpers

local function equippedWeapon()
	local char = player.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	local id = tool and tool:GetAttribute("WeaponId")
	if id and C.Config.Weapons[id] then
		return id, C.Config.Weapons[id], tool
	end
	return nil
end

local function headPosition()
	local head = player.Character and player.Character:FindFirstChild("Head")
	return head and head.Position
end

local function sfx(key, volume, pitch, parent)
	local id = C.Config.Sounds[key]
	if not id or id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.5
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 140
	s.Parent = parent or Workspace.CurrentCamera
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
end

-- where the player is aiming, as a world point
local function aimPoint()
	local camera = Workspace.CurrentCamera
	local x, y
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		x, y = camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2
	elseif UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		x, y = camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2
	else
		local m = UserInputService:GetMouseLocation()
		x, y = m.X, m.Y
	end
	local ray = camera:ViewportPointToRay(x, y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { player.Character }
	local fx = Workspace:FindFirstChild("MonsterFX")
	if fx then
		table.insert(ignore, fx)
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 400, params)
	if hit then
		return hit.Position
	end
	return ray.Origin + ray.Direction * 400
end

function Combat.shake(strength, duration)
	if strength <= 0.01 then
		return
	end
	shakeAmp = math.max(shakeAmp * 0.6, strength)
	shakeTotal = duration
	shakeUntil = os.clock() + duration
end

---------------------------------------------------------------- effects

local fxFolder

local function fxPart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = fxFolder
	return p
end

-- a curved slash using a beam between two points on an arc in front of the swing
local function slashArc(origin, dir, range, arcDeg, color)
	local holder = fxPart({ Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, CFrame = CFrame.new(origin) })
	local a0 = Instance.new("Attachment")
	local a1 = Instance.new("Attachment")
	a0.Parent = holder
	a1.Parent = holder
	local half = math.rad(arcDeg / 2)
	local r = range * 0.8
	local base = CFrame.lookAt(origin, origin + dir)
	a0.WorldPosition = (base * CFrame.Angles(0, half, 0) * CFrame.new(0, -0.5, -r)).Position
	a1.WorldPosition = (base * CFrame.Angles(0, -half, 0) * CFrame.new(0, -0.5, -r)).Position
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(color or Color3.fromRGB(235, 240, 255))
	beam.LightEmission = 1
	beam.Segments = 14
	beam.CurveSize0 = -r * 0.55
	beam.CurveSize1 = r * 0.55
	beam.Width0 = 0.15
	beam.Width1 = 0.15
	beam.FaceCamera = true
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = holder
	TweenService:Create(beam, TweenInfo.new(0.22, Enum.EasingStyle.Quad), { Width0 = 1.1, Width1 = 1.1 }):Play()
	task.delay(0.3, function()
		holder:Destroy()
	end)
end

local function tracer(from, to, color, width, life)
	local dist = (to - from).Magnitude
	if dist < 0.5 then
		return
	end
	local p = fxPart({
		Size = Vector3.new(width, width, dist),
		CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -dist / 2),
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = 0.1,
	})
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad), { Transparency = 1, Size = Vector3.new(width * 0.2, width * 0.2, dist) }):Play()
	task.delay(life + 0.05, function()
		p:Destroy()
	end)
end

local function muzzleFlash(pos)
	local p = fxPart({ Size = Vector3.new(0.3, 0.3, 0.3), Transparency = 1, CFrame = CFrame.new(pos) })
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 200, 120)
	l.Brightness = 3
	l.Range = 18
	l.Parent = p
	TweenService:Create(l, TweenInfo.new(0.12), { Brightness = 0 }):Play()
	task.delay(0.15, function()
		p:Destroy()
	end)
end

local function onSwing(userId, id, origin, dir)
	local def = C.Config.Weapons[id]
	if not def then
		return
	end
	slashArc(origin, dir, def.Range, def.Arc, id == "Axe" and Color3.fromRGB(255, 210, 160) or Color3.fromRGB(225, 235, 255))
	sfx("Whoosh", 0.35, id == "Axe" and 0.8 or 1.3, nil)
end

local function onShot(userId, id, origin, endPoint)
	local isRifle = id == "Rifle"
	local from = origin + (endPoint - origin).Unit * 1.5 - Vector3.new(0, 0.35, 0)
	tracer(from, endPoint, isRifle and Color3.fromRGB(255, 230, 170) or Color3.fromRGB(230, 220, 190), isRifle and 0.22 or 0.1, isRifle and 0.16 or 0.22)
	if isRifle then
		muzzleFlash(from)
		sfx("Thunder", 0.4, 2.2)
	else
		sfx("Whoosh", 0.4, 1.7)
	end
end

-- floating damage number
local function damageNumber(pos, amount, killed, crit)
	local holder = fxPart({ Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, CFrame = CFrame.new(pos) })
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 120, 0, 40)
	bb.AlwaysOnTop = true
	bb.StudsOffsetWorldSpace = Vector3.new((math.random() - 0.5) * 2, 0.5, 0)
	bb.MaxDistance = 220
	bb.Adornee = holder
	bb.Parent = holder
	local color = killed and Color3.fromRGB(255, 120, 90) or (crit and UI.Colors.Gold or Color3.fromRGB(255, 244, 220))
	local l = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		Font = UI.FontHeavy,
		TextSize = (killed or crit) and 30 or 22,
		Text = tostring(amount),
		TextColor3 = color,
		Parent = bb,
	})
	UI.textShadow(l, 0.2)
	TweenService:Create(bb, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = bb.StudsOffsetWorldSpace + Vector3.new(0, 4.5, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.7, Enum.EasingStyle.Linear), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.8, function()
		holder:Destroy()
	end)
end

local function hitMarker(killed)
	local m = refs.marker
	m.Visible = true
	m.Rotation = killed and 45 or 0
	for _, l in ipairs(m:GetChildren()) do
		if l:IsA("Frame") then
			l.BackgroundColor3 = killed and UI.Colors.Danger or Color3.new(1, 1, 1)
		end
	end
	m.Size = UDim2.new(0, 34, 0, 34)
	UI.tween(m, 0.12, { Size = UDim2.new(0, 24, 0, 24) })
	local stamp = os.clock()
	refs.markerStamp = stamp
	task.delay(C.Config.Combat.HitMarker + (killed and 0.15 or 0), function()
		if refs.markerStamp == stamp then
			m.Visible = false
		end
	end)
	sfx(killed and "Creak" or "UIClick", killed and 0.35 or 0.3, killed and 0.6 or 1.8)
end

---------------------------------------------------------------- weight of a hit: camera punch and kill streaks

local fovKick = 0
local function cameraPunch(amount)
	fovKick = math.max(fovKick, amount)
end

local STREAK_WORDS = { [2] = "DOUBLE", [3] = "TRIPLE", [4] = "QUAD", [5] = "RAMPAGE" }
local streak = { n = 0, last = 0 }

local function buildStreak(gui)
	local f = UI.make("Frame", {
		Name = "Streak",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.36, 0),
		Size = UDim2.new(0, 320, 0, 70),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	refs.streakWord = UI.make("TextLabel", { Size = UDim2.new(1, 0, 0, 40), Font = UI.FontHeavy, TextSize = 36, TextColor3 = UI.Colors.Gold, Text = "", Parent = f })
	UI.textShadow(refs.streakWord, 0.15)
	refs.streakSub = UI.make("TextLabel", { Position = UDim2.new(0, 0, 0, 40), Size = UDim2.new(1, 0, 0, 22), Font = UI.FontBold, TextSize = 16, TextColor3 = Color3.fromRGB(255, 236, 200), Text = "", Parent = f })
	UI.textShadow(refs.streakSub, 0.25)
	refs.streakScale = Instance.new("UIScale")
	refs.streakScale.Parent = f
	refs.streak = f
end

local function onKill()
	local now = os.clock()
	streak.n = (now - streak.last < 4) and streak.n + 1 or 1
	streak.last = now
	if streak.n < 2 then
		return
	end
	local word = STREAK_WORDS[math.min(streak.n, 5)]
	refs.streakWord.Text = word .. " KILL"
	refs.streakWord.TextColor3 = streak.n >= 5 and UI.Colors.Danger or UI.Colors.Gold
	refs.streakSub.Text = "x" .. streak.n .. " streak"
	refs.streak.Visible = true
	refs.streakScale.Scale = 1.45
	UI.tween(refs.streakScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	UI.fadeTree(refs.streak, 0, 0.05)
	sfx("UIClick", 0.5, 0.7 + streak.n * 0.12)
	local mine = now
	task.delay(1.8, function()
		if streak.last == mine then
			UI.fadeTree(refs.streak, 1, 0.4)
		end
	end)
end

---------------------------------------------------------------- feedback to this player

local function onHurt(amount)
	local f = refs.flash
	f.BackgroundTransparency = math.clamp(0.75 - amount / 60, 0.35, 0.75)
	UI.tween(f, 0.45, { BackgroundTransparency = 1 })
	Combat.shake(math.clamp(amount / 40, 0.2, 0.9), 0.3)
end

local function onKnock(vec)
	local hrp = C.Util.hrp(player)
	if hrp then
		hrp.AssemblyLinearVelocity = vec
	end
end

local function onScreamHit()
	local f = refs.flash
	f.BackgroundColor3 = Color3.fromRGB(150, 180, 255)
	f.BackgroundTransparency = 0.6
	UI.tween(f, 0.8, { BackgroundTransparency = 1 })
	task.delay(0.9, function()
		f.BackgroundColor3 = Color3.fromRGB(200, 20, 20)
	end)
	Combat.shake(0.5, 0.8)
end

---------------------------------------------------------------- attacking

local lastEmptyNote = 0
-- out of cartridges: say where more come from (not every click)
function Combat.empty()
	if os.clock() - lastEmptyNote < 6 then
		return
	end
	lastEmptyNote = os.clock()
	local where = C.State:GetAttribute("Siege") and "the armory, the supply chest after each round, or the big monsters" or "the smith"
	if C.Panels and C.Panels.notify then
		C.Panels.notify("Out of rifle cartridges. Switch to the bow (2) and get more from " .. where .. ".", "warn")
	end
end

local function attack()
	local id, def, tool = equippedWeapon()
	if not id or not tool.Parent or tool.Parent ~= player.Character then
		return
	end
	if C.uiBlocking and C.uiBlocking() then
		return
	end
	if player:GetAttribute("Downed") or player:GetAttribute("Dead") then
		return
	end
	local now = os.clock()
	if now < nextLocal then
		return
	end
	-- an empty rifle only clicks
	if id == "Rifle" and (player:GetAttribute("Ammo") or 0) <= 0 then
		nextLocal = now + 0.5
		sfx("UIClick", 0.6, 0.55)
		Combat.empty()
		return
	end
	nextLocal = now + def.Cooldown
	local head = headPosition()
	local hrp = C.Util.hrp(player)
	if not head or not hrp then
		return
	end
	local target = aimPoint()
	local dir = target - head
	if dir.Magnitude < 3 then
		dir = Workspace.CurrentCamera.CFrame.LookVector
	end
	dir = dir.Unit
	-- turn the character toward the attack so the arc matches what you see
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude > 0.05 then
		hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat)
	end
	C.Remotes.get("Combat"):FireServer("Attack", dir)
	refs.cdFill.Size = UDim2.new(0, 0, 1, 0)
	refs.cdBack.Visible = true
	UI.tween(refs.cdFill, def.Cooldown, { Size = UDim2.new(1, 0, 1, 0) }, Enum.EasingStyle.Linear)
	task.delay(def.Cooldown, function()
		if os.clock() >= nextLocal - 0.01 then
			refs.cdBack.Visible = false
		end
	end)
end

---------------------------------------------------------------- UI

local function buildUI(gui)
	-- crosshair-style hit marker (centered on the cursor each frame)
	local marker = UI.make("Frame", {
		Name = "HitMarker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, 24, 0, 24),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	for _, rot in ipairs({ 45, -45 }) do
		UI.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 0),
			Size = UDim2.new(1, 0, 0, 3),
			Rotation = rot,
			BackgroundColor3 = Color3.new(1, 1, 1),
			ZIndex = 20,
			Parent = marker,
		})
	end
	refs.marker = marker

	-- weapon cooldown bar under the cursor
	refs.cdBack = UI.make("Frame", {
		Name = "Cooldown",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 46, 0, 4),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	}, { UI.corner(2) })
	refs.cdFill = UI.make("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Gold,
		ZIndex = 21,
		Parent = refs.cdBack,
	}, { UI.corner(2) })

	-- rifle cartridges, next to the cursor while the rifle is in hand
	refs.ammo = UI.make("TextLabel", {
		Name = "Ammo",
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.new(0, 120, 0, 18),
		Font = UI.FontLabel,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(236, 200, 120),
		Text = "",
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	UI.textShadow(refs.ammo, 0.3)

	-- red flash when hurt, and a pulsing edge when low
	refs.flash = UI.make("Frame", {
		Name = "HurtFlash",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(200, 20, 20),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Active = false,
		Parent = gui,
	})
	refs.low = UI.make("Frame", {
		Name = "LowHealth",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(150, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = gui,
	}, {
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.55, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})

	-- health bar, bottom center above the tool bar
	local bar = UI.make("Frame", {
		Name = "HealthBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -92),
		Size = UDim2.new(0, 260, 0, 12),
		BackgroundColor3 = Color3.fromRGB(10, 8, 10),
		BackgroundTransparency = 0.3,
		Visible = false,
		Parent = gui,
	}, { UI.corner(6), UI.stroke(UI.Colors.PanelEdge, 1, 0.6) })
	refs.hpFill = UI.make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Danger,
		Parent = bar,
	}, { UI.corner(6) })
	refs.hpText = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		Font = UI.FontLabel,
		TextSize = 10,
		Text = "",
		Parent = bar,
	})
	refs.hp = bar
end

local function update(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	-- health
	if hum then
		local hp, maxHp = hum.Health, hum.MaxHealth
		local phase = C.State:GetAttribute("Phase")
		local show = phase ~= "Lobby" and not player:GetAttribute("Dead")
		refs.hp.Visible = show and (hp < maxHp - 0.5 or C.State:GetAttribute("Fighting") == true)
		refs.hpFill.Size = UDim2.new(math.clamp(hp / maxHp, 0, 1), 0, 1, 0)
		refs.hpText.Text = math.ceil(hp) .. " / " .. math.floor(maxHp)
		local low = hp / maxHp < 0.3 and hp > 0
		refs.low.BackgroundTransparency = low and (0.55 + 0.25 * math.sin(os.clock() * 5)) or 1
		lastHealth = hp
	end
	-- the cursor-follow elements
	local m = UserInputService:GetMouseLocation()
	local inset = game:GetService("GuiService"):GetGuiInset()
	local pos = UDim2.new(0, m.X, 0, m.Y - inset.Y)
	refs.marker.Position = pos
	refs.cdBack.Position = UDim2.new(0, m.X, 0, m.Y - inset.Y + 22)
	local wid = equippedWeapon()
	if wid == "Rifle" then
		local n = player:GetAttribute("Ammo") or 0
		refs.ammo.Visible = true
		refs.ammo.Position = UDim2.new(0, m.X + 26, 0, m.Y - inset.Y)
		refs.ammo.Text = n > 0 and (n .. "  rounds") or "EMPTY"
		refs.ammo.TextColor3 = n == 0 and UI.Colors.Danger or (n <= 5 and UI.Colors.Warn or Color3.fromRGB(236, 200, 120))
	else
		refs.ammo.Visible = false
	end
	-- hold to keep swinging
	if holding then
		attack()
	end
end

---------------------------------------------------------------- camera shake (after the camera script)

local baseFov
local function applyFov()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if fovKick > 0.01 then
		baseFov = baseFov or cam.FieldOfView
		cam.FieldOfView = baseFov - fovKick
		fovKick = fovKick * 0.82
	elseif baseFov then
		cam.FieldOfView = baseFov
		baseFov = nil
		fovKick = 0
	end
end

local function applyShake()
	local now = os.clock()
	if now < shakeUntil then
		local k = (shakeUntil - now) / shakeTotal
		local a = shakeAmp * k * 0.35
		local cam = Workspace.CurrentCamera
		cam.CFrame = cam.CFrame * CFrame.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0) * CFrame.Angles(0, 0, (math.random() - 0.5) * a * 0.05)
	end
end

function Combat.init(ctx)
	C = ctx
	UI = ctx.UI
	ctx.shakeCamera = Combat.shake
	ctx.Combat = Combat
	fxFolder = Workspace:FindFirstChild("CombatFX") or Instance.new("Folder")
	fxFolder.Name = "CombatFX"
	fxFolder.Parent = Workspace

	buildUI(ctx.gui)
	buildStreak(ctx.gui)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			holding = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			holding = false
		end
	end)

	C.Remotes.get("Combat").OnClientEvent:Connect(function(kind, a, b, c, d, e)
		if kind == "Swing" then
			onSwing(a, b, c, d)
		elseif kind == "Shot" then
			onShot(a, b, c, d)
		elseif kind == "Hit" then
			-- a = model, b = damage, c = killed, d = position, e = crit
			damageNumber(d, b, c, e)
			hitMarker(c)
			if C.MonsterFX and C.MonsterFX.impact and typeof(a) == "Instance" and typeof(d) == "Vector3" then
				C.MonsterFX.impact(a, d, headPosition(), e, c)
			end
			cameraPunch(c and 2.6 or (e and 1.8 or 0.9))
			Combat.shake(c and 0.32 or (e and 0.22 or 0.1), c and 0.22 or 0.12)
			if c then
				onKill()
			end
		elseif kind == "Hurt" then
			onHurt(a)
		elseif kind == "Empty" then
			Combat.empty()
		elseif kind == "Knock" then
			onKnock(a)
		elseif kind == "Shake" then
			Combat.shake(a, b)
		elseif kind == "Scream" then
			local hrp = C.Util.hrp(player)
			if hrp and (hrp.Position - a).Magnitude < b then
				onScreamHit()
			end
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[Combat] " .. tostring(err))
		end
	end)
	RunService:BindToRenderStep("GobiCombatShake", Enum.RenderPriority.Camera.Value + 4, function()
		pcall(applyShake)
		pcall(applyFov)
	end)
end

return Combat
