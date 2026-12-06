-- Cinematic layer: everything that makes moments feel directed.
--  * lobby: slow orbit around the campfire with depth of field (title-screen feel)
--  * night start: fade to black to hide the respawn, then a letterboxed title card
--    with a sting, a gold rule and a one-line omen
--  * victory / defeat: letterbox
--  * camera feel during play: sprint FOV, head bob, strafe tilt, breathing sway
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Cinematic = {}

local C, UI
local player = Players.LocalPlayer
local camera
local refs = {}
local lastPhase
local cardStamp = 0
local orbitAngle = 0
local lobbyCam = false
local dof
local bobT = 0
local fov = 70
local roll = 0

local NUMBERS = { "ONE", "TWO", "THREE" }
-- Under each night's title: where you're going tonight, and why it matters.
local OMENS = {
	"Tonight: reach the first camp, light a fire, survive until dawn.\nThe White Monastery is three nights away.",
	"Tonight: reach the second camp in the Stone Valley.\nOne more night after this, and the drum is home.",
	"Tonight: carry the drum inside the White Monastery walls and hold them until dawn.\nThen the worm sleeps for another hundred years.",
}

local function spaced(s)
	return s
end

---------------------------------------------------------------- letterbox + black

function Cinematic.letterbox(on, time)
	local h = on and 0.11 or 0
	UI.tween(refs.barTop, time or 0.8, { Size = UDim2.new(1, 0, h, 0) }, Enum.EasingStyle.Quint)
	UI.tween(refs.barBottom, time or 0.8, { Size = UDim2.new(1, 0, h, 0) }, Enum.EasingStyle.Quint)
end

function Cinematic.black(alpha, time)
	UI.tween(refs.black, time or 0.4, { BackgroundTransparency = 1 - alpha }, Enum.EasingStyle.Sine)
end

---------------------------------------------------------------- title cards

local function showCard(big, sub, omen, holdTime)
	local stamp = os.clock()
	cardStamp = stamp
	local card = refs.card
	refs.cardBig.Text = big
	refs.cardSub.Text = sub
	refs.cardOmen.Text = omen or ""
	card.Visible = true
	UI.fadeTree(card, 1, 0)
	refs.rule.Size = UDim2.new(0, 0, 0, 1)
	refs.cardScale.Scale = 1.08

	Cinematic.letterbox(true, 0.9)
	C.gui.Enabled = false
	if C.Audio then
		C.Audio.sting()
	end
	task.delay(0.15, function()
		UI.fadeTree(card, 0, 1.4)
		UI.tween(refs.cardScale, 5, { Scale = 1 }, Enum.EasingStyle.Sine)
		UI.tween(refs.rule, 1.6, { Size = UDim2.new(0, 360, 0, 1) }, Enum.EasingStyle.Quint)
	end)
	task.delay(holdTime or 4, function()
		if cardStamp ~= stamp then
			return
		end
		UI.fadeTree(card, 1, 1)
		Cinematic.letterbox(false, 1.2)
		task.wait(0.5)
		if cardStamp == stamp then
			C.gui.Enabled = true
		end
		task.wait(0.6)
		if cardStamp == stamp then
			card.Visible = false
		end
	end)
end

-- Panels routes "title" notifications here
function Cinematic.title(text)
	if string.find(text, "^Chapter 1") then
		-- the story, once, before the first chapter (dimmed so the words read clearly)
		Cinematic.black(0, 1.6)
		Cinematic.black(0.75, 0.8)
		showCard(
			"THE SHAMAN'S DRUM",
			"WHY YOU ARE HERE",
			"Old Shaman Oyuun is dead, and under the Gobi the Death Worm is waking.\n"
				.. "Only her drum, beaten inside the White Monastery, can put it back to sleep.\n"
				.. "Carry it there: three nights across the desert. Make camp each night. Keep the fire alive.",
			7
		)
		task.wait(7.6)
		Cinematic.black(0, 1.2)
		showCard(spaced("CHAPTER ONE"), spaced("THE LAST VILLAGE"), "Dusk is coming. Be gone before it falls.", 4.2)
		return
	end
	local n, name = string.match(text, "^Night (%d+): ([^%(]+)")
	if n then
		n = tonumber(n)
		name = string.gsub(name, "%s+$", "")
		local retry = string.find(text, "retry", 1, true) ~= nil
		Cinematic.black(0, 1.6)
		showCard(
			spaced("NIGHT " .. (NUMBERS[n] or tostring(n))),
			spaced(string.upper(name)),
			retry and "The night begins again." or OMENS[n],
			4.2
		)
		return
	end
	showCard(string.upper(text), "", nil, 3)
end

---------------------------------------------------------------- lobby orbit

local function lobbyFocus()
	local map = Workspace:FindFirstChild("GobiMap")
	local camp = map and map:FindFirstChild("Camp0")
	local pit = camp and camp:FindFirstChild("FirePit")
	if pit then
		return pit.Position
	end
	return nil
end

local function setLobbyCam(on)
	if on == lobbyCam then
		return
	end
	lobbyCam = on
	if on then
		camera.CameraType = Enum.CameraType.Scriptable
		dof.Enabled = true
	else
		camera.CameraType = Enum.CameraType.Custom
		local hum = C.Util.humanoid(player)
		if hum then
			camera.CameraSubject = hum
		end
		dof.Enabled = false
	end
end

---------------------------------------------------------------- occluder fade

-- Camels between the camera and you fade out locally
-- instead of filling the screen.
local faded = {}
local function fadeOccluders(hrp)
	local camPos = camera.CFrame.Position
	local toChar = hrp.Position - camPos
	local dist = toChar.Magnitude
	local now = {}
	local camels = Workspace:FindFirstChild("Camels")
	if dist > 0.5 and camels then
		-- camel parts are CanQuery = false, so test distance to the view line
		for _, m in ipairs(camels:GetChildren()) do
			local pivot = m:GetPivot().Position
			local rel = pivot - camPos
			local along = rel:Dot(toChar.Unit)
			if along > 0 and along < dist + 2 then
				local closest = camPos + toChar.Unit * along
				if (pivot - closest).Magnitude < 5 then
					now[m] = true
				end
			end
		end
	end
	for m in pairs(now) do
		if not faded[m] then
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 0.75
				end
			end
		end
	end
	for m in pairs(faded) do
		if not now[m] and m.Parent then
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 0
				end
			end
		end
	end
	faded = now
end

---------------------------------------------------------------- per-frame camera feel

local function cameraFeel(dt)
	local phase = C.State:GetAttribute("Phase") or "Lobby"
	-- lobby orbit
	if phase == "Lobby" then
		local focus = lobbyFocus()
		if focus and C.State:GetAttribute("MapReady") then
			setLobbyCam(true)
			if camera.CameraType ~= Enum.CameraType.Scriptable then
				camera.CameraType = Enum.CameraType.Scriptable
			end
			-- slow handheld-style drift in front of the camp: fire in the middle,
			-- the two gers framing it, dunes behind
			orbitAngle = orbitAngle + dt
			local t = orbitAngle
			local pos = focus + Vector3.new(math.sin(t * 0.05) * 7, 9 + math.sin(t * 0.07) * 0.8, -36 + math.sin(t * 0.03) * 4)
			local aim = focus + Vector3.new(math.sin(t * 0.04) * 2, 3, 8)
			camera.CFrame = CFrame.lookAt(pos, aim)
			camera.FieldOfView = 46
			dof.FocusDistance = (pos - focus).Magnitude
		end
		return
	end
	setLobbyCam(false)

	local hum = C.Util.humanoid(player)
	local hrp = C.Util.hrp(player)
	local alive = hum and hrp and hum.Health > 0 and not player:GetAttribute("Dead")
	local k = math.min(1, dt * 6)

	-- FOV: sprint kick, crouch tighten, scripted punches (C.fovPunch)
	local target = 70
	local moving = alive and hum.MoveDirection.Magnitude > 0.1
	if alive and moving and hum.WalkSpeed >= C.Config.SprintSpeed - 0.5 then
		target = 78
	elseif alive and hum.WalkSpeed <= C.Config.CrouchSpeed + 0.5 and hum.WalkSpeed > 0 then
		target = 65
	end
	target = target + (C.fovPunch or 0)
	fov = fov + (target - fov) * k
	camera.FieldOfView = fov

	if not alive or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end

	-- head bob scaled by actual ground speed
	local vel = hrp.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local speed = flat.Magnitude
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	local amp = 0
	if grounded and speed > 1 then
		bobT = bobT + dt * (speed * 0.75)
		amp = math.clamp(speed / 20, 0, 1)
	else
		bobT = bobT + dt * 1.2
	end
	local bobY = math.sin(bobT * 2) * 0.09 * amp
	local bobX = math.cos(bobT) * 0.06 * amp
	-- breathing sway when standing (stronger when freezing)
	local warmth = (player:GetAttribute("Warmth") or 100) / C.Config.Warmth.Max
	local shiver = warmth < 0.3 and (0.3 - warmth) * 0.02 or 0
	local t = os.clock()
	local breathe = math.sin(t * 1.3) * 0.0025 + (math.random() - 0.5) * shiver
	-- strafe tilt
	local right = camera.CFrame.RightVector
	local side = flat:Dot(right)
	roll = roll + ((-side / 20) * 0.025 - roll) * k

	camera.CFrame = camera.CFrame * CFrame.new(bobX, bobY, 0) * CFrame.Angles(breathe, 0, roll)
	fadeOccluders(hrp)
end

---------------------------------------------------------------- phase reactions

local function onPhase()
	local phase = C.State:GetAttribute("Phase")
	if phase == lastPhase then
		return
	end
	local prev = lastPhase
	lastPhase = phase
	if phase == "Intro" or phase == "Prep" then
		-- hide the respawn teleport; the title card fades us back in
		Cinematic.black(1, 0.35)
		local stamp = os.clock()
		refs.introStamp = stamp
		task.delay(4, function()
			if refs.introStamp == stamp then
				Cinematic.black(0, 1)
			end
		end)
	elseif phase == "Win" or phase == "Fail" then
		Cinematic.letterbox(true, 1.4)
	elseif prev == "Win" or prev == "Fail" then
		Cinematic.letterbox(false, 1)
	end
end

function Cinematic.init(ctx)
	C = ctx
	UI = ctx.UI
	camera = Workspace.CurrentCamera

	local sg = UI.make("ScreenGui", {
		Name = "GobiCinematic",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 8,
		Parent = player:WaitForChild("PlayerGui"),
	})
	refs.black = UI.make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Parent = sg,
	})
	refs.barTop = UI.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 5,
		Parent = sg,
	})
	refs.barBottom = UI.make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 5,
		Parent = sg,
	})

	-- title card
	local card = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.45, 0),
		Size = UDim2.new(0, 900, 0, 220),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
		Parent = sg,
	})
	UI.responsive(card)
	refs.cardScale = UI.make("UIScale", { Scale = 1, Parent = card })
	refs.card = card
	refs.cardSub = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		Font = UI.FontLabel,
		TextSize = 18,
		TextColor3 = UI.Colors.Gold,
		Text = "",
		ZIndex = 6,
		Parent = card,
	})
	refs.cardBig = UI.make("TextLabel", {
		Position = UDim2.new(0, 0, 0, 30),
		Size = UDim2.new(1, 0, 0, 90),
		Font = UI.FontDisplay,
		TextSize = 76,
		TextColor3 = UI.Colors.Text,
		Text = "",
		ZIndex = 6,
		Parent = card,
	})
	UI.textShadow(refs.cardBig, 0.5)
	refs.rule = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 132),
		Size = UDim2.new(0, 0, 0, 1),
		BackgroundColor3 = UI.Colors.Gold,
		ZIndex = 6,
		Parent = card,
	}, {
		UI.make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	refs.cardOmen = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 146),
		Size = UDim2.new(0, 760, 0, 30),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Font = UI.FontDisplay,
		TextSize = 22,
		TextColor3 = Color3.fromRGB(214, 206, 192),
		Text = "",
		ZIndex = 6,
		Parent = card,
	})

	dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "GobiLobbyDOF"
	dof.FarIntensity = 0.45
	dof.NearIntensity = 0.2
	dof.InFocusRadius = 20
	dof.FocusDistance = 24
	dof.Enabled = false
	dof.Parent = camera

	ctx.Cinematic = Cinematic
	ctx.fovPunch = 0

	C.State:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	onPhase()
	RunService:BindToRenderStep("GobiCameraFeel", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local ok, err = pcall(cameraFeel, dt)
		if not ok then
			warn("[Cinematic] " .. tostring(err))
		end
	end)
end

return Cinematic
