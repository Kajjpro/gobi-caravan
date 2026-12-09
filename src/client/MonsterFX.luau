-- Monster animation, on every client. The server only publishes where a monster is and what it is
-- doing (attributes); this module smooths the motion and plays every animation procedurally:
--   idle breathing, walk / run gaits, attack lunges and slams, wind-ups, hit flinch + white flash,
--   stun wobble, rising from the ground, collapsing and fading on death.
-- It also draws the small health bars and the world-space effects (telegraph rings, shockwaves).
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local MonsterFX = {}

local C, UI
local player = Players.LocalPlayer
local actors = {} -- [model] = state

-- per-kind gait settings
local PROFILE = {
	Stalker = { stride = 1.05, bobWalk = 0.1, bobRun = 0.3, pitchRun = -0.05, rollRun = 0.05, lunge = 2.4, bar = 3.2 },
	Brute = { stride = 0.62, bobWalk = 0.3, bobRun = 0.45, pitchRun = -0.05, rollRun = 0.1, lunge = 2.0, bar = 7 },
	Screecher = { stride = 0.5, bobWalk = 0.5, bobRun = 0.7, pitchRun = -0.22, rollRun = 0.1, lunge = 1.5, bar = 3.2 },
	Ravager = { stride = 0.95, bobWalk = 0.14, bobRun = 0.4, pitchRun = -0.1, rollRun = 0.06, lunge = 2.6, bar = 3.6 },
	Mangas = { stride = 0.42, bobWalk = 0.4, bobRun = 0.7, pitchRun = -0.04, rollRun = 0.06, lunge = 4, bar = 12 },
}

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

---------------------------------------------------------------- effects

local fxFolder

local function fxPart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = fxFolder
	return p
end

-- expanding flat ring on the ground
function MonsterFX.ring(pos, radius, color, duration, thickness)
	local ring = fxPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness or 0.5, 2, 2),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Material = Enum.Material.Neon,
		Color = color or Color3.fromRGB(255, 120, 60),
		Transparency = 0.25,
	})
	local d = radius * 2
	TweenService:Create(ring, TweenInfo.new(duration or 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thickness or 0.5, d, d),
		Transparency = 1,
	}):Play()
	task.delay((duration or 0.6) + 0.1, function()
		ring:Destroy()
	end)
end

-- puff of dust / sand
function MonsterFX.dust(pos, amount, size, color)
	local p = fxPart({ Size = Vector3.new(1, 1, 1), Transparency = 1, CFrame = CFrame.new(pos) })
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.7, 1.4)
	e.Speed = NumberRange.new(6, 16)
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Top
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size or 3), NumberSequenceKeypoint.new(1, (size or 3) * 2.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(color or Color3.fromRGB(200, 170, 120))
	e.Drag = 3
	e.Parent = p
	e:Emit(amount or 14)
	task.delay(2, function()
		p:Destroy()
	end)
end

-- a warning marker on the ground (circle) that fills up until the attack lands
function MonsterFX.telegraph(pos, radius, duration, color)
	local base = fxPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Material = Enum.Material.Neon,
		Color = color or Color3.fromRGB(255, 60, 40),
		Transparency = 0.8,
	})
	local fill = fxPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.25, 1, 1),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Material = Enum.Material.Neon,
		Color = color or Color3.fromRGB(255, 60, 40),
		Transparency = 0.55,
	})
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = Vector3.new(0.25, radius * 2, radius * 2) }):Play()
	task.delay(duration, function()
		TweenService:Create(base, TweenInfo.new(0.25), { Transparency = 1 }):Play()
		TweenService:Create(fill, TweenInfo.new(0.25), { Transparency = 1 }):Play()
		task.delay(0.3, function()
			base:Destroy()
			fill:Destroy()
		end)
	end)
end

---------------------------------------------------------------- health bars

local function makeBar(a)
	local height = a.model:GetAttribute("Height") or 4
	local prof = PROFILE[a.kind] or PROFILE.Stalker
	local bb = Instance.new("BillboardGui")
	bb.Name = "HealthBar"
	bb.Adornee = a.body
	bb.Size = UDim2.new(0, 110 * math.clamp(prof.bar / 4, 0.8, 2.2), 0, 22)
	bb.StudsOffsetWorldSpace = Vector3.new(0, height * 0.62 + 1.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 140
	bb.ResetOnSpawn = false
	bb.Enabled = false
	local name = UI.make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 12),
		Font = UI.FontLabel,
		TextSize = 12,
		Text = string.upper(a.model:GetAttribute("Name") or a.kind),
		TextColor3 = UI.Colors.Text,
		Parent = bb,
	})
	UI.textShadow(name, 0.3)
	local back = UI.make("Frame", {
		Position = UDim2.new(0, 0, 0, 14),
		Size = UDim2.new(1, 0, 0, 7),
		BackgroundColor3 = Color3.fromRGB(10, 8, 10),
		BackgroundTransparency = 0.25,
		Parent = bb,
	}, { UI.corner(3), UI.stroke(Color3.new(0, 0, 0), 1, 0.2) })
	local fill = UI.make("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = UI.Colors.Danger,
		Parent = back,
	}, { UI.corner(3) })
	bb.Parent = a.body
	a.bar = { gui = bb, fill = fill }
end

---------------------------------------------------------------- registering

---------------------------------------------------------------- jointed rigs
-- Each monster mesh was split into limbs in Studio (ReplicatedStorage.MonsterRigs: head, body/torso,
-- legs, arms, wings, tail; each part carries its offset "Rel" from the whole mesh's centre). When a
-- rig exists the single mesh is hidden on this client and the rig is drawn instead, with every
-- limb turning on its own joint: legs step, arms swing and slam, heads look and lunge, tails sway,
-- wings flap. The whole-body motion above (gait bob, lean, knockback, hit-stop) still drives the rig.

local RIGS = game:GetService("ReplicatedStorage"):FindFirstChild("MonsterRigs")

local function jointKind(name)
	if name == "front legs" or name == "hind legs" or name == "left leg" or name == "right leg" then
		return "leg"
	elseif name == "left arm" or name == "right arm" then
		return "arm"
	elseif name == "left wing" or name == "right wing" then
		return "wing"
	elseif name == "head" then
		return "head"
	elseif name == "tail" then
		return "tail"
	end
	return "root"
end

local function buildRig(a)
	local template = RIGS and RIGS:FindFirstChild(a.kind)
	if not template then
		return
	end
	local scale = a.baseSize.Y / (template:GetAttribute("Height") or a.baseSize.Y)
	local rig = Instance.new("Model")
	rig.Name = "Rig"
	local joints = {}
	for _, src in ipairs(template:GetChildren()) do
		if src:IsA("BasePart") then
			local p = src:Clone()
			p.Size = src.Size * scale
			local rel = src:GetAttribute("Rel")
			rel = rel - rel.Position + rel.Position * scale
			local kind = jointKind(src.Name)
			local sz = p.Size
			-- where each limb turns: hips and shoulders at the top, the neck behind the head, the
			-- root of the tail, the inner edge of each wing
			local pivot
			if kind == "leg" or kind == "arm" then
				pivot = CFrame.new(rel.X, rel.Y + sz.Y * 0.42, rel.Z)
			elseif kind == "head" then
				pivot = CFrame.new(rel.X, rel.Y - sz.Y * 0.25, rel.Z + sz.Z * 0.35)
			elseif kind == "tail" then
				pivot = CFrame.new(rel.X, rel.Y + sz.Y * 0.2, rel.Z - sz.Z * 0.45)
			elseif kind == "wing" then
				pivot = CFrame.new(rel.X - math.sign(rel.X) * sz.X * 0.45, rel.Y, rel.Z)
			else
				pivot = CFrame.new(rel.Position)
			end
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Parent = rig
			table.insert(joints, {
				part = p,
				kind = kind,
				name = src.Name,
				side = (src.Name == "front legs" or rel.X > 0.05) and 1 or -1,
				pivot = pivot,
				fromPivot = pivot:Inverse() * rel,
				ang = Vector3.zero,
			})
		end
	end
	rig.Parent = a.model
	a.rig = rig
	a.joints = joints
	a.body.LocalTransparencyModifier = 1 -- hide the one-piece mesh here; the rig is drawn instead
	if a.flash then
		a.flash.Adornee = rig
	end
end

-- Target angles (pitch X, yaw Y, roll Z) for one limb this frame.
local function limbTarget(a, j, anim, t, evAge)
	local moving = anim == "Walk" or anim == "Run" or anim == "Charge"
	local run = anim == "Run" or anim == "Charge"
	local ph = a.phase
	local biped = a.kind == "Brute" or a.kind == "Mangas"
	local striking = a.evName == "Attack" or a.evName == "Slam"
	if anim == "Dead" then
		if j.kind == "leg" then
			return Vector3.new(j.side * 0.6, 0, 0)
		elseif j.kind == "head" then
			return Vector3.new(0.5, 0, 0.3)
		elseif j.kind == "wing" then
			return Vector3.new(0, 0, j.side * -0.4)
		end
		return Vector3.zero
	end
	if j.kind == "leg" then
		if moving then
			local amp = run and 0.75 or 0.42
			if biped then
				amp = run and 0.5 or 0.32
			end
			-- left and right (or front and hind) move in opposite phase
			return Vector3.new(math.sin(ph * 2 + (j.side > 0 and 0 or math.pi)) * amp, 0, 0)
		elseif anim == "Windup" and not biped then
			return Vector3.new(j.side * 0.25, 0, 0) -- crouch, ready to spring
		elseif anim == "Stunned" then
			return Vector3.new(math.sin(t * 9 + j.side) * 0.08, 0, j.side * 0.12)
		end
		return Vector3.zero
	elseif j.kind == "arm" then
		if anim == "Windup" then
			return Vector3.new(-2.3, 0, j.side * 0.25) -- both fists raised over the head
		elseif striking and evAge < 0.45 then
			return Vector3.new(0.9, 0, j.side * 0.1) -- brought down
		elseif anim == "Scream" then
			return Vector3.new(-0.6, 0, j.side * 0.9) -- thrown wide
		elseif moving then
			return Vector3.new(-math.sin(ph * 2 + (j.side > 0 and 0 or math.pi)) * (run and 0.55 or 0.35), 0, j.side * 0.06)
		elseif anim == "Stunned" then
			return Vector3.new(0.5, 0, j.side * 0.2)
		end
		return Vector3.new(math.sin(t * 1.8) * 0.04, 0, j.side * (0.04 + math.sin(t * 1.8) * 0.02))
	elseif j.kind == "head" then
		if anim == "Windup" then
			return Vector3.new(-0.35, 0, 0) -- head pulled back
		elseif striking and evAge < 0.35 then
			return Vector3.new(0.45, 0, 0) -- snap forward
		elseif anim == "Scream" then
			return Vector3.new(-0.55, math.sin(t * 20) * 0.05, 0)
		elseif anim == "Stunned" then
			return Vector3.new(0.4, math.sin(t * 3) * 0.3, math.sin(t * 2) * 0.15)
		elseif moving then
			return Vector3.new(math.sin(ph * 4) * 0.06, 0, 0)
		end
		-- idle: look around now and then
		return Vector3.new(math.sin(t * 0.5) * 0.08, math.sin(t * 0.31) * 0.45 + math.sin(t * 0.13) * 0.2, 0)
	elseif j.kind == "tail" then
		local speed = moving and (run and 9 or 5) or 2
		local amp = moving and 0.35 or 0.2
		return Vector3.new(moving and -0.2 or 0.1, math.sin(t * speed) * amp, 0)
	elseif j.kind == "wing" then
		-- always aloft: a slow beat when gliding, fast when screaming or diving
		local rate = anim == "Scream" and 16 or (moving and 9 or 6)
		local amp = anim == "Scream" and 0.9 or 0.6
		return Vector3.new(0, 0, j.side * math.sin(t * rate) * amp)
	end
	return Vector3.zero
end

local function poseRig(a, final, anim, now, dt, evAge)
	if not a.rig then
		return
	end
	local t = now + a.phase * 0.1
	local k = 1 - math.exp(-dt * 14)
	local fade = a.body.Transparency
	for _, j in ipairs(a.joints) do
		local target = limbTarget(a, j, anim, t, evAge)
		j.ang = j.ang + (target - j.ang) * k
		j.part.CFrame = final * j.pivot * CFrame.Angles(j.ang.X, j.ang.Y, j.ang.Z) * j.fromPivot
		j.part.Transparency = fade
	end
end

local function register(model)
	if actors[model] then
		return
	end
	local root = model:WaitForChild("Root", 5)
	local body = model:WaitForChild("Body", 5)
	if not root or not body then
		return
	end
	local a = {
		model = model,
		root = root,
		body = body,
		kind = model:GetAttribute("Type") or "Stalker",
		baseSize = body.Size,
		baseY = body:GetAttribute("BaseY") or body.Size.Y / 2,
		cur = nil,
		phase = math.random() * 6,
		speed = 0,
		lastEv = model:GetAttribute("EvId"),
		evName = nil,
		evT = -10,
		lastHealth = model:GetAttribute("Health"),
		hitT = -10,
		lastDamaged = -10,
		born = os.clock(),
		deadT = nil,
		stepAt = 0,
	}
	local hl = Instance.new("Highlight")
	hl.Name = "HitFlash"
	hl.Adornee = body
	hl.FillColor = Color3.new(1, 1, 1)
	hl.OutlineTransparency = 1
	hl.FillTransparency = 1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = body
	a.flash = hl
	makeBar(a)
	pcall(buildRig, a)
	actors[model] = a
	-- rising dust when it appears
	local pose = model:GetAttribute("Pose")
	if typeof(pose) == "CFrame" then
		MonsterFX.dust(pose.Position, 16, 3.5)
	end
end

---------------------------------------------------------------- per frame

local function nearCamera(pos, dist)
	local cam = Workspace.CurrentCamera
	return cam and (cam.CFrame.Position - pos).Magnitude < dist
end

local function stompShake(a, pos, strength)
	if C.shakeCamera and nearCamera(pos, 60) then
		local d = (Workspace.CurrentCamera.CFrame.Position - pos).Magnitude
		C.shakeCamera(strength * (1 - d / 60), 0.25)
	end
end

local function animate(a, dt, now)
	local model, body, root = a.model, a.body, a.root
	if not model.Parent then
		return
	end
	-- taken by the death worm: gone into its jaws, nothing left to draw
	if model:GetAttribute("Eaten") then
		if not a.eatenHidden then
			a.eatenHidden = true
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 1
				elseif d:IsA("BillboardGui") then
					d.Enabled = false
				end
			end
			if a.bar then
				a.bar.gui.Enabled = false
			end
		end
		return
	end
	local pose = model:GetAttribute("Pose")
	if typeof(pose) ~= "CFrame" then
		return
	end
	local prof = PROFILE[a.kind] or PROFILE.Stalker
	local kindDef = C.Config.Monsters[a.kind]
	local height = (kindDef and kindDef.Height) or 4

	-- Motion. The server sends a pose ~10 times a second. Instead of sliding toward each one (which
	-- reads as robotic), the client estimates the velocity between updates, predicts slightly ahead,
	-- and follows with a critically damped spring for position and another for heading. The body
	-- then carries real momentum: it leans into turns, tips forward when it speeds up, and rocks
	-- back when it brakes.
	local anim = model:GetAttribute("Anim") or "Idle"
	if pose ~= a.lastPose then
		if a.lastPose and a.lastPoseT then
			local gap = now - a.lastPoseT
			if gap > 0.02 then
				local v = (pose.Position - a.lastPose.Position) / gap
				v = Vector3.new(v.X, 0, v.Z)
				if v.Magnitude > 70 then
					v = Vector3.zero
				end
				a.netVel = a.netVel and a.netVel:Lerp(v, 0.6) or v
			end
		end
		a.lastPose, a.lastPoseT = pose, now
	end
	local moving = anim == "Walk" or anim == "Run" or anim == "Charge"
	local lead = moving and math.min(now - (a.lastPoseT or now), 0.16) or 0
	local goal = pose.Position + (moving and (a.netVel or Vector3.zero) or Vector3.zero) * lead
	if not a.pos or (a.pos - goal).Magnitude > 40 then
		a.pos, a.pv = goal, Vector3.zero
	end
	local poseYaw = math.atan2(-pose.LookVector.X, -pose.LookVector.Z)
	if not a.yawA then
		a.yawA, a.yawV = poseYaw, 0
	end
	local w = (a.kind == "Brute" or a.kind == "Mangas") and 9 or 14
	local wy = (a.kind == "Brute" or a.kind == "Mangas") and 6 or 10
	local left = dt
	while left > 0 do
		local h = math.min(left, 1 / 60)
		left = left - h
		local x = a.pos - goal
		a.pv = a.pv + (-w * w * x - 2 * w * a.pv) * h
		a.pos = a.pos + a.pv * h
		local dy = (poseYaw - a.yawA + math.pi) % (2 * math.pi) - math.pi
		a.yawV = a.yawV + (wy * wy * dy - 2 * wy * a.yawV) * h
		a.yawA = a.yawA + a.yawV * h
	end
	local flatV = Vector3.new(a.pv.X, 0, a.pv.Z)
	local dispSpeed = flatV.Magnitude
	local accel = (dispSpeed - (a.lastDispSpeed or dispSpeed)) / math.max(dt, 1 / 240)
	a.lastDispSpeed = dispSpeed
	a.accelS = (a.accelS or 0) + (accel - (a.accelS or 0)) * (1 - math.exp(-dt * 6))
	local base = CFrame.new(a.pos) * CFrame.Angles(0, a.yawA, 0)
	a.cur = base
	local speed = math.max(dispSpeed, (model:GetAttribute("Speed") or 0) * 0.25)
	a.speed = a.speed + (speed - a.speed) * (1 - math.exp(-dt * 8))

	-- one-shot events
	local evId = model:GetAttribute("EvId")
	if evId ~= a.lastEv then
		a.lastEv = evId
		a.evName = model:GetAttribute("EvName")
		a.evT = now
		if a.evName == "Hit" then
			a.hitT = now
		elseif a.evName == "Slam" or (a.evName == "Attack" and (a.kind == "Brute" or a.kind == "Mangas")) then
			task.delay(a.kind == "Mangas" and 0.28 or 0.22, function()
				if model.Parent then
					local p = a.cur.Position + a.cur.LookVector * (height * 0.45)
					MonsterFX.ring(Vector3.new(p.X, a.cur.Position.Y, p.Z), height * 0.55, Color3.fromRGB(255, 190, 120), 0.45, 0.3)
					MonsterFX.dust(Vector3.new(p.X, a.cur.Position.Y + 0.5, p.Z), 10, 3)
					stompShake(a, p, 0.7)
				end
			end)
		elseif a.evName == "Charge" then
			MonsterFX.dust(a.cur.Position, 10, 3)
		end
	end

	-- health drop -> show the bar, flash
	local health = model:GetAttribute("Health") or 0
	local maxHealth = model:GetAttribute("MaxHealth") or 1
	if a.lastHealth and health < a.lastHealth then
		a.lastDamaged = now
		a.hitT = now
	end
	a.lastHealth = health
	if a.bar then
		local show = health > 0 and health < maxHealth and now - a.lastDamaged < 6 and not model:GetAttribute("Boss")
		a.bar.gui.Enabled = show
		if show then
			a.bar.fill.Size = UDim2.new(math.clamp(health / maxHealth, 0, 1), 0, 1, 0)
		end
	end
	local sinceHit = now - a.hitT
	a.flash.FillTransparency = sinceHit < 0.16 and (0.35 + sinceHit * 4) or 1

	-- composite pose (all in the monster's local frame; front = -Z, pitch up = positive about X)
	local bob, pitch, roll, yaw, forward, lift, sx = 0, 0, 0, 0, 0, 0, 1
	local sy, sz = 1, 1
	local t = now + a.phase
	a.sway = 0

	if anim == "Walk" or anim == "Run" then
		local run = anim == "Run"
		a.phase = a.phase + dt * a.speed * prof.stride
		local ph = a.phase
		if a.kind == "Screecher" then
			local flap = math.sin(now * 9)
			bob = 0.45 * math.sin(now * 2.6) + 0.15 * flap
			sx = 1 + 0.12 * flap
			pitch = run and -0.3 or -0.14
			roll = math.sin(now * 1.7) * 0.08
		else
			local amp = run and prof.bobRun or prof.bobWalk
			local s1 = math.sin(ph)
			-- sin^2 instead of |sin|: the body settles softly into each step instead of bouncing off a corner
			bob = s1 * s1 * amp
			local biped = a.kind == "Brute" or a.kind == "Mangas"
			if biped then
				-- weight moves from foot to foot: sway sideways, hips twist, chest counter-rolls
				roll = s1 * (run and prof.rollRun * 1.4 or prof.rollRun)
				yaw = math.sin(ph + 0.6) * 0.06
				a.sway = s1 * 0.22 * (height / 11)
				pitch = (run and prof.pitchRun or 0) + math.sin(ph * 2 + 0.8) * 0.03
			else
				-- four legs: the spine rocks front to back, the head leads
				pitch = (run and prof.pitchRun or 0) + math.sin(ph * 2) * (run and 0.09 or 0.045)
				roll = s1 * (run and prof.rollRun or prof.rollRun * 0.5)
				yaw = math.sin(ph) * 0.025
				a.sway = 0
			end
			-- heavy steps: shake the ground and play a stomp
			if (a.kind == "Brute" or a.kind == "Mangas") and math.sin(ph) * (a.lastSin or 0) < 0 and a.lastSin ~= nil and a.speed > 1 then
				stompShake(a, base.Position, a.kind == "Mangas" and 0.5 or 0.28)
			end
			a.lastSin = math.sin(ph)
		end
	elseif anim == "Windup" then
		local k = ease((now - (a.windStart or now)) / 0.9)
		if a.lastAnim ~= "Windup" then
			a.windStart = now
		end
		if a.kind == "Brute" or a.kind == "Mangas" then
			pitch = 0.22 * k
			lift = 0.9 * k * (height / 11)
			forward = 0.3 * k
		elseif a.kind == "Ravager" then
			-- pawing the ground
			pitch = 0.1 - 0.12 * k
			bob = math.abs(math.sin(now * 14)) * 0.35
			forward = 0.5 * k
			if math.random() < dt * 8 then
				MonsterFX.dust(base.Position + base.LookVector * 2, 2, 1.8)
			end
		else
			pitch = 0.2
			bob = math.sin(now * 20) * 0.1
		end
	elseif anim == "Scream" then
		if a.lastAnim ~= "Scream" then
			a.windStart = now
		end
		local k = ease((now - a.windStart) / 1.3)
		lift = 1.6 * k
		pitch = 0.35 * k
		sx = 1 + 0.25 * k
		sy = 1 + 0.06 * math.sin(now * 40) * k
	elseif anim == "Stunned" then
		if a.lastAnim ~= "Stunned" then
			a.windStart = now
		end
		local k = math.exp(-(now - a.windStart) * 0.5)
		roll = math.sin(now * 7) * 0.14 * k
		pitch = -0.2 * k
		lift = -0.2
	else
		-- idle: breathing, a slow weight shift, and now and then a look around
		bob = math.sin(t * 1.8) * 0.05
		sy = 1 + math.sin(t * 1.8) * 0.014
		roll = math.sin(t * 0.9) * 0.02
		yaw = math.sin(t * 0.37) * 0.14 + math.sin(t * 0.13 + 1) * 0.09
		pitch = math.sin(t * 0.61) * 0.03
		a.sway = 0
		if a.kind == "Screecher" then
			bob = math.sin(now * 2.6) * 0.45
			sx = 1 + 0.1 * math.sin(now * 7)
		end
	end
	a.lastAnim = anim

	-- one-shot overlays
	local evAge = now - a.evT
	if a.evName == "Attack" and evAge < 0.4 then
		local k = evAge / 0.4
		local w = math.sin(k * math.pi)
		if a.kind == "Brute" or a.kind == "Mangas" then
			-- raise on the way in, slam down hard
			pitch = pitch + (k < 0.45 and 0.25 * k / 0.45 or 0.25 - 0.55 * (k - 0.45) / 0.55) * 1.0
			lift = lift + (k < 0.45 and 1.2 * k / 0.45 or 1.2 * (1 - (k - 0.45) / 0.55))
			forward = forward + w * prof.lunge * 0.6
		else
			forward = forward + w * prof.lunge
			pitch = pitch - w * 0.22
		end
	elseif a.evName == "Roar" and evAge < 0.9 then
		local k = math.sin(ease(evAge / 0.9) * math.pi)
		pitch = pitch + 0.3 * k
		sx = sx * (1 + 0.18 * k)
		sy = sy * (1 + 0.08 * k)
	elseif a.evName == "Slam" and evAge < 0.7 then
		local k = evAge / 0.7
		pitch = pitch - 0.3 * math.sin(k * math.pi)
		forward = forward + 1.0 * math.sin(k * math.pi)
	end
	if sinceHit < 0.3 then
		local k = 1 - sinceHit / 0.3
		forward = forward - 0.7 * k * (height / 6)
		roll = roll + math.sin(sinceHit * 60) * 0.09 * k
		pitch = pitch + 0.1 * k
	end

	-- appearing: rise from the ground
	local sinceBirth = now - a.born
	if sinceBirth < 0.9 then
		lift = lift - (1 - ease(sinceBirth / 0.9)) * height * 0.9
	end

	-- death: fall over, sink, fade
	if anim == "Dead" then
		a.deadT = a.deadT or now
		local k = now - a.deadT
		local fall = ease(k / 1.1)
		if a.kind == "Mangas" then
			-- the boss kneels, then crumbles
			pitch = -0.5 * fall
			lift = lift - height * 0.18 * fall
			forward = forward + 1.5 * fall
			roll = roll + math.sin(now * 30) * 0.03 * (1 - fall)
		else
			roll = roll + (math.pi / 2) * 0.95 * fall * (a.kind == "Screecher" and 1.6 or 1) * (model.Name:byte(-1) % 2 == 0 and 1 or -1)
			lift = lift - height * 0.12 * fall
		end
		local fade = math.clamp((k - 1.8) / 1.8, 0, 1)
		body.Transparency = fade
		if a.bar then
			a.bar.gui.Enabled = false
		end
		if k > 1.0 and not a.dusted then
			a.dusted = true
			MonsterFX.dust(base.Position + Vector3.new(0, 0.5, 0), a.kind == "Mangas" and 40 or 14, a.kind == "Mangas" and 8 or 3.5)
			stompShake(a, base.Position, a.kind == "Mangas" and 1.2 or 0.35)
		end
	end

	-- momentum: bank into turns, tip forward when speeding up, rock back when braking
	if anim ~= "Dead" then
		local heavy = (a.kind == "Brute" or a.kind == "Mangas") and 0.5 or 1
		roll = roll + math.clamp(-a.yawV * a.speed * 0.012 * heavy, -0.22, 0.22)
		pitch = pitch + math.clamp(-(a.accelS or 0) * 0.008 * heavy, -0.14, 0.12)
	end
	-- apply: size pulse first (breathing, wing flap, roar), then the CFrame
	body.Size = Vector3.new(a.baseSize.X * sx, a.baseSize.Y * sy, a.baseSize.Z * sz)
	local offset = CFrame.new(a.sway or 0, a.baseY * sy + bob + lift, -forward) * CFrame.Angles(pitch, yaw, roll)
	-- knockback: the body is shoved away from the blow and springs back
	if a.knock then
		local k = math.max(0, 1 - (now - a.knockT) / 0.28)
		if k <= 0 then
			a.knock = nil
		else
			base = base + a.knock * (k * k)
			local tilt = base:VectorToObjectSpace(a.knock)
			offset = offset * CFrame.Angles(-tilt.Z * 0.12 * k, 0, tilt.X * 0.12 * k)
		end
	end
	local final = base * offset
	-- hit-stop: for a few frames after a heavy hit the body holds its pose, so the blow lands
	if a.freezeUntil and now < a.freezeUntil and a.frozenCF then
		final = a.frozenCF
	else
		a.frozenCF = final
	end
	body.CFrame = final
	root.CFrame = base
	poseRig(a, final, anim, now, dt, now - a.evT)
end

-- A hit from this player landed: hold the pose for a moment, shove the body, spray debris.
local DEBRIS = {
	Stalker = Color3.fromRGB(226, 214, 190), -- bone chips
	Brute = Color3.fromRGB(150, 128, 104), -- stone
	Screecher = Color3.fromRGB(40, 36, 44), -- black feathers
	Ravager = Color3.fromRGB(96, 92, 98), -- armour flakes
	Mangas = Color3.fromRGB(120, 40, 34),
}

function MonsterFX.impact(model, pos, fromPos, crit, killed)
	local a = actors[model]
	local color = DEBRIS[a and a.kind or ""] or Color3.fromRGB(200, 190, 170)
	if a then
		local heavy = (a.kind == "Brute" or a.kind == "Mangas") and 0.35 or 1
		a.freezeUntil = os.clock() + (killed and 0.12 or (crit and 0.09 or 0.055))
		local push = Vector3.new(pos.X - fromPos.X, 0, pos.Z - fromPos.Z)
		if push.Magnitude > 0.1 then
			a.knock = push.Unit * (crit and 1.1 or 0.6) * heavy
			a.knockT = os.clock()
		end
	end
	-- debris: a short spray of chips flying away from the blow
	local away = Vector3.new(pos.X - fromPos.X, 0, pos.Z - fromPos.Z)
	away = away.Magnitude > 0.1 and away.Unit or Vector3.new(0, 0, 1)
	local n = killed and 14 or (crit and 8 or 4)
	for _ = 1, n do
		local chip = Instance.new("Part")
		chip.Size = Vector3.new(1, 1, 1) * (0.15 + math.random() * (killed and 0.45 or 0.25))
		chip.Color = color
		chip.Material = Enum.Material.SmoothPlastic
		chip.CanCollide = false
		chip.CanQuery = false
		chip.CanTouch = false
		chip.Anchored = true
		chip.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		chip.Parent = Workspace
		local v = away * (6 + math.random() * 10) + Vector3.new((math.random() - 0.5) * 8, 4 + math.random() * 8, (math.random() - 0.5) * 8)
		local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 20
		local t0 = os.clock()
		local life = 0.5 + math.random() * 0.4
		local conn
		conn = RunService.RenderStepped:Connect(function(dt)
			local age = os.clock() - t0
			if age > life or not chip.Parent then
				conn:Disconnect()
				chip:Destroy()
				return
			end
			v = v + Vector3.new(0, -50, 0) * dt
			chip.CFrame = (chip.CFrame + v * dt) * CFrame.Angles(spin.X * dt, spin.Y * dt, spin.Z * dt)
			chip.Transparency = math.max(0, (age / life - 0.6) / 0.4)
		end)
	end
	if killed then
		-- the body bursts into dust and a pale wisp of the spirit rises out of it
		MonsterFX.dust(pos, 22, 5, color)
		MonsterFX.ring(Vector3.new(pos.X, pos.Y - 1.5, pos.Z), 7, Color3.fromRGB(255, 230, 190), 0.5, 0.25)
		local wisp = Instance.new("Part")
		wisp.Shape = Enum.PartType.Ball
		wisp.Size = Vector3.new(1.4, 1.4, 1.4)
		wisp.Material = Enum.Material.Neon
		wisp.Color = Color3.fromRGB(190, 230, 255)
		wisp.Transparency = 0.35
		wisp.Anchored = true
		wisp.CanCollide = false
		wisp.CanQuery = false
		wisp.CanTouch = false
		wisp.CFrame = CFrame.new(pos)
		wisp.Parent = Workspace
		local light = Instance.new("PointLight")
		light.Color = wisp.Color
		light.Range = 10
		light.Brightness = 2
		light.Parent = wisp
		TweenService:Create(wisp, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(pos + Vector3.new(math.random(-2, 2), 9, math.random(-2, 2))), Transparency = 1, Size = Vector3.new(0.3, 0.3, 0.3) }):Play()
		TweenService:Create(light, TweenInfo.new(1.6), { Brightness = 0 }):Play()
		task.delay(1.7, function()
			wisp:Destroy()
		end)
	end
end

local function step(dt)
	local now = os.clock()
	for model, a in pairs(actors) do
		if not model.Parent then
			actors[model] = nil
		else
			local ok, err = pcall(animate, a, dt, now)
			if not ok then
				warn("[MonsterFX] " .. tostring(err))
			end
		end
	end
end

function MonsterFX.init(ctx)
	C = ctx
	UI = ctx.UI
	ctx.MonsterFX = MonsterFX
	fxFolder = Workspace:FindFirstChild("MonsterFX") or Instance.new("Folder")
	fxFolder.Name = "MonsterFX"
	fxFolder.Parent = Workspace

	for _, m in ipairs(CollectionService:GetTagged("Monster")) do
		task.spawn(register, m)
	end
	CollectionService:GetInstanceAddedSignal("Monster"):Connect(function(m)
		task.spawn(register, m)
	end)
	RunService:BindToRenderStep("GobiMonsters", Enum.RenderPriority.Camera.Value - 1, step)

	-- world effects asked for by the server
	C.Remotes.get("Combat").OnClientEvent:Connect(function(kind, a, b, c, d)
		if kind == "Telegraph" then
			MonsterFX.telegraph(a, b, c, d)
		elseif kind == "Ring" then
			MonsterFX.ring(a, b, c, d)
		elseif kind == "Scream" then
			MonsterFX.ring(a, b, Color3.fromRGB(180, 200, 255), 0.9, 0.4)
			MonsterFX.ring(a, b * 0.6, Color3.fromRGB(230, 235, 255), 0.7, 0.3)
		elseif kind == "Dust" then
			MonsterFX.dust(a, b, c)
		end
	end)
end

return MonsterFX
