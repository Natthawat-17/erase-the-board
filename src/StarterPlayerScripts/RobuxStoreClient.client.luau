--!strict
-- ERASE THE BOARD: FOLK Stud Robux Store UI (runs identically in Lobby & Worlds 1, 2, 3).
-- Tabs: Featured (Starter Pack, Trails, Best Sellers), Passes (10 GamePasses + Gift Mode), Gems (4 packs), Boosts (Server 2x Cash/Speed, Summon Boss, Mega Wipe).
-- Also renders the Live Server Boost Countdown Banner and opens from HUD.Left.Store (Worlds) or Floating Store Button (Lobby).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Lighting = game:GetService("Lighting")

local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local remotes = RS:WaitForChild("Remotes")
local storeRemote = remotes:WaitForChild("RobuxStore") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local IS_LOBBY = game.PlaceId == C.LobbyPlaceId

-- FOLK Stud UI Design Tokens -----------------------------------------------------------------------------------------
local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local STUD = (C.PetIcons and C.PetIcons.Stud) or "rbxassetid://107625202330992"
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local FREDOKA = Font.new("rbxasset://fonts/families/FredokaOne.json")

local PAL = {
	gold   = { top = hex("FFE600"), bot = hex("FFA200") },
	green  = { top = hex("5AFF15"), bot = hex("00B424") },
	lime   = { top = hex("78FF2B"), bot = hex("10B830") },
	blue   = { top = hex("38BDF8"), bot = hex("0284C7") },
	purple = { top = hex("C084FC"), bot = hex("7E22CE") },
	pink   = { top = hex("F472B6"), bot = hex("DB2777") },
	red    = { top = hex("FF5252"), bot = hex("D50000") },
	grey   = { top = hex("9CA3AF"), bot = hex("4B5563") },
}

local W, H, TABW = 860, 595, 150

local function new(cls: string, props: { [string]: any }, parent: Instance?): any
	local obj = Instance.new(cls)
	for k, v in props do (obj :: any)[k] = v end
	if parent then obj.Parent = parent end
	return obj
end

local function ink(parent: Instance, thick: number?, col: Color3?)
	return new("UIStroke", {
		Thickness = thick or 3.5,
		Color = col or BLACK,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

local function addStuds(parent: Instance, color: Color3?, tr: number?, z: number?)
	return new("ImageLabel", {
		Name = "Studs", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Image = STUD, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(36, 36),
		ImageColor3 = color or WHITE, ImageTransparency = tr or 0.82, ZIndex = z or 1,
	}, parent)
end

local function makeGrad(parent: Instance, top: Color3, bot: Color3)
	return new("UIGradient", { Rotation = 90, Color = ColorSequence.new(top, bot) }, parent)
end

local function makeText(parent: Instance, txt: string, pos: UDim2, size: UDim2, col: Color3?, z: number?, strokeW: number?, align: Enum.TextXAlignment?)
	local l = new("TextLabel", {
		BackgroundTransparency = 1, Position = pos, Size = size,
		Text = txt, TextScaled = true, FontFace = FONT, TextColor3 = col or WHITE,
		TextXAlignment = align or Enum.TextXAlignment.Center, ZIndex = z or 5,
	}, parent)
	new("UIStroke", { Thickness = strokeW or 2.8, Color = BLACK, LineJoinMode = Enum.LineJoinMode.Round }, l)
	return l
end

local function makeBtn(parent: Instance, label: string, pos: UDim2, size: UDim2, pal: { top: Color3, bot: Color3 }, z: number?, radius: number?)
	local b = new("TextButton", {
		Position = pos, Size = size, BackgroundColor3 = WHITE,
		Text = "", AutoButtonColor = false, ClipsDescendants = true, ZIndex = z or 5,
	}, parent)
	new("UICorner", { CornerRadius = UDim.new(0, radius or 12) }, b)
	ink(b, 3)
	makeGrad(b, pal.top, pal.bot)
	addStuds(b, WHITE, 0.78, (z or 5) + 1)
	local l = makeText(b, label, UDim2.fromScale(0.06, 0.12), UDim2.fromScale(0.88, 0.76), WHITE, (z or 5) + 2, 2.6)
	l.Name = "Label"
	local sc = new("UIScale", { Scale = 1 }, b)
	b.MouseEnter:Connect(function()
		TweenService:Create(sc, TweenInfo.new(0.09), { Scale = 1.04 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(sc, TweenInfo.new(0.09), { Scale = 1 }):Play()
	end)
	return b, l
end

-- Live Price Cache (queries MarketplaceService once for real IDs) ------------------------------------------------------
local livePrices: { [string]: number } = {}
task.spawn(function()
	for _, gp in C.Robux.GamePasses do
		if gp.passId and gp.passId > 0 then
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(gp.passId, Enum.InfoType.GamePass)
			end)
			if ok and info and info.PriceInRobux then
				livePrices["pass_" .. gp.id] = info.PriceInRobux
			end
		end
	end
	for _, pr in C.Robux.Products do
		if pr.productId and pr.productId > 0 then
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(pr.productId, Enum.InfoType.Product)
			end)
			if ok and info and info.PriceInRobux then
				livePrices["prod_" .. pr.id] = info.PriceInRobux
			end
		end
	end
end)

local function priceStr(kind: string, id: string, fallback: number): string
	local p = livePrices[kind .. "_" .. id] or fallback
	return "R$ " .. C.comma(p)
end

-- Root ScreenGui & Shell ---------------------------------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "RobuxStoreUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
}, playerGui)

local dim = new("TextButton", {
	Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.42,
	Text = "", AutoButtonColor = false, ZIndex = 0,
}, gui)

local root = new("Frame", {
	Name = "Root", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(W + TABW, H), ZIndex = 1,
}, gui)
local fitScale = new("UIScale", { Name = "Fit", Scale = 1 }, root)
local popScale = new("UIScale", { Name = "Pop", Scale = 1 }, root)

-- Main White Studded Sheet
local sheet = new("Frame", {
	Name = "Sheet", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(W, H),
	BackgroundColor3 = hex("F8FAFC"), ClipsDescendants = true, ZIndex = 2,
}, root)
new("UICorner", { CornerRadius = UDim.new(0, 22) }, sheet)
ink(sheet, 4.5)
addStuds(sheet, hex("94A3B8"), 0.86, 2)

-- Top Breaking-Out Title Crest, Gems Pill, Gift Toggle & Close X
local titleBadge = new("Frame", {
	Name = "TitleBadge", Position = UDim2.fromOffset(22, -26), Size = UDim2.fromOffset(310, 56),
	BackgroundColor3 = WHITE, ZIndex = 15,
}, root)
new("UICorner", { CornerRadius = UDim.new(0, 16) }, titleBadge)
ink(titleBadge, 4)
makeGrad(titleBadge, PAL.gold.top, PAL.gold.bot)
addStuds(titleBadge, WHITE, 0.78, 16)
makeText(titleBadge, "★ ROBUX STORE", UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.8), WHITE, 17, 3.2)

local gemsPill = new("Frame", {
	Name = "GemsPill", Position = UDim2.fromOffset(348, -20), Size = UDim2.fromOffset(175, 44),
	BackgroundColor3 = hex("0F172A"), ZIndex = 15,
}, root)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, gemsPill)
ink(gemsPill, 3.5)
local gemsPillTxt = makeText(gemsPill, "💎 0", UDim2.fromScale(0.06, 0.12), UDim2.fromScale(0.88, 0.76), hex("38BDF8"), 16, 2.4)

local giftModeBtn, giftModeLbl = makeBtn(root, "🎁 GIFT: OFF", UDim2.fromOffset(538, -22), UDim2.fromOffset(188, 48), PAL.pink, 15, 14)

local closeBtn, _ = makeBtn(root, "X", UDim2.fromOffset(W - 44, -26), UDim2.fromOffset(56, 56), PAL.red, 18, 16)

-- Right Side Studded Tabs (Featured, Passes, Gems, Boosts)
local tabDefs = {
	{ id = "Featured", label = "★ FEATURED", pal = PAL.gold },
	{ id = "Passes",   label = "PASSES",     pal = PAL.green },
	{ id = "Gems",     label = "💎 GEMS",    pal = PAL.blue },
	{ id = "Boosts",   label = "⚡ BOOSTS",  pal = PAL.purple },
}
local tabBtns: { [string]: TextButton } = {}
for i, td in ipairs(tabDefs) do
	local tb = makeBtn(root, td.label, UDim2.fromOffset(W - 10, 58 + (i - 1) * 76), UDim2.fromOffset(TABW + 6, 64), td.pal, 1, 14)
	tb.Name = "Tab_" .. td.id
	tabBtns[td.id] = tb
end

-- Gift Target Selection Strip (visible inside sheet when Gift Mode = ON!)
local giftBar = new("Frame", {
	Name = "GiftBar", Position = UDim2.fromOffset(18, 38), Size = UDim2.fromOffset(W - 36, 54),
	BackgroundColor3 = hex("FDF2F8"), Visible = false, ZIndex = 8,
}, sheet)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, giftBar)
ink(giftBar, 3, hex("DB2777"))
local giftBarLabel = makeText(giftBar, "🎁 GIFT TO:", UDim2.fromOffset(12, 8), UDim2.fromOffset(145, 38), hex("EC4899"), 9, 2.2, Enum.TextXAlignment.Left)
local giftTargetScroll = new("ScrollingFrame", {
	Name = "Targets", Position = UDim2.fromOffset(162, 6), Size = UDim2.fromOffset(W - 212, 42),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
	ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X,
	CanvasSize = UDim2.new(0, 0, 0, 0), ZIndex = 9,
}, giftBar)
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center }, giftTargetScroll)

-- Main Scrollable Content Area
local scroll = new("ScrollingFrame", {
	Name = "Content", Position = UDim2.fromOffset(18, 42), Size = UDim2.fromOffset(W - 36, H - 58),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 8,
	ScrollBarImageColor3 = hex("64748B"), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(0, 0, 0, 0), ZIndex = 4,
}, sheet)

-- State --------------------------------------------------------------------------------------------------------------
local activeTab = "Featured"
local giftMode = false
local giftTargetUserId: number? = nil

local function setBlur(on: boolean)
	local b = Lighting:FindFirstChild("ETBStoreBlur") :: BlurEffect?
	if not b then
		b = Instance.new("BlurEffect")
		b.Name = "ETBStoreBlur"
		b.Size = 0
		b.Parent = Lighting
	end
	TweenService:Create(b :: BlurEffect, TweenInfo.new(0.16), { Size = if on then 8 else 0 }):Play()
end

local function refreshGiftBar()
	for _, ch in giftTargetScroll:GetChildren() do
		if ch:IsA("GuiObject") then ch:Destroy() end
	end
	local others = {}
	for _, p in Players:GetPlayers() do
		if p ~= player then table.insert(others, p) end
	end
	-- In Studio solo playtest, allow selecting self to preview gifting flow cleanly!
	if #others == 0 and RunService:IsStudio() then
		table.insert(others, player)
	end
	if #others == 0 then
		giftTargetUserId = nil
		makeText(giftTargetScroll, "No other players in this server yet!", UDim2.fromOffset(0, 0), UDim2.fromOffset(380, 36), hex("64748B"), 10, 1.5, Enum.TextXAlignment.Left)
		return
	end
	local found = false
	for _, p in others do
		if p.UserId == giftTargetUserId then found = true break end
	end
	if not found then giftTargetUserId = others[1].UserId end

	for _, p in others do
		local sel = (p.UserId == giftTargetUserId)
		local pb = makeBtn(giftTargetScroll, p.DisplayName, UDim2.fromOffset(0, 0), UDim2.fromOffset(152, 34), if sel then PAL.pink else PAL.grey, 10, 10)
		pb.Activated:Connect(function()
			Sounds.play("Click")
			giftTargetUserId = p.UserId
			refreshGiftBar()
		end)
	end
end

-- Card Builders ------------------------------------------------------------------------------------------------------
local function makeCard(parent: Instance, size: UDim2, accentHex: string, iconId: string, titleTxt: string, descTxt: string, tagTxt: string, btnTxt: string, btnPal: { top: Color3, bot: Color3 }, onPress: () -> ())
	local col = hex(accentHex)
	local card = new("Frame", {
		Size = size, BackgroundColor3 = WHITE, ClipsDescendants = true, ZIndex = 5,
	}, parent)
	new("UICorner", { CornerRadius = UDim.new(0, 18) }, card)
	ink(card, 3.5)
	makeGrad(card, col:Lerp(WHITE, 0.25), col:Lerp(BLACK, 0.22))
	addStuds(card, WHITE, 0.80, 5)

	-- Icon box
	local icWrap = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(88, 88), BackgroundColor3 = hex("0F172A"), BackgroundTransparency = 0.25,
		ClipsDescendants = true, ZIndex = 6,
	}, card)
	new("UICorner", { CornerRadius = UDim.new(0, 14) }, icWrap)
	ink(icWrap, 3)
	local ic = new("ImageLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Image = iconId, ScaleType = Enum.ScaleType.Crop, ZIndex = 7,
	}, icWrap)
	new("UICorner", { CornerRadius = UDim.new(0, 14) }, ic)

	-- Optional corner Tag pill
	if tagTxt ~= "" then
		local tg = new("Frame", {
			Position = UDim2.new(0, 6, 0, 6), Size = UDim2.fromOffset(78, 22),
			BackgroundColor3 = hex("FFE600"), ZIndex = 9,
		}, card)
		new("UICorner", { CornerRadius = UDim.new(0, 8) }, tg)
		ink(tg, 2)
		makeText(tg, tagTxt, UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.84), BLACK, 10, 0)
	end

	-- Title & Description
	local tLbl = makeText(card, titleTxt, UDim2.new(0, 110, 0, 10), UDim2.new(1, -122, 0, 30), WHITE, 7, 2.6, Enum.TextXAlignment.Left)
	local dLbl = makeText(card, descTxt, UDim2.new(0, 110, 0, 40), UDim2.new(1, -122, 0, 36), hex("F1F5F9"), 7, 1.8, Enum.TextXAlignment.Left)
	dLbl.TextWrapped = true

	-- Action Button
	local ab, al = makeBtn(card, btnTxt, UDim2.new(0, 110, 1, -48), UDim2.new(1, -122, 0, 38), btnPal, 8, 11)
	ab.Activated:Connect(function()
		Sounds.play("Click")
		onPress()
	end)
	return card, ab, al, tLbl, dLbl
end

local function renderTab()
	for _, ch in scroll:GetChildren() do
		ch:Destroy()
	end

	-- Adjust scroll position if Gift Bar is open
	giftBar.Visible = giftMode
	if giftMode then
		scroll.Position = UDim2.fromOffset(18, 98)
		scroll.Size = UDim2.fromOffset(W - 36, H - 114)
		refreshGiftBar()
	else
		scroll.Position = UDim2.fromOffset(18, 42)
		scroll.Size = UDim2.fromOffset(W - 36, H - 58)
	end

	-- Highlight active side tab
	for _, td in ipairs(tabDefs) do
		local b = tabBtns[td.id]
		if b then
			b.ZIndex = if td.id == activeTab then 4 else 1
			b.Position = UDim2.fromOffset(if td.id == activeTab then W - 4 else W - 12, b.Position.Y.Offset)
		end
	end

	local pad = new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 10) }, scroll)

	local function makePassCard(parent: Instance, gp: any, cardW: number)
		local owned = player:GetAttribute("GP_" .. gp.id) == true
		if giftMode then
			local bTxt = "🎁 GIFT " .. priceStr("pass", gp.id, gp.price)
			makeCard(parent, UDim2.fromOffset(cardW, 128), gp.color, gp.icon, gp.name, gp.desc, "GIFT", bTxt, PAL.pink, function()
				if giftTargetUserId then
					storeRemote:FireServer("GiftPass", gp.id, giftTargetUserId)
				end
			end)
		else
			local bTxt = if owned then "OWNED ✓" else priceStr("pass", gp.id, gp.price)
			local bPal = if owned then PAL.grey else PAL.green
			if gp.id == "AutoSell" and owned then
				local isOff = player:GetAttribute("AutoSellOff") == true
				bTxt = if isOff then "AUTO-SELL: OFF" else "AUTO-SELL: ON ✓"
				bPal = if isOff then PAL.grey else PAL.blue
			end
			makeCard(parent, UDim2.fromOffset(cardW, 128), gp.color, gp.icon, gp.name, gp.desc, gp.tag, bTxt, bPal, function()
				if gp.id == "AutoSell" and owned then
					storeRemote:FireServer("ToggleAutoSell")
				elseif not owned then
					storeRemote:FireServer("BuyPass", gp.id)
				end
			end)
		end
	end

	local function makeProdCard(parent: Instance, pr: any, cardW: number)
		local claimed = pr.once and player:GetAttribute("Own_" .. pr.id) == true
		local lockedLobby = pr.worldOnly and IS_LOBBY
		local bTxt = if claimed then "CLAIMED ✓" elseif lockedLobby then "IN WORLD ONLY" else priceStr("prod", pr.id, pr.price)
		local bPal = if claimed or lockedLobby then PAL.grey else PAL.gold
		local card = makeCard(parent, UDim2.fromOffset(cardW, 128), pr.color, pr.icon, pr.name, pr.desc, pr.tag, bTxt, bPal, function()
			if not claimed and not lockedLobby then
				storeRemote:FireServer("BuyProduct", pr.id)
			end
		end)
		-- If TrailBundle or VIP/StarterPack is owned, let player toggle Trail right on the TrailBundle card!
		if pr.id == "TrailBundle" and (claimed or player:GetAttribute("GP_VIP") == true or player:GetAttribute("Own_StarterPack") == true) then
			local curTrail = player:GetAttribute("ActiveTrail") or "Off"
			local ab = card:FindFirstChildOfClass("TextButton")
			if ab then
				local lbl = ab:FindFirstChild("Label") :: TextLabel?
				if lbl then lbl.Text = "TRAIL: " .. string.upper(tostring(curTrail)) .. " (CLICK)" end
				ab.Activated:Connect(function()
					local canR = player:GetAttribute("Own_TrailBundle") == true
					local nextT = if curTrail == "Off" then "Gold" elseif curTrail == "Gold" and canR then "Rainbow" else "Off"
					storeRemote:FireServer("SetTrail", nextT)
				end)
			end
		end
	end

	if activeTab == "Featured" then
		new("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)

		-- Hero Banner: Starter Pack!
		local sp = C.RobuxProdById.StarterPack
		if sp then
			local claimed = player:GetAttribute("Own_StarterPack") == true
			local hero = new("Frame", {
				Name = "StarterHero", Size = UDim2.new(1, 0, 0, 152), BackgroundColor3 = WHITE,
				ClipsDescendants = true, LayoutOrder = 1, ZIndex = 5,
			}, scroll)
			new("UICorner", { CornerRadius = UDim.new(0, 20) }, hero)
			ink(hero, 4)
			makeGrad(hero, hex("FFE600"), hex("FF6B00"))
			addStuds(hero, WHITE, 0.78, 5)
			local hIc = new("ImageLabel", {
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0),
				Size = UDim2.fromOffset(118, 118), BackgroundTransparency = 1,
				Image = sp.icon, ScaleType = Enum.ScaleType.Crop, ZIndex = 7,
			}, hero)
			new("UICorner", { CornerRadius = UDim.new(0, 16) }, hIc)
			ink(hIc, 3.5)
			makeText(hero, "★ STARTER PACK (LIMITED 1× VALUE!) ★", UDim2.new(0, 150, 0, 12), UDim2.new(1, -166, 0, 36), WHITE, 7, 3.2, Enum.TextXAlignment.Left)
			local d = makeText(hero, "+150 GEMS  •  15 MIN 2× CASH  •  +$500 CASH  •  GOLD SPARKLE TRAIL", UDim2.new(0, 150, 0, 50), UDim2.new(1, -166, 0, 34), hex("FFFBEB"), 7, 2.2, Enum.TextXAlignment.Left)
			d.TextWrapped = true
			local hb = makeBtn(hero, if claimed then "CLAIMED ✓" else "BUY " .. priceStr("prod", sp.id, sp.price), UDim2.new(0, 150, 1, -54), UDim2.fromOffset(260, 42), if claimed then PAL.grey else PAL.green, 8, 12)
			hb.Activated:Connect(function()
				Sounds.play("Click")
				if not claimed then storeRemote:FireServer("BuyProduct", sp.id) end
			end)
		end

		-- Featured Grid (Trails + Top 3 Best-Seller Passes)
		local grid = new("Frame", {
			Name = "FeatGrid", Size = UDim2.new(1, 0, 0, 272), BackgroundTransparency = 1, LayoutOrder = 2, ZIndex = 4,
		}, scroll)
		new("UIGridLayout", {
			CellSize = UDim2.fromOffset(396, 128), CellPadding = UDim2.fromOffset(12, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, grid)
		if C.RobuxProdById.TrailBundle then makeProdCard(grid, C.RobuxProdById.TrailBundle, 396) end
		for _, pid in ipairs({ "VIP", "Cash2x", "AutoSell" }) do
			if C.RobuxPassById[pid] then makePassCard(grid, C.RobuxPassById[pid], 396) end
		end

	elseif activeTab == "Passes" then
		new("UIGridLayout", {
			CellSize = UDim2.fromOffset(396, 128), CellPadding = UDim2.fromOffset(12, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, scroll)
		for _, gp in C.Robux.GamePasses do
			makePassCard(scroll, gp, 396)
		end

	elseif activeTab == "Gems" then
		new("UIGridLayout", {
			CellSize = UDim2.fromOffset(396, 146), CellPadding = UDim2.fromOffset(12, 14),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, scroll)
		for _, pr in C.Robux.Products do
			if pr.tab == "Gems" then makeProdCard(scroll, pr, 396) end
		end

	elseif activeTab == "Boosts" then
		new("UIGridLayout", {
			CellSize = UDim2.fromOffset(396, 146), CellPadding = UDim2.fromOffset(12, 14),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, scroll)
		for _, pr in C.Robux.Products do
			if pr.tab == "Boosts" then makeProdCard(scroll, pr, 396) end
		end
	end
end

-- Open / Close Window ------------------------------------------------------------------------------------------------
local function setOpen(open: boolean)
	if open == gui.Enabled then return end
	gui.Enabled = open
	setBlur(open)
	if open then
		Sounds.play("Whoosh", { volume = 0.55 })
		renderTab()
		popScale.Scale = 0.85
		TweenService:Create(popScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

for _, td in ipairs(tabDefs) do
	tabBtns[td.id].Activated:Connect(function()
		Sounds.play("Click")
		activeTab = td.id
		renderTab()
	end)
end

giftModeBtn.Activated:Connect(function()
	Sounds.play("Click")
	giftMode = not giftMode
	giftModeLbl.Text = if giftMode then "🎁 GIFT: ON" else "🎁 GIFT: OFF"
	if giftMode then activeTab = "Passes" end
	renderTab()
end)

closeBtn.Activated:Connect(function() Sounds.play("Click"); setOpen(false) end)
dim.Activated:Connect(function() setOpen(false) end)

UIS.InputBegan:Connect(function(io, gp)
	if not gp and gui.Enabled and io.KeyCode == Enum.KeyCode.Escape then
		setOpen(false)
	end
end)

-- Live Attribute & Server Events Sync --------------------------------------------------------------------------------
local function updateGemsPill()
	gemsPillTxt.Text = "💎 " .. C.comma(player:GetAttribute("Gems") or 0)
end
player:GetAttributeChangedSignal("Gems"):Connect(updateGemsPill)
updateGemsPill()

player.AttributeChanged:Connect(function(attr)
	if gui.Enabled and (attr:sub(1, 3) == "GP_" or attr:sub(1, 4) == "Own_" or attr == "ActiveTrail" or attr == "AutoSellOff") then
		renderTab()
	end
end)
Players.PlayerAdded:Connect(function() if gui.Enabled and giftMode then refreshGiftBar() end end)
Players.PlayerRemoving:Connect(function() if gui.Enabled and giftMode then refreshGiftBar() end end)

storeRemote.OnClientEvent:Connect(function(kind: string)
	if kind == "unlocked" or kind == "gifted" then
		Sounds.play("Fanfare")
		if gui.Enabled then renderTab() end
	end
end)

-- Responsive Viewport Scaling (PC, Tablet, Phone) --------------------------------------------------------------------
local function fitToViewport()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local top = GuiService:GetGuiInset().Y
	local availW = vp.X - 24
	local availH = vp.Y - top - 36
	local s = math.clamp(math.min(availW / (W + TABW + 16), availH / (H + 44)), 0.34, 1.04)
	fitScale.Scale = s
	root.Position = UDim2.new(0.5, 0, 0, top + 20 + (H * s) * 0.5)
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local cam = workspace.CurrentCamera
	if cam then cam:GetPropertyChangedSignal("ViewportSize"):Connect(fitToViewport); fitToViewport() end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitToViewport)
end
fitToViewport()

-- ====================================================================================================================
-- HUD STORE BUTTON (Worlds: uses HUD.Left.Store | Lobby: floating left-side Store button)
-- ====================================================================================================================
local function hookStoreButton()
	if not IS_LOBBY then
		local gameUI = playerGui:WaitForChild("GameUI", 8)
		local hud = gameUI and gameUI:FindFirstChild("HUD")
		local left = hud and hud:FindFirstChild("Left")
		local storeBtn = left and left:FindFirstChild("Store") :: GuiButton?
		if storeBtn then
			storeBtn.Visible = true
			storeBtn.LayoutOrder = 4
			-- Ensure clean "Store" label & vibrant gold styling
			local ic = storeBtn:FindFirstChild("Icon", true)
			if ic and ic:IsA("ImageLabel") then
				ic.Image = "rbxassetid://100087479278314" -- Treasure chest Starter/Store icon!
			end
			for _, d in storeBtn:GetDescendants() do
				if d:IsA("TextLabel") and (d.Name == "Title" or d.Name == "Text" or d.Name == "InnerText") then
					d.Text = "Store"
				end
			end
			storeBtn.Activated:Connect(function()
				Sounds.play("Click")
				setOpen(not gui.Enabled)
			end)
			return
		end
	end

	-- Fallback / Lobby floating Store HUD Button!
	local hudGui = new("ScreenGui", {
		Name = "RobuxStoreHUD", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 6,
	}, playerGui)
	local fb = new("TextButton", {
		Name = "StoreBtn", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.46, 0),
		Size = UDim2.fromOffset(74, 74), BackgroundColor3 = WHITE, Text = "", AutoButtonColor = false,
		ClipsDescendants = true,
	}, hudGui)
	new("UICorner", { CornerRadius = UDim.new(0, 14) }, fb)
	ink(fb, 3.5)
	makeGrad(fb, PAL.gold.top, PAL.gold.bot)
	addStuds(fb, WHITE, 0.80, 1)
	local fi = new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.42), Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.76, 0.76), BackgroundTransparency = 1,
		Image = "rbxassetid://100087479278314", ScaleType = Enum.ScaleType.Fit, ZIndex = 2,
	}, fb)
	local fl = makeText(fb, "Store", UDim2.fromScale(0.05, 0.68), UDim2.fromScale(0.9, 0.3), WHITE, 3, 2.4)
	fl.FontFace = FREDOKA
	fb.Activated:Connect(function()
		Sounds.play("Click")
		setOpen(not gui.Enabled)
	end)
end
task.spawn(hookStoreButton)

-- ====================================================================================================================
-- LIVE SERVER-WIDE BOOST COUNTDOWN BANNER (Top Center below CleanBar)
-- ====================================================================================================================
local boostGui = new("ScreenGui", {
	Name = "ServerBoostHUD", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 7,
}, playerGui)
local boostRow = new("Frame", {
	Name = "BoostRow", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56),
	Size = UDim2.fromOffset(600, 32), BackgroundTransparency = 1,
}, boostGui)
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10),
}, boostRow)

local function makeBoostPill(name: string, colA: Color3, colB: Color3)
	local f = new("Frame", {
		Name = name, Size = UDim2.fromOffset(265, 30), BackgroundColor3 = WHITE, Visible = false,
	}, boostRow)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, f)
	ink(f, 2.5)
	makeGrad(f, colA, colB)
	local l = makeText(f, "", UDim2.fromScale(0.04, 0.08), UDim2.fromScale(0.92, 0.84), WHITE, 3, 2.0)
	l.FontFace = FREDOKA
	return f, l
end

local cashPill, cashPillLbl = makeBoostPill("CashBoost", hex("FFE600"), hex("FF8800"))
local spdPill, spdPillLbl = makeBoostPill("SpeedBoost", hex("38BDF8"), hex("2563EB"))

local function fmtClock(sec: number): string
	return string.format("%d:%02d", sec // 60, sec % 60)
end

task.spawn(function()
	while true do
		task.wait(0.5)
		local now = os.time()
		local cLeft = (RS:GetAttribute("ServerCash2xUntil") or 0) - now
		if cLeft > 0 then
			local by = RS:GetAttribute("ServerCash2xBy") or "Player"
			cashPillLbl.Text = string.format("⚡ 2× CASH (%s) • %s", fmtClock(cLeft), tostring(by))
			cashPill.Visible = true
		else
			cashPill.Visible = false
		end
		local sLeft = (RS:GetAttribute("ServerSpeed2xUntil") or 0) - now
		if sLeft > 0 then
			local by = RS:GetAttribute("ServerSpeed2xBy") or "Player"
			spdPillLbl.Text = string.format("⚡ 2× SPEED (%s) • %s", fmtClock(sLeft), tostring(by))
			spdPill.Visible = true
		else
			spdPill.Visible = false
		end
	end
end)
