-- The whole look of the game, graded by the clock. Every frame this blends a set of hand-tuned
-- "moments" (deep night, dawn, noon, golden hour, sunset, blue hour...) by the time of day the
-- server's sky leg is at, and writes the result to Lighting, the Atmosphere, the clouds and the
-- post effects. All of it is local to this client, so the server only says what time it is and
-- how grim the night is (GameState "Gloom", 0..1); it never fights this module over a colour.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Grade = {}

local C
local rgb = Color3.fromRGB

-- One look per moment of the day. Ambient lights what the sky can't reach (under roofs,
-- inside gers), OutdoorAmbient fills shadow outdoors: both kept low so shadows have depth,
-- and EnvironmentDiffuse/Specular (image-based light from the sky) does the soft fill instead.
-- top = colour of the sun or moon light itself.
local KEYS = {
	{
		t = 0, -- deep night: cold moonlight, inky shadows, fires bloom. Colour drains out of the
		-- world the way it does to the eye under a real moon; only firelight stays warm
		bright = 2.1, exposure = 0.5, ambient = rgb(28, 30, 46), outdoor = rgb(118, 130, 178), top = rgb(170, 188, 240),
		envD = 0.55, envS = 0.7, soft = 0.25,
		density = 0.34, offset = 0.05, aColor = rgb(46, 54, 86), decay = rgb(20, 22, 40), glare = 0, haze = 1.2,
		tint = rgb(200, 214, 255), sat = -0.3, contrast = 0.24, cbright = 0,
		bloom = 0.9, bloomSize = 30, threshold = 0.95, rays = 0, spread = 0.5,
		cover = 0.32, cdens = 0.45, cloud = rgb(56, 62, 94),
	},
	{
		t = 4.4, -- before dawn: the east goes violet
		bright = 1.7, exposure = 0.45, ambient = rgb(30, 30, 48), outdoor = rgb(108, 112, 160), top = rgb(176, 170, 230),
		envD = 0.6, envS = 0.7, soft = 0.3,
		density = 0.33, offset = 0.12, aColor = rgb(84, 80, 124), decay = rgb(70, 52, 84), glare = 0.3, haze = 1.6,
		tint = rgb(214, 220, 255), sat = -0.15, contrast = 0.21, cbright = 0,
		bloom = 0.85, bloomSize = 30, threshold = 1, rays = 0.02, spread = 0.6,
		cover = 0.36, cdens = 0.5, cloud = rgb(92, 84, 124),
	},
	{
		t = 5.9, -- sunrise: long pink-orange light, dust glowing in the low sun
		bright = 1.5, exposure = 0.2, ambient = rgb(40, 32, 42), outdoor = rgb(110, 86, 100), top = rgb(255, 156, 112),
		envD = 0.8, envS = 0.85, soft = 0.18,
		density = 0.38, offset = 0.22, aColor = rgb(232, 150, 128), decay = rgb(138, 84, 98), glare = 2.2, haze = 2.3,
		tint = rgb(255, 232, 222), sat = 0.18, contrast = 0.2, cbright = 0,
		bloom = 0.75, bloomSize = 28, threshold = 1.1, rays = 0.15, spread = 0.9,
		cover = 0.45, cdens = 0.55, cloud = rgb(255, 164, 136),
	},
	{
		t = 7.3, -- morning: warm and clear
		bright = 2.4, exposure = 0.05, ambient = rgb(40, 36, 42), outdoor = rgb(104, 92, 92), top = rgb(255, 214, 172),
		envD = 1, envS = 1, soft = 0.12,
		density = 0.33, offset = 0.18, aColor = rgb(222, 184, 150), decay = rgb(130, 100, 90), glare = 0.9, haze = 1.9,
		tint = rgb(255, 244, 232), sat = 0.14, contrast = 0.16, cbright = 0,
		bloom = 0.45, bloomSize = 24, threshold = 1.4, rays = 0.06, spread = 0.7,
		cover = 0.44, cdens = 0.55, cloud = rgb(255, 232, 210),
	},
	{
		t = 11.5, -- midday: hard desert sun, bleached haze, short black shadows
		bright = 2.8, exposure = -0.05, ambient = rgb(38, 36, 42), outdoor = rgb(100, 94, 96), top = rgb(255, 242, 218),
		envD = 1, envS = 1, soft = 0.08,
		density = 0.3, offset = 0.15, aColor = rgb(212, 188, 158), decay = rgb(126, 106, 92), glare = 0.3, haze = 1.6,
		tint = rgb(255, 250, 240), sat = 0.1, contrast = 0.16, cbright = 0,
		bloom = 0.35, bloomSize = 24, threshold = 1.6, rays = 0.02, spread = 0.6,
		cover = 0.4, cdens = 0.55, cloud = rgb(255, 250, 244),
	},
	{
		t = 15.2, -- afternoon: the light starts to turn
		bright = 2.7, exposure = -0.02, ambient = rgb(40, 36, 40), outdoor = rgb(104, 92, 90), top = rgb(255, 228, 190),
		envD = 1, envS = 1, soft = 0.1,
		density = 0.32, offset = 0.17, aColor = rgb(222, 184, 146), decay = rgb(136, 104, 86), glare = 0.6, haze = 1.8,
		tint = rgb(255, 246, 232), sat = 0.14, contrast = 0.16, cbright = 0,
		bloom = 0.4, bloomSize = 24, threshold = 1.5, rays = 0.04, spread = 0.65,
		cover = 0.42, cdens = 0.55, cloud = rgb(255, 240, 222),
	},
	{
		t = 17, -- golden hour: everything amber, long shadows, glowing sand
		bright = 2.4, exposure = 0, ambient = rgb(44, 34, 40), outdoor = rgb(108, 82, 82), top = rgb(255, 186, 124),
		envD = 0.95, envS = 1, soft = 0.12,
		density = 0.36, offset = 0.2, aColor = rgb(234, 168, 118), decay = rgb(150, 92, 72), glare = 1.5, haze = 2.1,
		tint = rgb(255, 236, 212), sat = 0.22, contrast = 0.19, cbright = 0,
		bloom = 0.55, bloomSize = 26, threshold = 1.3, rays = 0.11, spread = 0.82,
		cover = 0.46, cdens = 0.55, cloud = rgb(255, 204, 156),
	},
	{
		t = 18.45, -- sunset: the horizon burns, the sky above goes violet, the dunes go dark
		bright = 1.6, exposure = 0.12, ambient = rgb(42, 30, 42), outdoor = rgb(98, 66, 82), top = rgb(255, 128, 86),
		envD = 0.85, envS = 0.9, soft = 0.16,
		density = 0.36, offset = 0.18, aColor = rgb(236, 152, 112), decay = rgb(96, 72, 112), glare = 1.6, haze = 1.5,
		tint = rgb(255, 228, 214), sat = 0.24, contrast = 0.21, cbright = 0,
		bloom = 0.75, bloomSize = 28, threshold = 1.1, rays = 0.16, spread = 0.92,
		cover = 0.5, cdens = 0.55, cloud = rgb(255, 156, 124),
	},
	{
		t = 19.35, -- blue hour: the sun is gone, the sky goes violet, the first fires light up
		bright = 1, exposure = 0.38, ambient = rgb(34, 32, 52), outdoor = rgb(84, 86, 128), top = rgb(150, 144, 210),
		envD = 0.7, envS = 0.8, soft = 0.25,
		density = 0.36, offset = 0.18, aColor = rgb(92, 88, 140), decay = rgb(66, 48, 88), glare = 0.6, haze = 1.6,
		tint = rgb(220, 226, 255), sat = -0.08, contrast = 0.2, cbright = 0,
		bloom = 0.85, bloomSize = 30, threshold = 1, rays = 0.02, spread = 0.6,
		cover = 0.42, cdens = 0.5, cloud = rgb(128, 116, 168),
	},
	{
		t = 21, -- night
		bright = 2.1, exposure = 0.5, ambient = rgb(28, 30, 46), outdoor = rgb(118, 130, 178), top = rgb(170, 188, 240),
		envD = 0.55, envS = 0.7, soft = 0.25,
		density = 0.34, offset = 0.05, aColor = rgb(46, 54, 86), decay = rgb(20, 22, 40), glare = 0, haze = 1.2,
		tint = rgb(200, 214, 255), sat = -0.3, contrast = 0.24, cbright = 0,
		bloom = 0.9, bloomSize = 30, threshold = 0.95, rays = 0, spread = 0.5,
		cover = 0.32, cdens = 0.45, cloud = rgb(56, 62, 94),
	},
}

local function lerp(a, b, k)
	return a + (b - a) * k
end

local function blend(a, b, k)
	local out = {}
	for key, va in pairs(a) do
		local vb = b[key]
		if typeof(va) == "Color3" then
			out[key] = va:Lerp(vb, k)
		else
			out[key] = lerp(va, vb, k)
		end
	end
	return out
end

-- the look at a given clock time: the two moments either side, eased so light never pops
function Grade.lookAt(clock)
	local n = #KEYS
	local a, b = KEYS[n], KEYS[1]
	local ta, tb = KEYS[n].t - 24, KEYS[1].t
	for i = 1, n do
		local k1 = KEYS[i]
		local k2 = KEYS[i + 1]
		local t2 = k2 and k2.t or (KEYS[1].t + 24)
		if clock >= k1.t and clock < t2 then
			a, b, ta, tb = k1, k2 or KEYS[1], k1.t, t2
			break
		end
	end
	local k = math.clamp((clock - ta) / math.max(tb - ta, 0.001), 0, 1)
	k = k * k * (3 - 2 * k)
	return blend(a, b, k)
end

local fx = {}

-- The server creates the Atmosphere and the post effects; wait for its copies rather than making
-- local ones, or a second, default-coloured Atmosphere and doubled grade/bloom stack on top.
local function ensure(className, name, parent)
	local inst = parent:WaitForChild(name, 8)
	if not inst then
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = parent
	end
	return inst
end

local function nightness(clock)
	-- 1 in the dark hours, 0 in daylight, eased across dusk and dawn
	if clock >= 20 or clock < 4.4 then
		return 1
	elseif clock >= 18.4 then
		return math.clamp((clock - 18.4) / 1.6, 0, 1)
	elseif clock < 6.2 then
		return math.clamp((6.2 - clock) / 1.8, 0, 1)
	end
	return 0
end

local function apply(clock)
	local L = Grade.lookAt(clock)
	-- later nights are darker, foggier and colder (Gloom 0 = first night, 1 = third)
	local gloom = (C.State:GetAttribute("Gloom") or 0) * nightness(clock)
	L.outdoor = L.outdoor:Lerp(rgb(70, 70, 104), gloom * 0.45)
	L.exposure = L.exposure - gloom * 0.25
	L.bright = L.bright - gloom * 0.35
	L.density = L.density + gloom * 0.1
	L.haze = L.haze + gloom * 0.6
	L.sat = L.sat - gloom * 0.08

	Lighting.Brightness = L.bright
	Lighting.ExposureCompensation = L.exposure
	Lighting.Ambient = L.ambient
	Lighting.OutdoorAmbient = L.outdoor
	Lighting.ColorShift_Top = L.top
	Lighting.ColorShift_Bottom = rgb(0, 0, 0)
	Lighting.EnvironmentDiffuseScale = L.envD
	Lighting.EnvironmentSpecularScale = L.envS
	Lighting.ShadowSoftness = L.soft

	-- every Atmosphere gets the look, so a stray one (an old place copy, a plugin) can't tint the horizon
	for _, atmo in ipairs(Lighting:GetChildren()) do
		if atmo:IsA("Atmosphere") then
			atmo.Density = L.density
			atmo.Offset = L.offset
			atmo.Color = L.aColor
			atmo.Decay = L.decay
			atmo.Glare = L.glare
			atmo.Haze = L.haze
		end
	end
	fx.grade.TintColor = L.tint
	fx.grade.Saturation = L.sat
	fx.grade.Contrast = L.contrast
	fx.grade.Brightness = L.cbright
	fx.bloom.Intensity = L.bloom
	fx.bloom.Size = L.bloomSize
	fx.bloom.Threshold = L.threshold
	fx.rays.Intensity = L.rays
	fx.rays.Spread = L.spread
	local clouds = fx.clouds
	if clouds and clouds.Parent then
		clouds.Cover = L.cover
		clouds.Density = L.cdens
		clouds.Color = L.cloud
	end
end

function Grade.init(ctx)
	C = ctx
	ensure("Atmosphere", "Atmosphere", Lighting)
	fx.grade = ensure("ColorCorrectionEffect", "GobiGrade", Lighting)
	fx.bloom = ensure("BloomEffect", "GobiBloom", Lighting)
	fx.rays = ensure("SunRaysEffect", "GobiRays", Lighting)
	fx.clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
	Workspace.Terrain.ChildAdded:Connect(function(c)
		if c:IsA("Clouds") then
			fx.clouds = c
		end
	end)

	-- a gentle far blur: distant dunes go soft like a real lens; the lobby close-up keeps its own
	local camera = Workspace.CurrentCamera
	local dof = Lighting:FindFirstChild("GobiLens") or Instance.new("DepthOfFieldEffect")
	dof.Name = "GobiLens"
	dof.Parent = Lighting
	dof.FarIntensity = 0.1
	dof.NearIntensity = 0
	dof.FocusDistance = 90
	dof.InFocusRadius = 140

	local lastClock
	RunService.RenderStepped:Connect(function()
		local clock = Lighting.ClockTime
		local other = camera:FindFirstChild("GobiLobbyDOF")
		dof.Enabled = not (other and other.Enabled)
		if lastClock and math.abs(clock - lastClock) < 0.0005 then
			return
		end
		lastClock = clock
		apply(clock)
	end)
	C.State:GetAttributeChangedSignal("Gloom"):Connect(function()
		lastClock = nil
	end)
	apply(Lighting.ClockTime)
end

return Grade
