-- The death worm, drawn on this client.
--
-- The server sends what the worm does (WormPath actions) and keeps an invisible WormMarker part where
-- the worm is under the sand. Everything you see is built and animated here, every frame:
--   * under the sand: a ridge of sand racing along, spraying, with a rumble you feel in the camera
--   * the warning: the sand churns and cracks in a ring where it is about to come up
--   * an eruption: the body pours out of a crater, the four jaw petals peel back over rings of fangs,
--     it rears, snaps shut, then arcs over and dives head-first, the whole body following its path
--   * a breach: a long back rolling out of the dunes and back under, like a whale
--   * peristaltic ripples along the body, a thrash while it holds someone, a swallow bulge
--   * in its jaws (you): the view from inside, the struggle (mash Space / click / tap)
--   * a friend in its jaws: "SHOOT THE WORM" over its head, with their struggle bar
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local ContextActionService = game:GetService("ContextActionService")
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")

local WormFX = {}

local C, UI, Config, WormPath
local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local UP = Vector3.new(0, 1, 0)
local SAND = Color3.fromRGB(196, 154, 102)
local SAND_DARK = Color3.fromRGB(112, 84, 58)
local HIDE = Color3.fromRGB(176, 104, 84)
local IVORY = Color3.fromRGB(228, 214, 182)

local folder -- client-only parts
local rig -- the built worm (hidden when it is under the sand)
local cur -- the action being drawn: { a, trail, seen = {}, ... }
local ridge -- the moving sand ridge
local vortex -- the warning ring
local shakeAmt = 0
local hud = {}
local swallowed = false
local meshOk = true

---------------------------------------------------------------- helpers

local function newPart(cls, props)
	local p = Instance.new(cls or "Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			p[k] = v
		end
	end
	p.Parent = props and props.Parent or folder
	return p
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
local function groundAt(p)
	local list = { Workspace.Terrain }
	local solid = Workspace:FindFirstChild("MapSolid")
	if solid then
		table.insert(list, solid)
	end
	groundParams.FilterDescendantsInstances = list
	local r = Workspace:Raycast(Vector3.new(p.X, p.Y + 60, p.Z), Vector3.new(0, -200, 0), groundParams)
	return r and r.Position or Vector3.new(p.X, 0, p.Z)
end

local function frameFrom(pos, xAxis, refUp)
	local x = xAxis.Magnitude > 1e-4 and xAxis.Unit or Vector3.new(1, 0, 0)
	local ref = refUp or UP
	if math.abs(x:Dot(ref)) > 0.96 then
		ref = math.abs(x.X) < 0.9 and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
	end
	local y = (ref - x * x:Dot(ref)).Unit
	return CFrame.fromMatrix(pos, x, y)
end

local function sound(id, parent, volume, pitch, maxDist)
	if not id or id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 1
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = maxDist or 260
	s.RollOffMinDistance = 12
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.Parent = parent
	return s
end

local function playAt(pos, id, volume, pitch, maxDist)
	local holder = newPart("Part", { Size = Vector3.new(1, 1, 1), Transparency = 1, Position = pos })
	local s = sound(id, holder, volume, pitch, maxDist)
	if s then
		s:Play()
	end
	Debris:AddItem(holder, 8)
	return s
end

local function shakeFrom(pos, strength, radius)
	local cp = camera.CFrame.Position
	local d = (Vector3.new(cp.X, 0, cp.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
	local k = math.clamp(1 - d / (radius or 120), 0, 1)
	shakeAmt = math.max(shakeAmt, strength * k * k)
end

---------------------------------------------------------------- particles

local DUST = "rbxasset://textures/particles/smoke_main.dds"
local CHUNK = "rbxasset://textures/particles/sparkles_main.dds"

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Texture = DUST
	e.Rate = 0
	e.LightInfluence = 1
	e.LightEmission = 0
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

local function burst(pos, scale, dir)
	scale = scale or 1
	local holder = newPart("Part", { Size = Vector3.new(2, 2, 2), Transparency = 1, Position = pos })
	local att = Instance.new("Attachment")
	att.Parent = holder
	if dir then
		att.WorldCFrame = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	local dust = emitter(att, {
		Color = ColorSequence.new(SAND),
		Speed = NumberRange.new(14 * scale, 34 * scale),
		SpreadAngle = Vector2.new(70, 70),
		Lifetime = NumberRange.new(1.2, 2.6),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3 * scale), NumberSequenceKeypoint.new(1, 11 * scale) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		Acceleration = Vector3.new(0, -14, 0),
		Drag = 2.2,
		RotSpeed = NumberRange.new(-40, 40),
		Rotation = NumberRange.new(0, 360),
	})
	dust:Emit(math.floor(70 * scale))
	local chunks = emitter(att, {
		Texture = CHUNK,
		Color = ColorSequence.new(SAND_DARK),
		Speed = NumberRange.new(30 * scale, 58 * scale),
		SpreadAngle = Vector2.new(32, 32),
		Lifetime = NumberRange.new(1.2, 2),
		Size = NumberSequence.new(0.7 * scale),
		Acceleration = Vector3.new(0, -70, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-200, 200),
	})
	chunks:Emit(math.floor(45 * scale))
	Debris:AddItem(holder, 4)
end

local function shockRing(pos, radius, life)
	local ring = newPart("Part", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 4, 4),
		CFrame = CFrame.new(pos + UP * 0.25) * CFrame.Angles(0, 0, math.pi / 2),
		Color = SAND,
		Material = Enum.Material.Sand,
		Transparency = 0.25,
		CastShadow = false,
	})
	TweenService:Create(ring, TweenInfo.new(life or 0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, (life or 0.9) + 0.2)
end

-- A raw hole of churned sand where the body goes through the ground
local function crater(pos, radius, life)
	local g = groundAt(pos)
	local outer = newPart("Part", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.35, radius * 2.3, radius * 2.3),
		CFrame = CFrame.new(g + UP * 0.08) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(176, 136, 90),
		Material = Enum.Material.Sand,
		CastShadow = false,
	})
	local inner = newPart("Part", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, radius * 1.45, radius * 1.45),
		CFrame = CFrame.new(g + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(70, 50, 34),
		Material = Enum.Material.Sand,
		CastShadow = false,
	})
	local att = Instance.new("Attachment")
	att.Parent = inner
	att.WorldCFrame = CFrame.new(g + UP * 0.5)
	local fall = emitter(att, {
		Color = ColorSequence.new(SAND),
		Rate = 60,
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(60, 60),
		EmissionDirection = Enum.NormalId.Top,
		Lifetime = NumberRange.new(0.6, 1.3),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Acceleration = Vector3.new(0, -18, 0),
	})
	task.delay(life * 0.55, function()
		fall.Enabled = false
	end)
	task.delay(life, function()
		TweenService:Create(outer, TweenInfo.new(2), { Transparency = 1 }):Play()
		TweenService:Create(inner, TweenInfo.new(2), { Transparency = 1 }):Play()
	end)
	Debris:AddItem(outer, life + 2.2)
	Debris:AddItem(inner, life + 2.2)
	return fall
end

---------------------------------------------------------------- the rig

local function meshPiece(name, art, size, color)
	local p = newPart("Part", { Name = name, Size = size, Color = color or HIDE, Material = Enum.Material.Leather, CastShadow = true })
	if meshOk then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.FileMesh
		m.MeshId = art.Mesh
		m.TextureId = art.Texture
		m.Scale = Vector3.new(size.X / art.Size.X, size.Y / art.Size.Y, size.Z / art.Size.Z)
		m.Parent = p
		return p, m
	end
	-- fallback: a fleshy cylinder with the generated hide material
	p.Shape = Enum.PartType.Cylinder
	p.MaterialVariant = Config.WormArt.Hide
	return p, nil
end

local function fang(size)
	local t = newPart("CornerWedgePart", {
		Name = "Fang",
		Size = size,
		Color = IVORY,
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.04,
		CastShadow = false,
	})
	return t
end

local function buildRig()
	local art = Config.WormArt
	local model = Instance.new("Model")
	model.Name = "DeathWorm"
	local r = { model = model, segs = {}, petals = {}, ringTeeth = {}, list = {} }
	local prevFolder = folder
	folder = model

	-- body pieces, overlapping so the bends never show a gap
	for i = 1, WormPath.SEGMENTS do
		local rad = WormPath.radius(i)
		local p, m = meshPiece("Seg" .. i, art.Segment, Vector3.new(WormPath.SPACING * 1.5, rad * 2, rad * 2))
		r.segs[i] = { part = p, mesh = m, scale = m and m.Scale, rad = rad }
	end
	-- the tail: a tapering point (its mesh points along +Y)
	local tr = WormPath.radius(WormPath.SEGMENTS) * 2 + 0.4
	local tail, tm = meshPiece("Tail", art.Tail, Vector3.new(tr, 9.5, tr))
	if not tm then
		tail.Shape = Enum.PartType.Block
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Sphere
		sm.Parent = tail
	end
	r.tail = tail

	-- the head: a fatter, shorter piece of the same hide
	local hd = WormPath.radius(0) * 2 + 0.5
	r.headD = hd
	r.headLen = 6.2
	r.head = meshPiece("Head", art.Segment, Vector3.new(r.headLen, hd, hd))
	-- the gullet: wet red flesh inside the mouth, and the black throat at its centre
	r.gullet = newPart("Part", {
		Name = "Gullet",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, hd * 0.86, hd * 0.86),
		Color = Color3.fromRGB(196, 80, 74),
		Material = Enum.Material.Rubber,
		MaterialVariant = art.Gullet,
		CastShadow = false,
	})
	r.throat = newPart("Part", {
		Name = "Throat",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, hd * 0.38, hd * 0.38),
		Color = Color3.fromRGB(14, 3, 3),
		Material = Enum.Material.SmoothPlastic,
		CastShadow = false,
	})
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 86, 52)
	glow.Range = 16
	glow.Brightness = 1.4
	glow.Shadows = false
	glow.Parent = r.throat
	r.glow = glow
	-- a ring of fangs round the throat, pointing in
	for k = 1, 14 do
		r.ringTeeth[k] = fang(Vector3.new(0.55, k % 2 == 0 and 2.2 or 1.6, 0.55))
	end
	-- four jaw petals that peel back like a flower, each lined with fangs
	for k = 1, 4 do
		local petal = newPart("Part", {
			Name = "Petal" .. k,
			Size = Vector3.new(hd * 0.66, 1.5, hd * 0.78),
			Color = HIDE,
			Material = Enum.Material.Leather,
			MaterialVariant = art.Hide,
			CastShadow = true,
		})
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Sphere
		sm.Parent = petal
		-- the wet inner face
		local inner = newPart("Part", {
			Name = "PetalInner" .. k,
			Size = Vector3.new(hd * 0.58, 0.6, hd * 0.66),
			Color = Color3.fromRGB(190, 74, 70),
			Material = Enum.Material.Rubber,
			MaterialVariant = art.Gullet,
			CastShadow = false,
		})
		local sm2 = Instance.new("SpecialMesh")
		sm2.MeshType = Enum.MeshType.Sphere
		sm2.Parent = inner
		local teeth = {}
		for j = 1, 4 do
			teeth[j] = fang(Vector3.new(0.5, j <= 2 and 1.9 or 1.4, 0.5))
		end
		r.petals[k] = { part = petal, inner = inner, teeth = teeth }
	end
	folder = prevFolder

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(r.list, d)
		end
	end
	r.cfs = table.create(#r.list)
	-- sand sheds off the body as it comes up
	local shed = Instance.new("Attachment")
	shed.Parent = r.head
	r.shed = emitter(shed, {
		Color = ColorSequence.new(SAND),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 180),
		Lifetime = NumberRange.new(0.8, 1.6),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3.2) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Acceleration = Vector3.new(0, -30, 0),
	})
	r.bodyShed = {}
	for _, i in ipairs({ 3, 7, 11 }) do
		local a = Instance.new("Attachment")
		a.Parent = r.segs[i].part
		table.insert(r.bodyShed, emitter(a, {
			Color = ColorSequence.new(SAND),
			Speed = NumberRange.new(1, 4),
			SpreadAngle = Vector2.new(180, 180),
			Lifetime = NumberRange.new(0.7, 1.4),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 2.6) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
			Acceleration = Vector3.new(0, -30, 0),
		}))
	end
	-- the rescue sign over its head while it holds someone
	local bb = Instance.new("BillboardGui")
	bb.Name = "Rescue"
	bb.Size = UDim2.new(0, 260, 0, 64)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 220
	bb.Enabled = false
	bb.Parent = r.head
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 28)
	title.Font = Enum.Font.BuilderSansExtraBold
	title.TextSize = 22
	title.TextColor3 = Color3.fromRGB(255, 90, 70)
	title.TextStrokeTransparency = 0.3
	title.Text = "SHOOT THE WORM!"
	title.Parent = bb
	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.new(0.1, 0, 0, 34)
	barBg.Size = UDim2.new(0.8, 0, 0, 10)
	barBg.BackgroundColor3 = Color3.fromRGB(20, 12, 10)
	barBg.BorderSizePixel = 0
	barBg.Parent = bb
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(255, 200, 120)
	fill.BorderSizePixel = 0
	fill.Parent = barBg
	local who = Instance.new("TextLabel")
	who.BackgroundTransparency = 1
	who.Position = UDim2.new(0, 0, 0, 46)
	who.Size = UDim2.new(1, 0, 0, 16)
	who.Font = Enum.Font.BuilderSansBold
	who.TextSize = 14
	who.TextColor3 = Color3.fromRGB(240, 230, 210)
	who.TextStrokeTransparency = 0.4
	who.Text = ""
	who.Parent = bb
	r.rescue = { gui = bb, fill = fill, who = who }

	model.Parent = nil
	return r
end

---------------------------------------------------------------- the path the body follows

local SAMPLE = 1 / 60

local function newTrail(a)
	local tr = { pts = {}, cum = {}, t = 0 }
	local function push(p)
		local n = #tr.pts
		if n == 0 then
			tr.pts[1] = p
			tr.cum[1] = 0
			return
		end
		local d = (p - tr.pts[n]).Magnitude
		if d < 0.04 then
			return
		end
		tr.pts[n + 1] = p
		tr.cum[n + 1] = tr.cum[n] + d
	end
	tr.push = push
	for _, p in ipairs(WormPath.preTrail(a)) do
		push(p)
	end
	return tr
end

local function advance(tr, a, t)
	-- never sample a huge backlog (a frame hitch): jump the gap in one step
	if t - tr.t > 3 then
		tr.t = t - 3
	end
	while tr.t + SAMPLE <= t do
		tr.t = tr.t + SAMPLE
		tr.push(WormPath.headAt(a, tr.t))
	end
end

-- the point `d` studs back along the path from the head (which is at headPos)
local function pointBack(tr, headPos, d)
	local pts, cum = tr.pts, tr.cum
	local n = #pts
	local tailLen = (headPos - pts[n]).Magnitude
	local total = cum[n] + tailLen
	local s = total - d
	if s >= cum[n] then
		local k = tailLen > 1e-4 and (s - cum[n]) / tailLen or 0
		return pts[n]:Lerp(headPos, k)
	end
	if s <= 0 then
		local dir = n > 1 and (pts[1] - pts[2]).Unit or -UP
		return pts[1] + dir * (-s)
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = math.floor((lo + hi) / 2)
		if cum[mid] <= s then
			lo = mid
		else
			hi = mid
		end
	end
	local seg = cum[hi] - cum[lo]
	local k = seg > 1e-4 and (s - cum[lo]) / seg or 0
	return pts[lo]:Lerp(pts[hi], k)
end

---------------------------------------------------------------- drawing one frame of an action

local function petalFrames(headCF, open, hd)
	local fwd = headCF.XVector
	local ry, rz = headCF.YVector, headCF.ZVector
	local mouth = headCF.Position + fwd * (rig.headLen * 0.5 - 0.2)
	local out = {}
	local phi = math.rad(-58 + 170 * open)
	local Lp = hd * 0.66
	for k = 1, 4 do
		local ang = math.rad(45 + (k - 1) * 90)
		local rh = (ry * math.cos(ang) + rz * math.sin(ang)).Unit
		local hinge = mouth + rh * (hd * 0.5 - 0.35)
		local tip = (fwd * math.cos(phi) + rh * math.sin(phi)).Unit
		local normal = (-fwd * math.sin(phi) + rh * math.cos(phi)).Unit
		local center = hinge + tip * (Lp * 0.5)
		local cf = CFrame.fromMatrix(center, tip, normal)
		out[k] = { cf = cf, tip = tip, normal = normal, hinge = hinge }
	end
	return out, mouth
end

local function drawAction(now)
	local a = cur.a
	local t = math.max(0, now - a.t0) -- before the start: the whole body still waiting under the sand
	local r = rig
	advance(cur.trail, a, t)
	local head = WormPath.headAt(a, t)
	local sway0 = WormPath.sway(a, t, 0)
	head = head + sway0
	local tr = cur.trail

	-- head orientation: its own facing while it rears and holds, otherwise along the path
	local face = WormPath.facing(a, t)
	local fwd
	if face then
		fwd = face
		if a.grab or a.roar then
			-- thrash: the facing wobbles with the sway
			fwd = (fwd + sway0 * 0.06).Unit
		end
	else
		local back = pointBack(tr, head, 2)
		fwd = (head - back)
		fwd = fwd.Magnitude > 1e-3 and fwd.Unit or UP
	end
	local headCF = frameFrom(head, fwd, a.dir and (a.dir + UP * 0.2) or UP)

	local list, cfs = r.list, r.cfs
	local n = 0
	local function put(part, cf)
		n = n + 1
		list[n] = part
		cfs[n] = cf
	end
	put(r.head, headCF)
	local hd = r.headD
	put(r.gullet, headCF * CFrame.new(r.headLen * 0.5 - 0.9, 0, 0))
	put(r.throat, headCF * CFrame.new(r.headLen * 0.5 - 0.55, 0, 0))

	-- jaws
	local open = WormPath.mouth(a, t)
	local petals, mouth = petalFrames(headCF, open, hd)
	for k = 1, 4 do
		local pf = petals[k]
		local pd = r.petals[k]
		put(pd.part, pf.cf)
		put(pd.inner, pf.cf * CFrame.new(0, -0.55, 0))
		for j = 1, 4 do
			local along = (j <= 2) and 0.18 or -0.12
			local side = (j % 2 == 0) and 0.24 or -0.24
			local base = pf.cf * CFrame.new(pf.cf.XVector:Dot(pf.tip) * along * hd * 0.66, -0.7, side * hd * 0.62)
			local dir = (-pf.normal * 0.9 + pf.tip * 0.35).Unit
			put(pd.teeth[j], frameFrom(base.Position + dir * 0.6, pf.tip, dir) * CFrame.Angles(0, 0, 0))
		end
	end
	-- the fang ring inside, pointing in toward the throat
	for k = 1, #r.ringTeeth do
		local ang = (k / #r.ringTeeth) * math.pi * 2
		local rh = headCF.YVector * math.cos(ang) + headCF.ZVector * math.sin(ang)
		local base = mouth - fwd * 0.5 + rh * (hd * 0.36)
		local dir = (-rh * 0.8 + fwd * 0.25).Unit
		put(r.ringTeeth[k], frameFrom(base + dir * 0.7, fwd, dir))
	end

	-- body: each piece sits on the path behind the head, with a ripple and the sway
	local bulgeAt = cur.gulpAt and (now - cur.gulpAt) / 1.6 * (WormPath.SEGMENTS + 2) or -99
	for i = 1, WormPath.SEGMENTS do
		local seg = r.segs[i]
		local d = WormPath.HEAD_GAP + (i - 1) * WormPath.SPACING
		local p = pointBack(tr, head - sway0, d) + WormPath.sway(a, t, i)
		local pa = pointBack(tr, head - sway0, d - 1.2) + WormPath.sway(a, t, i - 0.3)
		local pb = pointBack(tr, head - sway0, d + 1.2) + WormPath.sway(a, t, i + 0.3)
		local tan = pa - pb
		put(seg.part, frameFrom(p, tan.Magnitude > 1e-3 and tan or fwd, a.dir and (a.dir + UP * 0.2) or UP))
		if seg.mesh then
			local ripple = 1 + 0.05 * math.sin(now * 5.6 - i * 0.75)
			local b = 0
			if bulgeAt > -50 then
				b = 0.38 * math.exp(-((i - bulgeAt) ^ 2) / 2.2)
			end
			local k = ripple + b
			seg.mesh.Scale = Vector3.new(seg.scale.X, seg.scale.Y * k, seg.scale.Z * k)
		end
	end
	-- tail
	local dTail = WormPath.HEAD_GAP + (WormPath.SEGMENTS - 1) * WormPath.SPACING + 5.5
	local pt = pointBack(tr, head - sway0, dTail)
	local ptb = pointBack(tr, head - sway0, dTail + 2)
	local tdir = ptb - pt
	tdir = tdir.Magnitude > 1e-3 and tdir.Unit or -fwd
	-- the tail mesh points along its own +Y: aim +Y backward along the path
	put(r.tail, CFrame.lookAt(pt, pt + tdir) * CFrame.Angles(-math.pi / 2, 0, 0))

	Workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)

	-- sand falling off whatever is just out of the ground
	local groundY = cur.groundY or a.at and a.at.Y or 0
	local hh = head.Y - groundY
	r.shed.Rate = (hh > 0 and hh < 26) and 26 or 0
	for _, e in ipairs(r.bodyShed) do
		e.Rate = (hh > 2) and 10 or 0
	end
	r.glow.Brightness = 0.6 + open * 2.2

	-- one-shot moments: the eruption, the bite, the dive
	local seen = cur.seen
	if a.kind == "Erupt" then
		if not seen.erupt and t >= 0 then
			seen.erupt = true
			burst(a.at, 1.25)
			shockRing(a.at, 30, 0.9)
			cur.hole = crater(a.at, 5.6, WormPath.holdEnd(a) < 1e5 and WormPath.holdEnd(a) + a.fall + 2 or 12)
			shakeFrom(a.at, 2.6, 110)
			playAt(a.at, Config.Sounds.WormEmerge, 2.4, 0.8, 320)
			if a.roar then
				task.delay(a.rise * 0.8, function()
					playAt(a.at + UP * a.height, Config.Sounds.WormRoar, 3, 0.55, 420)
					playAt(a.at + UP * a.height, Config.Sounds.Screech, 1.4, 0.42, 380)
				end)
			end
		end
		if not seen.bite and t >= a.rise * 0.86 and not a.roar then
			seen.bite = true
			playAt(head, Config.Sounds.WormBite, 2, 0.7, 200)
			shakeFrom(a.at, 1.4, 60)
		end
		local he = WormPath.holdEnd(a)
		if he < WormPath.GRAB_HOLD and not seen.dive and t >= he + a.fall * 0.78 then
			seen.dive = true
			local dp = WormPath.diveAt(a)
			burst(dp, 1.05, (dp - WormPath.apex(a)).Unit)
			shockRing(dp, 22, 0.8)
			crater(dp, 5, 3.5)
			shakeFrom(dp, 1.8, 90)
			playAt(dp, Config.Sounds.WormEmerge, 1.8, 0.62, 260)
		end
	else
		-- breach: splashes where it leaves and re-enters the sand
		local p0, p3 = a.from, a.from + a.dir * a.len
		if not seen.out and t >= a.dur * 0.12 then
			seen.out = true
			burst(p0 + a.dir * a.len * 0.12, 0.75, (a.dir + UP).Unit)
			crater(p0 + a.dir * a.len * 0.12, 4.6, a.dur * 0.9)
			playAt(p0, Config.Sounds.WormEmerge, 1.4, 0.75, 260)
			shakeFrom(p0, 1.1, 90)
		end
		if not seen.into and t >= a.dur * 0.86 then
			seen.into = true
			burst(p3 - a.dir * a.len * 0.12, 0.7, (a.dir - UP).Unit)
			crater(p3 - a.dir * a.len * 0.12, 4.4, a.dur * 0.6 + 1.5)
		end
	end
end

local function showRig(on)
	if not rig then
		return
	end
	local want = on and Workspace or nil
	if rig.model.Parent ~= want then
		rig.model.Parent = want
	end
	if not on then
		rig.rescue.gui.Enabled = false
	end
end

---------------------------------------------------------------- the ridge (under the sand) and the warning ring

local function buildRidge()
	local p = newPart("Part", {
		Name = "WormRidge",
		Size = Vector3.new(7.5, 2.6, 16),
		Color = Color3.fromRGB(190, 148, 98),
		Material = Enum.Material.Sand,
		CastShadow = true,
	})
	local sm = Instance.new("SpecialMesh")
	sm.MeshType = Enum.MeshType.Sphere
	sm.Parent = p
	local front = Instance.new("Attachment")
	front.Position = Vector3.new(0, 0.6, -6)
	front.Parent = p
	local spray = emitter(front, {
		Color = ColorSequence.new(SAND),
		Speed = NumberRange.new(5, 12),
		SpreadAngle = Vector2.new(40, 40),
		EmissionDirection = Enum.NormalId.Top,
		Lifetime = NumberRange.new(0.6, 1.3),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3.6) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Acceleration = Vector3.new(0, -24, 0),
	})
	local back = Instance.new("Attachment")
	back.Position = Vector3.new(0, 0.2, 6)
	back.Parent = p
	local wake = emitter(back, {
		Color = ColorSequence.new(Color3.fromRGB(206, 170, 120)),
		Speed = NumberRange.new(0.5, 2),
		SpreadAngle = Vector2.new(70, 70),
		Lifetime = NumberRange.new(1.6, 3),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
	})
	local rumble = sound(Config.Sounds.WormRumble, p, 0, 1, 170)
	if rumble then
		rumble.Looped = true
		rumble:Play()
	end
	return { part = p, spray = spray, wake = wake, rumble = rumble, pos = nil, lift = 0, heading = Vector3.new(0, 0, -1) }
end

local function buildVortex()
	local holder = newPart("Part", { Name = "WormRing", Size = Vector3.new(18, 0.2, 18), Transparency = 1 })
	local ring = emitter(holder, {
		Shape = Enum.ParticleEmitterShape.Disc,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
		ShapePartial = 0.06,
		Color = ColorSequence.new(SAND),
		Speed = NumberRange.new(4, 9),
		EmissionDirection = Enum.NormalId.Top,
		Lifetime = NumberRange.new(0.5, 1),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
		Acceleration = Vector3.new(0, -16, 0),
	})
	local swirl = emitter(holder, {
		Shape = Enum.ParticleEmitterShape.Disc,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Color = ColorSequence.new(Color3.fromRGB(176, 138, 92)),
		Speed = NumberRange.new(3, 7),
		Lifetime = NumberRange.new(0.8, 1.4),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0.6) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }),
		RotSpeed = NumberRange.new(-120, 120),
	})
	local sink = newPart("Part", {
		Name = "Sink",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 2, 2),
		Color = Color3.fromRGB(92, 66, 44),
		Material = Enum.Material.Sand,
		Transparency = 1,
		CastShadow = false,
	})
	local cracks = {}
	for k = 1, 26 do
		cracks[k] = newPart("Part", {
			Name = "Crack",
			Size = Vector3.new(0.35, 0.12, 1.6),
			Color = Color3.fromRGB(70, 50, 34),
			Material = Enum.Material.Sand,
			Transparency = 1,
			CastShadow = false,
		})
	end
	local pebbles = {}
	for k = 1, 9 do
		pebbles[k] = newPart("Part", {
			Name = "Pebble",
			Size = Vector3.new(0.45, 0.35, 0.4),
			Color = Color3.fromRGB(120, 96, 76),
			Material = Enum.Material.Slate,
			Transparency = 1,
			CastShadow = false,
		})
	end
	return { holder = holder, ring = ring, swirl = swirl, sink = sink, cracks = cracks, pebbles = pebbles, on = false }
end

local function hideVortex()
	if not vortex.on then
		return
	end
	vortex.on = false
	vortex.ring.Rate = 0
	vortex.swirl.Rate = 0
	vortex.sink.Transparency = 1
	for _, c in ipairs(vortex.cracks) do
		c.Transparency = 1
	end
	for _, p in ipairs(vortex.pebbles) do
		p.Transparency = 1
	end
end

local function drawVortex(lock, R, k, now)
	local g = groundAt(lock)
	vortex.on = true
	vortex.holder.Size = Vector3.new(R * 2, 0.2, R * 2)
	vortex.holder.CFrame = CFrame.new(g + UP * 0.3)
	vortex.ring.Rate = 70 + k * 160
	vortex.swirl.Rate = 30 + k * 90
	local sr = 1.5 + k * R * 0.55
	vortex.sink.Size = Vector3.new(0.3, sr * 2, sr * 2)
	vortex.sink.CFrame = CFrame.new(g + UP * 0.06) * CFrame.Angles(0, 0, math.pi / 2)
	vortex.sink.Transparency = 0.55 - k * 0.4
	for i, c in ipairs(vortex.cracks) do
		local ang = (i / #vortex.cracks) * math.pi * 2 + now * 0.35
		local p = g + Vector3.new(math.cos(ang) * R, 0.05, math.sin(ang) * R)
		c.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(ang), 0, math.cos(ang)))
		c.Transparency = 0.6 - 0.45 * k + 0.15 * math.sin(now * 12 + i)
	end
	for i, pb in ipairs(vortex.pebbles) do
		local ang = i * 2.39 + now * (0.8 + i * 0.1)
		local rr = R * (0.25 + (i % 4) * 0.18)
		local hop = math.abs(math.sin(now * (9 + i) + i)) * (0.6 + k * 1.6)
		local p = g + Vector3.new(math.cos(ang) * rr, 0.2 + hop, math.sin(ang) * rr)
		pb.CFrame = CFrame.new(p) * CFrame.Angles(now * 5 + i, now * 3, 0)
		pb.Transparency = 0
	end
end

---------------------------------------------------------------- HUD: tremor meter, warnings, the struggle

local function buildHud()
	local gui = C.gui
	local frame = UI.make("Frame", {
		Name = "Tremor",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -118),
		Size = UDim2.new(0, 236, 0, 46),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	local label = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = UI.FontLabel,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(230, 200, 150),
		Text = "T R E M O R",
		Parent = frame,
	})
	UI.textShadow(label, 0.35)
	local bars = {}
	local n = 34
	for i = 1, n do
		bars[i] = UI.make("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new((i - 1) / n, 1, 0, 32),
			Size = UDim2.new(1 / n, -2, 0, 2),
			BackgroundColor3 = Color3.fromRGB(230, 200, 150),
			BorderSizePixel = 0,
			Parent = frame,
		})
	end
	hud.tremor = frame
	hud.tremorLabel = label
	hud.bars = bars
	hud.level = 0

	-- the ring warning, for whoever is standing in it
	local warn = UI.make("TextLabel", {
		Name = "WormWarn",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.3, 0),
		Size = UDim2.new(0.8, 0, 0, 44),
		BackgroundTransparency = 1,
		Font = UI.FontHeavy,
		TextSize = 30,
		TextColor3 = Color3.fromRGB(255, 92, 70),
		TextStrokeTransparency = 0.25,
		Text = "THE SAND IS MOVING UNDER YOU. GET OUT OF THE RING!",
		Visible = false,
		Parent = gui,
	})
	hud.warn = warn

	-- in the jaws
	local full = player:WaitForChild("PlayerGui"):FindFirstChild("GobiOverlay") or gui
	local maw = UI.make("Frame", {
		Name = "InTheJaws",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(40, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
		ZIndex = 40,
		Parent = full,
	})
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.85), NumberSequenceKeypoint.new(1, 0) })
	grad.Rotation = 90
	grad.Parent = maw
	local big = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.62, 0),
		Size = UDim2.new(0.9, 0, 0, 60),
		BackgroundTransparency = 1,
		Font = UI.FontHeavy,
		TextSize = 46,
		TextColor3 = Color3.fromRGB(255, 230, 210),
		TextStrokeTransparency = 0.2,
		Text = "STRUGGLE!",
		ZIndex = 42,
		Parent = maw,
	})
	local how = UI.make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.62, 44),
		Size = UDim2.new(0.9, 0, 0, 24),
		BackgroundTransparency = 1,
		Font = UI.FontBold,
		TextSize = 20,
		TextColor3 = Color3.fromRGB(240, 210, 190),
		TextStrokeTransparency = 0.3,
		Text = "Mash SPACE (or click / tap) to tear free. Friends can shoot it to help.",
		ZIndex = 42,
		Parent = maw,
	})
	local barBg = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.62, 86),
		Size = UDim2.new(0, 420, 0, 18),
		BackgroundColor3 = Color3.fromRGB(16, 6, 6),
		BorderSizePixel = 0,
		ZIndex = 42,
		Parent = maw,
	})
	local fill = UI.make("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(255, 200, 120),
		BorderSizePixel = 0,
		ZIndex = 43,
		Parent = barBg,
	})
	local timeBar = UI.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.62, 104),
		Size = UDim2.new(0, 420, 0, 5),
		BackgroundColor3 = Color3.fromRGB(255, 70, 50),
		BorderSizePixel = 0,
		ZIndex = 42,
		Parent = maw,
	})
	hud.maw = { frame = maw, big = big, how = how, fill = fill, time = timeBar }
end

local function updateTremor(dt, now)
	local wm = Workspace:FindFirstChild("WormMarker")
	local hrp = C.Util.hrp(player)
	local st = wm and wm:GetAttribute("State") or "Off"
	local target = 0
	local dist = math.huge
	if wm and hrp and st ~= "Off" and st ~= "Dormant" then
		dist = C.Util.flatDist(wm.Position, hrp.Position)
		local f = ({ Wander = 0.4, Hunt = 1, Telegraph = 1.25, Strike = 1.4, Cooldown = 0.55 })[st] or 0.3
		target = math.clamp(1 - dist / 150, 0, 1) * f
	end
	hud.level = hud.level + (target - hud.level) * math.min(1, dt * 4)
	local lv = hud.level
	hud.tremor.Visible = lv > 0.04 and not swallowed
	if not hud.tremor.Visible then
		return
	end
	for i, b in ipairs(hud.bars) do
		local h = 2 + math.abs(math.sin(now * (13 + i * 0.7) + i * 1.7) * math.sin(now * 3.1 + i * 0.4)) * 26 * lv
		b.Size = UDim2.new(1 / #hud.bars, -2, 0, math.floor(h))
		b.BackgroundColor3 = Color3.fromRGB(230, 200, 150):Lerp(Color3.fromRGB(255, 80, 60), math.clamp((lv - 0.35) * 1.6, 0, 1))
	end
	local mine = wm and wm:GetAttribute("Target") == player.UserId
	local word
	if st == "Hunt" and mine then
		word = "IT IS COMING FOR YOU  ·  FREEZE OR FIND ROCK"
	elseif st == "Hunt" then
		word = "S O M E T H I N G   I S   H U N T I N G"
	elseif st == "Telegraph" or st == "Strike" then
		word = "I T   I S   H E R E"
	else
		word = "T R E M O R"
	end
	hud.tremorLabel.Text = word
	hud.tremorLabel.TextColor3 = (st == "Hunt" or st == "Telegraph" or st == "Strike") and Color3.fromRGB(255, 120, 90) or Color3.fromRGB(230, 200, 150)
end

---------------------------------------------------------------- the struggle (you, in its jaws)

local function struggleInput(_, inputState)
	if inputState == Enum.UserInputState.Begin and swallowed then
		C.Remotes.get("Worm"):FireServer("Struggle")
		shakeAmt = math.max(shakeAmt, 1.2)
		local f = hud.maw.big
		f.TextSize = 54
		TweenService:Create(f, TweenInfo.new(0.12), { TextSize = 46 }):Play()
	end
	return swallowed and Enum.ContextActionResult.Sink or Enum.ContextActionResult.Pass
end

local insideSound

local function setSwallowed(on)
	if on == swallowed then
		return
	end
	swallowed = on
	hud.maw.frame.Visible = on
	if insideSound then
		insideSound:Destroy()
		insideSound = nil
	end
	if on then
		-- muffled: your own heartbeat, pounding, inside the thing
		insideSound = Instance.new("Sound")
		insideSound.SoundId = Config.Sounds.Heartbeat
		insideSound.Looped = true
		insideSound.Volume = 1.6
		insideSound.PlaybackSpeed = 1.45
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -30
		eq.MidGain = -8
		eq.LowGain = 6
		eq.Parent = insideSound
		insideSound.Parent = game:GetService("SoundService")
		insideSound:Play()
		camera.CameraType = Enum.CameraType.Scriptable
		ContextActionService:BindActionAtPriority("WormStruggle", struggleInput, true, 3000, Enum.KeyCode.Space, Enum.KeyCode.E, Enum.KeyCode.ButtonA, Enum.UserInputType.MouseButton1)
		ContextActionService:SetTitle("WormStruggle", "STRUGGLE")
		ContextActionService:SetPosition("WormStruggle", UDim2.new(0.5, -50, 0.75, 0))
	else
		ContextActionService:UnbindAction("WormStruggle")
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		local hum = C.Util.humanoid(player)
		if hum then
			camera.CameraSubject = hum
		end
	end
end

local function updateSwallowed(now)
	local on = player:GetAttribute("Swallowed") == true
	setSwallowed(on)
	if not on then
		return
	end
	local need = player:GetAttribute("SwallowNeed") or 1
	local got = player:GetAttribute("SwallowGot") or 0
	local untilT = player:GetAttribute("SwallowUntil") or now
	hud.maw.fill.Size = UDim2.new(math.clamp(got / need, 0, 1), 0, 1, 0)
	local left = math.clamp((untilT - now) / Config.WormStruggle.Time, 0, 1)
	hud.maw.time.Size = UDim2.new(0, 420 * left, 0, 5)
	hud.maw.frame.BackgroundTransparency = 0.35 + 0.15 * math.sin(now * 9)
	-- the view from inside the jaws: the petals closed round you, teeth, the glow from the throat
	if rig and rig.model.Parent then
		local h = rig.head.CFrame
		local fwd = h.XVector
		camera.FieldOfView = 84
		local eye = h.Position + fwd * (rig.headLen * 0.5 + 0.4)
		camera.CFrame = CFrame.lookAt(eye, eye + fwd * 8) * CFrame.Angles(0, 0, math.sin(now * 7) * 0.25)
	end
end

---------------------------------------------------------------- per frame

local function updateRescueSign(now)
	if not cur or not rig.model.Parent then
		return
	end
	local a = cur.a
	local victim = cur.victim and Players:GetPlayerByUserId(cur.victim)
	local on = a.grab and not a.holdEnd and victim ~= nil and victim ~= player
	rig.rescue.gui.Enabled = on
	if on then
		local need = victim:GetAttribute("SwallowNeed") or 1
		local got = victim:GetAttribute("SwallowGot") or 0
		rig.rescue.fill.Size = UDim2.new(math.clamp(got / need, 0, 1), 0, 1, 0)
		rig.rescue.who.Text = victim.DisplayName .. " is in its jaws"
	end
end

local function updateRidge(dt, now)
	local wm = Workspace:FindFirstChild("WormMarker")
	local st = wm and wm.Parent and wm:GetAttribute("State") or "Off"
	local wantLift = ({ Hunt = 1, Wander = 0.3, Cooldown = 0.45 })[st] or 0
	if cur then
		wantLift = 0 -- the body is out, or on its way down: no ridge
	end
	ridge.lift = ridge.lift + (wantLift - ridge.lift) * math.min(1, dt * 3)
	if not wm or not wm.Parent then
		ridge.part.Transparency = 1
		ridge.spray.Rate = 0
		ridge.wake.Rate = 0
		if ridge.rumble then
			ridge.rumble.Volume = 0
		end
		return
	end
	local target = wm.Position
	if not ridge.pos or (ridge.pos - target).Magnitude > 60 then
		ridge.pos = target
	end
	local prev = ridge.pos
	ridge.pos = ridge.pos:Lerp(target, 1 - math.exp(-dt * 5))
	local mv = Vector3.new(ridge.pos.X - prev.X, 0, ridge.pos.Z - prev.Z)
	local speed = mv.Magnitude / math.max(dt, 1e-3)
	if mv.Magnitude > 1e-3 then
		ridge.heading = ridge.heading:Lerp(mv.Unit, math.min(1, dt * 4)).Unit
	end
	local g = groundAt(ridge.pos)
	local lift = ridge.lift
	local bob = math.sin(now * 3.2) * 0.25 * lift
	local cf = CFrame.lookAt(g, g + ridge.heading) * CFrame.new(0, -1.35 + lift * 1.15 + bob, 0)
	ridge.part.CFrame = cf
	ridge.part.Transparency = lift < 0.05 and 1 or 0
	local moving = math.clamp(speed / 12, 0, 1)
	ridge.spray.Rate = lift * moving * 60
	ridge.wake.Rate = lift * moving * 22
	if ridge.rumble then
		ridge.rumble.Volume = (0.35 + lift * 1.4) * (st == "Off" and 0 or 1)
		ridge.rumble.PlaybackSpeed = 0.75 + lift * 0.3
	end
	-- you feel it before you see it
	if lift > 0.05 then
		shakeFrom(ridge.pos, 0.2 + lift * 0.35, 50)
	end
end

local function updateVortex(now)
	local wm = Workspace:FindFirstChild("WormMarker")
	local lock = wm and wm.Parent and wm:GetAttribute("Lock")
	local st = wm and wm:GetAttribute("State")
	if not lock or st ~= "Telegraph" then
		hideVortex()
		hud.warn.Visible = false
		return
	end
	local R = wm:GetAttribute("LockR") or 9
	local t0 = wm:GetAttribute("LockT0") or serverNow()
	local dur = wm:GetAttribute("LockDur") or 1.5
	local k = math.clamp((serverNow() - t0) / dur, 0, 1)
	drawVortex(lock, R, k, now)
	shakeFrom(lock, 0.8 + k * 1.6, R + 26)
	local hrp = C.Util.hrp(player)
	local inside = hrp and C.Util.flatDist(hrp.Position, lock) < R + 1.5
	hud.warn.Visible = inside and not swallowed
	if inside then
		hud.warn.TextTransparency = 0.1 * math.abs(math.sin(now * 10))
	end
end

local function update(dt)
	local now = serverNow()
	if cur then
		local t = now - cur.a.t0
		-- never hold forever if the server's "let go" got lost
		if cur.a.grab and not cur.a.holdEnd and t > cur.a.rise + Config.WormStruggle.Time + 3 then
			cur.a.holdEnd = t
			cur.a.outcome = "gulp"
		end
		if t > WormPath.duration(cur.a) + 0.2 then
			cur = nil
			showRig(false)
		else
			showRig(true)
			local ok, err = pcall(drawAction, now)
			if not ok then
				warn("[WormFX] " .. tostring(err))
				cur = nil
				showRig(false)
			end
			updateRescueSign(now)
		end
	end
	updateRidge(dt, now)
	updateVortex(now)
	updateTremor(dt, now)
	updateSwallowed(now)
	shakeAmt = math.max(0, shakeAmt - dt * 2.4)
end

---------------------------------------------------------------- events from the server

local function onAct(a)
	if type(a) ~= "table" then
		return
	end
	cur = { a = a, trail = newTrail(a), seen = {} }
	if a.kind == "Erupt" then
		cur.groundY = a.at.Y
	else
		cur.groundY = a.from.Y
	end
	-- the body starts hidden under the sand: draw the first frame now so nothing pops
	showRig(true)
end

local function onRemote(kind, ...)
	if kind == "Act" then
		onAct(...)
	elseif kind == "Grab" then
		local id, userId = ...
		if cur and cur.a.id == id then
			cur.a.grab = true
			cur.victim = userId
			playAt(cur.a.at + UP * cur.a.height, Config.Sounds.WormGulp, 1.6, 0.6, 180)
		end
	elseif kind == "End" then
		local id, holdEnd, outcome, victimId = ...
		if cur and cur.a.id == id then
			cur.a.holdEnd = holdEnd
			cur.a.outcome = outcome
			local apex = WormPath.apex(cur.a)
			if outcome == "gulp" then
				cur.gulpAt = serverNow()
				playAt(apex, Config.Sounds.WormGulp, 2.2, 0.45, 220)
			elseif outcome == "spit" or outcome == "flinch" then
				playAt(apex, Config.Sounds.WormRoar, 2.6, 0.7, 320)
				playAt(apex, Config.Sounds.Screech, 1.2, 0.5, 300)
				burst(apex + cur.a.dir * 3, 0.5)
			end
			if victimId == player.UserId and outcome == "spit" then
				-- thrown clear
				local dir = cur.a.dir
				task.delay(0.25, function()
					local hrp = C.Util.hrp(player)
					if hrp and not hrp.Anchored then
						hrp.AssemblyLinearVelocity = -dir * 26 + UP * 24
					end
				end)
			end
		end
	elseif kind == "Hurt" then
		local id, hitPos = ...
		if cur and cur.a.id == id and hitPos then
			local holder = newPart("Part", { Size = Vector3.new(1, 1, 1), Transparency = 1, Position = hitPos })
			local e = emitter(holder, {
				Color = ColorSequence.new(Color3.fromRGB(110, 20, 16)),
				Speed = NumberRange.new(6, 14),
				SpreadAngle = Vector2.new(60, 60),
				Lifetime = NumberRange.new(0.4, 0.8),
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.6) }),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
				Acceleration = Vector3.new(0, -30, 0),
			})
			e:Emit(14)
			Debris:AddItem(holder, 1.5)
			-- the hide flinches: a dark red flash along the body
			for _, s in ipairs(rig.segs) do
				if s.mesh then
					s.mesh.VertexColor = Vector3.new(1.4, 0.55, 0.5)
				end
			end
			task.delay(0.09, function()
				for _, s in ipairs(rig.segs) do
					if s.mesh then
						s.mesh.VertexColor = Vector3.new(1, 1, 1)
					end
				end
			end)
		end
	elseif kind == "Stop" then
		cur = nil
		showRig(false)
	end
end

---------------------------------------------------------------- init

function WormFX.init(ctx)
	C = ctx
	UI = ctx.UI
	Config = ctx.Config
	WormPath = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WormPath"))
	folder = Instance.new("Folder")
	folder.Name = "WormFX"
	folder.Parent = Workspace

	-- make sure the generated meshes load; if not, the worm is built from plain shapes instead
	local probe = Instance.new("SpecialMesh")
	probe.MeshType = Enum.MeshType.FileMesh
	probe.MeshId = Config.WormArt.Segment.Mesh
	pcall(function()
		ContentProvider:PreloadAsync({ probe }, function(_, status)
			if status ~= Enum.AssetFetchStatus.Success then
				meshOk = false
			end
		end)
	end)
	rig = buildRig()
	ridge = buildRidge()
	vortex = buildVortex()
	buildHud()

	C.Remotes.get("Worm").OnClientEvent:Connect(onRemote)
	RunService:BindToRenderStep("GobiWorm", Enum.RenderPriority.Camera.Value + 3, function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[WormFX] " .. tostring(err))
		end
		-- the ground shakes under you
		if shakeAmt > 0.02 and not swallowed then
			local s = shakeAmt * 0.012
			camera.CFrame = camera.CFrame * CFrame.Angles((math.random() - 0.5) * s, (math.random() - 0.5) * s, (math.random() - 0.5) * s * 0.6)
		end
	end)
	ctx.WormFX = WormFX
end

-- for screenshots and tests: is the worm out right now?
function WormFX.visible()
	return cur ~= nil
end

return WormFX
