-- Салхины мөчлөг: Тайван -> Ирж байна -> Шуурч байна -> Тайван
local WindService = {}

local S
local state = "Calm"
local calmMult = 1
local running = false
local rng = Random.new()

function WindService.init(services)
	S = services
end

function WindService.isGust()
	return state == "Gust"
end

function WindService.getState()
	return state
end

local function setState(s)
	state = s
	S.State:SetAttribute("Wind", s)
end

-- Морь зөн гарвал тайван үе богиносно
function WindService.setCalmMult(m)
	calmMult = m or 1
end

function WindService.setActive(active)
	running = active
	if not active then
		setState("Calm")
	end
end

function WindService.start()
	local W = S.Config.Wind
	while true do
		if running then
			setState("Calm")
			local calm = rng:NextNumber(W.CalmMin, W.CalmMax) * calmMult
			local t = 0
			while t < calm and running do
				t = t + task.wait(0.25)
			end
			if running then
				setState("Warning")
				task.wait(W.Warning)
			end
			if running then
				setState("Gust")
				local gust = rng:NextNumber(W.GustMin, W.GustMax)
				t = 0
				while t < gust and running do
					t = t + task.wait(0.25)
				end
			end
		else
			task.wait(0.5)
		end
	end
end

return WindService
