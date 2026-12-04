-- Audio: mix groups, desert ambience bed, wind that follows gusts,
-- distant howls at night, UI sounds and the night sting.
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Audio = {}

local C
local groups = {}
local loops = {}
local nextHowl = 0

local function group(name, volume)
	local g = SoundService:FindFirstChild("Gobi" .. name) or Instance.new("SoundGroup")
	g.Name = "Gobi" .. name
	g.Volume = volume
	g.Parent = SoundService
	groups[name] = g
	return g
end

local function loop(key, groupName)
	local id = C.Config.Sounds[key]
	if not id or id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = key
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = groups[groupName]
	s.Parent = SoundService
	s:Play()
	loops[key] = s
	return s
end

local function fadeTo(s, volume, time)
	if s then
		TweenService:Create(s, TweenInfo.new(time or 1.5, Enum.EasingStyle.Sine), { Volume = volume }):Play()
	end
end

-- One-shot 2D sound
function Audio.play(key, volume, pitch, groupName)
	local id = C.Config.Sounds[key]
	if not id or id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.5
	s.PlaybackSpeed = pitch or 1
	s.SoundGroup = groups[groupName or "SFX"]
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(20, function()
		if s.Parent then
			s:Destroy()
		end
	end)
	return s
end

local lastHover = 0
local function uiSfx(kind)
	if kind == "hover" then
		local now = os.clock()
		if now - lastHover < 0.06 then
			return
		end
		lastHover = now
		Audio.play("UIHover", 0.25, 1, "UI")
	elseif kind == "click" then
		Audio.play("UIClick", 0.45, 1, "UI")
	elseif kind == "whoosh" then
		Audio.play("Whoosh", 0.35, 1, "UI")
	elseif kind == "open" then
		Audio.play("Whoosh", 0.22, 1.25, "UI")
	end
end

function Audio.sting()
	Audio.play("NightSting", 0.7, 1, "Music")
end

local function update()
	local State = C.State
	local phase = State:GetAttribute("Phase") or "Lobby"
	local wind = State:GetAttribute("Wind") or "Calm"
	local night = State:GetAttribute("Night") or 0
	local inNight = phase == "Travel" or phase == "Camp"

	-- ambience bed: quieter in the lobby, fuller at night
	fadeTo(loops.Ambience, inNight and 0.5 or 0.28, 2)
	-- wind follows the storm
	local wv = 0.12
	if wind == "Warning" then
		wv = 0.35
	elseif wind == "Gust" then
		wv = 0.85
	end
	if not inNight then
		wv = 0.08
	end
	fadeTo(loops.Wind, wv, wind == "Gust" and 0.8 or 2.5)

	-- distant howls, more often on later nights
	local now = os.clock()
	if inNight and now > nextHowl then
		nextHowl = now + math.random(35, 70) / math.max(1, night * 0.7)
		local s = Audio.play("Howl", 0.18 + 0.06 * night, 0.85 + math.random() * 0.25, "Ambience")
		if s then
			-- muffle it so it sounds far away
			local eq = Instance.new("EqualizerSoundEffect")
			eq.HighGain = -10
			eq.MidGain = -2
			eq.Parent = s
		end
	end
end

function Audio.init(ctx)
	C = ctx
	group("SFX", 0.9)
	group("UI", 0.7)
	group("Ambience", 0.8)
	group("Music", 0.8)
	-- slight desert reverb on ambience
	local rev = Instance.new("ReverbSoundEffect")
	rev.DecayTime = 2.4
	rev.WetLevel = -8
	rev.DryLevel = 0
	rev.Parent = groups.Ambience

	loop("Ambience", "Ambience")
	loop("Wind", "Ambience")
	nextHowl = os.clock() + 25

	ctx.UI.sfx = uiSfx
	ctx.Audio = Audio

	task.spawn(function()
		while true do
			local ok, err = pcall(update)
			if not ok then
				warn("[Audio] " .. tostring(err))
			end
			task.wait(0.5)
		end
	end)
end

return Audio
