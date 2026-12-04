-- 3D model templates (AI-generated meshes).
-- Source order: ServerStorage.Assets.<Name>  ->  load mesh by id  ->  nil.
-- Callers always keep a part-built fallback for nil, so a missing asset
-- never breaks the game.
local ServerStorage = game:GetService("ServerStorage")
local AssetService = game:GetService("AssetService")

local Assets = {}

local Config
local templates = {}

local function fromStorage(name)
	local folder = ServerStorage:FindFirstChild("Assets")
	local item = folder and folder:FindFirstChild(name)
	if not item then
		return nil
	end
	if item:IsA("MeshPart") then
		return item:Clone()
	end
	local mp = item:FindFirstChildWhichIsA("MeshPart", true)
	return mp and mp:Clone()
end

local function fromCloud(info)
	if not info or not info.Mesh or info.Mesh == "" then
		return nil
	end
	local ok, mp = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(info.Mesh))
	end)
	if not ok or not mp then
		ok, mp = pcall(function()
			return AssetService:CreateMeshPartAsync(info.Mesh)
		end)
	end
	if not ok or not mp then
		return nil
	end
	pcall(function()
		mp.TextureID = info.Texture
	end)
	return mp
end

local function prepare(name)
	local info = Config.Models[name]
	local mp = fromStorage(name) or fromCloud(info)
	if not mp then
		warn("[Assets] using simple model for " .. name)
		return
	end
	mp.Name = name
	mp.Anchored = true
	mp.CanCollide = false
	mp.CanQuery = false
	mp.CanTouch = false
	mp.CastShadow = true
	mp.Massless = true
	if info and info.Height and mp.Size.Y > 0 then
		mp.Size = mp.Size * (info.Height / mp.Size.Y)
	end
	mp.CFrame = CFrame.new()
	templates[name] = mp
end

-- Returns a fresh MeshPart (front = -Z, centered on its pivot) or nil.
function Assets.mesh(name)
	local t = templates[name]
	return t and t:Clone() or nil
end

function Assets.has(name)
	return templates[name] ~= nil
end

function Assets.init(services)
	Config = services.Config
	local pending = 0
	for name in pairs(Config.Models) do
		pending = pending + 1
		task.spawn(function()
			local ok, err = pcall(prepare, name)
			if not ok then
				warn("[Assets] " .. name .. ": " .. tostring(err))
			end
			pending = pending - 1
		end)
	end
	local waited = 0
	while pending > 0 and waited < 12 do
		waited = waited + task.wait(0.1)
	end
end

function Assets.start() end

return Assets
