-- Scribbler event (phase 4).
-- Every few minutes a giant angry marker flies to a board that players are working on and
-- scribbles fresh ink over it (BoardServer DroneApi "ink"; the clean % goes back down).
-- Players fight it by rubbing it with their eraser: every eraser stroke that passes over the
-- marker's tip does damage (= the tool's strength). Beat it before it leaves and everyone who
-- hit it gets cash + gems. If time runs out it flies away laughing (its ink stays).
-- The model is built here from parts (my own quick design; can be swapped for a sculpted one).
-- Admin panel: BOARD > "Scribbler" spawns one now (script.Spawn BindableFunction).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local EVERY_MIN, EVERY_MAX = 150, 270 -- seconds between events
local LIFETIME = 45 -- seconds it scribbles before flying away
local SPEED_PX = 40 -- drawing speed (pixels per second; 6 px = 1 stud). Left alone it re-inks ~15% of zone 1
local LINE_PX = 5 -- line radius (pixels)
local LAYERS = 2 -- ink thickness it draws
local MARGIN = 24 -- keep this many pixels from the board edge
local HIT_STUDS = 5 -- eraser stroke must pass this close to the tip
local HIT_COOLDOWN = 0.15 -- per player
local BASE_HP, HP_PER_PLAYER = 20, 12
local NEAR_STUDS = 140 -- players this close to a board count as "working on it"

-- marker colours, same order as BoardRenderClient.MARKERS (the ink is drawn in this colour)
local COLOURS = {
	Color3.fromRGB(222, 48, 56),
	Color3.fromRGB(38, 92, 214),
	Color3.fromRGB(32, 160, 78),
	Color3.fromRGB(34, 36, 48),
	Color3.fromRGB(150, 70, 200),
}

local boardServer = script.Parent:WaitForChild("BoardServer")
local api = boardServer:WaitForChild("DroneApi") :: BindableFunction
local rubbed = boardServer:WaitForChild("Rubbed") :: BindableEvent

type Active = {
	zone: C.Zone,
	board: BasePart,
	model: Model,
	root: BasePart,
	bar: Frame,
	hp: number,
	maxHp: number,
	px: number,
	py: number,
	heading: number,
	tip: Vector3,
	stunUntil: number,
	hits: { [Player]: number },
	lastHit: { [Player]: number },
	done: boolean,
}
local active: Active? = nil
local rng = Random.new()

-- model -------------------------------------------------------------------------------
-- Built in a frame whose X axis runs from the tip up the pen, Y points at the players.
local function part(model: Model, name: string, shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false -- mouse rays go through it to the board
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = offset
	p.Parent = model
	return p
end

local function buildModel(colourIndex: number): (Model, BasePart, Frame)
	local colour = COLOURS[colourIndex]
	local m = Instance.new("Model")
	m.Name = "Scribbler"
	local root = part(m, "Root", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), CFrame.identity, colour)
	root.Transparency = 1
	m.PrimaryPart = root
	local tipPart: BasePart
	local capPart: BasePart
	local assets = game:GetService("ServerStorage"):FindFirstChild("ETBAssets")
	local studSrc = assets and assets:FindFirstChild("Scribbler")
	if studSrc and studSrc:IsA("Model") then
		for _, d in studSrc:GetDescendants() do
			if d:IsA("BasePart") then
				local cl = d:Clone()
				cl.Anchored = true; cl.CanCollide = false; cl.CanQuery = false; cl.CanTouch = false; cl.CastShadow = false
				if cl.Name == "Tip" or cl.Name == "TipNib" then cl.Color = colour; cl.Material = Enum.Material.Neon; tipPart = cl end
				cl.Parent = m
			end
		end
		tipPart = tipPart or part(m, "Tip", Enum.PartType.Block, Vector3.new(1.2, 0.8, 0.8), CFrame.new(0.6, 0, 0), colour, Enum.Material.Neon)
		capPart = part(m, "CapAnchor", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), CFrame.new(11.4, 0, 0), colour)
		capPart.Transparency = 1
	else
		local CYL = Enum.PartType.Cylinder
		local WHITE = Color3.fromRGB(245, 245, 245)
		local BLACK = Color3.fromRGB(20, 20, 25)
		tipPart = part(m, "Tip", CYL, Vector3.new(1.4, 0.9, 0.9), CFrame.new(0.7, 0, 0), colour, Enum.Material.Neon)
		part(m, "Collar", CYL, Vector3.new(1.2, 1.8, 1.8), CFrame.new(1.9, 0, 0), Color3.fromRGB(190, 195, 205))
		part(m, "Body", CYL, Vector3.new(7, 2.8, 2.8), CFrame.new(6, 0, 0), WHITE)
		part(m, "Band", CYL, Vector3.new(1.4, 2.9, 2.9), CFrame.new(3.6, 0, 0), colour)
		capPart = part(m, "Cap", CYL, Vector3.new(2.4, 3, 3), CFrame.new(10.6, 0, 0), colour)
		part(m, "Clip", Enum.PartType.Block, Vector3.new(2.6, 0.4, 0.7), CFrame.new(10.2, -1.6, 0), colour)
		for _, side in { -1, 1 } do
			part(m, "Eye", Enum.PartType.Ball, Vector3.new(1.2, 1.2, 1.2), CFrame.new(7.6, 1.2, 0.62 * side), WHITE)
			part(m, "Pupil", Enum.PartType.Ball, Vector3.new(0.55, 0.55, 0.55), CFrame.new(7.45, 1.75, 0.55 * side), BLACK)
			part(m, "Brow", Enum.PartType.Block, Vector3.new(0.28, 0.3, 1), CFrame.new(8.55, 1.3, 0.62 * side) * CFrame.Angles(0, 0.5 * side, 0), BLACK)
		end
		part(m, "Mouth", Enum.PartType.Block, Vector3.new(0.22, 0.3, 1.1), CFrame.new(6.3, 1.38, 0), BLACK)
	end
	local cap = capPart

	-- name + health bar
	local bb = Instance.new("BillboardGui")
	bb.Name = "Health"
	bb.Size = UDim2.fromOffset(170, 46)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 250
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.55)
	title.Text = "SCRIBBLER!"
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 90, 90)
	title.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = title
	title.Parent = bb
	local back = Instance.new("Frame")
	back.Position = UDim2.fromScale(0.05, 0.62)
	back.Size = UDim2.fromScale(0.9, 0.3)
	back.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = back
	local backStroke = Instance.new("UIStroke")
	backStroke.Thickness = 2
	backStroke.Parent = back
	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(1, 1)
	bar.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
	corner:Clone().Parent = bar
	bar.Parent = back
	back.Parent = bb
	bb.Parent = cap

	-- ink drips while drawing
	local drips = Instance.new("ParticleEmitter")
	drips.Name = "Drips"
	drips.Color = ColorSequence.new(colour)
	drips.Size = NumberSequence.new(0.35, 0)
	drips.Lifetime = NumberRange.new(0.5, 0.9)
	drips.Rate = 14
	drips.Speed = NumberRange.new(2, 4)
	drips.SpreadAngle = Vector2.new(40, 40)
	drips.Acceleration = Vector3.new(0, -25, 0)
	drips.Parent = m:FindFirstChild("Tip")
	return m, root, bar
end

-- pose: tip on the board at (px, py), pen leaning up and out towards the players, wobbling
local function poseCFrame(a: Active, t: number): CFrame
	local cf = a.board.CFrame
	local out = cf.LookVector -- the board's front face is local -Z
	local up, right = cf.UpVector, cf.RightVector
	local lean = math.sin(t * 7) * 0.12 + math.cos(a.heading) * 0.25
	local axis = (up + out * 0.55 + right * lean).Unit
	local side = axis:Cross(out).Unit
	local front = side:Cross(axis).Unit
	return CFrame.fromMatrix(a.tip, axis, front)
end

-- helpers -------------------------------------------------------------------------------
local function nearPlayers(zone: C.Zone, board: BasePart): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - board.Position).Magnitude < NEAR_STUDS and (zone.unlock == nil or Data.level(p, zone.unlock) >= 1) then
			table.insert(list, p)
		end
	end
	return list
end

local function distToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local len = ab:Dot(ab)
	local t = if len > 0 then math.clamp((p - a):Dot(ab) / len, 0, 1) else 0
	return (a + ab * t - p).Magnitude
end

local function burst(at: Vector3, colour: Color3, count: number)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(colour)
	e.Size = NumberSequence.new(0.8, 0)
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(10, 20)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -20, 0)
	e.Enabled = false
	e.Parent = a
	e:Emit(count)
	task.delay(1.5, function()
		a:Destroy()
	end)
end

-- end of event --------------------------------------------------------------------------
local function finish(a: Active, beaten: boolean)
	if a.done then
		return
	end
	a.done = true
	if active == a then
		active = nil
	end
	local zone = a.zone
	if beaten then
		burst(a.tip + a.board.CFrame.LookVector * 3, Color3.fromRGB(255, 230, 90), 60)
		local cents = zone.stickerCents * 2
		local gems = zone.gems / 5
		for p, n in a.hits do
			if p.Parent and n > 0 then
				Data.addCents(p, cents)
				p:SetAttribute("Gems", (p:GetAttribute("Gems") or 0) + math.ceil(gems * C.gemMultiplier(p)))
				Data.notify(p, "+" .. C.money(cents), "cash")
				Data.quest(p, "scribbler", 1) -- quest "Beat the Scribbler" (2026-12-09)
				Data.notify(p, "You beat the Scribbler! +" .. C.money(cents) .. " +" .. gems .. " gem" .. (if gems > 1 then "s" else ""), "quest")
			end
		end
		Data.notifyAll("The Scribbler in " .. zone.name .. " was erased!", "quest")
		a.model:Destroy()
	else
		Data.notifyAll("The Scribbler got away from " .. zone.name .. "! Clean up its mess", "warn")
		local tip = a.model:FindFirstChild("Tip")
		local drips = tip and tip:FindFirstChild("Drips") :: ParticleEmitter?
		if drips then
			drips.Enabled = false
		end
		-- fly up and away
		local from = a.model:GetPivot()
		local to = from + a.board.CFrame.LookVector * 20 + Vector3.new(0, 60, 0)
		local value = Instance.new("CFrameValue")
		value.Value = from
		value.Changed:Connect(function(cf)
			a.model:PivotTo(cf)
		end)
		local tween = TweenService:Create(value, TweenInfo.new(2.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = to })
		tween:Play()
		tween.Completed:Connect(function()
			value:Destroy()
			a.model:Destroy()
		end)
	end
end

-- start ----------------------------------------------------------------------------------
local function spawnAt(zoneId: number): (boolean, string)
	if active then
		return false, "A Scribbler is already out"
	end
	local zone = C.Zones[zoneId]
	local board = zone and C.getBoard(zone.id)
	if not board then
		return false, "No board"
	end
	if (RS:GetAttribute("Clean" .. zone.id) or 0) >= 100 then
		return false, zone.name .. " is changing boards"
	end
	local colourIndex = rng:NextInteger(1, #COLOURS)
	local model, root, bar = buildModel(colourIndex)
	local hp = BASE_HP + HP_PER_PLAYER * math.max(0, #nearPlayers(zone, board) - 1)
	local a: Active = {
		zone = zone, board = board, model = model, root = root, bar = bar,
		hp = hp, maxHp = hp,
		px = rng:NextNumber(MARGIN * 2, zone.width - MARGIN * 2),
		py = rng:NextNumber(zone.height * 0.35, zone.height - MARGIN * 2), -- start low enough to reach
		heading = rng:NextNumber(0, math.pi * 2),
		tip = Vector3.zero, stunUntil = 0, hits = {}, lastHit = {}, done = false,
	}
	a.tip = C.toWorld(zone, board, a.px, a.py)
	model:PivotTo(poseCFrame(a, 0))
	model.Parent = workspace
	active = a
	Data.notifyAll("A SCRIBBLER is drawing on " .. zone.name .. "! Rub it with your eraser!", "warn")

	local started = os.clock()
	local lastX, lastY = a.px, a.py
	local drawClock = 0
	local turn = rng:NextNumber(-1, 1)
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function(dt)
		if a.done then
			conn:Disconnect()
			return
		end
		local now = os.clock()
		if now - started > LIFETIME then
			conn:Disconnect()
			finish(a, false)
			return
		end
		local stunned = now < a.stunUntil
		if not stunned then
			-- wander: smooth random turning, steer back inside the margins
			turn = math.clamp(turn + rng:NextNumber(-6, 6) * dt, -2.5, 2.5)
			a.heading += turn * dt
			local nx = a.px + math.cos(a.heading) * SPEED_PX * dt
			local ny = a.py + math.sin(a.heading) * SPEED_PX * dt
			if nx < MARGIN or nx > a.zone.width - MARGIN or ny < MARGIN or ny > a.zone.height - MARGIN then
				local cx, cy = a.zone.width / 2 - a.px, a.zone.height / 2 - a.py
				a.heading = math.atan2(cy, cx) + rng:NextNumber(-0.6, 0.6)
				nx = math.clamp(nx, MARGIN, a.zone.width - MARGIN)
				ny = math.clamp(ny, MARGIN, a.zone.height - MARGIN)
			end
			a.px, a.py = nx, ny
			drawClock += dt
			if drawClock >= 0.1 then
				drawClock = 0
				local added = api:Invoke("ink", a.zone.id, { lastX, lastY, a.px, a.py, LINE_PX, LAYERS, colourIndex })
				if added == nil then -- board finished / resetting: leave
					conn:Disconnect()
					finish(a, false)
					return
				end
				lastX, lastY = a.px, a.py
			end
		end
		a.tip = C.toWorld(a.zone, a.board, a.px, a.py)
		local pose = poseCFrame(a, now)
		if stunned then
			pose = pose * CFrame.new(0, 0, math.sin(now * 60) * 0.3) -- shake when hit
		end
		model:PivotTo(pose)
	end)
	return true, "Scribbler on " .. zone.name
end

-- damage from eraser strokes --------------------------------------------------------------
rubbed.Event:Connect(function(zoneId: number, player: Player, wa: Vector3, wb: Vector3)
	local a = active
	if not a or a.done or a.zone.id ~= zoneId then
		return
	end
	if distToSegment(a.tip, wa, wb) > HIT_STUDS then
		return
	end
	local now = os.clock()
	if a.lastHit[player] and now - a.lastHit[player] < HIT_COOLDOWN then
		return
	end
	a.lastHit[player] = now
	local damage = C.toolStats(player:GetAttribute("ToolEquipped")).hit + Data.level(player, "ScribblerSlayer")
	a.hp -= damage
	a.hits[player] = (a.hits[player] or 0) + damage
	a.stunUntil = now + 0.25
	a.bar.Size = UDim2.fromScale(math.max(0, a.hp / a.maxHp), 1)
	burst(a.tip + a.board.CFrame.LookVector, Color3.new(1, 1, 1), 6)
	if a.hp <= 0 then
		finish(a, true)
	end
end)

-- schedule (2026-12-02, user): no more timer. On zone 1 a Scribbler comes once per board at each PEN_AT % clean
-- (bosses take 50% and 70% in BossServer). If a boss or another Scribbler is out it waits; never at 100%.
-- 2026-12-08 early-game fix: first Scribbler at 5% (~3.5 min), then every 10-20% (bosses: Rex 10%, Inktopus 40%)
local PEN_AT = { 5, 20, 30, 55, 70, 85 }
local PEN_ZONE = 1
task.spawn(function()
	local came: { [number]: boolean } = {}
	local lastRound = RS:GetAttribute("Round" .. PEN_ZONE)
	local lowSeen = true
	while true do
		task.wait(0.5)
		local pct = RS:GetAttribute("Clean" .. PEN_ZONE) or 0
		local round = RS:GetAttribute("Round" .. PEN_ZONE)
		if round ~= lastRound then -- a fresh board; 2026-12-08: by Round, not "below 5%" (a 5% Scribbler adds ink)
			lastRound = round
			table.clear(came)
		end
		if not active and not RS:GetAttribute("BossActive") and pct < 100 then
			for _, at in PEN_AT do
				if not came[at] and pct >= at then
					came[at] = true
					spawnAt(PEN_ZONE)
					break
				end
			end
		end
	end
end)

-- admin hook: Invoke(zoneId) -> ok, message
local spawnFn = Instance.new("BindableFunction")
spawnFn.Name = "Spawn"
spawnFn.OnInvoke = spawnAt
spawnFn.Parent = script

Players.PlayerRemoving:Connect(function(p)
	if active then
		active.hits[p] = nil
		active.lastHit[p] = nil
	end
end)

