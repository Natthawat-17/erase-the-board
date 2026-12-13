-- SKIN SHOP / POTION SHOP / BAG (★ Claude, 2026-12-01; was the lobby GEM SHOP & GARAGE). ONE window, every place:
--   * LOBBY: side tabs SKINS (buy cosmetics + trails with gems), POTIONS (buy potions), BAG; opened by the two shop prompts
--   * WORLDS: only the BAG; opened by the HUD "Bag" button (above Store) in every place
--   * BAG pills: ERASERS, JETPACKS, DRONES, HATS, EFFECTS, TRAILS, PETS, POTIONS -> wear / take off / follow / drink
--     (Remotes.Bag -> BagServer). Buying stays in the lobby (Remotes.Cosmetic -> LobbyShop).
-- (original header:) LOBBY client: FOLK Stud UI GEM SHOP & GARAGE (matches LobbyPetGachaClient FOLK Stud visual system!)
--   * White studded sheet (880x620 + 164px right side tabs), 4px black outline, NO title bar (icon, title, Gems & X break out of top border)
--   * Right Side Tabs: Shop (buy cosmetics with Gems) & Garage (equip/unequip owned cosmetics & Default)
--   * Category Pills: ERASERS, JETPACKS, DRONES, HATS & TAILS, EFFECTS
--   * Left: 3-column studded rarity cards with 3D ViewportFrame previews + price/status badges
--   * Right: Studded Rarity Detail Card with spinning rays, rotating 3D preview, description, skill box, and BUY / WEAR / TAKE OFF button
--   * 100% compatible with LobbyShop.server.luau (Remotes.Cosmetic)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local function sfx(name: string, opts: any?)
	pcall(function()
		(Sounds :: any).play(name, opts)
	end)
end
local remotesF = RS:WaitForChild("Remotes")
local remote = remotesF:FindFirstChild("Cosmetic") :: RemoteEvent? -- lobby only (SKIN SHOP / POTION SHOP)
if not remote and workspace:FindFirstChild("Lobby") then
	remote = remotesF:WaitForChild("Cosmetic", 10) :: RemoteEvent?
end
local bagRemote = remotesF:WaitForChild("Bag", 30) :: RemoteEvent
local IN_LOBBY = remote ~= nil
local petModels = RS:FindFirstChild("PetModels")
local cosFolder = RS:FindFirstChild("Cosmetics")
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
	ShopBag = "rbxassetid://107446735483135",
	Chest = "rbxassetid://78019614982903",
	Diamond = C.PetIcons.Diamond,
	Eraser = "rbxassetid://90619937101284",
	Jetpack = "rbxassetid://81625688946827",
	Drone = "rbxassetid://125773435082495",
	Hat = C.PetIcons.Crown,
	Effect = "rbxassetid://130359553516360",
	Bag = "rbxassetid://116163217529686",
	Trail = "rbxassetid://130359553516360",
	Pet = C.PetIcons.Crown,
	Potion = "rbxassetid://130359553516360",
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
local DEFAULT_NAME = {
	Eraser = "DEFAULT ERASER",
	Jetpack = "DEFAULT JETPACK",
	Drone = "DEFAULT DRONE",
	Hat = "NO HAT",
	Effect = "NO EFFECT",
	Trail = "NO TRAIL",
	Pet = "NO PET",
}

local W, H, TABW = 880, 620, 164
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
local function setStickerImage(holder: Frame, id: string)
	for _, ch in holder:GetChildren() do
		if ch:IsA("ImageLabel") then
			ch.Image = id
		end
	end
end

local spinningRays: { ImageLabel } = {}
local function rays(parent: Instance, cx: number, cy: number, size: number, z: number, col: Color3?, tr: number?): ImageLabel
	local r = art(parent, "Rays", RAYS, cx, cy, size, z, tr or 0.16)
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
			sfx("Click")
			fn()
		end
	end)
end

-- 3D Preview / FOLK Icon Fallback ------------------------------------------------------------------------------------
local function buildPreview(parent: GuiObject, item: any?, slotName: string, x: number, y: number, w: number, h: number, z: number): Model?
	cosFolder = cosFolder or RS:FindFirstChild("Cosmetics")
	local src = item and item.model and cosFolder and cosFolder:FindFirstChild(item.model)
	if src and src:IsA("Model") then
		local vp = new("ViewportFrame", {
			Name = "ModelView", BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
			Ambient = Color3.fromRGB(212, 218, 226), LightColor = Color3.fromRGB(255, 252, 246),
			LightDirection = Vector3.new(-0.35, -0.65, 0.85), ZIndex = z,
		}, parent)
		local m = src:Clone()
		m:PivotTo(CFrame.new())
		m.Parent = vp
		local cf, size = m:GetBoundingBox()
		local cam = new("Camera", { FieldOfView = 32 }, vp)
		vp.CurrentCamera = cam
		local d = (size.Magnitude / (2 * math.tan(math.rad(16)))) * 1.08
		cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0.45, 0.28, -1).Unit * d, cf.Position)
		return m
	end
	local icId = ICONS[slotName] or ICONS.ShopBag
	sticker(parent, "FallbackArt", icId, x + w / 2, y + h / 2, math.floor(math.min(w, h) * 0.72), z)
	return nil
end

-- Root ScreenGui & FOLK Stud Shell -----------------------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "CosmeticUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 35,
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
local stage = new("Frame", {
	Name = "Stage", BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1), ZIndex = 1,
}, root)
local stagePop = new("UIScale", { Name = "Pop", Scale = 1 }, stage)

-- The shell is built by buildShell(phone): the PC layout (880x620 + 164 px side tabs, unchanged) or, on phones
-- (2026-11-29), a wide and short layout that fills the screen under Roblox's top bar: slim side tabs, a 3-column
-- grid on the left and a side-by-side detail card (preview | text) with the action button underneath.
local PHONE = false
local L: { [string]: any } = {}
local headerIcon: Frame, gemsLabel: TextLabel, closeB: TextButton
local sideTabs: { [string]: TextButton } = {}
local slotTabs: { [string]: TextButton } = {}
local listScroll: ScrollingFrame, listContent: Frame, emptyLbl: TextLabel
local detW, detH
local detCard: Frame, detGrad: UIGradient, detRarity: TextLabel, detName: TextLabel, detStage: Frame
local detDesc: TextLabel, detSkillBg: Frame, detSkill: TextLabel, detSlotLbl: TextLabel
local actB: TextButton, actIcon: ImageLabel, actLbl: TextLabel, buyFlash: Frame
local robuxB: TextButton, robuxLbl: TextLabel -- Robux price next to the gem BUY button (2026-12-01)
local wireShell: () -> () -- set further down (needs refresh / closeWindow)
local slotRowRef: Frame
local pillsBuiltFor = ""

local function layoutFor(phone: boolean, phoneW: number?)
	if not phone then
		W, H, TABW = 880, 620, 164
		L = {
			tabX = W + 14, tabW = 148, tabH = 76, tabStep = 90, tabArt = 58, tabArtY = 34, tabLbl = 26,
			slotY = 34, slotH = 44, slotLbl = 15,
			listX = 16, listY = 90, listW = 566, listH = H - 104, contentW = 550,
			detX = 594, detY = 92, detW = 268, detH = H - 108,
			cols = 3, cardW = 172, cardH = 198, gap = 12, prev = { 24, 16, 172 - 48, 108 }, nameY = 136, nameMax = 16,
			raysY = 74, pillY = 154, pillH = 30, pillTxt = 14, priceTxt = 16, rarTxt = 11,
			emptyX = 300, emptyY = 320,
		}
	else
		W, H = math.floor(phoneW or 940), 392
		TABW = 132
		local detWp = 372
		local listW = W - 16 - detWp - 12 - 12
		local gap = 10
		local cardW = math.floor((listW - 14 - 2 * gap) / 3)
		L = {
			tabX = W + 10, tabW = 120, tabH = 72, tabStep = 84, tabArt = 50, tabArtY = 30, tabLbl = 24,
			slotY = 30, slotH = 44, slotLbl = 19,
			listX = 16, listY = 84, listW = listW, listH = H - 84 - 10, contentW = listW - 14,
			detX = W - 12 - detWp, detY = 84, detW = detWp, detH = H - 84 - 10,
			cols = 3, cardW = cardW, cardH = 178, gap = gap, prev = { 16, 12, cardW - 32, 94 }, nameY = 120, nameMax = 20,
			raysY = 59, pillY = 136, pillH = 32, pillTxt = 17, priceTxt = 19, rarTxt = 13,
			emptyX = 16 + listW / 2, emptyY = 84 + 178 + 44, -- under the DEFAULT card, not on top of it
		}
	end
end

local function buildShell(phone: boolean, phoneW: number?)
	PHONE = phone
	layoutFor(phone, phoneW)
	for _, ch in stage:GetChildren() do
		if not ch:IsA("UIScale") then
			ch:Destroy()
		end
	end
	table.clear(spinningRays)
	table.clear(sideTabs)
	table.clear(slotTabs)
	root.Size = UDim2.fromOffset(W + TABW, H)

	-- White Studded Sheet
	shadow(stage, "Window", -2, 4, W + 4, H + 4, 16, 1)
	local win = rect(stage, "Window", 0, 0, W, H, 14, 1, WHITE)
	ink(win, 4)
	studs(win, 50, 46, 0.80, 12, 1)

	-- Breaking-out Top Header (Bag Icon + Title + Gems Pill + Red X)
	headerIcon = sticker(stage, "Icon", ICONS.ShopBag, 24, -4, 84, 12)
	text(stage, "Title", "Gem Shop", 74, -3, 50, 12, WHITE, "left")

	local gemPill = rect(stage, "GemPill", W - 266, -22, 206, 44, 14, 11)
	grad(gemPill, PAL.cyan[1], PAL.cyan[2])
	ink(gemPill, 4)
	studs(gemPill, 48, 48, 0.65, 13, 11)
	sticker(gemPill, "GemIcon", ICONS.Diamond, 26, 20, 42, 13)
	gemsLabel = text(gemPill, "Gems", "0", 118, 21, 26, 13, WHITE, "center")

	closeB = makeButton(stage, "Close", W - 42, -26, 66, 70, 12, PAL.red, 12, { plain = true })
	text(closeB, "X", "X", 33, 32, 54, 13)

	-- Right-Side Colorful Studded Mode Tabs (matching Pet Shop!)
	local tabDefs = if IN_LOBBY
		then {
			{ id = "SHOP", label = "Skins", pal = PAL.lime, icon = ICONS.ShopBag },
			{ id = "POTIONS", label = "Potions", pal = PAL.purple, icon = ICONS.Potion },
			{ id = "BAG", label = "Bag", pal = PAL.cyan, icon = ICONS.Bag },
		}
		else { { id = "BAG", label = "Bag", pal = PAL.cyan, icon = ICONS.Bag } }
	for i, td in tabDefs do
		local ty = 22 + (i - 1) * L.tabStep
		shadow(stage, "Tab_" .. td.id, L.tabX, ty, L.tabW, L.tabH, 16, 1)
		local b = makeButton(stage, "Tab_" .. td.id, L.tabX, ty, L.tabW, L.tabH, 16, td.pal, 3, { lip = 6 })
		sticker(b, "TabArt", td.icon, L.tabW / 2, L.tabArtY, L.tabArt, 5)
		text(b, "Label", td.label, L.tabW / 2, L.tabH - 34, L.tabLbl, 7, WHITE)
		sideTabs[td.id] = b
	end

	-- Category Slot Bar inside Top of Sheet (5 FOLK studded slot pills)
	slotRowRef = new("Frame", {
		Name = "SlotRow", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(18, L.slotY), Size = UDim2.fromOffset(W - 36, L.slotH + 2), ZIndex = 4,
	}, win)
	pillsBuiltFor = "" -- rebuilt by refresh() for the current mode

	-- Left: Scrollable 3-Column Studded Item Grid
	listScroll = new("ScrollingFrame", {
		Name = "ItemScroll", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(L.listX, L.listY), Size = UDim2.fromOffset(L.listW, L.listH),
		ScrollBarThickness = if phone then 10 else 6, ScrollBarImageColor3 = hex("9A9A9A"),
		BottomImage = "", TopImage = "", ZIndex = 2,
		ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(),
	}, win)
	listContent = new("Frame", { Name = "Content", BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(L.contentW, 10), ZIndex = 2 }, listScroll)
	emptyLbl = text(win, "Empty", "Nothing owned yet! Buy items in the Shop!", L.emptyX, L.emptyY, 22, 5, hex("667486"))
	emptyLbl.Visible = false

	-- Right: Studded Rarity Detail Card (same style as My Pets!)
	local detX, detY = L.detX, L.detY
	detW, detH = L.detW, L.detH
	shadow(win, "DetCard", detX, detY, detW, detH, 16, 2)
	detCard = rect(win, "DetCard", detX, detY, detW, detH, 16, 3, PAL.blue[3])
	ink(detCard, 4)
	local detFace = rect(detCard, "Face", 0, 0, detW, detH - 6, 15, 3)
	detGrad = grad(detFace, PAL.blue[1], PAL.blue[2])
	studs(detFace, 48, 48, 0.72, 15, 3)

	if not phone then
		detRarity = text(detCard, "Rarity", "RARE", detW / 2, 24, 18, 5, hex("FFE600"))
		detName = new("TextLabel", {
			Name = "ItemName", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 24,
			TextColor3 = WHITE, TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(detW / 2, 52), Size = UDim2.fromOffset(detW - 20, 34), ZIndex = 5,
		}, detCard)
		new("UIStroke", { Thickness = 3.2, Color = BLACK, LineJoinMode = TEXT_JOIN }, detName)
		new("UITextSizeConstraint", { MaxTextSize = 26, MinTextSize = 14 }, detName)

		rays(detCard, detW / 2, 168, 236, 4, WHITE, 0.22)
		detStage = new("Frame", { Name = "Stage", BackgroundTransparency = 1, Position = UDim2.fromOffset(detW / 2 - 84, 82), Size = UDim2.fromOffset(168, 168), ZIndex = 5 }, detCard)
		L.prevSize = 168

		detDesc = new("TextLabel", {
			Name = "Desc", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 15, TextColor3 = WHITE,
			TextWrapped = true, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(detW / 2, 256),
			Size = UDim2.fromOffset(detW - 24, 62), ZIndex = 5,
		}, detCard)
		new("UIStroke", { Thickness = 2.5, Color = BLACK, LineJoinMode = TEXT_JOIN }, detDesc)

		detSkillBg = rect(detCard, "SkillBg", 14, 326, detW - 28, 76, 12, 4, BLACK)
		detSkillBg.BackgroundTransparency = 0.45
		ink(detSkillBg, 2.5)
		detSkill = new("TextLabel", {
			Name = "Skill", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 13, TextColor3 = hex("FFE600"),
			TextWrapped = true, Size = UDim2.new(1, -12, 1, -8), Position = UDim2.fromOffset(6, 4), ZIndex = 5,
		}, detSkillBg)
		new("UIStroke", { Thickness = 2.2, Color = BLACK, LineJoinMode = TEXT_JOIN }, detSkill)

		detSlotLbl = text(detCard, "SlotTag", "ERASERS", detW / 2, 418, 15, 5, WHITE)
		L.actW = detW - 28
		L.actY = 30
		actB = makeButton(detCard, "ActionBtn", 14, 434, L.actW, 66, 14, PAL.lime, 5)
		L.actX, L.actTop, L.actH = 14, 434, 66
		actIcon = art(actB, "GemIcon", ICONS.Diamond, 34, 30, 32, 6)
		actLbl = text(actB, "Label", "BUY 400", L.actW / 2, 30, 26, 6)
	else
		-- phone detail card: name on top, preview on the left, description + skill on the right, button underneath
		detRarity = text(detCard, "Rarity", "RARE", detW / 2, 20, 18, 5, hex("FFE600"))
		detName = new("TextLabel", {
			Name = "ItemName", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 28,
			TextColor3 = WHITE, TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(detW / 2, 46), Size = UDim2.fromOffset(detW - 20, 32), ZIndex = 5,
		}, detCard)
		new("UIStroke", { Thickness = 3.2, Color = BLACK, LineJoinMode = TEXT_JOIN }, detName)
		new("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 16 }, detName)

		local pv = 136
		rays(detCard, 12 + pv / 2, 66 + pv / 2, 190, 4, WHITE, 0.22)
		detStage = new("Frame", { Name = "Stage", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 66), Size = UDim2.fromOffset(pv, pv), ZIndex = 5 }, detCard)
		L.prevSize = pv

		local tx = 12 + pv + 8
		local tw = detW - tx - 12
		detDesc = new("TextLabel", {
			Name = "Desc", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 17, TextColor3 = WHITE,
			TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(tx, 64), Size = UDim2.fromOffset(tw, 62), ZIndex = 5,
		}, detCard)
		new("UIStroke", { Thickness = 2.5, Color = BLACK, LineJoinMode = TEXT_JOIN }, detDesc)
		new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 12 }, detDesc)
		detDesc.TextScaled = true

		detSkillBg = rect(detCard, "SkillBg", tx, 130, tw, 82, 12, 4, BLACK)
		detSkillBg.BackgroundTransparency = 0.45
		ink(detSkillBg, 2.5)
		detSkill = new("TextLabel", {
			Name = "Skill", BackgroundTransparency = 1, FontFace = FONT, Text = "", TextSize = 15, TextColor3 = hex("FFE600"),
			TextWrapped = true, TextScaled = true, Size = UDim2.new(1, -12, 1, -8), Position = UDim2.fromOffset(6, 4), ZIndex = 5,
		}, detSkillBg)
		new("UIStroke", { Thickness = 2.2, Color = BLACK, LineJoinMode = TEXT_JOIN }, detSkill)
		new("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 10 }, detSkill)

		detSlotLbl = text(detCard, "SlotTag", "ERASERS", 12 + pv / 2, 66 + pv + 4, 14, 5, WHITE)
		L.actW = detW - 24
		L.actY = 28
		actB = makeButton(detCard, "ActionBtn", 12, detH - 6 - 12 - 62, L.actW, 62, 14, PAL.lime, 5)
		L.actX, L.actTop, L.actH = 12, detH - 6 - 12 - 62, 62
		actIcon = art(actB, "GemIcon", ICONS.Diamond, 36, 28, 34, 6)
		actLbl = text(actB, "Label", "BUY 400", L.actW / 2, 28, 28, 6)
	end

	-- Robux button: shown to the right of BUY in the SHOP for items not owned yet (layoutAct)
	L.robuxW = if PHONE then 116 else 98
	robuxB = makeButton(detCard, "RobuxBtn", L.actX + L.actW - L.robuxW, L.actTop, L.robuxW, L.actH, 14, PAL.purple, 5)
	robuxLbl = text(robuxB, "Label", "", L.robuxW / 2, L.actY - 8, if PHONE then 24 else 22, 6)
	text(robuxB, "Sub", "INSTANT", L.robuxW / 2, L.actY + 16, 12, 6, hex("FFE600"))
	robuxB.Visible = false

	-- Celebration Flash over Detail Card when bought
	buyFlash = rect(detCard, "Flash", 0, 0, detW, detH, 16, 10, hex("FFE600"))
	buyFlash.BackgroundTransparency = 1

	if wireShell then
		wireShell()
	end
end
buildShell(false)

-- State & Refresh ----------------------------------------------------------------------------------------------------
-- entries = { key, kind = "cos" | "pet" | "pot" | "default", item }
local mode = if IN_LOBBY then "SHOP" else "BAG"
local slot = C.CosSlots[1]
local selectedKey: string? = nil
local detModel: Model? = nil
local TITLES = { SHOP = "Skin Shop", POTIONS = "Potion Shop", BAG = "Bag" }
local TAB_ICON = { SHOP = ICONS.ShopBag, POTIONS = ICONS.Potion, BAG = ICONS.Bag }
local PILL_NAME = setmetatable({ Pet = "PETS", Potion = "POTIONS" } :: { [string]: string }, { __index = C.CosSlotNames })

local function owns(id: string): boolean
	return C.ownsCos(player, id)
end
local function worn(s: string): string
	if s == "Pet" then
		return player:GetAttribute("Eq_Pet") or ""
	end
	return player:GetAttribute("Eq_" .. s) or ""
end
local function petCount(id: string): number
	return C.petCount(player, id)
end
local function potCount(id: string): number
	return player:GetAttribute("Pot_" .. id) or 0
end
local function potLeft(id: string): number
	return math.max(0, (player:GetAttribute("PotUntil_" .. id) or 0) - os.time())
end
local function mmss(s: number): string
	return string.format("%d:%02d", s // 60, s % 60)
end

local function pillsFor(m: string): { string }
	if m == "POTIONS" then
		return { "Potion" }
	end
	local l = table.clone(C.CosSlots)
	if m == "BAG" then
		table.insert(l, "Pet")
		table.insert(l, "Potion")
	end
	return l
end

local function potionItem(p: any): any
	return { id = p.id, name = p.name, rarity = "Rare", desc = p.desc, price = p.price, effect = p.effect, potion = true }
end

local function entries(): { any }
	local list = {}
	if slot == "Potion" then
		for _, p in C.Potions do
			if mode == "POTIONS" or potCount(p.id) > 0 or potLeft(p.id) > 0 then
				table.insert(list, { key = "pot:" .. p.id, kind = "pot", item = potionItem(p) })
			end
		end
	elseif slot == "Pet" then
		table.insert(list, { key = "default", kind = "default" })
		for _, p in C.Pets do
			if petCount(p.id) > 0 then
				table.insert(list, { key = "pet:" .. p.id, kind = "pet", item = p })
			end
		end
	else
		if mode == "BAG" then
			table.insert(list, { key = "default", kind = "default" })
		end
		for _, c in C.Cosmetics do
			if c.slot == slot and ((mode == "SHOP" and not c.group) or (mode ~= "SHOP" and owns(c.id))) then
				table.insert(list, { key = "cos:" .. c.id, kind = "cos", item = c })
			end
		end
	end
	return list
end

local function findEntry(list: { any }, key: string?): any
	if key then
		for _, e in list do
			if e.key == key then
				return e
			end
		end
	end
	return nil
end
local function currentEntry(): any
	local list = entries()
	return findEntry(list, selectedKey) or list[1]
end

-- 3D preview of any model (pets, potions); trails get a colour ribbon (a Trail can't render in a ViewportFrame)
local function viewModel(parent: GuiObject, src: Model, x: number, y: number, w: number, h: number, z: number): Model
	local vp = new("ViewportFrame", {
		Name = "ModelView", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		Ambient = Color3.fromRGB(212, 218, 226), LightColor = Color3.fromRGB(255, 252, 246),
		LightDirection = Vector3.new(-0.35, -0.65, 0.85), ZIndex = z,
	}, parent)
	local m = src:Clone()
	m:PivotTo(CFrame.new())
	m.Parent = vp
	local cf, size = m:GetBoundingBox()
	local cam = new("Camera", { FieldOfView = 32 }, vp)
	vp.CurrentCamera = cam
	local d = (size.Magnitude / (2 * math.tan(math.rad(16)))) * 1.08
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0.45, 0.28, -1).Unit * d, cf.Position)
	return m
end
local function trailRibbon(parent: GuiObject, item: any, x: number, y: number, w: number, h: number, z: number)
	local f = rect(parent, "Ribbon", x + w * 0.06, y + h * 0.36, w * 0.88, h * 0.28, 14, z, WHITE)
	local cols = item.colors or { "ffffff" }
	local kps = {}
	for k, hx in cols do
		table.insert(kps, ColorSequenceKeypoint.new(if #cols == 1 then 0 else (k - 1) / (#cols - 1), hex(hx)))
	end
	if #kps == 1 then
		table.insert(kps, ColorSequenceKeypoint.new(1, kps[1].Value))
	end
	new("UIGradient", {
		Color = ColorSequence.new(kps),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.15), NumberSequenceKeypoint.new(1, 0.7) }),
	}, f)
	ink(f, 3)
	if item.sparkle then
		art(parent, "Spark", RAYS, x + w * 0.8, y + h * 0.5, math.floor(h * 0.5), z + 1, 0.2)
	end
end
local function previewFor(parent: GuiObject, e: any, x: number, y: number, w: number, h: number, z: number): Model?
	if e.kind == "cos" and e.item.slot == "Trail" then
		trailRibbon(parent, e.item, x, y, w, h, z)
		return nil
	end
	local src: Instance? = nil
	if e.kind == "pet" then
		petModels = petModels or RS:FindFirstChild("PetModels")
		src = petModels and petModels:FindFirstChild(e.item.model)
	elseif e.kind == "pot" then
		cosFolder = cosFolder or RS:FindFirstChild("Cosmetics")
		src = cosFolder and cosFolder:FindFirstChild("Potion_" .. e.item.id)
	else
		return buildPreview(parent, e.item, slot, x, y, w, h, z)
	end
	if src and src:IsA("Model") then
		return viewModel(parent, src, x, y, w, h, z)
	end
	sticker(parent, "FallbackArt", ICONS[slot] or ICONS.ShopBag, x + w / 2, y + h / 2, math.floor(math.min(w, h) * 0.72), z)
	return nil
end

-- split the action row: gem BUY (left) + Robux (right) when `rit` is given, else one full-width button
local function layoutAct(rit: any)
	local w = if rit then L.actW - L.robuxW - 8 else L.actW
	actB.Size = UDim2.fromOffset(w, L.actH)
	actB.Position = UDim2.fromOffset(L.actX + w / 2, L.actTop + L.actH / 2)
	robuxB.Visible = rit ~= nil
	if rit then
		robuxLbl.Text = utf8.char(0xE002) .. " " .. C.comma(rit.price)
	end
end
local function plainAct(label: string, pal: { Color3 }, enabled: boolean)
	actIcon.Visible = false
	actLbl.Position = UDim2.fromOffset(L.actW / 2, L.actY)
	actLbl.Text = label
	setBtnPal(actB, pal)
	actB:SetAttribute("Enabled", enabled)
end
local function gemAct(price: number, rit: any)
	local can = (player:GetAttribute("Gems") or 0) >= price
	layoutAct(rit)
	local bw = if rit then L.actW - L.robuxW - 8 else L.actW
	actIcon.Visible = true
	actLbl.Position = UDim2.fromOffset(bw / 2 + 16, L.actY)
	actLbl.Text = if rit then C.comma(price) else ("BUY " .. C.comma(price))
	setBtnPal(actB, if can then PAL.lime else PAL.grey)
	actB:SetAttribute("Enabled", can)
end
local function setCardLook(pal: { Color3 }, rarity: string, name: string, desc: string, skill: string?, tag: string)
	detCard.BackgroundColor3 = pal[3]
	detGrad.Color = ColorSequence.new(pal[1], pal[2])
	detRarity.Text = rarity
	detName.Text = name
	detDesc.Text = desc
	detSkillBg.Visible = skill ~= nil
	if skill then
		detSkill.Text = skill
	end
	detSlotLbl.Text = tag
end

local function refreshDetail(list: { any })
	for _, ch in detStage:GetChildren() do
		ch:Destroy()
	end
	detModel = nil
	layoutAct(nil)
	local e = findEntry(list, selectedKey) or list[1]
	if not e then
		setCardLook(PAL.grey, "", "EMPTY", if slot == "Potion" then "No potions yet! Buy them in the lobby POTION SHOP." else "Nothing here yet!", nil, PILL_NAME[slot] or slot:upper())
		plainAct("—", PAL.grey, false)
		return
	end
	selectedKey = e.key
	local item = e.item
	if e.kind == "default" then
		setCardLook(PAL.cyan, "STANDARD", DEFAULT_NAME[slot] or "DEFAULT",
			if slot == "Pet" then "No pet following you." else "The standard look. Take off what you wear in this slot.", nil, PILL_NAME[slot] or slot:upper())
		detModel = buildPreview(detStage, nil, slot, 0, 0, L.prevSize, L.prevSize, 5)
		local on = worn(slot) == ""
		if slot == "Pet" then
			plainAct(if on then "NO PET ✓" else "PUT PET AWAY", if on then PAL.grey else PAL.cyan, not on)
		else
			plainAct(if on then "WEARING ✓" else "WEAR DEFAULT", if on then PAL.grey else PAL.cyan, not on)
		end
		return
	end
	if e.kind == "pet" then
		setCardLook(RARITY_PAL[item.rarity] or PAL.blue, string.upper(item.rarity), item.name:upper(), item.desc or "",
			"★ BONUS: " .. (item.bonusText or "") .. "\nYou have x" .. petCount(item.id), "PETS")
		detModel = previewFor(detStage, e, 0, 0, L.prevSize, L.prevSize, 5)
		local on = worn("Pet") == item.id
		plainAct(if on then "PUT AWAY" else "FOLLOW ME", if on then PAL.red else PAL.lime, true)
		return
	end
	if e.kind == "pot" then
		local left = potLeft(item.id)
		local n = potCount(item.id)
		setCardLook(PAL.purple, "POTION", item.name:upper(), item.desc,
			"★ " .. item.effect .. " for " .. math.floor(C.PotionSeconds / 60) .. " min\nYou have x" .. n
				.. (if left > 0 then ("   ⏱ " .. mmss(left) .. " left") else ""), "POTIONS")
		detModel = previewFor(detStage, e, 0, 0, L.prevSize, L.prevSize, 5)
		if mode == "POTIONS" then
			gemAct(item.price, nil)
		else
			plainAct(if n > 0 then ("DRINK  (x" .. n .. ")") else "NONE LEFT", if n > 0 then PAL.lime else PAL.grey, n > 0)
		end
		return
	end
	-- cosmetic
	setCardLook(RARITY_PAL[item.rarity] or PAL.blue, string.upper(item.rarity), item.name:upper(), item.desc,
		if item.skill then ("★ SKILL: " .. item.skill .. (if PHONE then "" else "\n(Matches your strongest world tool)")) else nil,
		PILL_NAME[item.slot] or item.slot:upper())
	detModel = previewFor(detStage, e, 0, 0, L.prevSize, L.prevSize, 5)
	local have = owns(item.id)
	local on = worn(item.slot) == item.id
	if mode == "SHOP" and not have then
		gemAct(item.price, C.robuxItem and C.robuxItem("cosmetic", item.id))
	elseif on then
		plainAct("TAKE OFF", PAL.red, true)
	else
		plainAct("WEAR NOW", PAL.lime, true)
	end
end

local function doAction()
	local e = currentEntry()
	if not e then
		return
	end
	if e.kind == "default" then
		if slot == "Pet" then
			bagRemote:FireServer("Pet", "")
		else
			bagRemote:FireServer("Unequip", slot)
		end
	elseif e.kind == "cos" then
		local item = e.item
		if mode == "SHOP" and not owns(item.id) then
			if remote then
				remote:FireServer("Buy", item.id)
			end
		elseif worn(item.slot) == item.id then
			bagRemote:FireServer("Unequip", item.slot)
		else
			bagRemote:FireServer("Equip", item.id)
		end
	elseif e.kind == "pet" then
		bagRemote:FireServer("Pet", if worn("Pet") == e.item.id then "" else e.item.id)
	elseif e.kind == "pot" then
		if mode == "POTIONS" then
			if remote then
				remote:FireServer("BuyPotion", e.item.id)
			end
		else
			bagRemote:FireServer("Use", e.item.id)
		end
	end
end

local refresh: () -> ()
local function rebuildPills(pills: { string })
	for _, ch in slotRowRef:GetChildren() do
		ch:Destroy()
	end
	table.clear(slotTabs)
	local n = #pills
	local gap = 8
	local w = math.floor(((W - 36) - (n - 1) * gap) / n)
	for i, s in pills do
		local b = makeButton(slotRowRef, "Slot_" .. s, (i - 1) * (w + gap), 0, w, L.slotH, 12, PAL.blue, 4, { stroke = 3.5, lip = 4 })
		local lbl = text(b, "Label", PILL_NAME[s] or s:upper(), w / 2, L.slotH / 2 - 2, L.slotLbl, 6, WHITE)
		lbl.AutomaticSize = Enum.AutomaticSize.None
		lbl.Size = UDim2.fromOffset(w - 8, math.ceil(L.slotLbl * 1.3))
		lbl.TextScaled = true
		new("UITextSizeConstraint", { MaxTextSize = L.slotLbl, MinTextSize = 8 }, lbl)
		slotTabs[s] = b
		onClick(b, function()
			slot = s
			selectedKey = nil
			refresh()
		end)
	end
end

refresh = function()
	local gems = player:GetAttribute("Gems") or 0
	gemsLabel.Text = C.comma(gems)
	setShadowText(stage, "Title", TITLES[mode] or "Bag")
	setStickerImage(headerIcon, TAB_ICON[mode] or ICONS.Bag)

	for id, b in sideTabs do
		local ol = b:FindFirstChild("Outline") :: UIStroke?
		if ol then
			ol.Color = if id == mode then hex("FFE600") else BLACK
			ol.Thickness = if id == mode then 5 else 4
		end
	end
	local pills = pillsFor(mode)
	if not table.find(pills, slot) then
		slot = pills[1]
	end
	local sig = mode .. "|" .. W .. "|" .. table.concat(pills, ",")
	if pillsBuiltFor ~= sig then
		rebuildPills(pills)
		pillsBuiltFor = sig
	end
	for s, b in slotTabs do
		setBtnPal(b, if s == slot then PAL.gold else PAL.blue)
		local ol = b:FindFirstChild("Outline") :: UIStroke?
		if ol then
			ol.Thickness = if s == slot then 4 else 3
		end
	end

	for _, ch in listContent:GetChildren() do
		ch:Destroy()
	end
	local list = entries()
	if not findEntry(list, selectedKey) then
		selectedKey = nil
		if mode == "BAG" then
			for _, e in list do -- start on what you wear
				if (e.kind == "cos" and worn(slot) == e.item.id) or (e.kind == "pet" and worn("Pet") == e.item.id) then
					selectedKey = e.key
				end
			end
		end
		selectedKey = selectedKey or (list[1] and list[1].key)
	end

	local cols, cardW, cardH, gap = L.cols, L.cardW, L.cardH, L.gap
	local realCount = 0
	for idx, e in list do
		local item = e.item
		if e.kind ~= "default" then
			realCount += 1
		end
		local pal = if item and item.rarity then (RARITY_PAL[item.rarity] or PAL.blue) else PAL.cyan
		if e.kind == "pot" then
			pal = PAL.purple
		end
		local isSel = selectedKey == e.key
		local colIdx = (idx - 1) % cols
		local rowIdx = math.floor((idx - 1) / cols)
		local tx, ty = colIdx * (cardW + gap), rowIdx * (cardH + gap)

		shadow(listContent, "CS_" .. e.key, tx, ty, cardW, cardH, 14, 1)
		local card = makeButton(listContent, "Card_" .. e.key, tx, ty, cardW, cardH, 14, pal, 3, { lip = 6, stroke = if isSel then 5 else 3.5 })
		local ol = card:FindFirstChild("Outline") :: UIStroke?
		if ol and isSel then
			ol.Color = hex("FFE600")
		end
		if item and (item.rarity == "Epic" or item.rarity == "Legendary" or item.rarity == "Mythic") then
			rays(card, cardW / 2, L.raysY, 150, 3, WHITE, 0.28)
		end
		if e.kind == "default" then
			buildPreview(card, nil, slot, L.prev[1], L.prev[2], L.prev[3], L.prev[4], 4)
		else
			previewFor(card, e, L.prev[1], L.prev[2], L.prev[3], L.prev[4], 4)
		end

		local nm = new("TextLabel", {
			Name = "Nm", BackgroundTransparency = 1, FontFace = FONT,
			Text = if item then item.name else (DEFAULT_NAME[slot] or "DEFAULT"), TextSize = L.nameMax - 1, TextColor3 = WHITE,
			TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cardW / 2, L.nameY), Size = UDim2.fromOffset(cardW - 14, 24), ZIndex = 5,
		}, card)
		new("UIStroke", { Thickness = 2.4, Color = BLACK, LineJoinMode = TEXT_JOIN }, nm)
		new("UITextSizeConstraint", { MaxTextSize = L.nameMax, MinTextSize = 10 }, nm)

		-- status / price pill at the bottom of the card
		local pw = cardW - 28
		local pillBg = rect(card, "StatusPill", 14, L.pillY, pw, L.pillH, 10, 5, BLACK)
		pillBg.BackgroundTransparency = 0.35
		ink(pillBg, 2.5)
		local function pill(col: string, str: string)
			pillBg.BackgroundColor3 = hex(col)
			pillBg.BackgroundTransparency = 0
			text(pillBg, "Txt", str, pw / 2, L.pillH / 2 - 1, L.pillTxt, 6, WHITE)
		end
		if e.kind == "default" then
			if worn(slot) == "" then
				pill("2BE000", "★ ON")
			end
		elseif e.kind == "pet" then
			if worn("Pet") == item.id then
				pill("2BE000", "★ FOLLOWING")
			else
				pill("0A9CF0", "x" .. petCount(item.id))
			end
		elseif e.kind == "pot" then
			local left = potLeft(item.id)
			if mode == "POTIONS" then
				art(pillBg, "Gem", ICONS.Diamond, 24, L.pillH / 2, 22, 6)
				text(pillBg, "Txt", C.comma(item.price), pw / 2 + 10, L.pillH / 2 - 1, L.priceTxt, 6, hex("FFE600"))
				if potCount(item.id) > 0 then
					text(card, "Have", "x" .. potCount(item.id), cardW - 10, 14, L.rarTxt + 2, 6, WHITE, "right")
				end
			elseif left > 0 then
				pill("2BE000", "⏱ " .. mmss(left))
			else
				pill("0A9CF0", "x" .. potCount(item.id))
			end
		else
			local isWorn = worn(item.slot) == item.id
			if isWorn then
				pill("2BE000", "★ WEARING")
			elseif owns(item.id) then
				pill("0A9CF0", "✔ OWNED")
			else
				local rit = C.robuxItem and C.robuxItem("cosmetic", item.id)
				if rit then
					local chipW = math.floor(pw * 0.46)
					art(pillBg, "Gem", ICONS.Diamond, 16, L.pillH / 2, 18, 6)
					text(pillBg, "Txt", C.comma(item.price), (pw - chipW) / 2 + 8, L.pillH / 2 - 1, L.priceTxt - 2, 6, hex("FFE600"))
					local chip = rect(pillBg, "Robux", pw - chipW, 0, chipW, L.pillH, 10, 6, hex("8A00F0"))
					ink(chip, 2)
					text(chip, "Txt", utf8.char(0xE002) .. " " .. C.comma(rit.price), chipW / 2, L.pillH / 2 - 1, L.priceTxt - 2, 7, WHITE)
				else
					art(pillBg, "Gem", ICONS.Diamond, 24, L.pillH / 2, 22, 6)
					text(pillBg, "Txt", C.comma(item.price), pw / 2 + 10, L.pillH / 2 - 1, L.priceTxt, 6, hex("FFE600"))
				end
			end
		end
		if item then
			text(card, "Rar", if e.kind == "pot" then "POTION" else string.upper(item.rarity), 10, 14, L.rarTxt, 6, pal[1]:Lerp(WHITE, 0.45), "left")
		end
		onClick(card, function()
			selectedKey = e.key
			refresh()
		end)
	end

	local rows = math.max(1, math.ceil(#list / cols))
	local totalH = rows * (cardH + gap) + 12
	listContent.Size = UDim2.fromOffset(L.contentW, totalH)
	listScroll.CanvasSize = UDim2.fromOffset(0, totalH + 10)
	emptyLbl.Text = if slot == "Potion" then "No potions yet! Buy them in the lobby POTION SHOP."
		elseif slot == "Pet" then "No pets yet! Hatch eggs at the lobby PET GACHA."
		else "Nothing owned yet! Buy skins in the lobby SKIN SHOP."
	emptyLbl.Visible = mode == "BAG" and realCount == 0
	refreshDetail(list)
end

-- Blur + Open/Close --------------------------------------------------------------------------------------------------
local function setBlur(on: boolean)
	local b = Lighting:FindFirstChild("FolkShopBlur") :: BlurEffect?
	if not b then
		b = Instance.new("BlurEffect")
		b.Name = "FolkShopBlur"
		b.Size = 0
		b.Parent = Lighting
	end
	TweenService:Create(b :: BlurEffect, TweenInfo.new(0.18), { Size = if on then 10 else 0 }):Play()
end

local function closeWindow()
	gui.Enabled = false
	detModel = nil
	setBlur(false)
end

dim.Activated:Connect(closeWindow)
-- buttons of the shell (re-run after buildShell switches between the PC and phone layout)
wireShell = function()
	onClick(closeB, closeWindow)
	for id, b in sideTabs do
		onClick(b, function()
			mode = id
			selectedKey = nil
			refresh()
		end)
	end
	onClick(robuxB, function()
		local e = currentEntry()
		local item = e and e.kind == "cos" and e.item
		local rit = item and C.robuxItem and C.robuxItem("cosmetic", item.id)
		local sr = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("RobuxStore") :: RemoteEvent?
		if rit and sr and not owns(item.id) then
			sr:FireServer("BuyItem", rit.productId)
		end
	end)
	onClick(actB, doAction)
end
wireShell()

UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and gui.Enabled and input.KeyCode == Enum.KeyCode.Escape then
		closeWindow()
	end
end)

-- Remote & Attribute Events ------------------------------------------------------------------------------------------
local function openWindow(m: string)
	mode = m
	selectedKey = nil
	gui.Enabled = true
	setBlur(true)
	sfx("Whoosh", { volume = 0.6 })
	stagePop.Scale = 0.85
	TweenService:Create(stagePop, BACK, { Scale = 1 }):Play()
	refresh()
end
local function flash()
	sfx("Fanfare")
	buyFlash.BackgroundTransparency = 0.25
	TweenService:Create(buyFlash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end
if remote then
	remote.OnClientEvent:Connect(function(kind: string, arg: any)
		if kind == "open" then
			openWindow(if arg == "POTIONS" or arg == "GARAGE" then "POTIONS" elseif arg == "BAG" then "BAG" else "SHOP")
		elseif kind == "bought" and gui.Enabled then
			selectedKey = "cos:" .. tostring(arg)
			flash()
			refresh()
		elseif kind == "boughtPotion" and gui.Enabled then
			selectedKey = "pot:" .. tostring(arg)
			flash()
			refresh()
		end
	end)
end

local function liveRefresh()
	if gui.Enabled then
		refresh()
	end
end
for _, a in { "Gems", "CosOwned", "PetsOwned", "Eq_Pet" } do
	player:GetAttributeChangedSignal(a):Connect(liveRefresh)
end
for _, s in C.CosSlots do
	player:GetAttributeChangedSignal("Eq_" .. s):Connect(liveRefresh)
end
for _, p in C.Potions do
	player:GetAttributeChangedSignal("Pot_" .. p.id):Connect(liveRefresh)
	player:GetAttributeChangedSignal("PotUntil_" .. p.id):Connect(liveRefresh)
end
-- potion countdowns tick while the POTIONS pill is open
task.spawn(function()
	while true do
		task.wait(1)
		if gui.Enabled and slot == "Potion" then
			refresh()
		end
	end
end)

-- HUD "Bag" button right above the Store button (RobuxStoreHUD.StoreBtn), same look, in every place. If the spot above
-- Store is taken by another HUD button (worlds: the Lobby button), Store moves down one step and Bag takes its place.
task.spawn(function()
	local pg = player:WaitForChild("PlayerGui")
	local function toggleBag()
		sfx("Click")
		if gui.Enabled and mode == "BAG" then
			closeWindow()
		else
			openWindow("BAG")
		end
	end
	local hudGui = pg:WaitForChild("RobuxStoreHUD", 8)
	local store = hudGui and hudGui:WaitForChild("StoreBtn", 5) :: GuiButton?
	if not store then
		-- worlds: Store lives in the UI kit's HUD.Left column -> show the kit's Backpack button right above it
		local ui = pg:WaitForChild("GameUI", 30)
		local left = ui and ui:WaitForChild("HUD", 10) and ui.HUD:WaitForChild("Left", 10)
		local b = left and left:WaitForChild("Backpack", 10) :: GuiButton?
		if not b then
			warn("ERASE THE BOARD: no Store / Backpack button for the BAG")
			return
		end
		local kitStore = left:FindFirstChild("Store") :: GuiObject?
		-- Bag takes Store's LayoutOrder and Store moves one step down, so Bag sits right above Store
		if kitStore then
			local busy = false
			local function order()
				if busy then
					return
				end
				busy = true
				local o = kitStore.LayoutOrder
				if b.LayoutOrder ~= o - 1 then
					b.LayoutOrder = o
					kitStore.LayoutOrder = o + 1
				end
				busy = false
			end
			order()
			kitStore:GetPropertyChangedSignal("LayoutOrder"):Connect(order)
		else
			b.LayoutOrder = 4
		end
		for _, d in b:GetDescendants() do
			if d:IsA("TextLabel") and d.Text == "Backpack" then
				d.Text = "Bag"
			end
		end
		-- phones (short screen): the column has no room for a 5th button -> Bag floats RIGHT of Store instead
		local float = b:Clone()
		float.Name = "BagFloat"
		float.AnchorPoint = Vector2.new(0, 0)
		float.Visible = false
		float.Parent = ui
		local function isPhone(): boolean
			local cam = workspace.CurrentCamera
			local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
			return vp.Y < 540 or vp.X < 900
		end
		RunService.RenderStepped:Connect(function()
			local phone = isPhone()
			b.Visible = not phone
			if phone and kitStore and kitStore.Visible then
				local p0 = kitStore.AbsolutePosition - (ui :: any).AbsolutePosition
				float.Size = UDim2.fromOffset(kitStore.AbsoluteSize.X, kitStore.AbsoluteSize.Y)
				float.Position = UDim2.fromOffset(p0.X + kitStore.AbsoluteSize.X + 8, p0.Y)
				float.Visible = true
			else
				float.Visible = false
			end
		end)
		b.Activated:Connect(toggleBag)
		float.Activated:Connect(toggleBag)
		return
	end
	local bag = store:Clone() :: GuiButton
	bag.Name = "BagBtn"
	for _, d in bag:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		elseif d:IsA("TextLabel") and d.Text == "Store" then
			d.Text = "Bag"
		elseif d:IsA("ImageLabel") and d.Name ~= "Studs" then
			d.Image = ICONS.Bag
		elseif d:IsA("UIGradient") then
			d.Color = ColorSequence.new(hex("2FD0FF"), hex("0A9CF0"))
		end
	end
	bag.Parent = hudGui
	local storeHome = store.Position
	local moving = false
	local function overlapsOther(pos: Vector2, size: Vector2): boolean
		local ui = pg:FindFirstChild("GameUI")
		local left = ui and ui:FindFirstChild("HUD") and ui.HUD:FindFirstChild("Left")
		if not left then
			return false
		end
		for _, c in left:GetChildren() do
			if c:IsA("GuiButton") and c.Visible and c.AbsoluteSize.X > 4 then
				local a, s2 = c.AbsolutePosition, c.AbsoluteSize
				if pos.X < a.X + s2.X and a.X < pos.X + size.X and pos.Y < a.Y + s2.Y and a.Y < pos.Y + size.Y then
					return true
				end
			end
		end
		return false
	end
	local function place()
		if moving then
			return
		end
		moving = true
		local step = store.AbsoluteSize.Y + 10
		local above = storeHome - UDim2.fromOffset(0, step)
		store.Position = storeHome
		bag.Position = above
		task.wait()
		if overlapsOther(bag.AbsolutePosition, bag.AbsoluteSize) then
			bag.Position = storeHome
			store.Position = storeHome + UDim2.fromOffset(0, step)
		end
		bag.Size = store.Size
		bag.Visible = store.Visible
		moving = false
	end
	store:GetPropertyChangedSignal("Position"):Connect(function()
		if not moving then
			storeHome = store.Position -- the store script moved it (phone layout etc.)
			task.defer(place)
		end
	end)
	store:GetPropertyChangedSignal("Size"):Connect(function()
		task.defer(place)
	end)
	store:GetPropertyChangedSignal("Visible"):Connect(function()
		bag.Visible = store.Visible
	end)
	task.defer(place)
	task.delay(3, place) -- after the HUD settles
	bag.Activated:Connect(toggleBag)
end)

-- Live Animations (Spinning Rays + 3D Detail Preview Bob/Sway) -------------------------------------------------------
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
	if detModel and detModel.Parent then
		local bob = math.sin(now * 2.4) * 0.08
		detModel:PivotTo(CFrame.new(0, bob, 0) * CFrame.Angles(0, math.sin(now * 1.2) * 0.45, 0))
	end
end)

-- Responsive Scaling (clears Roblox Topbar!) -------------------------------------------------------------------------
local function fitToViewport()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local top = game:GetService("GuiService"):GetGuiInset().Y
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	-- per device: phone = short screen -> wide phone layout; tablet = touch with a tall screen -> PC layout scaled
	-- up to fill the screen (it was capped at ~half a tablet screen); PC -> unchanged
	local phone = vp.Y < 540 or vp.X < 900
	if not phone and touch then
		if PHONE then
			buildShell(false)
			if gui.Enabled then
				refresh()
			end
		end
		local availH = vp.Y - top - 8
		fitScale.Scale = math.min((vp.X - 24) / (W + TABW + 24), availH / (H + 28), 1.6)
		root.Position = UDim2.new(0.5, 0, 0, top + 4 + 28 * fitScale.Scale + H * fitScale.Scale / 2)
		return
	end
	if phone then
		-- phones (2026-11-29): own wide layout, scaled so it fills the height under Roblox's top bar
		-- (392 px sheet + 28 px of header that breaks out above it)
		local availH = vp.Y - top - 8
		local s = math.clamp(availH / (392 + 28), 0.4, 1)
		local phoneW = math.clamp(math.floor((vp.X - 16) / s) - 132, 760, 1100)
		s = math.min(s, (vp.X - 16) / (phoneW + 132))
		if not PHONE or W ~= phoneW then
			buildShell(true, phoneW)
			if gui.Enabled then
				refresh()
			end
		end
		fitScale.Scale = s
		root.Position = UDim2.new(0.5, 0, 0, top + 4 + 28 * s + H * s / 2)
	else
		if PHONE then
			buildShell(false)
			if gui.Enabled then
				refresh()
			end
		end
		fitScale.Scale = math.max(0.32, math.min((vp.X - 24) / (W + TABW + 24), (vp.Y - 68) / (H + 64), 1.02))
		root.Position = UDim2.fromScale(0.5, 0.525)
	end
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

