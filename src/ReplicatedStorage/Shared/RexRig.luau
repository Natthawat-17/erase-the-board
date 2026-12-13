-- DOODLE REX rig + animations (made by Claude from the user's T-rex model). Pure maths, used by BOTH sides:
--   the client poses the 14 mesh parts every frame (BossClient); the server asks the same maths where a weak point,
--   the jaw or the tail is at a given moment (BossServer hit tests). No Motor6D / animation asset needed.
-- Model space (the sculpt): the head points to -Z, the tail to +Z, Y is up, the root sits at the hips on the floor.
-- Joint angles are in DEGREES, in the axes of the parent part: +X on Body/Neck/Head = nose up, -X on Jaw = opens,
-- +X on Tail_* = tip down, +Y = turns the tail toward +X, +X on arms/legs = swing forward.
-- RexRig.pose(name, t) -> pose.  RexRig.solve(pose, rootCFrame, scale) -> { [part]: CFrame } in the world.

local RexRig = {}

-- joint = parent, pivot offset in the parent (c0), pivot offset in the part (c1). Every rotation is identity in the sculpt.
type Joint = { name: string, parent: string, c0: Vector3, c1: Vector3 }
local V = Vector3.new
RexRig.Joints = {
	{ name = "Body", parent = "Root", c0 = V(0, 5.4, 0), c1 = V(0, -0.99, -0.46) },
	{ name = "Neck", parent = "Body", c0 = V(0, -0.19, -1.7), c1 = V(0, -0.72, 0.65) },
	{ name = "Head", parent = "Neck", c0 = V(0, 1.28, -0.67), c1 = V(0, -0.87, 1.56) },
	{ name = "Jaw", parent = "Head", c0 = V(0, -2.17, 1.56), c1 = V(0, 0.56, 1.91) },
	{ name = "WeakPoint", parent = "Head", c0 = V(0, -0.69, 1.6), c1 = V(0, 0, 0) },
	{ name = "LeftArm", parent = "Body", c0 = V(1.8, -0.54, -1.33), c1 = V(-0.33, 0.92, 0.73) },
	{ name = "RightArm", parent = "Body", c0 = V(-1.8, -0.54, -1.33), c1 = V(0.33, 0.92, 0.73) },
	{ name = "LeftLeg", parent = "Body", c0 = V(1.58, -1.49, 0.53), c1 = V(-0.32, 1.98, 0.51) },
	{ name = "RightLeg", parent = "Body", c0 = V(-1.58, -1.49, 0.53), c1 = V(0.32, 1.98, 0.51) },
	{ name = "Tail_01", parent = "Body", c0 = V(0, -1.15, 1.95), c1 = V(0, -0.74, -1.63) },
	{ name = "Tail_02", parent = "Tail_01", c0 = V(0, -0.83, 1.28), c1 = V(0, -0.61, -1.11) },
	{ name = "Tail_03", parent = "Tail_02", c0 = V(0, -0.34, 1.23), c1 = V(0, -0.5, -1.48) },
	{ name = "TailWeakPoint", parent = "Tail_02", c0 = V(0, -0.36, -0.1), c1 = V(0, 0, 0) },
	{ name = "BackWeakPoint", parent = "Body", c0 = V(0, -0.7, 0.51), c1 = V(0, 0, 0) },
} :: { Joint }
RexRig.WeakPoints = { "WeakPoint", "BackWeakPoint", "TailWeakPoint" }

export type Pose = { [string]: any } -- root = { x, y, z, yaw, pitch, roll }, <joint> = Vector3 (degrees)

-- FK ------------------------------------------------------------------------------------------------------------------
local function rotation(a: Vector3): CFrame
	return CFrame.Angles(math.rad(a.X), math.rad(a.Y), math.rad(a.Z))
end

-- rootCFrame: where the model root is in the world; scale: the model was scaled by this (offsets scale too)
function RexRig.solve(pose: Pose, rootCFrame: CFrame, scale: number): { [string]: CFrame }
	local r = pose.root
	local base = CFrame.new(r.x, r.y, r.z) * CFrame.Angles(math.rad(r.pitch), math.rad(r.yaw), math.rad(r.roll))
	local units: { [string]: CFrame } = { Root = base }
	local out: { [string]: CFrame } = {}
	local function world(cf: CFrame): CFrame
		return CFrame.new(rootCFrame:PointToWorldSpace(cf.Position * scale)) * (rootCFrame - rootCFrame.Position) * (cf - cf.Position)
	end
	out.Root = world(base)
	for _, j in RexRig.Joints do
		local a = pose[j.name]
		local t = if a then rotation(a) else CFrame.identity
		local cf = units[j.parent] * CFrame.new(j.c0) * t * CFrame.new(-j.c1)
		units[j.name] = cf
		out[j.name] = world(cf)
	end
	return out
end

-- animation evaluation --------------------------------------------------------------------------------------------------
-- a track is a list of keys { time, value, ease? } (ease "in" = accelerate, "out" = brake, default smooth) or a function(t)
local function evalTrack(tr: any, t: number): number
	if typeof(tr) == "function" then
		return tr(t)
	end
	local keys = tr :: { { any } }
	if t <= keys[1][1] then
		return keys[1][2]
	end
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if t <= b[1] then
			local x = (t - a[1]) / math.max(1e-4, b[1] - a[1])
			local e = b[3]
			if e == "in" then
				x = x * x
			elseif e == "out" then
				x = 1 - (1 - x) * (1 - x)
			else
				x = x * x * (3 - 2 * x)
			end
			return a[2] + (b[2] - a[2]) * x
		end
	end
	return keys[#keys][2]
end

local function sin(t: number, period: number, phase: number?): number
	return math.sin(math.pi * 2 * t / period + (phase or 0))
end

type Anim = { len: number, loop: boolean?, T: { [string]: any } }
local A: { [string]: Anim } = {}
RexRig.Anims = A

A.Idle = { len = 4, loop = true, T = {
	["root.y"] = function(t) return 0.12 * sin(t, 2.2) end,
	["Body.x"] = function(t) return 1.8 * sin(t, 2.2) end,
	["Neck.x"] = function(t) return 3 * sin(t, 2.2, 0.5) end,
	["Head.y"] = function(t) return 7 * sin(t, 4) end,
	["Jaw.x"] = function(t) return -4 - 3 * sin(t, 2.2, 1) end,
	["LeftArm.x"] = function(t) return 6 * sin(t, 2.2, 1) end,
	["RightArm.x"] = function(t) return 6 * sin(t, 2.2, 2.2) end,
	["Tail_01.y"] = function(t) return 7 * sin(t, 3) end,
	["Tail_02.y"] = function(t) return 11 * sin(t, 3, -0.7) end,
	["Tail_03.y"] = function(t) return 15 * sin(t, 3, -1.4) end,
} }

-- rises out of the floor, then roars
A.Intro = { len = 3.4, T = {
	["root.y"] = { { 0, -36 }, { 1.7, 0, "out" } },
	["Body.x"] = { { 1.6, 0 }, { 2.1, 16 }, { 3.4, 10 } },
	["Neck.x"] = { { 1.6, 0 }, { 2.1, 24 }, { 3.4, 14 } },
	["Head.x"] = { { 1.6, 0 }, { 2.1, 22 }, { 3.4, 12 } },
	["Jaw.x"] = { { 1.6, -4 }, { 2.1, -55 }, { 3.0, -50 }, { 3.4, -6 } },
	["LeftArm.x"] = { { 1.6, 0 }, { 2.1, 55 }, { 3.4, 20 } },
	["RightArm.x"] = { { 1.6, 0 }, { 2.1, 55 }, { 3.4, 20 } },
	["Tail_01.x"] = { { 1.6, 0 }, { 2.2, -20 } },
	["Body.z"] = function(t) return if t > 2.1 and t < 3.0 then 1.6 * math.sin(t * 75) else 0 end,
} }

-- DOODLE ROAR: breathe in, head up, jaw wide, shaking
A.Roar = { len = 2.8, T = {
	["Body.x"] = { { 0, 0 }, { 1.0, -8 }, { 1.15, 18 }, { 2.1, 14 }, { 2.8, 0 } },
	["Neck.x"] = { { 0, 0 }, { 1.0, 18 }, { 1.15, 30 }, { 2.1, 26 }, { 2.8, 0 } },
	["Head.x"] = { { 0, 0 }, { 1.0, 22 }, { 1.15, 28 }, { 2.1, 24 }, { 2.8, 0 } },
	["Jaw.x"] = { { 0, -4 }, { 1.0, -8 }, { 1.15, -58 }, { 2.1, -52 }, { 2.8, -4 } },
	["LeftArm.x"] = { { 0, 0 }, { 1.0, -12 }, { 1.2, 58 }, { 2.1, 50 }, { 2.8, 0 } },
	["RightArm.x"] = { { 0, 0 }, { 1.0, -12 }, { 1.2, 58 }, { 2.1, 50 }, { 2.8, 0 } },
	["Tail_01.x"] = { { 0, 0 }, { 1.2, -18 }, { 2.1, -18 }, { 2.8, 0 } },
	["root.y"] = { { 0, 0 }, { 1.0, -0.5 }, { 1.2, 0.25 }, { 2.8, 0 } },
	["Body.z"] = function(t) return if t > 1.15 and t < 2.1 then 1.8 * math.sin(t * 80) else 0 end,
	["Head.z"] = function(t) return if t > 1.15 and t < 2.1 then 2.5 * math.sin(t * 66) else 0 end,
} }

-- TAIL SWIPE: coil back, one fast whirl (the tail sweeps the whole front), stagger
A.TailSwipe = { len = 2.3, T = {
	["root.yaw"] = { { 0, 0 }, { 0.8, -38 }, { 1.0, -20, "out" }, { 1.35, 340, "in" }, { 1.55, 372, "out" }, { 2.3, 360 } },
	["Body.y"] = { { 0, 0 }, { 0.8, -26 }, { 1.2, 14 }, { 1.7, 0 } },
	["Body.x"] = { { 0, 0 }, { 0.8, 8 }, { 1.35, -6 }, { 2.3, 0 } },
	["Neck.y"] = { { 0, 0 }, { 0.8, 16 }, { 1.2, -10 }, { 2.3, 0 } },
	["Tail_01.y"] = { { 0, 0 }, { 0.8, -22 }, { 1.3, -34 }, { 1.7, 6 }, { 2.3, 0 } },
	["Tail_02.y"] = { { 0, 0 }, { 0.8, -30 }, { 1.3, -44 }, { 1.7, 10 }, { 2.3, 0 } },
	["Tail_03.y"] = { { 0, 0 }, { 0.8, -38 }, { 1.3, -52 }, { 1.7, 14 }, { 2.3, 0 } },
	["Jaw.x"] = { { 0, -4 }, { 1.2, -30 }, { 2.0, -8 } },
	["LeftArm.x"] = { { 0, 0 }, { 0.8, -22 }, { 1.3, 40 }, { 2.3, 0 } },
	["RightArm.x"] = { { 0, 0 }, { 0.8, -22 }, { 1.3, 40 }, { 2.3, 0 } },
	["root.y"] = { { 0, 0 }, { 0.8, -0.3 }, { 1.0, 0.1 }, { 2.3, 0 } },
} }

-- MARKER BITE: rears back, lunges at the players, jaws snap shut, stuck a moment
A.MarkerBite = { len = 2.1, T = {
	["root.z"] = { { 0, 0 }, { 0.7, 1.2 }, { 0.9, -5.5, "in" }, { 1.5, -5.5 }, { 2.1, 0 } },
	["Body.x"] = { { 0, 0 }, { 0.7, 12 }, { 0.9, -26, "in" }, { 1.5, -24 }, { 2.1, 0 } },
	["Neck.x"] = { { 0, 0 }, { 0.7, 22 }, { 0.9, -26, "in" }, { 1.5, -22 }, { 2.1, 0 } },
	["Head.x"] = { { 0, 0 }, { 0.7, 18 }, { 0.9, -22, "in" }, { 1.5, -18 }, { 2.1, 0 } },
	["Jaw.x"] = { { 0, -4 }, { 0.7, -56 }, { 0.9, -60 }, { 0.98, 0, "in" }, { 1.5, 0 }, { 2.1, -4 } },
	["LeftArm.x"] = { { 0, 0 }, { 0.7, -20 }, { 0.9, 50 }, { 2.1, 0 } },
	["RightArm.x"] = { { 0, 0 }, { 0.7, -20 }, { 0.9, 50 }, { 2.1, 0 } },
	["Tail_01.x"] = { { 0, 0 }, { 0.9, -14 }, { 2.1, 0 } },
	["Tail_02.x"] = { { 0, 0 }, { 0.9, -18 }, { 2.1, 0 } },
	["LeftLeg.x"] = { { 0, 0 }, { 0.9, 18 }, { 1.6, 18 }, { 2.1, 0 } },
	["RightLeg.x"] = { { 0, 0 }, { 0.9, -10 }, { 1.6, -10 }, { 2.1, 0 } },
} }

-- SUMMON: rears up, stamps the floor (minions pop out), growls with the head down
A.Summon = { len = 2.6, T = {
	["Body.x"] = { { 0, 0 }, { 0.6, 14 }, { 0.85, -20, "in" }, { 2.0, -14 }, { 2.6, 0 } },
	["Neck.x"] = { { 0, 0 }, { 0.6, 22 }, { 0.85, -22, "in" }, { 2.0, -18 }, { 2.6, 0 } },
	["Head.x"] = { { 0, 0 }, { 0.6, 16 }, { 0.85, -30, "in" }, { 2.0, -24 }, { 2.6, 0 } },
	["Jaw.x"] = { { 0, -4 }, { 0.6, -50 }, { 0.9, -30 }, { 2.0, -40 }, { 2.6, -4 } },
	["LeftArm.x"] = { { 0, 0 }, { 0.6, 75 }, { 0.85, 5, "in" }, { 2.6, 0 } },
	["RightArm.x"] = { { 0, 0 }, { 0.6, 75 }, { 0.85, 5, "in" }, { 2.6, 0 } },
	["LeftLeg.x"] = { { 0, 0 }, { 0.6, 38 }, { 0.85, 0, "in" }, { 2.6, 0 } },
	["RightLeg.x"] = { { 0, 0 }, { 0.2, 0 }, { 0.65, 34 }, { 0.9, 0, "in" }, { 2.6, 0 } },
	["root.y"] = { { 0, 0 }, { 0.6, 0.5 }, { 0.85, -0.7, "in" }, { 1.1, 0 } },
	["Tail_01.x"] = { { 0, 0 }, { 0.8, -22 }, { 2.0, -22 }, { 2.6, 0 } },
	["Body.z"] = function(t) return if t > 0.85 and t < 1.3 then 2 * math.sin(t * 60) else 0 end,
} }

-- DIZZY: the weak points are open, the head hangs and sways (loops until the server changes the animation)
A.Dizzy = { len = 3, loop = true, T = {
	["root.y"] = function(t) return -0.45 + 0.08 * sin(t, 1.5) end,
	["Body.x"] = function(t) return -9 + 2 * sin(t, 1.5) end,
	["Body.z"] = function(t) return 4 * sin(t, 2.4) end,
	["Neck.x"] = function(t) return -22 + 3 * sin(t, 1.5, 1) end,
	["Head.x"] = function(t) return -28 + 4 * sin(t, 1.5, 2) end,
	["Head.z"] = function(t) return 8 * sin(t, 2.4, 1) end,
	["Jaw.x"] = function(t) return -20 - 6 * sin(t, 1.2) end,
	["LeftArm.x"] = function(_) return -12 end,
	["RightArm.x"] = function(_) return -12 end,
	["Tail_01.x"] = function(_) return 14 end,
	["Tail_02.y"] = function(t) return 10 * sin(t, 2.6) end,
	["Tail_03.y"] = function(t) return 14 * sin(t, 2.6, -1) end,
} }

-- PHASE CHANGE: a huge roar, everything shaking
A.PhaseChange = { len = 3.0, T = {
	["Body.x"] = { { 0, 0 }, { 0.5, -12 }, { 0.7, 24 }, { 2.4, 20 }, { 3.0, 0 } },
	["Neck.x"] = { { 0, 0 }, { 0.5, 20 }, { 0.7, 34 }, { 2.4, 30 }, { 3.0, 0 } },
	["Head.x"] = { { 0, 0 }, { 0.5, 22 }, { 0.7, 30 }, { 2.4, 26 }, { 3.0, 0 } },
	["Jaw.x"] = { { 0, -4 }, { 0.5, -10 }, { 0.7, -62 }, { 2.4, -58 }, { 3.0, -4 } },
	["LeftArm.x"] = { { 0, 0 }, { 0.5, -15 }, { 0.7, 70 }, { 2.4, 64 }, { 3.0, 0 } },
	["RightArm.x"] = { { 0, 0 }, { 0.5, -15 }, { 0.7, 70 }, { 2.4, 64 }, { 3.0, 0 } },
	["Tail_01.x"] = { { 0, 0 }, { 0.7, -26 }, { 2.4, -26 }, { 3.0, 0 } },
	["root.y"] = { { 0, 0 }, { 0.5, -0.7 }, { 0.7, 0.4 }, { 3.0, 0 } },
	["Body.z"] = function(t) return if t > 0.7 and t < 2.4 then 3 * math.sin(t * 85) else 0 end,
	["Head.z"] = function(t) return if t > 0.7 and t < 2.4 then 4 * math.sin(t * 70) else 0 end,
	["LeftLeg.x"] = function(t) return if t > 0.7 and t < 2.4 then 6 * math.sin(t * 50) else 0 end,
	["RightLeg.x"] = function(t) return if t > 0.7 and t < 2.4 then -6 * math.sin(t * 50) else 0 end,
} }

-- DEFEAT: hit, shakes, then collapses onto the floor (the server pops it into ink after this)
A.Defeat = { len = 3.6, T = {
	["Body.x"] = { { 0, 0 }, { 0.5, 14 }, { 1.0, -8 }, { 3.0, -30 } },
	["Neck.x"] = { { 0, 0 }, { 0.5, 22 }, { 1.2, -10 }, { 3.0, -26 } },
	["Head.x"] = { { 0, 0 }, { 0.5, 24 }, { 1.2, -22 }, { 3.0, -52 } },
	["Jaw.x"] = { { 0, -4 }, { 0.5, -50 }, { 1.5, -26 }, { 3.0, -38 } },
	["LeftArm.x"] = { { 0, 0 }, { 0.5, 40 }, { 3.0, -30 } },
	["RightArm.x"] = { { 0, 0 }, { 0.5, 40 }, { 3.0, -30 } },
	["LeftLeg.x"] = { { 0, 0 }, { 1.2, 0 }, { 2.4, 52 }, { 3.0, 62 } },
	["RightLeg.x"] = { { 0, 0 }, { 1.2, 0 }, { 2.4, -44 }, { 3.0, -52 } },
	["Tail_01.x"] = { { 0, 0 }, { 3.0, 10 } },
	["Tail_02.x"] = { { 0, 0 }, { 3.0, 12 } },
	["root.y"] = { { 0, 0 }, { 1.2, -0.3 }, { 3.0, -3.4, "in" } },
	["root.pitch"] = { { 0, 0 }, { 3.0, -8 } },
	["Body.z"] = function(t) return if t < 1.4 then 2.4 * math.sin(t * 70) else 0 end,
} }

-- WALK (made by Claude, 2026-12-01): the boss follows players. Heavy stomping stride, body rolls, tail sways.
A.Walk = { len = 1.2, loop = true, T = {
	["root.y"] = function(t) return 0.28 * math.abs(math.sin(math.pi * 2 * t / 1.2)) end,
	["Body.x"] = function(t) return 3 + 1.5 * sin(t, 0.6) end,
	["Body.z"] = function(t) return 3 * sin(t, 1.2) end,
	["Neck.x"] = function(t) return -2 + 3 * sin(t, 0.6, 1) end,
	["Head.y"] = function(t) return 4 * sin(t, 2.4) end,
	["Jaw.x"] = function(t) return -6 - 3 * sin(t, 0.6, 1) end,
	["LeftLeg.x"] = function(t) return 28 * sin(t, 1.2) end,
	["RightLeg.x"] = function(t) return -28 * sin(t, 1.2) end,
	["LeftArm.x"] = function(t) return 10 * sin(t, 1.2, 1.2) end,
	["RightArm.x"] = function(t) return -10 * sin(t, 1.2, 1.2) end,
	["Tail_01.y"] = function(t) return 8 * sin(t, 1.2, -0.5) end,
	["Tail_02.y"] = function(t) return 12 * sin(t, 1.2, -1.2) end,
	["Tail_03.y"] = function(t) return 16 * sin(t, 1.2, -1.9) end,
} }

-- HURT (made by Claude, 2026-12-01): hit by the Eraser Cannon - head snaps back, jaw opens, short shudder.
A.Hurt = { len = 0.9, T = {
	["Body.x"] = { { 0, 0 }, { 0.1, -12, "out" }, { 0.9, 0 } },
	["Neck.x"] = { { 0, 0 }, { 0.1, 22, "out" }, { 0.9, 0 } },
	["Head.x"] = { { 0, 0 }, { 0.1, 26, "out" }, { 0.9, 0 } },
	["Jaw.x"] = { { 0, -4 }, { 0.1, -48, "out" }, { 0.6, -40 }, { 0.9, -4 } },
	["LeftArm.x"] = { { 0, 0 }, { 0.12, 40 }, { 0.9, 0 } },
	["RightArm.x"] = { { 0, 0 }, { 0.12, 40 }, { 0.9, 0 } },
	["Tail_01.x"] = { { 0, 0 }, { 0.15, -14 }, { 0.9, 0 } },
	["root.z"] = { { 0, 0 }, { 0.1, 0.6, "out" }, { 0.9, 0 } },
	["Body.z"] = function(t) return if t < 0.5 then 2.5 * math.sin(t * 70) else 0 end,
} }

-- evaluate one animation at time t -> pose (joint = Vector3 degrees)
function RexRig.pose(name: string, t: number): Pose
	local anim = A[name] or A.Idle
	if anim.loop then
		t %= anim.len
	else
		t = math.clamp(t, 0, anim.len)
	end
	local pose: Pose = { root = { x = 0, y = 0, z = 0, yaw = 0, pitch = 0, roll = 0 } }
	local tmp: { [string]: { [string]: number } } = {}
	for path, tr in anim.T do
		local joint, axis = path:match("^([%w_]+)%.(%w+)$")
		local value = evalTrack(tr, t)
		if joint == "root" then
			pose.root[axis] = value
		else
			local e = tmp[joint] or { x = 0, y = 0, z = 0 }
			tmp[joint] = e
			e[axis] = value
		end
	end
	for joint, e in tmp do
		pose[joint] = Vector3.new(e.x, e.y, e.z)
	end
	return pose
end

-- shortest-path blend of two poses (the client uses it when the animation changes)
local function wrap(d: number): number
	return (d + 180) % 360 - 180
end
function RexRig.blend(a: Pose, b: Pose, k: number): Pose
	local out: Pose = { root = {} }
	for key, v in b.root do
		local av = a.root[key] or 0
		out.root[key] = if key == "yaw" or key == "pitch" or key == "roll" then av + wrap(v - av) * k else av + (v - av) * k
	end
	for _, j in RexRig.Joints do
		local av = (a[j.name] or Vector3.zero) :: Vector3
		local bv = (b[j.name] or Vector3.zero) :: Vector3
		out[j.name] = Vector3.new(av.X + wrap(bv.X - av.X) * k, av.Y + wrap(bv.Y - av.Y) * k, av.Z + wrap(bv.Z - av.Z) * k)
	end
	return out
end

return RexRig
