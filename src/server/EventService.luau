-- Random events along the route. Every night picks three from the pool and
-- places them beside the path, so no two runs play the same way. Each one is a
-- choice: a reward with a risk attached, or a trap that looks like a reward.
--
-- Clients read the event models in workspace.GobiEvents (attributes EventId,
-- Title, Blurb, Status) to show "discovered" banners and markers.
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local EventService = {}

local S, Config, Util
local rng = Random.new()
local folder
local events = {}
local usedThisRun = {}
local night = 0
local blessing = { noise = 1, cold = 1, hear = 1, hearUntil = 0, names = {} }

local SLOTS = { 0.27, 0.52, 0.77 }

---------------------------------------------------------------- helpers

local function notifyAll(text, kind)
	S.Remotes.get("Notify"):FireAllClients(text, kind or "info")
end

local function notify(player, text, kind)
	S.Remotes.get("Notify"):FireClient(player, text, kind or "info")
end

local function part(ev, props)
	props.CanCollide = props.CanCollide == true
	props.Parent = props.Parent or ev.model
	return Util.part(props)
end

local function addPrompt(parentPart, action, object, hold, onTrigger)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object or ""
	prompt.HoldDuration = hold or 1
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = parentPart
	prompt.Triggered:Connect(function(player)
		if not S.PlayerService.isActive(player) then
			return
		end
		onTrigger(player, prompt)
	end)
	return prompt
end

local function finish(ev)
	ev.done = true
	ev.model:SetAttribute("Status", "Done")
	for _, d in ipairs(ev.model:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			d.Enabled = false
		end
	end
end

local function playersNear(pos, radius)
	local list = {}
	for _, p in ipairs(S.PlayerService.activePlayers()) do
		local hrp = Util.hrp(p)
		if hrp and Util.flatDist(hrp.Position, pos) < radius then
			table.insert(list, p)
		end
	end
	return list
end

local function lore(text)
	task.delay(2.5, function()
		notifyAll(text, "lore")
	end)
end

local function publishBlessing()
	local parts = {}
	for _, n in ipairs(blessing.names) do
		table.insert(parts, n)
	end
	local left = blessing.hearUntil - os.clock()
	if left > 0 then
		table.insert(parts, "Bone ward " .. Util.formatTime(left))
	end
	S.State:SetAttribute("Blessing", table.concat(parts, " · "))
end

local function bless(name, field, mult)
	blessing[field] = blessing[field] * mult
	table.insert(blessing.names, name)
	publishBlessing()
end

local function wormDirectionText()
	local wpos, wstate = S.WormAI.position()
	if not wpos or wstate == "Off" then
		return "the ground is still tonight"
	end
	local sum, n = Vector3.new(0, 0, 0), 0
	for _, p in ipairs(S.PlayerService.activePlayers()) do
		local hrp = Util.hrp(p)
		if hrp then
			sum = sum + hrp.Position
			n = n + 1
		end
	end
	if n == 0 then
		return "the worm is near"
	end
	local d = Util.flat(wpos - sum / n)
	-- the route runs along +Z (north)
	local ang = math.deg(math.atan2(-d.X, d.Z))
	local names = { "north", "north-west", "west", "south-west", "south", "south-east", "east", "north-east" }
	local i = math.floor(((ang + 22.5) % 360) / 45) + 1
	return "the worm moves to the " .. names[i] .. ", about " .. math.floor(d.Magnitude) .. " metres away"
end

-- Parts that must count as solid ground (and as rock the worm can't cross)
local function solidFolder()
	local f = Workspace:FindFirstChild("MapSolid")
	if not f then
		f = Instance.new("Folder")
		f.Name = "MapSolid"
		f.Parent = Workspace
	end
	return f
end

---------------------------------------------------------------- the events

local DEFS = {}

-- 1. Abandoned caravan: firewood in the wreck, but something stayed behind.
DEFS.Wreck = {
	title = "Abandoned Caravan",
	blurb = "A broken caravan lies in the sand. There may be firewood in the wreck.",
	offset = { 24, 38 },
	build = function(ev, at)
		local wood = Color3.fromRGB(96, 66, 42)
		-- broken carts (generated mesh, or simple parts)
		local cart = S.Assets.mesh("Wreck")
		if cart then
			cart.CanCollide = true
			cart.CFrame = CFrame.new(at + Vector3.new(3, cart.Size.Y / 2 - 0.3, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0)
			cart.Parent = ev.model
		end
		for k = -1, 1, 2 do
			if cart then
				break
			end
			local c = at + Vector3.new(k * 5, 0, k * 2)
			part(ev, { Name = "Cart", Size = Vector3.new(4.5, 0.5, 7), CFrame = CFrame.new(c + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0.25 * k, rng:NextNumber(0, 6), 0.35), Color = wood, Material = Enum.Material.WoodPlanks, CanCollide = true })
			part(ev, { Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 3.2, 3.2), CFrame = CFrame.new(c + Vector3.new(2.6, 1.2, 1)) * CFrame.Angles(0, 0.4, 1.1), Color = wood, Material = Enum.Material.Wood })
			part(ev, { Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 3.2, 3.2), CFrame = CFrame.new(c + Vector3.new(-3, 0.4, -2)) * CFrame.Angles(0, 0, math.pi / 2), Color = wood, Material = Enum.Material.Wood })
		end
		-- torn felt
		part(ev, { Name = "Felt", Size = Vector3.new(6, 0.2, 4), CFrame = CFrame.new(at + Vector3.new(0, 0.3, -4)) * CFrame.Angles(0.1, 0.6, 0.15), Color = Color3.fromRGB(210, 200, 182), Material = Enum.Material.Fabric })
		-- a fallen camel
		local camel = S.Assets.mesh("Camel")
		if camel then
			camel.CFrame = CFrame.new(at + Vector3.new(-7, camel.Size.X * 0.45, 4)) * CFrame.Angles(0, 1.1, math.pi / 2)
			camel.Parent = ev.model
		end
		-- scattered bundles
		for i = 1, 5 do
			part(ev, { Name = "Bundle", Size = Vector3.new(1.4, 1, 1.8), CFrame = CFrame.new(at + Vector3.new(rng:NextNumber(-6, 6), 0.5, rng:NextNumber(-5, 5))) * CFrame.Angles(0, rng:NextNumber(0, 6), 0.2), Color = Color3.fromRGB(214, 150 - i * 12, 90), Material = Enum.Material.Fabric })
		end
		local anchor = ev.anchor
		addPrompt(anchor, "Search the wreck", "Abandoned caravan", 3, function(player)
			if ev.done then
				return
			end
			finish(ev)
			S.FireService.pack = S.FireService.pack + 2
			S.FireService.updateFirewood()
			notifyAll(player.DisplayName .. " found 2 firewood in the wreck.", "good")
			if rng:NextNumber() < 0.6 then
				task.delay(1.2, function()
					if S.AlmasAI.ambush(at) then
						notifyAll("Something was waiting in the wreck. The Almas is here!", "danger")
					elseif S.ChotgorAI.spawnAt(at + Vector3.new(14, 0, 0)) then
						notifyAll("A cold spirit rises from the wreck! Run, or beat the drum.", "danger")
					end
				end)
			end
			lore("A torn note in the wreck: \"We lit every fire we had. The spirits came for all of them.\"")
		end)
	end,
}

-- 2. Herder's ger: warm milk tea and a true tip. On night 3 the family may not be real.
DEFS.Herder = {
	title = "Herder's Ger",
	blurb = "A lone ger with a lamp inside. A herder family is awake.",
	offset = { 26, 40 },
	build = function(ev, at)
		ev.fake = night >= 3 and rng:NextNumber() < 0.5
		local face = CFrame.lookAt(at, Vector3.new(ev.routeX, at.Y, at.Z))
		local ger = S.Assets.mesh("Ger")
		if ger then
			ger.Size = ger.Size * 0.85
			ger.CFrame = face * CFrame.new(0, ger.Size.Y / 2 - 0.2, 0)
			ger.Parent = ev.model
		else
			part(ev, { Name = "Ger", Shape = Enum.PartType.Cylinder, Size = Vector3.new(5, 12, 12), CFrame = CFrame.new(at + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(236, 230, 216), Material = Enum.Material.Fabric, CanCollide = true })
		end
		local chimney = part(ev, { Name = "Chimney", Size = Vector3.new(0.6, 2.4, 0.6), CFrame = face * CFrame.new(0, 7.6, 0), Color = Color3.fromRGB(60, 56, 54), Material = Enum.Material.Metal })
		if not ev.fake then
			-- the tell: a real family keeps the stove going
			local att = Instance.new("Attachment")
			att.Position = Vector3.new(0, 1.3, 0)
			att.Parent = chimney
			local smoke = Instance.new("ParticleEmitter")
			smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
			smoke.Color = ColorSequence.new(Color3.fromRGB(180, 176, 170))
			smoke.Rate = 6
			smoke.Lifetime = NumberRange.new(3, 5)
			smoke.Speed = NumberRange.new(2, 3)
			smoke.SpreadAngle = Vector2.new(8, 8)
			smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 5) })
			smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
			smoke.Parent = att
		end
		-- door glow
		local door = part(ev, { Name = "Door", Size = Vector3.new(2.6, 3.6, 0.3), CFrame = face * CFrame.new(0, 1.8, -5.4), Color = Color3.fromRGB(255, 170, 80), Material = Enum.Material.Neon })
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 160, 80)
		glow.Range = 18
		glow.Brightness = 1.6
		glow.Parent = door
		-- the family: two figures in deels by the door
		ev.figures = {}
		local deels = { Color3.fromRGB(40, 70, 150), Color3.fromRGB(150, 40, 50) }
		for i = 1, 2 do
			local mesh = S.Assets.mesh("Herder")
			if not mesh then
				break
			end
			if i == 2 then
				mesh.Size = mesh.Size * 0.9
			end
			local base = face * CFrame.new(i == 1 and -2.6 or 2.6, 0, -7) * CFrame.Angles(0, i == 1 and 0.35 or -0.35, 0)
			mesh.Name = "Herder"
			mesh.CFrame = base * CFrame.new(0, mesh.Size.Y / 2, 0)
			mesh.Parent = ev.model
			table.insert(ev.figures, { parts = { mesh }, offsets = { mesh.Size.Y / 2 }, base = base, phase = i * 1.7 })
		end
		for i, col in ipairs(#ev.figures == 0 and deels or {}) do
			local base = face * CFrame.new(i == 1 and -2.6 or 2.6, 0, -7)
			local body = part(ev, { Name = "Herder", Size = Vector3.new(1.6, 2.8, 1), CFrame = base * CFrame.new(0, 2.2, 0), Color = col, Material = Enum.Material.Fabric })
			local sash = part(ev, { Name = "Sash", Size = Vector3.new(1.65, 0.3, 1.05), CFrame = base * CFrame.new(0, 2.1, 0), Color = Color3.fromRGB(230, 180, 60), Material = Enum.Material.Fabric })
			local head = part(ev, { Name = "Head", Shape = Enum.PartType.Ball, Size = Vector3.new(1.1, 1.1, 1.1), CFrame = base * CFrame.new(0, 4.2, 0), Color = Color3.fromRGB(196, 150, 112), Material = Enum.Material.SmoothPlastic })
			local hat = part(ev, { Name = "Hat", Size = Vector3.new(1.3, 0.5, 1.3), CFrame = base * CFrame.new(0, 4.8, 0), Color = Color3.fromRGB(150, 40, 40), Material = Enum.Material.Fabric })
			local legs = part(ev, { Name = "Boots", Size = Vector3.new(1.4, 0.9, 0.9), CFrame = base * CFrame.new(0, 0.45, 0), Color = Color3.fromRGB(60, 36, 24), Material = Enum.Material.Leather })
			table.insert(ev.figures, { parts = { body, sash, head, hat, legs }, offsets = { 2.2, 2.1, 4.2, 4.8, 0.45 }, base = base, phase = i * 1.7 })
		end
		ev.anchor.Position = (face * CFrame.new(0, 3, -6.5)).Position
		addPrompt(ev.anchor, "Drink milk tea", "Herder family", 2, function(player)
			if ev.done then
				return
			end
			finish(ev)
			if ev.fake then
				S.PlayerService.addWarmth(player, -30)
				notifyAll("The tea is ice cold. The family has no shadows...", "danger")
				for _, f in ipairs(ev.figures) do
					for _, p in ipairs(f.parts) do
						TweenService:Create(p, TweenInfo.new(1.5), { Transparency = 1 }):Play()
					end
				end
				TweenService:Create(glow, TweenInfo.new(1.5), { Brightness = 0 }):Play()
				task.delay(1, function()
					S.AlmasAI.ambush(at)
				end)
				lore("A herder never lets the stove go out. There was no smoke.")
				return
			end
			for _, p in ipairs(playersNear(at, 26)) do
				S.PlayerService.addWarmth(p, Config.Warmth.Max)
			end
			bless("Felt boots", "cold", 0.75)
			notifyAll("Hot milk tea! Everyone nearby is warm, and the herders gave you felt boots (cold drains slower tonight).", "good")
			local tip = wormDirectionText()
			lore("The old herder whispers: \"" .. string.upper(string.sub(tip, 1, 1)) .. string.sub(tip, 2) .. ". Walk on the dark stones.\"")
		end)
	end,
	tick = function(ev)
		if ev.done or ev.fake then
			return
		end
		-- the living family shifts and breathes; the fake one never moves
		local t = os.clock()
		for _, f in ipairs(ev.figures) do
			local sway = math.sin(t * 1.3 + f.phase) * 0.05
			local breathe = math.sin(t * 2 + f.phase) * 0.04
			for i, p in ipairs(f.parts) do
				p.CFrame = f.base * CFrame.Angles(0, 0, sway) * CFrame.new(0, f.offsets[i] + breathe, 0)
			end
		end
	end,
}

-- 3. Lost camel: free firewood if you reach it before the worm hears it groaning.
DEFS.LostCamel = {
	title = "Lost Camel",
	blurb = "A camel groans alone in the dark. Its groans carry over the sand.",
	offset = { 42, 60 },
	build = function(ev, at)
		ev.camel = S.CamelService.addLost(at, 2)
		local body = ev.camel.model.PrimaryPart
		ev.anchor.Position = ev.camel.position + Vector3.new(0, 3, 0)
		-- its fallen lantern makes it visible from afar
		local lamp = part(ev, { Name = "FallenLantern", Size = Vector3.new(0.7, 0.9, 0.7), CFrame = CFrame.new(at + Vector3.new(2.5, 0.45, 1.5)) * CFrame.Angles(0, 0, 1.2), Color = Color3.fromRGB(255, 180, 90), Material = Enum.Material.Neon })
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 170, 90)
		pl.Range = 14
		pl.Brightness = 1.2
		pl.Parent = lamp
		addPrompt(body, "Calm the camel", "Lost camel", 2.5, function(player)
			if ev.done or not S.CamelService.isAlive(ev.camel) then
				return
			end
			if S.CamelService.rescue(ev.camel) then
				finish(ev)
				notifyAll(player.DisplayName .. " calmed the lost camel. It joins the caravan with 2 firewood!", "good")
				lore("Its saddle bears another caravan's mark. They never made it this far.")
			end
		end)
	end,
	tick = function(ev)
		if ev.done then
			return
		end
		if not S.CamelService.isAlive(ev.camel) then
			finish(ev)
		end
	end,
}

-- 4. Ovoo blessing: walk around it three times, then add a stone. On sand, the walk is loud.
DEFS.Ovoo = {
	title = "Great Ovoo",
	blurb = "A shrine of stones and blue silk. Walk around it three times, then add a stone.",
	offset = { 18, 30 },
	build = function(ev, at)
		local stone = Color3.fromRGB(120, 116, 112)
		local y = at.Y
		local mesh = S.Assets.mesh("Ovoo")
		local pole
		if mesh then
			mesh.Size = mesh.Size * 1.9
			mesh.CFrame = CFrame.new(at + Vector3.new(0, mesh.Size.Y / 2 - 0.4, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0)
			mesh.Parent = ev.model
			part(ev, { Name = "Collider", Size = Vector3.new(mesh.Size.X * 0.6, mesh.Size.Y * 0.5, mesh.Size.Z * 0.6), Position = at + Vector3.new(0, mesh.Size.Y * 0.25, 0), Transparency = 1, CanCollide = true })
			y = at.Y + mesh.Size.Y * 0.8
			pole = part(ev, { Name = "Pole", Size = Vector3.new(0.4, 5, 0.4), Position = Vector3.new(at.X, y + 2.5, at.Z), Color = Color3.fromRGB(96, 70, 48), Material = Enum.Material.Wood })
		else
			for i, sz in ipairs({ 7, 5.4, 3.8, 2.4 }) do
				part(ev, { Name = "Stones", Size = Vector3.new(sz, 1.6, sz), CFrame = CFrame.new(at.X, y + 0.8, at.Z) * CFrame.Angles(0, i * 0.5, 0), Color = stone, Material = Enum.Material.Slate, CanCollide = true })
				y = y + 1.6
			end
			pole = part(ev, { Name = "Pole", Size = Vector3.new(0.4, 6, 0.4), Position = Vector3.new(at.X, y + 3, at.Z), Color = Color3.fromRGB(96, 70, 48), Material = Enum.Material.Wood })
		end
		-- blue and white khadag silk tied from the pole down to stakes in a ring
		local blue = Color3.fromRGB(50, 120, 220)
		local topP = pole.Position + Vector3.new(0, 2, 0)
		for i = 1, 8 do
			local a = i * math.pi / 4
			local stake = at + Vector3.new(math.cos(a) * 7.5, 0.6, math.sin(a) * 7.5)
			part(ev, { Name = "Stake", Size = Vector3.new(0.3, 1.2, 0.3), Position = stake, Color = Color3.fromRGB(96, 70, 48), Material = Enum.Material.Wood })
			local mid = (topP + stake) / 2
			local len = (topP - stake).Magnitude
			part(ev, { Name = "Khadag", Size = Vector3.new(0.35, 0.08, len), CFrame = CFrame.lookAt(mid, stake), Color = i % 2 == 0 and blue or Color3.fromRGB(240, 240, 245), Material = Enum.Material.Fabric })
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(140, 180, 255)
		glow.Range = 16
		glow.Brightness = 0.8
		glow.Parent = pole
		ev.center = at
		ev.angles = {}
		ev.turns = {}
		ev.laps = {}
		addPrompt(ev.anchor, "Add a stone", "Great Ovoo", 1.5, function(player)
			if ev.done then
				return
			end
			if (ev.laps[player] or 0) < 3 then
				notify(player, "First walk around the ovoo three times (" .. (ev.laps[player] or 0) .. "/3). Stay close to it.", "info")
				return
			end
			finish(ev)
			if rng:NextNumber() < 0.5 then
				bless("Quiet steps", "noise", 0.7)
				notifyAll(player.DisplayName .. " added a stone. The ovoo blesses the caravan with quiet steps for tonight.", "good")
			else
				bless("Warm wind", "cold", 0.8)
				notifyAll(player.DisplayName .. " added a stone. The ovoo blesses the caravan with a warm wind for tonight.", "good")
			end
			lore("Travellers circle an ovoo clockwise and leave a stone, asking the spirits of the land for a safe road.")
		end)
	end,
	tick = function(ev)
		if ev.done then
			return
		end
		for _, p in ipairs(S.PlayerService.activePlayers()) do
			local hrp = Util.hrp(p)
			if hrp then
				local d = Util.flat(hrp.Position - ev.center)
				local r = d.Magnitude
				if r < 13 and r > 2 then
					local a = math.atan2(d.Z, d.X)
					local last = ev.angles[p]
					if last then
						local da = a - last
						if da > math.pi then
							da = da - math.pi * 2
						elseif da < -math.pi then
							da = da + math.pi * 2
						end
						ev.turns[p] = (ev.turns[p] or 0) + da
						local laps = math.min(3, math.floor(math.abs(ev.turns[p]) / (math.pi * 2)))
						if laps > (ev.laps[p] or 0) then
							ev.laps[p] = laps
							if laps < 3 then
								notify(p, "Ovoo: lap " .. laps .. " of 3", "info")
							else
								notify(p, "Three laps done. Hold E at the ovoo to add your stone.", "good")
							end
						end
					end
					ev.angles[p] = a
				elseif r > 18 then
					ev.angles[p] = nil
					if (ev.laps[p] or 0) < 3 then
						ev.turns[p] = 0
						ev.laps[p] = 0
					end
				end
			end
		end
	end,
}

-- 5. Mirage lights: looks like a camp. It's a trap. The Navigator sees them flicker blue.
DEFS.Mirage = {
	title = "Warm Lights",
	blurb = "Firelight in the distance. Another caravan's camp?",
	offset = { 60, 80 },
	trap = true,
	build = function(ev, at)
		ev.lights = {}
		for i = 1, 3 do
			local a = i * 2.1
			local c = at + Vector3.new(math.cos(a) * 8, 0, math.sin(a) * 8)
			-- ghostly gers: almost real, a little see-through
			local ger = S.Assets.mesh("Ger")
			if ger then
				ger.Size = ger.Size * 0.8
				ger.Transparency = 0.35
				ger.CFrame = CFrame.new(c + Vector3.new(0, ger.Size.Y / 2 - 0.2, 0)) * CFrame.Angles(0, a, 0)
				ger.Parent = ev.model
			else
				part(ev, { Name = "Shape", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, 9, 9), CFrame = CFrame.new(c + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(40, 34, 30), Material = Enum.Material.Fabric, Transparency = 0.25 })
			end
			local fire = part(ev, { Name = "Flame", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), Position = c + Vector3.new(4.5, 0.9, 0), Color = Color3.fromRGB(255, 150, 60), Material = Enum.Material.Neon })
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(255, 150, 70)
			pl.Range = 30
			pl.Brightness = 2.2
			pl.Parent = fire
			table.insert(ev.lights, { part = fire, light = pl, phase = i })
		end
	end,
	tick = function(ev)
		if ev.done then
			return
		end
		local t = os.clock()
		for _, l in ipairs(ev.lights) do
			l.light.Brightness = 1.8 + math.sin(t * 9 + l.phase * 3) * 0.5 + math.sin(t * 23 + l.phase) * 0.3
		end
		if #playersNear(ev.anchor.Position, 16) == 0 then
			return
		end
		finish(ev)
		Util.playSound(Config.Sounds.Whoosh, ev.anchor, 1)
		Util.playSound(Config.Sounds.NightSting, ev.anchor, 0.8)
		for _, d in ipairs(ev.model:GetDescendants()) do
			if d:IsA("BasePart") then
				TweenService:Create(d, TweenInfo.new(0.8), { Transparency = 1 }):Play()
			elseif d:IsA("PointLight") then
				TweenService:Create(d, TweenInfo.new(0.5), { Brightness = 0 }):Play()
			end
		end
		for _, p in ipairs(playersNear(ev.anchor.Position, 35)) do
			S.PlayerService.addWarmth(p, -20)
		end
		notifyAll("It was a mirage! The lights vanish, the cold rushes in... and something followed the glow.", "danger")
		task.delay(1, function()
			S.ChotgorAI.spawnAt(ev.anchor.Position + Vector3.new(16, 0, 10))
		end)
		lore("The Navigator's grandmother said: false fires flicker blue at the edges.")
	end,
}

-- 6. Flaming Cliffs: red rock (safe from the worm) with ancient bones. Digging is loud and
-- shakes stones onto the sand, so the worm comes. Survive it and the bones ward you.
DEFS.Cliffs = {
	title = "Flaming Cliffs",
	blurb = "Red rock and giant bones. The worm can't reach you on the rock.",
	offset = { 26, 40 },
	build = function(ev, at)
		local solid = solidFolder()
		ev.solid = {}
		local reds = { Color3.fromRGB(226, 112, 58), Color3.fromRGB(240, 132, 70), Color3.fromRGB(214, 98, 50) }
		local layers = { { 30, 3, 24, 0 }, { 22, 3, 17, 3 }, { 14, 2.5, 11, 6 } }
		local top = at.Y
		for i, l in ipairs(layers) do
			-- each slab reaches down into the dunes so it never floats on a slope
			local h = l[2] + 4
			local slab = Util.part({
				Name = "CliffRock",
				Size = Vector3.new(l[1], h, l[3]),
				CFrame = CFrame.new(at + Vector3.new(i * 0.8, l[4] + l[2] - 0.6 - h / 2, -i * 0.6)) * CFrame.Angles(0, i * 0.18, 0),
				Color = reds[i],
				Material = Enum.Material.Rock,
				CanCollide = true,
				Parent = solid,
			})
			table.insert(ev.solid, slab)
			top = at.Y + l[4] + l[2] - 0.6
		end
		-- the skeleton on top
		local bone = Color3.fromRGB(232, 224, 204)
		local c = Vector3.new(at.X + 2, top, at.Z - 1)
		local fossil = S.Assets.mesh("Fossil")
		if fossil then
			fossil.CFrame = CFrame.new(c + Vector3.new(0, fossil.Size.Y / 2 - 0.2, 0)) * CFrame.Angles(0, math.pi / 2 + 0.2, 0)
			fossil.Parent = ev.model
		end
		for i = 0, 7 do
			if fossil then
				break
			end
			part(ev, { Name = "Spine", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), Position = c + Vector3.new(-5 + i * 1.3, 0.5 + math.sin(i * 0.5) * 0.4, 0), Color = bone, Material = Enum.Material.SmoothPlastic })
		end
		for i = 1, (fossil and 0 or 5) do
			for side = -1, 1, 2 do
				part(ev, { Name = "Rib", Size = Vector3.new(0.3, 2.8 - i * 0.25, 0.3), CFrame = CFrame.new(c + Vector3.new(-3 + i * 1.1, 1.3, side * 0.9)) * CFrame.Angles(side * 0.55, 0, 0), Color = bone, Material = Enum.Material.SmoothPlastic })
			end
		end
		local skull = part(ev, { Name = "Skull", Size = Vector3.new(2.6, 1.6, 1.8), CFrame = CFrame.new(c + Vector3.new(6, 0.8, 0)) * CFrame.Angles(0, 0, -0.2), Color = bone, Material = Enum.Material.SmoothPlastic, Transparency = fossil and 1 or 0 })
		part(ev, { Transparency = fossil and 1 or 0, Name = "Jaw", Size = Vector3.new(2.2, 0.4, 1.4), CFrame = CFrame.new(c + Vector3.new(6.4, 0.1, 0)) * CFrame.Angles(0, 0, 0.15), Color = bone, Material = Enum.Material.SmoothPlastic })
		ev.anchor.Position = skull.Position + Vector3.new(0, 1.5, 0)
		-- the edge where stones fall onto the sand
		local edge = Util.ground(at + Vector3.new(19, 0, 0), 4)
		local prompt = addPrompt(skull, "Dig up the bones", "Flaming Cliffs", 5, function(player)
			if ev.done then
				return
			end
			finish(ev)
			S.NoiseService.addEvent(edge, 95, 6)
			blessing.hear = 0.4
			blessing.hearUntil = os.clock() + 120
			publishBlessing()
			notifyAll(player.DisplayName .. " pulled a fang from the old bones. Stones crash onto the sand... stay on the red rock!", "warn")
			task.delay(3, function()
				notifyAll("Bone ward: for two minutes the worm can barely hear the caravan.", "good")
			end)
			lore("Bones older than the worm itself. The herders say it still fears them.")
		end)
		prompt.PromptButtonHoldBegan:Connect(function()
			S.NoiseService.addEvent(edge, 50, 5)
		end)
	end,
	cleanup = function(ev)
		for _, p in ipairs(ev.solid or {}) do
			p:Destroy()
		end
	end,
}

local POOL = { "Wreck", "Herder", "LostCamel", "Ovoo", "Mirage", "Cliffs" }

---------------------------------------------------------------- placement

local function pickEvents(count)
	-- favour events this run hasn't seen yet, never two traps in one night
	local fresh, seen = {}, {}
	for _, id in ipairs(POOL) do
		if usedThisRun[id] then
			table.insert(seen, id)
		else
			table.insert(fresh, id)
		end
	end
	local function shuffle(t)
		for i = #t, 2, -1 do
			local j = rng:NextInteger(1, i)
			t[i], t[j] = t[j], t[i]
		end
	end
	shuffle(fresh)
	shuffle(seen)
	local order = {}
	for _, id in ipairs(fresh) do
		table.insert(order, id)
	end
	for _, id in ipairs(seen) do
		table.insert(order, id)
	end
	local picked, traps = {}, 0
	for _, id in ipairs(order) do
		if #picked >= count then
			break
		end
		local def = DEFS[id]
		if not (def.trap and traps >= 1) then
			table.insert(picked, id)
			if def.trap then
				traps = traps + 1
			end
		end
	end
	shuffle(picked)
	return picked
end

local function spawnEvent(id, slot)
	local def = DEFS[id]
	local seg = night - 1
	local t = SLOTS[slot] + rng:NextNumber(-0.04, 0.04)
	local rp = S.MapBuilder.routePoint(seg, t)
	local side = (rng:NextNumber() < 0.5) and -1 or 1
	local off = rng:NextNumber(def.offset[1], def.offset[2]) * side
	local at = Util.ground(Vector3.new(rp.X + off, 0, rp.Y))

	local model = Instance.new("Model")
	model.Name = id
	model:SetAttribute("EventId", id)
	model:SetAttribute("Title", def.title)
	model:SetAttribute("Blurb", def.blurb)
	model:SetAttribute("Status", "Open")
	local anchor = Util.part({
		Name = "Anchor",
		Size = Vector3.new(1, 1, 1),
		Position = at + Vector3.new(0, 3, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	local ev = { id = id, def = def, model = model, anchor = anchor, at = at, routeX = rp.X, done = false }
	local ok, err = pcall(def.build, ev, at)
	if not ok then
		warn("[EventService] " .. id .. ": " .. tostring(err))
		model:Destroy()
		return
	end
	model.Parent = folder
	usedThisRun[id] = true
	table.insert(events, ev)
end

---------------------------------------------------------------- public

function EventService.noiseMult()
	return blessing.noise
end

function EventService.coldMult()
	return blessing.cold
end

function EventService.wormHearMult()
	if os.clock() < blessing.hearUntil then
		return blessing.hear
	end
	return 1
end

function EventService.stop()
	for _, ev in ipairs(events) do
		if ev.def.cleanup then
			pcall(ev.def.cleanup, ev)
		end
		ev.model:Destroy()
	end
	events = {}
	blessing = { noise = 1, cold = 1, hear = 1, hearUntil = 0, names = {} }
	if S then
		S.State:SetAttribute("Blessing", "")
	end
end

function EventService.begin(n)
	EventService.stop()
	night = n
	for slot, id in ipairs(pickEvents(#SLOTS)) do
		spawnEvent(id, slot)
	end
end

-- Studio testing: spawn these events tonight instead of random ones
function EventService.force(ids)
	EventService.stop()
	night = math.max(1, S.State:GetAttribute("Night") or 1)
	for slot, id in ipairs(ids) do
		if DEFS[id] and SLOTS[slot] then
			spawnEvent(id, slot)
		end
	end
end

function EventService.resetRun()
	usedThisRun = {}
end

function EventService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	folder = Instance.new("Folder")
	folder.Name = "GobiEvents"
	folder.Parent = Workspace
	S.State:SetAttribute("Blessing", "")
	-- Studio only: lets a tester spawn chosen events (ServerStorage.ForceEvents:Invoke({...}))
	if game:GetService("RunService"):IsStudio() then
		local bf = Instance.new("BindableFunction")
		bf.Name = "ForceEvents"
		bf.OnInvoke = function(ids)
			EventService.force(ids)
			return true
		end
		bf.Parent = game:GetService("ServerStorage")
	end
end

function EventService.start()
	local lastPublish = 0
	while true do
		task.wait(0.1)
		for _, ev in ipairs(events) do
			if ev.def.tick then
				local ok, err = pcall(ev.def.tick, ev)
				if not ok then
					warn("[EventService] " .. ev.id .. ": " .. tostring(err))
				end
			end
		end
		if blessing.hearUntil > 0 and os.clock() - lastPublish > 1 then
			lastPublish = os.clock()
			if os.clock() > blessing.hearUntil then
				blessing.hearUntil = 0
				notifyAll("The bone ward fades. The worm can hear you again.", "warn")
			end
			publishBlessing()
		end
	end
end

return EventService
