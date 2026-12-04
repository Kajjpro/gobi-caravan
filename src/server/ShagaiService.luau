-- Шагай мэрэг: буудал дээр 4 шагай шидэж дараагийн шөнийг өөрчилнө.
local ShagaiService = {}

local S, Config, Util, Prophecy
local rng = Random.new()
local rolls = {} -- [campIndex] = тоо
local actual = "Calm" -- дараагийн шөнө үнэхээр хэрэгжих зөн

local function roll(player, campIndex)
	local phase = S.State:GetAttribute("Phase")
	if phase ~= "Camp" or not S.PlayerService.isActive(player) then
		S.Remotes.get("Notify"):FireClient(player, "Шагайг зөвхөн буудалд хүрсний дараа шидэнэ.", "info")
		return
	end
	-- зөвхөн одоогийн шөнийн буудал
	if campIndex ~= S.State:GetAttribute("Night") then
		return
	end
	local count = rolls[campIndex] or 0
	if count >= 1 then
		local cost = Config.Shagai.RerollCost
		if (player:GetAttribute("Warmth") or 0) <= cost then
			S.Remotes.get("Notify"):FireClient(player, "Дахин шидэхэд " .. cost .. " дулаан хэрэгтэй.", "warn")
			return
		end
		S.PlayerService.addWarmth(player, -cost)
	end
	rolls[campIndex] = count + 1

	local faces = {}
	for i = 1, 4 do
		faces[i] = Prophecy.Faces[rng:NextInteger(1, 4)]
	end
	local result = Prophecy.resolve(faces)
	actual = result

	-- алмас ойрхон бол худал зөн харуулж магадгүй
	local shown = result
	local lie = false
	local night = S.State:GetAttribute("Night")
	if night >= Config.Shagai.LieFromNight and rng:NextNumber() < Config.Shagai.LieChance then
		local options = { "Horse", "Camel", "Sheep", "Goat", "Calm" }
		repeat
			shown = options[rng:NextInteger(1, #options)]
		until shown ~= result
		lie = true
		-- худал зөнд харагдах шагайнууд гарчигтайгаа таарна
		if shown == "Calm" then
			faces = { "Horse", "Horse", "Sheep", "Sheep" }
		else
			local other
			repeat
				other = Prophecy.Faces[rng:NextInteger(1, 4)]
			until other ~= shown
			faces = { shown, other, shown, shown }
		end
	end
	S.State:SetAttribute("Prophecy", shown)

	local mat = S.MapBuilder.camps[campIndex].shagaiMat
	Util.playSound(Config.Sounds.Shagai, mat, 0.8)
	for _, p in ipairs(S.PlayerService.alivePlayers()) do
		local hint = false
		if lie and Util.hasRole(p, "Watchman") then
			local hrp = Util.hrp(p)
			if hrp and (hrp.Position - mat.Position).Magnitude < Config.Shagai.WatchHintRadius then
				hint = true
			end
		end
		S.Remotes.get("Shagai"):FireClient(p, faces, shown, hint, player.DisplayName)
	end
end

-- Дараагийн шөнө эхлэхэд дуудна: жинхэнэ зөнг буцааж, шинэчилнэ
function ShagaiService.consume()
	local r = actual
	actual = "Calm"
	return r
end

function ShagaiService.reset()
	rolls = {}
	actual = "Calm"
	S.State:SetAttribute("Prophecy", "Calm")
end

function ShagaiService.init(services)
	S = services
	Config = S.Config
	Util = S.Util
	Prophecy = S.Prophecy
end

function ShagaiService.start()
	for i = 1, 2 do
		local mat = S.MapBuilder.camps[i].shagaiMat
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ShagaiPrompt"
		prompt.ActionText = "Шагай шидэх"
		prompt.ObjectText = "Маргаашийн зөн"
		prompt.HoldDuration = 1
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = mat
		prompt.Triggered:Connect(function(player)
			roll(player, i)
		end)
	end
end

return ShagaiService
