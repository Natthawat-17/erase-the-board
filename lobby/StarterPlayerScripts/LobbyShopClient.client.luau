-- LOBBY client: FOLK Stud UI GEM SHOP & GARAGE (matches LobbyPetGachaClient FOLK Stud visual system!)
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
local remote = RS:WaitForChild("Remotes"):WaitForChild("Cosmetic") :: RemoteEvent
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
			Sounds.play("Click")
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
	local tabDefs = {
		{ id = "SHOP", label = "Shop", pal = PAL.lime, icon = ICONS.ShopBag },
		{ id = "GARAGE", label = "Garage", pal = PAL.purple, icon = ICONS.Chest },
	}
	for i, td in tabDefs do
		local ty = 22 + (i - 1) * L.tabStep
		shadow(stage, "Tab_" .. td.id, L.tabX, ty, L.tabW, L.tabH, 16, 1)
		local b = makeButton(stage, "Tab_" .. td.id, L.tabX, ty, L.tabW, L.tabH, 16, td.pal, 3, { lip = 6 })
		sticker(b, "TabArt", td.icon, L.tabW / 2, L.tabArtY, L.tabArt, 5)
		text(b, "Label", td.label, L.tabW / 2, L.tabH - 34, L.tabLbl, 7, WHITE)
		sideTabs[td.id] = b
	end

	-- Category Slot Bar inside Top of Sheet (5 FOLK studded slot pills)
	local slotRow = new("Frame", {
		Name = "SlotRow", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(18, L.slotY), Size = UDim2.fromOffset(W - 36, L.slotH + 2), ZIndex = 4,
	}, win)
	local slotCount = #C.CosSlots
	local slotGap = 8
	local slotW = math.floor(((W - 36) - (slotCount - 1) * slotGap) / slotCount)
	for i, s in C.CosSlots do
		local sx = (i - 1) * (slotW + slotGap)
		local b = makeButton(slotRow, "Slot_" .. s, sx, 0, slotW, L.slotH, 12, PAL.blue, 4, { stroke = 3.5, lip = 4 })
		text(b, "Label", C.CosSlotNames[s], slotW / 2, L.slotH / 2 - 2, L.slotLbl, 6, WHITE)
		slotTabs[s] = b
	end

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
local mode = "SHOP"
local slot = C.CosSlots[1]
local selectedId: string? = nil
local detModel: Model? = nil

local function owns(id: string): boolean
	return C.ownsCos(player, id)
end
local function worn(s: string): string
	return player:GetAttribute("Eq_" .. s) or ""
end
local function itemsShown(): { any }
	local list = {}
	for _, c in C.Cosmetics do
		if c.slot == slot and (mode == "SHOP" or owns(c.id)) then
			table.insert(list, c)
		end
	end
	return list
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

local function refreshDetail()
	for _, ch in detStage:GetChildren() do
		ch:Destroy()
	end
	detModel = nil
	local item = selectedId and C.CosmeticById[selectedId]
	local gems = player:GetAttribute("Gems") or 0
	layoutAct(nil)

	if not item then
		local pal = PAL.cyan
		detCard.BackgroundColor3 = pal[3]
		detGrad.Color = ColorSequence.new(pal[1], pal[2])
		detRarity.Text = "STANDARD"
		detName.Text = DEFAULT_NAME[slot] or "DEFAULT"
		detDesc.Text = "The standard look. Take off what you wear in this slot."
		detSkillBg.Visible = false
		detSlotLbl.Text = C.CosSlotNames[slot] or slot:upper()
		detModel = buildPreview(detStage, nil, slot, 0, 0, L.prevSize, L.prevSize, 5)
		local on = worn(slot) == ""
		actIcon.Visible = false
		actLbl.Position = UDim2.fromOffset(L.actW / 2, L.actY)
		actLbl.Text = if on then "WEARING ✓" else "WEAR DEFAULT"
		setBtnPal(actB, if on then PAL.grey else PAL.cyan)
		actB:SetAttribute("Enabled", not on)
		return
	end

	local pal = RARITY_PAL[item.rarity] or PAL.blue
	detCard.BackgroundColor3 = pal[3]
	detGrad.Color = ColorSequence.new(pal[1], pal[2])
	detRarity.Text = string.upper(item.rarity)
	detName.Text = item.name:upper()
	detDesc.Text = item.desc
	detSlotLbl.Text = C.CosSlotNames[item.slot] or item.slot:upper()
	if item.skill then
		detSkillBg.Visible = true
		-- phones: the footnote does not fit next to the preview
		detSkill.Text = "★ SKILL: " .. item.skill .. (if PHONE then "" else "\n(Matches your strongest world tool)")
	else
		detSkillBg.Visible = false
	end
	detModel = buildPreview(detStage, item, slot, 0, 0, L.prevSize, L.prevSize, 5)

	local have = owns(item.id)
	local on = worn(item.slot) == item.id
	if mode == "SHOP" and not have then
		local can = gems >= item.price
		local rit = C.robuxItem and C.robuxItem("cosmetic", item.id)
		layoutAct(rit)
		local bw = if rit then L.actW - L.robuxW - 8 else L.actW
		actIcon.Visible = true
		actLbl.Position = UDim2.fromOffset(bw / 2 + 16, L.actY)
		actLbl.Text = if rit then C.comma(item.price) else ("BUY " .. C.comma(item.price))
		setBtnPal(actB, if can then PAL.lime else PAL.grey)
		actB:SetAttribute("Enabled", can)
	elseif on then
		actIcon.Visible = false
		actLbl.Position = UDim2.fromOffset(L.actW / 2, L.actY)
		actLbl.Text = "TAKE OFF"
		setBtnPal(actB, PAL.red)
		actB:SetAttribute("Enabled", true)
	else
		actIcon.Visible = false
		actLbl.Position = UDim2.fromOffset(L.actW / 2, L.actY)
		actLbl.Text = "WEAR NOW"
		setBtnPal(actB, PAL.lime)
		actB:SetAttribute("Enabled", true)
	end
end

local function refresh()
	local gems = player:GetAttribute("Gems") or 0
	gemsLabel.Text = C.comma(gems)
	setShadowText(stage, "Title", if mode == "SHOP" then "Gem Shop" else "Garage")
	setStickerImage(headerIcon, if mode == "SHOP" then ICONS.ShopBag else ICONS.Chest)

	for id, b in sideTabs do
		local ol = b:FindFirstChild("Outline") :: UIStroke?
		if ol then
			ol.Color = if id == mode then hex("FFE600") else BLACK
			ol.Thickness = if id == mode then 5 else 4
		end
	end
	for s, b in slotTabs do
		setBtnPal(b, if s == slot then PAL.gold else PAL.blue)
		local ol = b:FindFirstChild("Outline") :: UIStroke?
		if ol then
			ol.Color = if s == slot then BLACK else BLACK
			ol.Thickness = if s == slot then 4 else 3
		end
	end

	for _, ch in listContent:GetChildren() do
		ch:Destroy()
	end
	local shown = itemsShown()
	local entries: { any } = {}
	if mode == "GARAGE" then
		table.insert(entries, false) -- false = DEFAULT card
	end
	for _, it in shown do
		table.insert(entries, it)
	end

	-- Validate selection
	local sel = selectedId and C.CosmeticById[selectedId]
	if not sel or sel.slot ~= slot or (mode == "GARAGE" and not owns(sel.id)) then
		selectedId = if mode == "GARAGE" then (if worn(slot) ~= "" then worn(slot) else nil) elseif shown[1] then shown[1].id else nil
	end

	local cols, cardW, cardH, gap = L.cols, L.cardW, L.cardH, L.gap
	for idx, entry in entries do
		local item = if entry == false then nil else entry
		local id = if item then item.id else "DEFAULT"
		local pal = if item then (RARITY_PAL[item.rarity] or PAL.blue) else PAL.cyan
		local isSel = (selectedId or "DEFAULT") == id
		local isWorn = if item then worn(item.slot) == item.id else worn(slot) == ""
		local isOwned = if item then owns(item.id) else true

		local colIdx = (idx - 1) % cols
		local rowIdx = math.floor((idx - 1) / cols)
		local tx, ty = colIdx * (cardW + gap), rowIdx * (cardH + gap)

		shadow(listContent, "CS_" .. id, tx, ty, cardW, cardH, 14, 1)
		local card = makeButton(listContent, "Card_" .. id, tx, ty, cardW, cardH, 14, pal, 3, { lip = 6, stroke = if isSel then 5 else 3.5 })
		local ol = card:FindFirstChild("Outline") :: UIStroke?
		if ol and isSel then
			ol.Color = hex("FFE600")
		end
		if item and (item.rarity == "Epic" or item.rarity == "Legendary" or item.rarity == "Mythic") then
			rays(card, cardW / 2, L.raysY, 150, 3, WHITE, 0.28)
		end

		buildPreview(card, item, slot, L.prev[1], L.prev[2], L.prev[3], L.prev[4], 4)

		local nm = new("TextLabel", {
			Name = "Nm", BackgroundTransparency = 1, FontFace = FONT,
			Text = if item then item.name else "DEFAULT", TextSize = L.nameMax - 1, TextColor3 = WHITE,
			TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cardW / 2, L.nameY), Size = UDim2.fromOffset(cardW - 14, 24), ZIndex = 5,
		}, card)
		new("UIStroke", { Thickness = 2.4, Color = BLACK, LineJoinMode = TEXT_JOIN }, nm)
		new("UITextSizeConstraint", { MaxTextSize = L.nameMax, MinTextSize = 10 }, nm)

		-- Status / Price Pill at bottom of card
		local pillBg = rect(card, "StatusPill", 14, L.pillY, cardW - 28, L.pillH, 10, 5, BLACK)
		pillBg.BackgroundTransparency = 0.35
		ink(pillBg, 2.5)
		if isWorn then
			pillBg.BackgroundColor3 = hex("2BE000")
			pillBg.BackgroundTransparency = 0
			text(pillBg, "Txt", "★ WEARING", (cardW - 28) / 2, L.pillH / 2 - 1, L.pillTxt, 6, WHITE)
		elseif isOwned then
			pillBg.BackgroundColor3 = hex("0A9CF0")
			pillBg.BackgroundTransparency = 0
			text(pillBg, "Txt", "✔ OWNED", (cardW - 28) / 2, L.pillH / 2 - 1, L.pillTxt, 6, WHITE)
		elseif item then
			local rit = C.robuxItem and C.robuxItem("cosmetic", item.id)
			local pw = cardW - 28
			if rit then
				-- gem price on the left half, Robux price in a purple chip on the right (2026-12-01)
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

		if item then
			text(card, "Rar", string.upper(item.rarity), 10, 14, L.rarTxt, 6, pal[1]:Lerp(WHITE, 0.45), "left")
		end

		onClick(card, function()
			selectedId = item and item.id
			refresh()
		end)
	end

	local rows = math.max(1, math.ceil(#entries / cols))
	local totalH = rows * (cardH + gap) + 12
	listContent.Size = UDim2.fromOffset(L.contentW, totalH)
	listScroll.CanvasSize = UDim2.fromOffset(0, totalH + 10)
	emptyLbl.Visible = mode == "GARAGE" and #shown == 0
	refreshDetail()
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
			selectedId = nil
			refresh()
		end)
	end
	for s, b in slotTabs do
		onClick(b, function()
			slot = s
			selectedId = nil
			refresh()
		end)
	end
	onClick(robuxB, function()
		local item = selectedId and C.CosmeticById[selectedId]
		local rit = item and C.robuxItem and C.robuxItem("cosmetic", item.id)
		local sr = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("RobuxStore") :: RemoteEvent?
		if rit and sr and not owns(item.id) then
			sr:FireServer("BuyItem", rit.productId)
		end
	end)
	onClick(actB, function()
		local item = selectedId and C.CosmeticById[selectedId]
		if not item then
			remote:FireServer("Unequip", slot)
		elseif mode == "SHOP" and not owns(item.id) then
			remote:FireServer("Buy", item.id)
		elseif worn(item.slot) == item.id then
			remote:FireServer("Unequip", item.slot)
		else
			remote:FireServer("Equip", item.id)
		end
	end)
end
wireShell()

UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and gui.Enabled and input.KeyCode == Enum.KeyCode.Escape then
		closeWindow()
	end
end)

-- Remote & Attribute Events ------------------------------------------------------------------------------------------
remote.OnClientEvent:Connect(function(kind: string, arg: any)
	if kind == "open" then
		mode = if arg == "GARAGE" then "GARAGE" else "SHOP"
		selectedId = nil
		gui.Enabled = true
		setBlur(true)
		Sounds.play("Whoosh", { volume = 0.6 })
		stagePop.Scale = 0.85
		TweenService:Create(stagePop, BACK, { Scale = 1 }):Play()
		refresh()
	elseif kind == "bought" and gui.Enabled then
		selectedId = arg
		Sounds.play("Fanfare")
		buyFlash.BackgroundTransparency = 0.25
		TweenService:Create(buyFlash, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		refresh()
	end
end)

local function liveRefresh()
	if gui.Enabled then
		refresh()
	end
end
player:GetAttributeChangedSignal("Gems"):Connect(liveRefresh)
player:GetAttributeChangedSignal("CosOwned"):Connect(liveRefresh)
for _, s in C.CosSlots do
	player:GetAttributeChangedSignal("Eq_" .. s):Connect(liveRefresh)
end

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
