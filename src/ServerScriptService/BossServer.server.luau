-- WORLD 1 BOSS: DOODLE REX (made by Claude; the sculpted model is the user's T-rex rig, the animation / skills / AI are mine).
-- When the board is cleaned the next dirty board comes back WITH the boss (BoardServer.Finished -> spawn after the reset).
-- The boss stands in front of the board and fights in 3 phases (HP 100-70 / 70-30 / 30-0):
--   TAIL SWIPE (whirl, sweeps the whole front), DOODLE ROAR (ink shock waves along the floor, jump / fly over them),
--   MARKER BITE (lunges at one player), SUMMON DOODLE MINIONS (phase 2+, little dinos you erase too).
-- After each attack it is DIZZY for a few seconds and one WEAK POINT glows (head / back / tail): hold your eraser on the
-- glowing point (BossClient sends the hits) to damage it. Everything it does also scribbles ink back onto the board.
-- Animation = Shared/RexRig maths, the clients pose the model; the server only keeps the timeline + hit tests.
-- Rewards: cash + gems for everyone who hit it. Admin panel > BOARD > "Doodle Rex" spawns it now.
-- ERASER CANNON FIGHT (2026-12-01, Claude; bosses with cannon = true, now only DOODLE REX): no more rubbing weak points.
-- Erase the board, then pour your bucket into the ERASER CANNON in the middle of the room (prompt; the ink is NOT sold).
-- Full charge (about 2 buckets per player in the fight) -> it fires by itself: -25% boss HP, 4 shots win. Rewards are
-- shared by ink poured. The cannon (back of the room) turns to aim, counts 3-2-1, recoils and throws a giant eraser with a
-- smoke trail that explodes into eraser crumbs; the boss flinches. FOLLOW: the boss walks after the nearest player all
-- the time (slower while attacking, not while biting / dizzy), but only in front of the board. Players have HP: boss attacks hurt (Humanoid damage), regen after a few seconds without a hit;
-- dying to the boss empties your ink bucket and makes the board 25% dirtier (every death).
-- GIANT FAN FIGHT (2026-12-01, Claude; weapon = "fan", now INKTOPUS): same pour-ink rules, but when INKTOPUS comes the
-- cannon is swapped for Claude's GIANT FLOOR FAN (ServerStorage.ETBAssets.GiantFan, same spot). Full charge -> 3-2-1 spin
-- up, then it BLOWS for 4 s: the boss loses 25% HP over the blow, is pushed back toward the board, wobbles, turns greyer
-- (dried ink) and sheds ink dust + flakes down the wind. 4 blows win. The blades spin on the clients (RS FanSpin).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local C = require(RS.Shared.Config)
local RexRig = require(RS.Shared.RexRig)
local InktopusRig = require(RS.Shared.InktopusRig)
local Sounds = require(RS.Shared.Sounds)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local S = 4.9 -- Doodle Rex boss scale (~58.4 studs tall = ~half the 116-stud whiteboard!)
local ROOT_POS = Vector3.new(0, 0, 10) -- hips on the floor, 53 studs from the board (plenty of tail clearance!)
local BASE_HP, HP_PER_EXTRA = 1000, 400
local FEW_PLAYER_HP = { 0.6, 0.85 } -- HP x for 1 / 2 players (2026-12-09, agy)
local EXPOSE_SECONDS = { 6.5, 5.5, 4.5 } -- how long a weak point stays open, by phase
local SPEED = { 1, 1.15, 1.3 } -- attack speed by phase
local PHASE_AT = { 0.7, 0.3 } -- HP fractions where phase 2 and 3 start
local HIT_COOLDOWN = 0.12
local MINION_HP = 6
local MAX_MINIONS = 6
local MAX_FIGHT = 600 -- seconds before it leaves
-- eraser cannon fight (cannon = true bosses)
local CANNON_SHOTS = 4 -- shots to win (each takes 1/CANNON_SHOTS of the HP)
-- follow (follow = true bosses): the zone in front of the board the boss may walk in
local FOLLOW_SPEED = 15 -- studs / s (x0.4 while attacking)
local FOLLOW_X = 140 -- |x| limit (the board is 384 wide)
local FOLLOW_Z0, FOLLOW_Z1 = 8, 32 -- z limits (the board is at z -43)
local FOLLOW_GAP = 34 -- stays this far in front of the player it chases
local TURN_SPEED = 100 -- degrees / s
local CANNON_BUCKETS = 2 -- full buckets per player in the fight for one shot
local CANNON_CAP_MAX = 8000 -- one player's bucket counts at most this much (huge buckets can't make it impossible)
local CANNON_MIN_NEED = 400
local HURT_PER_FORCE = 0.28 -- knockback force -> HP lost (bite 125 -> 35, tail 95 -> 27, roar 80 -> 22)
local REGEN_AFTER, REGEN_PER_S = 4, 5
local DEATH_DIRT = 25 -- board % made dirty again per death
local WEAK_LABEL = {
	WeakPoint = "HEAD", BackWeakPoint = "BACK", TailWeakPoint = "TAIL",
	CrownWeakPoint = "CROWN", GlassWeakPoint = "INKWELL", NibWeakPoint = "NIB",
}
local BOSS_DEFS = {
	DoodleRex = {
		rig = RexRig,
		scale = S,
		displayName = "DOODLE REX",
		assetName = "DoodleRex",
		cannon = true,
		follow = true,
		rootPos = ROOT_POS,
		attacks = { "TailSwipe", "Roar", "MarkerBite" },
		phase2Warn = "DOODLE REX IS GETTING ANGRY!",
		phase3Warn = "FINAL DOODLE!",
		downWarn = "DOODLE REX IS DOWN!",
		escapeMsg = "Doodle Rex scribbled his way out of the classroom...",
	},
	Inktopus = {
		rig = InktopusRig,
		scale = 1.0,
		displayName = "INKTOPUS",
		assetName = "Inktopus",
		cannon = true,
		weapon = "fan",
		hpMult = 1.3,
		p3SpeedMul = 1.15,
		rootPos = Vector3.new(0, 0, 16),
		attacks = { "TentacleSpin", "InkTsunami", "NibSlam", "InkGeysers", "TentacleLanes", "AbyssVortex" },
		phase2Warn = "INKTOPUS IS OVERFLOWING WITH INK!",
		phase3Warn = "FINAL INKSTORM!",
		downWarn = "INKTOPUS IS DOWN!",
		escapeMsg = "Inktopus sank back into its inkwell...",
	},
}
local lastBossKind = "DoodleRex"
local YELLOW = Color3.fromRGB(255, 225, 70)
local ORANGE = Color3.fromRGB(255, 150, 40)
local CYAN = Color3.fromRGB(80, 230, 245)
local PURPLE = Color3.fromRGB(165, 90, 235)

local remotes = RS:WaitForChild("Remotes")
local hitRemote = remotes:FindFirstChild("BossHit") or Instance.new("RemoteEvent")
hitRemote.Name = "BossHit"
hitRemote.Parent = remotes
local fx = remotes:FindFirstChild("BossFX") or Instance.new("RemoteEvent")
fx.Name = "BossFX"
fx.Parent = remotes

local boardServer = script.Parent:WaitForChild("BoardServer")
local api = boardServer:WaitForChild("DroneApi") :: BindableFunction
local finishedEv = boardServer:WaitForChild("Finished") :: BindableEvent

local rng = Random.new()

type Boss = {
	kind: string,
	rig: any,
	scale: number,
	displayName: string,
	rootPos: Vector3,
	model: Model,
	root: Part,
	hp: number,
	maxHp: number,
	phase: number,
	phaseRequest: number?,
	anim: string,
	t0: number,
	speed: number,
	exposed: { [string]: boolean },
	invuln: boolean,
	done: boolean,
	hits: { [Player]: number },
	lastHit: { [Player]: number },
	minions: { [number]: any },
	baseCF: CFrame,
	startedAt: number,
	charge: number?,
	firing: boolean?,
	weak: { [string]: { part: Part, hit: Part, light: Highlight, tag: BillboardGui, color: Color3, material: Enum.Material, hidden: boolean? } },
}
local B: Boss? = nil
local fxFolder = Instance.new("Folder")
fxFolder.Name = "BossFX"
fxFolder.Parent = workspace
local minionFolder = Instance.new("Folder")
minionFolder.Name = "DoodleMinions"
minionFolder.Parent = workspace

-- small helpers ------------------------------------------------------------------------------------------------------
local function alive(b: Boss): boolean
	return B == b and not b.done
end

local function wait(b: Boss, sec: number): boolean -- false = the fight is over
	local t = os.clock() + sec
	while os.clock() < t do
		if not alive(b) then
			return false
		end
		task.wait(0.03)
	end
	return alive(b)
end

local function sfx(name: string, parent: Instance, volume: number?, pitch: number?)
	local def = Sounds.IDS[name]
	if not def then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. def.id
	s.Volume = def.volume * (volume or 1) * 1.6
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 420
	s.RollOffMinDistance = 40
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 8)
end

local function burst(at: Vector3, colour: Color3, count: number, speed: number?)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(colour)
	e.Size = NumberSequence.new(1.6, 0)
	e.Lifetime = NumberRange.new(0.6, 1.3)
	e.Speed = NumberRange.new((speed or 24) * 0.5, speed or 24)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -30, 0)
	e.LightEmission = 0.4
	e.Enabled = false
	e.Parent = a
	e:Emit(count)
	Debris:AddItem(a, 2)
end

local function newPart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = fxFolder
	return p
end

-- flat disc on the floor (a warning); returns the part, fades out on its own
local function floorDisc(center: Vector3, radius: number, colour: Color3, seconds: number): Part
	local d = newPart({
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, radius * 2, radius * 2), Color = colour, Transparency = 0.75,
		CFrame = CFrame.new(center.X, 0.25, center.Z) * CFrame.Angles(0, 0, math.pi / 2),
	})
	TweenService:Create(d, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), { Transparency = 0.35 }):Play()
	Debris:AddItem(d, seconds + 0.2)
	return d
end

-- an expanding ring on the floor (shock wave): thin cylinder grows to maxRadius
local function ringWave(center: Vector3, colour: Color3, maxRadius: number, seconds: number, height: number?): Part
	local d = newPart({
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(height or 2, 4, 4), Color = colour, Transparency = 0.2,
		CFrame = CFrame.new(center.X, (height or 2) / 2, center.Z) * CFrame.Angles(0, 0, math.pi / 2),
	})
	TweenService:Create(d, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(height or 2, maxRadius * 2, maxRadius * 2), Transparency = 1 }):Play()
	Debris:AddItem(d, seconds + 0.2)
	return d
end

local function shake(magnitude: number, seconds: number)
	fx:FireAllClients("shake", magnitude, seconds, if B then B.rootPos else ROOT_POS)
end

local function setAttr(name: string, v: any)
	RS:SetAttribute(name, v)
end

local function warnText(text: string, seconds: number)
	setAttr("BossWarn", text)
	setAttr("BossWarnUntil", workspace:GetServerTimeNow() + seconds)
end

-- board ink (the boss scribbles back) ----------------------------------------------------------------------------------
local function boardInfo(): (C.Zone?, BasePart?)
	local zone = C.Zones[ZONE_ID]
	local board = C.getBoard(ZONE_ID)
	return zone, board
end

local function inkLine(ax: number, ay: number, bx: number, by: number, r: number, colour: number)
	api:Invoke("ink", ZONE_ID, { ax, ay, bx, by, r, 2, colour })
end

local function inkPath(points: { Vector2 }, r: number, colour: number, wait_: number?)
	for i = 2, #points do
		inkLine(points[i - 1].X, points[i - 1].Y, points[i].X, points[i].Y, r, colour)
		if wait_ then
			task.wait(wait_)
		end
	end
end

local function boardCentreX(): number
	local zone, board = boardInfo()
	if not zone or not board then
		return 480
	end
	local at = if B then B.rootPos else ROOT_POS
	return C.toPixel(zone, board, Vector3.new(at.X, 0, board.Position.Z)).X
end

local function scribbleRows(rows: number, colour: number)
	local zone = C.Zones[ZONE_ID]
	for i = 1, rows do
		local y = zone.height * (0.15 + 0.7 * (i - 0.5) / rows)
		local pts = {}
		for k = 0, 16 do
			pts[#pts + 1] = Vector2.new(60 + k * (zone.width - 120) / 16, y + (if k % 2 == 0 then -18 else 18))
		end
		inkPath(pts, 6, colour, 0.015)
	end
end

local function scribbleRings(cx: number, cy: number, radii: { number }, colour: number)
	for _, rad in radii do
		local pts = {}
		for k = 0, 28 do
			local a = k / 28 * math.pi * 2
			pts[#pts + 1] = Vector2.new(cx + math.cos(a) * rad * 1.8, cy + math.sin(a) * rad)
		end
		inkPath(pts, 5, colour, 0.012)
	end
end

local function scribbleAt(px: number, colour: number)
	local zone = C.Zones[ZONE_ID]
	local cx = math.clamp(px, 60, zone.width - 60)
	local pts = {}
	for k = 0, 22 do
		local a = k * 0.9
		local r = 8 + k * 2.2
		pts[#pts + 1] = Vector2.new(cx + math.cos(a) * r, zone.height * 0.5 + math.sin(a) * r * 0.8)
	end
	inkPath(pts, 5, colour, 0.012)
end

-- the pose right now (same maths as the clients) -----------------------------------------------------------------------
local function solveNow(b: Boss): { [string]: CFrame }
	local t = (workspace:GetServerTimeNow() - b.t0) * b.speed
	return b.rig.solve(b.rig.pose(b.anim, t), b.root.CFrame, b.scale)
end

local function play(b: Boss, name: string, speed: number?)
	b.anim = name
	b.t0 = workspace:GetServerTimeNow()
	b.speed = speed or 1
	local m = b.model
	m:SetAttribute("AnimT0", b.t0)
	m:SetAttribute("AnimSpeed", b.speed)
	m:SetAttribute("Anim", name)
end

local function groundPlayers(): { { player: Player, root: BasePart } }
	local list = {}
	for _, p in Players:GetPlayers() do
		local ch = p.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and (root.Position - ROOT_POS).Magnitude < 260 then
			table.insert(list, { player = p, root = root })
		end
	end
	return list
end

-- knock a player (the client moves its own character, see BossClient)
local lastHurt: { [Player]: number } = {}
local inkFill = workspace:FindFirstChild("EraserCannon", true) and workspace:FindFirstChild("EraserCannon", true):FindFirstChild("InkFill", true) :: BasePart?
local function isCannon(b: Boss?): boolean
	return b ~= nil and BOSS_DEFS[b.kind] ~= nil and BOSS_DEFS[b.kind].cannon == true
end
local function hurt(p: Player, from: Vector3, root: BasePart, force: number, stun: number)
	local away = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)
	fx:FireClient(p, "hit", away, force, stun)
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if isCannon(B) and hum and hum.Health > 0 then
		lastHurt[p] = os.clock()
		hum:TakeDamage(math.floor(force * HURT_PER_FORCE + 0.5))
	end
end

-- weak points --------------------------------------------------------------------------------------------------------
local function setExposed(b: Boss, name: string, on: boolean)
	local w = b.weak[name]
	if not w then
		return
	end
	b.exposed[name] = on or nil
	w.light.Enabled = on
	w.tag.Enabled = on
	w.part.Material = if on then Enum.Material.Neon else w.material
	w.part.Color = if on then YELLOW else w.color
	if w.hidden then
		w.part.Transparency = if on then 0.15 else 1
	end
	local label = ""
	for n, v in b.exposed do
		if v then
			label = WEAK_LABEL[n] or n
		end
	end
	setAttr("BossExposed", label)
end

local function clearExposed(b: Boss)
	for _, n in b.rig.WeakPoints do
		setExposed(b, n, false)
	end
end

-- the dizzy window: one weak point is open
local function expose(b: Boss, name: string): boolean
	if not alive(b) then
		return false
	end
	play(b, "Dizzy", 1)
	if isCannon(b) then
		warnText("DIZZY! Pour ink into the " .. (if BOSS_DEFS[b.kind].weapon == "fan" then "SUPER SOAP-BLASTER" else "RULER CATAPULT") .. "!", 1.8)
	else
		setExposed(b, name, true)
		warnText("HIT THE " .. WEAK_LABEL[name] .. " WEAK POINT!", 1.8)
	end
	local stop = os.clock() + EXPOSE_SECONDS[b.phase]
	while os.clock() < stop and alive(b) and not b.phaseRequest do
		task.wait(0.1)
	end
	setExposed(b, name, false)
	if not alive(b) then
		return false
	end
	if not b.phaseRequest then
		play(b, "Idle", 1)
	end
	return true
end

-- minions ------------------------------------------------------------------------------------------------------------
local minionId = 0
-- DOODLE MINION (2026-12-01): Claude's sculpted baby T-rex (ServerStorage.ETBAssets.DoodleMinion) with a black marker
-- outline; the old part-built dino below stays as the fallback.
local minionTemplate = SS:FindFirstChild("DoodleMinion", true) :: Model?
-- FLYING MINIONS (2026-12-01, user): the template has two folded notebook-paper wings (Claude's models, WingL / WingR,
-- pivot at the hinge). They flap every frame and the minion flies at the height of the player it chases (min FLY_Y).
local FLY_Y = 6
local wingInfo: { [Model]: { { wing: Model, rel: CFrame, side: number } } } = setmetatable({}, { __mode = "k" }) :: any
local function buildMinion(at: Vector3): Model
	if minionTemplate then
		local m = minionTemplate:Clone()
		m.Name = "Minion"
		m:PivotTo(CFrame.new(at))
		local cf, size = m:GetBoundingBox()
		for _, w in m:GetChildren() do
			if w:IsA("Model") and (w.Name == "WingL" or w.Name == "WingR") then
				local list = wingInfo[m] or {}
				table.insert(list, { wing = w, rel = CFrame.new(cf.Position):ToObjectSpace(w:GetPivot()), side = if w.Name == "WingL" then -1 else 1 })
				wingInfo[m] = list
			end
		end
		local hit = Instance.new("Part")
		hit.Name = "Hit"
		hit.Shape = Enum.PartType.Ball
		hit.Size = Vector3.new(6.5, 6.5, 6.5)
		hit.Transparency = 1
		hit.Anchored, hit.CanCollide, hit.CanTouch, hit.CanQuery = true, false, false, true
		hit.CFrame = cf
		hit.Parent = m
		CollectionService:AddTag(hit, "RexHit")
		m.PrimaryPart = hit
		m:SetAttribute("HalfH", size.Y / 2)
		return m
	end
	local m = Instance.new("Model")
	m.Name = "Minion"
	local function part(name: string, shape: Enum.PartType, size: Vector3, offset: Vector3, colour: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = colour
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = CFrame.new(at + offset)
		p.Parent = m
		return p
	end
	local cream = Color3.fromRGB(240, 235, 222)
	local teal = Color3.fromRGB(40, 190, 190)
	local dark = Color3.fromRGB(25, 25, 32)
	local body = part("Body", Enum.PartType.Ball, Vector3.new(3.4, 2.8, 4.6), Vector3.zero, cream)
	part("Head", Enum.PartType.Ball, Vector3.new(2.6, 2.3, 2.7), Vector3.new(0, 1.0, -2.3), cream)
	part("Snout", Enum.PartType.Block, Vector3.new(1.6, 0.9, 1.4), Vector3.new(0, 0.7, -3.4), cream)
	part("Tail", Enum.PartType.Wedge, Vector3.new(1.2, 1.2, 3), Vector3.new(0, -0.2, 3.4), teal)
	for _, side in { -1, 1 } do
		part("Leg", Enum.PartType.Cylinder, Vector3.new(1.4, 0.9, 0.9), Vector3.new(0.9 * side, -1.5, 0.8), teal)
		part("Eye", Enum.PartType.Ball, Vector3.new(0.7, 0.7, 0.7), Vector3.new(0.7 * side, 1.7, -3.0), Color3.new(1, 1, 1))
		part("Pupil", Enum.PartType.Ball, Vector3.new(0.35, 0.35, 0.35), Vector3.new(0.7 * side, 1.7, -3.3), dark)
	end
	for i = 1, 3 do
		part("Spot", Enum.PartType.Ball, Vector3.new(0.7, 0.4, 0.7), Vector3.new(0, 1.35 - i * 0.05, -0.6 + i * 0.9), CYAN, Enum.Material.Neon)
	end
	m.PrimaryPart = body
	local hit = part("Hit", Enum.PartType.Ball, Vector3.new(6.5, 6.5, 6.5), Vector3.zero, Color3.new(1, 1, 1))
	hit.Transparency = 1
	hit.CanQuery = true
	hit.Material = Enum.Material.SmoothPlastic
	CollectionService:AddTag(hit, "RexHit")
	return m
end

local function buildInkling(at: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "Inkling"
	local function part(name: string, shape: Enum.PartType, size: Vector3, offset: Vector3, colour: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = colour
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = CFrame.new(at + offset)
		p.Parent = m
		return p
	end
	local indigo = Color3.fromRGB(48, 36, 102)
	local deep = Color3.fromRGB(26, 18, 64)
	local gold = Color3.fromRGB(235, 185, 55)
	local body = part("Body", Enum.PartType.Block, Vector3.new(3.4, 3.0, 3.4), Vector3.zero, indigo)
	part("Cap", Enum.PartType.Block, Vector3.new(2.2, 1.0, 2.2), Vector3.new(0, 1.9, 0.1), gold)
	for _, side in { -1, 1 } do
		part("Eye", Enum.PartType.Block, Vector3.new(0.85, 0.7, 0.35), Vector3.new(0.75 * side, 0.35, -1.75), CYAN, Enum.Material.Neon)
		part("Arm", Enum.PartType.Block, Vector3.new(1.1, 0.9, 2.2), Vector3.new(1.9 * side, -0.8, -0.6), deep)
		part("Nib", Enum.PartType.Block, Vector3.new(0.6, 0.5, 0.8), Vector3.new(1.9 * side, -0.8, -1.9), gold)
	end
	m.PrimaryPart = body
	local hit = part("Hit", Enum.PartType.Ball, Vector3.new(6.8, 6.8, 6.8), Vector3.zero, Color3.new(1, 1, 1))
	hit.Transparency = 1
	hit.CanQuery = true
	hit.Material = Enum.Material.SmoothPlastic
	CollectionService:AddTag(hit, "RexHit")
	return m
end

local function spawnMinions(b: Boss, count: number)
	for i = 1, count do
		local alive_ = 0
		for _, mm in b.minions do
			alive_ += 1
		end
		if alive_ >= MAX_MINIONS then
			return
		end
		minionId += 1
		local id = minionId
		local angle = (i / count) * math.pi - math.pi / 2 + rng:NextNumber(-0.25, 0.25)
		local pos = Vector3.new(b.rootPos.X + math.sin(angle) * 38, 1.5, b.rootPos.Z + 28 + math.cos(angle) * 12)
		local model = if b.kind == "Inktopus" then buildInkling(pos) else buildMinion(pos)
		local hit = model:FindFirstChild("Hit") :: Part
		hit:SetAttribute("MinionId", id)
		model.Parent = minionFolder
		model:ScaleTo(0.2)
		b.minions[id] = { model = model, hp = MINION_HP, biteAt = 0, x = pos.X, z = pos.Z, y = pos.Y, born = os.clock() }
		burst(pos, PURPLE, 18, 22)
	end
end

local function killMinion(b: Boss, id: number, quiet: boolean?)
	local mn = b.minions[id]
	if not mn then
		return
	end
	b.minions[id] = nil
	local pos = mn.model:GetPivot().Position
	if not quiet then
		burst(pos, CYAN, 22, 26)
		burst(pos, Color3.fromRGB(240, 235, 222), 12, 18)
		sfx("Whoosh", mn.model.PrimaryPart, 0.5, 1.6)
	end
	mn.model:Destroy()
end

RunService.Heartbeat:Connect(function(dt)
	local b = B
	if not b or b.done then
		return
	end
	local players = groundPlayers()
	local now = os.clock()
	for id, mn in b.minions do
		local model = mn.model :: Model
		local k = math.clamp((now - mn.born) / 0.5, 0.2, 1)
		if model:GetScale() ~= k then
			model:ScaleTo(k)
		end
		-- minions are solid: they push each other apart so they never stack into one (user, 2026-12-06)
		for oid, o in b.minions do
			if oid ~= id then
				local dx, dz = mn.x - o.x, mn.z - o.z
				local d = math.sqrt(dx * dx + dz * dz)
				if d < 6 then
					if d < 0.01 then
						dx, dz, d = math.cos(id), math.sin(id), 1
					end
					local push = (6 - d) * 0.5
					mn.x += dx / d * push
					mn.z += dz / d * push
				end
			end
		end
		local pos = Vector3.new(mn.x, 0, mn.z)
		local nearest, dist = nil, 1e9
		for _, e in players do
			local d = (Vector3.new(e.root.Position.X, 0, e.root.Position.Z) - pos).Magnitude
			if d < dist then
				nearest, dist = e, d
			end
		end
		local face = model:GetPivot().LookVector
		if nearest and now - mn.born > 0.6 then
			local dir = (Vector3.new(nearest.root.Position.X, 0, nearest.root.Position.Z) - pos)
			if dir.Magnitude > 0.1 then
				face = dir.Unit
			end
			local winged = wingInfo[model] ~= nil
			local dy = if winged then math.abs(nearest.root.Position.Y - (mn.y or 0)) else 0
			if dist > 5 then
				local speed = 12 + 2.5 * b.phase
				mn.x += face.X * speed * dt
				mn.z += face.Z * speed * dt
			elseif dy < 5 and now > mn.biteAt then
				mn.biteAt = now + 1.6
				hurt(nearest.player, pos, nearest.root, 55, 0.7)
				sfx("Whoosh", model.PrimaryPart, 0.4, 1.8)
			end
		end
		local wings = wingInfo[model]
		if wings then
			-- fly: rise to the chased player's height (never below FLY_Y), gentle bob, wings flap
			local want = math.max(FLY_Y, if nearest then nearest.root.Position.Y else FLY_Y)
			mn.y = (mn.y or FLY_Y) + (want - (mn.y or FLY_Y)) * math.min(1, dt * 2.5)
			local p = Vector3.new(mn.x, math.max((model:GetAttribute("HalfH") or 1.6) * k, mn.y) + math.sin(now * 4 + id) * 0.5, mn.z)
			local body = CFrame.lookAt(p, p + face) * CFrame.Angles(math.rad(-8), 0, math.sin(now * 5 + id) * 0.06)
			model:PivotTo(body)
			local flap = math.sin(now * 16 + id) * 0.55
			for _, wi in wings do
				local r = CFrame.new(wi.rel.Position * k) * wi.rel.Rotation
				wi.wing:PivotTo(body * CFrame.new(r.Position) * r.Rotation * CFrame.Angles(0, 0, wi.side * flap))
			end
		else
			local bob = math.abs(math.sin(now * 9 + id)) * 0.7
			local p = Vector3.new(mn.x, (model:GetAttribute("HalfH") or 1.6) * k + bob, mn.z)
			model:PivotTo(CFrame.lookAt(p, p + face) * CFrame.Angles(0, 0, math.sin(now * 9 + id) * 0.08))
		end
	end
end)

-- attacks -------------------------------------------------------------------------------------------------------------
local function tailPoints(b: Boss): { Vector3 }
	local cfs = solveNow(b)
	local pts = {}
	for _, n in { "Tail_01", "Tail_02", "Tail_03" } do
		pts[#pts + 1] = cfs[n].Position
	end
	pts[#pts + 1] = (cfs.Tail_03 * CFrame.new(0, 0, 1.7 * S)).Position
	pts[#pts + 1] = (cfs.Tail_02 * CFrame.new(0, 0, 0.5 * S)).Position
	return pts
end

local function tailSwipe(b: Boss)
	local spd = b.speed
	warnText("TAIL SWIPE INCOMING!", 1.2 / spd)
	floorDisc(b.rootPos, 54, ORANGE, 1.0 / spd)
	play(b, "TailSwipe", spd)
	sfx("Rumble", b.root, 0.5, 1.4)
	if not wait(b, 1.0 / spd) then
		return
	end
	sfx("Whoosh", b.root, 1.2, 0.55)
	shake(0.5, 0.5)
	local hitSet: { [Player]: boolean } = {}
	local stop = os.clock() + 0.6 / spd
	local lastRing = 0
	while os.clock() < stop and alive(b) do
		local pts = tailPoints(b)
		for _, e in groundPlayers() do
			if not hitSet[e.player] then
				for _, pt in pts do
					if (e.root.Position - pt).Magnitude < 14 and e.root.Position.Y < pt.Y + 18 then
						hitSet[e.player] = true
						hurt(e.player, b.rootPos, e.root, 95, 1.3)
						burst(e.root.Position, PURPLE, 14, 24)
						break
					end
				end
			end
		end
		if os.clock() - lastRing > 0.12 then
			lastRing = os.clock()
			burst(pts[#pts], ORANGE, 6, 30)
		end
		task.wait()
	end
	task.spawn(scribbleRows, 2 + b.phase, 4)
	if not wait(b, 0.7 / spd) then
		return
	end
	expose(b, "TailWeakPoint")
end

local function roar(b: Boss)
	local spd = b.speed
	warnText("DOODLE ROAR! Jump or fly over the waves!", 1.4 / spd)
	play(b, "Roar", spd)
	sfx("Rumble", b.root, 0.8, 0.7)
	if not wait(b, 1.15 / spd) then
		return
	end
	sfx("Thunder", b.root, 0.9, 0.55)
	sfx("Rumble", b.root, 1.1, 0.5)
	shake(1.0, 1.2)
	local waves = 1 + b.phase
	for w = 1, waves do
		task.spawn(function()
			local radius = 6
			ringWave(b.rootPos, if w % 2 == 0 then PURPLE else CYAN, 78, 1.8, 2.5)
			local hitSet: { [Player]: boolean } = {}
			local t0 = os.clock()
			while os.clock() - t0 < 1.8 and alive(b) do
				radius = 6 + (os.clock() - t0) * 42
				for _, e in groundPlayers() do
					if not hitSet[e.player] then
						local d = (Vector3.new(e.root.Position.X, 0, e.root.Position.Z) - Vector3.new(b.rootPos.X, 0, b.rootPos.Z)).Magnitude
						if math.abs(d - radius) < 4 and e.root.Position.Y < 7.5 then
							hitSet[e.player] = true
							hurt(e.player, b.rootPos, e.root, 80, 1.0)
						end
					end
				end
				task.wait()
			end
		end)
		task.wait(0.5 / spd)
	end
	task.spawn(function()
		local zone = C.Zones[ZONE_ID]
		scribbleRings(boardCentreX(), zone.height * 0.5, { 30, 55, 85 }, 5)
	end)
	if not wait(b, math.max(0.1, (2.8 - 1.15 - 0.5 * waves) / spd)) then
		return
	end
	expose(b, "WeakPoint")
end

local function markerBite(b: Boss)
	local spd = b.speed
	local list = groundPlayers()
	table.sort(list, function(x, y)
		return (x.root.Position - b.rootPos).Magnitude < (y.root.Position - b.rootPos).Magnitude
	end)
	local target = list[1]
	local aim = if target then Vector3.new(target.root.Position.X, 0, target.root.Position.Z) else b.rootPos + Vector3.new(0, 0, 30)
	-- turn towards the target (but never to face the board)
	local dir = Vector3.new(aim.X - b.rootPos.X, 0, math.max(aim.Z - b.rootPos.Z, 12))
	local face = CFrame.lookAt(b.rootPos, b.rootPos + dir.Unit)
	TweenService:Create(b.root, TweenInfo.new(0.35 / spd, Enum.EasingStyle.Quad), { CFrame = face }):Play()
	warnText("MARKER BITE!", 1.0 / spd)
	local line = newPart({ Size = Vector3.new(13, 0.3, 64), Color = ORANGE, Transparency = 0.6, CFrame = face * CFrame.new(0, 0.3, -36) })
	TweenService:Create(line, TweenInfo.new(0.9 / spd, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), { Transparency = 0.25 }):Play()
	Debris:AddItem(line, 1.2 / spd)
	play(b, "MarkerBite", spd)
	sfx("Rumble", b.root, 0.5, 1.2)
	if not wait(b, 0.95 / spd) then
		return
	end
	sfx("Thunder", b.root, 0.7, 1.2)
	sfx("Whoosh", b.root, 1.0, 0.8)
	shake(0.7, 0.5)
	local jaw = solveNow(b).Jaw * CFrame.new(0, 0, -2 * S)
	burst(jaw.Position, PURPLE, 30, 34)
	for _, e in groundPlayers() do
		if (e.root.Position - jaw.Position).Magnitude < 22 then
			hurt(e.player, jaw.Position, e.root, 125, 1.6)
		end
	end
	local zone, board = boardInfo()
	if zone and board then
		task.spawn(scribbleAt, C.toPixel(zone, board, aim).X, 4)
	end
	task.delay(1.2 / spd, function()
		if alive(b) then
			TweenService:Create(b.root, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { CFrame = b.baseCF }):Play()
		end
	end)
	if not wait(b, 1.15 / spd) then
		return
	end
	expose(b, "WeakPoint")
end

local function summon(b: Boss)
	local spd = b.speed
	warnText(if b.kind == "Inktopus" then "INKLINGS! Erase them!" else "DOODLE MINIONS! Erase them!", 1.2 / spd)
	play(b, "Summon", spd)
	sfx("Rumble", b.root, 0.7, 0.9)
	if not wait(b, 0.85 / spd) then
		return
	end
	sfx("Thunder", b.root, 0.8, 0.8)
	shake(0.8, 0.6)
	ringWave(b.rootPos + Vector3.new(0, 0, 20), PURPLE, 40, 1.0, 1.5)
	spawnMinions(b, if b.phase >= 3 then 4 else 2)
	if not wait(b, 1.75 / spd) then
		return
	end
	expose(b, if b.kind == "Inktopus" then "CrownWeakPoint" else "BackWeakPoint")
end

-- INKTOPUS unique attacks -----------------------------------------------------------------------------------------------
local function tentacleSpin(b: Boss)
	local spd = b.speed
	warnText("TENTACLE WHIRLPOOL!", 1.2 / spd)
	floorDisc(b.rootPos, 56, PURPLE, 1.0 / spd)
	play(b, "TentacleSpin", spd)
	sfx("Rumble", b.root, 0.6, 1.3)
	if not wait(b, 0.95 / spd) then
		return
	end
	sfx("Whoosh", b.root, 1.3, 0.6)
	shake(0.65, 0.7)
	local hitSet: { [Player]: boolean } = {}
	local stop = os.clock() + 0.75 / spd
	local lastBurst = 0
	local nibBones = { "tAL_3", "tAR_3", "tBL_3", "tBR_3", "tCL_3", "tCR_3", "tDL_3", "tDR_3" }
	while os.clock() < stop and alive(b) do
		local cfs = solveNow(b)
		for _, e in groundPlayers() do
			if not hitSet[e.player] then
				for _, bn in nibBones do
					local pt = cfs[bn] and cfs[bn].Position
					if pt and (e.root.Position - pt).Magnitude < 16 and e.root.Position.Y < pt.Y + 18 then
						hitSet[e.player] = true
						hurt(e.player, b.rootPos, e.root, 95, 1.3)
						burst(e.root.Position, PURPLE, 16, 26)
						break
					end
				end
			end
		end
		if os.clock() - lastBurst > 0.1 then
			lastBurst = os.clock()
			local pL = cfs.tBL_3 and cfs.tBL_3.Position
			local pR = cfs.tBR_3 and cfs.tBR_3.Position
			if pL then burst(pL, PURPLE, 5, 28) end
			if pR then burst(pR, CYAN, 5, 28) end
		end
		task.wait()
	end
	task.spawn(scribbleRows, 2 + b.phase, 5)
	if not wait(b, 0.7 / spd) then
		return
	end
	expose(b, "CrownWeakPoint")
end

local function inkTsunami(b: Boss)
	local spd = b.speed
	warnText("INK TSUNAMI! Jump or fly over the waves!", 1.4 / spd)
	play(b, "InkTsunami", spd)
	sfx("Rumble", b.root, 0.9, 0.65)
	if not wait(b, 1.15 / spd) then
		return
	end
	sfx("Thunder", b.root, 1.0, 0.6)
	sfx("Rumble", b.root, 1.0, 0.5)
	shake(1.1, 1.2)
	local waves = 1 + b.phase
	for w = 1, waves do
		task.spawn(function()
			local radius = 8
			ringWave(b.rootPos, if w % 2 == 0 then CYAN else PURPLE, 84, 1.85, 2.8)
			local hitSet: { [Player]: boolean } = {}
			local t0 = os.clock()
			while os.clock() - t0 < 1.85 and alive(b) do
				radius = 8 + (os.clock() - t0) * 43
				for _, e in groundPlayers() do
					if not hitSet[e.player] then
						local d = (Vector3.new(e.root.Position.X, 0, e.root.Position.Z) - Vector3.new(b.rootPos.X, 0, b.rootPos.Z)).Magnitude
						if math.abs(d - radius) < 4.2 and e.root.Position.Y < 8.0 then
							hitSet[e.player] = true
							hurt(e.player, b.rootPos, e.root, 85, 1.0)
						end
					end
				end
				task.wait()
			end
		end)
		task.wait(0.48 / spd)
	end
	task.spawn(function()
		local zone = C.Zones[ZONE_ID]
		scribbleRings(boardCentreX(), zone.height * 0.5, { 32, 60, 92 }, 5)
	end)
	if not wait(b, math.max(0.1, (2.8 - 1.15 - 0.48 * waves) / spd)) then
		return
	end
	expose(b, "GlassWeakPoint")
end

local function nibSlam(b: Boss)
	local spd = b.speed
	local list = groundPlayers()
	table.sort(list, function(x, y)
		return (x.root.Position - b.rootPos).Magnitude < (y.root.Position - b.rootPos).Magnitude
	end)
	local target = list[1]
	local aim = if target then Vector3.new(target.root.Position.X, 0, target.root.Position.Z) else b.rootPos + Vector3.new(0, 0, 32)
	local dir = Vector3.new(aim.X - b.rootPos.X, 0, math.max(aim.Z - b.rootPos.Z, 12))
	local face = CFrame.lookAt(b.rootPos, b.rootPos + dir.Unit)
	TweenService:Create(b.root, TweenInfo.new(0.35 / spd, Enum.EasingStyle.Quad), { CFrame = face }):Play()
	warnText("FOUNTAIN NIB SLAM!", 1.0 / spd)
	local line = newPart({ Size = Vector3.new(28, 0.3, 56), Color = PURPLE, Transparency = 0.6, CFrame = face * CFrame.new(0, 0.3, -34) })
	TweenService:Create(line, TweenInfo.new(0.9 / spd, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), { Transparency = 0.25 }):Play()
	Debris:AddItem(line, 1.2 / spd)
	play(b, "NibSlam", spd)
	sfx("Rumble", b.root, 0.6, 1.15)
	if not wait(b, 0.98 / spd) then
		return
	end
	sfx("Thunder", b.root, 0.85, 1.1)
	sfx("Whoosh", b.root, 1.1, 0.75)
	shake(0.85, 0.55)
	local cfs = solveNow(b)
	for _, bn in { "tAL_3", "tAR_3", "tBL_3", "tBR_3" } do
		local pt = cfs[bn] and cfs[bn].Position
		if pt then
			burst(pt, PURPLE, 20, 32)
			burst(pt, YELLOW, 10, 24)
			for _, e in groundPlayers() do
				if (e.root.Position - pt).Magnitude < 18 then
					hurt(e.player, pt, e.root, 115, 1.5)
				end
			end
		end
	end
	local zone, board = boardInfo()
	if zone and board then
		task.spawn(scribbleAt, C.toPixel(zone, board, aim).X, 5)
	end
	task.delay(1.25 / spd, function()
		if alive(b) then
			TweenService:Create(b.root, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { CFrame = b.baseCF }):Play()
		end
	end)
	if not wait(b, 1.25 / spd) then
		return
	end
	expose(b, "NibWeakPoint")
end

local function inkGeysers(b: Boss)
	local spd = b.speed
	local count = 3 + b.phase * 2
	local radius = 11.5
	local lead = 1.05 / spd
	local stagger = 0.22 / spd
	warnText("INK GEYSERS! Move off the circles!", 1.5 / spd)
	play(b, "InkGeysers", spd)
	sfx("Rumble", b.root, 0.85, 0.85)
	if not wait(b, 0.15 / spd) then
		return
	end

	local spots: { Vector3 } = {}
	local function addSpot(p: Vector3): boolean
		local clamped = Vector3.new(math.clamp(p.X, -130, 130), 0, math.clamp(p.Z, b.rootPos.Z + 14, b.rootPos.Z + 125))
		for _, prev in spots do
			if (Vector3.new(prev.X - clamped.X, 0, prev.Z - clamped.Z)).Magnitude < 16 then
				return false
			end
		end
		table.insert(spots, clamped)
		return true
	end
	for _, e in groundPlayers() do
		if #spots >= count then
			break
		end
		addSpot(e.root.Position)
	end
	for _ = 1, count * 6 do
		if #spots >= count then
			break
		end
		addSpot(Vector3.new(
			b.rootPos.X + rng:NextNumber(-90, 90),
			0,
			b.rootPos.Z + rng:NextNumber(18, 110)
		))
	end

	for i, spot in spots do
		if not alive(b) then
			return
		end
		local d = floorDisc(spot, radius, CYAN, lead)
		d.Name = "InkGeyserWarn"
		d:SetAttribute("EruptAt", workspace:GetServerTimeNow() + lead)
		d:SetAttribute("Radius", radius)
		d:SetAttribute("Index", i)
		task.delay(lead, function()
			if not alive(b) then
				return
			end
			sfx("Whoosh", b.root, 0.7, 0.9 + (i % 3) * 0.12)
			if i == 1 then
				sfx("Thunder", b.root, 0.75, 1.0)
				shake(0.8, 0.6)
			end
			local col = newPart({
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(34, 7, 7),
				Color = Color3.fromRGB(14, 34, 78),
				Transparency = 0.55,
				CFrame = CFrame.new(spot.X, 17, spot.Z) * CFrame.Angles(0, 0, math.pi / 2),
			})
			TweenService:Create(col, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(40, 2.5, 2.5),
				Transparency = 1,
			}):Play()
			Debris:AddItem(col, 0.65)
			burst(spot + Vector3.new(0, 2, 0), CYAN, 14, 34)
			for _, e in groundPlayers() do
				local dist = (Vector3.new(e.root.Position.X - spot.X, 0, e.root.Position.Z - spot.Z)).Magnitude
				if dist <= radius and e.root.Position.Y < 34 then
					hurt(e.player, spot, e.root, 105, 1.1)
				end
			end
		end)
		if i < #spots then
			if not wait(b, stagger) then
				return
			end
		end
	end
	task.spawn(scribbleRows, 1 + b.phase, 5)
	if not wait(b, lead + 0.55 / spd) then
		return
	end
	expose(b, "GlassWeakPoint")
end

local LANE_OFFSETS = { -80, -40, 0, 40, 80 }
local function tentacleLanes(b: Boss)
	local spd = b.speed
	local waves = if b.phase >= 2 then 3 else 2
	local lead = 1.05 / spd
	local gap = 0.15 / spd
	local laneW = 22
	local laneLen = 104
	local startZ = b.rootPos.Z + 12
	local centerZ = startZ + laneLen * 0.5
	warnText("TENTACLE LANES! Dodge into the safe gaps!", 1.6 / spd)
	play(b, "TentacleLanes", spd)
	sfx("Rumble", b.root, 0.75, 1.0)

	local patterns = {
		{ 1, 3, 5 },
		{ 2, 4 },
		{ 1, 3, 5 },
	}
	for w = 1, waves do
		if not alive(b) then
			return
		end
		local activeLanes = patterns[w]
		local slamAt = workspace:GetServerTimeNow() + lead
		for _, li in activeLanes do
			local lx = b.rootPos.X + LANE_OFFSETS[li]
			local stripe = newPart({
				Name = "TentacleLaneWarn",
				Size = Vector3.new(laneW, 0.3, laneLen),
				Color = if w % 2 == 1 then ORANGE else CYAN,
				Transparency = 0.65,
				CFrame = CFrame.new(lx, 0.25, centerZ),
			})
			stripe:SetAttribute("SlamAt", slamAt)
			stripe:SetAttribute("LaneWidth", laneW)
			stripe:SetAttribute("LaneLen", laneLen)
			stripe:SetAttribute("StartZ", startZ)
			stripe:SetAttribute("Wave", w)
			TweenService:Create(stripe, TweenInfo.new(lead, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), { Transparency = 0.25 }):Play()
			Debris:AddItem(stripe, lead + 0.25)
		end
		if not wait(b, lead) then
			return
		end
		sfx("Thunder", b.root, 0.85, 0.95 + w * 0.08)
		sfx("Whoosh", b.root, 1.1, 0.7)
		shake(0.95, 0.45)
		local hitSet: { [Player]: boolean } = {}
		for _, li in activeLanes do
			local lx = b.rootPos.X + LANE_OFFSETS[li]
			burst(Vector3.new(lx, 2.5, centerZ), PURPLE, 12, 26)
			for _, e in groundPlayers() do
				if not hitSet[e.player] then
					local p = e.root.Position
					if math.abs(p.X - lx) <= laneW * 0.5 + 1.5 and p.Z >= startZ - 2 and p.Z <= startZ + laneLen + 2 and p.Y < 14 then
						hitSet[e.player] = true
						hurt(e.player, Vector3.new(lx, 0, p.Z), e.root, 100, 1.2)
					end
				end
			end
		end
		if w < waves then
			if not wait(b, gap) then
				return
			end
		end
	end
	task.spawn(scribbleRows, 2 + b.phase, 4)
	if not wait(b, 0.55 / spd) then
		return
	end
	expose(b, "NibWeakPoint")
end

local function abyssVortex(b: Boss)
	local spd = b.speed
	local center = Vector3.new(b.rootPos.X, 0, b.rootPos.Z + 44)
	local pullRadius = 115
	local blastRadius = 46
	local burstLead = 2.75 / spd
	local sinkTime = 0.35 / spd
	local pullEnd = 2.45 / spd
	warnText("ABYSS VORTEX! Run outward to escape the whirlpool!", burstLead + 0.3)
	play(b, "AbyssVortex", spd)
	sfx("Rumble", b.root, 1.2, 0.55)

	local warnDisc = floorDisc(center, blastRadius, ORANGE, burstLead)
	warnDisc.Name = "AbyssVortexWarn"
	warnDisc:SetAttribute("BurstAt", workspace:GetServerTimeNow() + burstLead)
	warnDisc:SetAttribute("PullRadius", pullRadius)
	warnDisc:SetAttribute("BlastRadius", blastRadius)

	if not wait(b, sinkTime) then
		return
	end

	local pulls: { [Player]: { att: Attachment, lv: LinearVelocity } } = {}
	local function clearPull(p: Player)
		local rec = pulls[p]
		if rec then
			pulls[p] = nil
			if rec.lv.Parent then
				rec.lv:Destroy()
			end
			if rec.att.Parent then
				rec.att:Destroy()
			end
		end
	end
	local function clearAllPulls()
		for p in pulls do
			clearPull(p)
		end
	end

	local pullStart = os.clock()
	local pullDur = pullEnd - sinkTime
	local nextWhoosh = 0
	while os.clock() - pullStart < pullDur and alive(b) do
		local now = os.clock()
		if now >= nextWhoosh then
			nextWhoosh = now + 0.55
			sfx("Whoosh", b.root, 0.55, 0.45)
			shake(0.35, 0.25)
		end
		local seen: { [Player]: boolean } = {}
		for _, e in groundPlayers() do
			seen[e.player] = true
			local p = e.root.Position
			local toC = Vector3.new(center.X - p.X, 0, center.Z - p.Z)
			local dist = toC.Magnitude
			local shouldPull = dist > 10 and dist < pullRadius and p.Y < 18
			local rec = pulls[e.player]
			if shouldPull then
				if not rec or rec.att.Parent ~= e.root or rec.lv.Parent ~= e.root then
					clearPull(e.player)
					local att = Instance.new("Attachment")
					att.Name = "AbyssPullAtt"
					att.Parent = e.root
					local lv = Instance.new("LinearVelocity")
					lv.Name = "AbyssPullLV"
					lv.Attachment0 = att
					lv.RelativeTo = Enum.ActuatorRelativeTo.World
					lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
					lv.PrimaryTangentAxis = Vector3.xAxis
					lv.SecondaryTangentAxis = Vector3.zAxis
					lv.MaxForce = math.max(100, e.root.AssemblyMass * 36)
					lv.Parent = e.root
					Debris:AddItem(att, 4)
					Debris:AddItem(lv, 4)
					rec = { att = att, lv = lv }
					pulls[e.player] = rec
				end
				local dir = toC / dist
				rec.lv.MaxForce = math.max(100, e.root.AssemblyMass * 36)
				rec.lv.PlaneVelocity = Vector2.new(dir.X * 13, dir.Z * 13)
				rec.lv.Enabled = true
			elseif rec then
				rec.lv.PlaneVelocity = Vector2.zero
				rec.lv.Enabled = false
			end
		end
		for p in pulls do
			if not seen[p] then
				clearPull(p)
			end
		end
		task.wait(0.06)
	end
	clearAllPulls()
	if not alive(b) then
		return
	end
	-- Brief grace beat before the eruption (dark contraction on client)
	if not wait(b, burstLead - pullEnd) then
		return
	end

	sfx("Thunder", b.root, 1.35, 0.48)
	sfx("Rumble", b.root, 1.2, 0.45)
	shake(1.6, 1.1)
	ringWave(center, CYAN, blastRadius + 24, 1.1, 4)
	burst(center + Vector3.new(0, 6, 0), PURPLE, 36, 48)
	burst(center + Vector3.new(0, 10, 0), CYAN, 28, 42)
	for _, e in groundPlayers() do
		local d = (Vector3.new(e.root.Position.X - center.X, 0, e.root.Position.Z - center.Z)).Magnitude
		if d <= blastRadius and e.root.Position.Y < 32 then
			hurt(e.player, center, e.root, 130, 1.4)
		end
	end
	task.spawn(function()
		local zone = C.Zones[ZONE_ID]
		scribbleRings(boardCentreX(), zone.height * 0.5, { 35, 68, 100 }, 5)
	end)
	if not wait(b, 1.15 / spd) then
		return
	end
	expose(b, "CrownWeakPoint")
end

-- phases / intro / end ---------------------------------------------------------------------------------------------------
local function phaseChange(b: Boss, phase: number)
	b.phaseRequest = nil
	clearExposed(b)
	b.invuln = true
	setAttr("BossInvuln", true)
	local def = BOSS_DEFS[b.kind]
	play(b, "PhaseChange", 1)
	warnText(if phase == 2 then def.phase2Warn else def.phase3Warn, 3)
	sfx("Rumble", b.root, 1.0, 0.6)
	if not wait(b, 0.7) then
		return
	end
	sfx("Thunder", b.root, 1.0, 0.5)
	shake(1.4, 1.8)
	ringWave(b.rootPos, YELLOW, 90, 1.6, 3)
	ringWave(b.rootPos, PURPLE, 70, 1.3, 2)
	for _, e in groundPlayers() do
		if (Vector3.new(e.root.Position.X, 0, e.root.Position.Z) - b.rootPos).Magnitude < 40 and e.root.Position.Y < 8 then
			hurt(e.player, b.rootPos, e.root, 70, 0.8)
		end
	end
	task.spawn(function()
		scribbleRows(5, 5)
		scribbleRings(boardCentreX(), C.Zones[ZONE_ID].height * 0.5, { 40, 80 }, 4)
	end)
	if not wait(b, 2.3) then
		return
	end
	b.phase = phase
	setAttr("BossPhase", phase)
	b.invuln = false
	setAttr("BossInvuln", false)
	play(b, "Idle", 1)
end

local function reward(b: Boss)
	local zone = C.Zones[ZONE_ID]
	local total = 0
	for _, dmg in b.hits do
		total += dmg
	end
	for p, dmg in b.hits do
		if p.Parent and dmg > 0 then
			local share = dmg / math.max(1, total)
			local mult = 0.6 + 0.8 * math.min(1, share * 2)
			local cents = math.floor(zone.stickerCents * 12 * mult)
			local gems = math.ceil(zone.gems * 3 * mult * C.gemMultiplier(p))
			Data.addCents(p, cents)
			p:SetAttribute("Gems", (p:GetAttribute("Gems") or 0) + gems)
			Data.notify(p, "+" .. C.money(cents), "cash")
			Data.notify(p, "You erased " .. b.displayName .. "! +" .. C.money(cents) .. " +" .. gems .. " gems", "quest")
			p:SetAttribute("BossKills", (p:GetAttribute("BossKills") or 0) + 1) -- session only (OnboardingFunnel step 8)
			Data.quest(p, "boss:" .. b.kind, 1) -- quests "Erase DOODLE REX" / "Erase INKTOPUS" (2026-12-09)
			if b.kind == "Inktopus" and not p:GetAttribute("World2Unlocked") then
				p:SetAttribute("World2Unlocked", true) -- saved (Core.Data): opens the WORLD 2 portal + the lobby choice
				Data.notify(p, "WORLD 2 UNLOCKED! The Haunted Library portal is open", "quest")
			end
		end
	end
end

local function finish(b: Boss, beaten: boolean)
	if b.done then
		return
	end
	b.done = true
	b.charge = 0
	setAttr("CannonCharge", 0)
	setAttr("CannonFight", false)
	if inkFill then
		inkFill.Transparency = 1
	end
	clearExposed(b)
	for id in b.minions do
		killMinion(b, id, true)
	end
	setAttr("BossWarn", "")
	local def = BOSS_DEFS[b.kind]
	if beaten then
		task.spawn(function()
			play(b, "Defeat", 1)
			warnText(def.downWarn, 4)
			shake(1.2, 2.5)
			sfx("Rumble", b.root, 1.2, 0.5)
			task.wait(2.4)
			sfx("Thunder", b.root, 1.2, 0.7)
			local cfs = solveNow(b)
			for _, cf in cfs do
				burst(cf.Position, PURPLE, 14, 40)
				burst(cf.Position, CYAN, 10, 36)
			end
			ringWave(b.rootPos, YELLOW, 60, 1.2, 3)
			shake(1.6, 1.2)
			task.wait(0.4)
			b.model:Destroy()
			reward(b)
			Data.notifyAll(b.displayName .. " was erased! The board is yours!", "quest")
			setAttr("BossActive", false)
			setAttr("BossHp", 0)
			setAttr("BossExposed", "")
			if B == b then
				B = nil
			end
		end)
	else
		Data.notifyAll(def.escapeMsg, "warn")
		TweenService:Create(b.root, TweenInfo.new(1.5, Enum.EasingStyle.Quad), { CFrame = b.root.CFrame - Vector3.new(0, 30, 0) }):Play()
		task.delay(1.6, function()
			b.model:Destroy()
			setAttr("BossActive", false)
			setAttr("BossExposed", "")
			if B == b then
				B = nil
			end
		end)
	end
end

local function damage(b: Boss, p: Player?, amount: number)
	b.hp = math.max(0, b.hp - amount)
	if p then
		b.hits[p] = (b.hits[p] or 0) + amount
	end
	setAttr("BossHp", b.hp)
	if b.hp <= 0 then
		finish(b, true)
		return
	end
	local frac = b.hp / b.maxHp
	local target = if frac <= PHASE_AT[2] then 3 elseif frac <= PHASE_AT[1] then 2 else 1
	if target > (b.phaseRequest or b.phase) then
		b.phaseRequest = target
	end
end

-- ERASER CANNON: pour ink, auto fire, player HP ----------------------------------------------------------------------------
-- workspace "EraserCannon" (Claude's model): a "Hit" part (prompt), a "Muzzle" attachment, an "InkFill" part in the tank.
local cannon = workspace:FindFirstChild("EraserCannon", true) :: Model?
local cannonHit = cannon and cannon:FindFirstChild("Hit", true) :: BasePart?
local muzzle = cannon and cannon:FindFirstChild("Muzzle", true) :: Attachment?
local fillFull = inkFill and inkFill.Size
-- InkFill is a cylinder (its X axis is the height): remember where its bottom sits relative to the cannon
local fillBottomRel = inkFill and cannon and cannon:GetPivot():ToObjectSpace(inkFill.CFrame * CFrame.new(-inkFill.Size.X / 2, 0, 0))
local fillFrac = 0
local function placeFill()
	if inkFill and fillFull and fillBottomRel and cannon then
		local h = math.max(0.05, fillFull.X * fillFrac)
		inkFill.Size = Vector3.new(h, fillFull.Y, fillFull.Z)
		inkFill.CFrame = cannon:GetPivot() * fillBottomRel * CFrame.new(h / 2, 0, 0)
		inkFill.Transparency = if fillFrac > 0 then 0.05 else 1
	end
end

-- GIANT FAN (Claude's model, ServerStorage.ETBAssets.GiantFan): "Hit" (+ "Nozzle" attachment), "Glass", "InkFill", "Blades"
local fanModel = SS:FindFirstChild("GiantFan", true) :: Model?
local fanStore = fanModel and fanModel.Parent
local cannonStore = cannon and cannon.Parent
local fanHit = fanModel and fanModel:FindFirstChild("Hit") :: BasePart?
local fanNozzle = fanHit and fanHit:FindFirstChild("Nozzle") :: Attachment?
local fanFill = fanModel and fanModel:FindFirstChild("InkFill") :: BasePart?
local fanFillFull = fanFill and fanFill.Size
local fanFillBottom = fanFill and fanFill.CFrame * CFrame.new(-fanFill.Size.X / 2, 0, 0)
local function placeFanFill(frac: number)
	if fanFill and fanFillFull and fanFillBottom then
		local h = math.max(0.05, fanFillFull.X * frac)
		fanFill.Size = Vector3.new(h, fanFillFull.Y, fanFillFull.Z)
		fanFill.CFrame = fanFillBottom * CFrame.new(h / 2, 0, 0)
		fanFill.Transparency = if frac > 0 then 0.05 else 1
	end
end
placeFanFill(0)
local function isFan(b: Boss?): boolean
	return b ~= nil and BOSS_DEFS[b.kind] ~= nil and BOSS_DEFS[b.kind].weapon == "fan"
end
local function weaponName(b: Boss?): string
	return if isFan(b) then "SUPER SOAP-BLASTER" else "RULER CATAPULT"
end
local function weaponHit(b: Boss?): BasePart?
	return if isFan(b) then fanHit else cannonHit
end
-- swap the fan and the cannon in the same spot, with a puff
local function setWeapon(kind: string)
	local wantFan = kind == "fan"
	setAttr("WeaponName", if wantFan then "SUPER SOAP-BLASTER" else "RULER CATAPULT")
	if not fanModel or not cannon or (fanModel.Parent == workspace) == wantFan then
		return
	end
	local at = if fanHit then fanHit.Position else Vector3.new(0, 20, 160)
	burst(at, Color3.new(1, 1, 1), 70, 45)
	burst(at, if wantFan then CYAN else Color3.fromRGB(255, 170, 210), 40, 35)
	sfx("Whoosh", workspace.Terrain, 1, 0.8)
	placeFanFill(0)
	if wantFan then
		cannon.Parent = SS
		fanModel.Parent = workspace
	else
		fanModel.Parent = fanStore
		cannon.Parent = cannonStore
	end
	setAttr("FanSpin", if wantFan then 0.4 else 0)
	setAttr("FanBlow", false)
end
setAttr("FanSpin", 0)
setAttr("FanBlow", false)
setAttr("WeaponName", "RULER CATAPULT")

local function cannonNeed(): number
	local need = 0
	for _, e in groundPlayers() do
		need += math.min(Data.stat(e.player, "Capacity") * CANNON_BUCKETS, CANNON_CAP_MAX)
	end
	return math.max(CANNON_MIN_NEED, math.floor(need))
end

local function showCharge(b: Boss?)
	local frac = 0
	if b and isCannon(b) and not b.done then
		frac = math.clamp((b.charge or 0) / cannonNeed(), 0, 1)
	end
	setAttr("CannonCharge", frac)
	if isFan(b) then
		placeFanFill(frac)
	else
		fillFrac = frac
		placeFill()
	end
end

-- the cannon turns (yaw only) to aim at the boss; recoil pushes it back along its barrel
local cannonHome = cannon and cannon:GetPivot()
local cannonYaw = 0
local recoil = 0
local function placeCannon()
	if cannon and cannonHome then
		cannon:PivotTo(cannonHome * CFrame.Angles(0, math.rad(cannonYaw), 0) * CFrame.new(0, 0, -recoil))
		placeFill()
	end
end
task.spawn(function()
	while cannon and cannonHome do
		local dt = task.wait(0.05)
		local b = B
		local want = 0
		if b and isCannon(b) and not b.done then
			local rel = cannonHome:PointToObjectSpace(b.root.Position)
			want = math.clamp(math.deg(math.atan2(rel.X, rel.Z)), -70, 70) -- the Ruler Catapult throws towards its own +Z (its model is turned round)
		end
		local d = want - cannonYaw
		if math.abs(d) > 0.2 then
			cannonYaw += math.clamp(d, -60 * dt, 60 * dt)
			placeCannon()
		end
	end
end)

-- eraser crumbs flying out of an explosion
local function crumbs(at: Vector3, n: number)
	for _ = 1, n do
		local c = newPart({
			Name = "Crumb", Size = Vector3.new(1, 1, 1) * rng:NextNumber(0.8, 2.2),
			Color = if rng:NextNumber() < 0.75 then Color3.fromRGB(240, 138, 166) else Color3.fromRGB(255, 255, 255),
			Material = Enum.Material.SmoothPlastic, CFrame = CFrame.new(at) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0),
		})
		c.Anchored = false
		c.CanCollide = true
		c.Massless = true
		c.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.3, 1.2), rng:NextNumber(-1, 1)).Unit * rng:NextNumber(40, 85)
		TweenService:Create(c, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
		Debris:AddItem(c, 1.7)
	end
end

-- the boss flinches (a short hurt pose + a red flash), unless it is in the middle of something big
local function flinch(b: Boss)
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.fromRGB(255, 60, 60)
	hl.OutlineColor = Color3.new(1, 1, 1)
	hl.FillTransparency = 0.35
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = b.model
	TweenService:Create(hl, TweenInfo.new(0.6), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	Debris:AddItem(hl, 0.7)
	local now = b.model:GetAttribute("Anim")
	if (now == "Idle" or now == "Walk" or now == "Dizzy") and b.rig.Anims and b.rig.Anims.Hurt then
		play(b, "Hurt", 1)
		task.delay(0.9, function()
			if alive(b) and b.model:GetAttribute("Anim") == "Hurt" then
				play(b, if now == "Dizzy" then "Dizzy" else "Idle", 1)
			end
		end)
	end
end

-- GIANT FAN: spin up 3-2-1, then blow for FAN_BLOW s (-1/CANNON_SHOTS HP over the blow), push the boss back, dry it
local FAN_BLOW = 4
local FAN_PUSH = 12 -- studs back toward the board
local function blowFan(b: Boss)
	if b.firing then
		return
	end
	b.firing = true
	while alive(b) and b.invuln do
		task.wait(0.2)
	end
	if not alive(b) then
		b.firing = nil
		return
	end
	b.charge = math.max(0, (b.charge or 0) - cannonNeed())
	showCharge(b)
	local at = fanHit or b.root
	for n = 3, 1, -1 do
		setAttr("CannonCount", n)
		setAttr("FanSpin", 0.4 + (4 - n) * 1.3)
		warnText("SUPER SOAP-BLASTER: " .. n .. "...", 0.95)
		sfx("Click", at, 1.4, 0.8 + (3 - n) * 0.2)
		task.wait(0.9)
	end
	setAttr("CannonCount", 0)
	if not alive(b) then
		setAttr("FanSpin", 0.4)
		b.firing = nil
		return
	end
	warnText("🫧 SUPER SOAP BLAST!!", 1.6)
	setAttr("FanSpin", 6)
	setAttr("FanBlow", true)
	sfx("FanWind", at, 1.3, 1)
	sfx("FanWind", b.root, 1, 0.9)
	shake(0.6, 0.6)
	local def = BOSS_DEFS[b.kind]
	local home = if def.follow then b.rootPos else def.rootPos
	local from = if fanNozzle then fanNozzle.WorldPosition else Vector3.new(0, 30, 150)
	local flat = Vector3.new(home.X - from.X, 0, home.Z - from.Z)
	local wind = if flat.Magnitude > 1 then flat.Unit else Vector3.new(0, 0, -1)
	-- dried ink coming off the boss, blown down the wind
	local cf, size = b.model:GetBoundingBox()
	local box = newPart({ Name = "InkDust", Size = size * 0.7, CFrame = cf, Transparency = 1 })
	local kp = NumberSequenceKeypoint.new
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(150, 145, 160), Color3.fromRGB(220, 220, 228))
	dust.Size = NumberSequence.new({ kp(0, 4), kp(1, 13) })
	dust.Transparency = NumberSequence.new({ kp(0, 0.25), kp(1, 1) })
	dust.Lifetime = NumberRange.new(1, 1.8)
	dust.Rate = 90
	dust.Speed = NumberRange.new(4, 10)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Acceleration = wind * 70 + Vector3.new(0, 6, 0)
	dust.Parent = box
	local flakes = Instance.new("ParticleEmitter")
	flakes.Color = ColorSequence.new(Color3.fromRGB(120, 110, 135), Color3.fromRGB(60, 55, 72))
	flakes.Size = NumberSequence.new(1.6, 0.8)
	flakes.Lifetime = NumberRange.new(1.2, 2)
	flakes.Rate = 70
	flakes.Speed = NumberRange.new(10, 20)
	flakes.SpreadAngle = Vector2.new(180, 180)
	flakes.Rotation = NumberRange.new(0, 360)
	flakes.RotSpeed = NumberRange.new(-300, 300)
	flakes.Acceleration = wind * 90 + Vector3.new(0, -18, 0)
	flakes.Parent = box
	-- grey tint that stays (the ink is drying out): a bit more every blow
	local tint = b.model:FindFirstChild("DryTint") :: Highlight?
	if not tint then
		local h = Instance.new("Highlight")
		h.Name = "DryTint"
		h.FillColor = Color3.fromRGB(180, 180, 186)
		h.FillTransparency = 1
		h.OutlineTransparency = 1
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = b.model
		tint = h
	end
	local dry0 = 1 - (tint :: Highlight).FillTransparency
	local total = math.ceil(b.maxHp / CANNON_SHOTS)
	local dealt = 0
	local t0 = os.clock()
	while os.clock() - t0 < FAN_BLOW and alive(b) do
		local k = (os.clock() - t0) / FAN_BLOW
		local e = math.min(1, k * 3)
		b.rootPos = home + wind * FAN_PUSH * e
		b.baseCF = CFrame.lookAt(b.rootPos, b.rootPos - wind) * CFrame.Angles(math.rad(-7 * e) + math.sin(os.clock() * 17) * 0.035, 0, math.sin(os.clock() * 11) * 0.03)
		b.root.CFrame = b.baseCF
		box.CFrame = b.baseCF + Vector3.new(0, size.Y * 0.45, 0)
		local want = math.floor(total * k)
		if want > dealt then
			damage(b, nil, want - dealt)
			dealt = want
		end
		(tint :: Highlight).FillTransparency = 1 - math.min(0.7, dry0 + 0.2 * k)
		task.wait(0.1)
	end
	if alive(b) and dealt < total then
		damage(b, nil, total - dealt)
	end
	fx:FireAllClients("dmg", b.root.Position + Vector3.new(0, 22, 0), total)
	dust.Enabled = false
	flakes.Enabled = false
	Debris:AddItem(box, 2.2)
	setAttr("FanBlow", false)
	setAttr("FanSpin", if isFan(B) and not b.done then 0.4 else 0)
	if alive(b) then
		burst(b.root.Position + Vector3.new(0, 18, 0), Color3.fromRGB(170, 170, 180), 40, 40)
		flinch(b)
		warnText("INK DRIED! " .. math.max(0, math.ceil(b.hp / total)) .. " MORE TO GO!", 2)
		-- roll back to its spot
		local p0 = b.rootPos
		local t1 = os.clock()
		while alive(b) and os.clock() - t1 < 1.2 do
			local k = (os.clock() - t1) / 1.2
			b.rootPos = p0:Lerp(home, 1 - (1 - k) ^ 2)
			b.baseCF = CFrame.lookAt(b.rootPos, b.rootPos - wind)
			b.root.CFrame = b.baseCF
			task.wait()
		end
		if alive(b) then
			b.rootPos = home
			b.baseCF = CFrame.lookAt(home, home - wind)
			b.root.CFrame = b.baseCF
		end
	end
	b.firing = nil
	if alive(b) and (b.charge or 0) >= cannonNeed() then
		task.spawn(blowFan, b)
	end
end

local function fireCannon(b: Boss)
	if isFan(b) then
		return blowFan(b)
	end
	if b.firing then
		return
	end
	b.firing = true
	while alive(b) and b.invuln do -- wait out a phase change / the intro
		task.wait(0.2)
	end
	if not alive(b) then
		b.firing = nil
		return
	end
	b.charge = math.max(0, (b.charge or 0) - cannonNeed())
	showCharge(b)
	-- 3-2-1: the cannon glows and shakes
	local glow: Highlight? = nil
	if cannon then
		glow = Instance.new("Highlight")
		glow.FillColor = Color3.fromRGB(255, 120, 190)
		glow.OutlineColor = Color3.fromRGB(255, 230, 120)
		glow.FillTransparency = 0.6
		glow.Parent = cannon
	end
	for n = 3, 1, -1 do
		setAttr("CannonCount", n)
		warnText("ERASER CANNON: " .. n .. "...", 0.95)
		sfx("Click", cannonHit or b.root, 1.4, 0.8 + (3 - n) * 0.2)
		local t1 = os.clock()
		while os.clock() - t1 < 0.9 do
			recoil = rng:NextNumber(-0.25, 0.25) * (4 - n)
			placeCannon()
			task.wait(0.04)
		end
	end
	recoil = 0
	setAttr("CannonCount", 0)
	if glow then
		glow:Destroy()
	end
	if not alive(b) then
		b.firing = nil
		placeCannon()
		return
	end
	warnText("FIRE!!", 1.2)
	local from = if muzzle then muzzle.WorldPosition elseif cannonHit then cannonHit.Position + Vector3.new(0, 8, 0) else b.rootPos + Vector3.new(0, 10, 80)
	local cfs = solveNow(b)
	local target = if cfs.WeakPoint then cfs.WeakPoint.Position else b.root.Position + Vector3.new(0, 20, 0)
	sfx("Thunder", cannonHit or b.root, 1.2, 1.3)
	shake(0.9, 0.5)
	-- recoil: kick back, roll home
	task.spawn(function()
		local t2 = os.clock()
		while os.clock() - t2 < 0.7 do
			local k = (os.clock() - t2) / 0.7
			recoil = 5 * (if k < 0.12 then k / 0.12 else (1 - (k - 0.12) / 0.88) ^ 2)
			placeCannon()
			task.wait()
		end
		recoil = 0
		placeCannon()
	end)
	-- muzzle flash + smoke
	burst(from, Color3.fromRGB(255, 230, 150), 24, 40)
	burst(from, Color3.fromRGB(255, 190, 215), 30, 30)
	-- the shot: a BIG pink eraser with a silver band, spinning, a smoke trail behind it
	local shot = newPart({
		Name = "CannonShot", Size = Vector3.new(8, 8, 14), Color = Color3.fromRGB(240, 138, 166),
		Material = Enum.Material.SmoothPlastic, CFrame = CFrame.lookAt(from, target),
	})
	local band = newPart({ Name = "Band", Size = Vector3.new(8.4, 8.4, 3), Color = Color3.fromRGB(190, 195, 205), Material = Enum.Material.Metal, CFrame = shot.CFrame * CFrame.new(0, 0, 5) })
	band.Parent = shot
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 2.5, 6)
	a0.Parent = shot
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -2.5, 6)
	a1.Parent = shot
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.6
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 190, 215), Color3.fromRGB(255, 255, 255))
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.LightEmission = 0.3
	trail.Parent = shot
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(255, 200, 225))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 7) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.6, 1)
	smoke.Rate = 60
	smoke.Speed = NumberRange.new(1, 3)
	smoke.Parent = a0
	local t0 = os.clock()
	local dur = math.clamp((target - from).Magnitude / 140, 0.9, 1.6)
	while os.clock() - t0 < dur do
		local k = (os.clock() - t0) / dur
		-- re-aim at the head every frame (the boss walks)
		local now = solveNow(b)
		if now.WeakPoint then
			target = now.WeakPoint.Position
		end
		local pos = from:Lerp(target, k) + Vector3.new(0, math.sin(k * math.pi) * 30, 0)
		local nextPos = from:Lerp(target, math.min(1, k + 0.02)) + Vector3.new(0, math.sin(math.min(1, k + 0.02) * math.pi) * 30, 0)
		shot.CFrame = CFrame.lookAt(pos, nextPos) * CFrame.Angles(0, 0, k * 14)
		band.CFrame = shot.CFrame * CFrame.new(0, 0, 5)
		task.wait()
	end
	smoke.Enabled = false
	shot.Transparency, band.Transparency = 1, 1
	Debris:AddItem(shot, 1.2)
	if alive(b) then
		burst(target, Color3.fromRGB(255, 160, 200), 60, 70)
		burst(target, YELLOW, 36, 60)
		burst(target, Color3.new(1, 1, 1), 30, 50)
		crumbs(target, 22)
		ringWave(b.rootPos, Color3.fromRGB(255, 160, 200), 60, 1.0, 3)
		shake(1.6, 0.9)
		sfx("Thunder", b.root, 1.4, 0.7)
		flinch(b)
		local dmg = math.ceil(b.maxHp / CANNON_SHOTS)
		damage(b, nil, dmg)
		fx:FireAllClients("dmg", target, dmg)
		if alive(b) then
			warnText("DIRECT HIT! " .. math.max(0, math.ceil(b.hp / dmg)) .. " MORE TO GO!", 2)
		end
	end
	b.firing = nil
	if alive(b) and (b.charge or 0) >= cannonNeed() then
		task.spawn(fireCannon, b)
	end
end

local lastPour: { [Player]: number } = {}
local function pour(player: Player)
	local b = B
	if not b or b.done or not isCannon(b) then
		Data.notify(player, "The ERASER CANNON wakes up when a boss attacks!", "info")
		return
	end
	if os.clock() - (lastPour[player] or 0) < 0.5 then
		return
	end
	lastPour[player] = os.clock()
	local ink = math.floor(player:GetAttribute("Dust") or 0)
	if ink <= 0 then
		Data.notify(player, "Your bucket is empty! Erase the board, then pour the ink here", "warn")
		return
	end
	player:SetAttribute("Dust", 0) -- poured into the cannon: not sold
	player:SetAttribute("InkCents", 0)
	b.charge = (b.charge or 0) + ink
	b.hits[player] = (b.hits[player] or 0) + ink -- the reward is shared by ink poured
	local need = cannonNeed()
	Data.notify(player, "Poured " .. C.comma(ink) .. " ink into the " .. (if isFan(b) then "fan" else "cannon") .. " (" .. math.floor(math.min(1, b.charge / need) * 100) .. "%)", "info")
	sfx("InkSplash", weaponHit(b) or b.root, 0.8, 1)
	showCharge(b)
	if b.charge >= need then
		task.spawn(fireCannon, b)
	end
end

if cannonHit then
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Pour"
	prompt.ActionText = "Pour Ink"
	prompt.ObjectText = "Eraser Cannon"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 22 -- at the INK TANK (the back of the cannon), where you pour
	prompt.RequiresLineOfSight = false
	prompt.Parent = (cannon and cannon:FindFirstChild("Glass", true)) or cannonHit
	prompt.Triggered:Connect(pour)
end
if inkFill then
	inkFill.Transparency = 1
end
if fanHit and fanModel then
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Pour"
	prompt.ActionText = "Pour Ink"
	prompt.ObjectText = "Giant Fan"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 22 -- at the fan's INK TANK (behind the pole)
	prompt.RequiresLineOfSight = false
	prompt.Parent = fanModel:FindFirstChild("Glass") or fanHit
	prompt.Triggered:Connect(pour)
end

-- board +DEATH_DIRT % (more ink drawn until the clean % has dropped that much)
local function dirtyBoard(pct: number)
	local zone = C.Zones[ZONE_ID]
	local start = RS:GetAttribute("Clean" .. ZONE_ID) or 0
	local goal = math.max(0, start - pct)
	for i = 1, 40 do
		local y = zone.height * (0.08 + 0.84 * rng:NextNumber())
		local pts = {}
		for k = 0, 12 do
			pts[#pts + 1] = Vector2.new(40 + k * (zone.width - 80) / 12, y + rng:NextNumber(-26, 26))
		end
		inkPath(pts, 8, rng:NextInteger(4, 5), 0.01)
		if i % 3 == 0 then
			task.wait(0.35) -- the board updates its % a few times a second
			if (RS:GetAttribute("Clean" .. ZONE_ID) or 0) <= goal then
				break
			end
		end
	end
end

local function watchDeaths(p: Player)
	local function onChar(ch: Model)
		local hum = ch:WaitForChild("Humanoid", 10) :: Humanoid?
		if not hum then
			return
		end
		hum.Died:Connect(function()
			local b = B
			if not isCannon(b) or not lastHurt[p] or os.clock() - lastHurt[p] > 4 then
				return
			end
			lastHurt[p] = nil
			p:SetAttribute("Dust", 0) -- the ink bucket spills
			p:SetAttribute("InkCents", 0)
			Data.notifyAll(p.DisplayName .. " was erased by " .. (b :: Boss).displayName .. "! The board got " .. DEATH_DIRT .. "% dirtier!", "warn")
			warnText("THE BOARD GOT " .. DEATH_DIRT .. "% DIRTIER!", 2.5)
			task.spawn(dirtyBoard, DEATH_DIRT)
		end)
	end
	p.CharacterAdded:Connect(onChar)
	if p.Character then
		task.spawn(onChar, p.Character)
	end
end
Players.PlayerAdded:Connect(watchDeaths)
for _, p in Players:GetPlayers() do
	watchDeaths(p)
end

-- regen + cannon meter during a cannon fight
task.spawn(function()
	while true do
		task.wait(0.5)
		local b = B
		if isCannon(b) then
			for _, p in Players:GetPlayers() do
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 and hum.Health < hum.MaxHealth and os.clock() - (lastHurt[p] or 0) > REGEN_AFTER then
					hum.Health = math.min(hum.MaxHealth, hum.Health + REGEN_PER_S * 0.5)
				end
			end
			showCharge(b) -- players joining / leaving change the need
		end
		setWeapon(if b and not b.done and isFan(b) then "fan" else "cannon")
	end
end)

-- FOLLOW: walk after the nearest player, only in front of the board ----------------------------------------------------------
local NO_MOVE = { MarkerBite = true, Dizzy = true, Intro = true, Defeat = true, PhaseChange = true, Hurt = true }
local SLOW = { TailSwipe = true, Roar = true, Summon = true }
local function followLoop(b: Boss)
	local yaw = 0 -- 0 = facing +Z (the players)
	while alive(b) do
		local dt = task.wait(0.1)
		local anim = b.model:GetAttribute("Anim") or "Idle"
		if b.invuln or NO_MOVE[anim] then
			continue
		end
		local list = groundPlayers()
		table.sort(list, function(x, y)
			return (x.root.Position - b.rootPos).Magnitude < (y.root.Position - b.rootPos).Magnitude
		end)
		local tgt = list[1]
		local moving = false
		if tgt then
			local p = tgt.root.Position
			local want = Vector3.new(math.clamp(p.X, -FOLLOW_X, FOLLOW_X), 0, math.clamp(p.Z - FOLLOW_GAP, FOLLOW_Z0, FOLLOW_Z1))
			local d = Vector3.new(want.X - b.rootPos.X, 0, want.Z - b.rootPos.Z)
			local step = FOLLOW_SPEED * dt * (if SLOW[anim] then 0.4 else 1)
			if d.Magnitude > 2 then
				moving = true
				b.rootPos += d.Unit * math.min(step, d.Magnitude)
			end
			-- turn to face the player (never the board)
			local look = Vector3.new(p.X - b.rootPos.X, 0, math.max(p.Z - b.rootPos.Z, 8))
			local wantYaw = math.deg(math.atan2(look.X, look.Z))
			yaw += math.clamp(wantYaw - yaw, -TURN_SPEED * dt, TURN_SPEED * dt)
		end
		b.baseCF = CFrame.new(b.rootPos) * CFrame.Angles(0, math.rad(yaw), 0) * CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, 1)).Rotation
		b.root.CFrame = b.baseCF
		if moving and anim == "Idle" then
			play(b, "Walk", 1)
		elseif not moving and anim == "Walk" then
			play(b, "Idle", 1)
		end
	end
end

-- the main loop --------------------------------------------------------------------------------------------------------------
local function pickAttack(b: Boss, last: string?): string
	local def = BOSS_DEFS[b.kind]
	local pool = {}
	for _, name in def.attacks do
		if name ~= "AbyssVortex" or b.phase >= 3 then
			table.insert(pool, name)
		end
	end
	if b.phase >= 2 then
		table.insert(pool, "Summon")
		if b.phase >= 3 then
			table.insert(pool, def.attacks[1])
			table.insert(pool, def.attacks[3])
			if b.kind == "Inktopus" then
				table.insert(pool, "AbyssVortex")
			end
		end
	end
	for _ = 1, 6 do
		local a = pool[rng:NextInteger(1, #pool)]
		if a ~= last then
			return a
		end
	end
	return pool[1]
end

local function runFight(b: Boss)
	b.invuln = true
	setAttr("BossInvuln", true)
	play(b, "Intro", 1)
	warnText(b.displayName .. "!", 3.4)
	sfx("Rumble", b.root, 1.2, 0.5)
	shake(0.5, 1.6)
	if not wait(b, 1.7) then
		return
	end
	ringWave(b.rootPos, PURPLE, 60, 1.2, 2)
	burst(b.rootPos + Vector3.new(0, 2, 0), PURPLE, 40, 40)
	if not wait(b, 0.4) then
		return
	end
	sfx("Thunder", b.root, 1.1, 0.55)
	shake(1.3, 1.4)
	if not wait(b, 1.3) then
		return
	end
	b.invuln = false
	setAttr("BossInvuln", false)
	play(b, "Idle", 1)
	setAttr("BossWarn", "")
	if BOSS_DEFS[b.kind].follow then
		task.spawn(followLoop, b)
	end
	wait(b, 1.2)

	local last: string? = nil
	local nextPassive = os.clock() + 4
	while alive(b) do
		if os.clock() - b.startedAt > MAX_FIGHT then
			finish(b, false)
			return
		end
		if #groundPlayers() == 0 then
			finish(b, false)
			return
		end
		if b.phaseRequest then
			phaseChange(b, b.phaseRequest)
			if not alive(b) then
				return
			end
		end
		local a = pickAttack(b, last)
		last = a
		local p3Mul = if b.phase >= 3 and BOSS_DEFS[b.kind].p3SpeedMul then BOSS_DEFS[b.kind].p3SpeedMul else 1
		b.speed = SPEED[b.phase] * p3Mul
		if a == "TailSwipe" then
			tailSwipe(b)
		elseif a == "Roar" then
			roar(b)
		elseif a == "MarkerBite" then
			markerBite(b)
		elseif a == "TentacleSpin" then
			tentacleSpin(b)
		elseif a == "InkTsunami" then
			inkTsunami(b)
		elseif a == "NibSlam" then
			nibSlam(b)
		elseif a == "InkGeysers" then
			inkGeysers(b)
		elseif a == "TentacleLanes" then
			tentacleLanes(b)
		elseif a == "AbyssVortex" then
			abyssVortex(b)
		else
			summon(b)
		end
		if not alive(b) then
			return
		end
		if b.phase == 3 and os.clock() > nextPassive then
			nextPassive = os.clock() + 5
			task.spawn(scribbleRows, 1, 5)
		end
		wait(b, 0.8 / b.speed)
	end
end

local function spawnBoss(requestedKind: string?): (boolean, string)
	if B then
		return false, B.displayName .. " is already here"
	end
	local kind: string
	if requestedKind and BOSS_DEFS[requestedKind] then
		kind = requestedKind
	else
		kind = if lastBossKind == "DoodleRex" then "Inktopus" else "DoodleRex"
	end
	local def = BOSS_DEFS[kind]
	local assets = SS:FindFirstChild("ETBAssets")
	local tpl = assets and assets:FindFirstChild(def.assetName)
	if not tpl then
		return false, def.displayName .. " model missing (ServerStorage.ETBAssets." .. def.assetName .. ")"
	end
	local list = groundPlayers()
	if #list == 0 then
		return false, "No players near the board"
	end
	lastBossKind = kind
	local model = tpl:Clone() :: Model
	local sc = def.scale
	if sc ~= 1 then
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") and p.Name ~= "RootPart" then
				p.Size *= sc
			end
		end
	end
	local root = model.PrimaryPart :: Part
	local baseCF = CFrame.lookAt(def.rootPos, def.rootPos + Vector3.new(0, 0, 1)) -- (followers start here every fight)
	root.CFrame = baseCF
	model:SetAttribute("S", sc)
	model:SetAttribute("Anim", "Intro")
	model:SetAttribute("AnimT0", workspace:GetServerTimeNow())
	model:SetAttribute("AnimSpeed", 1)

	local maxHp = math.floor((BASE_HP + HP_PER_EXTRA * math.max(0, math.min(#list, 4) - 1)) * (def.hpMult or 1) * (FEW_PLAYER_HP[math.max(1, #list)] or 1) + 0.5)
	local b: Boss = {
		kind = kind, rig = def.rig, scale = sc, displayName = def.displayName, rootPos = def.rootPos,
		model = model, root = root, hp = maxHp, maxHp = maxHp, phase = 1, anim = "Intro", t0 = workspace:GetServerTimeNow(),
		speed = 1, exposed = {}, invuln = true, done = false, hits = {}, lastHit = {}, minions = {}, baseCF = baseCF,
		startedAt = os.clock(), weak = {},
	}
	local rest = def.rig.solve(def.rig.pose("Idle", 0), baseCF, sc)
	for _, name in def.rig.WeakPoints do
		local part = model:FindFirstChild(name) :: Part
		local hidden = (kind == "Inktopus")
		if hidden then
			part.Transparency = 1
		end
		local light = Instance.new("Highlight")
		light.Enabled = false
		light.FillColor = YELLOW
		light.OutlineColor = Color3.new(1, 1, 1)
		light.FillTransparency = 0.45
		light.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		light.Parent = part
		local hit = Instance.new("Part")
		hit.Name = "Hit_" .. name
		hit.Shape = Enum.PartType.Ball
		hit.Size = Vector3.one * 18
		hit.Transparency = 1
		hit.Anchored = true
		hit.CanCollide = false
		hit.CanTouch = false
		hit.CanQuery = true
		hit.CastShadow = false
		hit:SetAttribute("Weak", name)
		hit.CFrame = rest[name]
		hit.Parent = model
		CollectionService:AddTag(hit, "RexHit")
		local tag = Instance.new("BillboardGui")
		tag.Size = UDim2.fromOffset(190, 48)
		tag.StudsOffsetWorldSpace = Vector3.new(0, 10, 0)
		tag.AlwaysOnTop = true
		tag.MaxDistance = 420
		tag.Enabled = false
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Text = "WEAK POINT"
		l.TextScaled = true
		l.Font = Enum.Font.FredokaOne
		l.TextColor3 = YELLOW
		local st = Instance.new("UIStroke")
		st.Thickness = 2
		st.Parent = l
		l.Parent = tag
		tag.Adornee = hit
		tag.Parent = hit
		b.weak[name] = { part = part, hit = hit, light = light, tag = tag, color = part.Color, material = part.Material, hidden = hidden }
	end
	for name, cf in rest do
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") and name ~= "Root" then
			p.CFrame = cf
		end
	end
	model.Parent = workspace
	B = b
	setAttr("BossActive", true)
	setAttr("BossName", def.displayName)
	setAttr("CannonFight", def.cannon == true)
	setWeapon(if def.weapon == "fan" then "fan" else "cannon")
	setAttr("BossHp", maxHp)
	setAttr("BossMax", maxHp)
	setAttr("BossPhase", 1)
	setAttr("BossInvuln", true)
	setAttr("BossExposed", "")
	Data.notifyAll(def.displayName .. " has appeared in the classroom!", "warn")
	task.spawn(function()
		runFight(b)
	end)
	return true, def.displayName .. " spawned"
end

-- eraser hits (BossClient sends the part the player is rubbing) -----------------------------------------------------------
hitRemote.OnServerEvent:Connect(function(player: Player, part: any)
	local b = B
	if not b or b.done or typeof(part) ~= "Instance" or not part:IsA("BasePart") or not CollectionService:HasTag(part, "RexHit") then
		return
	end
	local ch = player.Character
	local head = ch and ch:FindFirstChild("Head") :: BasePart?
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not head or not hum or hum.Health <= 0 or not C.heldTool(ch) then
		return
	end
	local now = os.clock()
	if b.lastHit[player] and now - b.lastHit[player] < HIT_COOLDOWN then
		return
	end
	local toolId = player:GetAttribute("ToolEquipped")
	local tool = C.toolStats(toolId)
	local reach = Data.stat(player, "Reach") + tool.reach + 65
	local dmg = math.ceil((tool.hit + Data.level(player, "ScribblerSlayer")) * C.bossDamageMultiplier(player))
	Data.scrub(player)
	local weak = part:GetAttribute("Weak")
	local minion = part:GetAttribute("MinionId")
	if weak and part:IsDescendantOf(b.model) then
		if b.invuln or not b.exposed[weak] or isCannon(b) then
			return
		end
		local at = solveNow(b)[weak].Position
		if (head.Position - at).Magnitude > reach + 8 then
			return
		end
		b.lastHit[player] = now
		damage(b, player, dmg)
		fx:FireClient(player, "dmg", at, dmg)
		burst(at, YELLOW, 5, 18)
	elseif minion and b.minions[minion] and part:IsDescendantOf(minionFolder) then
		local mn = b.minions[minion]
		local at = mn.model:GetPivot().Position
		if (head.Position - at).Magnitude > reach then
			return
		end
		b.lastHit[player] = now
		mn.hp -= dmg
		b.hits[player] = (b.hits[player] or 0) + dmg * 0.5
		fx:FireClient(player, "dmg", at + Vector3.new(0, 3, 0), dmg)
		burst(at, Color3.new(1, 1, 1), 4, 16)
		if mn.hp <= 0 then
			killMinion(b, minion)
		end
	end
end)

-- BOSSES BY BOARD % (2026-12-01, user): on EVERY board, DOODLE REX comes when the board is 50% clean and INKTOPUS at
-- 75% (if Rex is still fighting, Inktopus waits for it to go). Each comes once per board; a new board resets that.
-- BOSS_AT v2 (2026-12-02, user): Rex at 50%, Inktopus at 70%; never at 100% (the board is changing then).
-- BOSS_AT v3 (2026-12-08, early-game fix): Rex at 10% (~6 min for a new solo player), Inktopus at 40%.
-- World 2 now unlocks when INKTOPUS is erased (Rex came at 50% before, so the portal still opens about as late).
local BOSS_AT = { { kind = "DoodleRex", at = 10 }, { kind = "Inktopus", at = 40 } }
local lastRound = RS:GetAttribute("Round" .. ZONE_ID)
local cameThisBoard: { [string]: boolean } = {}
finishedEv.Event:Connect(function(zoneId: number)
	if zoneId == ZONE_ID then
		-- the next board re-arms both bosses once it is seen below 5% (the loop below); clearing here made Rex
		-- come at 100% while the finished board was still showing 100%
	end
end)
task.spawn(function()
	local lowSeen = true
	while true do
		task.wait(0.5)
		local pct = RS:GetAttribute("Clean" .. ZONE_ID) or 0
		local round = RS:GetAttribute("Round" .. ZONE_ID)
		if round ~= lastRound then -- a fresh board (also after an admin reset); 2026-12-08: by Round, not "below 5%"
			lastRound = round
			table.clear(cameThisBoard)
		end
		if not B and not workspace:FindFirstChild("Scribbler") then -- 2026-12-08: wait for an active Scribbler to go first
			for _, s in BOSS_AT do
				if not cameThisBoard[s.kind] and pct >= s.at and pct < 100 then
					cameThisBoard[s.kind] = true
					spawnBoss(s.kind)
					break
				end
			end
		end
	end
end)

local spawnFn = Instance.new("BindableFunction")
spawnFn.Name = "Spawn"
spawnFn.OnInvoke = spawnBoss
spawnFn.Parent = script

Players.PlayerRemoving:Connect(function(p)
	lastHurt[p] = nil
	lastPour[p] = nil
	local b = B
	if b then
		b.hits[p] = nil
		b.lastHit[p] = nil
	end
end)

