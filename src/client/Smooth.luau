-- Smooth motion for server-driven models (camels, the Almas).
-- The server moves them about 20 times a second, which looks jittery if shown
-- as-is. The server publishes a "Pose" attribute instead; every frame the client
-- glides the model toward it, so walking, bobbing and turning look fluid.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Smooth = {}

local shown = {} -- model -> CFrame currently displayed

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
			model:PivotTo(cur)
		end
	end
	for model in pairs(shown) do
		if not model.Parent then
			shown[model] = nil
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
