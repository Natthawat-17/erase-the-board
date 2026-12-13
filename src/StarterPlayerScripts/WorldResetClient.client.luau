-- FRESH START SCENE (made by Claude, 2026-12-01), WORLD places. See TravelServer (Remotes.WorldReset) + Core.Data save v2.
-- The first time you walk into a portal to a NEW world:
--   "ask"  -> a card: what stays behind in this world (cash, tools, drones, upgrades) and what comes with you
--             (gems, Rebirths, pets, classes, cosmetics, Robux items). GO! / NOT YET.
--   "play" -> the animation: the four item tiles shake, burst into ink and vanish one by one, your cash counts down
--             to $0, your held tool fades away, then FRESH START! and a white fade while the server teleports you.
-- Same studded card look as the other windows. Phones: the card is scaled to fit the screen.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local remote = RS:WaitForChild("Remotes"):WaitForChild("WorldReset", 30) :: RemoteEvent?
if not remote then
	return
end
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local player = Players.LocalPlayer

local hex = Color3.fromHex
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local STUD = C.PetIcons.Stud
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local PAL = {
	green = { hex("A8FF00"), hex("2BE000"), hex("129E00") },
	purple = { hex("CC00FF"), hex("8A00F0"), hex("5E00B0") },
	grey = { hex("B8C0CC"), hex("788292"), hex("4C5460") },
	red = { hex("FF5A6A"), hex("D8102F"), hex("8E0018") },
}
local BACK = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function new(cls: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(cls)
	if o:IsA("GuiObject") then
		o.BorderSizePixel = 0
	end
	for k, v in props do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end
local function round(o: Instance, r: number)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end
local function ink(o: Instance, t: number?)
	return new("UIStroke", { Thickness = t or 4, Color = BLACK, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function grad(o: GuiObject, a: Color3, b: Color3)
	o.BackgroundColor3 = WHITE
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(a, b) }, o)
end
local function rect(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number?, z: number?, col: Color3?): Frame
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = z or 2, BackgroundColor3 = col or WHITE }, parent)
	if r then
		round(f, r)
	end
	return f
end
local function studs(parent: GuiObject, tr: number, r: number?, z: number?)
	local s = new("ImageLabel", {
		Name = "Studs", BackgroundTransparency = 1, Image = STUD, ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(48, 48), ImageTransparency = tr, Size = UDim2.fromScale(1, 1), ZIndex = z or parent.ZIndex,
	}, parent)
	if r then
		round(s, r)
	end
end
local function text(parent: Instance, name: string, str: string, cx: number, cy: number, size: number, z: number?, col: Color3?): TextLabel
	local l = new("TextLabel", {
		Name = name, BackgroundTransparency = 1, FontFace = FONT, Text = str, TextSize = size, TextColor3 = col or WHITE,
		ZIndex = z or 5, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(0, math.ceil(size * 1.3)), AutomaticSize = Enum.AutomaticSize.X,
	}, parent)
	new("UIStroke", { Thickness = if size <= 16 then 2.5 else 3.5, Color = BLACK, LineJoinMode = Enum.LineJoinMode.Bevel }, l)
	return l
end
local function art(parent: Instance, name: string, id: string, cx: number, cy: number, size: number, z: number?): ImageLabel
	return new("ImageLabel", {
		Name = name, BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(size, size), ZIndex = z or 5,
	}, parent)
end
local function makeButton(parent: Instance, name: string, x: number, y: number, w: number, h: number, pal: { Color3 }, z: number): TextButton
	local b = new("TextButton", {
		Name = name, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = pal[3], ZIndex = z,
	}, parent)
	round(b, 12)
	ink(b, 4)
	local face = new("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -5), ZIndex = z }, b)
	round(face, 11)
	grad(face, pal[1], pal[2])
	studs(face, 0.58, 11, z)
	local sc = new("UIScale", { Scale = 1 }, b)
	b.MouseEnter:Connect(function()
		TweenService:Create(sc, BACK, { Scale = 1.06 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(sc, QUICK, { Scale = 1 }):Play()
	end)
	return b
end

local gui = new("ScreenGui", {
	Name = "WorldReset", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 90,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
}, player:WaitForChild("PlayerGui"))
local dim = new("TextButton", {
	Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.4, Text = "", AutoButtonColor = false, ZIndex = 1,
}, gui)

local function fitFor(w: number, h: number): number
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local top = GuiService:GetGuiInset().Y
	return math.clamp(math.min((vp.Y - top - 30) / (h + 30), (vp.X - 24) / w), 0.45, 1.25)
end

-- the four things that stay behind --------------------------------------------------------------------------------
type Item = { key: string, label: string, icon: string, col: Color3 }
local ITEMS: { Item } = {
	{ key = "Cash", label = "CASH", icon = C.Icons.CoinStack, col = hex("22C55E") },
	{ key = "Tools", label = "TOOLS", icon = C.Icons.BrushSize, col = hex("FFB000") },
	{ key = "Drones", label = "DRONES", icon = C.Icons.DronePower, col = hex("0A9CF0") },
	{ key = "Upgrades", label = "UPGRADES", icon = C.Icons.StrokeSpeed, col = hex("A800FF") },
}
local function tile(parent: Instance, it: Item, x: number, y: number, z: number): Frame
	local f = rect(parent, "Tile" .. it.key, x, y, 104, 112, 12, z, WHITE)
	ink(f, 3)
	grad(f, it.col:Lerp(WHITE, 0.3), it.col:Lerp(BLACK, 0.2))
	studs(f, 0.72, 12, z)
	art(f, "Icon", it.icon, 52, 46, 64, z + 1)
	text(f, "Label", it.label, 52, 96, 16, z + 2)
	new("UIScale", { Name = "Pop", Scale = 1 }, f)
	return f
end

-- the ask card
local CW, CH = 520, 400
local card = new("Frame", {
	Name = "Card", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53),
	Size = UDim2.fromOffset(CW, CH), ZIndex = 2, Visible = false,
}, gui)
local cardFit = new("UIScale", { Name = "Fit", Scale = 1 }, card)
local sh = rect(card, "Shadow", -2, 10, CW + 4, CH, 16, 2, BLACK)
sh.BackgroundTransparency = 0.55
local body = rect(card, "Body", 0, 0, CW, CH, 14, 3, WHITE)
ink(body, 4)
studs(body, 0.8, 12, 3)
local ribbon = rect(card, "Ribbon", 60, -24, CW - 120, 50, 14, 5)
grad(ribbon, PAL.purple[1], PAL.purple[2])
ink(ribbon, 4)
studs(ribbon, 0.62, 13, 5)
local cardTitle = text(ribbon, "Title", "A FRESH START!", (CW - 120) / 2, 25, 26, 7)
local cardLine = text(card, "Line", "", CW / 2, 50, 17, 7, hex("8A00F0"))
text(card, "Stay", "THESE STAY IN THIS WORLD:", CW / 2, 80, 15, 7, hex("D8102F"))
for i, it in ITEMS do
	tile(card, it, 24 + (i - 1) * 122, 98, 6)
end
text(card, "Keep", "YOU KEEP:", CW / 2, 236, 15, 7, hex("129E00"))
art(card, "Gem", C.Icons.Gem, 40, 266, 28, 7)
local keepL = text(card, "KeepList", "Gems  •  Rebirths  •  Pets  •  Classes  •  Cosmetics  •  Robux items", CW / 2 + 16, 266, 14, 7, hex("2A2A3A"))
keepL:FindFirstChildOfClass("UIStroke"):Destroy()
local goB = makeButton(card, "Go", 60, 306, 250, 64, PAL.green, 8)
text(goB, "Label", "GO!", 125, 29, 30, 10)
local noB = makeButton(card, "No", 326, 314, 134, 52, PAL.grey, 8)
text(noB, "Label", "NOT YET", 67, 23, 18, 10)

local pending: number? = nil
local function closeCard()
	card.Visible = false
	gui.Enabled = false
	pending = nil
end
goB.Activated:Connect(function()
	if pending then
		pcall(Sounds.play, "Click")
		remote:FireServer("go", pending)
	end
end)
noB.Activated:Connect(function()
	pcall(Sounds.play, "Click")
	closeCard()
end)
dim.Activated:Connect(function()
	if card.Visible then
		closeCard()
	end
end)

-- the scene --------------------------------------------------------------------------------------------------------
local stage = new("Frame", {
	Name = "Stage", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(560, 300), ZIndex = 20, Visible = false,
}, gui)
local stageFit = new("UIScale", { Name = "Fit", Scale = 1 }, stage)
local white = new("Frame", { Name = "White", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, ZIndex = 60 }, gui)

local function splat(parent: Instance, cx: number, cy: number, z: number)
	for _ = 1, 9 do
		local s = math.random(18, 46)
		local f = rect(parent, "Ink", cx + math.random(-30, 30) - s / 2, cy + math.random(-30, 30) - s / 2, s, s, 999, z,
			if math.random() < 0.5 then hex("2A1450") else hex("6A2ABF"))
		local sc = new("UIScale", { Scale = 0.2 }, f)
		local dir = Vector2.new(math.random() - 0.5, math.random() - 0.5).Unit * math.random(60, 140)
		TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		TweenService:Create(f, TweenInfo.new(0.9, Enum.EasingStyle.Quad), {
			Position = f.Position + UDim2.fromOffset(dir.X, dir.Y), BackgroundTransparency = 1,
		}):Play()
		task.delay(1, function()
			f:Destroy()
		end)
	end
end

local function fadeTool()
	local ch = player.Character
	local tool = ch and ch:FindFirstChildOfClass("Tool")
	if not tool then
		return
	end
	for _, p in tool:GetDescendants() do
		if p:IsA("BasePart") then
			TweenService:Create(p, TweenInfo.new(0.8), { LocalTransparencyModifier = 1 }):Play()
		end
	end
end

local function play(target: number)
	card.Visible = false
	gui.Enabled = true
	stageFit.Scale = fitFor(560, 300)
	stage.Visible = true
	for _, c in stage:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local top = text(stage, "Top", "LEAVING " .. (C.WorldNames[C.World] or "THIS WORLD") .. "...", 280, 20, 22, 22, hex("FFE600"))
	local tiles = {}
	for i, it in ITEMS do
		local f = tile(stage, it, 28 + (i - 1) * 128, 70, 22)
		local pop = f:FindFirstChild("Pop") :: UIScale
		pop.Scale = 0
		TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		tiles[i] = f
		task.wait(0.08)
	end
	-- the cash tile counts down to $0
	local cashL = tiles[1]:FindFirstChild("Label") :: TextLabel
	local cents = player:GetAttribute("Cents") or 0
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 1.2 do
			local k = (os.clock() - t0) / 1.2
			cashL.Text = C.money(math.floor(cents * (1 - k)))
			task.wait()
		end
		cashL.Text = C.money(0)
	end)
	task.wait(0.6)
	fadeTool()
	-- one by one: shake, burst into ink, vanish
	for i, f in tiles do
		local base = f.Position
		for k = 1, 6 do
			f.Position = base + UDim2.fromOffset(math.random(-5, 5), math.random(-3, 3))
			f.Rotation = math.random(-6, 6)
			task.wait(0.035)
		end
		f.Position = base
		splat(stage, base.X.Offset + 52, base.Y.Offset + 56, 30)
		pcall(Sounds.play, "InkSplash")
		local pop = f:FindFirstChild("Pop") :: UIScale
		TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
		TweenService:Create(f, TweenInfo.new(0.35), { Rotation = if i % 2 == 0 then 25 else -25 }):Play()
		task.wait(0.32)
	end
	top.Text = ""
	local big = text(stage, "Fresh", "FRESH START!", 280, 140, 52, 40, hex("FFE600"))
	local bigScale = new("UIScale", { Scale = 0.2 }, big)
	TweenService:Create(bigScale, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	text(stage, "To", "Off to " .. (C.WorldNames[target] or ("WORLD " .. target)) .. "!", 280, 200, 22, 40, WHITE)
	task.wait(1.1)
	TweenService:Create(white, TweenInfo.new(0.7), { BackgroundTransparency = 0 }):Play()
	task.wait(2.5)
	-- in Studio (no teleport) or if the teleport fails: come back
	TweenService:Create(white, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	stage.Visible = false
	task.wait(0.6)
	gui.Enabled = false
end

remote.OnClientEvent:Connect(function(kind: string, target: any)
	if typeof(target) ~= "number" then
		return
	end
	if kind == "ask" then
		pending = target
		cardTitle.Text = "A FRESH START!"
		cardLine.Text = (C.WorldNames[target] or ("WORLD " .. target)) .. " starts from zero"
		cardFit.Scale = fitFor(CW, CH + 30)
		gui.Enabled = true
		card.Visible = true
		local pop = card:FindFirstChild("Pop") or new("UIScale", { Name = "Pop" }, card)
		pop.Scale = 0.6
		TweenService:Create(pop, BACK, { Scale = 1 }):Play()
	elseif kind == "play" then
		pending = nil
		task.spawn(play, target)
	end
end)
