-- Микрофоны чангыг хэмжиж сервер рүү илгээнэ (чанга ярих = чимээ).
-- Roblox-ын шинэ Audio API хэрэгтэй: VoiceChatService.UseAudioApi = Enabled.
-- Voice chat-гүй тоглогчдод юу ч хийхгүй.
local Players = game:GetService("Players")

local Voice = {}

local C
local player = Players.LocalPlayer
local analyzer
local input

local function setup(deviceInput)
	if analyzer then
		return
	end
	local ok, err = pcall(function()
		input = deviceInput
		analyzer = Instance.new("AudioAnalyzer")
		analyzer.Name = "GobiVoiceAnalyzer"
		analyzer.Parent = player
		local wire = Instance.new("Wire")
		wire.SourceInstance = deviceInput
		wire.TargetInstance = analyzer
		wire.Parent = analyzer
	end)
	if not ok then
		warn("[Voice] микрофон холбогдсонгүй: " .. tostring(err))
		analyzer = nil
	end
end

local function findInput()
	local found
	pcall(function()
		found = player:FindFirstChildWhichIsA("AudioDeviceInput", true)
	end)
	return found
end

function Voice.init(ctx)
	C = ctx
	local existing = findInput()
	if existing then
		setup(existing)
	end
	player.DescendantAdded:Connect(function(d)
		if d.ClassName == "AudioDeviceInput" then
			setup(d)
		end
	end)

	task.spawn(function()
		local last, lastSent = 0, 0
		while true do
			task.wait(0.15)
			if analyzer then
				local level = 0
				local ok = pcall(function()
					level = analyzer.RmsLevel
					if input and input.Muted then
						level = 0
					end
				end)
				if ok then
					local now = os.clock()
					if math.abs(level - last) > 0.01 or (level > 0.01 and now - lastSent > 0.4) then
						last = level
						lastSent = now
						C.Remotes.get("Action"):FireServer("Voice", level)
					end
				end
			end
		end
	end)
end

return Voice
