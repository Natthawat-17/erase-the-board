--!strict
-- ONI SHOGUN fight clips (made by Claude). Idle / Walk / Slash come from the model's own clips
-- (ReplicatedStorage.OniShogun.OniClips). This module adds the fight poses:
--   Kneel  = tired: drops onto one knee, sword planted, head bowed. The oni MASK is the weak point.
--   Raise  = sword held high, used to summon the ink ashigaru and to roar at a phase change.
--   Charge = fast lean-forward run for the charge attack.
-- Pose values are { rx, ry, rz, px, py, pz } in degrees and TEMPLATE studs. ShogunClient multiplies the positions by the
-- model's scale (attribute S). MASK = the mask centre in template model space (front = -Z).
local Oni = require(game:GetService("ReplicatedStorage"):WaitForChild("OniShogun"):WaitForChild("OniClips"))

local Clips = {}
Clips.Length = { Idle = Oni.Length.Idle, Walk = Oni.Length.Walk, Slash = Oni.Length.Slash, Kneel = 0.6, Raise = 0.5, Charge = 0.55 }
Clips.Loop = { Idle = true, Walk = true, Charge = true }
Clips.MASK = Vector3.new(0, 39.5, -3.5) -- rest pose
Clips.MASK_KNEEL = Vector3.new(0, 27, -13.7) -- where it ends up in Kneel (measured in Play; the server's hit check allows slack)
Clips.HEAD_TO_MASK = Vector3.new(0, 4.7, -3.9) -- from the head bone (template studs)
Clips.SLASH_HIT = 0.72 -- seconds into Slash when the blade lands

Clips.Idle = Oni.Idle
Clips.Walk = Oni.Walk
Clips.Slash = Oni.Slash

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end
local function scaled(p: { [string]: { number } }, w: number): { [string]: { number } }
	local out = {}
	for bone, v in p do
		local r = {}
		for k = 1, 6 do
			r[k] = (v[k] or 0) * w
		end
		out[bone] = r
	end
	return out
end

local KNEEL = {
	hips = { -6, 0, 0, 0, -8, -2 },
	thighL = { 82, 0, -4 }, shinL = { -80, 0, 0 }, footL = { 0, 0, 0 },
	thighR = { 12, 0, 6 }, shinR = { -100, 0, 0 }, footR = { 30, 0, 0 },
	chest = { -22, 0, 0 }, -- for an upward bone rx- leans it forward (measured in Play)
	head = { -14, 0, 0 },
	upperarmR = { 22, 0, 8 }, forearmR = { 10, 0, 0 }, handR = { -35, 0, 0 },
}
function Clips.Kneel(t: number)
	local p = scaled(KNEEL, smooth(t / 0.5))
	-- heavy breathing once down
	local b = math.sin(t * 5) * 0.5 + 0.5
	p.chest[1] -= 3 * b
	p.head[1] += 2 * b
	return p
end

local RAISE = {
	hips = { -2, 0, 0, 0, -0.4, 0 },
	chest = { 8, 0, 0 },
	head = { 12, 0, 0 },
	upperarmR = { 150, 0, 6 }, forearmR = { 10, 0, 0 }, handR = { 30, 0, 0 },
	thighL = { 8, 0, -6 }, shinL = { -8, 0, 0 },
	thighR = { -4, 0, 6 }, shinR = { -6, 0, 0 },
}
function Clips.Raise(t: number)
	local p = scaled(RAISE, smooth(t / 0.4))
	p.handR[1] += math.sin(t * 9) * 4 -- the blade trembles
	return p
end

function Clips.Charge(t: number)
	local p = Oni.Walk(t * 1.8)
	p.chest = { -24, 0, 0 }
	p.head = { 14, 0, 0 }
	p.upperarmR = { -30, 0, 10 }
	p.forearmR = { -10, 0, 0 }
	p.handR = { -40, 0, 0 }
	return p
end

return Clips
