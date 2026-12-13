-- KITSUNE clips (made by Claude). fn(t) returns { [bone] = { rx, ry, rz, px, py, pz } }, degrees and TEMPLATE studs
-- (front = -Z, rx+ = a leg swings forward / the head lifts). KitsuneClient multiplies the positions by attribute S.
-- Feet are placed with 2-bone IK (side plane), so they stay on the ground while the body moves.
local Clips = {}
Clips.Length = { Idle = 12, Walk = 1.8 }
Clips.Loop = { Idle = true, Walk = true }
Clips.WALK_STRIDE = 11 -- template studs one foot slides back while it is on the ground (60 % of the clip)

local TAU = math.pi * 2
local sin, cos = math.sin, math.cos

-- rest joints in the side plane, (z, y): hip, knee, ankle; rest = where the foot stands in Idle / mid = centre of the step
local LEGS = {
	FL = { h = Vector2.new(-11.2, 22.4), k = Vector2.new(-9, 16), a = Vector2.new(-17.6, 1.92), mid = -14.6, ph = 0.25 },
	FR = { h = Vector2.new(-10.4, 22.4), k = Vector2.new(-7.8, 16), a = Vector2.new(-11.6, 1.92), mid = -14.6, ph = 0.75 },
	BL = { h = Vector2.new(9, 22.8), k = Vector2.new(8.8, 15.6), a = Vector2.new(15, 1.92), mid = 12, ph = 0 },
	BR = { h = Vector2.new(8, 22.8), k = Vector2.new(5.8, 15.6), a = Vector2.new(9.2, 1.92), mid = 12, ph = 0.5 },
}
for _, L in LEGS do
	L.u, L.l = L.k - L.h, L.a - L.k
	L.au, L.al = math.atan2(L.u.Y, L.u.X), math.atan2(L.l.Y, L.l.X)
	L.sign = math.sign(L.u.X * L.l.Y - L.u.Y * L.l.X) -- which way the knee bends
end
local function wrap(a)
	return (a + math.pi) % TAU - math.pi
end

-- foot target (z, y) with the body moved by (bz, by)
local function leg(pose, name, z, y, bz, by, curl)
	local L = LEGS[name]
	local t = Vector2.new(z - bz, y - by) - L.h
	local l1, l2 = L.u.Magnitude, L.l.Magnitude
	local d = math.clamp(t.Magnitude, math.abs(l1 - l2) + 0.01, l1 + l2 - 0.01)
	local dir = math.atan2(t.Y, t.X)
	local a1 = math.acos(math.clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1))
	local up = dir - L.sign * a1
	local knee = Vector2.new(cos(up), sin(up)) * l1
	local low = math.atan2(sin(dir) * d - knee.Y, cos(dir) * d - knee.X)
	-- a turn by +a in the (z, y) plane is a turn by -a about X
	local ru = -wrap(up - L.au)
	local rl = -wrap(low - L.al)
	pose["leg" .. name .. "_upper"] = { math.deg(ru) }
	pose["leg" .. name .. "_lower"] = { math.deg(rl - ru) }
	pose["leg" .. name .. "_paw"] = { math.deg(-rl) - (curl or 0) }
end

-- tails: 0 = centre, 1-4 left top to bottom, 5-8 right. Neighbours move almost together, so they never cross.
local function tails(pose, w, amp)
	for i = 0, 8 do
		local row = if i == 0 then 0 elseif i <= 4 then i else i - 4
		local side = if i == 0 then 0 elseif i <= 4 then -1 else 1
		local p = row * 0.45 + side * 0.35
		for k, seg in { "a", "b", "c" } do
			local lag = p + k * 0.7
			pose["tail" .. i .. seg] = { sin(w - lag) * amp * (0.35 + 0.45 * k), sin(w - lag + 1.2) * amp * (0.2 + 0.35 * k), 0 }
		end
	end
end

local function flames(pose, t, T)
	for i = 0, 5 do
		local a = t / T * TAU
		pose["flame" .. i] = { 0, 0, 0, cos(a * 2 + i) * 0.5, sin(a * 3 + i * 1.1) * 1.3, sin(a * 2 + i) * 0.5 }
	end
end

function Clips.Idle(t)
	local a = t / 12 * TAU
	local br = sin(a * 3) -- breathing
	local pose = {}
	local by = br * 0.22
	pose.hips = { 0, 0, 0, 0, by, 0 }
	pose.neck = { br * 1.2 - 1, sin(a) * 5, 0 }
	pose.head = { -br * 1.2, sin(a) * 9, sin(a * 2) * 2.5 }
	pose.bell = { br * 3, 0, sin(a * 3 + 1) * 3 }
	for n, L in LEGS do
		leg(pose, n, L.a.X, L.a.Y, 0, by)
	end
	tails(pose, a * 3, 5)
	flames(pose, t, 12)
	return pose
end

function Clips.Walk(t)
	local u = t / 1.8
	local a = u * TAU
	local pose = {}
	local by = sin(a * 2) * 0.35 - 0.5
	pose.hips = { 0, 0, 0, 0, by, 0 }
	pose.neck = { sin(a * 2 + 0.8) * 2.5, 0, 0 }
	pose.head = { -sin(a * 2 + 0.8) * 2, 0, 0 }
	pose.bell = { sin(a * 2) * 6, 0, sin(a) * 10 }
	for n, L in LEGS do
		local p = (u + L.ph) % 1
		local z, y, curl = 0, 0, 0
		if p < 0.6 then -- on the ground, sliding back
			z = -0.5 + p / 0.6
		else -- in the air, swinging forward
			local q = (p - 0.6) / 0.4
			z = 0.5 - (q * q * (3 - 2 * q))
			y = sin(q * math.pi) * 3.4
			curl = sin(q * math.pi) * 35
		end
		leg(pose, n, L.mid + z * Clips.WALK_STRIDE, 1.92 + y, 0, by, curl)
	end
	tails(pose, a, 6)
	flames(pose, t, 1.8)
	return pose
end

return Clips
