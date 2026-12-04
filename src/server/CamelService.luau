-- Тэмээ: тэмээчнийг дагана, түлээ ачна, дулаан өгнө, чимээ гаргана.
local CamelService = {}

local S, Config, Util
local camels = {}
local folder

local TAN = Color3.fromRGB(176, 140, 96)
local DARK = Color3.fromRGB(130, 100, 68)

local function buildCamelModel()
	local m = Instance.new("Model")
	m.Name = "Camel"
	local function p(name, size, offset, color, shape)
		local part = Util.part({
			Name = name,
			Size = size,
			CFrame = CFrame.new(offset),
			Color = color or TAN,
			Material = Enum.Material.Fabric,
			CanCollide = false,
			CanQuery = false,
			Parent = m,
		})
		if shape then
			part.Shape = shape
		end
		return part
	end
	local body = p("Body", Vector3.new(2.4, 2.6, 5.5), Vector3.new(0, 4.6, 0))
	p("Hump1", Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 6.1, -1.1), TAN, Enum.PartType.Ball)
	p("Hump2", Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 6.1, 1.1), TAN, Enum.PartType.Ball)
	p("Neck", Vector3.new(0.9, 3, 0.9), Vector3.new(0, 6.2, -3.1))
	p("Head", Vector3.new(1, 1, 2), Vector3.new(0, 7.6, -3.7))
	for _, xz in ipairs({ { -0.8, -2 }, { 0.8, -2 }, { -0.8, 2 }, { 0.8, 2 } }) do
		p("Leg", Vector3.new(0.5, 3.4, 0.5), Vector3.new(xz[1], 1.7, xz[2]), DARK)
	end
	-- ачаа (түлээний боодол)
	p("Pack", Vector3.new(3, 0.8, 1.2), Vector3.new(0, 5.4, 0), Color3.fromRGB(110, 80, 50))
	m.PrimaryPart = body
	return m
end

local function setPose(camel)
	local y = camel.kneeling and -2.2 or 0
	local look = camel.facing
	local cf = CFrame.lookAt(camel.position, camel.position + look) * CFrame.new(0, y, 0)
	-- Body-ийн offset 4.6 байгаа тул pivot-ыг газар дээр тавина
	camel.model:PivotTo(cf * CFrame.new(0, 4.6, 0))
end

function CamelService.clear()
	for _, c in ipairs(camels) do
		if c.model then
			c.model:Destroy()
		end
	end
	camels = {}
end

-- loads: тэмээ бүрийн ачаа {3, 3}
function CamelService.spawn(campIndex, loads)
	CamelService.clear()
	local camp = S.MapBuilder.camps[campIndex]
	for i, load in ipairs(loads) do
		local pos = Util.ground(camp.center + Vector3.new(-6 + i * 5, 0, -14))
		local camel = {
			index = i,
			model = buildCamelModel(),
			position = pos,
			facing = Vector3.new(0, 0, 1),
			load = load,
			kneeling = false,
			lastAttended = os.clock(),
			speed = 0,
		}
		camel.model.Parent = folder
		setPose(camel)
		table.insert(camels, camel)
	end
	S.FireService.updateFirewood()
end

-- Хуулбар буцаана (давталтын үед устгахад аюулгүй)
function CamelService.list()
	local copy = {}
	for i, c in ipairs(camels) do
		copy[i] = c
	end
	return copy
end

function CamelService.loads()
	local l = {}
	for _, c in ipairs(camels) do
		table.insert(l, c.load)
	end
	return l
end

function CamelService.totalLoad()
	local t = 0
	for _, c in ipairs(camels) do
		t = t + c.load
	end
	return t
end

function CamelService.takeLoad()
	local best
	for _, c in ipairs(camels) do
		if c.load > 0 and (not best or c.load > best.load) then
			best = c
		end
	end
	if best then
		best.load = best.load - 1
		return true
	end
	return false
end

function CamelService.kill(camel, reason)
	for i, c in ipairs(camels) do
		if c == camel then
			table.remove(camels, i)
			break
		end
	end
	if camel.model then
		camel.model:Destroy()
	end
	S.FireService.updateFirewood()
	local text = "Тэмээ алга боллоо! Ачаа нь хамт алдагдлаа."
	if reason == "worm" then
		text = "Олгой хорхой тэмээг залгилаа! " .. camel.load .. " түлээ алдлаа."
	elseif reason == "almas" then
		text = "Алмас тэмээ хулгайлав! " .. camel.load .. " түлээ алдлаа."
	end
	S.Remotes.get("Notify"):FireAllClients(text, "danger")
end

function CamelService.noiseOf(camel)
	if camel.kneeling or camel.speed < 1 then
		return 0
	end
	if Util.isSafeAt(camel.position) then
		return 0
	end
	local mult = S.GameManager.modifiers().CamelNoiseMult or 1
	return Config.Noise.Camel * mult
end

function CamelService.nearCamel(pos, radius)
	for _, c in ipairs(camels) do
		if (c.position - pos).Magnitude < radius + 2 then
			return true
		end
	end
	return false
end

function CamelService.unattendedFor(camel)
	return os.clock() - camel.lastAttended
end

function CamelService.toggleKneel(player)
	if not Util.hasRole(player, "CamelDriver") or not S.PlayerService.isActive(player) then
		return
	end
	local kneel = true
	if camels[1] then
		kneel = not camels[1].kneeling
	end
	for _, c in ipairs(camels) do
		c.kneeling = kneel
		setPose(c)
	end
	S.Remotes.get("Notify"):FireClient(player, kneel and "Тэмээнүүд сөгдлөө (чимээгүй)." or "Тэмээнүүд бослоо.", "info")
end

local function leaderFor(camel)
	local active = S.PlayerService.activePlayers()
	for _, p in ipairs(active) do
		if Util.hasRole(p, "CamelDriver") then
			return p
		end
	end
	local best, bestD
	for _, p in ipairs(active) do
		local hrp = Util.hrp(p)
		if hrp then
			local d = (hrp.Position - camel.position).Magnitude
			if not bestD or d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best
end

local function tick(dt)
	local active = S.PlayerService.activePlayers()
	for _, camel in ipairs(camels) do
		-- хүн ойр байгаа эсэх
		for _, p in ipairs(active) do
			local hrp = Util.hrp(p)
			if hrp and (hrp.Position - camel.position).Magnitude < Config.Almas.StealRadius then
				camel.lastAttended = os.clock()
				break
			end
		end

		camel.speed = 0
		if not camel.kneeling then
			local leader = leaderFor(camel)
			local hrp = Util.hrp(leader)
			if hrp then
				local back = Util.flat(hrp.CFrame.LookVector)
				if back.Magnitude < 0.01 then
					back = Vector3.new(0, 0, 1)
				end
				back = back.Unit
				local target = hrp.Position - back * (Config.Camel.FollowDistance * camel.index)
				local diff = Util.flat(target - camel.position)
				local dist = diff.Magnitude
				if dist > 3 then
					local step = math.min(Config.Camel.MaxSpeed * dt, dist - 3)
					-- хэт хол хоцорвол хурдан гүйцнэ
					if dist > 40 then
						step = math.min(Config.Camel.MaxSpeed * 1.6 * dt, dist - 3)
					end
					local dir = diff.Unit
					local newPos = Util.ground(camel.position + dir * step)
					camel.position = newPos
					camel.facing = dir
					camel.speed = step / dt
					setPose(camel)
				end
			end
		end
	end
end

function CamelService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	folder = Instance.new("Folder")
	folder.Name = "Camels"
	folder.Parent = workspace
end

function CamelService.start()
	while true do
		local dt = task.wait(0.05)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[CamelService] " .. tostring(err))
		end
	end
end

return CamelService
