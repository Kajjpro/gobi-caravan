-- Contextual one-time tips: teach each mechanic the first time it matters,
-- instead of a wall of tutorial text (progressive disclosure).
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Tips = {}

local C
local player = Players.LocalPlayer
local shown = {}
local lastTip = 0

local function tip(id, text)
	if shown[id] then
		return false
	end
	-- never stack tips: wait at least 8s between them
	if os.clock() - lastTip < 8 then
		return false
	end
	shown[id] = true
	lastTip = os.clock()
	C.Panels.hint(text)
	return true
end

local function anyoneDowned()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p:GetAttribute("Downed") then
			return true
		end
	end
	return false
end

local function holdingDrum()
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	return (char and char:FindFirstChild("Drum")) or (backpack and backpack:FindFirstChild("Drum"))
end

local function check()
	local State = C.State
	local phase = State:GetAttribute("Phase")
	local night = State:GetAttribute("Night") or 0
	if (phase ~= "Travel" and phase ~= "Camp") or State:GetAttribute("Siege") == true then
		return
	end
	if player:GetAttribute("Dead") or player:GetAttribute("Downed") then
		return
	end
	local hrp = C.Util.hrp(player)
	if not hrp then
		return
	end

	-- most urgent first
	local wm = Workspace:FindFirstChild("WormMarker")
	if wm and wm:GetAttribute("State") == "Hunt" and C.Util.flatDist(wm.Position, hrp.Position) < 70 and not player:GetAttribute("OnRock") then
		if tip("worm", "Something is moving under the sand! Get onto rock, or crouch (C) and stay still. If the sand churns in a ring under you, get out of the ring!") then
			return
		end
	end
	if anyoneDowned() and tip("carry", "A friend is freezing! Hold E on them to carry them to a fire.") then
		return
	end
	if (player:GetAttribute("Warmth") or 100) < 45 and tip("cold", "You're freezing. Stay close to friends and camels, or get to a fire.") then
		return
	end
	if State:GetAttribute("Wind") == "Gust" and tip("gust", "Sandstorm! It covers your footsteps. Move fast now.") then
		return
	end
	if phase == "Camp" and night < 3 and tip("camp", "Camp reached. Hold E at the fire pit to light it (costs 1 firewood).") then
		return
	end
	if phase == "Camp" and night == 3 and tip("monastery", "Keep the drum inside these walls until dawn. Don't let anyone wander off.") then
		return
	end
	if phase == "Travel" and C.Util.hasRole(player, "Navigator") and tip("nav", "You're the Navigator. Only you see the compass. Lead the way, and press G to mark a spot.") then
		return
	end
	if phase == "Travel" and not C.Util.hasRole(player, "Navigator") and tip("follow", "Follow the Navigator. Rock and camp stones are safe ground. Sand is where the worm hunts.") then
		return
	end
	if phase == "Travel" and night == 1 then
		local text = C.Util.hasRole(player, "CamelDriver")
				and "Your camels carry the firewood for tonight's fire (3 each) and keep you warm. If you sprint, they run, and running camels are loud. Press K to make them kneel."
			or "Your camels carry the firewood for tonight's fire (3 each) and keep you warm. If you sprint, they run, and running camels are loud. Walk, and they stay quiet."
		if tip("camels", text) then
			return
		end
	end
	if holdingDrum() and tip("drum", "You carry the drum. Click to beat it: spirits and the Almas flee, but the worm hears it.") then
		return
	end
	if player:GetAttribute("LanternOn") and tip("lantern", "Your lantern keeps you a little warmer, but spirits are drawn to light.") then
		return
	end
	if night == 3 and tip("fake", "Watch your friends' breath. In this cold, everyone's breath steams.") then
		return
	end
end

function Tips.init(ctx)
	C = ctx
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(check)
			if not ok then
				warn("[Tips] " .. tostring(err))
			end
		end
	end)
end

return Tips
