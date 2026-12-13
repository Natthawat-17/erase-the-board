-- WORLD 3 EXTRA BOSS: THE KITSUNE (Claude; model by agy; attacks picked by the user, 2026-12-04). She comes when 50% of the
-- SCROLL BOARD is clean, once per board (the Oni Shogun comes at 75%). Built on ShogunServer: same remotes, HUD and weak point.
--   FOXFIRE      pink circles on the floor, then fire falls on them: get out
--   NINE TAILS   she leaps and spins, a ring races along the floor: jump / fly over it
--   CLONES       two fakes appear: only the real one has foxfire flames around her. Rub the real mask
--   INK SPRAY    she spits ink on the scroll
-- Then she is TIRED: rub her mask. At 70% HP the mask breaks and the glowing core under it is the weak point.
-- KitsuneClient moves and animates her (model attributes Root / Clip / ClipT0). ServerStorage.KitsuneClone = the cheap fake.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local C = require(RS.Shared.Config)
local Clips = require(RS.Shared.KitsuneClips)
local Sounds = require(RS.Shared.Sounds)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local COMES_AT = 50
local SCALE = 2.8
local HOME = Vector3.new(0, 2, -70)
local ARENA = { x = 330, zMin = -205, zMax = 200 }
local BASE_HP, HP_PER_EXTRA = 1200, 500
local EXPOSE_SECONDS = { 7, 6, 5 }
local SPEED = { 1, 1.15, 1.3 }
local PHASE_AT = { 0.7, 0.3 }
local HIT_COOLDOWN = 0.12
local MAX_FIGHT = 600
local CLONE_SECONDS = 14
local REWARD_CENTS = 500000 -- $5,000 (x0.6 .. x1.4 by share of the damage)
local SUMI_INK = 6
local PINK = Color3.fromRGB(255, 80, 180)
local WHITE = Color3.fromRGB(255, 240, 250)
local INK = Color3.fromRGB(16, 16, 22)
local YELLOW = Color3.fromRGB(255, 225, 70)

local remotes = RS:WaitForChild("Remotes")
local function remote(name: string): RemoteEvent
	local r = remotes:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local hitRemote, fx = remote("BossHit"), remote("BossFX")
local api = script.Parent:WaitForChild("BoardServer"):WaitForChild("DroneApi") :: BindableFunction
local rng = Random.new()

type Boss = {
	model: Model, pos: Vector3, goal: Vector3, moveSpeed: number, face: Vector3, rootCF: CFrame, sentAt: number,
	hp: number, maxHp: number, phase: number, phaseRequest: number?, speed: number, exposed: boolean, invuln: boolean,
	done: boolean, leaving: boolean?, hits: { [Player]: number }, lastHit: { [Player]: number }, startedAt: number,
	hit: BasePart, tag: BillboardGui, fakes: { Model }, found: boolean?, hiding: boolean?,
}
local B: Boss? = nil
local fxFolder = Instance.new("Folder")
fxFolder.Name = "KitsuneFX"
fxFolder.Parent = workspace

-- helpers ------------------------------------------------------------------------------------------------------------
local function alive(b: Boss): boolean
	return B == b and not b.done
end

local function wait(b: Boss, sec: number): boolean
	local t = os.clock() + sec
	while os.clock() < t do
		if not alive(b) then
			return false
		end
		task.wait(0.03)
	end
	return alive(b)
end

local function sfx(name: string, at: Vector3, volume: number?, pitch: number?)
	local def = Sounds.IDS[name]
	if not def then
		return
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. def.id
	s.Volume = def.volume * (volume or 1) * 1.6
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 800
	s.RollOffMinDistance = 80
	s.Parent = a
	s:Play()
	Debris:AddItem(a, 8)
end

local function burst(at: Vector3, colour: Color3, count: number, speed: number?, size: number?)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(colour)
	e.Size = NumberSequence.new(size or 2.4, 0)
	e.Lifetime = NumberRange.new(0.6, 1.4)
	e.Speed = NumberRange.new((speed or 30) * 0.5, speed or 30)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -30, 0)
	e.Enabled = false
	e.Parent = a
	e:Emit(count)
	Debris:AddItem(a, 2.5)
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

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include
local function floorY(at: Vector3): number
	local map = workspace:FindFirstChild("Map")
	local ground = map and map:FindFirstChild("Ground")
	if not ground then
		return 2
	end
	floorParams.FilterDescendantsInstances = { ground }
	local r = workspace:Raycast(Vector3.new(at.X, 60, at.Z), Vector3.new(0, -100, 0), floorParams)
	return if r then r.Position.Y else 2
end

local function shell(center: Vector3, colour: Color3, maxRadius: number, seconds: number): Part
	local d = newPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 6, Color = colour, Transparency = 0.5, CFrame = CFrame.new(center), Material = Enum.Material.ForceField })
	TweenService:Create(d, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = Vector3.one * maxRadius * 2, Transparency = 0.92 }):Play()
	Debris:AddItem(d, seconds + 0.1)
	return d
end

local function shake(magnitude: number, seconds: number)
	fx:FireAllClients("shake", magnitude, seconds, HOME)
end

local function setAttr(name: string, v: any)
	RS:SetAttribute(name, v)
end

local function warnText(text: string, seconds: number)
	setAttr("BossWarn", text)
	setAttr("BossWarnUntil", workspace:GetServerTimeNow() + seconds)
end

local function clip(model: Model, name: string, speed: number?)
	model:SetAttribute("Clip", name)
	model:SetAttribute("ClipT0", workspace:GetServerTimeNow())
	model:SetAttribute("ClipSpeed", speed or 1)
end

local function inArena(p: Vector3): Vector3
	return Vector3.new(math.clamp(p.X, -ARENA.x, ARENA.x), p.Y, math.clamp(p.Z, ARENA.zMin, ARENA.zMax))
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 0.01 then f.Unit else Vector3.new(0, 0, 1)
end

-- where the mask is (the server does not run the animation: rest or tired estimate, the hit check allows slack)
local function maskPos(b: Boss): Vector3
	local m = if b.exposed and not b.hiding then Clips.MASK_TIRED else Clips.MASK
	return (b.rootCF * CFrame.new(m * SCALE)).Position
end

-- players in the courtyard -----------------------------------------------------------------------------------------------
local function arenaPlayers(): { { player: Player, root: BasePart } }
	local list = {}
	for _, p in Players:GetPlayers() do
		local ch = p.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and math.abs(root.Position.X) < 470 and root.Position.Z > -320 and root.Position.Z < 320 then
			table.insert(list, { player = p, root = root })
		end
	end
	return list
end

local function grounded(root: BasePart): boolean
	return root.Position.Y - floorY(root.Position) < 5
end

local function hurt(p: Player, from: Vector3, root: BasePart, force: number, stun: number)
	local away = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)
	fx:FireClient(p, "hit", away, force, stun)
end

local function nearestPlayer(from: Vector3)
	local best, bd = nil, 1e9
	for _, e in arenaPlayers() do
		local d = (e.root.Position - from).Magnitude
		if d < bd then
			best, bd = e, d
		end
	end
	return best
end

-- movement (root attribute ~12 Hz, KitsuneClient smooths) ---------------------------------------------------------------------
RunService.Heartbeat:Connect(function(dt)
	local b = B
	if not b or (b.done and not b.leaving) then
		return
	end
	local d = b.goal - b.pos
	local step = b.moveSpeed * dt
	b.pos = if d.Magnitude <= step then b.goal else b.pos + d.Unit * step
	b.rootCF = CFrame.lookAt(b.pos, b.pos + b.face)
	local now = os.clock()
	if now - b.sentAt > 0.08 then
		b.sentAt = now
		b.model:SetAttribute("Root", b.rootCF)
		if not b.exposed then
			b.hit.CFrame = CFrame.new(maskPos(b)) -- KitsuneClient puts it exactly on the mask
		end
	end
end)

local function moveTo(b: Boss, goal: Vector3, speed: number, face: Vector3?)
	b.goal = goal
	b.moveSpeed = speed
	if face then
		b.face = flat(face)
	end
end

local function arrive(b: Boss, timeout: number): boolean
	local t = os.clock() + timeout
	while (b.goal - b.pos).Magnitude > 1 and os.clock() < t do
		if not wait(b, 0.05) then
			return false
		end
	end
	return alive(b)
end

-- walk (Walk clip) to a point, facing where he goes
local function walkTo(b: Boss, goal: Vector3, speed: number): boolean
	goal = inArena(goal)
	if (goal - b.pos).Magnitude < 3 then
		return alive(b)
	end
	clip(b.model, "Walk", speed / 45)
	moveTo(b, goal, speed, goal - b.pos)
	local ok = arrive(b, (goal - b.pos).Magnitude / speed + 2)
	if alive(b) then
		clip(b.model, "Idle")
	end
	return ok
end

-- weak point --------------------------------------------------------------------------------------------------------------
local function weakName(b: Boss): string
	return if b.phase >= 2 then "FOX CORE" else "FOX MASK"
end

local function setExposed(b: Boss, on: boolean)
	b.exposed = on
	b.tag.Enabled = on
	b.hit.Transparency = if on then 0.6 else 1 -- a yellow glow (her outline hides a second Highlight)
	setAttr("BossExposed", if on then weakName(b) else "")
end

local function expose(b: Boss)
	if not alive(b) then
		return
	end
	local e = nearestPlayer(b.pos)
	moveTo(b, b.pos, 1, if e then e.root.Position - b.pos else Vector3.zAxis)
	clip(b.model, "Tired")
	sfx("ShogunBoom", b.pos, 0.6, 1.2)
	shake(0.4, 0.4)
	setExposed(b, true)
	warnText("SHE'S TIRED! ERASE HER " .. weakName(b) .. "!", 2)
	local stop = os.clock() + EXPOSE_SECONDS[b.phase]
	while os.clock() < stop and alive(b) and not b.phaseRequest do
		task.wait(0.1)
	end
	setExposed(b, false)
	if alive(b) then
		clip(b.model, "Idle")
		wait(b, 0.6)
	end
end

local function smoke(at: Vector3)
	for _, c in { WHITE, PINK } do
		burst(at + Vector3.new(0, 40, 0), c, 45, 90, 22)
	end
	sfx("Whoosh", at, 1, 0.8)
end

-- attacks -------------------------------------------------------------------------------------------------------------------
local burned: { [Player]: number } = {} -- one burn every 2.5 s at most
local function fireball(b: Boss, at: Vector3, spd: number)
	local floor = Vector3.new(at.X, floorY(at) + 0.3, at.Z)
	local disc = newPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 34, 34), Color = PINK, Transparency = 0.7,
		CFrame = CFrame.new(floor) * CFrame.Angles(0, 0, math.pi / 2) })
	TweenService:Create(disc, TweenInfo.new(1.2 / spd), { Transparency = 0.25 }):Play()
	Debris:AddItem(disc, 1.6 / spd + 0.2)
	if not wait(b, 1.2 / spd) then
		return
	end
	local ball = newPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 11, Color = PINK, CFrame = CFrame.new(floor + Vector3.new(0, 110, 0)) })
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat = 26, 18
	fire.Color, fire.SecondaryColor = PINK, WHITE
	fire.Parent = ball
	TweenService:Create(ball, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = floor }):Play()
	task.wait(0.4)
	ball:Destroy()
	disc:Destroy()
	burst(floor, PINK, 24, 45, 5)
	shell(floor, PINK, 18, 0.35)
	sfx("ShogunBoom", floor, 0.35, 1.7)
	for _, e in arenaPlayers() do
		local rel = e.root.Position - floor
		if Vector3.new(rel.X, 0, rel.Z).Magnitude < 18 and rel.Y < 22 and os.clock() - (burned[e.player] or 0) > 2.5 then
			burned[e.player] = os.clock()
			hurt(e.player, floor, e.root, 65, 0.7)
		end
	end
end

local function foxfire(b: Boss)
	local spd = b.speed
	moveTo(b, b.pos, 1, Vector3.zAxis)
	clip(b.model, "Cast", spd)
	warnText("FOXFIRE! Get out of the circles!", 2)
	for _ = 1, 3 + b.phase do
		for _, e in arenaPlayers() do
			local p = e.root.Position
			task.spawn(fireball, b, p, spd)
			for _ = 1, 2 do
				task.spawn(fireball, b, inArena(p + Vector3.new(rng:NextNumber(-60, 60), 0, rng:NextNumber(-60, 60))), spd)
			end
		end
		if not wait(b, 0.9 / spd) then
			return
		end
	end
	wait(b, 1.4 / spd)
	expose(b)
end

local function tailSweep(b: Boss)
	local spd = b.speed
	local e = nearestPlayer(b.pos)
	if e and (e.root.Position - b.pos).Magnitude > 120 then
		local to = e.root.Position - b.pos
		walkTo(b, b.pos + flat(to) * (Vector3.new(to.X, 0, to.Z).Magnitude - 90), 75 * spd)
	end
	for _ = 1, b.phase do
		clip(b.model, "Cast", 1.3 * spd)
		warnText("NINE TAILS! Jump over the ring!", 1.3 / spd)
		if not wait(b, 1.1 / spd) then
			return
		end
		clip(b.model, "Sweep")
		sfx("Whoosh", b.pos, 1.3, 0.6)
		local from, y, face0 = b.pos, floorY(b.pos) + 0.5, b.face
		-- 20 neon blocks = the ring (one small part each, cheap to move)
		local ring = {}
		for i = 1, 20 do
			ring[i] = newPart({ Color = if i % 2 == 0 then PINK else WHITE, Transparency = 0.15, Size = Vector3.new(8, 5, 4) })
		end
		local hitSet: { [Player]: boolean } = {}
		local t0 = os.clock()
		while alive(b) do
			local t = os.clock() - t0
			local r = 25 + t * 110 * spd
			if r > 230 then
				break
			end
			b.face = CFrame.Angles(0, math.min(t / 1.2, 1) * math.pi * 2, 0):VectorToWorldSpace(face0)
			for i, p in ring do
				local a = i / #ring * math.pi * 2
				p.Size = Vector3.new(r * 0.33, 5, 4)
				p.CFrame = CFrame.new(from.X, y + 2, from.Z) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -r)
			end
			for _, pe in arenaPlayers() do
				local rel = pe.root.Position - from
				local d = Vector3.new(rel.X, 0, rel.Z).Magnitude
				if not hitSet[pe.player] and math.abs(d - r) < 7 and pe.root.Position.Y - y < 7 then
					hitSet[pe.player] = true
					hurt(pe.player, from, pe.root, 80, 0.9)
				end
			end
			task.wait(0.03)
		end
		for _, p in ring do
			p:Destroy()
		end
		b.face = face0
		if not alive(b) then
			return
		end
	end
	clip(b.model, "Idle")
	wait(b, 0.5)
	expose(b)
end

local function dropFakes(b: Boss)
	for _, m in b.fakes do
		if m.Parent then
			smoke(m:GetPivot().Position)
			m:Destroy()
		end
	end
	b.fakes = {}
end

local buildModel: (string, CFrame) -> (Model, BasePart)
local function clones(b: Boss)
	local spots = { Vector3.new(-125, 2, -60), Vector3.new(0, 2, -90), Vector3.new(125, 2, -60) }
	warnText("CLONES! The real one has FOXFIRE FLAMES. Rub her mask!", 4)
	smoke(b.pos)
	local real = rng:NextInteger(1, 3)
	for i, p in spots do
		smoke(p)
		local cf = CFrame.lookAt(p, p + Vector3.zAxis)
		if i == real then
			b.pos, b.goal, b.face, b.rootCF = p, p, Vector3.zAxis, cf
			b.model:SetAttribute("Root", cf)
		else
			local m, hit = buildModel("KitsuneClone", cf)
			hit:SetAttribute("Fake", true)
			if b.phase >= 2 then
				for _, d in m:GetDescendants() do
					if d.Name:sub(1, 6) == "mask__" then
						d:Destroy()
					end
				end
			end
			m.Parent = workspace
			table.insert(b.fakes, m)
		end
	end
	for _, m in { b.model, table.unpack(b.fakes) } do
		clip(m, "Idle")
	end
	b.found, b.hiding, b.exposed = false, true, true
	setAttr("BossExposed", "THE REAL ONE")
	local stop = os.clock() + CLONE_SECONDS
	while os.clock() < stop and alive(b) and not b.found and not b.phaseRequest do
		task.wait(0.1)
	end
	b.hiding, b.exposed = false, false
	setAttr("BossExposed", "")
	dropFakes(b)
	if not alive(b) then
		return
	end
	if b.found then
		expose(b)
	else
		foxfire(b) -- nobody found her
	end
end

local function inkSpray(b: Boss)
	local spd = b.speed
	local zone = C.Zones[ZONE_ID]
	warnText("SHE'S SPITTING INK ON THE SCROLL!", 2)
	if not walkTo(b, Vector3.new(rng:NextNumber(-120, 120), 2, -175), 90 * spd) then
		return
	end
	moveTo(b, b.pos, 1, -Vector3.zAxis)
	if not wait(b, 0.5) then
		return
	end
	for _ = 1, 3 + b.phase do
		clip(b.model, "Cast", 2 * spd)
		if not wait(b, 0.7 / spd) then
			return
		end
		local mouth = b.pos + Vector3.new(0, 110, -55)
		burst(mouth, INK, 40, 60, 5)
		sfx("InkSplash", mouth, 1.0, 0.8)
		local x, y = zone.width * rng:NextNumber(0.15, 0.85), zone.height * rng:NextNumber(0.2, 0.8)
		for _ = 1, 7 do -- one fat blob and its drops
			local px, py = x + rng:NextNumber(-45, 45), y + rng:NextNumber(-45, 45)
			api:Invoke("ink", ZONE_ID, { px, py, px + 3, py + 3, rng:NextNumber(6, 22), 3, SUMI_INK })
		end
	end
	clip(b.model, "Idle")
	if walkTo(b, HOME, 80 * spd) then
		expose(b)
	end
end

-- phase 2 / end --------------------------------------------------------------------------------------------------------------
local function phaseChange(b: Boss, phase: number)
	b.phaseRequest = nil
	local breaks = b.phase == 1
	b.invuln = true
	setAttr("BossInvuln", true)
	clip(b.model, "Cast")
	warnText(if breaks then "HER MASK BREAKS!" else "SHE'S FURIOUS!", 3)
	sfx("OniRoar", b.pos, 1.0, 1.5)
	if not wait(b, 0.8) then
		return
	end
	local at = maskPos(b)
	for _, d in b.model:GetDescendants() do
		if breaks and d:IsA("BasePart") and d.Name:sub(1, 6) == "mask__" then
			d.Transparency = 1
		end
	end
	burst(at, WHITE, 60, 60, 5)
	burst(at, PINK, 40, 60, 4)
	shell(at, PINK, 70, 0.8)
	shake(1.2, 1)
	b.phase = phase
	setAttr("BossPhase", phase)
	if not wait(b, 1.6) then
		return
	end
	b.invuln = false
	setAttr("BossInvuln", false)
	clip(b.model, "Idle")
end

local function reward(b: Boss)
	local zone = C.Zones[ZONE_ID]
	local total = 0
	for _, dmg in b.hits do
		total += dmg
	end
	for p, dmg in b.hits do
		if p.Parent and dmg > 0 then
			local mult = 0.6 + 0.8 * math.min(1, dmg / math.max(1, total) * 2)
			local cents = math.floor(REWARD_CENTS * mult)
			local gems = math.ceil(zone.gems * 2 * mult * C.gemMultiplier(p))
			Data.addCents(p, cents)
			p:SetAttribute("Gems", (p:GetAttribute("Gems") or 0) + gems)
			Data.notify(p, "You erased the KITSUNE! +" .. C.money(cents) .. " +" .. gems .. " gems", "quest")
		end
	end
end

local function finish(b: Boss, beaten: boolean)
	if b.done then
		return
	end
	setExposed(b, false)
	b.done = true
	dropFakes(b)
	task.spawn(function()
		if beaten then
			clip(b.model, "Tired")
			warnText("THE KITSUNE IS ERASED!", 4)
			setAttr("BossHp", 0)
			sfx("OniRoar", b.pos, 1.0, 1.4)
			for k = 1, 6 do
				burst(b.pos + Vector3.new(rng:NextNumber(-40, 40), rng:NextNumber(10, 100), rng:NextNumber(-40, 40)), if k % 2 == 0 then PINK else WHITE, 30, 50, 5)
				task.wait(0.35)
			end
			sfx("Gong", b.pos, 1.2, 1.2)
		else
			Data.notifyAll("The Kitsune vanished in smoke...", "warn")
		end
		smoke(b.pos)
		b.model:Destroy()
		if beaten then
			reward(b)
			Data.notifyAll("The KITSUNE was erased!", "quest")
		end
		for _, k in { "BossMusic", "BossExposed", "BossWarn" } do
			setAttr(k, "")
		end
		B = nil
		setAttr("BossActive", false)
	end)
end

local function damage(b: Boss, p: Player, amount: number)
	b.hp = math.max(0, b.hp - amount)
	b.hits[p] = (b.hits[p] or 0) + amount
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

-- main loop ----------------------------------------------------------------------------------------------------------------
local ATTACKS: { [string]: (Boss) -> () } = { Foxfire = foxfire, Tails = tailSweep, Clones = clones, Ink = inkSpray }
local function runFight(b: Boss)
	smoke(HOME)
	clip(b.model, "Cast")
	warnText("THE NINE-TAILED KITSUNE!", 3.4)
	sfx("OniRoar", HOME, 1.1, 1.5)
	shake(0.8, 1.2)
	if not wait(b, 3) then
		return
	end
	clip(b.model, "Idle")
	b.invuln = false
	setAttr("BossInvuln", false)
	local bag: { string } = {}
	while alive(b) do
		if os.clock() - b.startedAt > MAX_FIGHT or #arenaPlayers() == 0 then
			finish(b, false)
			return
		end
		if b.phaseRequest then
			phaseChange(b, b.phaseRequest)
		end
		if #bag == 0 then -- every attack once, in a random order
			bag = { "Foxfire", "Tails", "Clones", "Ink" }
			rng:Shuffle(bag)
		end
		b.speed = SPEED[b.phase]
		local name = script:GetAttribute("Force") or table.remove(bag) -- Force: tests
		ATTACKS[name](b)
		wait(b, 0.8)
	end
end

-- spawn ----------------------------------------------------------------------------------------------------------------------
function buildModel(template: string, cf: CFrame): (Model, BasePart)
	local model = SS:FindFirstChild(template):Clone() :: Model
	model.Name = template .. "Boss"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model:ScaleTo(SCALE)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
		end
	end
	model:PivotTo(cf)
	model:SetAttribute("Root", cf)
	model:SetAttribute("S", SCALE)
	local hit = Instance.new("Part") -- the weak point ball, KitsuneClient keeps it on the mask
	hit.Name = "Hit_Mask"
	hit.Shape = Enum.PartType.Ball
	hit.Size = Vector3.one * 32
	hit.Transparency = 1
	hit.Color = YELLOW
	hit.Material = Enum.Material.Neon
	hit.Anchored = true
	hit.CanCollide, hit.CanTouch, hit.CanQuery = false, false, true
	hit.CastShadow = false
	hit.CFrame = cf * CFrame.new(Clips.MASK * SCALE)
	hit.Parent = model
	CollectionService:AddTag(hit, "RexHit")
	CollectionService:AddTag(model, "KitsuneRig")
	return model, hit
end

local function spawnBoss(): (boolean, string)
	if B or RS:GetAttribute("BossActive") then
		return false, "A boss is already here"
	end
	local list = arenaPlayers()
	if #list == 0 then
		return false, "No players in the courtyard"
	end
	local rootCF = CFrame.lookAt(HOME, HOME + Vector3.zAxis)
	local model, hit = buildModel("Kitsune", rootCF)
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(190, 44)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 24, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 600
	tag.Enabled = false
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "ERASE HERE"
	l.TextScaled = true
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = YELLOW
	local st = Instance.new("UIStroke")
	st.Thickness = 2
	st.Parent = l
	l.Parent = tag
	tag.Adornee = hit
	tag.Parent = hit
	local maxHp = BASE_HP + HP_PER_EXTRA * math.max(0, math.min(#list, 4) - 1)
	local b: Boss = {
		model = model, pos = HOME, goal = HOME, moveSpeed = 1, face = Vector3.zAxis, rootCF = rootCF, sentAt = 0,
		hp = maxHp, maxHp = maxHp, phase = 1, speed = 1, exposed = false, invuln = true, done = false,
		hits = {}, lastHit = {}, startedAt = os.clock(), hit = hit, tag = tag, fakes = {},
	}
	model.Parent = workspace
	B = b
	for k, v in { BossName = "KITSUNE", BossHp = maxHp, BossMax = maxHp, BossPhase = 1, BossInvuln = true, BossExposed = "", BossMusic = "MusicShogun", BossActive = true } do
		setAttr(k, v)
	end
	Data.notifyAll("The KITSUNE has come to the citadel!", "warn")
	task.spawn(runFight, b)
	return true, "Kitsune spawned"
end

-- eraser hits (BossClient sends the part the player is rubbing) ------------------------------------------------------------
hitRemote.OnServerEvent:Connect(function(player: Player, part: any)
	local b = B
	if not b or b.done or typeof(part) ~= "Instance" or not part:IsA("BasePart") or part.Name ~= "Hit_Mask" then
		return
	end
	local ch = player.Character
	local head = ch and ch:FindFirstChild("Head") :: BasePart?
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local now = os.clock()
	if not head or not hum or hum.Health <= 0 or not C.heldTool(ch) or (b.lastHit[player] and now - b.lastHit[player] < HIT_COOLDOWN) then
		return
	end
	local tool = C.toolStats(player:GetAttribute("ToolEquipped"))
	local reach = Data.stat(player, "Reach") + tool.reach + 80
	local i = part:GetAttribute("Fake") and table.find(b.fakes, part.Parent :: any)
	if i then
		local m = b.fakes[i]
		if (head.Position - part.Position).Magnitude < reach + 20 then -- a fake: it pops and throws you back
			b.lastHit[player] = now
			table.remove(b.fakes, i)
			smoke(m:GetPivot().Position)
			m:Destroy()
			hurt(player, part.Position, head, 70, 0.8)
			Data.notify(player, "That was a fake!", "warn")
		end
		return
	end
	if not part:IsDescendantOf(b.model) or b.invuln or not b.exposed or (head.Position - maskPos(b)).Magnitude > reach then
		return
	end
	b.lastHit[player] = now
	Data.scrub(player)
	if b.hiding then
		b.found = true
	end
	local dmg = math.ceil((tool.hit + Data.level(player, "ScribblerSlayer")) * C.bossDamageMultiplier(player))
	damage(b, player, dmg)
	fx:FireClient(player, "dmg", part.Position, dmg)
	burst(part.Position, YELLOW, 5, 18)
end)

-- she comes when half of the board is clean, once per board ------------------------------------------------------------------
local came = false
local function check()
	local pct = RS:GetAttribute("Clean" .. ZONE_ID) or 0
	if pct < 5 then
		came = false -- a new board
	elseif not came and pct >= COMES_AT and not RS:GetAttribute("BossActive") then
		came = spawnBoss()
	end
end
RS:GetAttributeChangedSignal("Clean" .. ZONE_ID):Connect(check)

-- a copy the clients load before she comes (KitsuneClient, at 35%)
local pre = SS:WaitForChild("Kitsune"):Clone()
pre.Name = "KitsunePreload"
pre.Parent = RS

local spawnFn = Instance.new("BindableFunction")
spawnFn.Name = "Spawn"
spawnFn.OnInvoke = spawnBoss
spawnFn.Parent = script

Players.PlayerRemoving:Connect(function(p)
	local b = B
	if b then
		b.hits[p] = nil
		b.lastHit[p] = nil
	end
	burned[p] = nil
end)
-- Studio only: /kitsune in the chat calls her
if RunService:IsStudio() then
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "Kitsune"
	cmd.PrimaryAlias = "/kitsune"
	cmd.Triggered:Connect(spawnBoss)
	cmd.Parent = game:GetService("TextChatService")
end
