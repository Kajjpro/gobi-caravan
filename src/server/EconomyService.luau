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
	Players.PlayerAdded:Connect(setup)
	for _, p in ipairs(Players:GetPlayers()) do
		setup(p)
	end
end

return Economy
