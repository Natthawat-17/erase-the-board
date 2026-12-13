-- Class skill VFX (★ made by Claude from particles, neon parts, lights and Roblox's built-in particle textures).
-- The server (ClassServer) fires Remotes.ClassFX to EVERY client: (caster, skillId, cframe, duration)
--   timed skills: cframe = the caster's root; the effect follows the caster for `duration` seconds
--   Black Hole  : cframe = the board point (LookVector = the board's front), the hole plays out there
-- Rarer class = bigger effect: Common sparkles -> Uncommon magnet swirl -> Rare lightning -> Epic gold pillar + orbs
-- -> Legendary shockwave, thrusters and screen shake -> Mythic black hole with accretion disk and implosion.
-- Everything is local (smooth, no network cost) and lives in workspace.SkillFX; it is cleaned up when it ends.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local fxRemote = RS:WaitForChild("Remotes"):WaitForChild("ClassFX") :: RemoteEvent
local Sounds = require(RS.Shared.Sounds)
local player = Players.LocalPlayer

local folder = Instance.new("Folder")
folder.Name = "SkillFX"
folder.Parent = workspace

local TEX = {
	spark = "rbxasset://textures/particles/sparkles_main.dds",
	fire = "rbxasset://textures/particles/fire_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
}
local rng = Random.new()

-- helpers ---------------------------------------------------------------------------------------------------------
local function part(props: { [string]: any }, bag: { Instance }?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder
	if bag then
		table.insert(bag, p)
	end
	return p
end

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function cs(a: Color3, b: Color3?): ColorSequence
	return ColorSequence.new(a, b or a)
end
local function ns(...: number): NumberSequence
	local v = { ... }
	if #v == 1 then
		return NumberSequence.new(v[1])
	end
	local keys = {}
	for i, x in v do
		table.insert(keys, NumberSequenceKeypoint.new((i - 1) / (#v - 1), x))
	end
	return NumberSequence.new(keys)
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = TEX.spark
	e.LightEmission = 1
	e.Rate = 0
	e.LockedToPart = false
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

-- one-shot particle burst at a world point
local function burst(at: Vector3, n: number, props: { [string]: any })
	local a = part({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(at) })
	local e = emitter(a, props)
	e:Emit(n)
	Debris:AddItem(a, e.Lifetime.Max + 0.2)
end

local function light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
	return l
end

-- a ring of neon segments lying in the XZ plane of a CFrame; set(cf, radius, transparency)
local function ring(n: number, color: Color3, thick: number, bag: { Instance }?): ((CFrame, number, number) -> (), () -> ())
	local parts = {}
	for i = 1, n do
		parts[i] = part({ Size = Vector3.new(thick, thick, 1), Color = color }, bag)
	end
	local function set(cf: CFrame, r: number, transparency: number)
		local seg = math.max(2 * math.pi * r / n * 1.12, 0.05)
		for i, p in parts do
			p.Size = Vector3.new(thick, thick, seg)
			p.CFrame = cf * CFrame.Angles(0, i / n * 2 * math.pi, 0) * CFrame.new(r, 0, 0)
			p.Transparency = transparency
		end
	end
	local function destroy()
		for _, p in parts do
			p:Destroy()
		end
	end
	return set, destroy
end

-- an expanding, fading shockwave ring
local function shock(cf: CFrame, color: Color3, r0: number, r1: number, t: number, thick: number?, n: number?, delay: number?)
	task.delay(delay or 0, function()
		local set, destroy = ring(n or 32, color, thick or 0.5)
		local t0 = os.clock()
		local conn
		conn = RunService.Heartbeat:Connect(function()
			local k = math.min((os.clock() - t0) / t, 1)
			set(cf, r0 + (r1 - r0) * (1 - (1 - k) ^ 3), k ^ 1.6)
			if k >= 1 then
				conn:Disconnect()
				destroy()
			end
		end)
	end)
end

-- a jagged lightning bolt between two points
local function bolt(a: Vector3, b: Vector3, color: Color3, width: number, life: number)
	local dir = b - a
	local total = dir.Magnitude
	if total < 0.05 then
		return
	end
	local segs = math.clamp(math.floor(total / 1.4), 4, 16)
	local side = dir:Cross(Vector3.yAxis)
	if side.Magnitude < 0.01 then
		side = dir:Cross(Vector3.xAxis)
	end
	side = side.Unit
	local up = dir:Cross(side).Unit
	local jitter = math.min(total * 0.07, 1.3)
	local prev = a
	for i = 1, segs do
		local p = if i == segs then b else a + dir * (i / segs) + (side * rng:NextNumber(-1, 1) + up * rng:NextNumber(-1, 1)) * jitter
		local len = (p - prev).Magnitude
		if len > 0.01 then
			local w = width * (1 - (i - 1) / segs * 0.6) -- thinner towards the end
			local s = part({ Size = Vector3.new(w, w, len), CFrame = CFrame.lookAt((prev + p) / 2, p), Color = color })
			Debris:AddItem(s, life)
		end
		prev = p
	end
end

-- the skill name popping up over the caster
local function popup(adornee: BasePart, text: string, color: Color3, big: number)
	local bb = Instance.new("BillboardGui")
	bb.Adornee = adornee
	bb.Size = UDim2.fromScale(9 * big, 1.8 * big)
	bb.StudsOffset = Vector3.new(0, 3.5 + big, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 250
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.Parent = bb
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Color = Color3.new(0.05, 0.05, 0.1)
	st.Parent = l
	local sc = Instance.new("UIScale")
	sc.Scale = 0.2
	sc.Parent = l
	bb.Parent = folder
	tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(bb, 1.8, { StudsOffset = Vector3.new(0, 5 + big, 0) })
	task.delay(1.3, function()
		tween(l, 0.5, { TextTransparency = 1 })
		tween(st, 0.5, { Transparency = 1 })
	end)
	Debris:AddItem(bb, 1.9)
end

local function highlight(character: Model, color: Color3, fill: number, bag: { Instance })
	local h = Instance.new("Highlight")
	h.Adornee = character
	h.FillColor = color
	h.OutlineColor = color
	h.FillTransparency = fill
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = folder
	table.insert(bag, h)
	return h
end

-- screen shake for this player, if they are close to `at`
local shakeUntil, shakeLen, shakePower = 0, 1, 0
RunService:BindToRenderStep("SkillShake", Enum.RenderPriority.Camera.Value + 1, function()
	local now = os.clock()
	if now < shakeUntil then
		local k = (shakeUntil - now) / shakeLen * shakePower * 0.02
		local cam = workspace.CurrentCamera
		cam.CFrame = cam.CFrame * CFrame.Angles(rng:NextNumber(-k, k), rng:NextNumber(-k, k), rng:NextNumber(-k, k) * 0.5)
	end
end)
local function shake(at: Vector3, range: number, power: number, t: number)
	if C.setting(player, "Shake") == false then -- Settings: Camera Shake off
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local d = (root.Position - at).Magnitude
	if d > range then
		return
	end
	local p = power * (1 - d / range * 0.6)
	if p >= shakePower * math.max(0, shakeUntil - os.clock()) / shakeLen then
		shakePower, shakeLen, shakeUntil = p, t, os.clock() + t
	end
end

-- run fn(t, dt) every frame for dur seconds while the caster is alive; then destroy the bag
local function during(dur: number, character: Model, bag: { Instance }, fn: ((number, number) -> ())?)
	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - t0
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if t >= dur or not character.Parent or not humanoid or humanoid.Health <= 0 then
			conn:Disconnect()
			for _, o in bag do
				if o:IsA("ParticleEmitter") or o:IsA("Trail") then
					o.Enabled = false
					Debris:AddItem(o, 1)
				else
					o:Destroy()
				end
			end
			return
		end
		if fn then
			fn(t, dt)
		end
	end)
end

local function feet(root: BasePart, humanoid: Humanoid): CFrame
	return root.CFrame * CFrame.new(0, -(root.Size.Y / 2 + humanoid.HipHeight) + 0.15, 0)
end

local function attach(parentPart: Instance?, offset: Vector3, bag: { Instance }): Attachment?
	if not parentPart or not parentPart:IsA("BasePart") then
		return nil
	end
	local a = Instance.new("Attachment")
	a.Position = offset
	a.Parent = parentPart
	table.insert(bag, a)
	return a
end

-- the skills ---------------------------------------------------------------------------------------------------------
type Ctx = { character: Model, root: BasePart, humanoid: Humanoid, cf: CFrame, dur: number, bag: { Instance } }
local SKILLS: { [string]: (Ctx) -> () } = {}

-- COMMON  Cleaner / Quick Wipe: cyan sparkle burst, a quick ring and hand trails
SKILLS.QuickWipe = function(x)
	local col = Color3.fromRGB(120, 235, 255)
	popup(x.root, "QUICK WIPE!", col, 1)
	shock(feet(x.root, x.humanoid), col, 1.5, 9, 0.45, 0.35, 24)
	burst(x.root.Position, 35, {
		Color = cs(Color3.new(1, 1, 1), col), Size = ns(0.7, 0), Lifetime = NumberRange.new(0.4, 0.7),
		Speed = NumberRange.new(10, 18), SpreadAngle = Vector2.new(180, 180), Drag = 4,
	})
	for _, hand in { "LeftHand", "RightHand" } do
		local h = x.character:FindFirstChild(hand)
		local a0, a1 = attach(h, Vector3.new(0, 0.45, 0), x.bag), attach(h, Vector3.new(0, -0.45, 0), x.bag)
		if a0 and a1 then
			local tr = Instance.new("Trail")
			tr.Attachment0, tr.Attachment1 = a0, a1
			tr.Color = cs(col, Color3.new(1, 1, 1))
			tr.LightEmission = 1
			tr.Lifetime = 0.25
			tr.Transparency = ns(0.1, 1)
			tr.Parent = h
			table.insert(x.bag, tr)
		end
	end
	local a = attach(x.root, Vector3.zero, x.bag)
	if a then
		table.insert(x.bag, emitter(a, {
			Rate = 14, Color = cs(col), Size = ns(0.35, 0), Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(1, 3),
			SpreadAngle = Vector2.new(180, 180),
		}))
	end
	during(x.dur, x.character, x.bag)
end

-- UNCOMMON  Ink Collector / Ink Magnet: green ink pulled in from all around, a spinning ring at the feet
SKILLS.InkMagnet = function(x)
	local col, col2 = Color3.fromRGB(90, 230, 120), Color3.fromRGB(70, 220, 210)
	popup(x.root, "INK MAGNET!", col, 1.15)
	shock(feet(x.root, x.humanoid), col, 2, 12, 0.5, 0.45, 28)
	local orb = part({ Shape = Enum.PartType.Ball, Size = Vector3.new(18, 18, 18), Transparency = 1 }, x.bag)
	table.insert(x.bag, emitter(orb, {
		Rate = 70, Shape = Enum.ParticleEmitterShape.Sphere, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward, Speed = NumberRange.new(15, 19), Lifetime = NumberRange.new(0.45, 0.55),
		Color = cs(col2, col), Size = ns(0.15, 0.6, 0.1), Transparency = ns(1, 0, 0.2),
	}))
	table.insert(x.bag, light(x.root, col, 14, 2))
	local set, _ = ring(22, col, 0.25, x.bag)
	during(x.dur, x.character, x.bag, function(t)
		orb.CFrame = x.root.CFrame
		set(feet(x.root, x.humanoid) * CFrame.Angles(0, t * 2.5, 0), 4 + math.sin(t * 5) * 0.3, 0.2)
	end)
end

-- RARE  Engineer / Overclock: double shock, lightning strikes, crackling blue electricity on the body
SKILLS.Overclock = function(x)
	local col, col2 = Color3.fromRGB(80, 150, 255), Color3.fromRGB(150, 230, 255)
	popup(x.root, "OVERCLOCK!", col, 1.3)
	local base = feet(x.root, x.humanoid)
	shock(base, col, 2, 15, 0.5, 0.5, 32)
	shock(base, col2, 1, 10, 0.45, 0.3, 28, 0.15)
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		bolt(base.Position + Vector3.new(math.cos(a) * 6, 0, math.sin(a) * 6), x.root.Position, col2, 0.18, 0.15)
	end
	burst(x.root.Position, 40, {
		Color = cs(col2, col), Size = ns(0.4, 0), Lifetime = NumberRange.new(0.2, 0.5), Speed = NumberRange.new(18, 30),
		SpreadAngle = Vector2.new(180, 180), Drag = 6,
	})
	highlight(x.character, col, 0.85, x.bag)
	local l = light(x.root, col, 16, 3)
	table.insert(x.bag, l)
	local a = attach(x.root, Vector3.zero, x.bag)
	if a then
		table.insert(x.bag, emitter(a, {
			Rate = 25, Color = cs(col2), Size = ns(0.25, 0), Lifetime = NumberRange.new(0.12, 0.25), Speed = NumberRange.new(6, 12),
			SpreadAngle = Vector2.new(180, 180),
		}))
	end
	local setA = ring(18, col, 0.22, x.bag)
	local setB = ring(24, col2, 0.15, x.bag)
	local nextBolt = 0
	during(x.dur, x.character, x.bag, function(t)
		local b = feet(x.root, x.humanoid)
		setA(b * CFrame.Angles(0, t * 3, 0), 3.4, 0.15)
		setB(b * CFrame.Angles(0, -t * 4, 0), 4.6, 0.35)
		l.Brightness = 2 + rng:NextNumber() * 2.5
		if t >= nextBolt then
			nextBolt = t + 0.12
			local p = x.root.Position
			bolt(p + rng:NextUnitVector() * 2.4, p + rng:NextUnitVector() * 2.4, col2, 0.1, 0.08)
		end
	end)
end

-- EPIC  Ink Alchemist / Golden Ink: a gold light pillar, purple + gold rings, orbiting gold orbs, rising gold dust
SKILLS.GoldenInk = function(x)
	local gold, purple = Color3.fromRGB(255, 205, 60), Color3.fromRGB(180, 100, 245)
	popup(x.root, "GOLDEN INK!", gold, 1.45)
	local base = feet(x.root, x.humanoid)
	local pillar = part({
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(60, 1, 1), Color = gold, Transparency = 0.1,
		CFrame = CFrame.new(base.Position + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2),
	})
	tween(pillar, 0.7, { Size = Vector3.new(60, 8, 8), Transparency = 1 })
	Debris:AddItem(pillar, 0.75)
	shock(base, purple, 2, 17, 0.6, 0.6, 36)
	shock(base, gold, 1, 13, 0.5, 0.4, 32, 0.12)
	burst(x.root.Position, 60, {
		Color = cs(Color3.fromRGB(255, 250, 200), gold), Size = ns(0.6, 0), Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(8, 22), SpreadAngle = Vector2.new(60, 60), Acceleration = Vector3.new(0, -10, 0),
		EmissionDirection = Enum.NormalId.Top,
	})
	highlight(x.character, gold, 0.8, x.bag)
	table.insert(x.bag, light(x.root, gold, 18, 3))
	local a = attach(x.root, Vector3.new(0, -2, 0), x.bag)
	if a then
		table.insert(x.bag, emitter(a, {
			Rate = 28, Color = cs(gold), Size = ns(0.3, 0.15, 0), Lifetime = NumberRange.new(0.8, 1.4), Speed = NumberRange.new(1, 3),
			SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 7, 0),
		}))
		table.insert(x.bag, emitter(a, {
			Texture = TEX.smoke, Rate = 8, LightEmission = 0.6, Color = cs(purple), Size = ns(2, 4.5),
			Transparency = ns(0.6, 1), Lifetime = NumberRange.new(1, 1.6), Speed = NumberRange.new(0.5, 1.5),
			SpreadAngle = Vector2.new(180, 20), RotSpeed = NumberRange.new(-40, 40),
		}))
	end
	local orbs = {}
	for i = 1, 3 do
		local o = part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), Color = gold }, x.bag)
		light(o, gold, 6, 2)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, 0.3, 0), Vector3.new(0, -0.3, 0)
		a0.Parent, a1.Parent = o, o
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Color = cs(gold, purple)
		tr.LightEmission = 1
		tr.Lifetime = 0.35
		tr.Transparency = ns(0, 1)
		tr.Parent = o
		orbs[i] = o
	end
	during(x.dur, x.character, x.bag, function(t)
		local p = x.root.Position
		for i, o in orbs do
			local ang = t * 3 + i * math.pi * 2 / 3
			o.Position = p + Vector3.new(math.cos(ang) * 3.2, math.sin(t * 2 + i * 2) * 1.2, math.sin(ang) * 3.2)
		end
	end)
end

-- LEGENDARY  Mecha Pilot / Turbo Clean: flash + three shockwaves, screen shake, back thrusters, a spinning energy hoop
SKILLS.TurboClean = function(x)
	local col, hot = Color3.fromRGB(255, 160, 40), Color3.fromRGB(255, 240, 120)
	popup(x.root, "TURBO CLEAN!!", col, 1.65)
	local base = feet(x.root, x.humanoid)
	local flash = light(x.root, hot, 36, 10)
	tween(flash, 0.6, { Brightness = 0 })
	Debris:AddItem(flash, 0.65)
	shock(base, col, 2, 26, 0.65, 0.8, 40)
	shock(base, hot, 1, 18, 0.5, 0.45, 32, 0.1)
	shock(x.root.CFrame * CFrame.Angles(math.pi / 2, 0, 0), col, 1, 9, 0.45, 0.35, 28, 0.05)
	burst(base.Position, 45, {
		Texture = TEX.fire, Color = cs(hot, Color3.fromRGB(255, 80, 20)), Size = ns(2.2, 0.4), Transparency = ns(0, 1),
		Lifetime = NumberRange.new(0.35, 0.6), Speed = NumberRange.new(16, 26), SpreadAngle = Vector2.new(180, 8),
		EmissionDirection = Enum.NormalId.Top, Drag = 3,
	})
	shake(x.root.Position, 50, 1, 0.45)
	highlight(x.character, col, 0.75, x.bag)
	local l = light(x.root, col, 18, 3)
	table.insert(x.bag, l)
	local torso = x.character:FindFirstChild("UpperTorso")
	for _, side in { -0.45, 0.45 } do
		local a = attach(torso, Vector3.new(side, 0, 0.75), x.bag)
		if a then
			table.insert(x.bag, emitter(a, {
				Texture = TEX.fire, Rate = 45, EmissionDirection = Enum.NormalId.Bottom, Speed = NumberRange.new(8, 12),
				Lifetime = NumberRange.new(0.15, 0.3), Size = ns(1.1, 0.2), Color = cs(hot, Color3.fromRGB(255, 70, 20)),
				Transparency = ns(0, 1), SpreadAngle = Vector2.new(8, 8),
			}))
		end
	end
	local a = attach(x.root, Vector3.zero, x.bag)
	if a then
		table.insert(x.bag, emitter(a, {
			Rate = 22, Color = cs(hot, col), Size = ns(0.3, 0), Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(2, 5),
			SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 4, 0),
		}))
	end
	local setH = ring(26, col, 0.3, x.bag)
	during(x.dur, x.character, x.bag, function(t)
		setH(x.root.CFrame * CFrame.Angles(0.35, t * 6, 0.2), 3.1, 0.1)
		l.Brightness = 2.5 + math.sin(t * 20) * 0.8
	end)
end

-- MYTHIC  Void Eraser / Black Hole Erase: a beam to the board, a black hole with a spinning accretion disk pulling
-- ink in, lightning, then an implosion, a white flash and huge shockwaves. Shakes everyone nearby.
SKILLS.BlackHole = function(x)
	local pink, violet, deep = Color3.fromRGB(255, 90, 210), Color3.fromRGB(150, 70, 255), Color3.fromRGB(70, 20, 140)
	local R = C.ClassById.VoidEraser.skill.blackHoleStuds or 24
	local normal = x.cf.LookVector
	local centre = x.cf.Position + normal * 1.5
	local plane = CFrame.lookAt(centre, centre + normal) * CFrame.Angles(math.pi / 2, 0, 0) -- XZ = the board's plane
	local bag: { Instance } = {}

	popup(x.root, "BLACK HOLE ERASE!!!", pink, 2)
	local hl = highlight(x.character, violet, 0.6, bag)
	task.delay(1.2, function()
		hl:Destroy()
	end)

	-- beam from the caster to the hole
	local target = part({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(centre) }, bag)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = x.root, target
	table.insert(bag, a0)
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Color = cs(pink, violet)
	beam.LightEmission = 1
	beam.FaceCamera = true
	beam.Width0, beam.Width1 = 1.2, 3
	beam.Segments = 20
	beam.Parent = target
	for _ = 1, 3 do
		bolt(x.root.Position, centre, pink, 0.2, 0.12)
	end

	-- the hole
	local core = part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), Color = Color3.new(0, 0, 0), Material = Enum.Material.SmoothPlastic, CFrame = CFrame.new(centre) }, bag)
	tween(core, 0.4, { Size = Vector3.new(7, 7, 7) }, Enum.EasingStyle.Back)
	local glow = light(core, violet, 60, 6)
	local rim = ring(30, pink, 0.7, bag)
	local d1 = ring(32, pink, 0.5, bag)
	local d2 = ring(44, violet, 0.45, bag)
	local d3 = ring(56, deep, 0.35, bag)
	local inward = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * R * 2, Transparency = 1, CFrame = plane }, bag)
	emitter(inward, {
		Rate = 180, Shape = Enum.ParticleEmitterShape.Sphere, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward, Speed = NumberRange.new(30, 38), Lifetime = NumberRange.new(0.6, 0.75),
		Color = cs(pink, violet), Size = ns(0.3, 1, 0.1), Transparency = ns(1, 0, 0),
	})
	emitter(inward, {
		Texture = TEX.smoke, Rate = 30, LightEmission = 0.3, Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface, ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Speed = NumberRange.new(25, 30), Lifetime = NumberRange.new(0.75, 0.9), Color = cs(deep), Size = ns(2, 5, 1),
		Transparency = ns(1, 0.4, 0.8), RotSpeed = NumberRange.new(-90, 90),
	})

	local HOLD = 2.1
	local t0 = os.clock()
	local nextBolt = 0
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		local grow = math.min(t / 0.4, 1)
		local shrink = if t > HOLD then math.max(0, 1 - (t - HOLD) / 0.25) else 1
		local k = grow * shrink
		rim(plane * CFrame.Angles(0, t * 6, 0), 4 * k, 0)
		d1(plane * CFrame.Angles(0, t * 5, 0), 8 * k, 0.1)
		d2(plane * CFrame.Angles(0, -t * 3, 0), 14 * k, 0.25)
		d3(plane * CFrame.Angles(0, t * 1.8, 0), (R - 3) * k, 0.45)
		glow.Brightness = 5 + rng:NextNumber() * 4
		beam.Width1 = 3 * math.max(0, 1 - t / 0.8)
		beam.Width0 = 1.2 * math.max(0, 1 - t / 0.8)
		if t < HOLD and t >= nextBolt then
			nextBolt = t + 0.14
			local ang = rng:NextNumber() * math.pi * 2
			local from = (plane * CFrame.new(math.cos(ang) * R, 0, math.sin(ang) * R)).Position
			bolt(from, centre, if rng:NextNumber() < 0.5 then pink else violet, 0.16, 0.08)
		end
		if t > HOLD and shrink == 0 then
			conn:Disconnect()
			for _, o in bag do
				o:Destroy()
			end
			-- implosion -> flash -> shockwaves
			local flash = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Color = Color3.new(1, 1, 1), CFrame = CFrame.new(centre) })
			light(flash, pink, 80, 12)
			tween(flash, 0.55, { Size = Vector3.one * 34, Transparency = 1 })
			Debris:AddItem(flash, 0.6)
			shock(plane, pink, 3, 48, 0.8, 1.3, 56)
			shock(plane, violet, 2, 34, 0.6, 0.9, 44, 0.08)
			shock(plane * CFrame.Angles(math.pi / 2, 0, 0), Color3.new(1, 1, 1), 2, 20, 0.5, 0.5, 36, 0.04)
			burst(centre, 90, {
				Color = cs(Color3.new(1, 1, 1), pink), Size = ns(1, 0), Lifetime = NumberRange.new(0.5, 1),
				Speed = NumberRange.new(30, 60), SpreadAngle = Vector2.new(180, 180), Drag = 3,
			})
			shake(centre, 140, 2.2, 0.6)
		end
	end)
	shake(centre, 140, 0.5, HOLD)
end

-- sounds (3D, at the caster / the hole) -------------------------------------------------------------------------------
local function soundSpot(pos: Vector3): Part
	local p = part({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(pos) })
	Debris:AddItem(p, 8)
	return p
end
local SKILL_SOUNDS: { [string]: (Ctx) -> () } = {
	QuickWipe = function(x)
		Sounds.play("Whoosh", { at = x.root, pitch = 1.3 })
	end,
	InkMagnet = function(x)
		Sounds.play("Whoosh", { at = x.root, pitch = 0.75 })
		Sounds.play("Coins", { at = x.root, pitch = 0.8, volume = 0.7 })
	end,
	Overclock = function(x)
		Sounds.play("Zap", { at = x.root })
	end,
	GoldenInk = function(x)
		Sounds.play("Coins", { at = x.root, pitch = 1.15, volume = 1.4 })
		Sounds.play("Whoosh", { at = x.root, pitch = 1.1 })
	end,
	TurboClean = function(x)
		local s = Sounds.play("Jet", { at = x.root, volume = 2.5, pitch = 1.5 })
		if s then
			task.delay(1.4, function()
				s:Destroy()
			end)
		end
		Sounds.play("Whoosh", { at = x.root, pitch = 0.7 })
	end,
	BlackHole = function(x)
		local spot = soundSpot(x.cf.Position)
		Sounds.play("Whoosh", { at = x.root, pitch = 0.6 })
		local r = Sounds.play("Rumble", { at = spot, volume = 1.3 })
		if r then
			task.delay(2.35, function()
				r:Destroy()
			end)
		end
		task.delay(2.1, function()
			Sounds.play("Thunder", { at = spot, volume = 1.4 })
		end)
	end,
}

-- receive ---------------------------------------------------------------------------------------------------------------
fxRemote.OnClientEvent:Connect(function(caster: Player, skillId: string, cf: CFrame, dur: number)
	local fn = SKILLS[skillId]
	local character = caster and caster.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not fn or not root or not humanoid or typeof(cf) ~= "CFrame" then
		return
	end
	local ctx = { character = character, root = root, humanoid = humanoid, cf = cf, dur = dur or 0, bag = {} }
	if SKILL_SOUNDS[skillId] then
		pcall(SKILL_SOUNDS[skillId], ctx)
	end
	local ok, err = pcall(fn, ctx)
	if not ok then
		warn("ERASE THE BOARD: skill effect failed:", skillId, err)
	end
end)
