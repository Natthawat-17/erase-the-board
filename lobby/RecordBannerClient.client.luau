-- NEW RECORD banner (Claude, 2026-12-07): big centre banner when anyone in the game gets into a Top 10
-- (RecordServer -> Remotes.RecordBreak). Same script in all 4 places (StarterPlayerScripts.RecordBannerClient).
-- Shows: headshot, name, which record (FASTEST CLEAN world + SOLO/DUO/TRIO/SQUAD, or TOP ERASERS), rank badge and the
-- time / amount. #1 = gold "WORLD RECORD!" with confetti; #2-#10 = "NEW RECORD!". Banners queue, ~4.5 s each.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local remote = RS:WaitForChild("Remotes"):WaitForChild("RecordBreak", 60) :: RemoteEvent?
if not remote then
	return
end
local okS, Sounds = pcall(function()
	return require(RS.Shared.Sounds)
end)
local okC, C = pcall(function()
	return require(RS.Shared.Config)
end)

local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy) -- same as the game UI
local PARTY = { "SOLO", "DUO", "TRIO", "SQUAD" }
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)

local function comma(n: number): string
	if okC and C and C.comma then
		return C.comma(n)
	end
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end
local function clock(tenths: number): string
	local s = tenths / 10
	return string.format("%d:%04.1f", math.floor(s / 60), s % 60)
end

local gui = Instance.new("ScreenGui")
gui.Name = "RecordBanner"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 60
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	if parent then
		i.Parent = parent
	end
	return i
end
local function stroke(parent: Instance, t: number, col: Color3?)
	return new("UIStroke", { Thickness = t, Color = col or BLACK, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, parent)
end
local function textLbl(parent: Instance, name: string, txt: string, size: number, pos: UDim2, col: Color3, anchor: Vector2?, z: number?): TextLabel
	local l = new("TextLabel", {
		Name = name, Text = txt, TextSize = size, FontFace = FONT, TextColor3 = col, BackgroundTransparency = 1,
		AnchorPoint = anchor or Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(0, size + 6),
		AutomaticSize = Enum.AutomaticSize.X, ZIndex = z or 5,
	}, parent)
	stroke(l, math.max(2, math.floor(size / 9)))
	return l
end

local function confetti(gold: boolean)
	local cols = if gold
		then { Color3.fromRGB(255, 214, 0), Color3.fromRGB(255, 150, 0), WHITE, Color3.fromRGB(255, 80, 80) }
		else { Color3.fromRGB(0, 220, 255), Color3.fromRGB(140, 255, 0), Color3.fromRGB(255, 214, 0), Color3.fromRGB(255, 90, 200) }
	for _ = 1, if gold then 70 else 36 do
		local f = new("Frame", {
			BackgroundColor3 = cols[math.random(#cols)], BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(math.random(), 0, -0.05, 0), Size = UDim2.fromOffset(math.random(8, 14), math.random(12, 20)),
			Rotation = math.random(0, 360), ZIndex = 2,
		}, gui)
		local t = 2.2 + math.random() * 1.6
		TweenService:Create(f, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(f.Position.X.Scale + (math.random() - 0.5) * 0.25, 0, 1.08, 0),
			Rotation = f.Rotation + math.random(-540, 540),
		}):Play()
		task.delay(t, function()
			f:Destroy()
		end)
	end
end

local queue: { any } = {}
local busy = false

local function play(msg: any)
	local rank = tonumber(msg.rank) or 10
	local top1 = rank == 1
	local main = if top1 then Color3.fromRGB(255, 200, 0) else Color3.fromRGB(0, 190, 255)
	local deep = if top1 then Color3.fromRGB(255, 110, 0) else Color3.fromRGB(120, 70, 255)

	-- what record, what number
	local what, detail
	if msg.kind == "fastest" then
		what = "FASTEST CLEAN"
		detail = string.format("WORLD %d  •  %s  •  %s", tonumber(msg.world) or 1, PARTY[tonumber(msg.party) or 1] or "SOLO", clock(tonumber(msg.tenths) or 0))
	else
		what = "TOP ERASERS"
		detail = comma(tonumber(msg.value) or 0) .. " INK ERASED"
	end

	local root = new("Frame", {
		Name = "Banner", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(620, 178), BackgroundTransparency = 1, ZIndex = 3,
	}, gui)
	local fit = new("UIScale", { Scale = 0 }, root)
	local cam = workspace.CurrentCamera
	local vpX = if cam then cam.ViewportSize.X else 1280
	local targetScale = math.clamp((vpX - 24) / 620, 0.5, 1.15)

	-- rays behind
	local rays = new("ImageLabel", {
		Name = "Rays", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(760, 760),
		BackgroundTransparency = 1, Image = if okC and C and C.PetIcons and C.PetIcons.Rays then C.PetIcons.Rays else "", ImageColor3 = main, ImageTransparency = 0.35, ZIndex = 2,
	}, root)

	local card = new("Frame", {
		Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(600, 120),
		BackgroundColor3 = WHITE, ZIndex = 4, ClipsDescendants = true,
	}, root)
	new("UICorner", { CornerRadius = UDim.new(0, 18) }, card)
	stroke(card, 5)
	new("UIGradient", { Color = ColorSequence.new(main, deep), Rotation = 90 }, card)
	-- shine sweep
	local shine = new("Frame", {
		Name = "Shine", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.3, 0.5), Size = UDim2.new(0, 70, 2, 0),
		Rotation = 20, BackgroundColor3 = WHITE, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 5,
	}, card)

	-- headshot
	local head = new("ImageLabel", {
		Name = "Head", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(92, 92),
		BackgroundColor3 = Color3.fromRGB(30, 34, 48), ZIndex = 6,
	}, card)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, head)
	stroke(head, 4, WHITE)
	task.spawn(function()
		local ok, img = pcall(Players.GetUserThumbnailAsync, Players, tonumber(msg.userId) or 1, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		if ok and head.Parent then
			head.Image = img
		end
	end)

	-- texts
	local name = tostring(msg.name or "Someone")
	if #name > 26 then
		name = name:sub(1, 25) .. "…"
	end
	textLbl(card, "Name", name, 30, UDim2.new(0, 122, 0, 34), WHITE, Vector2.new(0, 0.5), 6)
	textLbl(card, "What", what, 22, UDim2.new(0, 122, 0, 66), Color3.fromRGB(255, 240, 120), Vector2.new(0, 0.5), 6)
	textLbl(card, "Detail", detail, 18, UDim2.new(0, 122, 0, 94), WHITE, Vector2.new(0, 0.5), 6)

	-- rank badge
	local badge = new("Frame", {
		Name = "Rank", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(96, 96),
		BackgroundColor3 = if top1 then Color3.fromRGB(255, 60, 60) else Color3.fromRGB(30, 34, 48), ZIndex = 6, Rotation = -8,
	}, card)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, badge)
	stroke(badge, 4, WHITE)
	textLbl(badge, "Hash", "RANK", 15, UDim2.fromScale(0.5, 0.24), WHITE, nil, 7)
	textLbl(badge, "Num", "#" .. rank, if rank >= 10 then 36 else 44, UDim2.fromScale(0.5, 0.62), Color3.fromRGB(255, 230, 0), nil, 7)

	-- title on top of the card
	local title = textLbl(root, "Title", if top1 then "WORLD RECORD!" else "NEW RECORD!", 52, UDim2.fromScale(0.5, 0.13), main, nil, 8)
	new("UIGradient", {
		Color = ColorSequence.new(WHITE, main), Rotation = 90,
	}, title)

	-- go
	if okS and Sounds then
		pcall(Sounds.play, if top1 then "Fanfare" else "Upgrade", { volume = 0.8 })
		pcall(Sounds.play, "Whoosh", { volume = 0.5 })
	end
	confetti(top1)
	TweenService:Create(fit, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = targetScale }):Play()
	TweenService:Create(shine, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.35), { Position = UDim2.fromScale(1.3, 0.5) }):Play()
	local t0 = os.clock()
	local conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		rays.Rotation = t * 25
		title.Rotation = math.sin(t * 3) * 3
		badge.Rotation = -8 + math.sin(t * 4) * 4
	end)
	task.wait(4.3)
	TweenService:Create(fit, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
	task.wait(0.32)
	conn:Disconnect()
	root:Destroy()
end

local function pump()
	if busy then
		return
	end
	busy = true
	while #queue > 0 do
		local msg = table.remove(queue, 1)
		local ok, err = pcall(play, msg)
		if not ok then
			warn("RecordBanner: " .. tostring(err))
		end
		task.wait(0.25)
	end
	busy = false
end

remote.OnClientEvent:Connect(function(msg)
	if type(msg) ~= "table" then
		return
	end
	if #queue < 6 then
		table.insert(queue, msg)
	end
	task.spawn(pump)
end)
