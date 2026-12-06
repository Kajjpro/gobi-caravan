-- Controls: sprint, crouch, lantern, scan, mark, camels kneel.
-- ContextActionService gives mobile players on-screen buttons automatically.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Input = {}

local C
local player = Players.LocalPlayer
local sprintHeld = false
local crouchHeld = false
local wasDowned = false

local function action(name, arg)
	C.Remotes.get("Action"):FireServer(name, arg)
end

local function pingPosition()
	local camera = Workspace.CurrentCamera
	local x, y
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		x, y = camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2
	else
		local m = UserInputService:GetMouseLocation()
		x, y = m.X, m.Y
	end
	local ray = camera:ViewportPointToRay(x, y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	if hit then
		return hit.Position
	end
	return nil
end

local function bind()
	local function hold(setter)
		return function(_, state)
			if state == Enum.UserInputState.Begin then
				setter(true)
			elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				setter(false)
			end
			return Enum.ContextActionResult.Pass
		end
	end
	local function press(fn)
		return function(_, state)
			if state == Enum.UserInputState.Begin then
				fn()
			end
			return Enum.ContextActionResult.Pass
		end
	end

	ContextActionService:BindAction("GobiSprint", hold(function(v)
		sprintHeld = v
	end), true, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3)
	ContextActionService:BindAction("GobiCrouch", hold(function(v)
		crouchHeld = v
	end), true, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonR3)
	ContextActionService:BindAction("GobiLantern", press(function()
		action("Lantern")
	end), true, Enum.KeyCode.L, Enum.KeyCode.F, Enum.KeyCode.DPadUp)
	ContextActionService:BindAction("GobiWatch", press(function()
		action("Watch")
	end), true, Enum.KeyCode.B, Enum.KeyCode.DPadLeft)
	ContextActionService:BindAction("GobiPing", press(function()
		local pos = pingPosition()
		if pos then
			action("Ping", pos)
		end
	end), true, Enum.KeyCode.G, Enum.KeyCode.DPadRight)
	ContextActionService:BindAction("GobiKneel", press(function()
		action("Kneel")
	end), true, Enum.KeyCode.K, Enum.KeyCode.DPadDown)

	ContextActionService:SetTitle("GobiSprint", "Sprint")
	ContextActionService:SetTitle("GobiCrouch", "Crouch")
	ContextActionService:SetTitle("GobiLantern", "Lantern")
	ContextActionService:SetTitle("GobiWatch", "Scan")
	ContextActionService:SetTitle("GobiPing", "Mark")
	ContextActionService:SetTitle("GobiKneel", "Kneel")
end

-- Adjust prompt hold times by role (this client only)
local function updatePrompts()
	local keeper = C.Util.hasRole(player, "FireKeeper")
	for _, p in ipairs(CollectionService:GetTagged("FirePrompt")) do
		p.HoldDuration = keeper and C.Config.Fire.KeeperLightTime or C.Config.Fire.LightTime
	end
	local solo = #Players:GetPlayers() <= 1
	for _, p in ipairs(CollectionService:GetTagged("GerPrompt")) do
		p.HoldDuration = solo and C.Config.Ger.BuildTimeSolo or C.Config.Ger.BuildTimeDuo
	end
end

local function onCharacter(char)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if hrp then
		-- after the server places us, point the camera the way the character faces
		task.delay(0.5, function()
			if hrp.Parent then
				local look = hrp.CFrame.LookVector
				Workspace.CurrentCamera.CFrame = CFrame.lookAt(hrp.Position - look * 12 + Vector3.new(0, 5, 0), hrp.Position + look * 20)
			end
		end)
		local prompt = hrp:WaitForChild("CarryPrompt", 10)
		if prompt then
			prompt.MaxActivationDistance = 0 -- you can't carry yourself
		end
	end
end

local function step()
	local hum = C.Util.humanoid(player)
	if not hum or player:GetAttribute("Dead") then
		return
	end
	local downed = player:GetAttribute("Downed") == true
	if downed then
		hum.WalkSpeed = 0
		hum.JumpHeight = 0
		wasDowned = true
		return
	end
	if wasDowned then
		wasDowned = false
		hum.PlatformStand = false
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	local Config = C.Config
	local carrying = (player:GetAttribute("Carrying") or 0) ~= 0
	local moving = hum.MoveDirection.Magnitude > 0.1
	local speed = Config.WalkSpeed
	if carrying then
		speed = Config.CarrySpeed
	elseif crouchHeld then
		speed = Config.CrouchSpeed
	elseif sprintHeld and moving then
		speed = Config.SprintSpeed
	end
	local slowUntil = player:GetAttribute("SlowUntil")
	if slowUntil and slowUntil > workspace:GetServerTimeNow() then
		speed = speed * 0.55 -- chilled / slowed by a monster
	end
	hum.WalkSpeed = speed
	hum.JumpHeight = (crouchHeld or carrying) and 0 or 7.2
	local target = crouchHeld and Vector3.new(0, -1.6, 0) or Vector3.new(0, 0, 0)
	hum.CameraOffset = hum.CameraOffset:Lerp(target, 0.2)
end

function Input.init(ctx)
	C = ctx
	bind()
	updatePrompts()
	CollectionService:GetInstanceAddedSignal("FirePrompt"):Connect(updatePrompts)
	CollectionService:GetInstanceAddedSignal("GerPrompt"):Connect(updatePrompts)
	player:GetAttributeChangedSignal("Roles"):Connect(updatePrompts)
	Players.PlayerAdded:Connect(updatePrompts)
	Players.PlayerRemoving:Connect(function()
		task.defer(updatePrompts)
	end)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)
	RunService.RenderStepped:Connect(step)
end

return Input
