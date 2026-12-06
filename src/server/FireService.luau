-- Fires, gers, stoves, firewood, saxaul bushes, journal pages.
local CollectionService = game:GetService("CollectionService")

local FireService = {}

local S, Config, Util
local fires = {} -- campfires and stoves
local gerTriggers = {} -- [campIndex] = { player, time }
FireService.pack = 0 -- firewood carried outside the camels

function FireService.updateFirewood()
	local total = FireService.pack + S.CamelService.totalLoad()
	S.State:SetAttribute("Firewood", total)
	S.State:SetAttribute("Camels", S.CamelService.count())
	return total
end

local function takeFirewood()
	if FireService.pack > 0 then
		FireService.pack = FireService.pack - 1
		FireService.updateFirewood()
		return true
	end
	if S.CamelService.takeLoad() then
		FireService.updateFirewood()
		return true
	end
	return false
end

local function setLit(entry, lit, byKeeper)
	entry.lit = lit
	entry.fire.Enabled = lit
	entry.light.Enabled = lit
	entry.lightPrompt.Enabled = (not lit) and entry.available
	entry.outPrompt.Enabled = lit and entry.available
	if lit then
		local burn = Config.Fire.BurnTime
		if byKeeper then
			burn = burn * Config.Fire.KeeperBurnMult
		end
		entry.burnUntil = os.clock() + burn
		if entry.sound == nil then
			entry.sound = Util.playSound(Config.Sounds.Fire, entry.part, 0.5, true)
		end
	else
		if entry.sound then
			entry.sound:Destroy()
			entry.sound = nil
		end
	end
end

function FireService.extinguish(entry)
	if entry.lit then
		setLit(entry, false)
	end
end

function FireService.extinguishAll()
	for _, e in ipairs(fires) do
		setLit(e, false)
	end
end

local function makeFire(part, kind, campIndex, center, available)
	local fire = Instance.new("Fire")
	fire.Size = (kind == "pit") and 7 or 3
	fire.Heat = (kind == "pit") and 12 or 6
	fire.Enabled = false
	fire.Parent = part

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 150, 70)
	light.Range = (kind == "pit") and 28 or 14
	light.Brightness = 2
	light.Shadows = true
	light.Enabled = false
	light.Parent = part

	local lightPrompt = Instance.new("ProximityPrompt")
	lightPrompt.Name = "LightPrompt"
	lightPrompt.ActionText = (kind == "pit") and "Light fire" or "Light stove"
	lightPrompt.ObjectText = "1 firewood"
	lightPrompt.HoldDuration = Config.Fire.LightTime
	lightPrompt.MaxActivationDistance = 9
	lightPrompt.RequiresLineOfSight = false
	lightPrompt.Parent = part
	CollectionService:AddTag(lightPrompt, "FirePrompt")

	local outPrompt = Instance.new("ProximityPrompt")
	outPrompt.Name = "OutPrompt"
	outPrompt.ActionText = "Put out"
	outPrompt.HoldDuration = 0.6
	outPrompt.MaxActivationDistance = 9
	outPrompt.RequiresLineOfSight = false
	outPrompt.Enabled = false
	outPrompt.Parent = part

	local entry = {
		part = part,
		kind = kind,
		campIndex = campIndex,
		center = center,
		fire = fire,
		light = light,
		lightPrompt = lightPrompt,
		outPrompt = outPrompt,
		lit = false,
		burnUntil = 0,
		available = available,
	}
	lightPrompt.Enabled = available

	lightPrompt.Triggered:Connect(function(player)
		if entry.lit or not S.PlayerService.isActive(player) then
			return
		end
		if not S.GameManager.isNight() then
			setLit(entry, true, false) -- no firewood used in the lobby
			return
		end
		if not takeFirewood() then
			S.Remotes.get("Notify"):FireClient(player, "No firewood! Gather saxaul or protect your camels.", "warn")
			return
		end
		setLit(entry, true, Util.hasRole(player, "FireKeeper"))
	end)
	outPrompt.Triggered:Connect(function(player)
		if S.PlayerService.isActive(player) then
			setLit(entry, false)
		end
	end)

	table.insert(fires, entry)
	return entry
end

---------------------------------------------------------------- ger

local function buildGer(camp)
	local ger = camp.ger
	if ger.built then
		return
	end
	ger.built = true
	S.MapBuilder.setGerVisible(ger.model, true)
	ger.site.Transparency = 1
	ger.prompt.Enabled = false
	ger.stoveEntry.available = true
	setLit(ger.stoveEntry, false)
	S.Remotes.get("Notify"):FireAllClients("The ger is up! Light the stove to warm up inside.", "good")
end

function FireService.resetGers()
	for i = 1, 3 do
		local camp = S.MapBuilder.camps[i]
		local ger = camp.ger
		if ger then
			ger.built = false
			S.MapBuilder.setGerVisible(ger.model, false)
			ger.site.Transparency = 0.5
			ger.prompt.Enabled = true
			ger.stoveEntry.available = false
			setLit(ger.stoveEntry, false)
		end
	end
	gerTriggers = {}
end

local function onGerPrompt(camp, player)
	if camp.ger.built or not S.PlayerService.isActive(player) then
		return
	end
	S.NoiseService.addEvent(camp.ger.center, Config.Noise.Build, 3)
	local active = #S.PlayerService.activePlayers()
	if active <= 1 then
		buildGer(camp)
		return
	end
	local last = gerTriggers[camp.index]
	if last and last.player ~= player and os.clock() - last.time < Config.Ger.PairWindow then
		buildGer(camp)
	else
		gerTriggers[camp.index] = { player = player, time = os.clock() }
		S.Remotes.get("Notify"):FireClient(player, "A ger needs two people at once. Call a friend!", "info")
	end
end

---------------------------------------------------------------- warmth

function FireService.warmthGainAt(pos)
	local W = Config.Warmth
	local best = 0
	for _, e in ipairs(fires) do
		if e.lit then
			if e.kind == "pit" then
				if (e.center - pos).Magnitude < W.FireRadius then
					best = math.max(best, W.FireGain)
				end
			else
				if Util.flatDist(e.center, pos) < W.StoveRadius then
					best = math.max(best, W.StoveGain)
				end
			end
		end
	end
	return best
end

function FireService.isReviveZone(pos)
	return FireService.warmthGainAt(pos) > 0
end

function FireService.litFires()
	local list = {}
	for _, e in ipairs(fires) do
		if e.lit then
			table.insert(list, e)
		end
	end
	return list
end

---------------------------------------------------------------- saxaul, journals

local function setSaxaulVisible(m, visible)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Transparency = (visible and not p:GetAttribute("AlwaysHidden")) and 0 or 1
			p.CanCollide = visible and p.Name == "Base"
		end
	end
	local prompt = m.PrimaryPart and m.PrimaryPart:FindFirstChild("PickPrompt")
	if prompt then
		prompt.Enabled = visible
	end
end

function FireService.resetSaxauls()
	for _, m in ipairs(S.MapBuilder.saxauls) do
		setSaxaulVisible(m, true)
	end
end

function FireService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
end

function FireService.start()
	for i = 0, 3 do
		local camp = S.MapBuilder.camps[i]
		makeFire(camp.firePit, "pit", i, camp.firePit.Position, true)
		if camp.ger then
			local ger = camp.ger
			ger.stoveEntry = makeFire(ger.stove, "stove", i, ger.center, false)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "GerPrompt"
			prompt.ActionText = "Build ger"
			prompt.ObjectText = "2 people at once"
			prompt.HoldDuration = Config.Ger.BuildTimeDuo
			prompt.MaxActivationDistance = 12
			prompt.RequiresLineOfSight = false
			prompt.Parent = ger.site
			CollectionService:AddTag(prompt, "GerPrompt")
			ger.prompt = prompt
			prompt.Triggered:Connect(function(player)
				onGerPrompt(camp, player)
			end)
		end
	end

	for _, m in ipairs(S.MapBuilder.saxauls) do
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PickPrompt"
		prompt.ActionText = "Gather saxaul"
		prompt.ObjectText = "+1 firewood"
		prompt.HoldDuration = 1.2
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = m.PrimaryPart
		prompt.Triggered:Connect(function(player)
			if not S.PlayerService.isActive(player) or not prompt.Enabled then
				return
			end
			setSaxaulVisible(m, false)
			FireService.pack = FireService.pack + 1
			FireService.updateFirewood()
			S.Remotes.get("Notify"):FireClient(player, "+1 firewood", "good")
		end)
	end

	for _, note in ipairs(S.MapBuilder.notes) do
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "NotePrompt"
		prompt.ActionText = "Read journal"
		prompt.HoldDuration = 0.3
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt.Parent = note.part
		prompt.Triggered:Connect(function(player)
			S.Remotes.get("Note"):FireClient(player, note.lore.Title, note.lore.Text)
		end)
	end

	-- burn out fires over time
	while true do
		task.wait(0.5)
		local now = os.clock()
		for _, e in ipairs(fires) do
			if e.lit and S.GameManager.isNight() and now > e.burnUntil then
				setLit(e, false)
				S.Remotes.get("Notify"):FireAllClients("A fire burned out.", "warn")
			end
		end
	end
end

-- The lobby fire is always lit
function FireService.lightLobbyFire()
	for _, e in ipairs(fires) do
		if e.campIndex == 0 and e.kind == "pit" then
			setLit(e, true, false)
		end
	end
end

return FireService
