--!strict
-- SamuraiVFX (ModuleScript in ReplicatedStorage)
-- Sword slash + ground-slam VFX for the Oni Shogun brick boss.
-- Runs on the CLIENT (each player builds the effects locally). The server only says "this samurai started a Slash".
-- Everything you might want to tweak is in VFX.Config.

local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local VFX = {}

VFX.Config = {
	K = 2.6, -- ETB: the boss is 3x the kit's samurai; particles, rocks and spikes are this much bigger
	Tex = {
		Slash = "rbxassetid://119147723292584", -- pack Slash_59.png (4x4 flipbook crescent)
		Arc = "rbxassetid://94658048400604", -- pack Arc_Flipbook_4x4_1024.png (4x4 lightning cracks)
		Ring = "rbxassetid://78564997952226", -- v3 shock_ring_soft.png (v1/v2: 108649319493303 shock_ring.png)
		Cracks = "rbxassetid://99408118289881", -- ground_cracks.png
		Smoke = "rbxassetid://14937231139", -- v4: pack 4x4 cartoon smoke puff (v1-v3: 116419308232415 smoke_2x2.png, a blurry blob)
		Streak = "rbxassetid://104796180390592", -- spark_streak.png
		Glow = "rbxassetid://123408571801526", -- glow_soft.png
		Trail = "rbxassetid://121446531199849", -- trail_band.png
		-- v2 (more brutal pass)
		SpeedLines = "rbxassetid://80049512627606", -- speed_lines.png (impact-frame anime lines, screen overlay)
		Wall = "rbxassetid://132911235128135", -- v3 shock_wall_soft.png (v2: 104098703665516 shock_wall.png), transposed for Beams
		Fissure = "rbxassetid://73765782870306", -- v3 fissure_soft.png (v2: 103701363630375 fissure_band.png)
		-- v4: textures from the owner's example pack (see references/pack_dump_*.txt) = the "detailed" look
		Wind = "rbxassetid://100381460138093", -- pack "Wind" (8x8 flipbook)
		Wind2 = "rbxassetid://113966890202961", -- pack "Wind" (4x4 flipbook)
		Spec = "rbxassetid://96605483794754", -- pack "Images/Spec" (8x8 flipbook sparkle)
		Star = "rbxassetid://119645012596917", -- v7: pack four-point star (impact glint)
		Ink = "rbxassetid://99910742255578", -- v7: textures/v7_ink_splat.png (our own, top = forward)
		Burst = "rbxassetid://134215398778193", -- pack "Flare Pack_1": ONE image (no flipbook), meant for ~0.5-stud flares. Unused since v4c
	},
	-- colours: blood red + black
	Red = Color3.fromRGB(255, 24, 40),
	DeepRed = Color3.fromRGB(150, 0, 12),
	Hot = Color3.fromRGB(255, 205, 190),
	Black = Color3.fromRGB(12, 0, 3),
	Dust = Color3.fromRGB(58, 46, 46),
	-- v5 look knobs, applied to EVERY emitter/Beam/Trail by deepen(): Emission x LightEmission (1 = additive glow,
	-- washes red to pink over a bright scene), Bright x Brightness, Opacity = power on each transparency key (0 and 1
	-- stay, the middle of every fade gets more solid). 1/1/1 = the v4 look.
	Look = { Emission = 0.45, Bright = 0.65, Opacity = 1.7 },
	-- v7c: every ground piece of the slam (scorch, cracks, ink, fissure, spikes, rocks) starts fading at Fade s
	-- after Impact and is gone Len s later, all together
	Aftermath = { Fade = 2.4, Len = 0.9 },
	-- v7 detail layers (0 / false drops that layer)
	V7 = { Edge = true, EdgeWidth = 4, Star = 100, Ink = 190, InkRot = 0, Absorb = 55, SpeedLines = 12,
		Sparks = 34 },
	-- v6 SFX: Roblox's LICENSED library only (ProSoundEffects = PSE, APMOfficial = APM). Never re-uploads of other
	-- games' audio (copyright / moderation risk). Peak = loudest moment, measured with AudioAnalyzer.
	Sfx = {
		Riser = { Id = 1837834264, Vol = 0.9, Len = 4.0 }, -- APM REVERSE HARD STOP-Noise Build 03: builds, hard stop 3.95 s
		Whoosh = { Id = 9126234246, Vol = 1.0 }, -- PSE Whoosh Slam Doppler 9, peak 0.72 s
		WhooshBig = { Id = 9120704059, Vol = 1.0 }, -- PSE Whoosh Combo Of Impacts Bys 3, peak 0.77 s
		Ignite = { Id = 9118592231, Vol = 0.8 }, -- PSE Rocket Flare Out 7 (fiery whomp), peak 1.13 s
		Flame = { Id = 9114463208, Vol = 0.7 }, -- PSE Flame Licks 7 (thick fire whoosh)
		Boom = { Id = 9125484511, Vol = 1.0 }, -- PSE Deep Hits Big Reverberant Boom 3, peak 0.19 s, 5.5 s rumbling tail
		Sub = { Id = 1837830050, Vol = 1.0 }, -- APM BOOM-Sub Boom 01 (the chest punch)
		Blast = { Id = 9126102254, Vol = 0.5 }, -- PSE Time Warp Big Explosion Blast (tonal cinematic tail)
		Rock = { Id = 9125869505, Vol = 0.7 }, -- PSE Rock Drops Smashes (ground breaking)
		Ring = { Id = 9116689911, Vol = 0.3 }, -- PSE Metal Impacts 2 (steel ring as the blade bites)
	},
	SfxRiserLead = 1.0, -- the riser's hard stop lands exactly on Impact; it starts this many seconds before
	-- seconds after the Slash animation starts. Slash v2 clip rbxassetid://105673012233781 (64 frames @ 30 fps, TWO-HANDED
	-- kesa-giri): raise to hasso 0-14, hitch held 19-24, step + hips 29, chest 31, blade 27 -> 30 -> impact frame 32.
	-- (v1 clip 87139299351659: one-handed, 52 frames, impact 0.72)
	Time = { Charge = 0.1, SwingStart = 0.9, Arc = 1.0, Impact = 1.067, TrailOff = 1.35 },
	HitStop = 0.12, -- server freezes the animation this long at Impact (v1 was 0.09)
	-- blade in handR local space (found with probe spheres)
	BladeBase = Vector3.new(0, 1.5, -4),
	BladeTip = Vector3.new(3.6, 12.2, -16.6),
	-- blade tip in ROOT local space at frames 28 / 31 / 32 (the swing), used for the arc plane and the impact point
	SwingTips = { Vector3.new(16.5, 50.3, 7.4), Vector3.new(-1.6, 23.8, -35.1), Vector3.new(-18.2, -1.3, -13.1) },
	ArcSizeMul = 2.3, -- slash flipbook size = swing radius * this
	ArcRotation = 0, -- extra spin (degrees) of the crescent inside the swing plane
	Rocks = 16, RockRadius = 34, ShakeRange = 420,
	-- v2
	ImpactFrame = true, -- 2-frame manga flash + speed lines + black silhouette (client, only for nearby players)
	FissureLength = 140, Spikes = 9, -- ground split racing forward from the impact, rock spikes erupting along it
	WallRadius = 125, WallHeight = 60, WallSegments = 24, -- vertical jagged shockwave wall
	PillarHeight = 230,
	-- SpinSlash v3 clip rbxassetid://88597376138384 (120 frames @ 30 fps, TWO-HANDED heavy boss): guard, coil to waki-gamae
	-- (0-18), hitch held behind (26-30), kinetic-chain release + pivot spin (32-45), overshoot 48, settle 55, slow raise
	-- (66), second hitch on top (71-74), chop: blade snaps down 75 -> 78 = impact (2.6 s), bite, recovery.
	-- (v1 87637255558795 turntable jump-spin; v2 120380629010258 one-handed pivot spin; both replaced)
	-- Tips = blade tip in ROOT space at frames 77 / (estimated mid) / 78, measured in edit mode.
	-- RingAngles = blade direction (deg, atan2(x, -z) in root space) at the ring frames 34/36/38/40/42/44.
	Spin = {
		Time = { Charge = 0.3, Aura = 0.3, Charge2 = 2.35, TrailOn = 1.0, Vortex = 1.07, VortexLen = 0.5,
			Rings = { 1.133, 1.2, 1.267, 1.333, 1.4, 1.467 }, Land = 1.6, Arc = 2.55, Impact = 2.6, TrailOff = 2.95, AuraOff = 3.1 },
		RingHeight = 15.5, RingRadius = 40, RingSizeMul = 2.1, RingAngles = { 49, -37, -89, -137, -197, -273 },
		RingRotSign = -1, RingRotOffset = 0, RingLift = 5, -- alternate rings sit RingLift higher and tilt the other way
		VortexHeight = 18, VortexRadius = 26,
		Tips = { Vector3.new(3.2, 45.4, 11.6), Vector3.new(1, 36, -26), Vector3.new(-2.8, -1.1, -26.7) },
	},
}
local C = VFX.Config

----------------------------------------------------------------- helpers
local function ns(...: number): NumberSequence
	local a = { ... }
	local kps = {}
	for i = 1, #a, 2 do
		table.insert(kps, NumberSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return NumberSequence.new(kps)
end
local function cs(c0: Color3, c1: Color3?): ColorSequence
	return ColorSequence.new(c0, c1 or c0)
end
-- v4: pack-style size curve: 7 keys easing out (Quad Out) from a to b, instead of a straight 2-key line
local function ease(a: number, b: number): NumberSequence
	local k = {}
	for i = 0, 6 do
		local t = i / 6
		table.insert(k, NumberSequenceKeypoint.new(t, a + (b - a) * (1 - (1 - t) ^ 2)))
	end
	return NumberSequence.new(k)
end
-- v4: pack trick: fade IN, hold, fade out. A particle that is born fully opaque "pops" and reads as rough.
local function fadeInOut(peak: number?, inT: number?): NumberSequence
	local pk = peak or 0
	return ns(0, 1, inT or 0.12, pk, 0.55, math.min(1, pk + 0.25), 1, 1)
end

-- v5: the "deeper" pass (see Config.Look). Called on every emitter, Beam and Trail before it is parented.
local function deepen(o: any)
	local L = C.Look
	o.LightEmission *= L.Emission
	o.Brightness *= L.Bright
	local k = {}
	for _, p in o.Transparency.Keypoints do
		local v = math.clamp(p.Value, 0, 1) ^ L.Opacity
		table.insert(k, NumberSequenceKeypoint.new(p.Time, v, math.min(p.Envelope, v, 1 - v)))
	end
	o.Transparency = NumberSequence.new(k)
end

local function runtimeFolder(): Folder
	local f = workspace:FindFirstChild("SamuraiVFX_Runtime")
	if not f then
		f = Instance.new("Folder")
		f.Name = "SamuraiVFX_Runtime"
		f.Parent = workspace
	end
	return f :: Folder
end

-- every emitter starts disabled (we only use :Emit), unlit, and with the given props
local function emitter(parent: Instance, name: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.LightInfluence = 0
	e.Rate = 0
	for k, v in props do
		(e :: any)[k] = v
	end
	deepen(e)
	local K = C.K
	local sz = {}
	for i, p in e.Size.Keypoints do sz[i] = NumberSequenceKeypoint.new(p.Time, p.Value * K, p.Envelope * K) end
	e.Size = NumberSequence.new(sz)
	e.Speed = NumberRange.new(e.Speed.Min * K, e.Speed.Max * K)
	e.Acceleration *= K
	e.Parent = parent
	return e
end

local function anchoredPart(cf: CFrame, name: string, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = cf
	p.Parent = parent or runtimeFolder()
	return p
end

local function rootOf(model: Model): BasePart
	return (model:FindFirstChild("root", true) or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")) :: BasePart
end

local function groundBelow(pos: Vector3, ignore: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return workspace:Raycast(pos + Vector3.new(0, 20, 0), Vector3.new(0, -80, 0), params)
end

----------------------------------------------------------------- blade (trail + charge)
-- Creates attachments, trails and charge emitters on the sword once. Safe to call again.
function VFX.Attach(model: Model)
	local hand = model:FindFirstChild("handR", true) :: BasePart
	if not hand or hand:FindFirstChild("VFX_BladeTip") then
		return
	end
	local base = Instance.new("Attachment")
	base.Name = "VFX_BladeBase"
	local S = model:GetAttribute("S") or 1
	base.Position = C.BladeBase * S
	base.Parent = hand
	local tip = Instance.new("Attachment")
	tip.Name = "VFX_BladeTip"
	tip.Position = C.BladeTip * S
	tip.Parent = hand
	local mid = Instance.new("Attachment")
	mid.Name = "VFX_BladeMid"
	mid.Position = (C.BladeBase + C.BladeTip) / 2 * S
	mid.Parent = hand

	-- two trails: a wide black smear behind, a red-hot one in front
	local function trail(name: string, color: ColorSequence, light: number, bright: number, life: number, width: NumberSequence)
		local t = Instance.new("Trail")
		t.Name = name
		t.Attachment0 = base
		t.Attachment1 = tip
		t.Texture = C.Tex.Trail
		t.TextureMode = Enum.TextureMode.Stretch
		t.Color = color
		t.LightEmission = light
		t.LightInfluence = 0
		t.Brightness = bright
		t.Lifetime = life
		t.MinLength = 0.05
		t.FaceCamera = false
		t.Transparency = ns(0, 0, 0.6, 0.35, 1, 1)
		t.WidthScale = width
		t.Enabled = false
		deepen(t)
		t.Parent = hand
		return t
	end
	trail("VFX_TrailDark", cs(C.Black), 0, 1, 0.28, ns(0, 1, 1, 0.6))
	trail("VFX_TrailRed", ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Hot),
		ColorSequenceKeypoint.new(0.25, C.Red),
		ColorSequenceKeypoint.new(1, C.DeepRed),
	}), 1, 4, 0.18, ns(0, 1, 1, 0.3))

	-- charge (anticipation): black wisps + red embers crawling on the blade
	emitter(mid, "VFX_ChargeSmoke", {
		Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, FlipbookStartRandom = true, FlipbookFramerate = NumberRange.new(2),
		Color = cs(C.Black), LightEmission = 0, Transparency = ns(0, 1, 0.2, 0.25, 1, 1),
		Size = ns(0, 2, 1, 7), Lifetime = NumberRange.new(0.5, 0.8), Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(180, 180), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-60, 60),
		Shape = Enum.ParticleEmitterShape.Box, LockedToPart = true, ZOffset = -0.5,
	})
	emitter(mid, "VFX_ChargeEmbers", {
		Texture = C.Tex.Glow, Color = cs(C.Hot, C.Red), LightEmission = 1, Brightness = 5,
		Size = ns(0, 0.9, 1, 0), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(6, 14),
		SpreadAngle = Vector2.new(180, 180), Drag = 3, ZOffset = 1,
	})
	-- v2: red sparks peeling off the tip while the trail is on (Rate set by SetTrail)
	emitter(tip, "VFX_TipSparks", {
		Texture = C.Tex.Streak, Orientation = Enum.ParticleOrientation.VelocityParallel, Color = cs(C.Hot, C.Red),
		LightEmission = 1, Brightness = 4, Size = ns(0, 0.8, 1, 0), Squash = ns(0, 1.5, 1, 1.5),
		Lifetime = NumberRange.new(0.15, 0.3), Speed = NumberRange.new(10, 30), SpreadAngle = Vector2.new(180, 180), Drag = 4,
	})
	-- v4: pack sparkle flipbook shed from the tip while the trail is on (Rate set by SetTrail)
	emitter(tip, "VFX_TipSpec", {
		Texture = C.Tex.Spec, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Color = cs(C.Hot, C.Red), LightEmission = 0.6, Brightness = 6, Size = ns(0, 0, 0.1, 1.2, 1, 0),
		Lifetime = NumberRange.new(0.4, 0.9), Speed = NumberRange.new(2, 8), SpreadAngle = Vector2.new(180, 180), Drag = 2,
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-200, 200),
	})
	emitter(tip, "VFX_TipGlint", {
		Texture = C.Tex.Glow, Color = cs(C.Hot), LightEmission = 1, Brightness = 8,
		Size = ns(0, 0, 0.15, 9, 1, 0), Lifetime = NumberRange.new(0.25), Speed = NumberRange.new(0), ZOffset = 2,
	})
end

local function bladeFx(model: Model, name: string): any
	local hand = model:FindFirstChild("handR", true)
	return hand and hand:FindFirstChild(name, true)
end

function VFX.Charge(model: Model)
	local s, e, g = bladeFx(model, "VFX_ChargeSmoke"), bladeFx(model, "VFX_ChargeEmbers"), bladeFx(model, "VFX_TipGlint")
	if s then s:Emit(14) end
	if e then e:Emit(24) end
	if g then g:Emit(1) end
end

function VFX.SetTrail(model: Model, on: boolean)
	for _, n in { "VFX_TrailDark", "VFX_TrailRed" } do
		local t = bladeFx(model, n)
		if t then t.Enabled = on end
	end
	local sp = bladeFx(model, "VFX_TipSparks")
	if sp then
		sp.Rate = on and 120 or 0
		sp.Enabled = on
	end
	local sc = bladeFx(model, "VFX_TipSpec")
	if sc then
		sc.Rate = on and 90 or 0
		sc.Enabled = on
	end
end

----------------------------------------------------------------- slash arc
-- A huge crescent (pack flipbook) lying in the swing plane, plus black body + lightning layer.
function VFX.SlashArc(model: Model, tips: { Vector3 }?)
	local root = rootOf(model).CFrame
	local T = tips or C.SwingTips -- SpinSlash passes C.Spin.Tips
	local p1, p2, p3 = root * T[1], root * T[2], root * T[3]
	-- circumcentre of the three tip points = pivot of the swing
	local a, b = p1 - p3, p2 - p3
	local axb = a:Cross(b)
	local centre = p3 + (b * a.Magnitude ^ 2 - a * b.Magnitude ^ 2):Cross(axb) / (2 * axb.Magnitude ^ 2)
	local radius = (p1 - centre).Magnitude
	-- flipped normal: with axb.Unit the crescent drew BEHIND the samurai (tested 2026-11-30); -axb puts it in front
	local normal = -axb.Unit
	-- Front face (-Z) of the part points along the plane normal; EmissionDirection Front + VelocityPerpendicular
	-- makes each particle lie flat in the swing plane.
	local up = (p2 - centre).Unit
	local cf = CFrame.lookAt(centre, centre + normal, up)
	local part = anchoredPart(cf, "VFX_SlashArc")
	local att = Instance.new("Attachment")
	att.Parent = part
	local size = radius * C.ArcSizeMul / C.K
	local flat = {
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Front,
		Speed = NumberRange.new(0.01), SpreadAngle = Vector2.new(0, 0),
		Rotation = NumberRange.new(C.ArcRotation), FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Texture = C.Tex.Slash,
	}
	local function layer(name: string, extra: { [string]: any })
		local props = table.clone(flat)
		for k, v in extra do props[k] = v end
		return emitter(att, name, props)
	end
	local body = layer("ArcBlack", { Color = cs(C.Black), LightEmission = 0, Size = ns(0, size * 1.08, 1, size * 1.15),
		Lifetime = NumberRange.new(0.5), Transparency = ns(0, 0.05, 0.7, 0.2, 1, 1), ZOffset = -1 })
	local red = layer("ArcRed", { Color = cs(C.Red, C.DeepRed), LightEmission = 0.6, Brightness = 3,
		Size = ns(0, size, 1, size * 1.1), Lifetime = NumberRange.new(0.45), Transparency = ns(0, 0, 0.8, 0.1, 1, 1) })
	local core = layer("ArcCore", { Color = cs(C.Hot), LightEmission = 1, Brightness = 4,
		Size = ns(0, size * 0.96, 1, size * 1.04), Lifetime = NumberRange.new(0.3), Transparency = ns(0, 0.2, 1, 1), ZOffset = 1 })
	local zap = layer("ArcLightning", { Texture = C.Tex.Arc, Color = cs(C.Red), LightEmission = 1, Brightness = 8,
		Size = ns(0, size * 0.7, 1, size * 0.7), Lifetime = NumberRange.new(0.35), Rotation = NumberRange.new(-40, 40), ZOffset = 1.5 })
	-- v2: two after-image crescents a few degrees behind, a beat later (reads as a multi-hit slash)
	local ghosts = {}
	for i, rot in { -9, -18 } do
		ghosts[i] = layer("ArcGhost" .. i, { Color = cs(C.Red, C.Black), LightEmission = 0.4, Brightness = 2,
			Rotation = NumberRange.new(C.ArcRotation + rot), Size = ns(0, size * (1 - i * 0.06), 1, size * (1.05 - i * 0.06)),
			Lifetime = NumberRange.new(0.4), Transparency = ns(0, 0.35, 0.7, 0.5, 1, 1), ZOffset = -0.5 })
	end
	body:Emit(1)
	red:Emit(1)
	core:Emit(1)
	zap:Emit(2)
	task.delay(0.035, function() ghosts[1]:Emit(1) end)
	task.delay(0.07, function() ghosts[2]:Emit(1) end)
	Debris:AddItem(part, 1.5)
	return part
end

----------------------------------------------------------------- v2 helpers + layers
local function beamBetween(parent: Instance, a0: Attachment, a1: Attachment, props: { [string]: any }): Beam
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.LightInfluence = 0
	b.Segments = 1
	b.TextureMode = Enum.TextureMode.Stretch
	b.TextureLength = 1
	for k, v in props do
		(b :: any)[k] = v
	end
	deepen(b)
	b.Parent = parent
	return b
end

local function attachAt(parent: BasePart, worldCf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.Parent = parent
	a.WorldCFrame = worldCf
	return a
end

local function tween(obj: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- v3: fade a Beam out smoothly. A NumberSequence can't be tweened, so a NumberValue drives it.
local function fadeBeam(b: Beam, t: number)
	-- v7d: Heartbeat loop, NOT a tween on an unparented NumberValue (that never ran in a live game: beams stuck)
	local kps = b.Transparency.Keypoints
	local t0 = os.clock()
	local conn: RBXScriptConnection
	local function stop()
		if conn.Connected then conn:Disconnect() end
		if b.Parent then b.Enabled = false end -- hard stop: the beam is gone even if a frame was missed
	end
	conn = RunService.Heartbeat:Connect(function()
		if not b.Parent then conn:Disconnect() return end
		local a = math.clamp((os.clock() - t0) / math.max(t, 0.01), 0, 1)
		local k = (1 - math.cos(a * math.pi)) / 2 -- Sine InOut
		local out = {}
		for i, kp in kps do
			out[i] = NumberSequenceKeypoint.new(kp.Time, kp.Value + (1 - kp.Value) * k)
		end
		b.Transparency = NumberSequence.new(out)
		if a >= 1 then stop() end
	end)
	task.delay(t + 0.15, stop)
end

-- The one-frame "cut" line along the swing chord (two tapered beams = a long thin diamond).
function VFX.CutLine(model: Model, tips: { Vector3 }?)
	local root = rootOf(model).CFrame
	local T = tips or C.SwingTips
	local p1, p3 = root * T[1], root * T[3]
	local part = anchoredPart(CFrame.new(p3), "VFX_CutLine")
	local a = attachAt(part, CFrame.new(p1))
	local b = attachAt(part, CFrame.new(p3))
	-- v3: one beam per layer with the soft Glow texture stretched along it = a glowing streak with soft tips
	-- (v2 used two untextured diamonds, which read as a hard flat polygon)
	local beams = {}
	for _, spec in { { C.Red, 11, 0.6 }, { C.Hot, 3, 1 } } do
		table.insert(beams, beamBetween(part, a, b, { Texture = C.Tex.Glow, Color = cs(spec[1]), LightEmission = spec[3],
			Brightness = 3, FaceCamera = true, Width0 = spec[2], Width1 = spec[2] }))
	end
	task.delay(0.05, function()
		for _, bm in beams do
			tween(bm, 0.3, { Width0 = 0, Width1 = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
			fadeBeam(bm, 0.3)
		end
	end)
	Debris:AddItem(part, 0.5)
	return part
end

-- Manga impact frame: white flash frame, then red/black frame, black silhouette, speed lines, FOV punch.
-- Client only, and only when this player's camera is near the impact.
function VFX.ImpactFrame(model: Model?, at: Vector3)
	local player = Players.LocalPlayer
	local cam = workspace.CurrentCamera
	if not C.ImpactFrame or not player or not cam or not RunService:IsRunning() then
		return
	end
	if (cam.CFrame.Position - at).Magnitude > C.ShakeRange then
		return
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "VFX_ImpactCC"
	-- v3: softer grade (v2: 0.55, 0.8, -1 = a harsh white frame)
	cc.Brightness, cc.Contrast, cc.Saturation = 0.22, 0.35, -0.5
	cc.Parent = cam
	local gui = Instance.new("ScreenGui")
	gui.Name = "VFX_ImpactGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	local vp = cam.ViewportSize
	local sp = cam:WorldToViewportPoint(at)
	local lines = Instance.new("ImageLabel")
	lines.BackgroundTransparency = 1
	lines.Image = C.Tex.SpeedLines
	lines.ImageColor3 = C.Black
	lines.ImageTransparency = 0.35
	lines.AnchorPoint = Vector2.new(0.5, 0.5)
	lines.Position = UDim2.fromOffset(sp.X, sp.Y)
	local side = math.max(vp.X, vp.Y) * 2.2
	lines.Size = UDim2.fromOffset(side, side)
	lines.Parent = gui
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")
	local hl: Highlight? = nil
	if model then
		local h = Instance.new("Highlight")
		h.FillColor, h.FillTransparency = Color3.new(0, 0, 0), 0.2
		h.OutlineColor, h.OutlineTransparency = C.Hot, 0.2
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Parent = model
		hl = h
	end
	local fov = cam.FieldOfView
	tween(cam, 0.05, { FieldOfView = fov - 6 }, Enum.EasingStyle.Sine)
	task.delay(0.045, function() -- frame B: red + black
		tween(cc, 0.05, { Brightness = -0.05, Contrast = 0.6, TintColor = Color3.fromRGB(255, 130, 130) }, Enum.EasingStyle.Sine)
		tween(lines, 0.05, { ImageColor3 = C.Red }, Enum.EasingStyle.Sine)
		if hl then tween(hl, 0.05, { OutlineColor = C.Red }, Enum.EasingStyle.Sine) end
	end)
	task.delay(0.11, function()
		if hl then
			tween(hl, 0.25, { FillTransparency = 1, OutlineTransparency = 1 }, Enum.EasingStyle.Sine)
			Debris:AddItem(hl, 0.3)
		end
		tween(cc, 0.35, { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }, Enum.EasingStyle.Sine)
		tween(lines, 0.35, { ImageTransparency = 1, Size = UDim2.fromOffset(side * 1.25, side * 1.25) }, Enum.EasingStyle.Sine)
		tween(cam, 0.45, { FieldOfView = fov }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		Debris:AddItem(cc, 0.45)
		Debris:AddItem(gui, 0.45)
	end)
end

-- Red light pillar shooting up from the impact (two camera-facing beams: red glow + hot core).
local function lightPillar(g: Vector3, folder: Instance)
	local part = anchoredPart(CFrame.new(g), "VFX_Pillar", folder)
	local a0 = attachAt(part, CFrame.new(g))
	local a1 = attachAt(part, CFrame.new(g + Vector3.new(0, C.PillarHeight, 0)))
	local glow = beamBetween(part, a0, a1, { Texture = C.Tex.Glow, Color = cs(C.Red, C.DeepRed), LightEmission = 0.5, Brightness = 2,
		FaceCamera = true, Width0 = 0, Width1 = 0, Transparency = ns(0, 0, 0.7, 0.3, 1, 1) })
	-- v3: the core also uses the soft Glow texture (v2: untextured = hard-edged bar)
	local core = beamBetween(part, a0, a1, { Texture = C.Tex.Glow, Color = cs(C.Hot), LightEmission = 1, Brightness = 4,
		FaceCamera = true, Width0 = 0, Width1 = 0, Transparency = ns(0, 0, 0.6, 0.4, 1, 1) })
	tween(glow, 0.1, { Width0 = 16 * C.K, Width1 = 7 * C.K }, Enum.EasingStyle.Sine)
	tween(core, 0.08, { Width0 = 6 * C.K, Width1 = 2 * C.K }, Enum.EasingStyle.Sine)
	task.delay(0.1, function()
		tween(glow, 0.5, { Width0 = 3, Width1 = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		tween(core, 0.3, { Width0 = 0, Width1 = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		fadeBeam(glow, 0.5)
		fadeBeam(core, 0.3)
	end)
end

-- Vertical jagged shockwave wall: a ring of Beams whose attachments race outward (red wall + black wall behind).
local function shockWall(g: Vector3, folder: Instance)
	local part = anchoredPart(CFrame.new(g), "VFX_ShockWall", folder)
	local n, H = C.WallSegments, C.WallHeight
	local function ring(radius: number, color: Color3, light: number, delay: number, life: number)
		local beams = {}
		for i = 0, n - 1 do
			local t0, t1 = i / n * math.pi * 2, (i + 1) / n * math.pi * 2
			local d0, d1 = Vector3.new(math.cos(t0), 0, math.sin(t0)), Vector3.new(math.cos(t1), 0, math.sin(t1))
			local tangent = (d1 - d0).Unit
			-- attachment X along the segment, Y up: the beam's Width then stands vertical (tested)
			local function at(d: Vector3, r: number)
				return CFrame.fromMatrix(g + d * r + Vector3.new(0, H / 2, 0), tangent, Vector3.yAxis)
			end
			local a0 = attachAt(part, at(d0, 2))
			local a1 = attachAt(part, at(d1, 2))
			local b = beamBetween(part, a0, a1, { Texture = C.Tex.Wall, Color = cs(color), LightEmission = light,
				Brightness = 1.5, FaceCamera = false, Width0 = H, Width1 = H, Transparency = ns(0, 0.15, 1, 0.15) })
			b.Enabled = false
			table.insert(beams, { b = b, a0 = a0, a1 = a1, c0 = at(d0, radius), c1 = at(d1, radius) })
		end
		task.delay(delay, function()
			for _, s in beams do
				s.b.Enabled = true
				-- v3: Quart Out = fast burst that glides to a stop; fade out instead of switching off
				tween(s.a0, life, { WorldCFrame = s.c0 }, Enum.EasingStyle.Quart)
				tween(s.a1, life, { WorldCFrame = s.c1 }, Enum.EasingStyle.Quart)
				tween(s.b, life, { Width0 = H * 0.35, Width1 = H * 0.35 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
			end
			task.delay(life * 0.3, function()
				for _, s in beams do fadeBeam(s.b, life * 0.8) end
			end)
		end)
	end
	ring(C.WallRadius, C.Red, 0.6, 0, 0.55)
	ring(C.WallRadius * 0.85, C.Black, 0, 0.04, 0.65)
end

-- Ground split racing forward from the impact with rock spikes erupting along it in sequence.
local function fissure(g: Vector3, forward: Vector3, hit: RaycastResult, folder: Instance)
	local f = Vector3.new(forward.X, 0, forward.Z)
	if f.Magnitude < 0.01 then return end
	f = f.Unit
	local right = f:Cross(Vector3.yAxis)
	local L = C.FissureLength
	local part = anchoredPart(CFrame.new(g), "VFX_Fissure", folder)
	local lift = Vector3.new(0, 0.25, 0)
	-- attachment X along the split, Y sideways: Width lies flat on the ground
	local function flat(p: Vector3) return CFrame.fromMatrix(p + lift, f, right) end
	local layers = {}
	for _, spec in { { C.Black, 0, 13 * C.K, 0.3 }, { C.DeepRed, 0.5, 8 * C.K, 0.1 }, { C.Red, 0.8, 4 * C.K, 0 } } do
		local a0 = attachAt(part, flat(g))
		local a1 = attachAt(part, flat(g))
		local b = beamBetween(part, a0, a1, { Texture = C.Tex.Fissure, Color = cs(spec[1]), LightEmission = spec[2],
			Brightness = 2, FaceCamera = false, Width0 = spec[3], Width1 = spec[3] * 0.3, Transparency = ns(0, spec[4], 1, spec[4]) })
		tween(a1, 0.3, { WorldCFrame = flat(g + f * L) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
		table.insert(layers, b)
	end
	task.delay(C.Aftermath.Fade, function()
		for _, b in layers do tween(b, C.Aftermath.Len, { Width0 = 0, Width1 = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In); fadeBeam(b, C.Aftermath.Len) end
	end)
	-- one dust + one spark emitter that we move to each spike and Emit there
	local mover = attachAt(part, CFrame.new(g))
	local dust = emitter(mover, "SpikeDust", { Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, FlipbookStartRandom = true, FlipbookFramerate = NumberRange.new(1),
		Color = cs(C.Dust), Size = ns(0, 3, 0.3, 8, 1, 12), Transparency = ns(0, 0.55, 0.15, 0.4, 0.6, 0.65, 1, 1), Lifetime = NumberRange.new(1, 1.8),
		Speed = NumberRange.new(8, 18), SpreadAngle = Vector2.new(70, 70), Drag = 3, Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-20, 20), Acceleration = Vector3.new(0, 4, 0) })
	local sparks = emitter(mover, "SpikeSparks", { Texture = C.Tex.Streak, Orientation = Enum.ParticleOrientation.VelocityParallel,
		Color = cs(C.Hot, C.Red), LightEmission = 1, Brightness = 5, Size = ns(0, 0.9, 0.6, 0.6, 1, 0), Squash = ns(0, 2, 1, 2), Transparency = ns(0, 0, 0.7, 0.2, 1, 1),
		Lifetime = NumberRange.new(0.25, 0.5), Speed = NumberRange.new(40, 80), SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, -60, 0), Drag = 4 })
	local rng = Random.new()
	local col = hit.Instance:IsA("BasePart") and (hit.Instance :: BasePart).Color or Color3.fromRGB(90, 85, 85)
	for i = 1, C.Spikes do
		local k = i / C.Spikes
		task.delay(0.02 + k * 0.2, function()
			local pos = g + f * (6 + k * (L - 6)) + right * rng:NextNumber(-2.5, 2.5)
			local s = (1.15 - k * 0.55) * 0.8 * C.K
			local size = Vector3.new(rng:NextNumber(3, 5) * s, rng:NextNumber(8, 13) * s, rng:NextNumber(3, 5) * s)
			local spike = Instance.new("WedgePart")
			spike.Name = "VFX_Spike"
			spike.Anchored, spike.CanCollide, spike.CanQuery, spike.CanTouch = true, false, false, false
			spike.Material = Enum.Material.Slate -- v3: natural rock, not the stud-plastic floor
			spike.Color = col:Lerp(Color3.fromRGB(30, 22, 22), 0.55)
			spike.Size = size
			local final = CFrame.lookAt(pos, pos + f) * CFrame.Angles(math.rad(rng:NextNumber(-25, 10)), math.rad(rng:NextNumber(-40, 40)),
				math.rad(rng:NextNumber(-20, 20))) * CFrame.new(0, size.Y * 0.3, 0)
			spike.CFrame = final * CFrame.new(0, -size.Y, 0)
			spike.Parent = folder
			tween(spike, 0.16, { CFrame = final }, Enum.EasingStyle.Quart)
			mover.WorldPosition = pos + Vector3.new(0, 3, 0) -- v4: lifted, big puffs cut by the floor showed a straight edge
			dust:Emit(6)
			sparks:Emit(8)
			task.delay(C.Aftermath.Fade + k * 0.1, function()
				tween(spike, C.Aftermath.Len, { CFrame = final * CFrame.new(0, -size.Y * 1.3, 0), Transparency = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			end)
		end)
	end
end

-- Dark speed streaks shooting out flat along the ground (12 attachments, one per 30 degrees).
local function groundStreaks(g: Vector3, folder: Instance)
	local part = anchoredPart(CFrame.new(g + Vector3.new(0, 0.6, 0)), "VFX_Streaks", folder)
	for i = 0, 11 do
		local a = Instance.new("Attachment")
		a.CFrame = CFrame.Angles(0, i * math.pi / 6, 0)
		a.Parent = part
		local black = emitter(a, "StreakBlack", { Texture = C.Tex.Streak, Orientation = Enum.ParticleOrientation.VelocityParallel,
			EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(12, 2), Speed = NumberRange.new(80, 140), Drag = 4,
			Lifetime = NumberRange.new(0.3, 0.5), Size = ns(0, 1.2, 0.5, 0.9, 1, 0), Squash = ns(0, 3.5, 1, 3.5), Color = cs(C.Black),
			Transparency = ns(0, 0.35, 0.5, 0.5, 1, 1) })
		local red = emitter(a, "StreakRed", { Texture = C.Tex.Streak, Orientation = Enum.ParticleOrientation.VelocityParallel,
			EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(12, 4), Speed = NumberRange.new(90, 160), Drag = 4,
			Lifetime = NumberRange.new(0.25, 0.45), Size = ns(0, 0.8, 0.5, 0.6, 1, 0), Squash = ns(0, 3, 1, 3), Color = cs(C.Hot, C.Red),
			Transparency = ns(0, 0, 0.6, 0.3, 1, 1),
			LightEmission = 1, Brightness = 4, ZOffset = 1 })
		black:Emit(3)
		red:Emit(3)
	end
end

-- v4: the shockwave the way the example pack builds it: spinning wind flipbooks (fade in + out), a ring of dust
-- puffs rolling outward (organic edge instead of a perfect circle) and glitter sparkles. Replaces the v2 Beam wall
-- and the flat ring sprites, which read as a stiff cloth cylinder / hard circle outline.
local function windBurst(g: Vector3, folder: Instance)
	local part = anchoredPart(CFrame.new(g + Vector3.new(0, 3, 0)), "VFX_Wind", folder)
	local att = Instance.new("Attachment")
	att.Parent = part
	local base = { Orientation = Enum.ParticleOrientation.VelocityParallel, SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(0.01), Rotation = NumberRange.new(-180, 180), FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		LightEmission = 0, ZOffset = 1 }
	local function w(name: string, extra: { [string]: any }): ParticleEmitter
		local pr = table.clone(base)
		for k, v in extra do pr[k] = v end
		return emitter(att, name, pr)
	end
	local windRed = w("WindRed", { Texture = C.Tex.Wind, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		Color = cs(C.Red, C.DeepRed), LightEmission = 0.4, Brightness = 3, Size = ease(28, 44), Transparency = fadeInOut(0.1, 0.08),
		Lifetime = NumberRange.new(0.55, 0.7), RotSpeed = NumberRange.new(140, 200) })
	local windDark = w("WindDark", { Texture = C.Tex.Wind2, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		Color = cs(C.Black), Size = ease(22, 36), Transparency = fadeInOut(0.3, 0.1), Lifetime = NumberRange.new(0.6, 0.8),
		RotSpeed = NumberRange.new(-220, -160), ZOffset = 0.5 })
	local spec = emitter(att, "Sparkle", { Texture = C.Tex.Spec, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Color = cs(C.Hot, C.Red), LightEmission = 0.6, Brightness = 6,
		Size = ns(0, 0, 0.1, 1.6, 0.5, 1.1, 1, 0), Lifetime = NumberRange.new(0.5, 1.4), Speed = NumberRange.new(15, 55),
		SpreadAngle = Vector2.new(180, 180), Drag = 3, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-200, 200),
		Acceleration = Vector3.new(0, -8, 0), ZOffset = 2 })
	-- 16 attachments around the impact, each pushing a few dust puffs out along the ground
	local ring = anchoredPart(CFrame.new(g + Vector3.new(0, 1.5, 0)), "VFX_PuffRing", folder)
	local rng = Random.new()
	for i = 0, 15 do
		local a = Instance.new("Attachment")
		a.CFrame = CFrame.Angles(0, i * math.pi / 8 + rng:NextNumber(-0.1, 0.1), 0)
		a.Parent = ring
		local e = emitter(a, "Puff", { Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot, FlipbookStartRandom = true, FlipbookFramerate = NumberRange.new(2),
			EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(14, 6), Speed = NumberRange.new(45, 75), Drag = 3.5,
			Color = cs(C.Dust), Size = ease(3, 13), Transparency = fadeInOut(0.3, 0.1), Lifetime = NumberRange.new(0.9, 1.4),
			Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-40, 40), Acceleration = Vector3.new(0, 3, 0) })
		e:Emit(3)
	end
	-- v4c: no "Burst" layer here (v4b used the pack Flare texture as a big 8x8 flipbook -> pink square, MISTAKES 22)
	windRed:Emit(3)
	windDark:Emit(2)
	spec:Emit(70)
	task.delay(0.08, function() windRed:Emit(2) end)
end

----------------------------------------------------------------- ground slam
local function shake(at: Vector3)
	local player = Players.LocalPlayer
	local cam = workspace.CurrentCamera
	if not player or not cam or not RunService:IsRunning() then
		return
	end
	local dist = (cam.CFrame.Position - at).Magnitude
	if dist > C.ShakeRange then
		return
	end
	local power = 2.4 * (1 - dist / C.ShakeRange)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > 0.5 then
			conn:Disconnect()
			return
		end
		local k = power * (1 - t / 0.5) ^ 2
		cam.CFrame = cam.CFrame * CFrame.new(math.noise(t * 40, 1) * k, math.noise(t * 40, 2) * k, 0)
			* CFrame.Angles(0, 0, math.noise(t * 40, 3) * k * 0.03)
	end)
end

local function spawnRocks(ground: RaycastResult, centre: Vector3, parent: Instance)
	local mat = ground.Material
	local col = ground.Instance:IsA("BasePart") and (ground.Instance :: BasePart).Color or Color3.fromRGB(90, 85, 85)
	local rng = Random.new()
	local rings = { { n = C.Rocks, r = C.RockRadius, s = 1 }, { n = math.floor(C.Rocks * 0.6), r = C.RockRadius * 0.55, s = 0.6 } }
	local ignore = { parent }
	for _, ring in rings do
		for i = 1, ring.n do
			local ang = (i / ring.n) * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
			local pos = centre + Vector3.new(math.cos(ang), 0, math.sin(ang)) * ring.r * rng:NextNumber(0.9, 1.1)
			local hit = groundBelow(pos, ignore)
			if hit then -- skip rocks over empty space (no floating rocks)
				local size = Vector3.new(rng:NextNumber(4, 7), rng:NextNumber(3, 6), rng:NextNumber(4, 7)) * ring.s * C.K
				local rock = Instance.new("Part")
				rock.Name = "VFX_Rock"
				rock.Anchored = true
				rock.CanCollide = false
				rock.CanQuery = false
				rock.CanTouch = false
				rock.Material = Enum.Material.Slate -- v3 (v2 copied the stud floor = blocky plastic)
				rock.Color = col:Lerp(Color3.fromRGB(30, 22, 22), 0.5)
				rock.Size = size
				-- face the centre, tilted outward like the ground was pushed up
				local look = CFrame.lookAt(hit.Position, Vector3.new(centre.X, hit.Position.Y, centre.Z))
				local up = look * CFrame.Angles(math.rad(rng:NextNumber(25, 45)), 0, math.rad(rng:NextNumber(-12, 12)))
				local final = up * CFrame.new(0, size.Y * 0.25, 0)
				rock.CFrame = final * CFrame.new(0, -size.Y, 0)
				rock.Parent = ignore[1]
				table.insert(ignore, rock)
				-- v3: rise with Quart Out (no Back overshoot pop); the outer ring follows the inner one a beat later
				TweenService:Create(rock, TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, ring.s == 1 and 0.04 or 0),
					{ CFrame = final }):Play()
				task.delay(C.Aftermath.Fade + rng:NextNumber(0, 0.12), function()
					TweenService:Create(rock, TweenInfo.new(C.Aftermath.Len, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
						{ CFrame = final * CFrame.new(0, -size.Y * 1.2, 0), Size = size * 0.6, Transparency = 1 }):Play()
				end)
				Debris:AddItem(rock, 4.2)
			end
		end
	end
end

local function spawnChunks(centre: Vector3, col: Color3, mat: Enum.Material, parent: Instance)
	local rng = Random.new()
	for i = 1, 14 do
		local p = Instance.new("Part")
		p.Name = "VFX_Chunk"
		p.Size = Vector3.new(rng:NextNumber(0.8, 2.2), rng:NextNumber(0.8, 2.2), rng:NextNumber(0.8, 2.2))
		p.Material = Enum.Material.Slate
		p.Color = col:Lerp(Color3.fromRGB(30, 22, 22), 0.55)
		p.CanQuery = false
		p.CanTouch = false
		p.CFrame = CFrame.new(centre + Vector3.new(rng:NextNumber(-3, 3), 2, rng:NextNumber(-3, 3)))
			* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), rng:NextNumber(0, 6))
		if i % 3 == 0 then -- v2: every 3rd chunk is molten and leaves a red streak
			p.Material = Enum.Material.Neon
			p.Color = C.DeepRed
			local a0 = Instance.new("Attachment"); a0.Position = Vector3.new(0, 0.4, 0); a0.Parent = p
			local a1 = Instance.new("Attachment"); a1.Position = Vector3.new(0, -0.4, 0); a1.Parent = p
			local tr = Instance.new("Trail")
			tr.Attachment0, tr.Attachment1 = a0, a1
			tr.Color = cs(C.Red, C.DeepRed)
			tr.LightEmission, tr.LightInfluence, tr.Lifetime = 0.8, 0, 0.3
			tr.WidthScale = ns(0, 1, 1, 0)
			tr.Transparency = ns(0, 0.1, 1, 1)
			deepen(tr)
			tr.Parent = p
		end
		p.Parent = parent
		local dir = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit
		p.AssemblyLinearVelocity = dir * rng:NextNumber(25, 55) + Vector3.new(0, rng:NextNumber(45, 80), 0)
		p.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-15, 15), rng:NextNumber(-15, 15), rng:NextNumber(-15, 15))
		task.delay(2, function()
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Sine), { Transparency = 1, Size = p.Size * 0.3 }):Play()
			end
		end)
		Debris:AddItem(p, 2.7)
	end
end

-- Ground slam centred on `at` (any point near the ground). Returns the effect folder.
-- `forward` (optional) = the way the samurai faces: the ground split races that way.
function VFX.Slam(at: Vector3, ignore: { Instance }?, forward: Vector3?)
	local folder = Instance.new("Folder")
	folder.Name = "VFX_Slam"
	folder.Parent = runtimeFolder()
	local hit = groundBelow(at, ignore or {})
	local g = hit and hit.Position or at
	local cf = CFrame.new(g + Vector3.new(0, 0.2, 0))

	-- one invisible part; Box shape spreads the "area" emitters over 30x30 studs
	local part = anchoredPart(cf, "VFX_SlamCore", folder)
	part.Size = Vector3.new(30 * C.K, 1, 30 * C.K)
	local att = Instance.new("Attachment")
	att.Parent = part
	-- flash sits 7 studs up: a camera-facing sprite that touches the floor shows a hard straight edge
	local flashAtt = Instance.new("Attachment")
	flashAtt.Position = Vector3.new(0, 7, 0)
	flashAtt.Parent = part
	local flat = { Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(0.01), SpreadAngle = Vector2.new(0, 0) }
	local function on(parent: Instance, name: string, props: { [string]: any }, extra: { [string]: any }?)
		local p = table.clone(props)
		if extra then for k, v in extra do p[k] = v end end
		return emitter(parent, name, p)
	end

	-- 1 flash (white core + red bloom)
	local flashHot = on(flashAtt, "FlashHot", { Texture = C.Tex.Glow, Color = cs(C.Hot), LightEmission = 1, Brightness = 6,
		Size = ns(0, 5, 0.15, 22, 0.5, 26, 1, 28), Transparency = ns(0, 0, 0.3, 0.2, 0.7, 0.65, 1, 1), Lifetime = NumberRange.new(0.3),
		Speed = NumberRange.new(0), ZOffset = 3 })
	local flashRed = on(flashAtt, "FlashRed", { Texture = C.Tex.Glow, Color = cs(C.Red), LightEmission = 0.3, Brightness = 4,
		Size = ns(0, 14, 0.25, 46, 1, 52), Transparency = ns(0, 0.15, 0.4, 0.5, 1, 1), Lifetime = NumberRange.new(0.55),
		Speed = NumberRange.new(0), ZOffset = 2 })
	-- 2 flat shockwave rings on the ground (red fast, black slower behind it)
	local ringRed = on(att, "RingRed", flat, { Texture = C.Tex.Ring, Color = cs(C.Red, C.DeepRed), LightEmission = 0.5, Brightness = 2,
		Size = ns(0, 4, 0.2, 45, 0.6, 70, 1, 80), Transparency = ns(0, 0, 0.4, 0.2, 0.8, 0.75, 1, 1), Lifetime = NumberRange.new(0.7) })
	local ringBlack = on(att, "RingBlack", flat, { Texture = C.Tex.Ring, Color = cs(C.Black), LightEmission = 0,
		Size = ns(0, 4, 0.25, 36, 0.7, 56, 1, 62), Transparency = ns(0, 0.2, 0.5, 0.45, 1, 1), Lifetime = NumberRange.new(0.95) })
	-- 3 glowing cracks + black scorch that stay on the ground
	local scorch = on(att, "Scorch", flat, { Texture = C.Tex.Glow, Color = cs(C.Black), LightEmission = 0,
		Size = ns(0, 40, 1, 40), Transparency = ns(0, 0.05, C.Aftermath.Fade / (C.Aftermath.Fade + C.Aftermath.Len), 0.2, 1, 1),
		Lifetime = NumberRange.new(C.Aftermath.Fade + C.Aftermath.Len) })
	local cracks = on(att, "Cracks", flat, { Texture = C.Tex.Cracks, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Hot), ColorSequenceKeypoint.new(0.06, C.Red), ColorSequenceKeypoint.new(1, C.DeepRed) }),
		LightEmission = 0.5, Brightness = 1.6, Size = ns(0, 30, 0.08, 46, 1, 46), Transparency = ns(0, 0, C.Aftermath.Fade / (C.Aftermath.Fade + C.Aftermath.Len), 0.2, 1, 1),
		Lifetime = NumberRange.new(C.Aftermath.Fade + C.Aftermath.Len), Rotation = NumberRange.new(0, 360) })
	-- 4 sparks: stretched streaks flying up and out
	local sparks = on(att, "Sparks", { Texture = C.Tex.Streak, Orientation = Enum.ParticleOrientation.VelocityParallel,
		EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(75, 75), Speed = NumberRange.new(60, 120),
		Drag = 5, Acceleration = Vector3.new(0, -70, 0), Lifetime = NumberRange.new(0.3, 0.9),
		Size = ns(0, 1.4, 0.6, 0.9, 1, 0), Squash = ns(0, 2, 1, 2), Transparency = ns(0, 0, 0.7, 0.2, 1, 1), Color = cs(C.Hot, C.Red), LightEmission = 1, Brightness = 7, ZOffset = 1 })
	-- 5 lightning cracks jumping around the impact (pack Arc flipbook)
	local zaps = on(part, "Zaps", { Texture = C.Tex.Arc, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Shape = Enum.ParticleEmitterShape.Box,
		Color = cs(C.Red), LightEmission = 1, Brightness = 5, Size = ns(0, 14, 1, 18), Transparency = ns(0, 0, 0.6, 0.3, 1, 1), Lifetime = NumberRange.new(0.3, 0.45),
		Speed = NumberRange.new(0), Rotation = NumberRange.new(-180, 180), ZOffset = 2 })
	-- 6 dust ring rolling outward + black smoke column
	local dust = on(att, "Dust", { Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, FlipbookStartRandom = true, FlipbookFramerate = NumberRange.new(1),
		EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(88, 88), Speed = NumberRange.new(35, 60), Drag = 3.5,
		Color = cs(C.Dust), LightEmission = 0, Size = ns(0, 5, 0.3, 15, 1, 24), Transparency = ns(0, 0.5, 0.12, 0.35, 0.6, 0.6, 1, 1),
		Lifetime = NumberRange.new(1.6, 2.6), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-20, 20), ZOffset = -1,
		Acceleration = Vector3.new(0, 4, 0) })
	local column = on(att, "SmokeColumn", { Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, FlipbookStartRandom = true, FlipbookFramerate = NumberRange.new(1),
		EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(20, 20), Speed = NumberRange.new(10, 26), Drag = 1.2,
		Color = cs(C.Black), LightEmission = 0, Size = ns(0, 6, 0.4, 16, 1, 24), Transparency = ns(0, 0.5, 0.15, 0.35, 0.6, 0.6, 1, 1),
		Acceleration = Vector3.new(0, 5, 0), Lifetime = NumberRange.new(1.8, 2.8), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-40, 40), ZOffset = -0.5 })
	-- 7 embers floating up for a while
	local embers = on(part, "Embers", { Texture = C.Tex.Glow, Shape = Enum.ParticleEmitterShape.Box,
		EmissionDirection = Enum.NormalId.Top, Speed = NumberRange.new(8, 24), SpreadAngle = Vector2.new(30, 30), Drag = 1,
		Acceleration = Vector3.new(0, 6, 0), Lifetime = NumberRange.new(1.5, 3), Size = ns(0, 0.6, 0.5, 0.45, 1, 0),
		Transparency = ns(0, 0, 0.8, 0.3, 1, 1),
		Color = cs(C.Hot, C.Red), LightEmission = 1, Brightness = 6, ZOffset = 1 })

	flashHot:Emit(1)
	flashRed:Emit(1)
	-- v4: ringRed / ringBlack are no longer emitted (hard circle outline); windBurst's puff ring does that job
	scorch:Emit(1)
	cracks:Emit(1)
	sparks:Emit(110)
	zaps:Emit(4)
	task.delay(0.12, function() zaps:Emit(2) end)
	dust:Emit(44)
	column:Emit(18)
	embers:Emit(60)

	-- 8 red light pulse
	local light = Instance.new("PointLight")
	light.Color = C.Red
	light.Range = 60
	light.Brightness = 0
	light.Shadows = false
	light.Parent = part
	TweenService:Create(light, TweenInfo.new(0.06, Enum.EasingStyle.Sine), { Brightness = 5 }):Play()
	task.delay(0.07, function()
		TweenService:Create(light, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { Brightness = 0 }):Play()
	end)

	-- 9 crater rocks + flying chunks (copy the ground's look)
	if hit then
		spawnRocks(hit, g, folder)
		local col = hit.Instance:IsA("BasePart") and (hit.Instance :: BasePart).Color or Color3.fromRGB(90, 85, 85)
		spawnChunks(g, col, hit.Material, folder)
	end
	-- 10 camera shake (only on a player's client)
	shake(g)
	-- v2 layers: light pillar, jagged shock wall, ground split + spikes, flat speed streaks, aftershock rings
	lightPillar(g, folder)
	windBurst(g, folder) -- v4 (v2/v3: shockWall = 24-Beam cylinder, read as a stiff cloth)
	groundStreaks(g, folder)
	if hit and forward then
		fissure(g, forward, hit, folder)
	end
	task.delay(0.22, function() dust:Emit(10) end)
	Debris:AddItem(folder, 4.8)
	return folder
end

----------------------------------------------------------------- full sequence
-- Call when the Slash animation starts. `late` = seconds already passed (network delay), 0 if unknown.
----------------------------------------------------------------- SFX (v6)
-- One SoundGroup for every samurai sound: compressor (punch, everything sits together) + low-end EQ (weight).
local function sfxGroup(): SoundGroup
	local SS = game:GetService("SoundService")
	local g = SS:FindFirstChild("SamuraiSFX") :: SoundGroup
	if not g then
		g = Instance.new("SoundGroup")
		g.Name = "SamuraiSFX"
		g.Volume = 1
		local comp = Instance.new("CompressorSoundEffect")
		comp.Threshold, comp.Ratio, comp.Attack, comp.Release, comp.GainMakeup = -18, 4, 0.005, 0.3, 5
		comp.Priority = 1
		comp.Parent = g
		local eq = Instance.new("EqualizerSoundEffect")
		eq.LowGain, eq.MidGain, eq.HighGain = 5, -2, 1
		eq.Priority = 2
		eq.Parent = g
		g.Parent = SS
	end
	return g
end

-- Plays Config.Sfx[key] at a world position. skip = start this far into the file, so its peak lands on a frame.
function VFX.Sfx(key: string, at: Vector3, skip: number?, vol: number?)
	local d = C.Sfx[key]
	if not d then
		return
	end
	local a = Instance.new("Attachment")
	a.Name = "VFX_Sfx_" .. key
	a.Position = at -- Terrain sits at the origin, so local = world
	a.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. d.Id
	s.Volume = d.Vol * (vol or 1)
	s.PlaybackSpeed = 1 + (math.random() - 0.5) * 0.06 -- +-3 %: repeats never sound copy-pasted
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 40
	s.RollOffMaxDistance = 500
	s.SoundGroup = sfxGroup()
	s.Parent = a
	s.TimePosition = skip or 0
	s:Play()
	s.Ended:Once(function() a:Destroy() end)
	Debris:AddItem(a, 8)
end

-- riser whose hard stop lands `lead` seconds from now (on Impact)
function VFX.Riser(model: Model, lead: number)
	VFX.Sfx("Riser", rootOf(model).Position + Vector3.new(0, 10, 0), math.max(0, C.Sfx.Riser.Len - lead))
end

-- the "boom": layered so it is heavy AND detailed: boom + sub punch + tonal blast + steel ring + rock breaking
function VFX.ImpactSfx(at: Vector3)
	VFX.Sfx("Boom", at)
	VFX.Sfx("Sub", at)
	VFX.Sfx("Blast", at)
	VFX.Sfx("Ring", at)
	task.delay(0.05, function() VFX.Sfx("Rock", at) end)
end

-- v7c: run a schedule on the CLIP's clock (AnimationTrack.TimePosition = what the player sees), not os.clock.
-- os.clock drifted from the body: server hitstop, network lag and the track's replication start made layers fire
-- early/late. Falls back to os.clock until the track is found, and keeps the last offset after the track ends.
local function clipSchedule(model: Model, clip: string, late: number?)
	local anims = model:FindFirstChild("Anims")
	local animObj = anims and anims:FindFirstChild(clip)
	local id = animObj and (animObj :: Animation).AnimationId
	local ctrl = model:FindFirstChildOfClass("AnimationController")
	local animator = ctrl and ctrl:FindFirstChildOfClass("Animator")
	local t0 = os.clock() - (late or 0)
	local offset: number? = nil
	local track: AnimationTrack? = nil
	local events = {}
	local function now(): number
		local guess = if offset then os.clock() + offset else os.clock() - t0
		if animator and id and not (track and track.IsPlaying) then
			track = nil
			for _, tr in (animator :: Animator):GetPlayingAnimationTracks() do
				-- a stale track from the last cycle would be far ahead of our guess: ignore it
				if tr.Animation and tr.Animation.AnimationId == id and tr.TimePosition < guess + 1 then track = tr break end
			end
		end
		if track and track.IsPlaying and track.TimePosition > 0 then
			offset = track.TimePosition - os.clock()
			return track.TimePosition
		end
		return guess
	end
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local t = now()
		local left = 0
		for _, e in events do
			if not e.done then
				if t >= e.t then
					e.done = true
					task.spawn(e.fn)
				else
					left += 1
				end
			end
		end
		if left == 0 and #events > 0 then conn:Disconnect() end
	end)
	task.delay(12, function() if conn.Connected then conn:Disconnect() end end)
	return function(t: number, fn: () -> ())
		table.insert(events, { t = t, fn = fn })
	end
end

----------------------------------------------------------------- v7 detail layers
-- small layers start 0-2 frames apart so they never look machine-clean
local function jitter(fn: () -> ())
	task.delay(math.random() * 0.033, fn)
end

-- the swing circle through the three tip points (same maths as SlashArc); th3 = signed angle p1 -> p3 via p2
local function swingCircle(model: Model, tips: { Vector3 }?)
	local root = rootOf(model).CFrame
	local T = tips or C.SwingTips
	local p1, p2, p3 = root * T[1], root * T[2], root * T[3]
	local a, b = p1 - p3, p2 - p3
	local axb = a:Cross(b)
	local centre = p3 + (b * a.Magnitude ^ 2 - a * b.Magnitude ^ 2):Cross(axb) / (2 * axb.Magnitude ^ 2)
	local u = (p1 - centre).Unit
	local w = axb.Unit:Cross(u)
	local function ang(p: Vector3): number
		local d = p - centre
		return math.atan2(d:Dot(w), d:Dot(u)) % (2 * math.pi)
	end
	local t2, t3 = ang(p2), ang(p3)
	local th3 = if t2 < t3 then t3 else t3 - 2 * math.pi
	return centre, (p1 - centre).Magnitude, u, w, th3
end

-- v7: crisp white-hot edge riding the crescent (thin core + red sheath + dark residue). The tail (start of the swing)
-- burns out first, the head (impact end) last, so the line "erodes" into dark wisps like hand-animated slashes.
function VFX.EdgeLine(model: Model, tips: { Vector3 }?)
	if not C.V7.Edge then return end
	local centre, r, u, w, th3 = swingCircle(model, tips)
	local part = anchoredPart(CFrame.new(centre), "VFX_EdgeLine")
	local N = 16
	local atts, rad = {}, { 1.0, 1.0, 0.94 }
	for layer = 1, 3 do
		atts[layer] = {}
		for i = 0, N do
			local th = th3 * i / N
			local p = centre + (u * math.cos(th) + w * math.sin(th)) * r * rad[layer]
			atts[layer][i] = attachAt(part, CFrame.new(p))
		end
	end
	local W = C.V7.EdgeWidth
	local spec = {
		{ Color = cs(C.Hot), LightEmission = 1, Brightness = 7, w = W, fade = 0.16, z = 2, tr = 0 },
		{ Color = cs(C.Red, C.DeepRed), LightEmission = 0.9, Brightness = 4, w = W * 4, fade = 0.24, z = 1, tr = 0.3 },
		{ Color = cs(C.Black), LightEmission = 0, Brightness = 1, w = W * 7, fade = 0.55, z = -1, tr = 0.55, late = 0.12 },
	}
	for layer = 1, 2 do -- v7b: layer 3 (black residue) dropped, read as a stone arch
		local s = spec[layer]
		for i = 1, N do
			local k0, k1 = (i - 1) / N, i / N -- thin tail -> thick head
			local b = beamBetween(part, atts[layer][i - 1], atts[layer][i], {
				Texture = "", Color = s.Color, LightEmission = s.LightEmission, Brightness = s.Brightness,
				Width0 = s.w * (0.15 + 0.85 * k0), Width1 = s.w * (0.15 + 0.85 * k1), FaceCamera = true,
				Transparency = ns(0, s.tr, 1, s.tr), ZOffset = s.z,
			})
			task.delay((s.late or 0) + 0.1 + k0 * 0.2, function() fadeBeam(b, s.fade * 1.4) end)
		end
	end
	-- dark wisps left behind along the tail
	for i = 8, N - 1, 2 do
		local e = emitter(atts[3][i], "EdgeWisp", { Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			FlipbookStartRandom = true, FlipbookFramerate = NumberRange.new(2), Color = cs(C.Black), LightEmission = 0,
			Size = ns(0, 5, 1, 14), Lifetime = NumberRange.new(0.6, 1.0), Speed = NumberRange.new(3, 7),
			SpreadAngle = Vector2.new(180, 180), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-60, 60),
			Transparency = ns(0, 0.4, 0.6, 0.6, 1, 1), Drag = 2 })
		task.delay(i / N * 0.14, function() e:Emit(2) end)
	end
	-- sparks thrown along the swing tangent at the head and the middle
	for _, f in { 1, 0.55 } do
		local th = th3 * f
		local p = centre + (u * math.cos(th) + w * math.sin(th)) * r
		local tan = (u * -math.sin(th) + w * math.cos(th)) * math.sign(th3)
		local a = attachAt(part, CFrame.lookAt(p, p + tan))
		local e = emitter(a, "EdgeSparks", { Texture = C.Tex.Streak, Orientation = Enum.ParticleOrientation.VelocityParallel,
			EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(16, 16), Speed = NumberRange.new(90, 190),
			Lifetime = NumberRange.new(0.2, 0.45), Size = ns(0, 1.1, 1, 0), Color = cs(C.Hot, C.Red), LightEmission = 1,
			Brightness = 6, Drag = 3, Acceleration = Vector3.new(0, -90, 0), Transparency = ns(0, 0, 1, 1) })
		local n = math.floor(C.V7.Sparks * f)
		jitter(function() e:Emit(math.ceil(n / 2)) end)
		task.delay(0.04, function() e:Emit(math.floor(n / 2)) end)
	end
	Debris:AddItem(part, 1.6)
end

-- v7: energy pulled INTO the blade before the swing (the sword "absorbs" power; reads as anticipation)
function VFX.Absorb(model: Model)
	local R = C.V7.Absorb
	local mid = model:FindFirstChild("VFX_BladeMid", true) :: Attachment
	if R <= 0 or not mid then return end
	local ball = anchoredPart(CFrame.new(mid.WorldPosition), "VFX_Absorb")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * R * 2
	local life = 0.35
	local base = { Shape = Enum.ParticleEmitterShape.Sphere, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward, Speed = NumberRange.new(R / life), Lifetime = NumberRange.new(life),
		LockedToPart = true } -- v7c: particles ride with the ball, the ball rides with the blade
	local function make(name: string, extra: { [string]: any })
		local p = table.clone(base)
		for k, v in extra do p[k] = v end
		return emitter(ball, name, p)
	end
	local streaks = make("AbsorbStreak", { Texture = C.Tex.Streak, Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = ns(0, 1.2, 0.6, 3.2, 1, 0.4), Color = cs(C.Red, C.Hot), LightEmission = 1, Brightness = 5,
		Transparency = ns(0, 1, 0.35, 0, 1, 0.2) })
	local wisps = make("AbsorbWisp", { Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			FlipbookStartRandom = true, FlipbookFramerate = NumberRange.new(2), Size = ns(0, 9, 1, 2), Color = cs(C.Black), LightEmission = 0,
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-120, 120), Transparency = ns(0, 1, 0.4, 0.45, 1, 0.9) })
	jitter(function() streaks:Emit(28) end)
	task.delay(0.05, function() streaks:Emit(18) end)
	jitter(function() wisps:Emit(7) end)
	local follow = RunService.Heartbeat:Connect(function()
		if mid.Parent and ball.Parent then ball.CFrame = CFrame.new(mid.WorldPosition) end
	end)
	task.delay(life + 0.3, function() follow:Disconnect() end)
	Debris:AddItem(ball, life + 0.3)
end

-- v7: the hit: four-point star glint + flare line, ink splat on the ground, speed lines racing ahead
function VFX.V7Impact(at: Vector3, forward: Vector3, ignore: { Instance }?)
	local V = C.V7
	local fwd = Vector3.new(forward.X, 0, forward.Z)
	fwd = if fwd.Magnitude > 0.01 then fwd.Unit else Vector3.zAxis
	local hit = groundBelow(at + Vector3.new(0, 8, 0), ignore or {})
	local g = hit and hit.Position or at
	local folder = Instance.new("Folder")
	folder.Name = "VFX_V7Impact"
	folder.Parent = runtimeFolder()
	if V.Star > 0 then
		local sp = anchoredPart(CFrame.new(g + Vector3.new(0, 7, 0)), "StarGlint", folder)
		local a = Instance.new("Attachment")
		a.Parent = sp
		for i, rot in { 0, 45 } do
			local s = V.Star * (i == 1 and 1 or 0.55)
			emitter(a, "Star" .. i, { Texture = C.Tex.Star, Color = cs(C.Hot), LightEmission = 1, Brightness = 9,
				Size = ns(0, s * 0.2, 0.18, s, 1, 0), Lifetime = NumberRange.new(i == 1 and 0.22 or 0.18),
				Speed = NumberRange.new(0), Rotation = NumberRange.new(rot), Transparency = ns(0, 0, 0.7, 0.1, 1, 1),
				ZOffset = 3 }):Emit(1)
		end
		local right = fwd:Cross(Vector3.yAxis)
		local c = g + Vector3.new(0, 7, 0)
		local a0 = attachAt(sp, CFrame.new(c - right * V.Star * 0.9))
		local a1 = attachAt(sp, CFrame.new(c + right * V.Star * 0.9))
		local flare = beamBetween(sp, a0, a1, { Texture = C.Tex.Glow, Color = cs(C.Hot), LightEmission = 1, Brightness = 6,
			Width0 = 2.2, Width1 = 2.2, FaceCamera = true, Transparency = ns(0, 1, 0.5, 0, 1, 1), ZOffset = 3 })
		fadeBeam(flare, 0.22)
	end
	if V.Ink > 0 then
		local up = hit and hit.Normal or Vector3.yAxis
		local cf = CFrame.lookAt(g + up * 0.06, g + up * 0.06 + fwd, up) * CFrame.Angles(0, math.rad(V.InkRot), 0)
			* CFrame.new(0, 0, -V.Ink * 0.18)
		local plate = anchoredPart(cf, "InkSplat", folder)
		plate.Size = Vector3.new(V.Ink * 0.4, 0.05, V.Ink * 0.4)
		local d = Instance.new("Decal")
		d.Face = Enum.NormalId.Top
		d.Texture = C.Tex.Ink
		d.Color3 = C.Black
		d.Transparency = 1
		d.Parent = plate
		tween(plate, 0.12, { Size = Vector3.new(V.Ink, 0.05, V.Ink) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
		tween(d, 0.06, { Transparency = 0.08 })
		task.delay(C.Aftermath.Fade, function() tween(d, C.Aftermath.Len, { Transparency = 1 }, Enum.EasingStyle.Sine) end)
	end
	for _ = 1, V.SpeedLines do
		jitter(function()
			local side = fwd:Cross(Vector3.yAxis)
			local dir = (CFrame.fromAxisAngle(Vector3.yAxis, math.rad((math.random() - 0.5) * 26)) * fwd).Unit
			local start = g + side * (math.random() - 0.5) * 22 + dir * math.random(4, 14) + Vector3.new(0, 0.4, 0)
			local len = math.random(45, 115)
			local sp = anchoredPart(CFrame.new(start), "SpeedLine", folder)
			local a0 = Instance.new("Attachment")
			a0.Parent = sp
			local a1 = Instance.new("Attachment")
			a1.Parent = sp
			local b = beamBetween(sp, a0, a1, { Texture = C.Tex.Glow, Color = cs(C.Hot, C.Red), LightEmission = 1,
				Brightness = 5, Width0 = math.random() * 0.6 + 0.4, Width1 = 0.1, FaceCamera = true,
				Transparency = ns(0, 0, 0.7, 0.3, 1, 1) })
			tween(a1, 0.09, { Position = dir * len }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
			task.delay(0.06, function() fadeBeam(b, 0.3) end)
		end)
	end
	Debris:AddItem(folder, C.Aftermath.Fade + C.Aftermath.Len + 0.4)
end

function VFX.PlaySlash(model: Model, late: number?)
	VFX.Attach(model)
	local at = clipSchedule(model, "Slash", late) -- v7c
	at(C.Time.Charge, function() VFX.Charge(model) end)
	at(C.Time.Impact - C.SfxRiserLead, function() VFX.Riser(model, C.SfxRiserLead) end)
	at(C.Time.SwingStart, function()
		VFX.SetTrail(model, true)
		VFX.Sfx("Whoosh", rootOf(model).Position + Vector3.new(0, 10, 0), 0.62) -- peak 0.72 s lands at 1.0 s
	end)
	at(C.Time.Arc, function() VFX.SlashArc(model); VFX.EdgeLine(model) end)
	at(0.42, function() VFX.Absorb(model) end) -- v7: pulled in while the sword rises to hasso
	at(0.64, function() VFX.Absorb(model) end) -- v7: second pull lands in the hitch
	at(C.Time.Impact, function()
		local root = rootOf(model).CFrame
		local hitAt = root * C.SwingTips[3]
		VFX.CutLine(model)
		VFX.Slam(hitAt, { model }, root.LookVector)
		VFX.V7Impact(hitAt, root.LookVector, { model })
		VFX.ImpactFrame(model, hitAt)
		VFX.ImpactSfx(hitAt)
	end)
	at(C.Time.TrailOff, function() VFX.SetTrail(model, false) end)
end

----------------------------------------------------------------- SpinSlash
-- One crescent (the same pack Slash flipbook as the arc) lying FLAT in the horizontal plane around the body at blade
-- height, turned `angle` degrees. Emitted several times during the turn so the crescents chase the blade round.
function VFX.SpinRing(model: Model, angle: number, lift: number?, tilt: number?)
	local root = rootOf(model).CFrame
	local S = C.Spin
	local centre = root.Position + Vector3.new(0, S.RingHeight + (lift or 0), 0)
	-- part front (-Z) points straight up = plane normal; LookVector as "up" just fixes the 0-degree direction
	-- tilted ~8 degrees: a normal EXACTLY along world Y renders nothing with VelocityPerpendicular (MISTAKES 23)
	-- spin v2: alternate rings tilt the other way (0.14 / -0.2) so the stack reads as a messy whirl, not a stiff disc
	local normal = (Vector3.yAxis + root.LookVector * (tilt or 0.14)).Unit
	local part = anchoredPart(CFrame.lookAt(centre, centre + normal, root.LookVector), "VFX_SpinRing")
	local att = Instance.new("Attachment")
	att.Parent = part
	local size = S.RingRadius * S.RingSizeMul
	local flat = {
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Front,
		Speed = NumberRange.new(0.01), SpreadAngle = Vector2.new(0, 0),
		Rotation = NumberRange.new(S.RingRotSign * angle + S.RingRotOffset),
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Texture = C.Tex.Slash,
	}
	local function layer(name: string, extra: { [string]: any })
		local props = table.clone(flat)
		for k, v in extra do props[k] = v end
		return emitter(att, name, props)
	end
	layer("SpinBlack", { Color = cs(C.Black), LightEmission = 0, Size = ease(size * 1.0, size * 1.12), Lifetime = NumberRange.new(0.45),
		Transparency = ns(0, 0.15, 0.6, 0.3, 1, 1), ZOffset = -1 }):Emit(1)
	layer("SpinRed", { Color = cs(C.Red, C.DeepRed), LightEmission = 0.6, Brightness = 3, Size = ease(size * 0.94, size * 1.06),
		Lifetime = NumberRange.new(0.4), Transparency = ns(0, 0.05, 0.75, 0.2, 1, 1) }):Emit(1)
	layer("SpinCore", { Color = cs(C.Hot), LightEmission = 1, Brightness = 4, Size = ease(size * 0.9, size), Lifetime = NumberRange.new(0.25),
		Transparency = ns(0, 0.3, 1, 1), ZOffset = 1 }):Emit(1)
	Debris:AddItem(part, 1)
	return part
end

-- spin v4: GRAND RED BLADE AURA from the owner's pack (SwordQJ + red Torii). Clean = few strong layers with one job
-- each, built once on the sword and switched by SetAura; AuraBurst adds a one-shot flare at the start of the turn.
--   core    = pack energy Beam (scrolling) base->tip, bright red, + wider second scroll layer the other way
--   shadow  = wider black Beam behind (contrast: red reads hot only against dark)
--   flames  = pack realistic flame flipbook (R_FlameQJ) along 4 points, VelocityParallel, NOT locked -> while the
--             blade swings they stretch into a ring of fire behind it
--   blaze   = one big soft pack aura flipbook (Aura QJ 8x8) round the middle of the blade, locked (the silhouette)
--   bolts   = red Torii lightning flipbooks at the middle and the tip
--   gleam   = pack 4-point star (two crossed emitters) at the tip + pack Spec sparkles shed into the air
--   ribbon  = long red Trail (0.45 s)
local AURA_TEX = {
	Flow = "rbxassetid://123177801567250", -- Torii beam, energy band (scroll)
	Flow2 = "rbxassetid://117809209991084", -- Torii beam, wide soft band (scroll)
	Flame = "rbxassetid://92253957385247", -- R_FlameQJ (4x4)
	Blaze = "rbxassetid://76171677527846", -- Torii "Aura" QJ (8x8)
	Bolt1 = "rbxassetid://14367526987", -- Torii Lightning_1 (4x4)
	Bolt2 = "rbxassetid://105543100939924", -- Torii Lightning_3 (4x4)
	Star = "rbxassetid://119645012596917", -- SwordQJ tip star "1 (2)"
	Spec = "rbxassetid://96605483794754", -- SwordQJ Spec (8x8)
}
local AURA_RED = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 28, 38)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(225, 12, 28)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 0, 14)),
})
local function ensureAura(hand: BasePart)
	if hand:FindFirstChild("VFX_AuraGlow") then
		return
	end
	local base = hand:FindFirstChild("VFX_BladeBase") :: Attachment
	local tip = hand:FindFirstChild("VFX_BladeTip") :: Attachment
	local function beam(name: string, tex: string, color: ColorSequence, light: number, w0: number, w1: number,
		tr: NumberSequence, z: number, len: number, speed: number)
		local b = Instance.new("Beam")
		b.Name = name
		b.Attachment0 = base
		b.Attachment1 = tip
		b.Texture = tex
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureLength = len
		b.TextureSpeed = speed
		b.FaceCamera = true
		b.Color = color
		b.LightEmission = light
		b.LightInfluence = 0
		b.Brightness = light >= 1 and 2 or 3
		b.Width0 = w0
		b.Width1 = w1
		b.Transparency = tr
		b.ZOffset = z
		b.Segments = 10
		b.Enabled = false
		deepen(b)
		b.Parent = hand
	end
	beam("VFX_AuraDark", C.Tex.Glow, cs(C.Black), 0, 16, 22, ns(0, 0.75, 0.5, 0.5, 1, 0.8), -2, 20, 0)
	beam("VFX_AuraGlow", C.Tex.Glow, AURA_RED, 1, 7, 10, ns(0, 0.2, 0.5, 0, 1, 0.15), 3, 6, 0)
	beam("VFX_AuraFlow", AURA_TEX.Flow2, AURA_RED, 0.8, 14, 20, ns(0, 0.35, 0.5, 0.2, 1, 0.4), 2, 9, 0.6)
	local ribbon = Instance.new("Trail")
	ribbon.Name = "VFX_TrailAura"
	ribbon.Attachment0 = base
	ribbon.Attachment1 = tip
	ribbon.Texture = C.Tex.Trail
	ribbon.TextureMode = Enum.TextureMode.Stretch
	ribbon.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Hot),
		ColorSequenceKeypoint.new(0.15, C.Red),
		ColorSequenceKeypoint.new(1, C.DeepRed),
	})
	ribbon.LightEmission = 0.9
	ribbon.LightInfluence = 0
	ribbon.Brightness = 4
	ribbon.Lifetime = 0.45
	ribbon.MinLength = 0.05
	ribbon.FaceCamera = false
	ribbon.Transparency = ns(0, 0.05, 0.5, 0.45, 1, 1)
	ribbon.WidthScale = ns(0, 1.25, 1, 0.25)
	ribbon.Enabled = false
	deepen(ribbon)
	ribbon.Parent = hand
	for i, t in { 0.15, 0.32, 0.5, 0.66, 0.83, 1.0 } do -- v4c: 6 points = the whole blade burns
		local a = Instance.new("Attachment")
		a.Name = "VFX_Aura" .. i
		a.Position = C.BladeBase:Lerp(C.BladeTip, t)
		a.Parent = hand
		emitter(a, "VFX_AuraFlame", { Texture = AURA_TEX.Flame, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Orientation = Enum.ParticleOrientation.VelocityParallel,
			Color = AURA_RED, LightEmission = 0.65, Brightness = 8, Size = ns(0, 2.5, 0.3, 8, 1, 4),
			Squash = ns(0, -0.6, 0.3, 0, 1, 0.6), Transparency = fadeInOut(0.05, 0.1),
			Lifetime = NumberRange.new(0.3, 0.55), Speed = NumberRange.new(3, 9), SpreadAngle = Vector2.new(25, 25),
			EmissionDirection = Enum.NormalId.Top, Acceleration = Vector3.new(0, 10, 0), Drag = 2, ZOffset = 1.5 })
		if i == 2 or i == 5 then
			emitter(a, "VFX_AuraBlaze", { Texture = AURA_TEX.Blaze, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
				FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Color = AURA_RED, LightEmission = 0.6, Brightness = 6,
				Size = ns(0, 26, 1, 34), Transparency = ns(0, 1, 0.2, 0.4, 0.7, 0.55, 1, 1),
				Lifetime = NumberRange.new(0.6, 0.8), Speed = NumberRange.new(0), Rotation = NumberRange.new(-20, 20),
				LockedToPart = true, ZOffset = -0.5 })
		end
		if i == 3 or i == 6 then
			emitter(a, "VFX_AuraZap", { Texture = i == 3 and AURA_TEX.Bolt1 or AURA_TEX.Bolt2,
				FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
				Color = AURA_RED, LightEmission = 1, Brightness = 10, Size = ns(0, 7, 1, 9), Transparency = ns(0, 0, 1, 0),
				Lifetime = NumberRange.new(0.15, 0.3), Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360),
				LockedToPart = true, ZOffset = 2 })
		end
		if i == 6 then
			for _, r in { 0, 90 } do
				emitter(a, "VFX_AuraStar", { Texture = AURA_TEX.Star, Color = cs(C.Hot, C.Red), LightEmission = 1,
					Brightness = 12, Size = ns(0, 0, 1, 4.5), Squash = ns(0, -0.9, 0.8, 0.8, 1, -3),
					Transparency = ns(0, 1, 0.5, 0, 1, 1), Lifetime = NumberRange.new(0.2, 0.3), Speed = NumberRange.new(0),
					Rotation = NumberRange.new(r), LockedToPart = true, ZOffset = 3 })
			end
		end
		if i >= 4 then
			emitter(a, "VFX_AuraSpec", { Texture = AURA_TEX.Spec, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
				FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Color = cs(C.Hot, C.Red), LightEmission = 0.5,
				Brightness = 8, Size = ns(0, 0, 0.1, 0.9, 1, 0), Lifetime = NumberRange.new(0.45, 1.1),
				Speed = NumberRange.new(2, 11), SpreadAngle = Vector2.new(180, 180), Drag = 3,
				Rotation = NumberRange.new(0, 360), ZOffset = 4 })
		end
	end
end

local AURA_RATE = { VFX_AuraFlame = 22, VFX_AuraBlaze = 3, VFX_AuraZap = 6, VFX_AuraStar = 10, VFX_AuraSpec = 26 }
function VFX.SetAura(model: Model, on: boolean)
	VFX.Attach(model)
	local hand = model:FindFirstChild("handR", true) :: BasePart
	if not hand then
		return
	end
	ensureAura(hand)
	for _, d in hand:GetDescendants() do
		if d.Name == "VFX_AuraGlow" or d.Name == "VFX_AuraDark" or d.Name == "VFX_AuraFlow" or d.Name == "VFX_TrailAura" then
			d.Enabled = on
		elseif AURA_RATE[d.Name] then
			d.Rate = on and AURA_RATE[d.Name] or 0
			d.Enabled = on
		end
	end
end

-- one-shot flare on top of the running aura: the blade "ignites" (start of the turn, top hitch before the chop)
local AURA_BURST = { VFX_AuraFlame = 10, VFX_AuraBlaze = 2, VFX_AuraZap = 3, VFX_AuraStar = 2, VFX_AuraSpec = 25 }
function VFX.AuraBurst(model: Model)
	VFX.SetAura(model, true)
	local hand = model:FindFirstChild("handR", true) :: BasePart
	for _, d in hand:GetDescendants() do
		if d:IsA("ParticleEmitter") and AURA_BURST[d.Name] then
			d:Emit(AURA_BURST[d.Name])
		end
	end
end

-- spin v2: the "grand" layer. A whirlwind of the pack Wind flipbooks (red + black) facing the camera around the body,
-- spinning the same way as the boss, plus 12 tangential streams of sparkles and a ground dust swirl. It is emitted in
-- bursts for `len` seconds and deliberately covers about half of the body during the fastest part of the turn, the way
-- action games hide the in-between frames of a spin behind the effect. No clean circle anywhere.
function VFX.SpinVortex(model: Model, len: number)
	local S = C.Spin
	local root = rootOf(model).CFrame
	local hit = groundBelow(root.Position, { model })
	local gy = hit and hit.Position.Y or root.Position.Y
	-- the boss pivots on its left foot, so the body swings ~15 studs off the root: follow the chest, not the root
	local chest = model:FindFirstChild("chest", true) or rootOf(model)
	local function centreXZ(): (number, number)
		local c = chest.Position
		return c.X, c.Z
	end
	local cx, cz = centreXZ()
	local folder = Instance.new("Folder")
	folder.Name = "VFX_SpinVortex"
	folder.Parent = runtimeFolder()
	local core = anchoredPart(CFrame.new(cx, gy + S.VortexHeight, cz), "VFX_VortexCore", folder)
	local att = Instance.new("Attachment")
	att.Parent = core
	local whirlRed = emitter(att, "WhirlRed", { Texture = C.Tex.Wind, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Color = cs(C.Red, C.DeepRed), LightEmission = 0.45, Brightness = 3,
		Size = ease(44, 80), Transparency = fadeInOut(0.05, 0.08), Lifetime = NumberRange.new(0.4, 0.55),
		Speed = NumberRange.new(0.01), Rotation = NumberRange.new(-180, 180), RotSpeed = NumberRange.new(-520, -380), ZOffset = 3 })
	local whirlDark = emitter(att, "WhirlDark", { Texture = C.Tex.Wind2, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Color = cs(C.Black), LightEmission = 0,
		Size = ease(38, 70), Transparency = fadeInOut(0.2, 0.1), Lifetime = NumberRange.new(0.45, 0.6),
		Speed = NumberRange.new(0.01), Rotation = NumberRange.new(-180, 180), RotSpeed = NumberRange.new(-460, -320), ZOffset = 2 })
	-- small white-hot whirl in the middle: the "glow" accent (kept small, colour rule in SKILL.md)
	local whirlHot = emitter(att, "WhirlHot", { Texture = C.Tex.Wind, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Color = cs(C.Hot, C.Red), LightEmission = 0.9, Brightness = 5,
		Size = ease(18, 34), Transparency = fadeInOut(0.25, 0.1), Lifetime = NumberRange.new(0.25, 0.35),
		Speed = NumberRange.new(0.01), Rotation = NumberRange.new(-180, 180), RotSpeed = NumberRange.new(-700, -560), ZOffset = 4 })
	-- streams: attachments on a ring, each firing along the tangent (sideways) and slightly up -> reads as rotation
	local ring = anchoredPart(CFrame.new(cx, gy, cz), "VFX_VortexRing", folder)
	local rng = Random.new()
	local streams, dust = {}, {}
	for i = 0, 11 do
		local a = i * math.pi / 6
		local y = 4 + (i % 3) * 9 + rng:NextNumber(-2, 2)
		local sa = Instance.new("Attachment")
		-- on the ring, Front (-Z) turned 90 degrees = along the tangent, pitched 8 degrees up
		sa.CFrame = CFrame.Angles(0, a, 0) * CFrame.new(0, y, -S.VortexRadius) * CFrame.Angles(0, math.rad(-90), 0) * CFrame.Angles(math.rad(8), 0, 0)
		sa.Parent = ring
		table.insert(streams, emitter(sa, "Stream", { Texture = C.Tex.Spec, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot, Color = cs(C.Hot, C.Red), LightEmission = 0.6, Brightness = 6,
			Size = ns(0, 0, 0.1, 3.6, 0.6, 2.4, 1, 0), Lifetime = NumberRange.new(0.35, 0.7), EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.new(10, 18), Speed = NumberRange.new(40, 70), Drag = 3, Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-200, 200), ZOffset = 2 }))
		if i % 2 == 0 then
			local ga = Instance.new("Attachment")
			ga.CFrame = CFrame.Angles(0, a + rng:NextNumber(-0.15, 0.15), 0) * CFrame.new(0, 1.5, -S.VortexRadius * 0.7)
				* CFrame.Angles(0, math.rad(-80), 0)
			ga.Parent = ring
			table.insert(dust, emitter(ga, "Swirl", { Texture = C.Tex.Smoke, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
				FlipbookMode = Enum.ParticleFlipbookMode.OneShot, FlipbookStartRandom = true, EmissionDirection = Enum.NormalId.Front,
				SpreadAngle = Vector2.new(16, 6), Speed = NumberRange.new(30, 55), Drag = 2.5, Color = cs(C.Dust),
				Size = ease(4, 15), Transparency = fadeInOut(0.3, 0.1), Lifetime = NumberRange.new(0.8, 1.2),
				Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-60, -20), Acceleration = Vector3.new(0, 4, 0) }))
		end
	end
	-- bursts: dense in the middle of the turn, thinner at both ends (the whole whirl fades in and out)
	local steps = math.max(1, math.floor(len / 0.06))
	task.spawn(function()
		for k = 0, steps do
			local w = math.sin(k / steps * math.pi) -- 0 -> 1 -> 0
			local x, z = centreXZ() -- follow the swinging body
			core.CFrame = CFrame.new(x, gy + S.VortexHeight, z)
			ring.CFrame = CFrame.new(x, gy, z)
			whirlRed:Emit(1 + math.floor(w * 3))
			whirlDark:Emit(1)
			if w > 0.5 then whirlHot:Emit(1) end
			for _, e in streams do e:Emit(1 + math.floor(w * 2)) end
			if k % 3 == 0 then for _, e in dust do e:Emit(2) end end
			task.wait(0.06)
		end
	end)
	Debris:AddItem(folder, len + 2)
	return folder
end

-- Call when the SpinSlash animation starts (same `late` meaning as PlaySlash).
function VFX.PlaySpinSlash(model: Model, late: number?)
	VFX.Attach(model)
	local S = C.Spin
	local at = clipSchedule(model, "SpinSlash", late) -- v7c
	at(S.Time.Charge, function() VFX.Charge(model) end)
	at(S.Time.TrailOn, function() VFX.SetTrail(model, true) end)
	at(S.Time.Aura, function()
		VFX.SetAura(model, true)
		VFX.Sfx("Ignite", rootOf(model).Position, 0.5) -- v6: peak 1.13 s lands at ~0.9 s
	end) -- v3: the blade burns red from the coil on
	at(S.Time.Charge2 - 0.4, function() VFX.Absorb(model) end) -- v7: energy pulled in before the top hitch
	at(S.Time.Charge2 - 0.18, function() VFX.Absorb(model) end)
	at(S.Time.Charge2, function() VFX.Charge(model); VFX.AuraBurst(model) end) -- v3/v4: charge + aura flare in the top hitch
	at(S.Time.AuraOff, function() VFX.SetAura(model, false) end)
	at(S.Time.Vortex, function()
		VFX.SpinVortex(model, S.Time.VortexLen)
		VFX.AuraBurst(model)
		local p = rootOf(model).Position + Vector3.new(0, 10, 0)
		VFX.Sfx("WhooshBig", p, 0.3) -- v6: peak 0.77 s lands mid-turn (~1.5 s)
		VFX.Sfx("Flame", p)
	end)
	at(S.Time.Impact - C.SfxRiserLead, function() VFX.Riser(model, C.SfxRiserLead) end) -- v4: blade ignites
	for i, t in S.Time.Rings do
		local odd = i % 2 == 1
		at(t, function() VFX.SpinRing(model, S.RingAngles[i], odd and 0 or S.RingLift, odd and 0.14 or -0.2) end)
	end
	at(S.Time.Land, function() -- spin v2: the heavy settle after the overshoot: wind/puff burst round the feet
		local root = rootOf(model).CFrame
		local hit = groundBelow(root.Position, { model })
		local folder = Instance.new("Folder")
		folder.Name = "VFX_SpinLand"
		folder.Parent = runtimeFolder()
		windBurst(hit and hit.Position or root.Position, folder)
		Debris:AddItem(folder, 2.5)
	end)
	at(S.Time.Arc, function()
		VFX.SlashArc(model, S.Tips)
		VFX.EdgeLine(model, S.Tips)
		VFX.Sfx("Whoosh", rootOf(model).Position + Vector3.new(0, 10, 0), 0.67) -- peak on the chop
	end)
	at(S.Time.Impact, function()
		local root = rootOf(model).CFrame
		local hitAt = root * S.Tips[3]
		VFX.CutLine(model, S.Tips)
		VFX.Slam(hitAt, { model }, root.LookVector)
		VFX.V7Impact(hitAt, root.LookVector, { model })
		VFX.ImpactFrame(model, hitAt)
		VFX.ImpactSfx(hitAt)
	end)
	at(S.Time.TrailOff, function() VFX.SetTrail(model, false) end)
end

return VFX
