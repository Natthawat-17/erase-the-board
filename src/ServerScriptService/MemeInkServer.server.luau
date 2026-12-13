-- MEME UNDER THE INK (agy, 2026-12-09; reviewed by Claude). Pictures: user's animal memes, uploaded by Claude.
-- Every ~3-4 minutes a dark purple mystery ink splat appears on the zone 1 board, low enough to reach from the floor
-- and close to a player who is erasing. Rub it 5 times to wipe away the ink and reveal a hidden animal meme + caption:
-- everyone who rubbed it gets cash and quest progress, and the meme stays up for 8 s before fading out.
-- Never during a boss fight or while Gold Ink / Ink Bomb / Runaway Ink is active. Uses BoardServer.Rubbed.
-- Studio: /meme in the chat spawns one now.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local FIRST_DELAY = 210 -- seconds after a player first stands at the board
local EVERY_MIN, EVERY_MAX = 170, 230 -- seconds between splats
local LIFETIME = 40
local HITS = 5
local PIC_H = 9 -- studs (Claude: 6 looked small on screen)
local REVEAL_HOLD = 8 -- seconds the revealed meme stays on the board
local FADE_OUT = 1 -- seconds to fade picture and caption out

local INK_DARK = Color3.fromRGB(35, 25, 55)
local INK_PURPLE = Color3.fromRGB(60, 40, 95)
local TAG_PURPLE = Color3.fromRGB(200, 160, 255)
local STROKE_PURPLE = Color3.fromRGB(55, 20, 85)
local GLOW_PURPLE = Color3.fromRGB(160, 100, 240)

type MemeDef = { id: string, w: number, h: number, caption: string }

local MEMES: { MemeDef } = {
	{ id = "rbxassetid://140614742908128", w = 282, h = 498, caption = "me after cleaning 1% of the board" },
	{ id = "rbxassetid://114450253935246", w = 250, h = 242, caption = "when the bucket is full again" },
	{ id = "rbxassetid://124450607031769", w = 300, h = 300, caption = "me buying Brush Size at 3am" },
	{ id = "rbxassetid://101888716849510", w = 250, h = 174, caption = "the Scribbler watching you clean" },
	{ id = "rbxassetid://87777306203115", w = 288, h = 512, caption = "HUH? who drew this??" },
	{ id = "rbxassetid://75611742369777", w = 250, h = 238, caption = "Doodle Rex is coming at 10%" },
	{ id = "rbxassetid://127127849533243", w = 300, h = 169, caption = "teacher walking in" },
}

local rubbed = script.Parent:WaitForChild("BoardServer"):WaitForChild("Rubbed") :: BindableEvent
local rng = Random.new()
local lastMemeIdx = 0

type MemeSplat = {
	model: Model,
	center: Vector3,
	look: Vector3,
	hitRadius: number,
	meme: MemeDef,
	coverParts: { BasePart },
	glow: BasePart,
	image: Decal,
	imageStroke: BasePart, -- white frame part behind the picture
	tagGui: BillboardGui,
	rubSparkles: ParticleEmitter,
	hits: { [Player]: number },
	total: number,
	done: boolean,
}

local active: MemeSplat? = nil

local function board(): BasePart?
	return C.getBoard(ZONE_ID)
end

local function pickMeme(): MemeDef
	local idx: number
	if lastMemeIdx == 0 then
		idx = rng:NextInteger(1, #MEMES)
	else
		idx = rng:NextInteger(1, #MEMES - 1)
		if idx >= lastMemeIdx then
			idx += 1
		end
	end
	lastMemeIdx = idx
	return MEMES[idx]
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
	e.Lifetime = NumberRange.new(0.35, 0.7)
	e.Speed = NumberRange.new(3, 8)
	e.SpreadAngle = Vector2.new(80, 80)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	e.Color = ColorSequence.new(TAG_PURPLE)
	e.Parent = parent
	return e
end

-- a spot in the bottom band, near someone standing at the board
local function pickSpot(b: BasePart, margin: number?): Vector3?
	local look = b.CFrame.LookVector
	local half = b.Size.X / 2 - (margin or 5.5) - 2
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
	a.CastShadow = false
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
	t.TextColor3 = TAG_PURPLE
	t.Parent = bb
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = STROKE_PURPLE
	s.Parent = t
	TweenService:Create(a, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = at + Vector3.new(0, 6, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1.0), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1.0), { Transparency = 1 }):Play()
	task.delay(1.8, function()
		a:Destroy()
	end)
end

-- distance from point c to the segment a-b
local function segDist(a: Vector3, b: Vector3, c: Vector3): number
	local ab = b - a
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp((c - a):Dot(ab) / len2, 0, 1) else 0
	return (a + ab * t - c).Magnitude
end

local function expire(s: MemeSplat)
	if s.done then
		return
	end
	s.done = true
	if active == s then
		active = nil
	end
	s.tagGui.Enabled = false
	local info = TweenInfo.new(1.5, Enum.EasingStyle.Linear)
	for _, part in s.coverParts do
		TweenService:Create(part, info, { Transparency = 1, Size = part.Size * 0.6 }):Play()
	end
	TweenService:Create(s.glow, info, { Transparency = 1 }):Play()
	TweenService:Create(s.image, info, { Transparency = 1 }):Play()
	TweenService:Create(s.imageStroke, info, { Transparency = 1 }):Play()
	task.delay(1.8, function()
		s.model:Destroy()
	end)
end

local function reveal(s: MemeSplat)
	if s.done then
		return
	end
	s.done = true
	s.tagGui.Enabled = false

	for _, part in s.coverParts do
		part.Transparency = 1
	end
	s.glow.Transparency = 1
	s.image.Transparency = 0
	s.imageStroke.Transparency = 0

	-- caption on its own invisible anchor under the picture
	local captionAnchor = Instance.new("Part")
	captionAnchor.Name = "CaptionAnchor"
	captionAnchor.Anchored = true
	captionAnchor.CanCollide = false
	captionAnchor.CanQuery = false
	captionAnchor.CanTouch = false
	captionAnchor.CastShadow = false
	captionAnchor.Transparency = 1
	captionAnchor.Size = Vector3.one * 0.2
	captionAnchor.Position = s.center + s.look * 3.5 - Vector3.new(0, PIC_H / 2 + 1.3, 0)
	captionAnchor.Parent = s.model

	local captionGui = Instance.new("BillboardGui")
	captionGui.Name = "Caption"
	captionGui.Size = UDim2.fromScale(14, 1.6)
	captionGui.AlwaysOnTop = true
	captionGui.LightInfluence = 0
	captionGui.MaxDistance = 120
	captionGui.Parent = captionAnchor

	local captionLabel = Instance.new("TextLabel")
	captionLabel.BackgroundTransparency = 1
	captionLabel.Size = UDim2.fromScale(1, 1)
	captionLabel.Font = Enum.Font.FredokaOne
	captionLabel.TextScaled = true
	captionLabel.Text = s.meme.caption
	captionLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	captionLabel.Parent = captionGui

	local captionStroke = Instance.new("UIStroke")
	captionStroke.Thickness = 3
	captionStroke.Color = Color3.fromRGB(0, 0, 0)
	captionStroke.Parent = captionLabel

	popText(s.center + Vector3.new(0, PIC_H / 2 + 1.5, 0) + s.look * 3.5, "MEME FOUND!")

	for p, n in s.hits do
		if p.Parent and n > 0 then
			local amount = math.max(200, math.floor(Data.stat(p, "Capacity") * 0.5 * (C.Zones[ZONE_ID].value or 1) * Data.sellMultiplier(p)))
			Data.addCents(p, amount)
			Data.notify(p, "MEME FOUND! +" .. C.money(amount), "cash")
			Data.quest(p, "meme", 1)
		end
	end

	task.delay(REVEAL_HOLD, function()
		local fadeInfo = TweenInfo.new(FADE_OUT, Enum.EasingStyle.Linear)
		TweenService:Create(s.image, fadeInfo, { Transparency = 1 }):Play()
		TweenService:Create(s.imageStroke, fadeInfo, { Transparency = 1 }):Play()
		TweenService:Create(captionLabel, fadeInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(captionStroke, fadeInfo, { Transparency = 1 }):Play()
		task.delay(FADE_OUT + 0.1, function()
			if active == s then
				active = nil
			end
			s.model:Destroy()
		end)
	end)
end

local function spawnMeme(): (boolean, string)
	if active or workspace:FindFirstChild("MemeInk") then
		return false, "Mystery ink is already out"
	end
	if RS:GetAttribute("BossActive") then
		return false, "Boss is active"
	end
	if workspace:FindFirstChild("GoldInk") then
		return false, "Gold ink is already out"
	end
	if workspace:FindFirstChild("InkBomb") then
		return false, "Ink bomb is already out"
	end
	if workspace:FindFirstChild("RunawayInk") then
		return false, "Runaway ink is out"
	end
	local b = board()
	if not b then
		return false, "No board"
	end

	local meme = pickMeme()
	local picW = PIC_H * meme.w / meme.h
	local maxDim = math.max(picW, PIC_H)
	local coverDiameter = math.sqrt(picW * picW + PIC_H * PIC_H) + 0.6 -- Claude: cover the picture corners too
	local coverR = coverDiameter / 2

	local at = pickSpot(b, coverR)
	if not at then
		return false, "Nobody at the board"
	end

	local look = b.CFrame.LookVector
	local model = Instance.new("Model")
	model.Name = "MemeInk"

	-- 1. The picture: thin invisible part flat on the board face with a Decal on Front
	local picture = Instance.new("Part")
	picture.Name = "Picture"
	picture.Size = Vector3.new(picW, PIC_H, 0.1)
	picture.CFrame = CFrame.lookAt(at, at + look)
	picture.Transparency = 1
	picture.Anchored = true
	picture.CanCollide = false
	picture.CanQuery = false
	picture.CanTouch = false
	picture.CastShadow = false
	picture.Parent = model

	-- Claude: a Decal, not a SurfaceGui (the SurfaceGui image never drew in Studio tests)
	local img = Instance.new("Decal")
	img.Name = "Image"
	img.Face = Enum.NormalId.Front
	img.Texture = meme.id
	img.Transparency = 0 -- starts shown, hidden by the ink cover in front
	img.Parent = picture

	-- white frame: a slightly bigger thin part just behind the picture
	local imgStroke = Instance.new("Part")
	imgStroke.Name = "Frame"
	imgStroke.Size = Vector3.new(picW + 0.4, PIC_H + 0.4, 0.05)
	imgStroke.CFrame = picture.CFrame * CFrame.new(0, 0, 0.04)
	imgStroke.Color = Color3.fromRGB(255, 255, 255)
	imgStroke.Material = Enum.Material.SmoothPlastic
	imgStroke.Anchored = true
	imgStroke.CanCollide = false
	imgStroke.CanQuery = false
	imgStroke.CanTouch = false
	imgStroke.CastShadow = false
	imgStroke.Parent = model

	-- 2. The dark purple-black ink cover in front of the picture (offset look * 0.06)
	local coverAt = at + look * 0.06
	local coverFace = CFrame.lookAt(coverAt, coverAt + look) * CFrame.Angles(0, math.rad(90), 0)
	local coverParts: { BasePart } = {}

	local core = disc(model, "CoverCore", coverFace, coverDiameter, INK_DARK)
	table.insert(coverParts, core)

	for i = 1, 8 do
		local ang = (i / 8) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local off = Vector3.new(0, math.sin(ang), math.cos(ang)) * coverR * rng:NextNumber(0.85, 1.05)
		local blob = disc(
			model,
			"Blob",
			coverFace * CFrame.new(-0.01, off.Y, off.Z),
			rng:NextNumber(1.6, 2.8),
			if i % 2 == 0 then INK_PURPLE else INK_DARK
		)
		table.insert(coverParts, blob)
	end

	-- faint purple neon glow disc behind everything
	local glowAt = at - look * 0.03
	local glowFace = CFrame.lookAt(glowAt, glowAt + look) * CFrame.Angles(0, math.rad(90), 0)
	local glow = disc(model, "Glow", glowFace, maxDim + 4, GLOW_PURPLE, 0.85, true)

	local rubSparkles = sparkles(core, 0)

	-- 3. Tag on its own invisible anchor (look * 3.5 out, above the cover)
	local anchor = Instance.new("Part")
	anchor.Name = "TagAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = at + look * 3.5 + Vector3.new(0, coverR + 1.4, 0)
	anchor.Parent = model

	local bb = Instance.new("BillboardGui")
	bb.Name = "Tag"
	bb.Size = UDim2.fromScale(12, 1.8)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Parent = anchor

	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = "RUB THE MYSTERY INK!"
	t.TextColor3 = TAG_PURPLE
	t.Parent = bb

	local st = Instance.new("UIStroke")
	st.Thickness = 2.5
	st.Color = STROKE_PURPLE
	st.Parent = t

	model.PrimaryPart = picture
	model.Parent = workspace

	local s: MemeSplat = {
		model = model,
		center = at,
		look = look,
		hitRadius = maxDim / 2 + 1,
		meme = meme,
		coverParts = coverParts,
		glow = glow,
		image = img,
		imageStroke = imgStroke,
		tagGui = bb,
		rubSparkles = rubSparkles,
		hits = {},
		total = 0,
		done = false,
	}
	active = s
	Data.notifyAll("MYSTERY INK appeared on the board! Rub it to see what's under it!", "quest")
	task.delay(LIFETIME, function()
		expire(s)
	end)
	return true, "Mystery ink spawned"
end

rubbed.Event:Connect(function(zoneId: number, player: Player, wa: Vector3, wb: Vector3)
	local s = active
	if zoneId ~= ZONE_ID or not s or s.done then
		return
	end
	if segDist(wa, wb, s.center) > s.hitRadius then
		return
	end
	s.hits[player] = (s.hits[player] or 0) + 1
	s.total += 1

	local frac = math.clamp(s.total / HITS, 0, 1)
	for _, part in s.coverParts do
		part.Transparency = frac
	end
	s.glow.Transparency = 0.85 + 0.15 * frac
	-- picture stays shown; the cover fade reveals it (Claude)
	s.rubSparkles:Emit(12)

	if s.total >= HITS then
		reveal(s)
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
		elseif
			now >= nextAt
			and not active
			and not RS:GetAttribute("BossActive")
			and not workspace:FindFirstChild("GoldInk")
			and not workspace:FindFirstChild("InkBomb")
			and not workspace:FindFirstChild("RunawayInk")
		then
			local ok = spawnMeme()
			nextAt = now + (if ok then rng:NextNumber(EVERY_MIN, EVERY_MAX) else 10)
		end
	end
end)

local spawnFn = Instance.new("BindableFunction")
spawnFn.Name = "Spawn"
spawnFn.OnInvoke = spawnMeme
spawnFn.Parent = script

if RunService:IsStudio() then
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "MemeInk"
	cmd.PrimaryAlias = "/meme"
	cmd.Triggered:Connect(function()
		spawnMeme()
	end)
	cmd.Parent = game:GetService("TextChatService")
end

Players.PlayerRemoving:Connect(function(p)
	local s = active
	if s then
		s.hits[p] = nil
	end
end)
