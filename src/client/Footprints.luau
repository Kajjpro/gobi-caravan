-- Footprints. Everyone near you leaves prints in the sand that slowly fill back in: a small touch of
-- realism, and a reminder that the sand carries every step (the worm feels them). Running prints are
-- deeper and further apart. Nothing on rock or the camp stones. Client-only, capped, recycled.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Footprints = {}

local C
local folder
local pool = {} -- every print part, oldest first
local live = {} -- [part] = { t0, life, base }
local walkers = {} -- [player] = { last = Vector3, left = bool }
local MAX = 220
local RANGE = 90

local PRINT = {
	[Enum.Material.Sand] = { color = Color3.fromRGB(150, 112, 74), t = 0.42, life = 16 },
	[Enum.Material.Ground] = { color = Color3.fromRGB(104, 78, 54), t = 0.55, life = 12 },
	[Enum.Material.Snow] = { color = Color3.fromRGB(170, 180, 196), t = 0.4, life = 20 },
}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include

local function newPrint()
	local p
	if #pool >= MAX then
		p = table.remove(pool, 1)
		live[p] = nil
	else
		p = Instance.new("Part")
		p.Name = "Print"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Sand
		p.Size = Vector3.new(0.62, 0.05, 1.05)
		p.Parent = folder
	end
	table.insert(pool, p)
	return p
end

local function step(dt)
	local cam = Workspace.CurrentCamera
	local cp = cam and cam.CFrame.Position or Vector3.zero
	params.FilterDescendantsInstances = { Workspace.Terrain }
	for _, pl in ipairs(Players:GetPlayers()) do
		local char = pl.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 and not hrp.Anchored and (hrp.Position - cp).Magnitude < RANGE then
			local w = walkers[pl]
			if not w then
				w = { last = hrp.Position, left = false }
				walkers[pl] = w
			end
			local flat = Vector3.new(hrp.Position.X - w.last.X, 0, hrp.Position.Z - w.last.Z)
			local vel = hrp.AssemblyLinearVelocity
			local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			local stride = speed > 16 and 3.1 or 2.2
			if flat.Magnitude >= stride and hum.FloorMaterial ~= Enum.Material.Air then
				local dir = flat.Unit
				w.last = hrp.Position
				w.left = not w.left
				local side = Vector3.new(-dir.Z, 0, dir.X) * (w.left and 0.42 or -0.42)
				local r = Workspace:Raycast(hrp.Position + side + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0), params)
				local look = r and PRINT[r.Material]
				if look then
					local p = newPrint()
					p.Color = look.color
					local deep = speed > 16 and 0.12 or 0
					p.Transparency = look.t - deep
					p.CFrame = CFrame.lookAt(r.Position + Vector3.new(0, 0.02, 0), r.Position + Vector3.new(0, 0.02, 0) + dir)
						* CFrame.Angles(0, (w.left and 0.12 or -0.12), 0)
					live[p] = { t0 = os.clock(), life = look.life, base = p.Transparency }
				end
			end
		else
			walkers[pl] = nil
		end
	end
	-- the wind fills them back in
	local now = os.clock()
	for p, d in pairs(live) do
		local k = (now - d.t0) / d.life
		if k >= 1 then
			p.Transparency = 1
			live[p] = nil
		elseif k > 0.5 then
			p.Transparency = d.base + (1 - d.base) * ((k - 0.5) / 0.5)
		end
	end
end

function Footprints.init(ctx)
	C = ctx
	folder = Instance.new("Folder")
	folder.Name = "Footprints"
	folder.Parent = Workspace
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc = acc + dt
		if acc < 0.05 then
			return
		end
		local d = acc
		acc = 0
		local ok, err = pcall(step, d)
		if not ok then
			warn("[Footprints] " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		walkers[p] = nil
	end)
end

return Footprints
