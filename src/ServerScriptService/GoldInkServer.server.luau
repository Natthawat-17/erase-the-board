-- GOLD INK (Claude, 2026-12-08, early-game fix step 4)
-- Every ~2 minutes a glowing gold ink splat appears on the zone 1 board, low enough to reach from the floor and
-- close to a player who is erasing. Rub it with any eraser (HITS strokes) and it pops: everyone who rubbed it gets
-- cash (2 full buckets of their own size, at least $10) and a couple of gems. It fades after LIFETIME seconds.
-- Never during a boss fight. Uses BoardServer.Rubbed (every accepted eraser stroke, even with a full bucket).
-- Studio: /goldink in the chat calls one now.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local FIRST_DELAY = 45 -- seconds after a player first stands at the board
local EVERY_MIN, EVERY_MAX = 100, 140 -- seconds between splats
local LIFETIME = 40
local RADIUS = 2.6 -- studs
local HITS = 8 -- strokes through it to pop it
local GOLD = Color3.fromRGB(255, 205, 60)
local GOLD_DARK = Color3.fromRGB(230, 150, 20)

local rubbed = script.Parent:WaitForChild("BoardServer"):WaitForChild("Rubbed") :: BindableEvent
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

local function sparkles(parent: Instance, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(70, 70)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	e.Color = ColorSequence.new(GOLD)
	e.Parent = parent
	return e
end

-- a spot in the bottom band, near someone standing at the board (or anywhere along it)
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
	t.TextColor3 = GOLD
	t.Parent = bb
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(90, 50, 0)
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
		local burst = sparkles(s.core, 0)
		burst.Speed = NumberRange.new(10, 22)
		burst.SpreadAngle = Vector2.new(90, 90)
		burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
		burst:Emit(60)
	end
	for _, d in s.model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "TagAnchor" then
			TweenService:Create(d, TweenInfo.new(popped and 0.35 or 1.5), { Transparency = 1, Size = d.Size * (popped and 1.8 or 0.6) }):Play()
		elseif d:IsA("BillboardGui") then
			d.Enabled = false
		elseif d:IsA("ParticleEmitter") and d.Rate > 0 then
			d.Enabled = false
		end
	end
	task.delay(2, function()
		s.model:Destroy()
	end)
end

local function reward(s: Splat)
	for p, n in s.hits do
		if p.Parent and n > 0 then
			local cents = math.max(1000, math.floor(Data.stat(p, "Capacity") * 2 * (C.Zones[ZONE_ID].value or 1) * Data.sellMultiplier(p)))
			local gems = math.max(1, math.floor(2 * C.gemMultiplier(p)))
			Data.addCents(p, cents)
			p:SetAttribute("Gems", (p:GetAttribute("Gems") or 0) + gems)
			Data.notify(p, "GOLD INK! +" .. C.money(cents) .. " +" .. gems .. " gems", "cash")
			Data.quest(p, "goldink", 1)
		end
	end
	local b = board()
	popText(s.center + Vector3.new(0, 2, 0) + (if b then b.CFrame.LookVector * 3.5 else Vector3.zero), "GOLD INK!")
end

local function spawnSplat(): (boolean, string)
	if active then
		return false, "A gold ink splat is already out"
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
	model.Name = "GoldInk"
	local core = disc(model, "Core", face, RADIUS * 2, GOLD)
	disc(model, "Shine", face * CFrame.new(0.02, RADIUS * 0.35, -RADIUS * 0.3), RADIUS * 0.55, Color3.fromRGB(255, 245, 190), 0, true)
	-- a few drips and blobs so it reads as a splat, not a coin
	for i = 1, 6 do
		local ang = (i / 6) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local off = Vector3.new(0, math.sin(ang), math.cos(ang)) * RADIUS * rng:NextNumber(0.95, 1.2)
		disc(model, "Blob", face * CFrame.new(-0.01, off.Y, off.Z), rng:NextNumber(1.1, 1.9), if i % 2 == 0 then GOLD_DARK else GOLD)
	end
	local glow = disc(model, "Glow", face * CFrame.new(-0.03, 0, 0), RADIUS * 3.4, GOLD, 0.8, true)
	sparkles(core, 10)
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 14
	light.Brightness = 2
	light.Parent = core
	-- the tag sits on its own invisible anchor in front of the splat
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
	bb.AlwaysOnTop = true -- never cut by the board (note: Studio MCP screen captures do not draw AlwaysOnTop guis)
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Parent = anchor
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = "RUB THE GOLD INK!"
	t.TextColor3 = GOLD
	t.Parent = bb
	local st = Instance.new("UIStroke")
	st.Thickness = 2.5
	st.Color = Color3.fromRGB(90, 50, 0)
	st.Parent = t
	model.PrimaryPart = core
	model.Parent = workspace

	-- gentle pulse
	TweenService:Create(glow, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.55 }):Play()

	local s: Splat = { model = model, core = core, center = at, hits = {}, total = 0, done = false }
	active = s
	Data.notifyAll("GOLD INK appeared on the board! Rub it for a bonus!", "quest")
	task.delay(LIFETIME, function()
		remove(s, false)
	end)
	return true, "Gold ink spawned"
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
		if d:IsA("BasePart") and d.Name ~= "Glow" and d.Name ~= "TagAnchor" then
			d.Transparency = math.min(0.5, 0.05 * s.total)
		end
	end
	s.core.Size = Vector3.new(0.15, RADIUS * 2 * k, RADIUS * 2 * k)
	if s.total >= HITS then
		reward(s)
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
			if pickSpot(board() or Instance.new("Part")) and board() then
				nextAt = now + FIRST_DELAY
			end
		elseif now >= nextAt and not active and not RS:GetAttribute("BossActive") and not workspace:FindFirstChild("InkBomb") and not workspace:FindFirstChild("RunawayInk") and not workspace:FindFirstChild("MemeInk") then
			local ok = spawnSplat()
			nextAt = now + (if ok then rng:NextNumber(EVERY_MIN, EVERY_MAX) else 10)
		end
	end
end)

local spawnFn = Instance.new("BindableFunction")
spawnFn.Name = "Spawn"
spawnFn.OnInvoke = spawnSplat
spawnFn.Parent = script

if RunService:IsStudio() then
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "GoldInk"
	cmd.PrimaryAlias = "/goldink"
	cmd.Triggered:Connect(function()
		spawnSplat()
	end)
	cmd.Parent = game:GetService("TextChatService")
end

Players.PlayerRemoving:Connect(function(p)
	local s = active
	if s then
		s.hits[p] = nil
	end
end)
