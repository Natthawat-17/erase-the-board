-- WORLD 2 BOSS: THE GHOST LIBRARIAN (made by Claude; the model is the user's design sheet, voxel meshes by Claude, the
-- motion / attacks / AI are mine). When the GRAND BOARD is cleaned the next board comes back WITH her
-- (BoardServer.Finished -> spawn after the reset). Admin panel > BOARD > "Ghost Librarian" spawns her now.
-- 3 phases (HP 100-70 / 70-30 / 30-0), attacks:
--   BOOK BARRAGE   books fly at where players stand (red circles warn first): keep moving
--   SHHH WAVE      "SHHHH!" sound-wave shells spread out: be in the air (jump / jetpack) when one reaches you
--   CURSE REWRITE  she flies across the board writing cursed ink back over what you erased
--   GHOST BOOKS    (phase 2+) little flying books chase players: erase them
-- After every attack she is TIRED for a few seconds and her MAGIC BOOK glows: hold your eraser on it to hit her
-- (BossClient sends the hits, the same remotes / HUD as Doodle Rex). Motion: the server moves one root CFrame (model
-- attribute "Root" + "Mood"); LibrarianClient places the parts with Shared/LibrarianRig, so it looks smooth.
-- Rewards: cash + gems for everyone who hit her.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local C = require(RS.Shared.Config)
local Rig = require(RS.Shared.LibrarianRig)
local Sounds = require(RS.Shared.Sounds)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local NAME = "GHOST LIBRARIAN"
local HOME = Rig.HOME
local S = Rig.SCALE
local BASE_HP, HP_PER_EXTRA = 1500, 600
local EXPOSE_SECONDS = { 6.5, 5.5, 4.5 } -- how long the magic book stays open, by phase
local SPEED = { 1, 1.15, 1.3 } -- attack speed by phase
local PHASE_AT = { 0.7, 0.3 }
local HIT_COOLDOWN = 0.12
local MINION_HP = 9
local MAX_MINIONS = 6
local MAX_FIGHT = 600
local REWARD_CENTS = 300000 -- $3,000 (x0.6 .. x1.4 by share of the damage)
local CURSE_INK = 6 -- BoardRenderClient LIB_PATTERN colour: lilac cursed writing
local YELLOW = Color3.fromRGB(255, 225, 70)
local PURPLE = Color3.fromRGB(165, 90, 235)
local LILAC = Color3.fromRGB(220, 170, 255)
local RED = Color3.fromRGB(255, 70, 110)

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
	model: Model,
	pos: Vector3, -- root position now
	goal: Vector3, -- where she is floating to
	moveSpeed: number,
	face: Vector3, -- the way she looks (+Z = the hall, -Z = the board)
	rootCF: CFrame,
	sentAt: number,
	mood: string,
	hp: number,
	maxHp: number,
	phase: number,
	phaseRequest: number?,
	speed: number,
	exposed: boolean,
	invuln: boolean,
	done: boolean,
	leaving: boolean?, -- floating away after a lost fight (the mover keeps running)
	hits: { [Player]: number },
	lastHit: { [Player]: number },
	minions: { [number]: any },
	startedAt: number,
	book: BasePart,
	bookColor: Color3,
	bookMaterial: Enum.Material,
	light: Highlight,
	tag: BillboardGui,
}
local B: Boss? = nil
local fxFolder = Instance.new("Folder")
fxFolder.Name = "BossFX"
fxFolder.Parent = workspace
local minionFolder = Instance.new("Folder")
minionFolder.Name = "GhostBooks"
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
	s.RollOffMaxDistance = 600
	s.RollOffMinDistance = 60
	s.Parent = a
	s:Play()
	Debris:AddItem(a, 8)
end

local function burst(at: Vector3, colour: Color3, count: number, speed: number?)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(colour)
	e.Size = NumberSequence.new(1.8, 0)
	e.Lifetime = NumberRange.new(0.6, 1.3)
	e.Speed = NumberRange.new((speed or 24) * 0.5, speed or 24)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -20, 0)
	e.LightEmission = 0.5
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

-- the floor (stage or hall floor) under a point
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include
local function floorY(at: Vector3): number
	local lib = workspace:FindFirstChild("Library")
	if not lib then
		return 0
	end
	floorParams.FilterDescendantsInstances = { lib }
	local r = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -300, 0), floorParams)
	return if r then r.Position.Y else 0
end

-- warning circle on the floor
local function floorDisc(center: Vector3, radius: number, colour: Color3, seconds: number): Part
	local d = newPart({
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, radius * 2, radius * 2), Color = colour, Transparency = 0.7,
		CFrame = CFrame.new(center.X, center.Y + 0.2, center.Z) * CFrame.Angles(0, 0, math.pi / 2),
	})
	TweenService:Create(d, TweenInfo.new(seconds / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), { Transparency = 0.3 }):Play()
	Debris:AddItem(d, seconds + 0.2)
	return d
end

-- a growing see-through sphere (the SHHH sound wave / phase blasts)
local function shell(center: Vector3, colour: Color3, maxRadius: number, seconds: number): Part
	local d = newPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4, Color = colour, Transparency = 0.55, CFrame = CFrame.new(center), Material = Enum.Material.ForceField })
	TweenService:Create(d, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = Vector3.one * maxRadius * 2, Transparency = 0.9 }):Play()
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

local function setMood(b: Boss, mood: string)
	b.mood = mood
	b.model:SetAttribute("Mood", mood)
end

local function chest(b: Boss): Vector3
	return b.pos + Vector3.new(0, 0, b.face.Z * 1.5 * S)
end

-- board ink (she writes the curse back) -----------------------------------------------------------------------------------
local function inkLine(ax: number, ay: number, bx: number, by: number, r: number)
	api:Invoke("ink", ZONE_ID, { ax, ay, bx, by, r, 2, CURSE_INK })
end

local function scribbleRows(rows: number)
	local zone = C.Zones[ZONE_ID]
	for i = 1, rows do
		local y = zone.height * (0.12 + 0.76 * rng:NextNumber())
		local px, py = 40, y
		for k = 1, 24 do
			local nx = 40 + k * (zone.width - 80) / 24
			local ny = y + (if k % 2 == 0 then -22 else 22)
			inkLine(px, py, nx, ny, 7)
			px, py = nx, ny
			task.wait(0.015)
		end
	end
end

-- players in the hall ------------------------------------------------------------------------------------------------
local function hallPlayers(): { { player: Player, root: BasePart } }
	local list = {}
	for _, p in Players:GetPlayers() do
		local ch = p.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(HOME.X, 0, HOME.Z)).Magnitude < 360 then
			table.insert(list, { player = p, root = root })
		end
	end
	return list
end

local function grounded(root: BasePart): boolean
	return root.Position.Y - floorY(root.Position) < 4.6
end

-- knock a player (the client moves its own character, see BossClient)
local function hurt(p: Player, from: Vector3, root: BasePart, force: number, stun: number)
	local away = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)
	fx:FireClient(p, "hit", away, force, stun)
end

-- movement: the root glides to b.goal; the clients get the root ~12 times a second and smooth it ------------------------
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
	end
end)

local function moveTo(b: Boss, goal: Vector3, speed: number, face: Vector3?)
	b.goal = goal
	b.moveSpeed = speed
	if face then
		b.face = face
	end
end

-- wait until she has (almost) arrived
local function arrive(b: Boss, timeout: number): boolean
	local t = os.clock() + timeout
	while (b.goal - b.pos).Magnitude > 1 and os.clock() < t do
		if not wait(b, 0.05) then
			return false
		end
	end
	return alive(b)
end

-- weak point -----------------------------------------------------------------------------------------------------------
local function setExposed(b: Boss, on: boolean)
	b.exposed = on
	b.light.Enabled = on
	b.tag.Enabled = on
	b.book.Material = if on then Enum.Material.Neon else b.bookMaterial
	b.book.Color = if on then YELLOW else b.bookColor
	setAttr("BossExposed", if on then "MAGIC BOOK" else "")
end

-- the tired window: she sinks lower and closer, the magic book glows
local function expose(b: Boss): boolean
	if not alive(b) then
		return false
	end
	setMood(b, "dizzy")
	moveTo(b, HOME + Vector3.new(0, -8, 25), 30, Vector3.zAxis)
	setExposed(b, true)
	warnText("SHE'S TIRED! ERASE HER MAGIC BOOK!", 1.8)
	local stop = os.clock() + EXPOSE_SECONDS[b.phase]
	while os.clock() < stop and alive(b) and not b.phaseRequest do
		task.wait(0.1)
	end
	setExposed(b, false)
	if not alive(b) then
		return false
	end
	setMood(b, "idle")
	moveTo(b, HOME, 25, Vector3.zAxis)
	return true
end

-- ghost books (minions) --------------------------------------------------------------------------------------------------
local minionId = 0
local function buildMinion(at: Vector3): Model?
	local tpl = SS:FindFirstChild("LibraryAssets") and SS.LibraryAssets:FindFirstChild("GhostLibrarian")
	local src = tpl and tpl:FindFirstChild("Ghost_Book") :: BasePart?
	if not src then
		return nil
	end
	local m = Instance.new("Model")
	m.Name = "GhostBook"
	local body = src:Clone()
	body.Name = "Body"
	body.Size *= 2.6
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CFrame = CFrame.new(at)
	body.Parent = m
	m.PrimaryPart = body
	local glow = Instance.new("PointLight")
	glow.Color = LILAC
	glow.Range = 12
	glow.Brightness = 1.5
	glow.Parent = body
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = LILAC
	hl.Parent = m
	local hit = Instance.new("Part")
	hit.Name = "Hit"
	hit.Shape = Enum.PartType.Ball
	hit.Size = Vector3.one * 7
	hit.Transparency = 1
	hit.Anchored = true
	hit.CanCollide = false
	hit.CanTouch = false
	hit.CanQuery = true
	hit.CFrame = CFrame.new(at)
	hit.Parent = m
	CollectionService:AddTag(hit, "RexHit")
	return m
end

local function spawnMinions(b: Boss, count: number)
	for i = 1, count do
		local n = 0
		for _ in b.minions do
			n += 1
		end
		if n >= MAX_MINIONS then
			return
		end
		local angle = (i / count) * math.pi * 2
		local pos = b.pos + Vector3.new(math.cos(angle) * 18, -6, 12 + math.sin(angle) * 8)
		local model = buildMinion(pos)
		if not model then
			return
		end
		minionId += 1
		local id = minionId
		local hit = model:FindFirstChild("Hit") :: Part
		hit:SetAttribute("MinionId", id)
		model.Parent = minionFolder
		b.minions[id] = { model = model, hp = MINION_HP, biteAt = 0, pos = pos, born = os.clock() }
		burst(pos, LILAC, 18, 22)
	end
end

local function killMinion(b: Boss, id: number, quiet: boolean?)
	local mn = b.minions[id]
	if not mn then
		return
	end
	b.minions[id] = nil
	if not quiet then
		burst(mn.pos, LILAC, 22, 26)
		burst(mn.pos, Color3.fromRGB(248, 240, 222), 14, 18) -- loose pages
		sfx("Whoosh", mn.pos, 0.5, 1.6)
	end
	mn.model:Destroy()
end

RunService.Heartbeat:Connect(function(dt)
	local b = B
	if not b or b.done then
		return
	end
	local players = hallPlayers()
	local now = os.clock()
	for id, mn in b.minions do
		local nearest, dist = nil, 1e9
		for _, e in players do
			local d = (e.root.Position - mn.pos).Magnitude
			if d < dist then
				nearest, dist = e, d
			end
		end
		local face = Vector3.new(0, 0, 1)
		if nearest and now - mn.born > 0.6 then
			local dir = nearest.root.Position + Vector3.new(0, 1, 0) - mn.pos
			if dir.Magnitude > 0.1 then
				face = dir.Unit
			end
			if dist > 5 then
				mn.pos += face * (13 + 2.5 * b.phase) * dt
			elseif now > mn.biteAt then
				mn.biteAt = now + 1.6
				hurt(nearest.player, mn.pos, nearest.root, 55, 0.7)
				sfx("Whoosh", mn.pos, 0.4, 1.8)
			end
		end
		local flap = math.sin(now * 14 + id) * 0.5
		local p = mn.pos + Vector3.new(0, math.sin(now * 3 + id) * 0.8, 0)
		local flat = Vector3.new(face.X, 0, face.Z)
		local cf = if flat.Magnitude > 0.05 then CFrame.lookAt(p, p + flat) else CFrame.new(p)
		mn.model.PrimaryPart.CFrame = cf * CFrame.Angles(0, flap, 0)
		mn.model.Hit.CFrame = CFrame.new(p)
	end
end)

-- attacks -------------------------------------------------------------------------------------------------------------
local function bookBarrage(b: Boss)
	local spd = b.speed
	warnText("BOOK BARRAGE! Keep moving!", 1.4 / spd)
	setMood(b, "cast")
	moveTo(b, HOME + Vector3.new(0, 10, 0), 30)
	sfx("Rumble", b.pos, 0.7, 1.2)
	if not wait(b, 0.8 / spd) then
		return
	end
	local tpl = SS.LibraryAssets.GhostLibrarian:FindFirstChild("Ghost_Book") :: BasePart
	local count = 3 + 2 * b.phase
	for i = 1, count do
		local list = hallPlayers()
		if #list == 0 then
			break
		end
		local e = list[rng:NextInteger(1, #list)]
		local v = e.root.AssemblyLinearVelocity
		local aim = e.root.Position + Vector3.new(v.X, 0, v.Z) * 0.35
		local target = Vector3.new(aim.X, floorY(aim), aim.Z)
		floorDisc(target, 8, RED, 1.0 / spd)
		task.spawn(function()
			task.wait(0.45 / spd)
			if not alive(b) then
				return
			end
			local book = tpl:Clone()
			book.Size *= 3
			book.Anchored = true
			book.CanCollide = false
			book.CanQuery = false
			book.CanTouch = false
			local from = b.pos + Vector3.new(rng:NextNumber(-20, 20), 14, 8)
			book.CFrame = CFrame.lookAt(from, target)
			book.Parent = fxFolder
			local flight = 0.55 / spd
			TweenService:Create(book, TweenInfo.new(flight, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.lookAt(target + Vector3.new(0, 2, 0), target + Vector3.new(0, 2, 0) + (target - from).Unit) * CFrame.Angles(math.rad(90), 0, 0) }):Play()
			sfx("Whoosh", from, 0.6, 0.9)
			task.wait(flight)
			burst(target + Vector3.new(0, 2, 0), LILAC, 16, 26)
			burst(target + Vector3.new(0, 2, 0), Color3.fromRGB(248, 240, 222), 10, 20)
			for _, p in hallPlayers() do
				local flat = Vector3.new(p.root.Position.X - target.X, 0, p.root.Position.Z - target.Z).Magnitude
				if flat < 9 and math.abs(p.root.Position.Y - target.Y) < 10 then
					hurt(p.player, target, p.root, 60, 0.8)
				end
			end
			TweenService:Create(book, TweenInfo.new(0.6), { Transparency = 1 }):Play()
			Debris:AddItem(book, 0.7)
		end)
		if not wait(b, 0.32 / spd) then
			return
		end
	end
	if not wait(b, 1.1 / spd) then
		return
	end
	expose(b)
end

local function shhhWave(b: Boss)
	local spd = b.speed
	warnText("SHHHH! Jump when the wave reaches you!", 1.6 / spd)
	setMood(b, "cast")
	moveTo(b, HOME + Vector3.new(0, -4, 10), 30)
	sfx("Rumble", b.pos, 0.8, 1.4)
	if not wait(b, 1.2 / spd) then
		return
	end
	local waves = 1 + b.phase
	for w = 1, waves do
		task.spawn(function()
			local center = chest(b)
			sfx("Whoosh", center, 1.2, 0.45)
			shake(0.7, 0.8)
			local maxR, secs = 170, 3.2 / spd
			shell(center, if w % 2 == 0 then PURPLE else LILAC, maxR, secs)
			local hitSet: { [Player]: boolean } = {}
			local t0 = os.clock()
			while os.clock() - t0 < secs and alive(b) do
				local radius = 2 + (os.clock() - t0) / secs * maxR
				for _, e in hallPlayers() do
					if not hitSet[e.player] and math.abs((e.root.Position - center).Magnitude - radius) < 5 and grounded(e.root) then
						hitSet[e.player] = true
						hurt(e.player, center, e.root, 70, 1.2)
					end
				end
				task.wait()
			end
		end)
		if not wait(b, 0.75 / spd) then
			return
		end
	end
	if not wait(b, 1.4 / spd) then
		return
	end
	expose(b)
end

local function curseRewrite(b: Boss)
	local spd = b.speed
	local zone = C.Zones[ZONE_ID]
	local board = C.getBoard(ZONE_ID)
	if not zone or not board then
		return
	end
	warnText("SHE'S REWRITING THE CURSE!", 1.6 / spd)
	setMood(b, "dash")
	local rows = b.phase
	for r = 1, rows do
		local py = zone.height * (0.15 + 0.7 * rng:NextNumber())
		local leftToRight = rng:NextNumber() < 0.5
		local x0, x1 = if leftToRight then 40 else zone.width - 40, if leftToRight then zone.width - 40 else 40
		-- fly to the start of the row, facing the board, the book at the row's height
		local function rootFor(px: number, pyy: number): Vector3
			local w = C.toWorld(zone, board, px, pyy)
			return Vector3.new(w.X, w.Y - Rig.BOOK.Y, w.Z + 26)
		end
		moveTo(b, rootFor(x0, py), 120, -Vector3.zAxis)
		if not arrive(b, 3) then
			return
		end
		setMood(b, "cast")
		sfx("Zap", b.pos, 0.6, 0.7)
		local steps = 26
		local px, ppy = x0, py
		for k = 1, steps do
			local nx = x0 + (x1 - x0) * k / steps
			local ny = py + (if k % 2 == 0 then -20 else 20)
			moveTo(b, rootFor(nx, py), 160)
			inkLine(px, ppy, nx, ny, 7)
			px, ppy = nx, ny
			if not wait(b, 0.11 / spd) then
				return
			end
		end
	end
	setMood(b, "idle")
	moveTo(b, HOME, 90, Vector3.zAxis)
	if not arrive(b, 4) then
		return
	end
	expose(b)
end

local function summon(b: Boss)
	local spd = b.speed
	warnText("GHOST BOOKS! Erase them!", 1.4 / spd)
	setMood(b, "cast")
	sfx("Rumble", b.pos, 0.7, 0.9)
	if not wait(b, 0.9 / spd) then
		return
	end
	sfx("Thunder", b.pos, 0.7, 1.1)
	shake(0.6, 0.5)
	shell(chest(b), LILAC, 30, 0.8)
	spawnMinions(b, if b.phase >= 3 then 4 else 2)
	if not wait(b, 1.6 / spd) then
		return
	end
	expose(b)
end

-- phases / end -------------------------------------------------------------------------------------------------------------
local function phaseChange(b: Boss, phase: number)
	b.phaseRequest = nil
	setExposed(b, false)
	b.invuln = true
	setAttr("BossInvuln", true)
	setMood(b, "cast")
	moveTo(b, HOME + Vector3.new(0, 14, 0), 40, Vector3.zAxis)
	warnText(if phase == 2 then "THE LIBRARIAN IS FURIOUS!" else "FINAL CHAPTER!", 3)
	sfx("Rumble", b.pos, 1.0, 0.7)
	if not wait(b, 0.8) then
		return
	end
	sfx("Thunder", b.pos, 1.0, 0.6)
	shake(1.4, 1.8)
	local c = chest(b)
	shell(c, PURPLE, 60, 1.2)
	for _, e in hallPlayers() do
		if (e.root.Position - c).Magnitude < 60 then
			hurt(e.player, c, e.root, 70, 0.8)
		end
	end
	task.spawn(scribbleRows, phase + 1)
	if not wait(b, 2.2) then
		return
	end
	b.phase = phase
	setAttr("BossPhase", phase)
	b.invuln = false
	setAttr("BossInvuln", false)
	setMood(b, "idle")
	moveTo(b, HOME, 30)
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
			local cents = math.floor(REWARD_CENTS * mult)
			local gems = math.ceil(zone.gems * 3 * mult)
			Data.addCents(p, cents)
			p:SetAttribute("Gems", (p:GetAttribute("Gems") or 0) + gems)
			Data.notify(p, "+" .. C.money(cents), "cash")
			Data.notify(p, "You erased the GHOST LIBRARIAN! +" .. C.money(cents) .. " +" .. gems .. " gems", "quest")
			if not p:GetAttribute("World3Unlocked") then
				p:SetAttribute("World3Unlocked", true) -- saved (Core.Data): opens the WORLD 3 portal + the lobby choice
				Data.notify(p, "WORLD 3 UNLOCKED: " .. C.WorldNames[3] .. "!", "quest")
			end
		end
	end
end

local function cleanup(b: Boss)
	for id in b.minions do
		killMinion(b, id, true)
	end
	setAttr("BossActive", false)
	setAttr("BossExposed", "")
	setAttr("BossWarn", "")
	if B == b then
		B = nil
	end
end

local function finish(b: Boss, beaten: boolean)
	if b.done then
		return
	end
	setExposed(b, false)
	b.done = true
	for id in b.minions do
		killMinion(b, id, true)
	end
	if beaten then
		task.spawn(function()
			b.model:SetAttribute("Mood", "dizzy")
			warnText("THE GHOST LIBRARIAN IS ERASED!", 4)
			shake(1.2, 2.5)
			sfx("Rumble", b.pos, 1.2, 0.6)
			for k = 1, 6 do
				burst(b.pos + Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-18, 18), 4), if k % 2 == 0 then PURPLE else LILAC, 20, 40)
				task.wait(0.35)
			end
			sfx("Thunder", b.pos, 1.2, 0.8)
			shell(b.pos, YELLOW, 70, 1.2)
			burst(b.pos, Color3.fromRGB(248, 240, 222), 60, 50) -- a storm of loose pages
			shake(1.6, 1.2)
			b.model:Destroy()
			reward(b)
			Data.notifyAll("The GHOST LIBRARIAN was erased! The library is quiet again.", "quest")
			setAttr("BossHp", 0)
			cleanup(b)
		end)
	else
		Data.notifyAll("The Ghost Librarian drifted back into her books...", "warn")
		b.goal = b.pos + Vector3.new(0, 120, 0)
		b.moveSpeed = 60
		b.leaving = true
		task.delay(2, function()
			b.leaving = false
			b.model:Destroy()
			cleanup(b)
		end)
	end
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

-- the main loop --------------------------------------------------------------------------------------------------------------
local function pickAttack(b: Boss, last: string?): string
	local pool = { "Barrage", "Shhh", "Rewrite" }
	if b.phase >= 2 then
		table.insert(pool, "Summon")
		if b.phase >= 3 then
			table.insert(pool, "Barrage")
			table.insert(pool, "Shhh")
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
	-- intro: drifts down from the ceiling
	b.invuln = true
	setAttr("BossInvuln", true)
	setMood(b, "cast")
	warnText("THE GHOST LIBRARIAN!", 3.4)
	sfx("Rumble", b.pos, 1.2, 0.6)
	shake(0.5, 1.6)
	arrive(b, 4)
	if not alive(b) then
		return
	end
	sfx("Thunder", b.pos, 1.1, 0.7)
	shell(chest(b), PURPLE, 50, 1.2)
	burst(b.pos, LILAC, 40, 40)
	shake(1.1, 1.2)
	if not wait(b, 1.2) then
		return
	end
	b.invuln = false
	setAttr("BossInvuln", false)
	setMood(b, "idle")
	setAttr("BossWarn", "")
	wait(b, 1.2)

	local last: string? = nil
	local nextPassive = os.clock() + 5
	while alive(b) do
		if os.clock() - b.startedAt > MAX_FIGHT or #hallPlayers() == 0 then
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
		b.speed = SPEED[b.phase]
		if a == "Barrage" then
			bookBarrage(b)
		elseif a == "Shhh" then
			shhhWave(b)
		elseif a == "Rewrite" then
			curseRewrite(b)
		else
			summon(b)
		end
		if not alive(b) then
			return
		end
		if b.phase == 3 and os.clock() > nextPassive then
			nextPassive = os.clock() + 6
			task.spawn(scribbleRows, 1)
		end
		wait(b, 0.8 / SPEED[b.phase])
	end
end

-- spawn ---------------------------------------------------------------------------------------------------------------------
local function spawnBoss(): (boolean, string)
	if B then
		return false, "The Ghost Librarian is already here"
	end
	local assets = SS:FindFirstChild("LibraryAssets")
	local tpl = assets and assets:FindFirstChild("GhostLibrarian")
	if not tpl then
		return false, "Ghost Librarian model missing (ServerStorage.LibraryAssets.GhostLibrarian)"
	end
	local list = hallPlayers()
	if #list == 0 then
		return false, "No players in the library"
	end
	local model = tpl:Clone() :: Model
	model.Name = "GhostLibrarian"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Size *= S
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
		end
	end
	local start = HOME + Vector3.new(0, 110, 0)
	local rootCF = CFrame.lookAt(start, start + Vector3.zAxis)
	for name, cf in Rig.place(rootCF, 0, "cast") do
		local p = model:FindFirstChild(name) :: BasePart?
		if p then
			p.CFrame = cf
		end
	end
	local book = model:FindFirstChild("Ghost_BookOpen") :: BasePart
	local light = Instance.new("Highlight")
	light.Enabled = false
	light.FillColor = YELLOW
	light.OutlineColor = Color3.new(1, 1, 1)
	light.FillTransparency = 0.4
	light.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	light.Adornee = book
	light.Parent = model
	-- a fat invisible ball around the magic book for the eraser ray (LibrarianClient keeps it on the book)
	local hit = Instance.new("Part")
	hit.Name = "Hit_Book"
	hit.Shape = Enum.PartType.Ball
	hit.Size = Vector3.one * 16
	hit.Transparency = 1
	hit.Anchored = true
	hit.CanCollide = false
	hit.CanTouch = false
	hit.CanQuery = true
	hit.CastShadow = false
	hit:SetAttribute("Weak", "Book")
	hit.CFrame = CFrame.new(book.Position)
	hit.Parent = model
	CollectionService:AddTag(hit, "RexHit")
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(190, 44)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 400
	tag.Enabled = false
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "MAGIC BOOK"
	l.TextScaled = true
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = YELLOW
	local st = Instance.new("UIStroke")
	st.Thickness = 2
	st.Parent = l
	l.Parent = tag
	tag.Adornee = hit
	tag.Parent = hit
	model:SetAttribute("Root", rootCF)
	model:SetAttribute("Mood", "cast")
	model:SetAttribute("S", S)

	local maxHp = BASE_HP + HP_PER_EXTRA * math.max(0, math.min(#list, 4) - 1)
	local b: Boss = {
		model = model, pos = start, goal = HOME, moveSpeed = 35, face = Vector3.zAxis, rootCF = rootCF, sentAt = 0,
		mood = "cast", hp = maxHp, maxHp = maxHp, phase = 1, speed = 1, exposed = false, invuln = true, done = false,
		hits = {}, lastHit = {}, minions = {}, startedAt = os.clock(), book = book, bookColor = book.Color,
		bookMaterial = book.Material, light = light, tag = tag,
	}
	model.Parent = workspace
	B = b
	setAttr("BossActive", true)
	setAttr("BossName", NAME)
	setAttr("BossHp", maxHp)
	setAttr("BossMax", maxHp)
	setAttr("BossPhase", 1)
	setAttr("BossInvuln", true)
	setAttr("BossExposed", "")
	Data.notifyAll("The GHOST LIBRARIAN has awoken!", "warn")
	task.spawn(runFight, b)
	return true, "Ghost Librarian spawned"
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
	local tool = C.toolStats(player:GetAttribute("ToolEquipped"))
	local reach = Data.stat(player, "Reach") + tool.reach + 40
	local dmg = tool.strength + Data.level(player, "ScribblerSlayer")
	Data.scrub(player)
	local minion = part:GetAttribute("MinionId")
	if part:GetAttribute("Weak") == "Book" and part:IsDescendantOf(b.model) then
		if b.invuln or not b.exposed then
			return
		end
		local at = Rig.bookPos(b.rootCF)
		if (head.Position - at).Magnitude > reach + 16 then
			return
		end
		b.lastHit[player] = now
		damage(b, player, dmg)
		fx:FireClient(player, "dmg", at, dmg)
		burst(at, YELLOW, 5, 18)
	elseif minion and b.minions[minion] and part:IsDescendantOf(minionFolder) then
		local mn = b.minions[minion]
		if (head.Position - mn.pos).Magnitude > reach then
			return
		end
		b.lastHit[player] = now
		mn.hp -= dmg
		b.hits[player] = (b.hits[player] or 0) + dmg * 0.5
		fx:FireClient(player, "dmg", mn.pos + Vector3.new(0, 3, 0), dmg)
		burst(mn.pos, Color3.new(1, 1, 1), 4, 16)
		if mn.hp <= 0 then
			killMinion(b, minion)
		end
	end
end)

-- when the grand board is cleaned the next board comes with her -----------------------------------------------------------
finishedEv.Event:Connect(function(zoneId: number)
	if zoneId ~= ZONE_ID then
		return
	end
	task.delay(C.BoardResetDelay + 1.5, function()
		if not B and (RS:GetAttribute("Clean" .. ZONE_ID) or 0) < 100 then
			spawnBoss()
		end
	end)
end)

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
end)
