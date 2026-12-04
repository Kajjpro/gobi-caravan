-- Олон газар хэрэглэгддэг жижиг функцууд.
local Workspace = game:GetService("Workspace")

local Util = {}

-- Хорхой эдгээр материал дээр гарч чадахгүй
Util.SafeMaterials = {
	[Enum.Material.Rock] = true,
	[Enum.Material.Slate] = true,
	[Enum.Material.Basalt] = true,
	[Enum.Material.Cobblestone] = true,
}

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include

local function refreshGroundFilter()
	local list = { Workspace.Terrain }
	local solid = Workspace:FindFirstChild("MapSolid")
	if solid then
		table.insert(list, solid)
	end
	groundParams.FilterDescendantsInstances = list
end

-- Доош raycast хийж газрын өндөр, материалыг буцаана
function Util.ground(pos, height)
	refreshGroundFilter()
	height = height or 60
	local origin = Vector3.new(pos.X, pos.Y + height, pos.Z)
	local result = Workspace:Raycast(origin, Vector3.new(0, -height * 2 - 40, 0), groundParams)
	if result then
		return result.Position, result.Material
	end
	return Vector3.new(pos.X, 0, pos.Z), Enum.Material.Sand
end

function Util.isSafeAt(pos)
	local _, mat = Util.ground(pos, 6)
	return Util.SafeMaterials[mat] == true
end

function Util.flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

function Util.flatDist(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

function Util.part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		if k ~= "Parent" then
			p[k] = v
		end
	end
	if props.Parent then
		p.Parent = props.Parent
	end
	return p
end

function Util.playSound(id, parent, volume, looped)
	if not id or id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.Looped = looped == true
	s.RollOffMaxDistance = 200
	s.Parent = parent
	s:Play()
	if not s.Looped then
		s.Ended:Connect(function()
			s:Destroy()
		end)
	end
	return s
end

function Util.hrp(player)
	local char = player and player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

function Util.humanoid(player)
	local char = player and player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

function Util.hasRole(player, role)
	local roles = player:GetAttribute("Roles") or ""
	return string.find("," .. roles .. ",", "," .. role .. ",", 1, true) ~= nil
end

function Util.formatTime(t)
	t = math.max(0, math.floor(t))
	return string.format("%d:%02d", math.floor(t / 60), t % 60)
end

return Util
