-- The death worm's motion as pure maths, shared by the server and every client.
--
-- The server decides WHAT the worm does and when: an "action" (erupt out of the sand here, arc over
-- and dive there; or breach like a whale and slide back under). Every client runs the same functions
-- with the same numbers and the same server clock, so the body is drawn at full frame rate in the
-- same place on every screen, and the server knows where the jaws are for hits and grabs.
--
-- Actions (plain tables, sent over a RemoteEvent):
--   Erupt:  at (ground point), dir (flat unit), height, rise, hold, fall, arc, under,
--           grab (hold lasts until the server says it ends), roar (mouth wide while it holds),
--           holdEnd (seconds after t0 the hold really ended; nil while it is still holding)
--   Breach: from (ground point), dir, len, height, dur, under
local WormPath = {}

WormPath.SEGMENTS = 17 -- body pieces behind the head (the tail is one more)
WormPath.SPACING = 4.3 -- studs of path between neighbouring pieces
WormPath.HEAD_GAP = 5.2 -- head centre to the first body piece
WormPath.BODY_LEN = WormPath.HEAD_GAP + WormPath.SEGMENTS * WormPath.SPACING + 9
WormPath.DEPTH = 16 -- how deep it waits before it erupts
WormPath.GRAB_HOLD = 1e6 -- "until told otherwise"

local UP = Vector3.new(0, 1, 0)

local function clamp01(k)
	if k < 0 then
		return 0
	elseif k > 1 then
		return 1
	end
	return k
end

local function smooth(k)
	k = clamp01(k)
	return k * k * (3 - 2 * k)
end
WormPath.smooth = smooth

local function easeOut(k, p)
	k = clamp01(k)
	return 1 - (1 - k) ^ (p or 2)
end

local function bez(p0, p1, p2, p3, t)
	local u = 1 - t
	return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
end

-- Body thickness: full behind the head, a little fuller in the first third, tapering to the tail.
-- i = 0 is the head, i = SEGMENTS the last piece before the tail.
function WormPath.radius(i)
	local k = i / WormPath.SEGMENTS
	return 4.5 + 0.5 * math.sin(clamp01(k * 2.2) * math.pi) - 2.3 * k ^ 1.7
end

---------------------------------------------------------------- erupt

-- End of the hold, as far as this machine knows
function WormPath.holdEnd(a)
	if a.holdEnd then
		return a.holdEnd
	end
	if a.grab then
		return WormPath.GRAB_HOLD
	end
	return a.rise + (a.hold or 0.3)
end

function WormPath.apex(a)
	return a.at + UP * a.height
end

function WormPath.diveAt(a)
	return a.at + a.dir * a.arc
end

local function eruptHead(a, t)
	local start = a.at - UP * WormPath.DEPTH
	local apex = a.at + UP * a.height
	if t <= 0 then
		return start
	end
	if t < a.rise then
		return start:Lerp(apex, easeOut(t / a.rise, 2.3))
	end
	local he = WormPath.holdEnd(a)
	if t < he then
		return apex
	end
	local dive = a.at + a.dir * a.arc
	local dEnd = dive - UP * (WormPath.DEPTH - 2)
	if t < he + a.fall then
		local u = ((t - he) / a.fall) ^ 1.25
		return bez(apex, apex + a.dir * (a.arc * 0.42) + UP * 6, dive + UP * (a.height * 0.55), dEnd, u)
	end
	local after = t - he - a.fall
	return dEnd + a.dir * (a.under * after) - UP * math.min(5, after * 5)
end

---------------------------------------------------------------- breach

local function breachPoints(a)
	local d = a.dir
	return a.from - UP * 12,
		a.from + d * (a.len * 0.28) + UP * (a.height * 1.35),
		a.from + d * (a.len * 0.72) + UP * (a.height * 1.35),
		a.from + d * a.len - UP * 12
end

local function breachHead(a, t)
	local p0, p1, p2, p3 = breachPoints(a)
	if t <= 0 then
		return p0
	end
	if t < a.dur then
		return bez(p0, p1, p2, p3, t / a.dur)
	end
	return p3 + a.dir * (a.under * (t - a.dur))
end

---------------------------------------------------------------- shared entry points

function WormPath.headAt(a, t)
	if a.kind == "Breach" then
		return breachHead(a, t)
	end
	return eruptHead(a, t)
end

-- Where the body lies before the action starts (from the far end toward the head's start),
-- so the first frames already have a whole worm waiting under the sand.
function WormPath.preTrail(a)
	local pts = {}
	local start, back
	if a.kind == "Breach" then
		start = breachHead(a, 0)
		back = -a.dir
	else
		start = eruptHead(a, 0)
		back = -UP
	end
	local n = math.ceil(WormPath.BODY_LEN + 12)
	for s = n, 1, -2 do
		table.insert(pts, start + back * s)
	end
	table.insert(pts, start)
	return pts
end

-- How long until the whole worm is back under the sand
function WormPath.duration(a)
	if a.kind == "Breach" then
		return a.dur + (WormPath.BODY_LEN + 14) / math.max(a.under, 1)
	end
	local he = WormPath.holdEnd(a)
	if he >= WormPath.GRAB_HOLD then
		return WormPath.GRAB_HOLD
	end
	return he + a.fall + (WormPath.BODY_LEN + 14) / math.max(a.under, 1)
end

-- 0 = jaws shut, 1 = petals fully peeled back
function WormPath.mouth(a, t)
	if a.kind == "Breach" then
		return 0.08
	end
	if t < a.rise then
		local k = t / a.rise
		if k < 0.55 then
			return 0.15 + 0.85 * smooth(k / 0.55)
		elseif k < 0.86 or a.roar then
			return 1
		end
		return 1 - smooth((k - 0.86) / 0.14) * 0.96
	end
	local he = WormPath.holdEnd(a)
	if t < he then
		if a.roar then
			return 0.92 + 0.08 * math.sin(t * 31)
		end
		if a.grab then
			return 0.05 + 0.04 * math.abs(math.sin(t * 7))
		end
		return 0.12
	end
	local since = t - he
	if a.outcome == "spit" and since < 0.7 then
		return math.sin(math.min(since / 0.7, 1) * math.pi) * 1
	end
	if since < a.fall then
		return 0.3 * (1 - smooth(since / a.fall))
	end
	return 0
end

-- Thrash while it holds something in its jaws, sway while it roars: 0..1
function WormPath.holdEnvelope(a, t)
	if a.kind ~= "Erupt" then
		return 0
	end
	local he = WormPath.holdEnd(a)
	if t < a.rise or t > he then
		return 0
	end
	local inK = smooth((t - a.rise) / 0.3)
	local outK = 1
	if he < WormPath.GRAB_HOLD then
		outK = smooth((he - t) / 0.3)
	end
	return math.min(inK, outK)
end

-- The head's own facing while it is not simply following its path (rising, holding, roaring).
-- Returns a unit vector or nil (nil = face along the path).
function WormPath.facing(a, t)
	if a.kind ~= "Erupt" then
		return nil
	end
	local he = WormPath.holdEnd(a)
	if t < a.rise * 0.85 then
		return UP
	end
	if t < he + 0.25 then
		local fwd = a.dir
		local right = Vector3.new(-fwd.Z, 0, fwd.X)
		local env = WormPath.holdEnvelope(a, t)
		local look
		if a.roar then
			-- rears back, then sweeps its blind head across the dunes
			local sweep = math.sin((t - a.rise) * 1.1) * 0.9
			look = (UP * 1.1 + fwd * 0.55 + right * sweep * 0.6)
		elseif a.grab then
			-- bent over its catch, shaking it
			look = (UP * 0.55 + fwd * 0.9 + right * math.sin(t * 6.3) * 0.45 * env)
		else
			look = (UP * 0.8 + fwd * 0.7)
		end
		local blend = smooth((t - a.rise * 0.85) / (a.rise * 0.15 + 0.2))
		return UP:Lerp(look.Unit, blend).Unit
	end
	return nil
end

-- Side-to-side thrash applied to the head and the pieces just behind it while it holds
function WormPath.sway(a, t, i)
	local env = WormPath.holdEnvelope(a, t)
	if env <= 0 then
		return Vector3.new(0, 0, 0)
	end
	local w = math.max(0, 1 - i / 7) * env
	if w <= 0 then
		return Vector3.new(0, 0, 0)
	end
	local fwd = a.dir
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local tt = t - i * 0.085
	local amp = a.grab and 1.9 or (a.roar and 1.1 or 0.6)
	return (right * math.sin(tt * 5.3) * amp + fwd * math.sin(tt * 3.6 + 1.1) * amp * 0.6 + UP * math.sin(tt * 7.9) * 0.35) * w
end

return WormPath
