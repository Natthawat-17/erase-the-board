-- LOBBY client: FOLK Stud UI Pet Shop + 4 Classic Studded Eggs + 3D Egg Cracking Hatch Animation!
-- Built strictly with Folk Stud UI grammar:
--   * White studded sheet (880x620 + 164px right side tabs), 4px black outline, NO title bar (icon, title, Gems & X break out of top border)
--   * Montserrat Heavy font with 3.7px Bevel black strokes + hard drop shadows on headings
--   * Burning vivid gradients, lipped studded pressable buttons, spinning light rays, FOLK Icon Pack artwork
--   * 4 Side Tabs: Featured (Spirit Egg banner + 5 rarity odds + Pity + x1/x3/x10), Eggs (Wild / Ocean / Dino crates), My Pets (Backpack), Index (20 pets)
--   * Dramatic 3D Egg Cracking Hatch Animation (Egg drops -> escalating wiggles -> TopShell/BottomShell split open -> flash -> 3D Pet or Multi-Hatch grid!)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local remote = RS:WaitForChild("Remotes"):WaitForChild("PetGacha") :: RemoteEvent
local petModels = RS:WaitForChild("PetModels")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- FOLK Stud UI Design Tokens -----------------------------------------------------------------------------------------
local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local STUD = C.PetIcons.Stud
local RAYS = C.PetIcons.Rays
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local TEXT_STROKE = 3.5
local TEXT_JOIN = Enum.LineJoinMode.Bevel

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
local RARITY_COL = {
	Common = hex("2BE000"),
	Uncommon = hex("00D0FF"),
	Rare = hex("0A6CFF"),
	Epic = hex("CC00FF"),
	Legendary = hex("FFC400"),
}
local RARITY_PAL = {
	Common = PAL.green,
	Uncommon = PAL.cyan,
	Rare = PAL.blue,
	Epic = PAL.purple,
	Legendary = PAL.gold,
}
local RARITY_RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }

local W, H, TABW = 880, 620, 164
-- Device layout (2026-11-29), picked once at start: PHONE = short screen -> wide, short sheet that fills the height
-- under Roblox's top bar; tablets/PC keep the 880x620 sheet (fitToViewport scales it up to fill a tablet).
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
		local sc = math.clamp((vp.Y - top - 8) / (392 + 28), 0.4, 1)
		TABW = 132
		H = 392
		W = math.clamp(math.floor((vp.X - 16) / sc) - TABW, 880, 1100) -- the Featured banner needs 880
	end
end
local BACK = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Primitives (faithful to FolkStudUI.lua) ----------------------------------------------------------------------------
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
	local r = art(parent, "Rays", RAYS, cx, cy, size, z, tr or 0.14)
	r.ImageColor3 = col or WHITE
	table.insert(spinningRays, r)
	return r
end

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

-- 3D ViewportFrame builder (normalized models in ReplicatedStorage.PetModels face -Z at origin) ----------------------
local function buildViewport(parent: GuiObject, modelName: string, x: number, y: number, w: number, h: number, z: number, camDir: Vector3?, distMul: number?, silhouette: boolean?): (ViewportFrame?, Model?)
	local src = petModels:FindFirstChild(modelName)
	if not src or not src:IsA("Model") then
		return nil, nil
	end
	local vp = new("ViewportFrame", {
		Name = "ModelView", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		Ambient = if silhouette then BLACK else Color3.fromRGB(212, 218, 226),
		LightColor = if silhouette then BLACK else Color3.fromRGB(255, 252, 246),
		LightDirection = Vector3.new(-0.35, -0.65, 0.85), ZIndex = z,
	}, parent)
	local m = src:Clone()
	if silhouette then
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Color = Color3.fromRGB(16, 18, 24)
				if d:IsA("MeshPart") then
					d.TextureID = ""
				end
			end
		end
	end
	m:PivotTo(CFrame.new())
	m.Parent = vp
	local cf, size = m:GetBoundingBox()
	local cam = new("Camera", { FieldOfView = 32 }, vp)
	vp.CurrentCamera = cam
	local d = (size.Magnitude / (2 * math.tan(math.rad(16)))) * (distMul or 1.06)
	local dir = (camDir or Vector3.new(0.28, 0.18, -1)).Unit
	cam.CFrame = CFrame.lookAt(cf.Position + dir * d, cf.Position)
	return vp, m
end

-- Root ScreenGui & Responsive FOLK Stud Shell ------------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "PetGachaUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
}, playerGui)

-- Dim backdrop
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
local stage = new("Frame", {
	Name = "Stage", BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1), ZIndex = 1,
}, root)
local stagePop = new("UIScale", { Name = "Pop", Scale = 1 }, stage)

-- White Studded Sheet (exact FolkStudUI shell)
shadow(stage, "Window", -2, 4, W + 4, H + 4, 16, 1)
local win = rect(stage, "Window", 0, 0, W, H, 14, 1, WHITE)
ink(win, 4)
studs(win, 50, 46, 0.80, 12, 1)

-- Breaking-out Top Header: Paw Icon + "Pet Shop" + Gems Pill + Red X
sticker(stage, "Icon", C.PetIcons.Paw, 22, -4, 86, 12)
text(stage, "Title", "Pet Shop", 72, -3, 50, 12, WHITE, "left")

-- Gems pill on top border (left of Close X)
local gemPill = rect(stage, "GemPill", W - 266, -22, 206, 44, 14, 11)
grad(gemPill, PAL.cyan[1], PAL.cyan[2])
ink(gemPill, 4)
studs(gemPill, 48, 48, 0.65, 13, 11)
sticker(gemPill, "GemIcon", C.PetIcons.Diamond, 26, 20, 42, 13)
local gemsLabel = text(gemPill, "Gems", "0", 118, 21, 26, 13, WHITE, "center")

local closeB = makeButton(stage, "Close", W - 42, -26, 66, 70, 12, PAL.red, 12, { plain = true })
text(closeB, "X", "X", 33, 32, 54, 13)

-- Content Containers (Shop / My Pets / Index)
local cw = W - 24 - 18
local shopScroll = new("ScrollingFrame", {
	Name = "ShopScroll", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(12, if PHONE then 30 else 34), Size = UDim2.fromOffset(W - 24, if PHONE then H - 36 else H - 46),
	ScrollBarThickness = if PHONE then 10 else 6, ScrollBarImageColor3 = hex("9A9A9A"),
	BottomImage = "", TopImage = "", ZIndex = 2,
	ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(),
}, win)
local shopContent = new("Frame", {
	Name = "Content", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(4, 6), Size = UDim2.fromOffset(cw, 10), ZIndex = 2,
}, shopScroll)

local invView = new("Frame", {
	Name = "InvView", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(12, 34), Size = UDim2.fromOffset(W - 24, H - 46),
	Visible = false, ZIndex = 2,
}, win)

local idxView = new("Frame", {
	Name = "IdxView", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(12, 34), Size = UDim2.fromOffset(W - 24, H - 46),
	Visible = false, ZIndex = 2,
}, win)

-- Right-Side Colorful Studded Vertical Tabs (matching reference screenshot!) -----------------------------------------
local tabButtons: { [string]: TextButton } = {}
local tabDefs = {
	{ id = "Featured", label = "Featured", icon = C.PetIcons.Egg_Spirit, pal = PAL.green },
	{ id = "Eggs", label = "Eggs", icon = C.PetIcons.Egg_Wild, pal = PAL.blue },
	{ id = "Pets", label = "My Pets", icon = C.PetIcons.Paw, pal = PAL.pink },
	{ id = "Index", label = "Index", icon = C.PetIcons.Book, pal = PAL.orange },
}
local TAB = if PHONE then { x = W + 10, y = 22, w = 120, h = 66, step = 78, art = 52, lbl = 21 }
	else { x = W + 16, y = 40, w = 142, h = 68, step = 82, art = 62, lbl = 23 }
for i, td in tabDefs do
	shadow(stage, "Tab" .. td.id, TAB.x, TAB.y + (i - 1) * TAB.step, TAB.w, TAB.h, 14, 2)
	local b = makeButton(stage, "Tab" .. td.id, TAB.x, TAB.y + (i - 1) * TAB.step, TAB.w, TAB.h, 14, td.pal, 3)
	sticker(b, "Icon", td.icon, TAB.w / 2, 28, TAB.art, 4)
	text(b, "Label", td.label, TAB.w / 2, 32, TAB.lbl, 5)
	tabButtons[td.id] = b
end

-- Helper: Price Button with FOLK Blue Diamond Icon -------------------------------------------------------------------
local function makeGemBuyBtn(parent: Instance, name: string, x: number, y: number, w: number, h: number, pal: { Color3 }, priceNum: number, subText: string?, z: number): TextButton
	local b = makeButton(parent, name, x, y, w, h, 12, pal, z)
	local priceY = if subText then (h / 2 - 9) else (h / 2 - 2)
	local priceSize = math.floor(h * (if subText then 0.40 else 0.48))
	art(b, "Gem", C.PetIcons.Diamond, math.floor(w * 0.23), priceY, math.floor(h * 0.48), z + 1)
	text(b, "Price", C.comma(priceNum), math.floor(w * 0.58), priceY, priceSize, z + 1)
	if subText then
		text(b, "Sub", subText, w / 2, h - 12, 13, z + 2, hex("FFFFD0"))
	end
	return b
end

-- ====================================================================================================================
-- VIEW 1: SHOP (Featured Spirit Egg Banner + 3 Biome Egg Crates)
-- ====================================================================================================================
local bobModels: { { model: Model, phase: number, speed: number } } = {}
local rainbowStrokes: { UIGradient } = {}
local hatchButtons: { { btn: TextButton, cost: number, pal: { Color3 } } } = {}
local triggerHatch: (eggId: string, count: number) -> ()
local openGiftPicker: (count: number) -> () -- Spirit Egg gift (defined with the gem offer card below)
local ROBUX = utf8.char(0xE002) -- Roblox's Robux symbol
local SPIRIT_ROBUX = C.Robux and C.Robux.SpiritEgg -- Spirit Egg is sold for Robux (2026-11-30)

local featuredEgg = C.PetEggs[1] -- Spirit Egg
local pityCountLabel: TextLabel
local yCur = 0
local eggsSectionY = 0

-- Featured Banner (372px tall, exact FolkStudUI proportions)
do
	local FY = if PHONE then 22 else 0 -- phones: banner 22 px shorter so the buy row shows without scrolling
	local bh = 372 - FY
	shadow(shopContent, "Featured", 0, yCur, cw, bh, 14, 1)
	local b = rect(shopContent, "SecFeatured", 0, yCur, cw, bh, 14, 2)
	grad(b, hex("3A0080"), hex("C4006A"))
	local st = ink(b, 4, WHITE)
	local rg = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hex("FF9F00")),
			ColorSequenceKeypoint.new(0.5, hex("FF2BD6")),
			ColorSequenceKeypoint.new(1, hex("00BFFF")),
		}),
	}, st)
	table.insert(rainbowStrokes, rg)
	studs(b, 48, 48, 0.78, 14, 2)

	-- Tag + Title + Pity Badge
	text(b, "Tag", "NEW!", 62, 38, 25, 5, hex("FFE600"), nil, -10)
	local fTitle = text(b, "Title", featuredEgg.name, cw / 2, 36, 44, 5)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(hex("FFE600"), hex("FF8A00")) }, fTitle)

	local badge = rect(b, "Badge", cw - 142, 12, 128, 52, 12, 4)
	grad(badge, hex("FF1F2A"), hex("C8000F"))
	ink(badge, 3)
	studs(badge, 48, 48, 0.70, 12, 4)
	text(badge, "Line1", "EPIC+ PITY", 64, 16, 15, 5, hex("FFE600"))
	text(badge, "Line2", "EVERY 10", 64, 36, 18, 5, WHITE)

	-- Left Hero 3D Studded Egg + Spinning Rays
	rays(b, 102, 162 - FY / 2, 230, 3, hex("FFE600"))
	local _, heroEggM = buildViewport(b, featuredEgg.model, 22, 82 - FY / 2, 160 - FY / 2, 160 - FY / 2, 4, Vector3.new(0.28, 0.22, -1), 1.05, false)
	if heroEggM then
		table.insert(bobModels, { model = heroEggM, phase = 0, speed = 1.6 })
	end

	-- 5 Rarity Odds Cards (rising left-to-right just like reference!)
	for i, pid in featuredEgg.pets do
		local p = C.PetById[pid]
		if p then
			local col = RARITY_COL[p.rarity] or RARITY_COL.Rare
			local cardW = 118
			local cx = 200 + (i - 1) * 123
			local topY = 104 - i * 4
			local cardH = 242 - FY - topY
			shadow(b, "Odds" .. i, cx, topY, cardW, cardH, 12, 3)
			local card = rect(b, "Odds" .. i, cx, topY, cardW, cardH, 12, 3)
			ink(card, 3)
			grad(card, col:Lerp(BLACK, 0.18), col)
			studs(card, 48, 48, 0.72, 12, 3)
			if i >= 4 then
				rays(card, cardW / 2, cardH * 0.45, 130, 3, WHITE, 0.22)
			end
			buildViewport(card, p.model, 8, 12, cardW - 16, cardH - 40, 4, Vector3.new(0.25, 0.16, -1), 1.08, false)
			text(card, "Rarity", string.upper(p.rarity), cardW / 2, cardH - 15, if #p.rarity > 7 then 14 else 17, 5, col:Lerp(WHITE, 0.35))
			text(card, "Chance", p.chance .. "%", cardW - 4, 4, 23, 6, WHITE, "right", 8)
		end
	end

	-- Pity Goal Bar
	local goal = rect(b, "Goal", 16, 252 - FY, cw - 32, 36, 18, 3, hex("140A24"))
	ink(goal, 2.5)
	goal.BackgroundTransparency = 0.2
	text(goal, "Text", "GUARANTEED EPIC+ PET IN " .. C.PetPityTarget .. " EGGS", 20, 18, 18, 4, WHITE, "left")
	pityCountLabel = text(goal, "Count", "0/" .. C.PetPityTarget, cw - 52, 18, 19, 4, hex("00E5FF"), "right")

	-- Deal Row (2026-11-30): Spirit Egg is bought with ROBUX: 50 | 10 | 3 | 1 eggs, each with a gift button
	local packs = {}
	for _, pk in (SPIRIT_ROBUX and SPIRIT_ROBUX.packs) or {} do
		table.insert(packs, pk)
	end
	table.sort(packs, function(x, y)
		return x.count > y.count
	end)
	local slotW = math.floor((cw - 32) / math.max(1, #packs))
	for i, pk in packs do
		local dx = 16 + (i - 1) * slotW
		local giftB = makeButton(b, "Gift" .. pk.count, dx, 301 - FY, 50, 58, 12, PAL.purple, 4)
		text(giftB, "Icon", "🎁", 25, 26, 26, 5)
		onClick(giftB, function()
			openGiftPicker(pk.count)
		end)
		local bw = slotW - 64
		local best = i == 1
		if best then
			local glow = rect(b, "BestGlow", dx + 51, 297 - FY, bw + 10, 66, 14, 3)
			glow.BackgroundTransparency = 1
			ink(glow, 4, hex("FFE600"))
		end
		local rb = makeButton(b, "FeatBuy" .. pk.count, dx + 56, 301 - FY, bw, 58, 12, if best then PAL.gold else PAL.lime, 4)
		text(rb, "Price", ROBUX .. " " .. C.comma(pk.price), bw / 2, 20, 24, 5)
		text(rb, "Sub", pk.count .. (if pk.count == 1 then " EGG" else " EGGS"), bw / 2, 44, 13, 6, hex("FFFFD0"))
		onClick(rb, function()
			triggerHatch(featuredEgg.id, pk.count)
		end)
	end

	yCur += bh + 14
end

-- EGGS Section Heading
eggsSectionY = yCur
text(shopContent, "SecEggs", "CLASSIC STUDDED EGGS", cw / 2, yCur + 20, 34, 3)
rect(shopContent, "SecEggsLine", 0, yCur + 44, cw, 3, 2, 2, hex("D6D6D6"))
yCur += 60

-- 3 Biome Egg Crate Cards (Wild Egg [Blue], Ocean Egg [Crimson], Dino Egg [Gold])
do
	local cardW, gap, cardH = 268, 12, 466 -- +62: Robux row under the gem row (2026-12-01)
	for idx = 2, #C.PetEggs do
		local egg = C.PetEggs[idx]
		local pal = PAL[egg.color] or PAL.blue
		local x = (idx - 2) * (cardW + gap)

		shadow(shopContent, "Crate" .. egg.id, x, yCur, cardW, cardH, 16, 1)
		local f = rect(shopContent, "Crate" .. egg.id, x, yCur, cardW, cardH, 16, 2, pal[3])
		ink(f, 4)
		local face = rect(f, "Face", 0, 0, cardW, cardH - 6, 15, 2)
		grad(face, pal[1], pal[2])
		studs(face, 48, 48, 0.72, 15, 2)

		text(f, "Rank", egg.rank, cardW / 2, 26, 27, 5, pal[1]:Lerp(WHITE, 0.35))
		text(f, "EggName", egg.name, cardW / 2, 58, 26, 5, WHITE)

		rays(f, cardW / 2, 146, 230, 3, pal[1]:Lerp(WHITE, 0.45), 0.16)
		local _, eggM = buildViewport(f, egg.model, cardW / 2 - 78, 72, 156, 156, 4, Vector3.new(0.28, 0.20, -1), 1.06, false)
		if eggM then
			table.insert(bobModels, { model = eggM, phase = idx * 1.4, speed = 1.45 })
		end

		-- Dark Contents Band showing all 5 pets inside + % odds
		local band = rect(f, "Contents", 0, 232, cardW, 82, nil, 3, BLACK)
		band.BackgroundTransparency = 0.52
		band.ClipsDescendants = true
		for k, pid in egg.pets do
			local p = C.PetById[pid]
			if p then
				local cellW = math.floor(cardW / 5)
				local px = (k - 1) * cellW
				buildViewport(band, p.model, px + 2, 4, cellW - 4, 52, 4, Vector3.new(0.26, 0.14, -1), 1.12, false)
				local rc = RARITY_COL[p.rarity] or WHITE
				text(band, "Odds" .. k, p.chance .. "%", px + cellW / 2, 68, 13, 5, rc:Lerp(WHITE, 0.35))
			end
		end

		-- Bottom Buy Row: Purple x3 Multi-Hatch + Lime x1 Hatch
		local b3 = makeButton(f, "Buy3_" .. egg.id, 12, 326, 86, 58, 12, PAL.purple, 4)
		text(b3, "Top", "x3 EGG", 43, 18, 15, 5, hex("FFE600"))
		art(b3, "Gem", C.PetIcons.Diamond, 20, 40, 20, 5)
		text(b3, "Price", C.comma(egg.price3), 55, 40, 17, 5, WHITE)
		table.insert(hatchButtons, { btn = b3, cost = egg.price3, pal = PAL.purple })
		onClick(b3, function()
			triggerHatch(egg.id, 3)
		end)

		local b1 = makeGemBuyBtn(f, "Buy1_" .. egg.id, 106, 326, cardW - 118, 58, PAL.lime, egg.price, "1 EGG", 4)
		table.insert(hatchButtons, { btn = b1, cost = egg.price, pal = PAL.lime })
		onClick(b1, function()
			triggerHatch(egg.id, 1)
		end)

		-- Robux row (2026-12-01): same eggs for Robux (C.Robux.ItemProducts, kind "egg")
		local r3 = C.robuxItem and C.robuxItem("egg", egg.id, 3)
		local r1 = C.robuxItem and C.robuxItem("egg", egg.id, 1)
		local function robuxBuy(rit: any)
			local sr = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("RobuxStore") :: RemoteEvent?
			if rit and sr then
				sr:FireServer("BuyItem", rit.productId)
			end
		end
		if r3 then
			local rb3 = makeButton(f, "Robux3_" .. egg.id, 12, 390, 86, 56, 12, PAL.gold, 4)
			text(rb3, "Top", "x3 EGG", 43, 16, 15, 5, WHITE)
			text(rb3, "Price", ROBUX .. " " .. C.comma(r3.price), 43, 37, 17, 5, WHITE)
			onClick(rb3, function()
				robuxBuy(r3)
			end)
		end
		if r1 then
			local rb1 = makeButton(f, "Robux1_" .. egg.id, 106, 390, cardW - 118, 56, 12, PAL.gold, 4)
			text(rb1, "Price", ROBUX .. " " .. C.comma(r1.price), (cardW - 118) / 2, 22, 22, 5, WHITE)
			text(rb1, "Sub", "1 EGG", (cardW - 118) / 2, 42, 13, 6, hex("FFFFD0"))
			onClick(rb1, function()
				robuxBuy(r1)
			end)
		end
	end
	yCur += cardH + 18
end

shopContent.Size = UDim2.fromOffset(cw, yCur)
shopScroll.CanvasSize = UDim2.fromOffset(0, yCur + 16)

-- ====================================================================================================================
-- VIEW 2: MY PETS (FOLK Stud Backpack: 4-col rarity tiles + studded Detail Card on right)
-- ====================================================================================================================
local PANELW = if PHONE then 372 else 258
local INV_W = if PHONE then W - 24 - PANELW - 14 else 588
local INV_COLS = if PHONE then 3 else 4
local INV_TILE = if PHONE then math.min(150, math.floor((INV_W - 20 - (INV_COLS - 1) * 12) / INV_COLS)) else 132
local invScroll = new("ScrollingFrame", {
	Name = "InvScroll", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 6), Size = UDim2.fromOffset(INV_W, H - 56),
	ScrollBarThickness = if PHONE then 10 else 6, ScrollBarImageColor3 = hex("9A9A9A"),
	BottomImage = "", TopImage = "", ZIndex = 2,
	ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(),
}, invView)
local invContent = new("Frame", { Name = "Content", BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(INV_W - 16, 10), ZIndex = 2 }, invScroll)

local invEmptyLbl = if PHONE
	then text(invView, "Empty", "No pets yet! Hatch an Egg!", INV_W / 2, 150, 22, 5, hex("667486"))
	else text(invView, "Empty", "No pets yet! Hatch an Egg in Featured or Eggs!", 294, 240, 22, 5, hex("667486"))
invEmptyLbl.Visible = false

-- Right Detail Card
local detX, detY, detW, detH = W - 24 - PANELW - 4, 10, PANELW, H - 64
shadow(invView, "DetCard", detX, detY, detW, detH, 16, 2)
local detCard = rect(invView, "DetCard", detX, detY, detW, detH, 16, 3, PAL.blue[3])
ink(detCard, 4)
local detFace = rect(detCard, "Face", 0, 0, detW, detH - 6, 15, 3)
local detGrad = grad(detFace, PAL.blue[1], PAL.blue[2])
studs(detFace, 48, 48, 0.72, 15, 3)
local detRarity: TextLabel, detName: TextLabel, detRays: ImageLabel, detStageHolder: Frame
local detDesc: TextLabel, detBonus: TextLabel, detCountLbl: TextLabel
local detEquipBtn: TextButton, detEquipLbl: TextLabel, detBestBtn: TextButton
local DET_PREV = 168
if not PHONE then
	detRarity = text(detCard, "Rarity", "COMMON", detW / 2, 26, 20, 5, WHITE)
	detName = text(detCard, "PetName", "BABY GHOST", detW / 2, 56, 26, 5, WHITE)
	detRays = rays(detCard, detW / 2, 174, 240, 4, WHITE, 0.2)
	detStageHolder = new("Frame", { Name = "Stage", BackgroundTransparency = 1, Position = UDim2.fromOffset(detW / 2 - 84, 92), Size = UDim2.fromOffset(168, 168), ZIndex = 5 }, detCard)
	detDesc = new("TextLabel", {
		Name = "Desc", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 15, TextColor3 = WHITE,
		TextWrapped = true, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(detW / 2, 268),
		Size = UDim2.fromOffset(detW - 24, 58), ZIndex = 5,
	}, detCard)
	new("UIStroke", { Thickness = 2.6, Color = BLACK, LineJoinMode = TEXT_JOIN }, detDesc)

	local detBonusBg = rect(detCard, "BonusBg", 14, 336, detW - 28, 54, 12, 4, BLACK)
	detBonusBg.BackgroundTransparency = 0.45
	ink(detBonusBg, 2.5)
	detBonus = new("TextLabel", {
		Name = "Bonus", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 15, TextColor3 = hex("FFE600"),
		TextWrapped = true, Size = UDim2.new(1, -12, 1, -8), Position = UDim2.fromOffset(6, 4), ZIndex = 5,
	}, detBonusBg)
	new("UIStroke", { Thickness = 2.5, Color = BLACK, LineJoinMode = TEXT_JOIN }, detBonus)

	detCountLbl = text(detCard, "Count", "OWNED: x1", detW / 2, 412, 18, 5, WHITE)
	detEquipBtn = makeButton(detCard, "EquipBtn", 14, 434, detW - 28, 66, 14, PAL.lime, 5)
	detEquipLbl = text(detEquipBtn, "Label", "EQUIP", (detW - 28) / 2, 30, 30, 6)
	detBestBtn = makeButton(detCard, "BestBtn", 14, 506, detW - 28, 42, 12, PAL.purple, 5)
	text(detBestBtn, "Label", "EQUIP BEST", (detW - 28) / 2, 19, 18, 6)
else
	-- phone detail card: name on top, preview on the left, description + bonus on the right, EQUIP | EQUIP BEST under it
	detRarity = text(detCard, "Rarity", "COMMON", detW / 2, 20, 18, 5, WHITE)
	detName = text(detCard, "PetName", "BABY GHOST", detW / 2, 46, 28, 5, WHITE)
	DET_PREV = 134
	detRays = rays(detCard, 12 + DET_PREV / 2, 66 + DET_PREV / 2, 200, 4, WHITE, 0.2)
	detStageHolder = new("Frame", { Name = "Stage", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 66), Size = UDim2.fromOffset(DET_PREV, DET_PREV), ZIndex = 5 }, detCard)
	local tx = 12 + DET_PREV + 8
	local tw = detW - tx - 12
	detDesc = new("TextLabel", {
		Name = "Desc", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 17, TextColor3 = WHITE,
		TextWrapped = true, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(tx, 64), Size = UDim2.fromOffset(tw, 64), ZIndex = 5,
	}, detCard)
	new("UIStroke", { Thickness = 2.6, Color = BLACK, LineJoinMode = TEXT_JOIN }, detDesc)
	new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 11 }, detDesc)
	local detBonusBg = rect(detCard, "BonusBg", tx, 134, tw, 66, 12, 4, BLACK)
	detBonusBg.BackgroundTransparency = 0.45
	ink(detBonusBg, 2.5)
	detBonus = new("TextLabel", {
		Name = "Bonus", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 17, TextColor3 = hex("FFE600"),
		TextWrapped = true, TextScaled = true, Size = UDim2.new(1, -12, 1, -8), Position = UDim2.fromOffset(6, 4), ZIndex = 5,
	}, detBonusBg)
	new("UIStroke", { Thickness = 2.5, Color = BLACK, LineJoinMode = TEXT_JOIN }, detBonus)
	new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 11 }, detBonus)
	detCountLbl = text(detCard, "Count", "OWNED: x1", 12 + DET_PREV / 2, 66 + DET_PREV + 8, 16, 5, WHITE)
	local by = detH - 6 - 12 - 56
	local bw = detW - 24 - 8
	local ew = math.floor(bw * 0.55)
	detEquipBtn = makeButton(detCard, "EquipBtn", 12, by, ew, 56, 14, PAL.lime, 5)
	detEquipLbl = text(detEquipBtn, "Label", "EQUIP", ew / 2, 25, 26, 6)
	detBestBtn = makeButton(detCard, "BestBtn", 12 + ew + 8, by, bw - ew, 56, 12, PAL.purple, 5)
	text(detBestBtn, "Label", "EQUIP BEST", (bw - ew) / 2, 25, 18, 6)
end
onClick(detBestBtn, function()
	remote:FireServer("EquipBest")
end)

-- ====================================================================================================================
-- VIEW 3: INDEX (All 20 Pets grouped by Egg, unlocked vs dark silhouette ???)
-- ====================================================================================================================
local idxScroll = new("ScrollingFrame", {
	Name = "IdxScroll", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 6), Size = UDim2.fromOffset(W - 24, H - 56),
	ScrollBarThickness = 6, ScrollBarImageColor3 = hex("9A9A9A"),
	BottomImage = "", TopImage = "", ZIndex = 2,
	ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(),
}, idxView)
local idxContent = new("Frame", { Name = "Content", BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(cw, 10), ZIndex = 2 }, idxScroll)

-- ====================================================================================================================
-- DRAMATIC 3D EGG CRACKING HATCH OVERLAY
-- ====================================================================================================================
local hatchOverlay = new("TextButton", {
	Name = "HatchOverlay", Size = UDim2.fromScale(1, 1), BackgroundColor3 = hex("0A0C16"), BackgroundTransparency = 0.14,
	Text = "", AutoButtonColor = false, Visible = false, ZIndex = 50,
}, gui)

local hatchRoot = new("Frame", {
	Name = "HatchRoot", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(880, 600), ZIndex = 51,
}, hatchOverlay)
local hatchFit = new("UIScale", { Name = "Fit", Scale = 1 }, hatchRoot)

local hatchRays = rays(hatchRoot, 440, 275, 580, 52, hex("FFE600"), 0.14)
local hatchBanner = text(hatchRoot, "Banner", "HATCHING EGG...", 440, 58, 44, 58, hex("FFE600"))

-- 3D Egg / Single Pet Reveal Stage
local hatchStage = new("Frame", {
	Name = "EggStage", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(440, 278), Size = UDim2.fromOffset(360, 360), ZIndex = 55,
}, hatchRoot)
local hatchStageScale = new("UIScale", { Scale = 1 }, hatchStage)

-- Multi-Hatch Grid (shown when hatching x3 or x10!)
local multiGrid = new("Frame", {
	Name = "MultiGrid", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(440, 290), Size = UDim2.fromOffset(820, 355), Visible = false, ZIndex = 56,
}, hatchRoot)

-- Single Reveal Info
local revealName = text(hatchRoot, "RevealName", "", 440, 440, 36, 58, WHITE)
local revealRarityPill = rect(hatchRoot, "RevealRarity", 440 - 90, 464, 180, 32, 12, 57, RARITY_COL.Legendary)
ink(revealRarityPill, 3)
local revealRarityTxt = text(revealRarityPill, "Label", "LEGENDARY", 90, 15, 19, 58, WHITE)
revealRarityPill.Visible = false
local revealBonus = text(hatchRoot, "RevealBonus", "", 440, 512, 21, 58, hex("8CFF00"))

-- Bottom Action Row inside Hatch Overlay
local ovRow = new("Frame", {
	Name = "Buttons", BackgroundTransparency = 1,
	Position = UDim2.fromOffset(140, 540), Size = UDim2.fromOffset(600, 62), Visible = false, ZIndex = 60,
}, hatchRoot)
local ovEquipB = makeButton(ovRow, "EquipNow", 0, 0, 188, 58, 14, PAL.purple, 60)
local ovEquipL = text(ovEquipB, "Label", "EQUIP NOW", 94, 27, 23, 61)
local ovAgainB = makeButton(ovRow, "HatchAgain", 206, 0, 196, 58, 14, PAL.gold, 60)
local ovAgainL = text(ovAgainB, "Label", "HATCH AGAIN", 98, 27, 22, 61)
local ovOkB = makeButton(ovRow, "Continue", 420, 0, 180, 58, 14, PAL.lime, 60)
text(ovOkB, "Label", "CONTINUE", 90, 27, 25, 61)

-- Flash Frame over entire Hatch Overlay
local hatchFlash = new("Frame", {
	Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, ZIndex = 80,
}, hatchOverlay)

-- ====================================================================================================================
-- STATE & REFRESH
-- ====================================================================================================================
local activeTab = "Featured"
local selectedPetId: string = C.Pets[1].id
local detModel: Model? = nil
local isHatching = false
local revealSpinModel: Model? = nil
local lastHatchEggId = "Spirit"
local lastHatchCount = 1
local lastSinglePetId: string? = nil

local function eqPet(): string
	local v = player:GetAttribute("Eq_Pet")
	return if typeof(v) == "string" then v else ""
end

local function refreshGemsAndPity()
	local gems = player:GetAttribute("Gems") or 0
	gemsLabel.Text = C.comma(gems)
	local pity = player:GetAttribute("PetPity") or 0
	pityCountLabel.Text = string.format("%d/%d", pity, C.PetPityTarget)
	for _, hb in hatchButtons do
		local ok = (not isHatching) and (gems >= hb.cost)
		setBtnPal(hb.btn, if ok then hb.pal else PAL.grey)
		hb.btn:SetAttribute("Enabled", ok)
	end
end

local function refreshDetailCard()
	local pet = C.PetById[selectedPetId] or C.Pets[1]
	local pal = RARITY_PAL[pet.rarity] or PAL.blue
	detCard.BackgroundColor3 = pal[3]
	detGrad.Color = ColorSequence.new(pal[1], pal[2])
	detRarity.Text = string.upper(pet.rarity)
	detRarity.TextColor3 = pal[1]:Lerp(WHITE, 0.3)
	detName.Text = pet.name
	detRays.ImageColor3 = pal[1]:Lerp(WHITE, 0.45)
	detDesc.Text = pet.desc
	detBonus.Text = pet.bonusText

	for _, ch in detStageHolder:GetChildren() do
		ch:Destroy()
	end
	local _, m = buildViewport(detStageHolder, pet.model, 0, 0, DET_PREV, DET_PREV, 5, Vector3.new(0.24, 0.16, -1), 1.05, false)
	detModel = m

	local cnt = C.petCount(player, pet.id)
	local isEq = eqPet() == pet.id
	detCountLbl.Text = if cnt > 0 then ("OWNED: x" .. cnt) else "NOT OWNED"
	if isEq then
		setBtnPal(detEquipBtn, PAL.red)
		detEquipLbl.Text = "UNEQUIP"
		setShadowText(detEquipBtn, "Label", "UNEQUIP")
		detEquipBtn:SetAttribute("Enabled", true)
	elseif cnt > 0 then
		setBtnPal(detEquipBtn, PAL.lime)
		setShadowText(detEquipBtn, "Label", "EQUIP")
		detEquipBtn:SetAttribute("Enabled", true)
	else
		setBtnPal(detEquipBtn, PAL.grey)
		setShadowText(detEquipBtn, "Label", "LOCKED")
		detEquipBtn:SetAttribute("Enabled", false)
	end
end

local function rebuildInventory()
	for _, ch in invContent:GetChildren() do
		ch:Destroy()
	end
	local ownedList = {}
	for _, p in C.Pets do
		local cnt = C.petCount(player, p.id)
		if cnt > 0 then
			table.insert(ownedList, { pet = p, count = cnt })
		end
	end
	table.sort(ownedList, function(a, b)
		return (a.pet.power or 0) > (b.pet.power or 0)
	end)

	invEmptyLbl.Visible = #ownedList == 0
	if #ownedList > 0 and C.petCount(player, selectedPetId) == 0 then
		selectedPetId = ownedList[1].pet.id
	end

	local eq = eqPet()
	local tileSz, gap = INV_TILE, 12
	for i, entry in ownedList do
		local p = entry.pet
		local pal = RARITY_PAL[p.rarity] or PAL.blue
		local col = (i - 1) % INV_COLS
		local row = math.floor((i - 1) / INV_COLS)
		local tx, ty = col * (tileSz + gap), row * (tileSz + gap)

		shadow(invContent, "S_" .. p.id, tx, ty, tileSz, tileSz, 14, 1)
		local tile = makeButton(invContent, "T_" .. p.id, tx, ty, tileSz, tileSz, 14, pal, 3, { lip = 5, studs = 0.72 })
		if selectedPetId == p.id then
			local ol = tile:FindFirstChild("Outline") :: UIStroke?
			if ol then
				ol.Color = hex("FFE600")
				ol.Thickness = 6
			end
		end
		buildViewport(tile, p.model, 14, 16, tileSz - 28, tileSz - 42, 4, Vector3.new(0.25, 0.16, -1), 1.08, false)
		text(tile, "Rarity", string.upper(p.rarity), 8, 14, if PHONE then 14 else 12, 5, pal[1]:Lerp(WHITE, 0.35), "left")
		text(tile, "Name", p.name, tileSz / 2, tileSz - 18, if PHONE then 16 else 13, 5, WHITE)
		if entry.count > 1 then
			text(tile, "Cnt", "x" .. entry.count, tileSz - 8, 14, if PHONE then 16 else 13, 6, hex("FFE600"), "right")
		end
		if eq == p.id then
			local eTag = rect(tile, "EqTag", tileSz - 36, -6, 40, 24, 8, 7)
			grad(eTag, PAL.lime[1], PAL.lime[2])
			ink(eTag, 3)
			text(eTag, "E", "E", 20, 12, 16, 8)
		end
		onClick(tile, function()
			selectedPetId = p.id
			rebuildInventory()
		end)
	end
	local rows = math.max(1, math.ceil(#ownedList / INV_COLS))
	local totalH = rows * (tileSz + gap) + 12
	invContent.Size = UDim2.fromOffset(INV_W - 16, totalH)
	invScroll.CanvasSize = UDim2.fromOffset(0, totalH + 10)
	refreshDetailCard()
end

local function rebuildIndex()
	for _, ch in idxContent:GetChildren() do
		ch:Destroy()
	end
	local iy = 0
	local totalFound = 0
	for _, p in C.Pets do
		if C.ownsPet(player, p.id) then
			totalFound += 1
		end
	end
	text(idxContent, "IdxHead", string.format("PET INDEX  (%d / %d DISCOVERED)", totalFound, #C.Pets), cw / 2, iy + 20, 30, 3)
	rect(idxContent, "IdxLine", 0, iy + 42, cw, 3, 2, 2, hex("D6D6D6"))
	iy += 56

	for _, egg in C.PetEggs do
		local pal = PAL[egg.color] or PAL.blue
		local foundInEgg = 0
		for _, pid in egg.pets do
			if C.ownsPet(player, pid) then
				foundInEgg += 1
			end
		end

		-- Left Egg Banner Card
		local cardW, rowH = 152, 142
		shadow(idxContent, "EC_" .. egg.id, 0, iy, cardW, rowH, 14, 1)
		local ec = rect(idxContent, "EC_" .. egg.id, 0, iy, cardW, rowH, 14, 2, pal[3])
		ink(ec, 4)
		local ef = rect(ec, "Face", 0, 0, cardW, rowH - 5, 13, 2)
		grad(ef, pal[1], pal[2])
		studs(ef, 48, 48, 0.72, 13, 2)
		text(ec, "Title", egg.name:upper(), cardW / 2, 20, 17, 5, WHITE)
		sticker(ec, "EggArt", egg.icon, cardW / 2, 74, 72, 4)
		text(ec, "Prog", string.format("%d / %d", foundInEgg, #egg.pets), cardW / 2, 122, 18, 5, hex("FFE600"))

		-- 5 Pet Tiles right of the Egg Card
		local tileW, gap = 128, 8
		for k, pid in egg.pets do
			local p = C.PetById[pid]
			if p then
				local owned = C.ownsPet(player, p.id)
				local ppal = RARITY_PAL[p.rarity] or PAL.blue
				local tx = cardW + 12 + (k - 1) * (tileW + gap)
				shadow(idxContent, "IS_" .. p.id, tx, iy, tileW, rowH, 14, 1)
				local t = rect(idxContent, "IT_" .. p.id, tx, iy, tileW, rowH, 14, 2, ppal[3])
				ink(t, 3.5)
				local tf = rect(t, "Face", 0, 0, tileW, rowH - 5, 13, 2)
				grad(tf, ppal[1], ppal[2])
				studs(tf, 48, 48, 0.72, 13, 2)
				buildViewport(t, p.model, 14, 16, tileW - 28, 84, 4, Vector3.new(0.25, 0.16, -1), 1.08, not owned)
				text(t, "Rar", string.upper(p.rarity), 8, 13, if PHONE then 13 else 11, 5, ppal[1]:Lerp(WHITE, 0.4), "left")
				text(t, "Ch", p.chance .. "%", tileW - 8, 13, if PHONE then 14 else 12, 5, WHITE, "right")
				text(t, "Nm", if owned then p.name else "???", tileW / 2, rowH - 22, if PHONE then 16 else 13, 5, if owned then WHITE else hex("DDDDDD"))
			end
		end
		iy += rowH + 14
	end
	idxContent.Size = UDim2.fromOffset(cw, iy)
	idxScroll.CanvasSize = UDim2.fromOffset(0, iy + 14)
end

local function switchTab(tabId: string)
	activeTab = tabId
	for id, b in tabButtons do
		local ol = b:FindFirstChild("Outline") :: UIStroke?
		if ol then
			ol.Color = if id == tabId then hex("FFE600") else BLACK
			ol.Thickness = if id == tabId then 5 else 4
		end
	end
	if tabId == "Featured" or tabId == "Eggs" then
		shopScroll.Visible = true
		invView.Visible = false
		idxView.Visible = false
		local targetY = if tabId == "Eggs" then eggsSectionY else 0
		TweenService:Create(shopScroll, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CanvasPosition = Vector2.new(0, targetY),
		}):Play()
	elseif tabId == "Pets" then
		shopScroll.Visible = false
		invView.Visible = true
		idxView.Visible = false
		rebuildInventory()
	elseif tabId == "Index" then
		shopScroll.Visible = false
		invView.Visible = false
		idxView.Visible = true
		rebuildIndex()
	end
end

for _, td in tabDefs do
	onClick(tabButtons[td.id], function()
		switchTab(td.id)
	end)
end

onClick(detEquipBtn, function()
	local pet = C.PetById[selectedPetId]
	if not pet then
		return
	end
	if eqPet() == pet.id then
		remote:FireServer("Unequip")
	else
		remote:FireServer("Equip", pet.id)
	end
end)

-- ====================================================================================================================
-- DRAMATIC 3D EGG CRACKING HATCH ANIMATION
-- ====================================================================================================================
local function updateOverlayButtons()
	local egg = C.PetEggById[lastHatchEggId] or C.PetEggs[1]
	local cost = if lastHatchCount == 10 then egg.price10 elseif lastHatchCount == 3 then egg.price3 else egg.price
	local gems = player:GetAttribute("Gems") or 0
	local canAgain = gems >= cost
	ovAgainL.Text = if lastHatchCount > 1 then string.format("HATCH x%d", lastHatchCount) else ("HATCH " .. C.comma(cost))
	if SPIRIT_ROBUX and SPIRIT_ROBUX.egg == egg.id then
		-- Robux egg: "again" opens the purchase prompt for the same pack
		local price = 0
		for _, pk in SPIRIT_ROBUX.packs do
			if pk.count == lastHatchCount then
				price = pk.price
			end
		end
		canAgain = price > 0
		ovAgainL.Text = "x" .. lastHatchCount .. "  " .. ROBUX .. " " .. C.comma(price)
	end
	setBtnPal(ovAgainB, if canAgain then PAL.gold else PAL.grey)
	ovAgainB:SetAttribute("Enabled", canAgain)

	if lastSinglePetId then
		local isEq = eqPet() == lastSinglePetId
		ovEquipL.Text = if isEq then "EQUIPPED ✓" else "EQUIP NOW"
		setBtnPal(ovEquipB, if isEq then PAL.green else PAL.purple)
		ovEquipB:SetAttribute("Enabled", not isEq)
	else
		ovEquipL.Text = "EQUIP BEST"
		setBtnPal(ovEquipB, PAL.purple)
		ovEquipB:SetAttribute("Enabled", true)
	end
end

local function playHatchAnimation(eggId: string, results: { any }, totalRefund: number)
	local egg = C.PetEggById[eggId] or C.PetEggs[1]
	if #results == 0 then
		isHatching = false
		refreshGemsAndPity()
		return
	end

	isHatching = true
	lastHatchEggId = egg.id
	lastHatchCount = #results
	lastSinglePetId = if #results == 1 then results[1].id else nil
	revealSpinModel = nil

	-- Find highest rarity hatched to tint rays & flash!
	local bestRarity = "Common"
	local anyPity = false
	for _, r in results do
		local p = C.PetById[r.id]
		if p and (RARITY_RANK[p.rarity] or 0) > (RARITY_RANK[bestRarity] or 0) then
			bestRarity = p.rarity
		end
		if r.pityHit then
			anyPity = true
		end
	end
	local bestCol = RARITY_COL[bestRarity] or hex("FFE600")

	-- Reset overlay
	hatchOverlay.Visible = true
	multiGrid.Visible = false
	hatchStage.Visible = true
	ovRow.Visible = false
	revealRarityPill.Visible = false
	setShadowText(hatchRoot, "Banner", "HATCHING " .. egg.name:upper() .. "...")
	hatchBanner.TextColor3 = hex("FFE600")
	setShadowText(hatchRoot, "RevealName", "")
	revealBonus.Text = ""
	hatchRays.ImageColor3 = hex("FFE600")
	hatchFlash.BackgroundTransparency = 1
	hatchStage.Rotation = 0
	for _, ch in hatchStage:GetChildren() do
		if ch.Name ~= "UIScale" then
			ch:Destroy()
		end
	end

	-- Phase 1: Drop 3D Classic Studded Egg with bounce
	local _, eggM = buildViewport(hatchStage, egg.model, 0, 0, 360, 360, 55, Vector3.new(0.24, 0.18, -1), 1.05, false)
	hatchStageScale.Scale = 0.25
	hatchStage.Position = UDim2.fromOffset(440, 140)
	Sounds.play("Whoosh", { volume = 0.65 })
	TweenService:Create(hatchStageScale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(hatchStage, TweenInfo.new(0.32, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(440, 278) }):Play()
	task.wait(0.34)

	-- Phase 2: Escalating Wiggle & Shake (faster + wider + rising pitch!)
	local wiggles = {
		{ rot = -16, dur = 0.15, pitch = 0.88, sc = 1.04 },
		{ rot = 18, dur = 0.14, pitch = 1.00, sc = 1.06 },
		{ rot = -22, dur = 0.12, pitch = 1.14, sc = 1.09 },
		{ rot = 24, dur = 0.11, pitch = 1.28, sc = 1.12 },
		{ rot = -26, dur = 0.09, pitch = 1.44, sc = 1.16 },
		{ rot = 28, dur = 0.08, pitch = 1.60, sc = 1.20 },
		{ rot = 0, dur = 0.07, pitch = 1.80, sc = 1.26 },
	}
	for _, w in wiggles do
		Sounds.play("Click", { pitch = w.pitch, volume = 0.95 })
		TweenService:Create(hatchStage, TweenInfo.new(w.dur, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Rotation = w.rot }):Play()
		TweenService:Create(hatchStageScale, TweenInfo.new(w.dur, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Scale = w.sc }):Play()
		task.wait(w.dur)
	end

	-- Phase 3: 3D SHELL CRACK SPLIT OPEN! (TopShell flies up & tilts, BottomShell drops down!)
	Sounds.play("Whoosh", { pitch = 1.35, volume = 0.8 })
	if eggM and eggM.Parent then
		local topShell = eggM:FindFirstChild("TopShell") :: Model?
		local botShell = eggM:FindFirstChild("BottomShell") :: Model?
		if topShell and botShell then
			local top0 = topShell:GetPivot()
			local bot0 = botShell:GetPivot()
			local tStart = os.clock()
			local dur = 0.24
			while os.clock() - tStart < dur do
				local a = math.clamp((os.clock() - tStart) / dur, 0, 1)
				local ease = 1 - (1 - a) ^ 3
				topShell:PivotTo(top0 * CFrame.new(0, ease * 1.45, ease * 0.25) * CFrame.Angles(-ease * 0.65, ease * 0.35, ease * 0.2))
				botShell:PivotTo(bot0 * CFrame.new(0, -ease * 0.95, 0) * CFrame.Angles(ease * 0.3, -ease * 0.2, 0))
				RunService.RenderStepped:Wait()
			end
		end
	end

	-- Blazing Rarity Flash + Fanfare!
	hatchFlash.BackgroundColor3 = bestCol:Lerp(WHITE, 0.52)
	hatchFlash.BackgroundTransparency = 0
	hatchRays.ImageColor3 = bestCol
	if bestRarity == "Legendary" or bestRarity == "Epic" then
		Sounds.play("Fanfare")
	else
		Sounds.play("Upgrade")
	end

	-- Phase 4: Reveal Single 3D Pet OR Multi-Hatch Studded Grid!
	for _, ch in hatchStage:GetChildren() do
		if ch.Name ~= "UIScale" then
			ch:Destroy()
		end
	end
	hatchStage.Rotation = 0
	hatchStageScale.Scale = 0.55

	if #results == 1 then
		local r = results[1]
		local pet = C.PetById[r.id]
		selectedPetId = r.id
		multiGrid.Visible = false
		hatchStage.Visible = true
		local _, petM = buildViewport(hatchStage, pet.model, 0, 0, 360, 360, 55, Vector3.new(0.20, 0.14, -1), 1.0, false)
		revealSpinModel = petM
		TweenService:Create(hatchStageScale, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

		local topStr = if r.pityHit then "★ GUARANTEED EPIC+ PITY! ★"
			elseif r.isNew then "✨ NEW PET UNLOCKED! ✨"
			else string.format("DUPLICATE!  +%s GEMS BACK", C.comma(r.refund))
		setShadowText(hatchRoot, "Banner", topStr)
		hatchBanner.TextColor3 = if r.isNew or r.pityHit then hex("FFE600") else hex("FFA200")
		setShadowText(hatchRoot, "RevealName", pet.name:upper())
		revealRarityPill.Visible = true
		revealRarityPill.BackgroundColor3 = RARITY_COL[pet.rarity] or hex("FFE600")
		revealRarityTxt.Text = string.upper(pet.rarity)
		revealBonus.Text = pet.bonusText
	else
		hatchStage.Visible = false
		multiGrid.Visible = true
		for _, ch in multiGrid:GetChildren() do
			ch:Destroy()
		end
		local n = #results
		-- more than 10 eggs (Robux 50-pack): one tile per pet type with a xN count, so it fits on the screen
		local shown = results
		if n > 10 then
			local byId: { [string]: any } = {}
			shown = {}
			for _, r in results do
				local g = byId[r.id]
				if not g then
					g = { id = r.id, isNew = false, refund = 0, count = 0 }
					byId[r.id] = g
					table.insert(shown, g)
				end
				g.count += 1
				g.isNew = g.isNew or r.isNew
				g.refund += r.refund
			end
			table.sort(shown, function(x, y)
				local px, py = C.PetById[x.id], C.PetById[y.id]
				return (px and RARITY_RANK[px.rarity] or 0) > (py and RARITY_RANK[py.rarity] or 0)
			end)
		end
		local sn = #shown
		local cols = if sn <= 3 then sn else 5
		local rows = math.ceil(sn / cols)
		local tileW = if sn <= 3 then 210 else 150
		local tileH = if sn <= 3 then 240 else 166
		local gap = 14
		local totalW = cols * tileW + (cols - 1) * gap
		local totalH = rows * tileH + (rows - 1) * gap
		local ox = math.floor((820 - totalW) / 2)
		local oy = math.floor((355 - totalH) / 2)

		for i, r in shown do
			local p = C.PetById[r.id]
			if p then
				local pal = RARITY_PAL[p.rarity] or PAL.blue
				local colIdx = (i - 1) % cols
				local rowIdx = math.floor((i - 1) / cols)
				local tx = ox + colIdx * (tileW + gap)
				local ty = oy + rowIdx * (tileH + gap)
				shadow(multiGrid, "MS_" .. i, tx, ty, tileW, tileH, 14, 56)
				local t = rect(multiGrid, "MT_" .. i, tx, ty, tileW, tileH, 14, 57, pal[3])
				ink(t, 3.5)
				local tf = rect(t, "Face", 0, 0, tileW, tileH - 5, 13, 57)
				grad(tf, pal[1], pal[2])
				studs(tf, 48, 48, 0.72, 13, 57)
				if p.rarity == "Epic" or p.rarity == "Legendary" then
					rays(t, tileW / 2, tileH * 0.44, tileW * 1.1, 57, WHITE, 0.25)
				end
				buildViewport(t, p.model, 10, 18, tileW - 20, tileH - 64, 58, Vector3.new(0.25, 0.16, -1), 1.08, false)
				text(t, "Rar", string.upper(p.rarity), tileW / 2, tileH - 36, if sn <= 3 then 16 else 12, 59, pal[1]:Lerp(WHITE, 0.4))
				text(t, "Nm", p.name, tileW / 2, tileH - 16, if sn <= 3 then 18 else 14, 59, WHITE)
				if r.count then
					text(t, "Cnt", "x" .. r.count, 8, 14, 26, 61, hex("FFE600"), "left")
				end
				if r.isNew then
					local nw = rect(t, "NewTag", tileW - 56, -8, 60, 22, 8, 60, hex("FFE600"))
					ink(nw, 2.5)
					text(nw, "Txt", "NEW!", 30, 11, 13, 61, WHITE)
				elseif r.refund > 0 then
					text(t, "Ref", "+" .. r.refund .. "💎", tileW - 6, 12, 13, 60, hex("00E5FF"), "right")
				end
			end
		end

		local headerStr = if anyPity then ("★ PITY HIT!  " .. n .. " PETS HATCHED! ★") else ("✨ " .. n .. " PETS HATCHED! ✨")
		setShadowText(hatchRoot, "Banner", headerStr)
		hatchBanner.TextColor3 = hex("FFE600")
		setShadowText(hatchRoot, "RevealName", "")
		revealRarityPill.Visible = false
		revealBonus.Text = if totalRefund > 0 then ("Duplicate Refund: +" .. C.comma(totalRefund) .. " Gems returned!") else "All brand-new pets unlocked!"
	end

	TweenService:Create(hatchFlash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	ovRow.Visible = true
	isHatching = false
	updateOverlayButtons()
	refreshGemsAndPity()
	if activeTab == "Pets" then
		rebuildInventory()
	elseif activeTab == "Index" then
		rebuildIndex()
	end
end

function triggerHatch(eggId: string, count: number)
	if isHatching then
		return
	end
	-- Robux egg (Spirit): open Roblox's purchase prompt; the server hatches after the payment (ProcessReceipt)
	if SPIRIT_ROBUX and SPIRIT_ROBUX.egg == eggId then
		local sr = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("RobuxStore") :: RemoteEvent?
		if sr then
			sr:FireServer("BuyEgg", count)
		end
		return
	end
	isHatching = true
	refreshGemsAndPity()
	remote:FireServer("Hatch", eggId, count)
	task.delay(2.5, function()
		if isHatching and not hatchOverlay.Visible then
			isHatching = false
			refreshGemsAndPity()
		end
	end)
end

-- Button Wiring ------------------------------------------------------------------------------------------------------
local function setBlur(on: boolean)
	local b = Lighting:FindFirstChild("FolkPetBlur") :: BlurEffect?
	if not b then
		b = Instance.new("BlurEffect")
		b.Name = "FolkPetBlur"
		b.Size = 0
		b.Parent = Lighting
	end
	TweenService:Create(b :: BlurEffect, TweenInfo.new(0.18), { Size = if on then 10 else 0 }):Play()
end

local function closeWindow()
	if isHatching then
		return
	end
	hatchOverlay.Visible = false
	revealSpinModel = nil
	gui.Enabled = false
	setBlur(false)
end

onClick(closeB, closeWindow)
dim.Activated:Connect(closeWindow)

onClick(ovEquipB, function()
	if lastSinglePetId then
		remote:FireServer("Equip", lastSinglePetId)
	else
		remote:FireServer("EquipBest")
	end
end)
onClick(ovAgainB, function()
	if not isHatching then
		ovRow.Visible = false
		triggerHatch(lastHatchEggId, lastHatchCount)
	end
end)
onClick(ovOkB, function()
	hatchOverlay.Visible = false
	revealSpinModel = nil
	refreshGemsAndPity()
end)

UserInputService.InputBegan:Connect(function(input, gp)
	if gp or not gui.Enabled or isHatching then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape then
		if hatchOverlay.Visible then
			hatchOverlay.Visible = false
			revealSpinModel = nil
		else
			closeWindow()
		end
	end
end)

-- Remote & Attribute Events ------------------------------------------------------------------------------------------
-- ====================================================================================================================
-- NOT ENOUGH GEMS -> GEM PACK OFFER (2026-11-30, made by Claude)
-- The server sends "needGems" (cost, free gems) when an egg can't be paid. We offer the SMALLEST gem pack that covers
-- the missing gems (the biggest one if none does). BUY = the normal Robux Store purchase (RobuxStore "BuyProduct"),
-- so MarketplaceServer's ProcessReceipt grants the gems; the Gems attribute change then refreshes this window.
-- ====================================================================================================================
local storeRemote = RS:WaitForChild("Remotes"):WaitForChild("RobuxStore", 10) :: RemoteEvent?
local OFFER_W, OFFER_H = 440, 330
local offerOverlay = new("TextButton", {
	Name = "GemOffer", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.45,
	Text = "", AutoButtonColor = false, Visible = false, ZIndex = 80,
}, gui)
local offerRoot = new("Frame", {
	Name = "OfferRoot", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(OFFER_W, OFFER_H), ZIndex = 81,
}, offerOverlay)
local offerFit = new("UIScale", { Name = "Fit", Scale = 1 }, offerRoot)
local offerPop = new("UIScale", { Name = "Pop", Scale = 1 }, offerRoot)
shadow(offerRoot, "Card", -2, 4, OFFER_W + 4, OFFER_H + 4, 16, 81)
local offerCard = rect(offerRoot, "Card", 0, 0, OFFER_W, OFFER_H, 14, 82, WHITE)
ink(offerCard, 4)
studs(offerCard, 50, 46, 0.8, 12, 82)
-- title ribbon breaking out of the top border
local offerRibbon = rect(offerRoot, "Ribbon", 60, -24, OFFER_W - 120, 50, 14, 84)
grad(offerRibbon, PAL.red[1], PAL.red[2])
ink(offerRibbon, 4)
studs(offerRibbon, 48, 48, 0.62, 13, 84)
text(offerRibbon, "Title", "NOT ENOUGH GEMS!", (OFFER_W - 120) / 2, 25, 26, 86)
local offerNeed = text(offerRoot, "Need", "", OFFER_W / 2, 50, 20, 86, hex("0A6CFF"))
local offerRays = rays(offerRoot, 120, 150, 210, 83, hex("2FD0FF"), 0.35)
local offerIcon = art(offerRoot, "PackIcon", "", 120, 150, 140, 85)
local offerPack = text(offerRoot, "Pack", "", 300, 118, 30, 86, WHITE)
local offerBadge = text(offerRoot, "Badge", "BEST FIT!", 300, 160, 18, 86, hex("FFE600"))
local offerPrice = text(offerRoot, "Price", "", 300, 192, 24, 86, hex("12E600"))
local offerBuy = makeButton(offerRoot, "Buy", 40, 236, 220, 64, 14, PAL.green, 86)
local offerBuyText = text(offerBuy, "Label", "BUY", 110, 29, 28, 90)
local offerNo = makeButton(offerRoot, "NoThanks", 276, 244, 124, 52, 12, PAL.grey, 86)
text(offerNo, "Label", "No thanks", 62, 23, 17, 90)
local offerPick: any = nil

local function gemPacks(): { any }
	local list = {}
	for _, pr in (C.Robux and C.Robux.Products) or {} do
		if typeof(pr.gems) == "number" and pr.gems > 0 then
			table.insert(list, pr)
		end
	end
	table.sort(list, function(x, y)
		return x.gems < y.gems
	end)
	return list
end
local function closeOffer()
	offerOverlay.Visible = false
end
local function showGemOffer(cost: number, free: number)
	local packs = gemPacks()
	if #packs == 0 or not storeRemote then
		return
	end
	local need = math.max(1, cost - free)
	local pick = packs[#packs]
	for _, pr in packs do
		if pr.gems >= need then
			pick = pr
			break
		end
	end
	offerPick = pick
	offerNeed.Text = "You need " .. C.comma(need) .. " more Gems for this egg"
	offerIcon.Image = pick.icon or ""
	setShadowText(offerRoot, "Pack", C.comma(pick.gems) .. " Gems")
	offerBadge.Text = if pick.gems >= need then "BEST FIT!" else "BIGGEST PACK"
	offerPrice.Text = "R$ " .. C.comma(pick.price or 0)
	setShadowText(offerBuy, "Label", "BUY  R$ " .. C.comma(pick.price or 0))
	offerFit.Scale = math.min(math.max(0.55, fitScale.Scale * (if PHONE then 1.15 else 1)), workspace.CurrentCamera.ViewportSize.Y * 0.86 / (OFFER_H + 30))
	offerOverlay.Visible = true
	offerPop.Scale = 0.8
	TweenService:Create(offerPop, BACK, { Scale = 1 }):Play()
	Sounds.play("Whoosh", { volume = 0.5 })
end
onClick(offerBuy, function()
	if offerPick and storeRemote then
		storeRemote:FireServer("BuyProduct", offerPick.id)
	end
	closeOffer()
end)
onClick(offerNo, closeOffer)
offerOverlay.Activated:Connect(closeOffer)

-- GIFT PICKER (2026-11-30): pick a player in this server, then Roblox's prompt for the "Gift: Spirit Egg xN" product
local GIFT_W, GIFT_H = 440, 360
local giftOverlay = new("TextButton", {
	Name = "GiftPicker", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.45,
	Text = "", AutoButtonColor = false, Visible = false, ZIndex = 80,
}, gui)
local giftRoot = new("Frame", {
	Name = "GiftRoot", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(GIFT_W, GIFT_H), ZIndex = 81,
}, giftOverlay)
local giftFit = new("UIScale", { Name = "Fit", Scale = 1 }, giftRoot)
shadow(giftRoot, "Card", -2, 4, GIFT_W + 4, GIFT_H + 4, 16, 81)
local giftCard = rect(giftRoot, "Card", 0, 0, GIFT_W, GIFT_H, 14, 82, WHITE)
ink(giftCard, 4)
studs(giftCard, 50, 46, 0.8, 12, 82)
local giftRibbon = rect(giftRoot, "Ribbon", 60, -24, GIFT_W - 120, 50, 14, 84)
grad(giftRibbon, PAL.purple[1], PAL.purple[2])
ink(giftRibbon, 4)
studs(giftRibbon, 48, 48, 0.62, 13, 84)
local giftTitle = text(giftRibbon, "Title", "GIFT EGGS", (GIFT_W - 120) / 2, 25, 26, 86)
text(giftRoot, "Hint", "Who gets the eggs?", GIFT_W / 2, 50, 20, 86, hex("8A00F0"))
local giftList = new("ScrollingFrame", {
	Name = "List", Position = UDim2.fromOffset(24, 74), Size = UDim2.fromOffset(GIFT_W - 48, GIFT_H - 150),
	BackgroundTransparency = 1, ScrollBarThickness = 6, ScrollBarImageColor3 = hex("8A00F0"), CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 85,
}, giftRoot)
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.Name }, giftList)
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 12) }, giftList)
local giftEmpty = text(giftRoot, "Empty", "No other players in this server", GIFT_W / 2, 150, 18, 86, hex("667486"))
local giftCancel = makeButton(giftRoot, "Cancel", GIFT_W / 2 - 70, GIFT_H - 66, 140, 50, 12, PAL.grey, 86)
text(giftCancel, "Label", "Cancel", 70, 22, 19, 90)
onClick(giftCancel, function()
	giftOverlay.Visible = false
end)
giftOverlay.Activated:Connect(function()
	giftOverlay.Visible = false
end)
openGiftPicker = function(count: number)
	for _, c in giftList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local pk = nil
	for _, x in (SPIRIT_ROBUX and SPIRIT_ROBUX.packs) or {} do
		if x.count == count then
			pk = x
		end
	end
	setShadowText(giftRibbon, "Title", "GIFT " .. count .. (if count == 1 then " EGG" else " EGGS") .. "  " .. ROBUX .. " " .. C.comma(pk and pk.price or 0))
	local n = 0
	for _, p in Players:GetPlayers() do
		if p ~= player then
			n += 1
			local row = makeButton(giftList, p.Name, 0, 0, GIFT_W - 70, 52, 12, PAL.cyan, 86)
			row.AnchorPoint = Vector2.zero
			row.Position = UDim2.new()
			local thumb = new("ImageLabel", { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(6, 3), BackgroundColor3 = hex("0A3A6A"), ZIndex = 88 }, row)
			round(thumb, 8)
			task.spawn(function()
				local ok, img = pcall(Players.GetUserThumbnailAsync, Players, p.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
				if ok then
					thumb.Image = img
				end
			end)
			text(row, "Name", p.DisplayName .. "  @" .. p.Name, 56, 23, 18, 88, WHITE, "left")
			onClick(row, function()
				giftOverlay.Visible = false
				if storeRemote then
					storeRemote:FireServer("GiftEgg", count, p.UserId)
				end
			end)
		end
	end
	giftEmpty.Visible = n == 0
	giftFit.Scale = math.min(math.max(0.55, fitScale.Scale * (if PHONE then 1.15 else 1)), workspace.CurrentCamera.ViewportSize.Y * 0.86 / (GIFT_H + 30))
	giftOverlay.Visible = true
	Sounds.play("Whoosh", { volume = 0.5 })
end

remote.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any)
	if kind == "open" then
		Sounds.play("Whoosh", { volume = 0.6 })
		hatchOverlay.Visible = false
		gui.Enabled = true
		setBlur(true)
		stagePop.Scale = 0.85
		TweenService:Create(stagePop, BACK, { Scale = 1 }):Play()
		switchTab("Featured")
		refreshGemsAndPity()
	elseif kind == "needGems" and typeof(a) == "number" and typeof(b) == "number" then
		isHatching = false
		showGemOffer(a, b)
	elseif kind == "hatched" and typeof(a) == "string" and typeof(b) == "table" then
		gui.Enabled = true
		setBlur(true)
		task.spawn(playHatchAnimation, a, b, if typeof(c) == "number" then c else 0)
	end
end)

local function liveRefresh()
	if not gui.Enabled then
		return
	end
	refreshGemsAndPity()
	if hatchOverlay.Visible then
		updateOverlayButtons()
	end
	if activeTab == "Pets" then
		rebuildInventory()
	elseif activeTab == "Index" then
		rebuildIndex()
	end
end
player:GetAttributeChangedSignal("Gems"):Connect(liveRefresh)
player:GetAttributeChangedSignal("PetsOwned"):Connect(liveRefresh)
player:GetAttributeChangedSignal("Eq_Pet"):Connect(liveRefresh)
player:GetAttributeChangedSignal("PetPity"):Connect(liveRefresh)

-- Live Animations (Spinning Light Rays, Rainbow Border, 3D Egg Bobbing, 3D Reveal Spin) ------------------------------
RunService.RenderStepped:Connect(function(dt: number)
	if not gui.Enabled then
		return
	end
	local now = os.clock()
	for _, r in spinningRays do
		if r.Parent then
			r.Rotation = (r.Rotation + dt * 22) % 360
		end
	end
	for _, g in rainbowStrokes do
		if g.Parent then
			g.Rotation = (g.Rotation + dt * 45) % 360
		end
	end
	for _, bm in bobModels do
		if bm.model.Parent then
			local bob = math.sin(now * bm.speed * 1.8 + bm.phase) * 0.08
			local sway = math.sin(now * bm.speed + bm.phase) * 0.32
			bm.model:PivotTo(CFrame.new(0, bob, 0) * CFrame.Angles(0, sway, 0))
		end
	end
	if detModel and detModel.Parent and invView.Visible then
		local bob = math.sin(now * 2.5) * 0.08
		detModel:PivotTo(CFrame.new(0, bob, 0) * CFrame.Angles(0, math.sin(now * 1.3) * 0.42, 0))
	end
	if revealSpinModel and revealSpinModel.Parent and hatchOverlay.Visible then
		local bob = math.sin(now * 3.0) * 0.1
		revealSpinModel:PivotTo(CFrame.new(0, bob, 0) * CFrame.Angles(0, now * 1.65, 0))
	end
end)

-- Responsive Scaling (fits desktop, tablet, and compact phone screens cleanly!) --------------------------------------
local function fitToViewport()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	-- phones (2026-11-29): use the height under Roblox's top bar instead of fixed 68/64 px margins
	local UIS_ = game:GetService("UserInputService")
	local top = game:GetService("GuiService"):GetGuiInset().Y
	local root_ = fitScale.Parent :: GuiObject
	if PHONE then
		local avail = vp.Y - top - 8
		local sc = math.min(avail / (H + 28), (vp.X - 16) / (W + TABW))
		fitScale.Scale = sc
		root_.Position = UDim2.new(0.5, 0, 0, top + 4 + 28 * sc + H * sc / 2)
	elseif UIS_.TouchEnabled and not UIS_.MouseEnabled then
		local avail = vp.Y - top - 8
		fitScale.Scale = math.max(0.32, math.min((vp.X - 16) / (W + TABW + 16), avail / H, if UIS_.TouchEnabled and not UIS_.MouseEnabled then 1.6 else 1.02)) -- tablets: fill the screen
		root_.Position = UDim2.new(0.5, 0, 0, top + 4 + avail / 2)
	else
		fitScale.Scale = math.max(0.32, math.min((vp.X - 24) / (W + TABW + 24), (vp.Y - 68) / (H + 64), 1.02))
		root_.Position = UDim2.fromScale(0.5, 0.525)
	end
	local hs = math.min((vp.X - 24) / 900, (vp.Y - 40) / 620, 1.05)
	hatchFit.Scale = math.max(0.34, hs)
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
