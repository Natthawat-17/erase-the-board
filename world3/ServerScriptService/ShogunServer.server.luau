-- WORLD 3 BOSS: THE ONI SHOGUN (made by Claude: Claude's stud-voxel model from the place MODEL, attacks and AI by Claude,
-- moves picked by the user). He is about 150 studs tall (template x3). When the SCROLL BOARD is cleaned, the next board
-- comes back WITH him (BoardServer.Finished -> spawn after the reset). Admin panel > BOARD > "Oni Shogun" spawns him now.
-- 3 phases (HP 100-70 / 70-30 / 30-0). Attacks:
--   INK WAVE        sword cut -> a black crescent of ink races along the floor: jump / fly over it
--   CHARGE          a red lane lights up on the floor, then he runs down it: get out of the lane
--   SCROLL SLASH    he cuts the hanging scroll: fresh ink slashes across what you erased
--   INK ASHIGARU    (phase 2+) small ink soldiers chase players: erase them
-- After every attack he is TIRED: he drops onto one knee and his ONI MASK glows. Fly up and hold your eraser on it
-- (BossClient sends the hits; same remotes and HUD as the other bosses).
-- Motion: the server only sends model attributes Root / Clip / ClipT0 (ShogunClient moves and animates the rig).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local C = require(RS.Shared.Config)
local Clips = require(RS.Shared.ShogunClips)
local Sounds = require(RS.Shared.Sounds)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local NAME = "ONI SHOGUN"
local SCALE = 3 -- template is ~50 studs tall -> ~150 (user's choice)
local MINION_SCALE = 0.32 -- ink ashigaru, ~16 studs
local HOME = Vector3.new(0, 2, -90) -- feet on the courtyard floor, in front of the scroll
local ARENA = { x = 360, zMin = -230, zMax = 225 }
local BASE_HP, HP_PER_EXTRA = 2400, 900
local EXPOSE_SECONDS = { 7, 6, 5 }
local SPEED = { 1, 1.15, 1.3 }
local PHASE_AT = { 0.7, 0.3 }
local HIT_COOLDOWN = 0.12
local MINION_HP = 10
local MAX_MINIONS = 6
local MAX_FIGHT = 600
local REWARD_CENTS = 800000 -- $8,000 (x0.6 .. x1.4 by share of the damage)
local SUMI_INK = 6 -- BoardRenderClient SUMI_PATTERN colour 6: glossy black brush ink
local YELLOW = Color3.fromRGB(255, 225, 70)
local RED = Color3.fromRGB(235, 50, 50)
local INK = Color3.fromRGB(16, 16, 22)
local CYAN = Color3.fromRGB(60, 220, 255) -- his eye glow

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
	pos: Vector3,
	goal: Vector3,
	moveSpeed: number,
	face: Vector3,
	rootCF: CFrame,
	sentAt: number,
	hp: number,
	maxHp: number,
	phase: number,
	phaseRequest: number?,
	speed: number,
	exposed: boolean,
	invuln: boolean,
	done: boolean,
	leaving: boolean?,
	hits: { [Player]: number },
	lastHit: { [Player]: number },
	minions: { [number]: any },
	startedAt: number,
	hit: BasePart,
	light: Highlight,
	tag: BillboardGui,
}
local B: Boss? = nil
local fxFolder = Instance.new("Folder")
fxFolder.Name = "BossFX"
fxFolder.Parent = workspace
local minionFolder = Instance.new("Folder")
minionFolder.Name = "InkAshigaru"
minionFolder.Parent = workspace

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

-- where the mask is (the server does not run the animation: rest or kneeling estimate, the hit check allows slack)
local function maskPos(b: Boss): Vector3
	local m = if b.exposed then Clips.MASK_KNEEL else Clips.MASK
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

-- movement (root attribute ~12 Hz, ShogunClient smooths) ---------------------------------------------------------------------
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
			b.hit.CFrame = CFrame.new(maskPos(b)) -- ShogunClient puts it exactly on the mask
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
local function setExposed(b: Boss, on: boolean)
	b.exposed = on
	b.light.Enabled = on
	b.tag.Enabled = on
	b.hit.Transparency = if on then 0.55 else 1
	setAttr("BossExposed", if on then "ONI MASK" else "")
end

local function expose(b: Boss): boolean
	if not alive(b) then
		return false
	end
	local e = nearestPlayer(b.pos)
	moveTo(b, b.pos, 1, if e then e.root.Position - b.pos else Vector3.zAxis)
	clip(b.model, "Kneel")
	sfx("ShogunBoom", b.pos, 0.8, 0.8)
	shake(0.6, 0.6)
	burst(b.pos + Vector3.new(0, 4, 0), INK, 30, 40, 4)
	setExposed(b, true)
	warnText("HE'S TIRED! FLY UP AND ERASE HIS ONI MASK!", 2)
	local stop = os.clock() + EXPOSE_SECONDS[b.phase]
	while os.clock() < stop and alive(b) and not b.phaseRequest do
		task.wait(0.1)
	end
	setExposed(b, false)
	if not alive(b) then
		return false
	end
	clip(b.model, "Idle")
	return wait(b, 0.6)
end

-- ink ashigaru (minions) ------------------------------------------------------------------------------------------------------
local minionId = 0
local function buildMinion(at: Vector3, face: Vector3): Model?
	local tpl = SS:FindFirstChild("OniShogun")
	if not tpl then
		return nil
	end
	local m = tpl:Clone() :: Model
	m.Name = "InkAshigaru"
	m:ScaleTo(MINION_SCALE)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			if d.Parent and d.Parent.Name == "Mesh" then
				-- an ink soldier: everything dark ink except the glowing eyes
				if d.Name:find("glow") then
					d.Color = RED
					d.Material = Enum.Material.Neon
				else
					local h, s, v = d.Color:ToHSV()
					d.Color = Color3.fromHSV(h, s * 0.25, 0.06 + v * 0.12)
				end
			end
		elseif d:IsA("Highlight") then
			d.OutlineColor = RED
		end
	end
	local rootCF = CFrame.lookAt(at, at + flat(face))
	m:PivotTo(rootCF)
	m:SetAttribute("Root", rootCF)
	m:SetAttribute("S", MINION_SCALE)
	clip(m, "Walk", 1.4)
	local hit = Instance.new("Part")
	hit.Name = "Hit"
	hit.Shape = Enum.PartType.Ball
	hit.Size = Vector3.one * 12
	hit.Transparency = 1
	hit.Anchored = true
	hit.CanCollide = false
	hit.CanTouch = false
	hit.CanQuery = true
	hit.CFrame = CFrame.new(at + Vector3.new(0, 8, 0))
	hit.Parent = m
	CollectionService:AddTag(hit, "RexHit")
	CollectionService:AddTag(m, "ShogunRig")
	return m
end

local function minionCount(b: Boss): number
	local n = 0
	for _ in b.minions do
		n += 1
	end
	return n
end

local function spawnMinions(b: Boss, count: number)
	for i = 1, count do
		if minionCount(b) >= MAX_MINIONS then
			return
		end
		local angle = (i / count) * math.pi * 2
		local pos = inArena(b.pos + Vector3.new(math.cos(angle) * 40, 0, math.sin(angle) * 40 + 30))
		pos = Vector3.new(pos.X, floorY(pos), pos.Z)
		local model = buildMinion(pos, Vector3.zAxis)
		if not model then
			return
		end
		minionId += 1
		local id = minionId
		local hit = model:FindFirstChild("Hit") :: Part
		hit:SetAttribute("MinionId", id)
		model.Parent = minionFolder
		b.minions[id] = { model = model, hit = hit, hp = MINION_HP, biteAt = 0, pos = pos, face = Vector3.zAxis, born = os.clock(), sentAt = 0 }
		burst(pos + Vector3.new(0, 6, 0), INK, 30, 30, 3)
	end
end

local function killMinion(b: Boss, id: number, quiet: boolean?)
	local mn = b.minions[id]
	if not mn then
		return
	end
	b.minions[id] = nil
	if not quiet then
		burst(mn.pos + Vector3.new(0, 6, 0), INK, 30, 30, 3)
		burst(mn.pos + Vector3.new(0, 6, 0), Color3.fromRGB(240, 236, 226), 12, 20)
		sfx("InkSplash", mn.pos, 0.8, 1.3)
	end
	mn.model:Destroy()
end

RunService.Heartbeat:Connect(function(dt)
	local b = B
	if not b or b.done then
		return
	end
	local players = arenaPlayers()
	local now = os.clock()
	for id, mn in b.minions do
		local nearest, dist = nil, 1e9
		for _, e in players do
			local d = (e.root.Position - mn.pos).Magnitude
			if d < dist then
				nearest, dist = e, d
			end
		end
		if nearest and now - mn.born > 0.8 then
			local dir = nearest.root.Position - mn.pos
			mn.face = flat(dir)
			local flatDist = Vector3.new(dir.X, 0, dir.Z).Magnitude
			if flatDist > 7 then
				local p = mn.pos + mn.face * (16 + 3 * b.phase) * dt
				mn.pos = Vector3.new(p.X, floorY(p), p.Z)
			elseif now > mn.biteAt and math.abs(dir.Y) < 14 then
				mn.biteAt = now + 1.5
				hurt(nearest.player, mn.pos, nearest.root, 50, 0.6)
				sfx("ShogunSlash", mn.pos, 0.6, 1.6)
			end
		end
		mn.hit.CFrame = CFrame.new(mn.pos + Vector3.new(0, 8, 0))
		if now - mn.sentAt > 0.08 then
			mn.sentAt = now
			mn.model:SetAttribute("Root", CFrame.lookAt(mn.pos, mn.pos + mn.face))
		end
	end
end)

-- board ink (scroll slash) ----------------------------------------------------------------------------------------------------
local function inkLine(ax: number, ay: number, bx: number, by: number, r: number)
	api:Invoke("ink", ZONE_ID, { ax, ay, bx, by, r, 3, SUMI_INK })
end

-- one big brush-cut across the scroll (thick in the middle, thin at the ends)
local function slashMark()
	local zone = C.Zones[ZONE_ID]
	local W, H = zone.width, zone.height
	local cx, cy = W * rng:NextNumber(0.2, 0.8), H * rng:NextNumber(0.25, 0.75)
	local a = rng:NextNumber(-0.9, 0.9) + (if rng:NextNumber() < 0.5 then math.pi else 0)
	local len = rng:NextNumber(0.35, 0.6) * W
	local dx, dy = math.cos(a) * len / 2, math.sin(a) * len / 2
	local steps = 18
	for k = 0, steps - 1 do
		local t0, t1 = k / steps, (k + 1) / steps
		local r = 4 + 12 * math.sin(math.pi * (t0 + t1) / 2)
		inkLine(cx - dx + 2 * dx * t0, cy - dy + 2 * dy * t0, cx - dx + 2 * dx * t1, cy - dy + 2 * dy * t1, r)
		task.wait(0.01)
	end
end

-- attacks -------------------------------------------------------------------------------------------------------------------
local function inkWave(b: Boss)
	local spd = b.speed
	local e = nearestPlayer(b.pos)
	if e and (e.root.Position - b.pos).Magnitude > 230 then
		walkTo(b, b.pos + flat(e.root.Position - b.pos) * 100, 60 * spd)
	end
	local waves = b.phase
	for w = 1, waves do
		e = nearestPlayer(b.pos)
		local dir = if e then flat(e.root.Position - b.pos) else Vector3.zAxis
		moveTo(b, b.pos, 1, dir)
		warnText("INK WAVE! Jump over it!", 1.2 / spd)
		clip(b.model, "Slash", spd)
		sfx("ShogunSlash", b.pos, 1.0, 0.7)
		if not wait(b, Clips.SLASH_HIT / spd) then
			return
		end
		sfx("ShogunBoom", b.pos, 0.9, 1.1)
		sfx("InkSplash", b.pos, 1.0, 0.7)
		shake(0.8, 0.5)
		local from = b.pos + dir * 30
		burst(from + Vector3.new(0, 4, 0), INK, 40, 50, 4)
		task.spawn(function()
			local width, speed, life = 80 + 20 * b.phase, 120 * spd, 3.2
			local y = floorY(from)
			local wave = newPart({ Size = Vector3.new(width, 9, 5), Color = INK, Transparency = 0.1, Material = Enum.Material.SmoothPlastic })
			local glow = newPart({ Size = Vector3.new(width, 2, 6), Color = RED, Transparency = 0.3 })
			local hitSet: { [Player]: boolean } = {}
			local t0 = os.clock()
			local right = dir:Cross(Vector3.yAxis)
			while os.clock() - t0 < life and alive(b) do
				local dist = (os.clock() - t0) * speed
				local center = from + dir * dist
				-- curved crescent: the ends lag behind a little
				wave.CFrame = CFrame.lookAt(Vector3.new(center.X, y + 4.5, center.Z), Vector3.new(center.X, y + 4.5, center.Z) + dir)
				glow.CFrame = wave.CFrame * CFrame.new(0, -3.5, 0)
				for _, pe in arenaPlayers() do
					if not hitSet[pe.player] then
						local rel = pe.root.Position - center
						local along = rel:Dot(dir)
						local side = math.abs(rel:Dot(right))
						if math.abs(along) < 6 and side < width / 2 and grounded(pe.root) then
							hitSet[pe.player] = true
							hurt(pe.player, center - dir * 10, pe.root, 75, 1)
						end
					end
				end
				task.wait()
			end
			TweenService:Create(wave, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			TweenService:Create(glow, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			Debris:AddItem(wave, 0.4)
			Debris:AddItem(glow, 0.4)
		end)
		if not wait(b, (Clips.Length.Slash - Clips.SLASH_HIT) / spd * 0.8) then
			return
		end
	end
	clip(b.model, "Idle")
	if not wait(b, 0.8 / spd) then
		return
	end
	expose(b)
end

local function charge(b: Boss)
	local spd = b.speed
	local runs = if b.phase >= 3 then 2 else 1
	for _ = 1, runs do
		local e = nearestPlayer(b.pos)
		if not e then
			break
		end
		local dir = flat(e.root.Position - b.pos)
		local endPos = inArena(b.pos + dir * 420)
		local len = (endPos - b.pos).Magnitude
		if len < 60 then
			endPos = inArena(b.pos - dir * 300)
			dir = flat(endPos - b.pos)
			len = (endPos - b.pos).Magnitude
		end
		moveTo(b, b.pos, 1, dir)
		clip(b.model, "Raise")
		warnText("CHARGE! Get out of the red lane!", 1.5 / spd)
		local mid = (b.pos + endPos) / 2
		local lane = newPart({ Size = Vector3.new(56, 0.4, len), Color = RED, Transparency = 0.65, CFrame = CFrame.lookAt(Vector3.new(mid.X, floorY(mid) + 0.3, mid.Z), Vector3.new(endPos.X, floorY(mid) + 0.3, endPos.Z)) })
		TweenService:Create(lane, TweenInfo.new(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.3 }):Play()
		sfx("OniRoar", b.pos, 0.9, 1.1)
		if not wait(b, 1.5 / spd) then
			lane:Destroy()
			return
		end
		clip(b.model, "Charge")
		sfx("ShogunStomp", b.pos, 1.0, 1.4)
		local start = b.pos
		local runSpeed = 230 * spd
		moveTo(b, endPos, runSpeed, dir)
		local hitSet: { [Player]: boolean } = {}
		local t = os.clock() + len / runSpeed + 1
		while (b.goal - b.pos).Magnitude > 1 and os.clock() < t and alive(b) do
			for _, pe in arenaPlayers() do
				if not hitSet[pe.player] then
					local rel = pe.root.Position - b.pos
					if Vector3.new(rel.X, 0, rel.Z).Magnitude < 32 and rel.Y < 60 then
						hitSet[pe.player] = true
						hurt(pe.player, b.pos - dir * 20, pe.root, 95, 1.2)
					end
				end
			end
			burst(b.pos + Vector3.new(0, 2, 0), INK, 4, 18, 3)
			task.wait(0.03)
		end
		lane:Destroy()
		if not alive(b) then
			return
		end
		clip(b.model, "Idle")
		shake(1.0, 0.6)
		sfx("ShogunBoom", b.pos, 1.0, 0.9)
		burst(b.pos + Vector3.new(0, 4, 0), INK, 40, 50, 4)
		local _ = start
		if not wait(b, 0.7 / spd) then
			return
		end
	end
	expose(b)
end

local function scrollSlash(b: Boss)
	local spd = b.speed
	local board = C.getBoard(ZONE_ID)
	if not board then
		return
	end
	warnText("HE'S CUTTING THE SCROLL!", 1.6 / spd)
	local x = rng:NextNumber(-150, 150)
	if not walkTo(b, Vector3.new(x, 2, -205), 90 * spd) then
		return
	end
	moveTo(b, b.pos, 1, -Vector3.zAxis)
	local cuts = b.phase + 1
	for _ = 1, cuts do
		clip(b.model, "Slash", spd)
		if not wait(b, Clips.SLASH_HIT / spd) then
			return
		end
		sfx("ShogunSlash", b.pos, 1.0, 0.8)
		sfx("InkSplash", b.pos + Vector3.new(0, 90, -40), 1.0, 0.6)
		shake(0.5, 0.3)
		task.spawn(slashMark)
		burst(b.pos + Vector3.new(0, 90, -40), INK, 40, 40, 4)
		if not wait(b, (Clips.Length.Slash - Clips.SLASH_HIT) / spd * 0.7) then
			return
		end
	end
	clip(b.model, "Idle")
	if not walkTo(b, HOME, 80 * spd) then
		return
	end
	expose(b)
end

local function summon(b: Boss)
	local spd = b.speed
	warnText("INK ASHIGARU! Erase them!", 1.4 / spd)
	moveTo(b, b.pos, 1, Vector3.zAxis)
	clip(b.model, "Raise")
	sfx("OniRoar", b.pos, 0.8, 1.2)
	if not wait(b, 1.0 / spd) then
		return
	end
	sfx("ShogunBoom", b.pos, 0.8, 1.0)
	sfx("InkSplash", b.pos, 1.0, 0.8)
	shake(0.7, 0.5)
	shell(b.pos + Vector3.new(0, 20, 0), INK, 60, 0.8)
	spawnMinions(b, if b.phase >= 3 then 4 else 3)
	if not wait(b, 1.4 / spd) then
		return
	end
	clip(b.model, "Idle")
	if not wait(b, 1.0 / spd) then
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
	clip(b.model, "Raise")
	moveTo(b, b.pos, 1, Vector3.zAxis)
	warnText(if phase == 2 then "THE SHOGUN IS ENRAGED!" else "FINAL DUEL!", 3)
	sfx("OniRoar", b.pos, 1.2, 0.8)
	if not wait(b, 1.0) then
		return
	end
	sfx("Earthquake", b.pos, 1.0, 1.0)
	shake(1.6, 1.8)
	local c = b.pos + Vector3.new(0, 10, 0)
	shell(c, INK, 90, 1.2)
	for _, e in arenaPlayers() do
		if (e.root.Position - c).Magnitude < 90 then
			hurt(e.player, c, e.root, 80, 0.8)
		end
	end
	for _ = 1, phase do
		task.spawn(slashMark)
	end
	if not wait(b, 2.2) then
		return
	end
	b.phase = phase
	setAttr("BossPhase", phase)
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
			local share = dmg / math.max(1, total)
			local mult = 0.6 + 0.8 * math.min(1, share * 2)
			local cents = math.floor(REWARD_CENTS * mult)
			local gems = math.ceil(zone.gems * 3 * mult)
			Data.addCents(p, cents)
			p:SetAttribute("Gems", (p:GetAttribute("Gems") or 0) + gems)
			Data.notify(p, "+" .. C.money(cents), "cash")
			Data.notify(p, "You erased the ONI SHOGUN! +" .. C.money(cents) .. " +" .. gems .. " gems", "quest")
		end
	end
end

local function cleanup(b: Boss)
	for id in b.minions do
		killMinion(b, id, true)
	end
	setAttr("BossActive", false)
	setAttr("BossMusic", "")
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
			clip(b.model, "Kneel")
			warnText("THE ONI SHOGUN IS ERASED!", 4)
			shake(1.4, 2.5)
			sfx("OniRoar", b.pos, 1.3, 0.65)
			for k = 1, 7 do
				burst(b.pos + Vector3.new(rng:NextNumber(-30, 30), rng:NextNumber(10, 120), rng:NextNumber(-20, 20)), if k % 2 == 0 then INK else RED, 30, 50, 4)
				task.wait(0.35)
			end
			sfx("Gong", b.pos, 1.3, 1.0)
			shell(b.pos + Vector3.new(0, 60, 0), YELLOW, 110, 1.2)
			burst(b.pos + Vector3.new(0, 60, 0), INK, 80, 70, 5)
			shake(1.8, 1.2)
			b.model:Destroy()
			reward(b)
			Data.notifyAll("The ONI SHOGUN was erased! The citadel is at peace.", "quest")
			setAttr("BossHp", 0)
			cleanup(b)
		end)
	else
		Data.notifyAll("The Oni Shogun sheathed his sword and left...", "warn")
		b.goal = b.pos + Vector3.new(0, 300, 0)
		b.moveSpeed = 150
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

-- main loop ----------------------------------------------------------------------------------------------------------------
local function pickAttack(b: Boss, last: string?): string
	local pool = { "Wave", "Charge", "Scroll" }
	if b.phase >= 2 then
		table.insert(pool, "Summon")
		if b.phase >= 3 then
			table.insert(pool, "Wave")
			table.insert(pool, "Charge")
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
	-- intro: he drops out of the sky onto the courtyard
	b.invuln = true
	setAttr("BossInvuln", true)
	clip(b.model, "Raise")
	warnText("THE ONI SHOGUN!", 3.4)
	sfx("OniRoar", HOME, 1.3, 0.8)
	shake(0.5, 1.6)
	arrive(b, 4)
	if not alive(b) then
		return
	end
	sfx("ShogunBoom", b.pos, 1.3, 0.8)
	sfx("Earthquake", b.pos, 0.8, 1.2)
	shell(b.pos + Vector3.new(0, 8, 0), INK, 80, 1.2)
	burst(b.pos + Vector3.new(0, 6, 0), INK, 60, 60, 5)
	shake(1.5, 1.2)
	for _, e in arenaPlayers() do
		if (e.root.Position - b.pos).Magnitude < 70 then
			hurt(e.player, b.pos, e.root, 70, 0.6)
		end
	end
	if not wait(b, 1.2) then
		return
	end
	b.invuln = false
	setAttr("BossInvuln", false)
	clip(b.model, "Idle")
	setAttr("BossWarn", "")
	wait(b, 1.2)

	local last: string? = nil
	while alive(b) do
		if os.clock() - b.startedAt > MAX_FIGHT or #arenaPlayers() == 0 then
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
		if a == "Wave" then
			inkWave(b)
		elseif a == "Charge" then
			charge(b)
		elseif a == "Scroll" then
			scrollSlash(b)
		else
			summon(b)
		end
		if not alive(b) then
			return
		end
		wait(b, 0.8 / SPEED[b.phase])
	end
end

-- spawn ----------------------------------------------------------------------------------------------------------------------
local function spawnBoss(): (boolean, string)
	if B then
		return false, "The Oni Shogun is already here"
	end
	local tpl = SS:FindFirstChild("OniShogun")
	if not tpl then
		return false, "Oni Shogun model missing (ServerStorage.OniShogun)"
	end
	local list = arenaPlayers()
	if #list == 0 then
		return false, "No players in the courtyard"
	end
	local model = tpl:Clone() :: Model
	model.Name = "OniShogunBoss"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model:ScaleTo(SCALE)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	local start = HOME + Vector3.new(0, 260, 0)
	local rootCF = CFrame.lookAt(start, start + Vector3.zAxis)
	model:PivotTo(rootCF)
	model:SetAttribute("Root", rootCF)
	model:SetAttribute("S", SCALE)
	clip(model, "Raise")
	-- weak point: a fat ball on the mask (ShogunClient keeps it there); glows while he kneels
	local hit = Instance.new("Part")
	hit.Name = "Hit_Mask"
	hit.Shape = Enum.PartType.Ball
	hit.Size = Vector3.one * 30
	hit.Transparency = 1
	hit.Color = YELLOW
	hit.Material = Enum.Material.ForceField
	hit.Anchored = true
	hit.CanCollide = false
	hit.CanTouch = false
	hit.CanQuery = true
	hit.CastShadow = false
	hit:SetAttribute("Weak", "Mask")
	hit.CFrame = CFrame.new((rootCF * CFrame.new(Clips.MASK * SCALE)).Position)
	hit.Parent = model
	CollectionService:AddTag(hit, "RexHit")
	local light = Instance.new("Highlight")
	light.Enabled = false
	light.FillColor = YELLOW
	light.OutlineColor = Color3.new(1, 1, 1)
	light.FillTransparency = 0.45
	light.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	light.Adornee = hit
	light.Parent = model
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(190, 44)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 22, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 600
	tag.Enabled = false
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "ONI MASK"
	l.TextScaled = true
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = YELLOW
	local st = Instance.new("UIStroke")
	st.Thickness = 2
	st.Parent = l
	l.Parent = tag
	tag.Adornee = hit
	tag.Parent = hit
	CollectionService:AddTag(model, "ShogunRig")

	local maxHp = BASE_HP + HP_PER_EXTRA * math.max(0, math.min(#list, 4) - 1)
	local b: Boss = {
		model = model, pos = start, goal = HOME, moveSpeed = 220, face = Vector3.zAxis, rootCF = rootCF, sentAt = 0,
		hp = maxHp, maxHp = maxHp, phase = 1, speed = 1, exposed = false, invuln = true, done = false,
		hits = {}, lastHit = {}, minions = {}, startedAt = os.clock(), hit = hit, light = light, tag = tag,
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
	setAttr("BossMusic", "MusicShogun") -- SoundClient swaps the world music for the taiko track
	Data.notifyAll("The ONI SHOGUN has come for the citadel!", "warn")
	task.spawn(runFight, b)
	return true, "Oni Shogun spawned"
end

-- eraser hits (BossClient sends the part the player is rubbing) ------------------------------------------------------------
hitRemote.OnServerEvent:Connect(function(player: Player, part: any)
	local b = B
	if not b or b.done or typeof(part) ~= "Instance" or not part:IsA("BasePart") or not CollectionService:HasTag(part, "RexHit") then
		return
	end
	local ch = player.Character
	local head = ch and ch:FindFirstChild("Head") :: BasePart?
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not head or not hum or hum.Health <= 0 or not C.heldTool(ch) then
		script:SetAttribute("LastReject", "no tool / dead")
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
	if part:GetAttribute("Weak") == "Mask" and part:IsDescendantOf(b.model) then
		if b.invuln or not b.exposed then
			script:SetAttribute("LastReject", "not open (invuln " .. tostring(b.invuln) .. ")")
			return
		end
		local at = maskPos(b)
		if (head.Position - at).Magnitude > reach + 40 then
			script:SetAttribute("LastReject", string.format("too far %.0f > %.0f", (head.Position - at).Magnitude, reach + 40))
			return
		end
		b.lastHit[player] = now
		damage(b, player, dmg)
		fx:FireClient(player, "dmg", part.Position, dmg)
		burst(part.Position, YELLOW, 5, 18)
	elseif minion and b.minions[minion] and part:IsDescendantOf(minionFolder) then
		local mn = b.minions[minion]
		if (head.Position - mn.pos).Magnitude > reach + 8 then
			return
		end
		b.lastHit[player] = now
		mn.hp -= dmg
		b.hits[player] = (b.hits[player] or 0) + dmg * 0.5
		fx:FireClient(player, "dmg", mn.pos + Vector3.new(0, 10, 0), dmg)
		burst(mn.pos + Vector3.new(0, 8, 0), Color3.new(1, 1, 1), 4, 16)
		if mn.hp <= 0 then
			killMinion(b, minion)
		end
	end
end)

-- when the scroll board is cleaned, the next board comes with him ----------------------------------------------------------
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

-- server-only test hook (Studio tests / admin tools): set his HP to a fraction of the max, the phase follows
local setHp = Instance.new("BindableFunction")
setHp.Name = "SetHpFraction"
setHp.OnInvoke = function(frac: number)
	local b = B
	if not b or b.done then
		return "no boss"
	end
	b.hp = math.max(1, math.floor(b.maxHp * frac))
	setAttr("BossHp", b.hp)
	local target = if frac <= PHASE_AT[2] then 3 elseif frac <= PHASE_AT[1] then 2 else 1
	if target > (b.phaseRequest or b.phase) then
		b.phaseRequest = target
	end
	return "hp " .. b.hp
end
setHp.Parent = script

Players.PlayerRemoving:Connect(function(p)
	local b = B
	if b then
		b.hits[p] = nil
		b.lastHit[p] = nil
	end
end)
