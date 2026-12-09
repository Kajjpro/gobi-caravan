-- Moves the sun, the moon and every shadow smoothly along the "sky leg" the server publishes
-- (SkyFrom, SkyTo, SkyDur, SkyT0 on GameState). Lighting set here is local to this client, so
-- the server never fights it: it only says where the clock should be and how fast to get there.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SkyCycle = {}

local State

function SkyCycle.clock()
	local from, to = State:GetAttribute("SkyFrom"), State:GetAttribute("SkyTo")
	local dur, t0 = State:GetAttribute("SkyDur"), State:GetAttribute("SkyT0")
	if not from or not to or not dur or not t0 then
		return nil
	end
	local k = math.clamp((Workspace:GetServerTimeNow() - t0) / math.max(dur, 0.01), 0, 1)
	-- ease in and out at the ends of a leg, so a change of pace never jolts the shadows
	local e = k
	if dur < 60 then
		e = k * k * (3 - 2 * k)
	end
	return (from + (to - from) * e) % 24
end

function SkyCycle.init(ctx)
	State = ctx.State
	local rays = Lighting:WaitForChild("GobiRays", 10)
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local c = SkyCycle.clock()
		if not c then
			return
		end
		Lighting.ClockTime = c
		acc = acc + dt
		if acc < 0.25 then
			return
		end
		acc = 0
		-- god rays only when the sun is low and in view: sunrise and sunset glow, nothing at noon
		if rays then
			local low = (c > 5.6 and c < 8.2) or (c > 16.5 and c < 19.1)
			rays.Intensity = low and 0.12 or 0.03
			rays.Spread = low and 0.85 or 0.6
		end
	end)
end

return SkyCycle
