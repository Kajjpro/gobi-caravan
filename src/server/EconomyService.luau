-- Coins and the caravan stockpile. Every change goes through here, on the server, so nobody can
-- duplicate resources from a client.
--   Coins     : per player (player attribute "Coins")
--   Stockpile : shared by the caravan (GameState attributes Stock_Wood / Stock_Iron / Stock_Felt)
--   Pack      : what a player is carrying on their back (Pack_Wood ...) until they drop it at the wagon
local Players = game:GetService("Players")

local Economy = {}

local S, Config

local function stockKey(res)
	return "Stock_" .. res
end

function Economy.stock(res)
	return S.State:GetAttribute(stockKey(res)) or 0
end

function Economy.cap()
	return S.State:GetAttribute("StockCap") or Config.Econ.StockCap[1]
end

function Economy.setCap(n)
	S.State:SetAttribute("StockCap", n)
end

-- Adds to the stockpile; returns how much was actually stored (the rest is lost to the cap)
function Economy.addStock(res, n)
	n = math.floor(n)
	if n <= 0 or not Config.Econ.Names[res] then
		return 0
	end
	local have = Economy.stock(res)
	local room = math.max(0, Economy.cap() - have)
	local take = math.min(n, room)
	S.State:SetAttribute(stockKey(res), have + take)
	return take
end

function Economy.coins(player)
	return player:GetAttribute("Coins") or 0
end

function Economy.addCoins(player, n)
	n = math.floor(n)
	if n <= 0 then
		return
	end
	player:SetAttribute("Coins", Economy.coins(player) + n)
end

function Economy.spendCoins(player, n)
	n = math.floor(n)
	if n < 0 or Economy.coins(player) < n then
		return false
	end
	player:SetAttribute("Coins", Economy.coins(player) - n)
	return true
end

-- cost = { Wood = 5, Iron = 2, Coins = 60 }. Coins come from `player` (may be nil when the cost has none).
function Economy.canAfford(cost, player)
	for k, v in pairs(cost or {}) do
		if k == "Coins" then
			if not player or Economy.coins(player) < v then
				return false
			end
		elseif Economy.stock(k) < v then
			return false
		end
	end
	return true
end

-- Atomic: either everything is paid or nothing is
function Economy.pay(cost, player)
	if not Economy.canAfford(cost, player) then
		return false
	end
	for k, v in pairs(cost or {}) do
		if k == "Coins" then
			player:SetAttribute("Coins", Economy.coins(player) - v)
		else
			S.State:SetAttribute(stockKey(k), Economy.stock(k) - v)
		end
	end
	return true
end

function Economy.refund(cost, player, share)
	for k, v in pairs(cost or {}) do
		local n = math.floor(v * (share or 1))
		if k == "Coins" then
			if player then
				Economy.addCoins(player, n)
			end
		else
			Economy.addStock(k, n)
		end
	end
end

---------------------------------------------------------------- the pack (hauling)

function Economy.packTotal(player)
	local t = 0
	for _, res in ipairs(Config.Econ.Resources) do
		t = t + (player:GetAttribute("Pack_" .. res) or 0)
	end
	return t
end

-- Returns how many were taken (0 when the pack is full)
function Economy.addPack(player, res, n)
	if not Config.Econ.Names[res] then
		return 0
	end
	local room = Config.Econ.CarryLimit - Economy.packTotal(player)
	local take = math.max(0, math.min(n, room))
	if take > 0 then
		player:SetAttribute("Pack_" .. res, (player:GetAttribute("Pack_" .. res) or 0) + take)
	end
	return take
end

-- Moves the pack into the stockpile. Returns a table of what was stored.
function Economy.deposit(player)
	local stored, any = {}, false
	for _, res in ipairs(Config.Econ.Resources) do
		local have = player:GetAttribute("Pack_" .. res) or 0
		if have > 0 then
			local put = Economy.addStock(res, have)
			player:SetAttribute("Pack_" .. res, have - put)
			if put > 0 then
				stored[res] = put
				any = true
			end
		end
	end
	return stored, any
end

function Economy.clearPack(player)
	for _, res in ipairs(Config.Econ.Resources) do
		player:SetAttribute("Pack_" .. res, 0)
	end
end

---------------------------------------------------------------- run lifecycle

function Economy.resetRun()
	for _, res in ipairs(Config.Econ.Resources) do
		S.State:SetAttribute(stockKey(res), Config.Econ.StockStart[res] or 0)
	end
	S.State:SetAttribute("StockCap", Config.Econ.StockCap[1])
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute("Coins", Config.Econ.StartCoins)
		Economy.clearPack(p)
	end
end

function Economy.snapshot()
	local snap = { cap = Economy.cap(), coins = {} }
	for _, res in ipairs(Config.Econ.Resources) do
		snap[res] = Economy.stock(res)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		snap.coins[p.UserId] = Economy.coins(p)
	end
	return snap
end

function Economy.restore(snap)
	if not snap then
		return
	end
	S.State:SetAttribute("StockCap", snap.cap)
	for _, res in ipairs(Config.Econ.Resources) do
		S.State:SetAttribute(stockKey(res), snap[res] or 0)
	end
end

---------------------------------------------------------------- the load you can see on a player's back

-- A carrying frame strapped to the back: saxaul sticks, scrap plates and rolled felt appear on it
-- as the pack fills, so everyone can see who is hauling what.
local RES_LOOK = {
	Wood = { color = Color3.fromRGB(122, 84, 50), material = Enum.Material.Wood },
	Iron = { color = Color3.fromRGB(92, 88, 86), material = Enum.Material.CorrodedMetal },
	Felt = { color = Color3.fromRGB(232, 226, 210), material = Enum.Material.Fabric },
}

local function backPart(char)
	return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
end

local function renderLoad(player)
	local char = player.Character
	local torso = char and backPart(char)
	if not torso then
		return
	end
	local old = char:FindFirstChild("CarriedLoad")
	if old then
		old:Destroy()
	end
	local total = Economy.packTotal(player)
	if total <= 0 then
		return
	end
	local model = Instance.new("Model")
	model.Name = "CarriedLoad"
	local back = torso.CFrame * CFrame.new(0, 0.2, torso.Size.Z / 2 + 0.55)
	local function piece(size, offset, look, shape)
		local part = Instance.new("Part")
		part.Size = size
		part.Shape = shape or Enum.PartType.Block
		part.Color = look.color
		part.Material = look.material
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CFrame = back * offset
		part.Parent = model
		local w = Instance.new("WeldConstraint")
		w.Part0 = torso
		w.Part1 = part
		w.Parent = part
		return part
	end
	-- the wooden frame
	local frameLook = { color = Color3.fromRGB(84, 58, 38), material = Enum.Material.Wood }
	piece(Vector3.new(0.2, 2.4, 0.2), CFrame.new(-0.7, 0, 0), frameLook)
	piece(Vector3.new(0.2, 2.4, 0.2), CFrame.new(0.7, 0, 0), frameLook)
	piece(Vector3.new(1.6, 0.2, 0.5), CFrame.new(0, -1.1, 0.15), frameLook)
	-- the load, stacked bottom to top in proportion to what is carried
	local y = -0.9
	local limit = Config.Econ.CarryLimit
	for _, res in ipairs(Config.Econ.Resources) do
		local n = player:GetAttribute("Pack_" .. res) or 0
		if n > 0 then
			local h = math.max(0.35, 2.6 * n / limit)
			local look = RES_LOOK[res]
			if res == "Wood" then
				local sticks = math.clamp(math.ceil(n / 3), 2, 7)
				for i = 1, sticks do
					local x = -0.55 + (i - 1) * (1.1 / math.max(1, sticks - 1))
					piece(Vector3.new(0.22, h + 0.6, 0.22), CFrame.new(x, y + h / 2, 0.25) * CFrame.Angles(0, 0, (i % 2 == 0) and 0.08 or -0.08), look)
				end
			elseif res == "Felt" then
				piece(Vector3.new(1.5, h, h), CFrame.new(0, y + h / 2, 0.25 + h / 2) * CFrame.Angles(0, 0, math.pi / 2), look, Enum.PartType.Cylinder)
			else
				piece(Vector3.new(1.3, h, 0.55), CFrame.new(0, y + h / 2, 0.3) * CFrame.Angles(0.1, 0, 0), look)
			end
			y = y + h
		end
	end
	model.Parent = char
end

function Economy.init(services)
	S = services
	Config = S.Config
	for _, res in ipairs(Config.Econ.Resources) do
		S.State:SetAttribute(stockKey(res), Config.Econ.StockStart[res] or 0)
	end
	S.State:SetAttribute("StockCap", Config.Econ.StockCap[1])
	local function setup(p)
		if p:GetAttribute("Coins") == nil then
			p:SetAttribute("Coins", Config.Econ.StartCoins)
		end
		for _, res in ipairs(Config.Econ.Resources) do
			if p:GetAttribute("Pack_" .. res) == nil then
				p:SetAttribute("Pack_" .. res, 0)
			end
		end
	end
	local function watch(p)
		setup(p)
		for _, res in ipairs(Config.Econ.Resources) do
			p:GetAttributeChangedSignal("Pack_" .. res):Connect(function()
				renderLoad(p)
			end)
		end
		p.CharacterAdded:Connect(function(char)
			char:WaitForChild("HumanoidRootPart", 5)
			task.wait(0.2)
			renderLoad(p)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in ipairs(Players:GetPlayers()) do
		watch(p)
	end
end

return Economy
