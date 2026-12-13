-- RUNAWAY INK (agy, 2026-12-09; reviewed by Claude)
-- Every ~2.5-3.5 minutes a group of 3 runaway ink blobs appears on the zone 1 board near a player who is erasing.
-- They wander the bottom band and dash away whenever rubbed. 3 rubs catch a blob for cash; catching all 3 awards
-- bonus gems and quest progress to everyone who caught at least one. Uncaught blobs escape after LIFETIME seconds.
-- Never during a boss fight or while Gold Ink / Ink Bomb is active. Uses BoardServer.Rubbed.
-- Studio: /runaway in the chat spawns a group now.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local ZONE_ID = 1
local FIRST_DELAY = 150 -- seconds after a player first stands at the board
local EVERY_MIN, EVERY_MAX = 160, 220 -- seconds between spawns
local LIFETIME = 35
local BLOB_COUNT = 3
local BLOB_RADIUS = 1.2 -- diameter 2.4 studs
local HIT_RADIUS = BLOB_RADIUS + 1.2
local HITS = 3 -- rubs to catch one blob

local BAND_Y_MIN, BAND_Y_MAX = 5, 13
local WANDER_X_RANGE = 35
local NORMAL_SPEED = 5 -- studs/s
local DASH_SPEED = 16 -- studs/s
local STUN_TIME = 0.25
local DASH_TIME = 0.8
local BOB_AMP = 0.15

local BODY_COLOR = Color3.fromRGB(30, 30, 45)
local PURPLE = Color3.fromRGB(190, 120, 255)
local WHITE = Color3.fromRGB(255, 255, 255)
local PUPIL_COLOR = Color3.fromRGB(15, 15, 20)
local STROKE_COLOR = Color3.fromRGB(55, 20, 85)

local rubbed = script.Parent:WaitForChild("BoardServer"):WaitForChild("Rubbed") :: BindableEvent
local rng = Random.new()

type PartEntry = { part: BasePart, offset: CFrame, isPupil: boolean? }
type Blob = {
	model: Model,
	body: BasePart,
	parts: { PartEntry },
	x: number,
	y: number,
	pos: Vector3,
	targetX: number,
	targetY: number,
	retargetAt: number,
	stunUntil: number,
	dashUntil: number,
	dashDir: Vector2,
	moveDir: Vector2,
	phase: number,
	hits: { [Player]: number },
	total: number,
	caught: boolean,
}
type EventState = {
	folder: Folder,
	tagAnchor: BasePart,
	tagGui: BillboardGui,
	blobs: { Blob },
	catchers: { [Player]: boolean },
	look: Vector3,
	boardPosZ: number,
	faceOffset: number,
	xMin: number,
	xMax: number,
	yMin: number,
	yMax: number,
	done: boolean,
}

local active: EventState? = nil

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
	e.Lifetime = NumberRange.new(0.4, 0.85)
	e.Speed = NumberRange.new(4, 12)
	e.SpreadAngle = Vector2.new(90, 90)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	e.Color = ColorSequence.new(color or PURPLE)
	e.Parent = parent
	return e
end

local function drips(parent: Instance): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Rate = 5
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.SpreadAngle = Vector2.new(30, 30)
	e.Acceleration = Vector3.new(0, -14, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
	e.Color = ColorSequence.new(BODY_COLOR)
	e.Parent = parent
	return e
end

local function nearbyPlayers(b: BasePart): { { player: Player, pos: Vector3 } }
	local near = {}
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local rel = b.CFrame:PointToObjectSpace(root.Position)
			if rel.Z < 0 and rel.Z > -45 and math.abs(rel.X) < b.Size.X / 2 + 10 then
				table.insert(near, { player = p, pos = root.Position })
			end
		end
	end
	return near
end

-- a spot in the bottom band, near someone standing at the board
local function pickSpot(b: BasePart): Vector3?
	local near = nearbyPlayers(b)
	if #near == 0 then
		return nil
	end
	local look = b.CFrame.LookVector
	local half = b.Size.X / 2 - BLOB_RADIUS - 2
	local at = near[rng:NextInteger(1, #near)].pos
	local centre = b.Position
	local x = math.clamp(at.X + rng:NextNumber(-16, 16), centre.X - half, centre.X + half)
	local bottom = b.Position.Y - b.Size.Y / 2
	local y = bottom + rng:NextNumber(6, 11)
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
	t.TextColor3 = PURPLE
	t.Parent = bb
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = STROKE_COLOR
	s.Parent = t
	TweenService:Create(a, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = at + Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.9), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.9), { Transparency = 1 }):Play()
	task.delay(1.6, function()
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

local function shrinkBlob(blob: Blob, caught: boolean)
	if caught then
		local burst = sparkles(blob.body, 0, PURPLE)
		burst.Speed = NumberRange.new(8, 18)
		burst.SpreadAngle = Vector2.new(90, 90)
		burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
		burst:Emit(35)
	end
	local dur = if caught then 0.35 else 0.8
	for _, d in blob.model:GetDescendants() do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 1,
				Size = d.Size * 0.2,
			}):Play()
		elseif d:IsA("ParticleEmitter") and d.Rate > 0 then
			d.Enabled = false
		end
	end
end

local function finishEvent(ev: EventState, allCaught: boolean)
	if ev.done then
		return
	end
	ev.done = true
	if active == ev then
		active = nil
	end
	ev.tagGui.Enabled = false
	if not allCaught then
		for _, blob in ev.blobs do
			if not blob.caught then
				shrinkBlob(blob, false)
			end
		end
		local b = board()
		if b then
			for _, entry in nearbyPlayers(b) do
				if entry.player.Parent then
					Data.notify(entry.player, "They got away!", "warn")
				end
			end
		end
	end
	task.delay(1.6, function()
		ev.folder:Destroy()
	end)
end

local function buildBlob(folder: Folder, index: number, pos: Vector3, look: Vector3, xMin: number, xMax: number, yMin: number, yMax: number): Blob
	local face = CFrame.lookAt(pos, pos + look) * CFrame.Angles(0, math.rad(90), 0)
	local model = Instance.new("Model")
	model.Name = "Blob" .. index
	local parts: { PartEntry } = {}

	local function addPart(name: string, offset: CFrame, d: number, color: Color3, tr: number?, neon: boolean?, isPupil: boolean?): BasePart
		local p = disc(model, name, face * offset, d, color, tr, neon)
		table.insert(parts, { part = p, offset = offset, isPupil = isPupil })
		return p
	end

	local body = addPart("Body", CFrame.new(0, 0, 0), BLOB_RADIUS * 2, BODY_COLOR)
	addPart("Glow", CFrame.new(-0.03, 0, 0), 4, PURPLE, 0.8, true)

	-- 4 small leg discs under the body
	local legOffsets = {
		CFrame.new(-0.01, -1.15, -0.66),
		CFrame.new(-0.01, -1.2, -0.22),
		CFrame.new(-0.01, -1.2, 0.22),
		CFrame.new(-0.01, -1.15, 0.66),
	}
	for i, off in legOffsets do
		addPart("Leg" .. i, off, 0.6, BODY_COLOR)
	end

	-- 2 white eyes + 2 black pupils
	addPart("EyeL", CFrame.new(0.02, 0.25, -0.42), 0.7, WHITE)
	addPart("EyeR", CFrame.new(0.02, 0.25, 0.42), 0.7, WHITE)
	addPart("PupilL", CFrame.new(0.04, 0.25, -0.42), 0.35, PUPIL_COLOR, 0, false, true)
	addPart("PupilR", CFrame.new(0.04, 0.25, 0.42), 0.35, PUPIL_COLOR, 0, false, true)

	drips(body)
	model.PrimaryPart = body
	model.Parent = folder

	local now = os.clock()
	return {
		model = model,
		body = body,
		parts = parts,
		x = pos.X,
		y = pos.Y,
		pos = pos,
		targetX = rng:NextNumber(xMin, xMax),
		targetY = rng:NextNumber(yMin, yMax),
		retargetAt = now + rng:NextNumber(2, 3),
		stunUntil = 0,
		dashUntil = 0,
		dashDir = Vector2.new(1, 0),
		moveDir = Vector2.new(1, 0),
		phase = rng:NextNumber(0, math.pi * 2),
		hits = {},
		total = 0,
		caught = false,
	}
end

local function spawnRunaway(): (boolean, string)
	if active then
		return false, "Runaway ink is already out"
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
	local half = b.Size.X / 2 - BLOB_RADIUS - 2
	local bottom = b.Position.Y - b.Size.Y / 2
	local xMin = math.max(b.Position.X - half, at.X - WANDER_X_RANGE)
	local xMax = math.min(b.Position.X + half, at.X + WANDER_X_RANGE)
	local yMin = bottom + BAND_Y_MIN
	local yMax = bottom + BAND_Y_MAX
	local faceOffset = b.Size.Z / 2 + 0.12

	local folder = Instance.new("Folder")
	folder.Name = "RunawayInk"

	local blobs: { Blob } = {}
	for i = 1, BLOB_COUNT do
		local spread = (i - 2) * 5 + rng:NextNumber(-2, 2)
		local bx = math.clamp(at.X + spread, xMin, xMax)
		local by = math.clamp(bottom + rng:NextNumber(6, 11), yMin, yMax)
		local bpos = Vector3.new(bx, by, b.Position.Z) + look * faceOffset
		table.insert(blobs, buildBlob(folder, i, bpos, look, xMin, xMax, yMin, yMax))
	end

	-- one group tag on its own invisible anchor following the first living blob
	local anchor = Instance.new("Part")
	anchor.Name = "TagAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = blobs[1].pos + look * 3.5 + Vector3.new(0, 3, 0)
	anchor.Parent = folder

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
	t.Text = "CATCH THE RUNAWAY INK!"
	t.TextColor3 = PURPLE
	t.Parent = bb

	local st = Instance.new("UIStroke")
	st.Thickness = 2.5
	st.Color = STROKE_COLOR
	st.Parent = t

	folder.Parent = workspace

	local ev: EventState = {
		folder = folder,
		tagAnchor = anchor,
		tagGui = bb,
		blobs = blobs,
		catchers = {},
		look = look,
		boardPosZ = b.Position.Z,
		faceOffset = faceOffset,
		xMin = xMin,
		xMax = xMax,
		yMin = yMin,
		yMax = yMax,
		done = false,
	}
	active = ev
	Data.notifyAll("RUNAWAY INK is escaping on the board! Catch all 3!", "warn")
	task.delay(LIFETIME, function()
		finishEvent(ev, false)
	end)
	return true, "Runaway ink spawned"
end

-- movement loop (updates CFrames every other Heartbeat)
local tickToggle = false
local accumDt = 0
RunService.Heartbeat:Connect(function(dt: number)
	local ev = active
	if not ev or ev.done then
		return
	end
	accumDt += dt
	tickToggle = not tickToggle
	if not tickToggle then
		return
	end
	local stepDt = math.min(accumDt, 0.1)
	accumDt = 0

	local now = os.clock()
	local firstAlive: Blob? = nil

	for _, blob in ev.blobs do
		if blob.caught then
			continue
		end
		if not firstAlive then
			firstAlive = blob
		end

		if now < blob.stunUntil then
			-- stunned briefly before dashing
		elseif now < blob.dashUntil then
			local nx = blob.x + blob.dashDir.X * DASH_SPEED * stepDt
			local ny = blob.y + blob.dashDir.Y * DASH_SPEED * stepDt
			local dx, dy = blob.dashDir.X, blob.dashDir.Y
			if nx < ev.xMin then
				nx = ev.xMin
				dx = math.abs(dx)
			elseif nx > ev.xMax then
				nx = ev.xMax
				dx = -math.abs(dx)
			end
			if ny < ev.yMin then
				ny = ev.yMin
				dy = math.abs(dy)
			elseif ny > ev.yMax then
				ny = ev.yMax
				dy = -math.abs(dy)
			end
			blob.x = nx
			blob.y = ny
			blob.dashDir = Vector2.new(dx, dy)
			blob.moveDir = blob.dashDir
		else
			local toTarget = Vector2.new(blob.targetX - blob.x, blob.targetY - blob.y)
			local dist = toTarget.Magnitude
			if dist <= 1 or now >= blob.retargetAt then
				blob.targetX = rng:NextNumber(ev.xMin, ev.xMax)
				blob.targetY = rng:NextNumber(ev.yMin, ev.yMax)
				blob.retargetAt = now + rng:NextNumber(2, 3)
				toTarget = Vector2.new(blob.targetX - blob.x, blob.targetY - blob.y)
				dist = toTarget.Magnitude
			end
			if dist > 0.001 then
				local dir = toTarget / dist
				local move = math.min(dist, NORMAL_SPEED * stepDt)
				blob.x = math.clamp(blob.x + dir.X * move, ev.xMin, ev.xMax)
				blob.y = math.clamp(blob.y + dir.Y * move, ev.yMin, ev.yMax)
				blob.moveDir = dir
			end
		end

		local bobY = math.sin(now * 6 + blob.phase) * BOB_AMP
		blob.pos = Vector3.new(blob.x, blob.y + bobY, ev.boardPosZ) + ev.look * ev.faceOffset

		local blobFace = CFrame.lookAt(blob.pos, blob.pos + ev.look) * CFrame.Angles(0, math.rad(90), 0)
		local worldDir = Vector3.new(blob.moveDir.X, blob.moveDir.Y, 0)
		local pz = worldDir:Dot(blobFace.ZVector) * 0.12
		local py = worldDir:Dot(blobFace.UpVector) * 0.12

		for _, entry in blob.parts do
			if entry.isPupil then
				entry.part.CFrame = blobFace * (entry.offset * CFrame.new(0, py, pz))
			else
				entry.part.CFrame = blobFace * entry.offset
			end
		end
	end

	if firstAlive then
		ev.tagAnchor.Position = firstAlive.pos + ev.look * 3.5 + Vector3.new(0, 3, 0)
	end
end)

rubbed.Event:Connect(function(zoneId: number, player: Player, wa: Vector3, wb: Vector3)
	local ev = active
	if zoneId ~= ZONE_ID or not ev or ev.done then
		return
	end
	local rubMid = (wa + wb) * 0.5
	local now = os.clock()

	for _, blob in ev.blobs do
		if ev.done then
			break
		end
		if blob.caught then
			continue
		end
		if segDist(wa, wb, blob.pos) > HIT_RADIUS then
			continue
		end

		blob.hits[player] = (blob.hits[player] or 0) + 1
		blob.total += 1

		if blob.total >= HITS then
			blob.caught = true
			for p, n in blob.hits do
				if p.Parent and n > 0 then
					ev.catchers[p] = true
					local amount = math.max(300, math.floor(Data.stat(p, "Capacity") * 0.6 * (C.Zones[ZONE_ID].value or 1) * Data.sellMultiplier(p)))
					Data.addCents(p, amount)
					Data.notify(p, "RUNAWAY INK! +" .. C.money(amount), "cash")
				end
			end
			popText(blob.pos + Vector3.new(0, 1.5, 0) + ev.look * 3.5, "GOT IT!")
			shrinkBlob(blob, true)

			local allCaught = true
			for _, other in ev.blobs do
				if not other.caught then
					allCaught = false
					break
				end
			end
			if allCaught then
				for p in ev.catchers do
					if p.Parent then
						local gems = math.max(1, math.floor(2 * C.gemMultiplier(p)))
						p:SetAttribute("Gems", (p:GetAttribute("Gems") or 0) + gems)
						Data.notify(p, "ALL RUNAWAY INK CAUGHT! +" .. gems .. " gems", "quest")
						Data.quest(p, "runaway", 1)
					end
				end
				finishEvent(ev, true)
			end
		else
			local away = Vector2.new(blob.x - rubMid.X, blob.y - rubMid.Y)
			if away.Magnitude < 0.01 then
				local ang = rng:NextNumber(0, math.pi * 2)
				away = Vector2.new(math.cos(ang), math.sin(ang))
			else
				away = away.Unit
			end
			blob.stunUntil = now + STUN_TIME
			blob.dashUntil = now + STUN_TIME + DASH_TIME
			blob.dashDir = away
		end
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
			and not workspace:FindFirstChild("MemeInk")
		then
			local ok = spawnRunaway()
			nextAt = now + (if ok then rng:NextNumber(EVERY_MIN, EVERY_MAX) else 10)
		end
	end
end)

local spawnFn = Instance.new("BindableFunction")
spawnFn.Name = "Spawn"
spawnFn.OnInvoke = spawnRunaway
spawnFn.Parent = script

if RunService:IsStudio() then
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "RunawayInk"
	cmd.PrimaryAlias = "/runaway"
	cmd.Triggered:Connect(function()
		spawnRunaway()
	end)
	cmd.Parent = game:GetService("TextChatService")
end

Players.PlayerRemoving:Connect(function(p)
	local ev = active
	if ev then
		ev.catchers[p] = nil
		for _, blob in ev.blobs do
			blob.hits[p] = nil
		end
	end
end)
