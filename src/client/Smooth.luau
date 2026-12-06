-- Smooth motion for server-driven models (camels, the Almas).
-- The server moves them about 20 times a second, which looks jittery if shown
-- as-is. The server publishes a "Pose" attribute instead; every frame the client
-- glides the model toward it, so walking, bobbing and turning look fluid.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Smooth = {}

local shown = {} -- model -> CFrame currently displayed
local idle = {} -- model -> { yaw, seed }

local Players = game:GetService("Players")

-- Village people are not statues: they breathe, shift their weight, and turn to look at you
-- when you come close (and back when you leave).
local function idleOffset(model, cur, dt)
	local st = idle[model]
	if not st then
		st = { yaw = 0, seed = (#model.Name * 1.7) % 6 }
		idle[model] = st
	end
	local t = os.clock() + st.seed
	local want = math.sin(t * 0.21) * 0.25 -- glancing around on their own
	local char = Players.LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then
		local rel = cur:PointToObjectSpace(hrp.Position)
		if Vector3.new(rel.X, 0, rel.Z).Magnitude < 16 then
			want = math.clamp(math.atan2(-rel.X, -rel.Z), -1.2, 1.2)
		end
	end
	st.yaw = st.yaw + (want - st.yaw) * (1 - math.exp(-dt * 3))
	local breathe = math.sin(t * 1.6)
	return CFrame.new(math.sin(t * 0.5) * 0.06, breathe * 0.04, 0) * CFrame.Angles(breathe * 0.012, st.yaw, math.sin(t * 0.5) * 0.02)
end

local function step(dt)
	local k = 1 - math.exp(-dt * 12)
	for _, model in ipairs(CollectionService:GetTagged("SmoothPose")) do
		local target = model:GetAttribute("Pose")
		if typeof(target) == "CFrame" and model.Parent then
			local cur = shown[model]
			if not cur or (cur.Position - target.Position).Magnitude > 30 then
				cur = target -- first frame or a teleport: snap
			else
				cur = cur:Lerp(target, k)
			end
			shown[model] = cur
			if model:GetAttribute("Idle") then
				model:PivotTo(cur * idleOffset(model, cur, dt))
			else
				model:PivotTo(cur)
			end
		end
	end
	for model in pairs(shown) do
		if not model.Parent then
			shown[model] = nil
			idle[model] = nil
		end
	end
end

function Smooth.init(ctx)
	ctx.Smooth = Smooth
	RunService:BindToRenderStep("GobiSmooth", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[Smooth] " .. tostring(err))
		end
	end)
end

return Smooth
