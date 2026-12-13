-- INK BOMB (agy, 2026-12-09; reviewed by Claude)
-- Every ~2.5-3.5 minutes an ink bomb appears on the zone 1 board, low enough to reach from the floor and close to a
-- player who is erasing. Rub it with any eraser (HITS strokes) to detonate it: it blasts a huge circle of ink off the
-- board, splits the erased ink cash among everyone who rubbed it, and fades after LIFETIME seconds if untouched.
-- Never during a boss fight or while Gold Ink is active. Uses BoardServer.Rubbed and BoardServer.DroneApi ("stamp").
-- Studio: /inkbomb in the chat spawns one now.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local FIRST_DELAY = 90 -- seconds after a player first stands at the board
local EVERY_MIN, EVERY_MAX = 150, 210 -- seconds between bombs
local LIFETIME = 40
local RADIUS = 2.6 -- studs
local HITS = 6 -- strokes through it to explode
local BLAST_STUDS = 20 -- erase radius in studs

local RED = Color3.fromRGB(170, 20, 30)
local RED_DARK = Color3.fromRGB(95, 10, 20)
local BOMB_BLACK = Color3.fromRGB(25, 25, 30)
local GLOW_RED = Color3.fromRGB(255, 50, 40)
local FUSE_ORANGE = Color3.fromRGB(255, 150, 40)
local TAG_RED = Color3.fromRGB(255, 80, 70)
local BOOM_COLOR = Color3.fromRGB(255, 90, 60)
local BLAST_COLOR = Color3.fromRGB(255, 85, 35)

local boardServer = script.Parent:WaitForChild("BoardServer")
local rubbed = boardServer:WaitForChild("Rubbed") :: BindableEvent
local droneApi = boardServer:WaitForChild("DroneApi") :: BindableFunction
local rng = Random.new()

type Splat = { model: Model, core: BasePart, center: Vector3, hits: { [Player]: number }, total: number, done: boolean }
local active: Splat? = nil

local function board(): BasePart?
	return C.getBoard(ZONE_ID)
end

local function disc(model: Model, name: string, cf: CFrame, d: number, color: Color3, tr: number?, neon: boolean?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.15, d, d)
	p.CFrame = cf
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Transparency = tr or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = model
	return p
end

local function sparkles(parent: Instance, rate: number, color: Color3?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(70, 70)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	e.Color = ColorSequence.new(color or FUSE_ORANGE)
	e.Parent = parent
	return e
end

-- a spot in the bottom band, near someone standing at the board
local function pickSpot(b: BasePart): Vector3?
	local look = b.CFrame.LookVector
	local half = b.Size.X / 2 - RADIUS - 2
	local near = {}
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local rel = b.CFrame:PointToObjectSpace(root.Position)
			if rel.Z < 0 and rel.Z > -45 and math.abs(rel.X) < b.Size.X / 2 + 10 then
				table.insert(near, root.Position)
			end
		end
	end
	if #near == 0 then
		return nil
	end
	local at = near[rng:NextInteger(1, #near)]
	local centre = b.Position
	local x = math.clamp(at.X + rng:NextNumber(-16, 16), centre.X - half, centre.X + half)
	local bottom = b.Position.Y - b.Size.Y / 2
	local y = bottom + rng:NextNumber(6, 11) -- reachable from the floor with the starter eraser
	return Vector3.new(x, y, centre.Z) + look * (b.Size.Z / 2 + 0.12)
end

local function popText(at: Vector3, text: string)
	local a = Instance.new("Part")
	a.Anchored = true
	a.CanCollide = false
	a.CanQuery = false
	a.CanTouch = false
	a.Transparency = 1
	a.Size = Vector3.one * 0.2
	a.Position = at
	a.Parent = workspace
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(9, 2.4)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 160
	bb.Parent = a
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = BOOM_COLOR
	t.Parent = bb
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(70, 10, 10)
	s.Parent = t
	TweenService:Create(a, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = at + Vector3.new(0, 6, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1.0), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1.0), { Transparency = 1 }):Play()
	task.delay(1.8, function()
		a:Destroy()
	end)
end

local function remove(s: Splat, popped: boolean)
	if s.done then
		return
	end
	s.done = true
	if active == s then
		active = nil
	end
	if popped then
		-- visual-only blast sphere (never a real Explosion instance)
		local sphere = Instance.new("Part")
		sphere.Name = "InkBombBlast"
		sphere.Shape = Enum.PartType.Ball
		sphere.Material = Enum.Material.Neon
		sphere.Color = BLAST_COLOR
		sphere.Transparency = 0.25
		sphere.Size = Vector3.one * 2
		sphere.Position = s.center
		sphere.Anchored = true
		sphere.CanCollide = false
		sphere.CanQuery = false
		sphere.CanTouch = false
		sphere.CastShadow = false
		sphere.Parent = workspace
		TweenService:Create(
			sphere,
			TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.one * (BLAST_STUDS * 2), Transparency = 1 }
		):Play()
		task.delay(0.55, function()
			sphere:Destroy()
		end)

		local sparkBurst = sparkles(s.core, 0, FUSE_ORANGE)
		sparkBurst.Speed = NumberRange.new(12, 26)
		sparkBurst.SpreadAngle = Vector2.new(180, 180)
		sparkBurst.Acceleration = Vector3.new(0, -30, 0)
		sparkBurst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
		sparkBurst:Emit(80)

		local drops = Instance.new("ParticleEmitter")
		drops.Rate = 0
		drops.Lifetime = NumberRange.new(0.6, 1.2)
		drops.Speed = NumberRange.new(10, 24)
		drops.SpreadAngle = Vector2.new(180, 180)
		drops.Acceleration = Vector3.new(0, -30, 0)
		drops.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.2) })
		drops.Color = ColorSequence.new(RED_DARK, RED)
		drops.Parent = s.core
		drops:Emit(40)
	end
	for _, d in s.model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "TagAnchor" and d.Name ~= "Fuse" then
			TweenService:Create(d, TweenInfo.new(popped and 0.35 or 1.5), { Transparency = 1, Size = d.Size * (popped and 1.8 or 0.6) }):Play()
		elseif d:IsA("BillboardGui") then
			d.Enabled = false
		elseif d:IsA("ParticleEmitter") and d.Rate > 0 then
			d.Enabled = false
		elseif d:IsA("PointLight") then
			d.Enabled = false
		end
	end
	task.delay(2, function()
		s.model:Destroy()
	end)
end

local function explode(s: Splat)
	local topPlayer: Player? = nil
	local topHits = 0
	local totalHits = 0
	for p, n in s.hits do
		if p.Parent and n > 0 then
			totalHits += n
			if n > topHits then
				topHits = n
				topPlayer = p
			end
		end
	end

	local b = board()
	local cents = 0
	if b then
		local zone = C.Zones[ZONE_ID]
		local px = C.toPixel(zone, b, s.center)
		local radiusPx = BLAST_STUDS * (zone.width / b.Size.X)
		local _, rawCents = droneApi:Invoke("stamp", ZONE_ID, { px.X, px.Y, px.X, px.Y, radiusPx, 1e9, C.InkLayers }, topPlayer)
		if typeof(rawCents) == "number" then
			cents = rawCents
		end
	end

	if totalHits > 0 then
		for p, n in s.hits do
			if p.Parent and n > 0 then
				local share = n / totalHits
				-- cash capped at 3 of the player's own buckets (a 20-stud blast is ~15k ink, too much cash for the pace;
				-- the real prize is the big hole in the board) (Claude review)
				local cap = Data.stat(p, "Capacity") * 3 * (C.Zones[ZONE_ID].value or 1)
				local amount = math.floor(math.min(share * cents, cap) * Data.sellMultiplier(p))
				Data.addCents(p, amount)
				Data.notify(p, "INK BOMB! +" .. C.money(amount), "cash")
				Data.quest(p, "inkbomb", 1)
			end
		end
	end

	popText(s.center + Vector3.new(0, 2, 0) + (if b then b.CFrame.LookVector * 3.5 else Vector3.zero), "BOOM!")
end

local function spawnBomb(): (boolean, string)
	if active then
		return false, "An ink bomb is already out"
	end
	if RS:GetAttribute("BossActive") then
		return false, "Boss is active"
	end
	if workspace:FindFirstChild("GoldInk") then
		return false, "Gold ink is already out"
	end
	if workspace:FindFirstChild("RunawayInk") then
		return false, "Runaway ink is out"
	end
	if workspace:FindFirstChild("MemeInk") then
		return false, "Mystery ink is out"
	end
	local b = board()
	if not b then
		return false, "No board"
	end
	local at = pickSpot(b)
	if not at then
		return false, "Nobody at the board"
	end
	local look = b.CFrame.LookVector
	local face = CFrame.lookAt(at, at + look) * CFrame.Angles(0, math.rad(90), 0) -- cylinder axis (X) out of the board
	local model = Instance.new("Model")
	model.Name = "InkBomb"
	local core = disc(model, "Core", face, RADIUS * 2, RED)
	for i = 1, 6 do
		local ang = (i / 6) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local off = Vector3.new(0, math.sin(ang), math.cos(ang)) * RADIUS * rng:NextNumber(0.95, 1.2)
		disc(model, "Blob", face * CFrame.new(-0.01, off.Y, off.Z), rng:NextNumber(1.1, 1.9), if i % 2 == 0 then RED_DARK else RED)
	end
	disc(model, "Bomb", face * CFrame.new(0.02, 0, 0), RADIUS * 1.1, BOMB_BLACK)
	disc(model, "Shine", face * CFrame.new(0.04, RADIUS * 0.22, -RADIUS * 0.18), RADIUS * 0.28, Color3.fromRGB(255, 255, 255), 0, true)
	local glow = disc(model, "Glow", face * CFrame.new(-0.03, 0, 0), RADIUS * 3.4, GLOW_RED, 0.8, true)

	-- orange fuse sparks at the top edge of the black bomb disc
	local fuse = Instance.new("Part")
	fuse.Name = "Fuse"
	fuse.Anchored = true
	fuse.CanCollide = false
	fuse.CanQuery = false
	fuse.CanTouch = false
	fuse.CastShadow = false
	fuse.Transparency = 1
	fuse.Size = Vector3.one * 0.2
	fuse.CFrame = face * CFrame.new(0.05, RADIUS * 0.55, 0)
	fuse.Parent = model
	sparkles(fuse, 25, FUSE_ORANGE)

	local light = Instance.new("PointLight")
	light.Color = GLOW_RED
	light.Range = 14
	light.Brightness = 2
	light.Parent = core

	-- the tag sits on its own invisible anchor 3.5 studs out from the board
	local anchor = Instance.new("Part")
	anchor.Name = "TagAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = at + look * 3.5 + Vector3.new(0, RADIUS + 1.4, 0)
	anchor.Parent = model
	local bb = Instance.new("BillboardGui")
	bb.Name = "Tag"
	bb.Size = UDim2.fromScale(11, 1.8)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = "RUB THE INK BOMB!"
	t.TextColor3 = TAG_RED
	t.Parent = bb
	local st = Instance.new("UIStroke")
	st.Thickness = 2.5
	st.Color = Color3.fromRGB(70, 10, 10)
	st.Parent = t
	model.PrimaryPart = core
	model.Parent = workspace

	-- pulsing red glow
	TweenService:Create(glow, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.55 }):Play()

	local s: Splat = { model = model, core = core, center = at, hits = {}, total = 0, done = false }
	active = s
	Data.notifyAll("An INK BOMB appeared on the board! Rub it to blow up the ink!", "warn")
	task.delay(LIFETIME, function()
		remove(s, false)
	end)
	return true, "Ink bomb spawned"
end

-- distance from point c to the segment a-b
local function segDist(a: Vector3, b: Vector3, c: Vector3): number
	local ab = b - a
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp((c - a):Dot(ab) / len2, 0, 1) else 0
	return (a + ab * t - c).Magnitude
end

rubbed.Event:Connect(function(zoneId: number, player: Player, wa: Vector3, wb: Vector3)
	local s = active
	if zoneId ~= ZONE_ID or not s or s.done then
		return
	end
	if segDist(wa, wb, s.center) > RADIUS + 1.2 then
		return
	end
	s.hits[player] = (s.hits[player] or 0) + 1
	s.total += 1
	-- shrink a little with every rub so the player sees it working
	local k = 1 - 0.06 * math.min(s.total, HITS)
	for _, d in s.model:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "Glow" and d.Name ~= "TagAnchor" and d.Name ~= "Fuse" then
			d.Transparency = math.min(0.5, 0.05 * s.total)
		end
	end
	s.core.Size = Vector3.new(0.15, RADIUS * 2 * k, RADIUS * 2 * k)
	if s.total >= HITS then
		explode(s)
		remove(s, true)
	end
end)

-- schedule
task.spawn(function()
	local nextAt: number? = nil
	while true do
		task.wait(1)
		local now = os.clock()
		if not nextAt then
			local b = board()
			if b and pickSpot(b) then
				nextAt = now + FIRST_DELAY
			end
		elseif now >= nextAt and not active and not RS:GetAttribute("BossActive") and not workspace:FindFirstChild("GoldInk") and not workspace:FindFirstChild("RunawayInk") and not workspace:FindFirstChild("MemeInk") then
			local ok = spawnBomb()
			nextAt = now + (if ok then rng:NextNumber(EVERY_MIN, EVERY_MAX) else 10)
		end
	end
end)

local spawnFn = Instance.new("BindableFunction")
spawnFn.Name = "Spawn"
spawnFn.OnInvoke = spawnBomb
spawnFn.Parent = script

if RunService:IsStudio() then
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "InkBomb"
	cmd.PrimaryAlias = "/inkbomb"
	cmd.Triggered:Connect(function()
		spawnBomb()
	end)
	cmd.Parent = game:GetService("TextChatService")
end

Players.PlayerRemoving:Connect(function(p)
	local s = active
	if s then
		s.hits[p] = nil
	end
end)
