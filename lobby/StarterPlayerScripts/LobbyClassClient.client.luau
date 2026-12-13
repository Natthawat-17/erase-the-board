-- LOBBY client: FOLK Stud UI CLASS SUMMON & MY CLASSES (matches LobbyPetGachaClient FOLK Stud visual system!)
--   * White studded sheet (880x620 + 164px right side tabs), 4px black outline, NO title bar (icon, title, Gems & X break out of top border)
--   * Right Side Tabs: Summon (Featured Rainbow Banner with all 6 Class Rarity Cards + SPIN CLASS + interactive 3D Stage & Stats),
--                      My Classes (Owned Backpack + Equip/Unequip + Skill Preview),
--                      Index (All 6 classes with passives, skills, and drop rates)
--   * Dramatic FOLK Stud Class Roulette & 3D Reveal Overlay when spinning!
--   * Preserves full interactive 3D drag-to-rotate / scroll-to-zoom pedestal AND live Skill Preview mock-board VFX!
--   * 100% compatible with LobbyClass.server.luau (Remotes.ClassPick)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local remote = RS:WaitForChild("Remotes"):WaitForChild("ClassPick") :: RemoteEvent
local models = RS:WaitForChild("ClassModels")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- FOLK Stud UI Tokens (exact match to LobbyPetGachaClient) -----------------------------------------------------------
local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local STUD = C.PetIcons.Stud
local RAYS = C.PetIcons.Rays
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local TEXT_STROKE = 3.5
local TEXT_JOIN = Enum.LineJoinMode.Bevel

local ICONS = {
	Dice = "rbxassetid://96183139188885",
	Crown = C.PetIcons.Crown,
	Book = C.PetIcons.Book,
	Diamond = C.PetIcons.Diamond,
	Sword = "rbxassetid://131927650213921",
	Star = "rbxassetid://125773435082495",
}

local PAL = {
	lime = { hex("8CFF00"), hex("12E600"), hex("00A81A") },
	green = { hex("A8FF00"), hex("2BE000"), hex("129E00") },
	purple = { hex("CC00FF"), hex("8A00F0"), hex("5E00B0") },
	pink = { hex("FF2BD6"), hex("A800FF"), hex("6A00B8") },
	red = { hex("FF1F2A"), hex("D8000F"), hex("9E0008") },
	crimson = { hex("FF2A1A"), hex("E00012"), hex("8F0010") },
	blue = { hex("00BFFF"), hex("0062FF"), hex("003BB3") },
	cyan = { hex("2FD0FF"), hex("0A9CF0"), hex("0564AF") },
	gold = { hex("FFE600"), hex("FF8A00"), hex("B85A00") },
	orange = { hex("FFA200"), hex("D96A00"), hex("8F4600") },
	grey = { hex("B8C0CC"), hex("788292"), hex("4C5460") },
}
local RARITY_PAL = {
	Common = PAL.green,
	Uncommon = PAL.cyan,
	Rare = PAL.blue,
	Epic = PAL.purple,
	Legendary = PAL.gold,
	Mythic = PAL.pink,
}
local RARITY_COL = {
	Common = hex("2BE000"),
	Uncommon = hex("00D0FF"),
	Rare = hex("0A6CFF"),
	Epic = hex("CC00FF"),
	Legendary = hex("FFC400"),
	Mythic = hex("FF2BD6"),
}

local W, H, TABW = 880, 620, 164
-- Device layout (2026-11-29), picked once at start (the 3D stage + model cache must persist):
-- PHONE = short screen -> wide, short sheet that fills the height under Roblox's top bar; tablets/PC keep the
-- 880x620 sheet (fitToViewport scales it up to fill a tablet).
local PHONE = false
do
	local cam = workspace.CurrentCamera
	local t0 = os.clock()
	while (not cam or cam.ViewportSize.Y < 100) and os.clock() - t0 < 3 do
		task.wait(0.1)
		cam = workspace.CurrentCamera
	end
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	if vp.Y < 540 or vp.X < 900 then
		PHONE = true
		local top = game:GetService("GuiService"):GetGuiInset().Y
		local s = math.clamp((vp.Y - top - 8) / (392 + 28), 0.4, 1)
		TABW = 132
		H = 392
		W = math.clamp(math.floor((vp.X - 16) / s) - TABW, 760, 1100)
	end
end
local BACK = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Primitives ---------------------------------------------------------------------------------------------------------
local function new(cls: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(cls)
	if o:IsA("GuiObject") then
		o.BorderSizePixel = 0
	end
	for k, v in props do
		(o :: any)[k] = v
	end
	o.Parent = parent
	return o
end
local function round(o: Instance, r: number)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, o)
	return o
end
local function ink(o: Instance, t: number?, col: Color3?): UIStroke
	return new("UIStroke", { Name = "Outline", Thickness = t or 4, Color = col or BLACK, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function grad(o: GuiObject, a: any, b: Color3?, rot: number?): UIGradient
	o.BackgroundColor3 = WHITE
	return new("UIGradient", {
		Rotation = rot or 90,
		Color = if typeof(a) == "ColorSequence" then a else ColorSequence.new(a, b or a),
	}, o)
end
local function rect(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number?, z: number?, col: Color3?): Frame
	local f = new("Frame", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		ZIndex = z or 2, BackgroundColor3 = col or WHITE,
	}, parent)
	if r then
		round(f, r)
	end
	return f
end
local function studs(parent: GuiObject, tileX: number, tileY: number, tr: number, r: number?, z: number?): ImageLabel
	local s = new("ImageLabel", {
		Name = "Studs", BackgroundTransparency = 1, Image = STUD,
		ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(tileX, tileY),
		ImageTransparency = tr, Size = UDim2.fromScale(1, 1), ZIndex = z or parent.ZIndex,
	}, parent)
	if r then
		round(s, r)
	end
	return s
end
local function shadow(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number, z: number): Frame
	local f = rect(parent, name .. "Shadow", x, y + 6, w, h, r, z, BLACK)
	f.BackgroundTransparency = 0.55
	return f
end
local function text(parent: Instance, name: string, str: string, cx: number, cy: number, size: number, z: number?, col: Color3?, align: string?, rot: number?): TextLabel
	local a = if align == "left" then 0 elseif align == "right" then 1 else 0.5
	local l = new("TextLabel", {
		Name = name, BackgroundTransparency = 1, FontFace = FONT, Text = str, TextSize = size,
		TextColor3 = col or WHITE, ZIndex = z or 5, Rotation = rot or 0,
		AnchorPoint = Vector2.new(a, 0.5), Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(0, math.ceil(size * 1.3)), AutomaticSize = Enum.AutomaticSize.X,
	}, parent)
	new("UIStroke", { Name = "UIStroke", Thickness = if size <= 16 then 2.5 else TEXT_STROKE, Color = BLACK, LineJoinMode = TEXT_JOIN }, l)
	if size >= 30 then
		local d = l:Clone()
		d.Name = name .. "Drop"
		d.Position = UDim2.fromOffset(cx, cy + 4)
		d.TextColor3 = BLACK
		d.Parent = parent
		l.Parent = nil
		l.Parent = parent
	end
	return l
end
local function setShadowText(parent: Instance, name: string, str: string)
	local l = parent:FindFirstChild(name) :: TextLabel?
	if l then
		l.Text = str
	end
	local d = parent:FindFirstChild(name .. "Drop") :: TextLabel?
	if d then
		d.Text = str
	end
end
local function art(parent: Instance, name: string, id: string, cx: number, cy: number, size: number, z: number?, tr: number?): ImageLabel
	return new("ImageLabel", {
		Name = name, BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(size, size), ZIndex = z or 5, ImageTransparency = tr or 0,
	}, parent)
end
local function sticker(parent: Instance, name: string, id: string, cx: number, cy: number, size: number, z: number): Frame
	local h = new("Frame", { Name = name, BackgroundTransparency = 1, Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(0, 0), ZIndex = z }, parent)
	for _, d in { { 0, 6, 0.5 }, { -3, 0, 0 }, { 3, 0, 0 }, { 0, -3, 0 }, { 0, 3, 0 } } do
		local img = art(h, "Ink", id, d[1], d[2], size, z, d[3])
		img.ImageColor3 = BLACK
	end
	art(h, "Art", id, 0, 0, size, z)
	return h
end

local spinningRays: { ImageLabel } = {}
local function rays(parent: Instance, cx: number, cy: number, size: number, z: number, col: Color3?, tr: number?): ImageLabel
	local r = art(parent, "Rays", RAYS, cx, cy, size, z, tr or 0.16)
	r.ImageColor3 = col or WHITE
	table.insert(spinningRays, r)
	return r
end
local rainbowStrokes: { UIGradient } = {}

local function makeButton(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number, pal: { Color3 }, z: number?, opts: { [string]: any }?): TextButton
	local o = opts or {}
	local b = new("TextButton", {
		Name = name, Text = "", AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = pal[3], ZIndex = z or 4,
	}, parent)
	round(b, r)
	ink(b, o.stroke or 4)
	local face = new("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -(o.lip or 5)), ZIndex = b.ZIndex }, b)
	round(face, math.max(r - 1, 2))
	grad(face, pal[1], pal[2])
	if not o.plain then
		studs(face, 48, 48, o.studs or 0.58, math.max(r - 1, 2), b.ZIndex)
	end
	local sc = new("UIScale", { Name = "Pop", Scale = 1 }, b)
	b:SetAttribute("Enabled", true)
	b.MouseEnter:Connect(function()
		if b:GetAttribute("Enabled") ~= false then
			TweenService:Create(sc, BACK, { Scale = 1.06 }):Play()
		end
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(sc, QUICK, { Scale = 1 }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		if b:GetAttribute("Enabled") ~= false then
			TweenService:Create(sc, QUICK, { Scale = 0.92 }):Play()
		end
	end)
	b.MouseButton1Up:Connect(function()
		TweenService:Create(sc, BACK, { Scale = 1 }):Play()
	end)
	return b
end
local function setBtnPal(b: TextButton, pal: { Color3 })
	b.BackgroundColor3 = pal[3]
	local face = b:FindFirstChild("Face")
	local g = face and face:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = ColorSequence.new(pal[1], pal[2])
	end
end
local function onClick(b: TextButton, fn: () -> ())
	b.Activated:Connect(function()
		if b:GetAttribute("Enabled") ~= false then
			Sounds.play("Click")
			fn()
		end
	end)
end

-- 3D Class Model Helpers ---------------------------------------------------------------------------------------------
local PREVIEW_HEIGHT = 7.0
local function fitModel(m: Model, height: number, base: Vector3)
	local _, size = m:GetBoundingBox()
	if size.Y > 0 then
		m:ScaleTo(m:GetScale() * height / size.Y)
	end
	local cf, size2 = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + (base - Vector3.new(cf.Position.X, cf.Position.Y - size2.Y / 2, cf.Position.Z)))
end
local function makeClassModel(id: string, height: number, base: Vector3): Model?
	local src = models:FindFirstChild(id)
	if not src then
		return nil
	end
	local m = src:Clone() :: Model
	fitModel(m, height, base)
	return m
end
local function buildPortrait(parent: GuiObject, id: string, x: number, y: number, w: number, h: number, z: number): ViewportFrame
	local vp = new("ViewportFrame", {
		Name = "Portrait", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		Ambient = Color3.fromRGB(205, 212, 222), LightColor = Color3.fromRGB(255, 252, 246),
		LightDirection = Vector3.new(-0.35, -0.65, 0.85), ZIndex = z,
	}, parent)
	local cam = new("Camera", { FieldOfView = 30 }, vp)
	vp.CurrentCamera = cam
	local m = makeClassModel(id, 6, Vector3.zero)
	if m then
		m.Parent = vp
		cam.CFrame = CFrame.lookAt(Vector3.new(1.2, 4.55, -6.2), Vector3.new(0, 4.05, 0))
	end
	return vp
end

-- Root ScreenGui & FOLK Stud Shell -----------------------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "ClassUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 36,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
}, playerGui)

local dim = new("TextButton", {
	Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.42,
	Text = "", AutoButtonColor = false, ZIndex = 0,
}, gui)

local root = new("Frame", {
	Name = "Root", BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.525),
	Size = UDim2.fromOffset(W + TABW, H), ZIndex = 1,
}, gui)
local fitScale = new("UIScale", { Name = "Fit", Scale = 1 }, root)
local stageWrap = new("Frame", {
	Name = "Stage", BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1), ZIndex = 1,
}, root)
local stagePop = new("UIScale", { Name = "Pop", Scale = 1 }, stageWrap)

-- White Studded Sheet
shadow(stageWrap, "Window", -2, 4, W + 4, H + 4, 16, 1)
local win = rect(stageWrap, "Window", 0, 0, W, H, 14, 1, WHITE)
ink(win, 4)
studs(win, 50, 46, 0.80, 12, 1)

-- Breaking-out Top Header (Dice Icon + "Class Shop" + Gems Pill + Red X)
sticker(stageWrap, "Icon", ICONS.Dice, 24, -4, 86, 12)
text(stageWrap, "Title", "Class Shop", 76, -3, 50, 12, WHITE, "left")

local gemPill = rect(stageWrap, "GemPill", W - 266, -22, 206, 44, 14, 11)
grad(gemPill, PAL.cyan[1], PAL.cyan[2])
ink(gemPill, 4)
studs(gemPill, 48, 48, 0.65, 13, 11)
sticker(gemPill, "GemIcon", ICONS.Diamond, 26, 20, 42, 13)
local gemsLabel = text(gemPill, "Gems", "0", 118, 21, 26, 13, WHITE, "center")

local closeB = makeButton(stageWrap, "Close", W - 42, -26, 66, 70, 12, PAL.red, 12, { plain = true })
text(closeB, "X", "X", 33, 32, 54, 13)

-- Right-Side Colorful Studded Tabs (matching Pet Shop!)
local tabDefs = {
	{ id = "SUMMON", label = "Summon", pal = PAL.lime, icon = ICONS.Dice },
	{ id = "MY", label = "Classes", pal = PAL.purple, icon = ICONS.Crown },
	{ id = "INDEX", label = "Index", pal = PAL.orange, icon = ICONS.Book },
}
local sideTabs: { [string]: TextButton } = {}
local TAB = if PHONE then { x = W + 10, w = 120, h = 72, step = 84, art = 50, artY = 30, lbl = 22 }
	else { x = W + 14, w = 148, h = 76, step = 90, art = 58, artY = 34, lbl = 24 }
for i, td in tabDefs do
	local ty = 22 + (i - 1) * TAB.step
	shadow(stageWrap, "Tab_" .. td.id, TAB.x, ty, TAB.w, TAB.h, 16, 1)
	local b = makeButton(stageWrap, "Tab_" .. td.id, TAB.x, ty, TAB.w, TAB.h, 16, td.pal, 3, { lip = 6 })
	sticker(b, "TabArt", td.icon, TAB.w / 2, TAB.artY, TAB.art, 5)
	text(b, "Label", td.label, TAB.w / 2, TAB.h - 34, TAB.lbl, 7, WHITE)
	sideTabs[td.id] = b
end

-- Two Primary Content Views inside Sheet: Main (Summon & My Classes share 3D Pedestal + Stats!) & Index View
local cw = W - 32
local mainView = new("Frame", { Name = "MainView", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 32), Size = UDim2.fromOffset(cw, H - 44), ZIndex = 2 }, win)
local idxScroll = new("ScrollingFrame", {
	Name = "IndexScroll", BackgroundTransparency = 1, Visible = false,
	Position = UDim2.fromOffset(16, 36), Size = UDim2.fromOffset(cw, H - 52),
	ScrollBarThickness = 6, ScrollBarImageColor3 = hex("9A9A9A"), BottomImage = "", TopImage = "",
	ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(), ZIndex = 2,
}, win)
local idxContent = new("Frame", { Name = "Content", BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(cw - 12, 10), ZIndex = 2 }, idxScroll)

-- ====================================================================================================================
-- TOP RAINBOW-BORDERED HERO BANNER: ALL 6 CLASSES ODDS & SELECTION STRIP (exact Pet Shop Featured look!)
-- ====================================================================================================================
local bannerH = if PHONE then 124 else 210
local banner = rect(mainView, "ClassBanner", 0, 0, cw, bannerH, 16, 2)
grad(banner, hex("7800BA"), hex("B8007A"), 25)
studs(banner, 50, 50, 0.72, 16, 2)
local bStroke = ink(banner, 5, WHITE)
local bRain = new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, hex("00E5FF")),
		ColorSequenceKeypoint.new(0.35, hex("FF2BD6")),
		ColorSequenceKeypoint.new(0.7, hex("FFE600")),
		ColorSequenceKeypoint.new(1, hex("00E5FF")),
	}),
}, bStroke)
table.insert(rainbowStrokes, bRain)

local ownedBadgeLbl: TextLabel
if not PHONE then -- phones: no title row (the header already says Class Shop); the OWNED badge moves to the stats column
	text(banner, "Tag", "SUMMON!", 58, 22, 20, 5, hex("FFE600"), "center", -10)
	text(banner, "Title", "CLASS SUMMON", cw / 2 - 20, 24, 34, 5, hex("FFE600"))
	local ownedBadge = rect(banner, "OwnedBadge", cw - 156, 8, 144, 34, 12, 4, PAL.red[3])
	ink(ownedBadge, 3)
	local obFace = rect(ownedBadge, "Face", 0, 0, 144, 30, 11, 4)
	grad(obFace, PAL.red[1], PAL.red[2])
	ownedBadgeLbl = text(ownedBadge, "Txt", "0 / 6 OWNED", 72, 15, 16, 5, WHITE)
end

-- 6 Studded Rarity Class Cards across the Hero Banner!
type BannerCard = { btn: TextButton, status: TextLabel, outline: UIStroke }
local bannerCards: { [string]: BannerCard } = {}
local CARD = if PHONE
	then { gap = 8, y = 9, h = 106, px = 10, py = 8, ph = 56, raysY = 36, raysS = 110, pct = 17, nameY = 74, nameMax = 17, nameMin = 10, stY = 93, st = 14 }
	else { gap = 10, y = 48, h = 146, px = 14, py = 14, ph = 86, raysY = 62, raysS = 130, pct = 18, nameY = 108, nameMax = 14, nameMin = 9, stY = 128, st = 12 }
local cardGap = CARD.gap
local cardW = if PHONE then math.floor((cw - 16 - (#C.Classes - 1) * cardGap) / #C.Classes) else 128
local startX = math.floor((cw - (#C.Classes * cardW + (#C.Classes - 1) * cardGap)) / 2)
local selectClass: (string) -> ()

for i, c in C.Classes do
	local pal = RARITY_PAL[c.rarity] or PAL.blue
	local cx = startX + (i - 1) * (cardW + cardGap)
	shadow(banner, "CS_" .. c.id, cx, CARD.y, cardW, CARD.h, 14, 3)
	local btn = makeButton(banner, "ClassCard_" .. c.id, cx, CARD.y, cardW, CARD.h, 14, pal, 4, { lip = 5, stroke = 3.5 })
	if c.rarity == "Epic" or c.rarity == "Legendary" or c.rarity == "Mythic" then
		rays(btn, cardW / 2, CARD.raysY, CARD.raysS, 4, WHITE, 0.28)
	end
	buildPortrait(btn, c.id, CARD.px, CARD.py, cardW - 2 * CARD.px, CARD.ph, 5)
	text(btn, "Pct", c.chance .. "%", cardW - 4, 11, CARD.pct, 7, WHITE, "right")
	local nm = new("TextLabel", {
		Name = "Nm", BackgroundTransparency = 1, FontFace = FONT, Text = c.name:upper(), TextSize = 13,
		TextColor3 = WHITE, TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cardW / 2, CARD.nameY), Size = UDim2.fromOffset(cardW - 10, 20), ZIndex = 6,
	}, btn)
	new("UIStroke", { Thickness = 2.2, Color = BLACK, LineJoinMode = TEXT_JOIN }, nm)
	new("UITextSizeConstraint", { MaxTextSize = CARD.nameMax, MinTextSize = CARD.nameMin }, nm)

	local stLbl = text(btn, "St", "LOCKED", cardW / 2, CARD.stY, CARD.st, 6, hex("FFE600"))
	local ol = btn:FindFirstChild("Outline") :: UIStroke
	bannerCards[c.id] = { btn = btn, status = stLbl, outline = ol }
	onClick(btn, function()
		selectClass(c.id)
	end)
end

-- ====================================================================================================================
-- LOWER SPLIT: LEFT = INTERACTIVE 3D PEDESTAL STAGE + ACTION BUTTONS | RIGHT = STUDDED CLASS DETAILS & BASE STATS
-- ====================================================================================================================
local lowY = bannerH + (if PHONE then 10 else 12)
local lowH = H - 44 - lowY -- ~354px (phone ~214px)

-- LEFT: 3D Showcase Pedestal + Spin / Equip / Preview Skill Buttons
local stageW = if PHONE then 290 else 398
local BTN_H = if PHONE then 60 else 64
local stageH = lowH - BTN_H - 8
shadow(mainView, "StageCard", 0, lowY, stageW, stageH, 16, 2)
local stageCard = rect(mainView, "StageCard", 0, lowY, stageW, stageH, 16, 3, PAL.cyan[3])
ink(stageCard, 4)
local stageFace = rect(stageCard, "Face", 0, 0, stageW, stageH - 6, 15, 3)
local stageGrad = grad(stageFace, PAL.cyan[1], PAL.blue[2])
studs(stageFace, 48, 48, 0.72, 15, 3)
rays(stageCard, stageW / 2, (stageH - 6) / 2, if PHONE then 220 else 290, 4, WHITE, 0.22)

local stageVp = new("ViewportFrame", {
	Name = "ClassStageVP", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
	Ambient = Color3.fromRGB(190, 202, 210), LightColor = WHITE,
	LightDirection = Vector3.new(-0.4, -0.7, 0.8), ZIndex = 5,
}, stageCard)
local world = new("WorldModel", {}, stageVp)
local stageCam = new("Camera", { FieldOfView = 34 }, stageVp)
stageVp.CurrentCamera = stageCam

local function disc(d: number, h: number, y: number, color: Color3, material: Enum.Material?, tr: number?): Part
	return new("Part", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, d, d),
		CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color, Material = material or Enum.Material.SmoothPlastic, Transparency = tr or 0, Anchored = true,
	}, world)
end
disc(10, 1.2, -1.6, hex("3B4658"))
disc(9.4, 0.5, -0.8, hex("FF9820"))
disc(8.6, 0.7, -0.35, hex("EBF0F5"))
local pedGlow = disc(6.4, 0.08, 0.02, hex("30E4FF"), Enum.Material.Neon)
local holo = disc(7.4, 0.06, 9.2, hex("30E4FF"), Enum.Material.Neon, 0.45)

-- Preview Skill button tucked cleanly bottom-right inside Stage + Drag hint
local previewBtn = if PHONE -- phones: top-right corner, so it does not cover the model
	then makeButton(stageCard, "PreviewSkill", stageW - 124, 8, 116, 34, 12, PAL.gold, 7, { stroke = 3, lip = 4 })
	else makeButton(stageCard, "PreviewSkill", stageW - 142, stageH - 50, 132, 38, 12, PAL.gold, 7, { stroke = 3, lip = 4 })
text(previewBtn, "Label", "▶ SKILL FX", if PHONE then 58 else 66, if PHONE then 15 else 17, if PHONE then 16 else 15, 8, WHITE)
if not PHONE then -- phones: no room under the model, and touch players drag anyway
	text(stageCard, "DragHint", "Drag to rotate", 12, stageH - 30, 13, 7, WHITE, "left")
end

-- Bottom Action Row under 3D Stage: Primary SPIN CLASS (in Summon) or EQUIP/UNEQUIP (in My Classes)
local btnY = lowY + lowH - BTN_H
-- 2026-11-30: SPIN with gems (left) + a Robux SPIN button (right, Class Spin product) side by side
local CLASS_SPIN = C.Robux and C.Robux.ClassSpin
local robuxW = if CLASS_SPIN then (if PHONE then 108 else 136) else 0
local spinW = stageW - (if CLASS_SPIN then robuxW + 8 else 0)
local spinB = makeButton(mainView, "SpinBtn", 0, btnY, spinW, BTN_H, 14, PAL.lime, 5)
art(spinB, "Gem", ICONS.Diamond, 44, BTN_H / 2 - 2, 38, 6)
local spinLbl = text(spinB, "Label", "SPIN CLASS  15", spinW / 2 + 12, if PHONE then 21 else 24, if PHONE then 22 else 26, 6, WHITE)
local spinSub = text(spinB, "Sub", "PRESS R OR CLICK TO SUMMON", spinW / 2 + 12, if PHONE then 43 else 46, if PHONE then 13 else 12, 6, hex("FFE600"))
local robuxSpinB: TextButton? = nil
if CLASS_SPIN then
	robuxSpinB = makeButton(mainView, "RobuxSpinBtn", spinW + 8, btnY, robuxW, BTN_H, 14, PAL.purple, 5)
	text(robuxSpinB :: any, "Label", utf8.char(0xE002) .. " " .. C.comma(CLASS_SPIN.price), robuxW / 2, if PHONE then 21 else 24, if PHONE then 22 else 26, 6, WHITE)
	text(robuxSpinB :: any, "Sub", "1 SPIN", robuxW / 2, if PHONE then 43 else 46, 13, 6, hex("FFE600"))
end

local equipB = makeButton(mainView, "EquipBtn", 0, btnY, stageW, BTN_H, 14, PAL.lime, 5)
local equipLbl = text(equipB, "Label", "EQUIP CLASS", stageW / 2, BTN_H / 2 - 3, if PHONE then 24 else 28, 6, WHITE)
equipB.Visible = false

-- RIGHT: Studded Class Details & Base Stats Card (phones: details in the middle column, stats in a third column)
local detX: number, detW: number
local detCard: Frame, detGrad: UIGradient, detName: TextLabel, detRarPill: Frame, detRarLbl: TextLabel
local detRole: TextLabel, detStatusPill: Frame, detStatusLbl: TextLabel
local passLbl: TextLabel, actHead: TextLabel, cdLbl: TextLabel, actDescLbl: TextLabel
local statFills: { Frame } = {}
local statNums: { TextLabel } = {}
local statBarW = 0
local statCard: Frame? = nil
local statGrad: UIGradient? = nil
if not PHONE then
	detX = stageW + 14
	detW = cw - detX
	shadow(mainView, "DetailsCard", detX, lowY, detW, lowH, 16, 2)
	detCard = rect(mainView, "DetailsCard", detX, lowY, detW, lowH, 16, 3, PAL.blue[3])
	ink(detCard, 4)
	local detFace = rect(detCard, "Face", 0, 0, detW, lowH - 6, 15, 3)
	detGrad = grad(detFace, PAL.blue[1], PAL.blue[2])
	studs(detFace, 48, 48, 0.75, 15, 3)

	detName = text(detCard, "ClassName", "CLEANER", 16, 26, 28, 5, WHITE, "left")
	detRarPill = rect(detCard, "RarPill", detW - 124, 10, 110, 30, 10, 5, RARITY_COL.Common)
	ink(detRarPill, 3)
	detRarLbl = text(detRarPill, "Txt", "COMMON", 55, 15, 14, 6, WHITE)

	detRole = text(detCard, "Role", "Starter / Speed", 16, 54, 14, 5, hex("FFE600"), "left")
	detStatusPill = rect(detCard, "StatusPill", detW - 124, 44, 110, 24, 8, 5, hex("2BE000"))
	ink(detStatusPill, 2.5)
	detStatusLbl = text(detStatusPill, "Txt", "★ EQUIPPED", 55, 12, 12, 6, WHITE)

	-- Passive & Active Skill boxes
	local passBox = rect(detCard, "PassiveBox", 14, 74, detW - 28, 50, 10, 4, BLACK)
	passBox.BackgroundTransparency = 0.42
	ink(passBox, 2.5)
	text(passBox, "Tag", "★ PASSIVE", 10, 14, 12, 5, hex("FFE600"), "left")
	passLbl = text(passBox, "Txt", "", 10, 34, 14, 5, WHITE, "left")

	local actBox = rect(detCard, "ActiveBox", 14, 130, detW - 28, 56, 10, 4, BLACK)
	actBox.BackgroundTransparency = 0.42
	ink(actBox, 2.5)
	actHead = text(actBox, "Tag", "⚡ ACTIVE", 10, 15, 12, 5, hex("30E4FF"), "left")
	cdLbl = text(actBox, "CD", "30s CD", detW - 38, 15, 12, 5, hex("FFE600"), "right")
	actDescLbl = text(actBox, "Txt", "", 10, 37, 14, 5, WHITE, "left")

	-- Base Stats Card (5 animated FOLK bars)
	local statBox = rect(detCard, "StatBox", 14, 194, detW - 28, 146, 12, 4, BLACK)
	statBox.BackgroundTransparency = 0.42
	ink(statBox, 2.5)
	text(statBox, "Head", "BASE STATS", 10, 14, 13, 5, hex("FFE600"), "left")
	statBarW = detW - 220
	for i, sname in C.StatNames do
		local sy = 36 + (i - 1) * 22
		text(statBox, "S_" .. i, sname, 10, sy, 12, 5, WHITE, "left")
		local barBg = rect(statBox, "Bar_" .. i, 138, sy - 6, detW - 220, 13, 6, 5, hex("1B2030"))
		ink(barBg, 2)
		local fill = rect(barBg, "Fill", 0, 0, 10, 13, 6, 6, WHITE)
		grad(fill, hex("30E4FF"), hex("0088FF"), 0)
		statFills[i] = fill
		statNums[i] = text(statBox, "N_" .. i, "0/10", detW - 38, sy, 12, 5, hex("FFE600"), "right")
	end
else
	detX = stageW + 12
	detW = math.floor((cw - stageW - 24) / 2)
	shadow(mainView, "DetailsCard", detX, lowY, detW, lowH, 16, 2)
	detCard = rect(mainView, "DetailsCard", detX, lowY, detW, lowH, 16, 3, PAL.blue[3])
	ink(detCard, 4)
	local detFace = rect(detCard, "Face", 0, 0, detW, lowH - 6, 15, 3)
	detGrad = grad(detFace, PAL.blue[1], PAL.blue[2])
	studs(detFace, 48, 48, 0.75, 15, 3)

	detName = text(detCard, "ClassName", "CLEANER", 14, 22, 28, 5, WHITE, "left")
	detRarPill = rect(detCard, "RarPill", detW - 118, 8, 106, 28, 10, 5, RARITY_COL.Common)
	ink(detRarPill, 3)
	detRarLbl = text(detRarPill, "Txt", "COMMON", 53, 14, 15, 6, WHITE)
	-- one line that shrinks to fit left of the LOCKED / OWNED pill
	detRole = new("TextLabel", {
		Name = "Role", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 16, TextColor3 = hex("FFE600"),
		TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(14, 42), Size = UDim2.fromOffset(detW - 140, 18), ZIndex = 5,
	}, detCard)
	new("UIStroke", { Thickness = 2.2, Color = BLACK, LineJoinMode = TEXT_JOIN }, detRole)
	new("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 9 }, detRole)
	detStatusPill = rect(detCard, "StatusPill", detW - 118, 40, 106, 24, 8, 5, hex("2BE000"))
	ink(detStatusPill, 2.5)
	detStatusLbl = text(detStatusPill, "Txt", "★ EQUIPPED", 53, 12, 13, 6, WHITE)

	-- wrapped text so long passive / skill lines stay inside their box
	local function wrapLbl(parent: Instance, name: string, x: number, y: number, w: number, h: number, size: number): TextLabel
		local l = new("TextLabel", {
			Name = name, BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = size, TextColor3 = WHITE,
			TextWrapped = true, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 5,
		}, parent)
		new("UIStroke", { Thickness = 2.2, Color = BLACK, LineJoinMode = TEXT_JOIN }, l)
		new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 11 }, l)
		return l
	end
	local boxW = detW - 24
	local passBox = rect(detCard, "PassiveBox", 12, 66, boxW, 62, 10, 4, BLACK)
	passBox.BackgroundTransparency = 0.42
	ink(passBox, 2.5)
	text(passBox, "Tag", "★ PASSIVE", 10, 13, 14, 5, hex("FFE600"), "left")
	passLbl = wrapLbl(passBox, "Txt", 10, 25, boxW - 20, 33, 17)
	local actH = lowH - 6 - 134 - 8
	local actBox = rect(detCard, "ActiveBox", 12, 134, boxW, actH, 10, 4, BLACK)
	actBox.BackgroundTransparency = 0.42
	ink(actBox, 2.5)
	actHead = text(actBox, "Tag", "⚡ ACTIVE", 10, 13, 14, 5, hex("30E4FF"), "left")
	cdLbl = text(actBox, "CD", "30s CD", boxW - 10, 13, 14, 5, hex("FFE600"), "right")
	actDescLbl = wrapLbl(actBox, "Txt", 10, 25, boxW - 20, actH - 30, 17)

	-- third column: OWNED badge + base stats
	local sx = detX + detW + 12
	local sw = cw - sx
	local ob = rect(mainView, "OwnedBadge", sx, lowY, sw, 34, 12, 4, PAL.red[3])
	ink(ob, 3)
	local obFace = rect(ob, "Face", 0, 0, sw, 30, 11, 4)
	grad(obFace, PAL.red[1], PAL.red[2])
	ownedBadgeLbl = text(ob, "Txt", "0 / 6 OWNED", sw / 2, 15, 18, 5, WHITE)
	local sy0 = lowY + 42
	local sh = lowH - 42
	shadow(mainView, "StatsCard", sx, sy0, sw, sh, 16, 2)
	local sc = rect(mainView, "StatsCard", sx, sy0, sw, sh, 16, 3, PAL.blue[3])
	statCard = sc
	ink(sc, 4)
	local sFace = rect(sc, "Face", 0, 0, sw, sh - 6, 15, 3)
	statGrad = grad(sFace, PAL.blue[1], PAL.blue[2])
	studs(sFace, 48, 48, 0.75, 15, 3)
	local statBox = rect(sc, "StatBox", 8, 8, sw - 16, sh - 22, 12, 4, BLACK)
	statBox.BackgroundTransparency = 0.42
	ink(statBox, 2.5)
	text(statBox, "Head", "BASE STATS", 10, 14, 15, 5, hex("FFE600"), "left")
	local rowStep = math.floor((sh - 22 - 30) / #C.StatNames)
	statBarW = sw - 16 - 112 - 54
	for i, sname in C.StatNames do
		local yy = 30 + (i - 1) * rowStep + rowStep / 2
		text(statBox, "S_" .. i, sname, 10, yy, 13, 5, WHITE, "left")
		local barBg = rect(statBox, "Bar_" .. i, 112, yy - 7, statBarW, 13, 6, 5, hex("1B2030"))
		ink(barBg, 2)
		local fill = rect(barBg, "Fill", 0, 0, 10, 13, 6, 6, WHITE)
		grad(fill, hex("30E4FF"), hex("0088FF"), 0)
		statFills[i] = fill
		statNums[i] = text(statBox, "N_" .. i, "0/10", sw - 16 - 8, yy, 14, 5, hex("FFE600"), "right")
	end
end

-- ====================================================================================================================
-- DRAMATIC FOLK STUD CLASS SPIN ROULETTE & REVEAL OVERLAY (matching Pet Shop Hatch Overlay!)
-- ====================================================================================================================
local spinOverlay = new("TextButton", {
	Name = "SpinOverlay", Size = UDim2.fromScale(1, 1), BackgroundColor3 = hex("0A0C16"), BackgroundTransparency = 0.14,
	Text = "", AutoButtonColor = false, Visible = false, ZIndex = 50,
}, gui)
local spinRoot = new("Frame", {
	Name = "SpinRoot", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(880, 600), ZIndex = 51,
}, spinOverlay)
local spinFit = new("UIScale", { Name = "Fit", Scale = 1 }, spinRoot)
local spinRays = rays(spinRoot, 440, 270, 560, 52, hex("FFE600"), 0.14)
local spinBanner = text(spinRoot, "Banner", "SUMMONING CLASS...", 440, 56, 44, 58, hex("FFE600"))

local ovStage = new("Frame", {
	Name = "OvStage", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(440, 246), Size = UDim2.fromOffset(360, 360), ZIndex = 55,
}, spinRoot)
local ovStageScale = new("UIScale", { Scale = 1 }, ovStage)
local ovVp = new("ViewportFrame", {
	Name = "OvVP", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
	Ambient = Color3.fromRGB(210, 218, 226), LightColor = WHITE,
	LightDirection = Vector3.new(-0.35, -0.65, 0.85), ZIndex = 56,
}, ovStage)
local ovCam = new("Camera", { FieldOfView = 32 }, ovVp)
ovVp.CurrentCamera = ovCam
ovCam.CFrame = CFrame.lookAt(Vector3.new(0, 3.85, -14.8), Vector3.new(0, 3.55, 0))

local ovName = text(spinRoot, "OvName", "", 440, 438, 36, 58, WHITE)
local ovRarPill = rect(spinRoot, "OvRar", 440 - 95, 464, 190, 32, 12, 57, RARITY_COL.Legendary)
ink(ovRarPill, 3)
local ovRarLbl = text(ovRarPill, "Label", "LEGENDARY", 95, 15, 19, 58, WHITE)
ovRarPill.Visible = false
local ovSub = text(spinRoot, "OvSub", "", 440, 512, 19, 58, hex("8CFF00"))

local ovRow = new("Frame", {
	Name = "Buttons", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(140, 540), Size = UDim2.fromOffset(600, 62), Visible = false, ZIndex = 60,
}, spinRoot)
local ovEquipB = makeButton(ovRow, "EquipNow", 0, 0, 188, 58, 14, PAL.purple, 60)
local ovEquipL = text(ovEquipB, "Label", "EQUIP NOW", 94, 27, 23, 61)
local ovAgainB = makeButton(ovRow, "SpinAgain", 206, 0, 196, 58, 14, PAL.gold, 60)
local ovAgainL = text(ovAgainB, "Label", "SPIN " .. C.SpinCost, 98, 27, 23, 61)
local ovOkB = makeButton(ovRow, "Continue", 420, 0, 180, 58, 14, PAL.lime, 60)
text(ovOkB, "Label", "CONTINUE", 90, 27, 25, 61)

local spinFlash = new("Frame", {
	Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, ZIndex = 80,
}, spinOverlay)

-- ====================================================================================================================
-- 3D STAGE PREVIEW & SKILL VFX (preserved 100% from original LobbyClassClient!)
-- ====================================================================================================================
local classCache: { [string]: Model } = {}
local baseOf: { [Model]: CFrame } = {}
local shownModel: Model? = nil
local shownBase: CFrame? = nil
local ovModel: Model? = nil
local ovBase: CFrame? = nil
local yaw, yawTarget = 0, 0
local zoom, zoomTarget = 1, 1
local ZOOM_MIN, ZOOM_MAX = 0.65, 1.35
local popUntil = 0

local fxFolder = new("Folder", { Name = "PreviewFx" }, world)
local fxToken = 0
local function stopFx()
	fxToken += 1
	fxFolder:ClearAllChildren()
end
local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function fxPart(props: { [string]: any }): Part
	local p = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CastShadow = false, Material = Enum.Material.Neon, TopSurface = Enum.SurfaceType.Smooth }, fxFolder)
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end
local function playFx(c: any)
	stopFx()
	local id: string = c.skill.id
	if id == "" then
		return
	end
	local token = fxToken
	local accent: Color3 = RARITY_COL[c.rarity] or hex("30E4FF")
	local rng = Random.new(7)
	fxPart({ Name = "Frame", Size = Vector3.new(15.6, 9.2, 0.3), CFrame = CFrame.new(0, 5, 7.15), Color = hex("788791"), Material = Enum.Material.SmoothPlastic })
	fxPart({ Name = "Board", Size = Vector3.new(15, 8.6, 0.4), CFrame = CFrame.new(0, 5, 7), Color = hex("F6F9FA"), Material = Enum.Material.SmoothPlastic })
	local scr = {}
	for i = 1, 80 do
		local sz = Vector3.new(0.7 + rng:NextNumber() * 1.5, 0.14, 0.08)
		local x, y, rot = rng:NextNumber(-6.6, 6.6), rng:NextNumber(1.2, 8.6), rng:NextNumber(-0.6, 0.6)
		local p = fxPart({ Name = "Scr", Size = sz, CFrame = CFrame.new(x, y, 6.75) * CFrame.Angles(0, 0, rot), Color = Color3.fromHSV(0.55 + rng:NextNumber() * 0.12, 0.7, 0.45), Material = Enum.Material.SmoothPlastic })
		scr[i] = { p = p, x = x, y = y, rot = rot, delay = rng:NextNumber(0, 0.7), sweep = rng:NextNumber(0, 0.99), size = sz, gone = false }
	end
	local function hide(s)
		if not s.gone then
			s.gone = true
			s.p.Transparency = 1
		end
	end
	local bar1 = fxPart({ Name = "Bar1", Size = Vector3.new(0.5, 8.8, 0.3), Color = accent, Transparency = 1, CFrame = CFrame.new(0, 5, 6.5) })
	local bar2 = fxPart({ Name = "Bar2", Size = Vector3.new(0.5, 8.8, 0.3), Color = accent, Transparency = 1, CFrame = CFrame.new(0, 5, 6.5) })
	local ring = fxPart({ Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 1, 1), Color = accent, Transparency = 1, CFrame = CFrame.new(0, 5, 6.4) * CFrame.Angles(0, math.pi / 2, 0) })
	local hole = fxPart({ Name = "Hole", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.1, Color = hex("080410"), Material = Enum.Material.SmoothPlastic, Transparency = 1, CFrame = CFrame.new(0, 5, 6.3) })
	local dur = ({ QuickWipe = 1.6, InkMagnet = 2.4, Overclock = 2.2, GoldenInk = 2.4, TurboClean = 1.9, BlackHole = 3.2 })[id] or 2.2
	Sounds.play(if id == "BlackHole" then "Rumble" elseif id == "Overclock" then "Zap" elseif id == "GoldenInk" or id == "InkMagnet" then "Coins" else "Whoosh")
	local t0 = os.clock()
	while fxToken == token and gui.Enabled and os.clock() - t0 < dur do
		local t = os.clock() - t0
		if id == "QuickWipe" or id == "Overclock" then
			local bx = -8 + 16 * smooth((t % 1.0) / 1.0)
			bar1.Transparency = 0.1
			bar1.CFrame = CFrame.new(bx, 5, 6.5)
			for _, s in scr do
				if s.x < bx then hide(s) end
			end
		elseif id == "TurboClean" then
			local bx = 8 * smooth(t / 1.1)
			bar1.Size = Vector3.new(1.1, 8.8, 0.3); bar2.Size = Vector3.new(1.1, 8.8, 0.3)
			bar1.Transparency = 0.1; bar2.Transparency = 0.1
			bar1.CFrame = CFrame.new(-8 + bx, 5, 6.5); bar2.CFrame = CFrame.new(8 - bx, 5, 6.5)
			for _, s in scr do
				if s.x < -8 + bx or s.x > 8 - bx then hide(s) end
			end
		elseif id == "InkMagnet" or id == "GoldenInk" then
			local d = 2 + 14 * smooth(t / 1.4)
			ring.Transparency = if t > 1.6 then 1 else 0.25
			ring.Size = Vector3.new(0.12, d, d)
			for _, s in scr do
				local k = smooth((t - 0.25 - s.delay) / 1.0)
				if k >= 1 then hide(s) elseif k > 0 then
					s.p.Color = if id == "GoldenInk" then hex("FFCD3C") else accent
					s.p.Material = Enum.Material.Neon
					s.p.CFrame = CFrame.new(Vector3.new(s.x, s.y, 6.75):Lerp(Vector3.new(0, 4.2, 3), k))
				end
			end
		elseif id == "BlackHole" then
			local r = (4.2 * smooth(t / 0.9)) * (1 - smooth((t - 2.3) / 0.5))
			hole.Transparency = if r < 0.05 then 1 else 0
			hole.Size = Vector3.one * math.max(0.1, r * 2)
			ring.Transparency = if r < 0.05 then 1 else 0.15
			ring.Size = Vector3.new(0.12, math.max(0.2, r * 3.1), math.max(0.2, r * 3.1))
			for _, s in scr do
				local k = smooth((t - 0.7 - s.delay * 0.4) / 1.1)
				if k >= 1 then hide(s) elseif k > 0 then
					s.p.CFrame = CFrame.new(Vector3.new(s.x, s.y, 6.75):Lerp(Vector3.new(0, 5, 6.4), k))
				end
			end
		end
		RunService.RenderStepped:Wait()
	end
	if fxToken == token then
		stopFx()
	end
end

local function showPreview(id: string)
	stopFx()
	if shownModel then
		shownModel.Parent = nil
	end
	local m = classCache[id]
	if not m then
		m = makeClassModel(id, PREVIEW_HEIGHT, Vector3.new(0, 0.1, 0))
		if m then classCache[id] = m end
	end
	if not m then return end
	shownModel = m
	local base = baseOf[m] or m:GetPivot()
	baseOf[m] = base
	shownBase = base
	m:PivotTo(CFrame.Angles(0, yaw, 0) * base)
	m.Parent = world
	popUntil = os.clock() + 0.25
end

-- Drag to rotate, wheel to zoom
local dragging: InputObject? = nil
local lastX = 0
stageVp.InputBegan:Connect(function(io)
	if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
		dragging = io; lastX = io.Position.X
	end
end)
UIS.InputChanged:Connect(function(io)
	if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement or io == dragging) then
		yawTarget += (io.Position.X - lastX) * 0.012; lastX = io.Position.X
	end
end)
UIS.InputEnded:Connect(function(io)
	if io == dragging or io.UserInputType == Enum.UserInputType.MouseButton1 then dragging = nil end
end)
stageVp.InputChanged:Connect(function(io)
	if io.UserInputType == Enum.UserInputType.MouseWheel then
		zoomTarget = math.clamp(zoomTarget - io.Position.Z * 0.08, ZOOM_MIN, ZOOM_MAX)
	end
end)

-- ====================================================================================================================
-- STATE, REFRESH & INDEX VIEW
-- ====================================================================================================================
local activeTab = "SUMMON"
local selectedId = C.Classes[1].id
local spinning = false
local targetSlot = 1
local lastRolledId: string? = nil

local function slotClass(i: number): string
	return player:GetAttribute("Slot" .. i) or ""
end
local function openSlots(): number
	return player:GetAttribute("SlotsOpen") or 1
end
local function activeSlot(): number
	return player:GetAttribute("ActiveSlot") or 0
end
local function ownedSlot(id: string): number
	for i = 1, openSlots() do
		if slotClass(i) == id then return i end
	end
	return 0
end
local function nextFreeSlot(): number
	for i = 1, openSlots() do
		if slotClass(i) == "" then return i end
	end
	return 1
end

local function rebuildIndex()
	for _, ch in idxContent:GetChildren() do
		ch:Destroy()
	end
	local ownedCount = 0
	for _, c in C.Classes do
		if ownedSlot(c.id) > 0 then ownedCount += 1 end
	end
	text(idxContent, "IdxHead", string.format("CLASS INDEX  (%d / %d UNLOCKED)", ownedCount, #C.Classes), (cw - 12) / 2, 20, 28, 3)
	rect(idxContent, "Line", 0, 40, cw - 12, 3, 2, 2, hex("D6D6D6"))
	local iy = 54
	for _, c in C.Classes do
		local pal = RARITY_PAL[c.rarity] or PAL.blue
		local sl = ownedSlot(c.id)
		local rowH = if PHONE then 100 else 92
		shadow(idxContent, "IS_" .. c.id, 0, iy, cw - 12, rowH, 14, 1)
		local r = rect(idxContent, "IR_" .. c.id, 0, iy, cw - 12, rowH, 14, 2, pal[3])
		ink(r, 3.5)
		local rf = rect(r, "Face", 0, 0, cw - 12, rowH - 5, 13, 2)
		grad(rf, pal[1], pal[2])
		studs(rf, 48, 48, 0.72, 13, 2)
		local ix = if PHONE then 108 else 100
		buildPortrait(r, c.id, 10, 6, if PHONE then 84 else 76, if PHONE then 84 else 76, 4)
		text(r, "Nm", c.name:upper(), ix, if PHONE then 24 else 24, if PHONE then 26 else 22, 5, WHITE, "left")
		text(r, "Rar", string.upper(c.rarity) .. "  •  " .. c.chance .. "%", ix, if PHONE then 52 else 48, if PHONE then 17 else 14, 5, hex("FFE600"), "left")
		text(r, "Sk", "Passive: " .. c.passive.text .. "   |   Active: " .. c.skill.name, ix, if PHONE then 77 else 70, if PHONE then 16 else 13, 5, WHITE, "left")
		local badgeStr = if sl > 0 and sl == activeSlot() then "★ EQUIPPED" elseif sl > 0 then "✔ OWNED" else "LOCKED"
		text(r, "St", badgeStr, cw - 28, 44, if PHONE then 20 else 17, 5, if sl > 0 then hex("FFE600") else WHITE, "right")
		iy += rowH + 10
	end
	idxContent.Size = UDim2.fromOffset(cw - 12, iy)
	idxScroll.CanvasSize = UDim2.fromOffset(0, iy + 10)
end

local function refresh()
	local gems = player:GetAttribute("Gems") or 0
	local active = activeSlot()
	gemsLabel.Text = C.comma(gems)
	targetSlot = nextFreeSlot()

	for id, b in sideTabs do
		local ol = b:FindFirstChild("Outline") :: UIStroke?
		if ol then
			ol.Color = if id == activeTab then hex("FFE600") else BLACK
			ol.Thickness = if id == activeTab then 5 else 4
		end
	end

	local ownedCount = 0
	for _, c in C.Classes do
		local sl = ownedSlot(c.id)
		if sl > 0 then ownedCount += 1 end
		local bc = bannerCards[c.id]
		if bc then
			local isSel = c.id == selectedId
			bc.outline.Color = if isSel then hex("FFE600") else BLACK
			bc.outline.Thickness = if isSel then 5 else 3.5
			if sl > 0 and sl == active then
				bc.status.Text = "★ EQUIPPED"
				bc.status.TextColor3 = hex("FFE600")
			elseif sl > 0 then
				bc.status.Text = "✔ OWNED"
				bc.status.TextColor3 = hex("8CFF00")
			else
				bc.status.Text = "LOCKED"
				bc.status.TextColor3 = WHITE
			end
		end
	end
	ownedBadgeLbl.Text = string.format("%d / %d OWNED", ownedCount, #C.Classes)

	local isSummon = activeTab == "SUMMON"
	setShadowText(banner, "Title", if isSummon then "CLASS SUMMON" else "MY CLASSES")
	spinB.Visible = isSummon
	if robuxSpinB then
		robuxSpinB.Visible = isSummon
	end
	equipB.Visible = not isSummon

	local ownedAll = ownedCount >= #C.Classes
	local canSpin = not spinning and gems >= C.SpinCost and not ownedAll
	spinLbl.Text = if spinning then "SUMMONING..." elseif ownedAll then "ALL OWNED!" else ((if PHONE then "SPIN  " else "SPIN CLASS  ") .. C.SpinCost)
	spinSub.Text = if ownedAll then "CONGRATS!" elseif gems >= C.SpinCost then (if PHONE then "TAP TO SPIN" else "CLICK OR PRESS R TO SPIN") else ("NEED " .. C.SpinCost .. " GEMS")
	setBtnPal(spinB, if canSpin then PAL.lime else PAL.grey)
	spinB:SetAttribute("Enabled", canSpin)
	if robuxSpinB then
		local canBuy = not spinning and not ownedAll
		setBtnPal(robuxSpinB, if canBuy then PAL.purple else PAL.grey)
		robuxSpinB:SetAttribute("Enabled", canBuy)
	end

	-- Selected Class Details
	local c = C.ClassById[selectedId] or C.Classes[1]
	local sl = ownedSlot(c.id)
	local pal = RARITY_PAL[c.rarity] or PAL.blue
	detCard.BackgroundColor3 = pal[3]
	detGrad.Color = ColorSequence.new(pal[1], pal[2])
	stageCard.BackgroundColor3 = pal[3]
	stageGrad.Color = ColorSequence.new(pal[1], pal[2])
	if statCard and statGrad then
		statCard.BackgroundColor3 = pal[3]
		statGrad.Color = ColorSequence.new(pal[1], pal[2])
	end
	pedGlow.Color = RARITY_COL[c.rarity] or hex("30E4FF")

	detName.Text = c.name:upper()
	detRarPill.BackgroundColor3 = RARITY_COL[c.rarity] or hex("FFE600")
	detRarLbl.Text = string.upper(c.rarity)
	detRole.Text = c.tags .. "  •  " .. c.chance .. "%"
	passLbl.Text = c.passive.text
	actHead.Text = "⚡ " .. c.skill.name:upper()
	cdLbl.Text = c.skill.cooldown .. "s CD"
	actDescLbl.Text = c.skill.text
	for i, v in c.stats do
		local maxBarW = statBarW
		TweenService:Create(statFills[i], TweenInfo.new(0.22), { Size = UDim2.fromOffset(math.max(6, math.floor(maxBarW * (v / 10))), 13) }):Play()
		statNums[i].Text = v .. "/10"
	end

	if sl > 0 and sl == active then
		detStatusPill.BackgroundColor3 = hex("FFA200")
		detStatusLbl.Text = "★ EQUIPPED"
		equipLbl.Text = "UNEQUIP CLASS"
		setBtnPal(equipB, PAL.orange)
		equipB:SetAttribute("Enabled", not spinning)
	elseif sl > 0 then
		detStatusPill.BackgroundColor3 = hex("2BE000")
		detStatusLbl.Text = "✔ OWNED"
		equipLbl.Text = "EQUIP CLASS"
		setBtnPal(equipB, PAL.lime)
		equipB:SetAttribute("Enabled", not spinning)
	else
		detStatusPill.BackgroundColor3 = hex("6C7480")
		detStatusLbl.Text = "🔒 LOCKED"
		equipLbl.Text = "LOCKED (SUMMON TO UNLOCK)"
		setBtnPal(equipB, PAL.grey)
		equipB:SetAttribute("Enabled", false)
	end

	if activeTab == "INDEX" then
		rebuildIndex()
	end
end

function selectClass(id: string)
	if spinning or not C.ClassById[id] then
		return
	end
	selectedId = id
	showPreview(id)
	refresh()
end

local function switchTab(tabId: string)
	if spinning then
		return
	end
	activeTab = tabId
	mainView.Visible = tabId ~= "INDEX"
	idxScroll.Visible = tabId == "INDEX"
	if tabId == "MY" and ownedSlot(selectedId) == 0 then
		local a = activeSlot()
		if a > 0 and slotClass(a) ~= "" then
			selectedId = slotClass(a)
		else
			for i = 1, openSlots() do
				if slotClass(i) ~= "" then
					selectedId = slotClass(i)
					break
				end
			end
		end
		showPreview(selectedId)
	end
	refresh()
end

-- ====================================================================================================================
-- DRAMATIC CLASS SPIN ROULETTE & 3D REVEAL ANIMATION
-- ====================================================================================================================
local function setOvModel(id: string)
	for _, ch in ovVp:GetChildren() do
		if ch:IsA("Model") then ch:Destroy() end
	end
	ovModel = makeClassModel(id, 6.8, Vector3.new(0, 0.2, 0))
	ovBase = if ovModel then ovModel:GetPivot() else nil
	if ovModel then ovModel.Parent = ovVp end
end

local function updateOvButtons()
	local gems = player:GetAttribute("Gems") or 0
	local canAgain = gems >= C.SpinCost
	ovAgainL.Text = "SPIN " .. C.SpinCost
	setBtnPal(ovAgainB, if canAgain then PAL.gold else PAL.grey)
	ovAgainB:SetAttribute("Enabled", canAgain)
	local sl = if lastRolledId then ownedSlot(lastRolledId) else 0
	local isEq = sl > 0 and sl == activeSlot()
	ovEquipL.Text = if isEq then "EQUIPPED ✓" else "EQUIP NOW"
	setBtnPal(ovEquipB, if isEq then PAL.green elseif sl > 0 then PAL.purple else PAL.grey)
	ovEquipB:SetAttribute("Enabled", sl > 0 and not isEq)
end

local function doSpin()
	if spinning or not gui.Enabled or (player:GetAttribute("Gems") or 0) < C.SpinCost then
		return
	end
	local ownedAll = true
	for _, c in C.Classes do
		if ownedSlot(c.id) == 0 then ownedAll = false end
	end
	if ownedAll then return end

	spinning = true
	refresh()
	spinOverlay.Visible = true
	ovRow.Visible = false
	ovRarPill.Visible = false
	setShadowText(spinRoot, "Banner", "SUMMONING CLASS...")
	spinBanner.TextColor3 = hex("FFE600")
	setShadowText(spinRoot, "OvName", "")
	ovSub.Text = ""
	spinRays.ImageColor3 = hex("FFE600")
	spinFlash.BackgroundTransparency = 1

	remote:FireServer("Spin", targetSlot)

	-- Fast escalating 3D class roulette while waiting for server confirmation!
	task.spawn(function()
		local t0 = os.clock()
		local idx = 0
		while spinning and os.clock() - t0 < 4.5 do
			idx += 1
			local c = C.Classes[(idx - 1) % #C.Classes + 1]
			setOvModel(c.id)
			setShadowText(spinRoot, "OvName", c.name:upper())
			spinRays.ImageColor3 = RARITY_COL[c.rarity] or hex("FFE600")
			ovStageScale.Scale = 0.88
			TweenService:Create(ovStageScale, TweenInfo.new(0.08, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			Sounds.play("Click", { pitch = 1.0 + math.min(0.8, idx * 0.06), volume = 0.75 })
			task.wait(0.095)
		end
		if spinning then
			spinning = false
			spinOverlay.Visible = false
			refresh()
		end
	end)
end

-- Blur + Open/Close & Wiring -----------------------------------------------------------------------------------------
local function setBlur(on: boolean)
	local b = Lighting:FindFirstChild("FolkClassBlur") :: BlurEffect?
	if not b then
		b = Instance.new("BlurEffect")
		b.Name = "FolkClassBlur"
		b.Size = 0
		b.Parent = Lighting
	end
	TweenService:Create(b :: BlurEffect, TweenInfo.new(0.18), { Size = if on then 10 else 0 }):Play()
end

local function closeWindow()
	if spinning then return end
	stopFx()
	spinOverlay.Visible = false
	gui.Enabled = false
	setBlur(false)
end

onClick(closeB, closeWindow)
dim.Activated:Connect(closeWindow)
for _, td in tabDefs do
	onClick(sideTabs[td.id], function()
		switchTab(td.id)
	end)
end
onClick(previewBtn, function()
	if not spinning then
		task.spawn(playFx, C.ClassById[selectedId] or C.Classes[1])
	end
end)
onClick(spinB, doSpin)
if robuxSpinB then
	onClick(robuxSpinB, function()
		local sr = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("RobuxStore") :: RemoteEvent?
		if sr and not spinning then
			sr:FireServer("BuySpin") -- Roblox's prompt; after the payment the server spins and sends "spun"
		end
	end)
end
onClick(equipB, function()
	if spinning then return end
	local sl = ownedSlot(selectedId)
	if sl == 0 then return end
	if sl == activeSlot() then
		remote:FireServer("Unequip", sl)
	else
		remote:FireServer("Activate", sl)
		Sounds.play("Upgrade")
	end
end)
onClick(ovEquipB, function()
	if lastRolledId then
		local sl = ownedSlot(lastRolledId)
		if sl > 0 then
			remote:FireServer("Activate", sl)
			Sounds.play("Upgrade")
		end
	end
end)
onClick(ovAgainB, function()
	if not spinning then
		ovRow.Visible = false
		doSpin()
	end
end)
onClick(ovOkB, function()
	spinOverlay.Visible = false
	refresh()
end)

UIS.InputBegan:Connect(function(io, gp)
	if gp or not gui.Enabled or spinning then return end
	if io.KeyCode == Enum.KeyCode.Escape then
		if spinOverlay.Visible then spinOverlay.Visible = false else closeWindow() end
	elseif io.KeyCode == Enum.KeyCode.R and activeTab == "SUMMON" and not spinOverlay.Visible then
		doSpin()
	end
end)

-- Remote & Attribute Events ------------------------------------------------------------------------------------------
remote.OnClientEvent:Connect(function(kind: string, slot: any, id: any, dup: any)
	if kind == "open" then
		local a = activeSlot()
		if a > 0 and slotClass(a) ~= "" then
			selectedId = slotClass(a)
		else
			selectedId = C.Classes[1].id
		end
		yaw, yawTarget, zoom, zoomTarget = 0, 0, 1, 1
		spinOverlay.Visible = false
		gui.Enabled = true
		setBlur(true)
		Sounds.play("Whoosh", { volume = 0.6 })
		stagePop.Scale = 0.85
		TweenService:Create(stagePop, BACK, { Scale = 1 }):Play()
		switchTab("SUMMON")
		showPreview(selectedId)
		refresh()
	elseif kind == "spun" and C.ClassById[id] then
		if not gui.Enabled then -- a Robux spin can land after the window was closed
			gui.Enabled = true
			setBlur(true)
			switchTab("SUMMON")
		end
		task.wait(1.05) -- dramatic roulette hold!
		spinning = false
		selectedId = id
		lastRolledId = id
		if typeof(slot) == "number" and slot > 0 then
			targetSlot = slot
		end
		local c = C.ClassById[id]
		local rc = RARITY_COL[c.rarity] or hex("FFE600")
		spinOverlay.Visible = true
		setOvModel(id)
		showPreview(id)

		spinFlash.BackgroundColor3 = rc:Lerp(WHITE, 0.5)
		spinFlash.BackgroundTransparency = 0
		TweenService:Create(spinFlash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		spinRays.ImageColor3 = rc
		ovStageScale.Scale = 0.55
		TweenService:Create(ovStageScale, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

		if dup == true then
			setShadowText(spinRoot, "Banner", "DUPLICATE CLASS!")
			spinBanner.TextColor3 = hex("FFA200")
			ovSub.Text = "Already owned • Keep spinning for rarer classes!"
			Sounds.play("Click", { pitch = 0.55, volume = 1.2 })
		else
			setShadowText(spinRoot, "Banner", "✨ NEW CLASS UNLOCKED! ✨")
			spinBanner.TextColor3 = hex("FFE600")
			ovSub.Text = c.passive.text .. "  •  " .. c.skill.name
			Sounds.play("Fanfare")
		end
		setShadowText(spinRoot, "OvName", c.name:upper())
		ovRarPill.Visible = true
		ovRarPill.BackgroundColor3 = rc
		ovRarLbl.Text = string.upper(c.rarity)
		ovRow.Visible = true
		updateOvButtons()
		refresh()
	end
end)

for _, a in { "WearOutfit", "Gems", "SlotsOpen", "ActiveSlot", "Slot1", "Slot2", "Slot3", "Slot4", "Slot5", "Slot6", "Slot7", "Slot8" } do
	player:GetAttributeChangedSignal(a):Connect(function()
		if not spinning and gui.Enabled then
			refresh()
			if spinOverlay.Visible then
				updateOvButtons()
			end
		end
	end)
end

-- Live Animations (Spinning Rays, Rainbow Border, 3D Pedestal, Reveal Model Spin) ------------------------------------
RunService.RenderStepped:Connect(function(dt: number)
	if not gui.Enabled then return end
	local now = os.clock()
	for _, r in spinningRays do
		if r.Parent then r.Rotation = (r.Rotation + dt * 22) % 360 end
	end
	for _, g in rainbowStrokes do
		if g.Parent then g.Rotation = (g.Rotation + dt * 45) % 360 end
	end
	local k = 1 - math.exp(-dt * 10)
	yaw += (yawTarget - yaw) * k
	zoom += (zoomTarget - zoom) * k
	if shownModel and shownBase then
		local pop = if now < popUntil then (popUntil - now) / 0.25 else 0
		shownModel:PivotTo(CFrame.new(0, pop * 0.7, 0) * CFrame.Angles(0, yaw, 0) * shownBase)
	end
	holo.CFrame = CFrame.new(0, 9.2 + math.sin(now * 2) * 0.22, 0) * CFrame.Angles(0, now, math.pi / 2)
	local target = Vector3.new(0, 3.6, 0)
	-- phones: the stage box is short, so the camera sits closer (bigger character)
	stageCam.CFrame = CFrame.lookAt(target + Vector3.new(0, 0.14, -1).Unit * (if PHONE then 12 else 16.5) * zoom, target)
	if ovModel and ovModel.Parent and spinOverlay.Visible and not spinning then
		ovModel:PivotTo(CFrame.new(0, math.sin(now * 2.8) * 0.14, 0) * CFrame.Angles(0, now * 1.4, 0) * (ovBase or CFrame.identity))
	end
end)

-- Responsive Scaling (clears Roblox Topbar!) -------------------------------------------------------------------------
local function fitToViewport()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	-- phones (2026-11-29): use the height under Roblox's top bar instead of fixed 68/64 px margins
	local UIS_ = game:GetService("UserInputService")
	local top = game:GetService("GuiService"):GetGuiInset().Y
	local root_ = fitScale.Parent :: GuiObject
	if PHONE then
		local avail = vp.Y - top - 8
		local s = math.min(avail / (H + 28), (vp.X - 16) / (W + TABW))
		fitScale.Scale = s
		root_.Position = UDim2.new(0.5, 0, 0, top + 4 + 28 * s + H * s / 2)
	elseif UIS_.TouchEnabled and not UIS_.MouseEnabled then
		local avail = vp.Y - top - 8
		fitScale.Scale = math.max(0.32, math.min((vp.X - 16) / (W + TABW + 16), avail / H, if UIS_.TouchEnabled and not UIS_.MouseEnabled then 1.6 else 1.02)) -- tablets: fill the screen
		root_.Position = UDim2.new(0.5, 0, 0, top + 4 + avail / 2)
	else
		fitScale.Scale = math.max(0.32, math.min((vp.X - 24) / (W + TABW + 24), (vp.Y - 68) / (H + 64), 1.02))
		root_.Position = UDim2.fromScale(0.5, 0.525)
	end
	local hs = math.min((vp.X - 24) / 900, (vp.Y - 40) / 620, 1.05)
	spinFit.Scale = math.max(0.34, hs)
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(fitToViewport)
		fitToViewport()
	end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitToViewport)
end
fitToViewport()

