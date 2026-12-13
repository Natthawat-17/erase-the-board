-- WORLD 1 BOSS: INKTOPUS rig + procedural animations (pure maths, synced 1:1 between server & client).
-- Model space: front = -Z, Y is up, inkwell base sits on the floor at Y = 0.
-- Uses exact bone pivots exported from models/out_inktopus_brick/Inktopus_rig.json (shifted +0.425 Y so minY = 0)
-- paired with each MeshPart's exact rest center so posed joints have zero drift or seam gaps.
-- InktopusRig.pose(name, t) -> pose.
-- InktopusRig.solve(pose, rootCFrame, scale) -> { [partName]: CFrame } in world space.

local InktopusRig = {}

type Joint = { name: string, parent: string, c0: Vector3, c1: Vector3 }
local V = Vector3.new

-- Rest centers (after X-centering + Y-grounding in ServerStorage.ETBAssets.Inktopus)
local REST: { [string]: Vector3 } = {
	Root = V(0, 0, 0),
	root = V(0.425, 12.325, 0.000),
	head = V(0.000, 32.300, 0.850),
	head_glow2 = V(0.000, 32.300, -9.775),
	crown = V(0.000, 47.175, 2.125),

	tAL_1 = V(-8.075, 23.800, -11.050),
	tAL_2 = V(-11.050, 18.275, -18.275),
	tAL_3 = V(-12.325, 8.075, -20.400),
	tAR_1 = V(8.075, 23.800, -11.050),
	tAR_2 = V(11.050, 18.275, -18.275),
	tAR_3 = V(12.325, 8.075, -20.400),

	tBL_1 = V(-13.175, 25.500, -5.950),
	tBL_2 = V(-23.800, 21.675, -11.900),
	tBL_3 = V(-30.600, 11.475, -15.300),
	tBR_1 = V(13.175, 25.500, -5.950),
	tBR_2 = V(23.800, 21.675, -11.900),
	tBR_3 = V(30.600, 11.475, -15.300),

	tCL_1 = V(-14.025, 29.750, -0.425),
	tCL_2 = V(-28.050, 34.425, -2.125),
	tCL_3 = V(-36.125, 27.625, -3.825),
	tCR_1 = V(14.025, 29.750, -0.425),
	tCR_2 = V(28.050, 34.425, -2.125),
	tCR_3 = V(36.125, 27.625, -3.825),

	tDL_1 = V(-13.600, 25.500, 8.925),
	tDL_2 = V(-25.075, 21.250, 14.450),
	tDL_3 = V(-32.725, 10.625, 15.725),
	tDR_1 = V(13.600, 25.500, 8.925),
	tDR_2 = V(25.075, 21.250, 14.450),
	tDR_3 = V(32.725, 10.625, 15.725),

	CrownWeakPoint = V(0.000, 48.000, 2.200),
	GlassWeakPoint = V(0.000, 12.000, -14.800),
	NibWeakPoint = V(38.000, 24.500, -4.200),
}

-- Bone pivot positions in model space (from Inktopus_rig.json roblox_head + (0, 0.425, 0))
local PIV: { [string]: Vector3 } = {
	root = V(0, 0, 0),
	head = V(0.0, 23.375, 0.0),
	head_glow2 = V(0.0, 32.300, -9.775),
	crown = V(0.0, 42.500, 0.850),

	tAL_1 = V(-6.800, 24.225, -7.650),
	tAL_2 = V(-10.500, 21.913, -16.017),
	tAL_3 = V(-12.229, 13.494, -20.135),
	tAR_1 = V(6.800, 24.225, -7.650),
	tAR_2 = V(10.500, 21.913, -16.017),
	tAR_3 = V(12.229, 13.494, -20.135),

	tBL_1 = V(-9.350, 25.075, -4.250),
	tBL_2 = V(-20.092, 25.019, -9.719),
	tBL_3 = V(-28.262, 16.947, -14.237),
	tBR_1 = V(9.350, 25.075, -4.250),
	tBR_2 = V(20.092, 25.019, -9.719),
	tBR_3 = V(28.262, 16.947, -14.237),

	tCL_1 = V(-10.200, 27.625, 0.000),
	tCL_2 = V(-21.761, 33.344, -1.861),
	tCL_3 = V(-33.507, 34.276, -3.036),
	tCR_1 = V(10.200, 27.625, 0.000),
	tCR_2 = V(21.761, 33.344, -1.861),
	tCR_3 = V(33.507, 34.276, -3.036),

	tDL_1 = V(-9.350, 25.075, 5.950),
	tDL_2 = V(-20.664, 25.109, 12.862),
	tDL_3 = V(-30.062, 16.682, 15.932),
	tDR_1 = V(9.350, 25.075, 5.950),
	tDR_2 = V(20.664, 25.109, 12.862),
	tDR_3 = V(30.062, 16.682, 15.932),

	CrownWeakPoint = V(0.000, 48.000, 2.200),
	GlassWeakPoint = V(0.000, 12.000, -14.800),
	NibWeakPoint = V(38.000, 24.500, -4.200),
}

local function J(name: string, parent: string): Joint
	local p = PIV[name]
	return { name = name, parent = parent, c0 = p - REST[parent], c1 = p - REST[name] }
end

InktopusRig.Joints = {
	J("root", "Root"),
	J("head", "root"),
	J("head_glow2", "head"),
	J("crown", "head"),

	J("tAL_1", "head"), J("tAL_2", "tAL_1"), J("tAL_3", "tAL_2"),
	J("tAR_1", "head"), J("tAR_2", "tAR_1"), J("tAR_3", "tAR_2"),

	J("tBL_1", "head"), J("tBL_2", "tBL_1"), J("tBL_3", "tBL_2"),
	J("tBR_1", "head"), J("tBR_2", "tBR_1"), J("tBR_3", "tBR_2"),

	J("tCL_1", "head"), J("tCL_2", "tCL_1"), J("tCL_3", "tCL_2"),
	J("tCR_1", "head"), J("tCR_2", "tCR_1"), J("tCR_3", "tCR_2"),

	J("tDL_1", "head"), J("tDL_2", "tDL_1"), J("tDL_3", "tDL_2"),
	J("tDR_1", "head"), J("tDR_2", "tDR_1"), J("tDR_3", "tDR_2"),

	J("CrownWeakPoint", "crown"),
	J("GlassWeakPoint", "root"),
	J("NibWeakPoint", "tCR_3"),
} :: { Joint }

InktopusRig.WeakPoints = { "CrownWeakPoint", "GlassWeakPoint", "NibWeakPoint" }
InktopusRig.WeakLabels = {
	CrownWeakPoint = "CROWN",
	GlassWeakPoint = "INKWELL",
	NibWeakPoint = "NIB",
}

export type Pose = { [string]: any }

local function rotation(a: Vector3): CFrame
	return CFrame.Angles(math.rad(a.X), math.rad(a.Y), math.rad(a.Z))
end

function InktopusRig.solve(pose: Pose, rootCFrame: CFrame, scale: number): { [string]: CFrame }
	local r = pose.root
	local base = CFrame.new(r.x, r.y, r.z) * CFrame.Angles(math.rad(r.pitch), math.rad(r.yaw), math.rad(r.roll))
	local units: { [string]: CFrame } = { Root = base }
	local out: { [string]: CFrame } = {}
	local function world(cf: CFrame): CFrame
		return CFrame.new(rootCFrame:PointToWorldSpace(cf.Position * scale)) * (rootCFrame - rootCFrame.Position) * (cf - cf.Position)
	end
	out.Root = world(base)
	for _, j in InktopusRig.Joints do
		local a = pose[j.name]
		local t = if typeof(a) == "Vector3" then rotation(a) else CFrame.identity
		local cf = units[j.parent] * CFrame.new(j.c0) * t * CFrame.new(-j.c1)
		units[j.name] = cf
		out[j.name] = world(cf)
	end
	return out
end

-- animation evaluation --------------------------------------------------------------------------------------------------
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

-- Helper: fill undulating tentacle tracks across all 8 limbs cleanly
local function addWaveTentacles(T: { [string]: any }, amp: number, period: number)
	local specs = {
		{ "tAL", 0.0,  1,  1 }, { "tAR", 1.2, -1,  1 },
		{ "tBL", 0.6,  1,  1 }, { "tBR", 1.8, -1,  1 },
		{ "tCL", 0.3,  1, -1 }, { "tCR", 1.5, -1, -1 },
		{ "tDL", 0.9,  1,  1 }, { "tDR", 2.1, -1,  1 },
	}
	for _, sp in specs do
		local pfx, ph, sx, sz = sp[1], sp[2], sp[3], sp[4]
		T[pfx .. "_1.z"] = function(t) return sx * amp * 0.7 * sin(t, period, ph) end
		T[pfx .. "_2.z"] = function(t) return sx * amp * 1.1 * sin(t, period, ph - 0.7) end
		T[pfx .. "_3.z"] = function(t) return sx * amp * 1.4 * sin(t, period, ph - 1.4) end
		T[pfx .. "_2.x"] = function(t) return sz * amp * 0.55 * sin(t, period * 1.2, ph) end
	end
end

type Anim = { len: number, loop: boolean?, T: { [string]: any } }
local A: { [string]: Anim } = {}
InktopusRig.Anims = A

-- IDLE: menacing breathing bob, crown tilting, all 8 fountain-pen tentacles writhing smoothly
do
	local T: { [string]: any } = {
		["root.y"] = function(t) return 0.5 * sin(t, 2.6) end,
		["head.y"] = function(t) return 9 * sin(t, 4.2) end,
		["head.x"] = function(t) return 3.5 * sin(t, 2.6, 0.4) end,
		["crown.z"] = function(t) return 5 * sin(t, 2.6, 1.0) end,
		["crown.x"] = function(t) return -4 + 4 * sin(t, 2.6, 0.2) end,
	}
	addWaveTentacles(T, 9, 2.6)
	A.Idle = { len = 4.2, loop = true, T = T }
end

-- INTRO: erupts out of a purple ink portal in the classroom floor, flinging tentacles wide!
A.Intro = { len = 3.4, T = {
	["root.y"] = { { 0, -56 }, { 1.65, 2.5, "out" }, { 2.0, 0, "in" }, { 3.4, 0 } },
	["root.yaw"] = { { 0, -180 }, { 1.65, 0, "out" } },
	["head.x"] = { { 1.5, -14 }, { 2.1, 18 }, { 3.0, 12 }, { 3.4, 0 } },
	["crown.x"] = { { 1.5, 18 }, { 2.1, -24 }, { 2.8, -10 }, { 3.4, 0 } },
	["crown.z"] = function(t) return if t > 2.0 and t < 3.0 then 8 * math.sin(t * 45) else 0 end,
	["tCL_1.z"] = { { 0, 28 }, { 1.7, 25 }, { 2.1, -34 }, { 3.4, 0 } },
	["tCR_1.z"] = { { 0, -28 }, { 1.7, -25 }, { 2.1, 34 }, { 3.4, 0 } },
	["tBL_1.z"] = { { 0, 24 }, { 2.1, -26 }, { 3.4, 0 } },
	["tBR_1.z"] = { { 0, -24 }, { 2.1, 26 }, { 3.4, 0 } },
	["tAL_1.x"] = { { 0, -20 }, { 2.1, 28 }, { 3.4, 0 } },
	["tAR_1.x"] = { { 0, -20 }, { 2.1, 28 }, { 3.4, 0 } },
	["head.z"] = function(t) return if t > 2.05 and t < 2.95 then 3 * math.sin(t * 70) else 0 end,
} }

-- NIB SLAM: rears back raising front 4 fountain-pen tentacles high, then SLAMS them crashing down!
A.NibSlam = { len = 2.3, T = {
	["root.z"] = { { 0, 0 }, { 0.75, 4.0 }, { 0.98, -7.5, "in" }, { 1.55, -7.5 }, { 2.3, 0 } },
	["root.y"] = { { 0, 0 }, { 0.75, 4.5 }, { 0.98, -1.2, "in" }, { 1.3, 0 } },
	["head.x"] = { { 0, 0 }, { 0.75, 22 }, { 0.98, -24, "in" }, { 1.55, -20 }, { 2.3, 0 } },
	["crown.x"] = { { 0, 0 }, { 0.75, -18 }, { 0.98, 22, "in" }, { 1.55, 16 }, { 2.3, 0 } },
	["tAL_1.x"] = { { 0, 0 }, { 0.75, 58 }, { 0.98, -32, "in" }, { 1.55, -28 }, { 2.3, 0 } },
	["tAL_2.x"] = { { 0, 0 }, { 0.75, 30 }, { 0.98, -22, "in" }, { 1.55, -18 }, { 2.3, 0 } },
	["tAR_1.x"] = { { 0, 0 }, { 0.75, 58 }, { 0.98, -32, "in" }, { 1.55, -28 }, { 2.3, 0 } },
	["tAR_2.x"] = { { 0, 0 }, { 0.75, 30 }, { 0.98, -22, "in" }, { 1.55, -18 }, { 2.3, 0 } },
	["tBL_1.x"] = { { 0, 0 }, { 0.75, 46 }, { 0.98, -26, "in" }, { 1.55, -22 }, { 2.3, 0 } },
	["tBR_1.x"] = { { 0, 0 }, { 0.75, 46 }, { 0.98, -26, "in" }, { 1.55, -22 }, { 2.3, 0 } },
	["tCL_1.z"] = { { 0, 0 }, { 0.75, -35 }, { 0.98, 22, "in" }, { 2.3, 0 } },
	["tCR_1.z"] = { { 0, 0 }, { 0.75, 35 }, { 0.98, -22, "in" }, { 2.3, 0 } },
} }

-- INK TSUNAMI: lifts bottle high then slams down unleashing magic-ink shockwaves!
A.InkTsunami = { len = 2.8, T = {
	["root.y"] = { { 0, 0 }, { 0.95, 11.0, "out" }, { 1.18, -1.8, "in" }, { 1.45, 0 }, { 2.8, 0 } },
	["head.x"] = { { 0, 0 }, { 0.95, 20 }, { 1.18, -12, "in" }, { 2.1, 14 }, { 2.8, 0 } },
	["crown.x"] = { { 0, 0 }, { 0.95, -22 }, { 1.25, 18 }, { 2.1, -12 }, { 2.8, 0 } },
	["tCL_1.z"] = { { 0, 0 }, { 0.95, -42 }, { 1.18, 25, "in" }, { 2.1, -15 }, { 2.8, 0 } },
	["tCR_1.z"] = { { 0, 0 }, { 0.95, 42 }, { 1.18, -25, "in" }, { 2.1, 15 }, { 2.8, 0 } },
	["tBL_1.z"] = { { 0, 0 }, { 0.95, -30 }, { 1.18, 24, "in" }, { 2.8, 0 } },
	["tBR_1.z"] = { { 0, 0 }, { 0.95, 30 }, { 1.18, -24, "in" }, { 2.8, 0 } },
	["tDL_1.z"] = { { 0, 0 }, { 0.95, -25 }, { 1.18, 20, "in" }, { 2.8, 0 } },
	["tDR_1.z"] = { { 0, 0 }, { 0.95, 25 }, { 1.18, -20, "in" }, { 2.8, 0 } },
	["head.z"] = function(t) return if t > 1.18 and t < 2.2 then 3.2 * math.sin(t * 72) else 0 end,
} }

-- TENTACLE SPIN: coils back then whirls 360 degrees with all 8 fountain-pen tentacles flared wide!
A.TentacleSpin = { len = 2.4, T = {
	["root.yaw"] = { { 0, 0 }, { 0.78, -42 }, { 1.0, -24, "out" }, { 1.48, 345, "in" }, { 1.7, 375, "out" }, { 2.4, 360 } },
	["root.y"] = { { 0, 0 }, { 0.8, 3.0 }, { 1.5, 4.5 }, { 2.4, 0 } },
	["head.y"] = { { 0, 0 }, { 0.78, -28 }, { 1.4, 24 }, { 2.4, 0 } },
	["crown.z"] = { { 0, 0 }, { 0.8, 16 }, { 1.4, -22 }, { 2.4, 0 } },
	["tAL_1.x"] = { { 0, 0 }, { 1.0, 26 }, { 1.6, 26 }, { 2.4, 0 } },
	["tAR_1.x"] = { { 0, 0 }, { 1.0, 26 }, { 1.6, 26 }, { 2.4, 0 } },
	["tBL_1.z"] = { { 0, 0 }, { 1.0, -34 }, { 1.6, -34 }, { 2.4, 0 } },
	["tBR_1.z"] = { { 0, 0 }, { 1.0, 34 }, { 1.6, 34 }, { 2.4, 0 } },
	["tCL_1.z"] = { { 0, 0 }, { 1.0, -22 }, { 1.6, -22 }, { 2.4, 0 } },
	["tCR_1.z"] = { { 0, 0 }, { 1.0, 22 }, { 1.6, 22 }, { 2.4, 0 } },
	["tDL_1.z"] = { { 0, 0 }, { 1.0, -32 }, { 1.6, -32 }, { 2.4, 0 } },
	["tDR_1.z"] = { { 0, 0 }, { 1.0, 32 }, { 1.6, 32 }, { 2.4, 0 } },
} }

-- SUMMON: drums tentacles and shakes its brass crown to toss out Inkling minions!
A.Summon = { len = 2.6, T = {
	["root.y"] = { { 0, 0 }, { 0.6, 3.5 }, { 0.85, -1.5, "in" }, { 1.2, 0 }, { 2.6, 0 } },
	["head.x"] = { { 0, 0 }, { 0.6, 18 }, { 0.85, -18, "in" }, { 1.9, -12 }, { 2.6, 0 } },
	["crown.z"] = function(t) return if t > 0.6 and t < 2.0 then 18 * math.sin(t * 24) else 0 end,
	["tCL_1.z"] = { { 0, 0 }, { 0.6, -40 }, { 0.85, 16, "in" }, { 1.5, -24 }, { 2.6, 0 } },
	["tCR_1.z"] = { { 0, 0 }, { 0.6, 40 }, { 0.85, -16, "in" }, { 1.5, 24 }, { 2.6, 0 } },
	["tBL_2.z"] = function(t) return if t > 0.7 and t < 2.0 then 22 * math.sin(t * 18) else 0 end,
	["tBR_2.z"] = function(t) return if t > 0.7 and t < 2.0 then -22 * math.sin(t * 18) else 0 end,
} }

-- DIZZY: slumps forward, crown wobbling crookedly, tentacles drooping open for weak-point hits!
do
	local T: { [string]: any } = {
		["root.y"] = function(t) return -1.2 + 0.5 * sin(t, 1.8) end,
		["head.x"] = function(t) return -16 + 4 * sin(t, 1.8) end,
		["head.z"] = function(t) return 11 * sin(t, 2.4) end,
		["crown.z"] = function(t) return 22 * sin(t, 2.4, -0.8) end,
		["crown.x"] = function(t) return 14 + 6 * sin(t, 1.8, 0.5) end,
		["tCR_1.z"] = function(t) return -12 + 5 * sin(t, 2.2) end,
		["tCR_2.z"] = function(t) return -10 + 6 * sin(t, 2.2, -0.5) end,
		["tCL_1.z"] = function(t) return 18 + 5 * sin(t, 2.2) end,
		["tAL_1.x"] = function(_) return -14 end,
		["tAR_1.x"] = function(_) return -14 end,
	}
	A.Dizzy = { len = 3.0, loop = true, T = T }
end

-- PHASE CHANGE: furious arcane inkstorm!
A.PhaseChange = { len = 3.0, T = {
	["root.y"] = { { 0, 0 }, { 0.5, -2.5 }, { 0.75, 9.0, "out" }, { 2.4, 7.0 }, { 3.0, 0 } },
	["head.x"] = { { 0, 0 }, { 0.5, -16 }, { 0.75, 24 }, { 2.4, 20 }, { 3.0, 0 } },
	["crown.x"] = { { 0, 0 }, { 0.75, -28 }, { 2.4, -22 }, { 3.0, 0 } },
	["tCL_1.z"] = { { 0, 0 }, { 0.75, -48 }, { 2.4, -44 }, { 3.0, 0 } },
	["tCR_1.z"] = { { 0, 0 }, { 0.75, 48 }, { 2.4, 44 }, { 3.0, 0 } },
	["tBL_1.z"] = { { 0, 0 }, { 0.75, -36 }, { 2.4, -32 }, { 3.0, 0 } },
	["tBR_1.z"] = { { 0, 0 }, { 0.75, 36 }, { 2.4, 32 }, { 3.0, 0 } },
	["head.z"] = function(t) return if t > 0.7 and t < 2.4 then 4.5 * math.sin(t * 80) else 0 end,
	["crown.z"] = function(t) return if t > 0.7 and t < 2.4 then 12 * math.sin(t * 65) else 0 end,
} }

-- DEFEAT: shakes, crown flops sideways, tentacles go limp and sink down into the inkwell!
A.Defeat = { len = 3.4, T = {
	["root.y"] = { { 0, 0 }, { 1.0, 2.0 }, { 3.0, -18.0, "in" } },
	["root.pitch"] = { { 0, 0 }, { 3.0, -14 } },
	["head.x"] = { { 0, 0 }, { 0.5, 20 }, { 1.4, -18 }, { 3.0, -38 } },
	["crown.z"] = { { 0, 0 }, { 0.8, 22 }, { 2.6, 52 } },
	["tCL_1.z"] = { { 0, 0 }, { 0.6, -35 }, { 2.8, 38 } },
	["tCR_1.z"] = { { 0, 0 }, { 0.6, 35 }, { 2.8, -38 } },
	["tBL_1.z"] = { { 0, 0 }, { 2.8, 28 } },
	["tBR_1.z"] = { { 0, 0 }, { 2.8, -28 } },
	["head.z"] = function(t) return if t < 1.4 then 5 * math.sin(t * 70) else 0 end,
} }

function InktopusRig.pose(name: string, t: number): Pose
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

local function wrap(d: number): number
	return (d + 180) % 360 - 180
end

function InktopusRig.blend(a: Pose, b: Pose, k: number): Pose
	local out: Pose = { root = {} }
	for key, v in b.root do
		local av = a.root[key] or 0
		out.root[key] = if key == "yaw" or key == "pitch" or key == "roll" then av + wrap(v - av) * k else av + (v - av) * k
	end
	for _, j in InktopusRig.Joints do
		if j.name == "root" then
			continue
		end
		local av = (a[j.name] or Vector3.zero) :: Vector3
		local bv = (b[j.name] or Vector3.zero) :: Vector3
		out[j.name] = Vector3.new(av.X + wrap(bv.X - av.X) * k, av.Y + wrap(bv.Y - av.Y) * k, av.Z + wrap(bv.Z - av.Z) * k)
	end
	return out
end

return InktopusRig
