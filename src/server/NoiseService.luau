-- Collects every noise source. The worm "hears" through this.
local NoiseService = {}

local S
local events = {} -- { pos, level, untilTime }

function NoiseService.init(services)
	S = services
end

-- Short noise bursts (drum, building a ger)
function NoiseService.addEvent(pos, level, duration)
	table.insert(events, { pos = pos, level = level, untilTime = os.clock() + (duration or 2) })
end

function NoiseService.clear()
	events = {}
end

local function gustMult()
	if S.WindService.isGust() then
		return S.Config.Noise.GustMult
	end
	return 1
end

-- All noise sources: { pos, level, kind, player?, camel? }
function NoiseService.getSources()
	local list = {}
	local mult = gustMult()

	for _, player in ipairs(S.PlayerService.activePlayers()) do
		local hrp = S.Util.hrp(player)
		local level = player:GetAttribute("Noise") or 0
		if hrp and level > 0 then
			table.insert(list, { pos = hrp.Position, level = level, kind = "player", player = player })
		end
	end

	for _, camel in ipairs(S.CamelService.list()) do
		local level = S.CamelService.noiseOf(camel) * mult
		if level > 0 then
			table.insert(list, { pos = camel.position, level = level, kind = "camel", camel = camel })
		end
	end

	-- monsters on the move: a running pack drums the sand like a herd
	for _, m in ipairs(S.MonsterService.list()) do
		if m.alive and (m.speed or 0) > 2 then
			local level = (m.speed > (m.def.Walk or 10) + 1) and 34 or 14
			if m.def.Radius > 4 then
				level = level + 10 -- the heavy ones shake the ground
			end
			table.insert(list, { pos = m.pos, level = level * mult, kind = "monster", monster = m })
		end
	end

	local now = os.clock()
	for i = #events, 1, -1 do
		local e = events[i]
		if now > e.untilTime then
			table.remove(events, i)
		else
			table.insert(list, { pos = e.pos, level = e.level * mult, kind = "event" })
		end
	end

	return list
end

return NoiseService
