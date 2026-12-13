-- CLEAN THE BOARD loading screen (all 4 places, ★ made by Claude, new look 2026-12-05: an eraser wipes the inky board
-- clean as the game loads). Runs first (ReplicatedFirst): covers the screen and holds the
-- player still until everything is ready, then fades out so the whole game appears at once (no half-built UI or board).
-- Waits for, in order (each step has a time limit so the screen can never get stuck):
--   1. the game and the 3D / UI assets (ContentProvider:PreloadAsync, in chunks so the bar moves)
--   2. the character
--   3. the player's save (attribute DataLoaded, set by Core/Data)
--   4. GAME only: the board picture (attribute BoardReady, set by BoardRenderClient after the first full draw)
-- It also sets the teleport screen (TeleportService:SetTeleportGui) so travelling between lobby and game looks the same.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local START = os.clock()
local MAX_TOTAL = 22 -- seconds: after this the game is shown whatever is still missing
-- textures/models get at most this long (2026-12-05, user: about 10 s instead of ~23 s); the rest keeps
-- loading in the background during play. The character, the save and the board are still waited for.
local ASSET_CAP = 5

local LOGO = "rbxassetid://73970875278119" -- 1024 x 593 (art: ui_work/loading/mk.py)
local ERASER = "rbxassetid://122332154822074" -- 512 x 283
local DIRT = "rbxassetid://99159040390976" -- 1024 x 576
local INK = Color3.fromRGB(22, 16, 44)
local WHITE = Color3.new(1, 1, 1)
local FONT = Font.fromEnum(Enum.Font.FredokaOne)
local COLS = 8 -- the eraser cleans the board in this many up-and-down strokes

local TIPS = {
	"Sell your ink at the SELL pad when the bucket is full",
	"The Void Eraser class has a black hole skill - press Q to use it",
	"Bigger brushes and better tools clean faster",
	"Drones and the Cleaner Cart clean while you play",
	"Clean the whole board together to earn gems",
	"Spin for a class at the Class Station in the lobby",
	"Play with friends: +10% cash for every friend in your server",
}

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(class)
	for k, v in props do
		(o :: any)[k] = v
	end
	o.Parent = parent
	return o
end

-- the screen: a whiteboard covered in ink, the game logo, and the marker tray at the bottom with the bar --------------------
local function build(parent: Instance?, withBar: boolean): (ScreenGui, { [string]: any })
	local cam = workspace.CurrentCamera
	local vh = if cam then cam.ViewportSize.Y else 720
	local px = math.clamp(vh / 720, 0.5, 1.6) -- outline thickness follows the screen size
	local gui = new("ScreenGui", {
		Name = "LoadingScreen", ResetOnSpawn = false, DisplayOrder = 1000,
		ScreenInsets = Enum.ScreenInsets.None, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local bg = new("Frame", {
		Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(246, 249, 255), BorderSizePixel = 0, Active = true,
	}, gui)
	local parts: { [string]: any } = { bg = bg, cols = {} }

	local board = new("Frame", { Name = "Board", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.8), ZIndex = 1 }, bg)
	-- what stays behind after wiping: a very faint smear of the ink
	new("ImageLabel", { Name = "Smear", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = DIRT, ImageTransparency = 0.93, ZIndex = 1 }, board)
	-- the ink, in columns; each column's gradient hides the part that is already wiped
	for i = 1, COLS do
		local c = new("ImageLabel", {
			Name = "Ink" .. i, BackgroundColor3 = Color3.fromRGB(70, 74, 138), BorderSizePixel = 0,
			Position = UDim2.fromScale((i - 1) / COLS, 0), Size = UDim2.new(1 / COLS, 1, 1, 0),
			Image = DIRT, ImageRectOffset = Vector2.new((i - 1) * 1024 / COLS, 0), ImageRectSize = Vector2.new(1024 / COLS, 576), ZIndex = 2,
		}, board)
		local down = i % 2 == 1
		local a, b = if down then 1 else 0, if down then 0 else 1
		local g = new("UIGradient", {
			Rotation = 90, Offset = Vector2.new(0, if down then -0.54 else 0.54),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(0.48, a), NumberSequenceKeypoint.new(0.52, b), NumberSequenceKeypoint.new(1, b),
			}),
		}, c)
		parts.cols[i] = g
	end

	local logo = new("ImageLabel", {
		Name = "Logo", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.395),
		Size = UDim2.fromScale(0.66, 0.66), Image = LOGO, ScaleType = Enum.ScaleType.Fit, ZIndex = 5,
	}, bg)
	parts.logo = logo
	parts.titleScale = new("UIScale", {}, logo)

	local function label(name: string, text: string, par: Instance, pos: UDim2, size: UDim2, color: Color3, align: Enum.TextXAlignment): TextLabel
		local l = new("TextLabel", {
			Name = name, BackgroundTransparency = 1, Position = pos, Size = size, FontFace = FONT, Text = text, TextColor3 = color,
			TextScaled = true, TextXAlignment = align, ZIndex = 8,
		}, par)
		new("UIStroke", { Thickness = 2 * px, Color = INK }, l)
		return l
	end
	-- the name in plain text until the logo picture has arrived
	parts.title = label("Title", "CLEAN THE BOARD", bg, UDim2.fromScale(0.15, 0.3), UDim2.fromScale(0.7, 0.16), WHITE, Enum.TextXAlignment.Center)
	parts.title.Visible = false

	-- marker tray
	local tray = new("Frame", {
		Name = "Tray", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.21),
		BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 6,
	}, bg)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(0, 150, 255), Color3.fromRGB(0, 84, 214)) }, tray)
	new("Frame", { Name = "Edge", BackgroundColor3 = INK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(1, 0, 0, math.ceil(6 * px)), ZIndex = 7 }, tray)
	new("Frame", { Name = "Shine", BackgroundColor3 = Color3.fromRGB(120, 215, 255), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, math.ceil(5 * px)), ZIndex = 7 }, tray)
	parts.tray = tray
	if withBar then
		parts.status = label("Status", "Loading...", tray, UDim2.fromScale(0.16, 0.13), UDim2.fromScale(0.5, 0.21), WHITE, Enum.TextXAlignment.Left)
		parts.percent = label("Percent", "0%", tray, UDim2.fromScale(0.69, 0.1), UDim2.fromScale(0.15, 0.26), Color3.fromRGB(255, 226, 70), Enum.TextXAlignment.Right)
		parts.tip = label("Tip", "TIP: " .. TIPS[math.random(#TIPS)], tray, UDim2.fromScale(0.1, 0.74), UDim2.fromScale(0.8, 0.16), Color3.fromRGB(214, 240, 255), Enum.TextXAlignment.Center)
		local bar = new("Frame", {
			Name = "Bar", Position = UDim2.fromScale(0.16, 0.41), Size = UDim2.fromScale(0.68, 0.23), BackgroundColor3 = Color3.fromRGB(16, 40, 110), BorderSizePixel = 0, ZIndex = 8,
		}, tray)
		new("UICorner", { CornerRadius = UDim.new(0.4, 0) }, bar)
		new("UIStroke", { Thickness = 4 * px, Color = INK }, bar)
		local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 9 }, bar)
		new("UICorner", { CornerRadius = UDim.new(0.4, 0) }, fill)
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 246, 120)), ColorSequenceKeypoint.new(0.42, Color3.fromRGB(255, 214, 40)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 180, 16)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 132, 0)),
		}) }, fill)
		parts.fill = fill
		parts.eraser = new("ImageLabel", {
			Name = "Eraser", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 / COLS, 0),
			Size = UDim2.fromScale(1.5 / COLS, 1.5 / COLS * 283 / 512), SizeConstraint = Enum.SizeConstraint.RelativeXX, Image = ERASER, ZIndex = 4,
		}, board)
		parts.tip2 = new("ImageLabel", { -- a small one on the tip of the bar
			Name = "BarEraser", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromScale(1.5 * 512 / 283, 1.5), SizeConstraint = Enum.SizeConstraint.RelativeYY, Image = ERASER, ZIndex = 10,
		}, bar)
	else
		parts.status = label("Status", "Teleporting...", tray, UDim2.fromScale(0.2, 0.3), UDim2.fromScale(0.6, 0.4), WHITE, Enum.TextXAlignment.Center)
	end
	gui.Parent = parent
	return gui, parts
end

-- wipe the board: p = 0 (all ink) .. 1 (clean). Odd columns are wiped downwards, even ones upwards, the eraser rides the edge.
local function wipe(parts: { [string]: any }, p: number)
	local k = math.clamp(p, 0, 1) * COLS
	for i, g in parts.cols do
		local f = math.clamp(k - (i - 1), 0, 1)
		g.Offset = Vector2.new(0, if i % 2 == 1 then f * 1.08 - 0.54 else 0.54 - f * 1.08)
	end
	local i = math.min(math.floor(k), COLS - 1)
	local f = k - i
	local t = os.clock()
	parts.eraser.Position = UDim2.fromScale((i + 0.5) / COLS + math.sin(t * 15) * 0.006, if i % 2 == 0 then f else 1 - f)
	parts.eraser.Rotation = -14 + math.sin(t * 15) * 5
end

-- show it right away (and drop the teleport screen we may have arrived with)
for _ = 1, 20 do -- the camera knows the screen size a moment after joining
	if workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y > 50 then
		break
	end
	task.wait()
end
local gui, ui = build(playerGui, true)
wipe(ui, 0)
local ownArt = false
task.spawn(function() -- the screen's own pictures first
	pcall(ContentProvider.PreloadAsync, ContentProvider, { ui.logo, ui.eraser, ui.cols[1].Parent })
	ownArt = true
end)
ReplicatedFirst:RemoveDefaultLoadingScreen()
pcall(function()
	local arriving = TeleportService:GetArrivingTeleportGui()
	if arriving then
		arriving:Destroy()
	end
end)

-- SKIP: stops waiting for textures and the board picture (they keep loading during play). The character and the save are
-- always waited for.
local skip = false
local skipBtn = new("TextButton", {
	Name = "Skip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.915, 0.525), Size = UDim2.fromScale(0.11, 0.42),
	BackgroundColor3 = WHITE, AutoButtonColor = true, FontFace = FONT, Text = "SKIP", TextColor3 = WHITE, TextScaled = true, ZIndex = 9,
})
do
	local px = math.clamp(workspace.CurrentCamera.ViewportSize.Y / 720, 0.5, 1.6)
	new("UIPadding", { PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.2, 0), PaddingLeft = UDim.new(0.1, 0), PaddingRight = UDim.new(0.1, 0) }, skipBtn)
	new("UICorner", { CornerRadius = UDim.new(0.25, 0) }, skipBtn)
	new("UIStroke", { Thickness = 4 * px, Color = INK, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, skipBtn)
	new("UIStroke", { Thickness = 2 * px, Color = INK }, skipBtn)
	skipBtn.BackgroundColor3 = Color3.fromRGB(255, 72, 160)
	skipBtn.Parent = ui.tray
end
skipBtn.Activated:Connect(function()
	skip = true
	skipBtn:Destroy()
	ui.status.Text = "Starting..."
end)

-- logo, bar and eraser
local shown = 0
local target = 0
local bob = RunService.RenderStepped:Connect(function(dt)
	local t = os.clock() - START
	local pop = math.min(1, t / 0.35)
	ui.titleScale.Scale = (0.7 + 0.3 * math.sin(pop * math.pi / 2)) * (1 + math.sin(t * 2.2) * 0.018)
	ui.logo.Rotation = math.sin(t * 1.4) * 1.2
	ui.title.Visible = not ui.logo.IsLoaded
	shown += math.min((target - shown) * math.min(1, dt * 7), dt * 1.1) -- never faster than a (very) quick wipe
	if target >= 1 and shown > 0.985 then
		shown = 1
	end
	ui.fill.Size = UDim2.fromScale(shown, 1)
	ui.fill.Visible = shown > 0.02
	ui.tip2.Position = UDim2.fromScale(shown, 0.5)
	ui.tip2.Rotation = -12 + math.sin(t * 12) * 7
	ui.percent.Text = math.floor(shown * 100 + 0.5) .. "%"
	wipe(ui, shown)
end)
local function progress(p: number, status: string?)
	target = math.max(target, math.clamp(p, 0, 1))
	if status then
		ui.status.Text = status
	end
end
local function timeLeft(): number
	return MAX_TOTAL - (os.clock() - START)
end
-- wait until check() is true, at most `limit` seconds (and never past MAX_TOTAL)
local function waitFor(check: () -> boolean, limit: number, skippable: boolean?)
	local t0 = os.clock()
	while not check() and os.clock() - t0 < limit and timeLeft() > 0 and not (skippable and skip) do
		task.wait(0.1)
	end
end

-- keep the player still while loading: swallow movement / jump input above everything else
local ContextActionService = game:GetService("ContextActionService")
local BLOCK = "ETBLoadingBlock"
ContextActionService:BindActionAtPriority(BLOCK, function()
	return Enum.ContextActionResult.Sink
end, false, 3000, Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward,
	Enum.PlayerActions.CharacterLeft, Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump,
	Enum.KeyCode.Thumbstick1, Enum.KeyCode.ButtonA, Enum.KeyCode.Space)

-- 1. game + assets ------------------------------------------------------------------------------------------------------
progress(0.03, "Loading the world...")
if not game:IsLoaded() then
	game.Loaded:Wait()
end
progress(0.1)
task.wait(0.3) -- let StarterGui copy into PlayerGui
waitFor(function()
	return ownArt
end, 4, true)
local assets: { Instance } = {}
local function collect(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("ImageLabel") or d:IsA("ImageButton") or d:IsA("Decal") or d:IsA("MeshPart") or d:IsA("SpecialMesh")
			or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("SurfaceAppearance") or d:IsA("Sky") then
			table.insert(assets, d)
		end
	end
end
collect(playerGui)
collect(game:GetService("ReplicatedStorage"))
collect(workspace)
collect(game:GetService("Lighting"))
progress(0.12, "Loading textures and models...")
local CHUNK = 25
local loaded = false
local assetsStart = os.clock()
task.spawn(function()
	for i = 1, #assets, CHUNK do
		if skip or timeLeft() < 12 or os.clock() - assetsStart > ASSET_CAP then
			break -- the rest streams in during play
		end
		local chunk = table.move(assets, i, math.min(i + CHUNK - 1, #assets), 1, {})
		pcall(ContentProvider.PreloadAsync, ContentProvider, chunk)
		if not skip then
			progress(0.12 + 0.53 * math.min(1, (i + CHUNK - 1) / #assets))
		end
	end
	loaded = true
end)
local assetsFrom = os.clock()
waitFor(function()
	-- also moves with time, so the eraser keeps wiping when there are many assets
	progress(0.12 + 0.53 * math.min(1, (os.clock() - assetsFrom) / ASSET_CAP))
	return loaded
end, ASSET_CAP + 0.5, true)
progress(0.65)

-- 2. character ------------------------------------------------------------------------------------------------------------
progress(0.66, "Getting you ready...")
waitFor(function()
	local ch = player.Character
	return ch ~= nil and ch:FindFirstChild("HumanoidRootPart") ~= nil and ch:FindFirstChildOfClass("Humanoid") ~= nil
end, 15)
progress(0.75)

-- 3. save --------------------------------------------------------------------------------------------------------------------
progress(0.76, "Loading your save...")
waitFor(function()
	return player:GetAttribute("DataLoaded") == true
end, 12)
progress(0.88)

-- 4. board (game place only) ---------------------------------------------------------------------------------------------------
if workspace:FindFirstChild("Map") then
	progress(0.89, "Drawing the board...")
	waitFor(function()
		return player:GetAttribute("BoardReady") == true
	end, 12, true)
end
skipBtn:Destroy()
progress(1, "Ready!")
do -- let the eraser finish the board and the first frames of the UI settle
	local t0 = os.clock()
	while shown < 1 and os.clock() - t0 < 0.8 do
		task.wait()
	end
end
task.wait(0.3)

-- the clean board lifts away and the whole game is there ----------------------------------------------------------------------
ContextActionService:UnbindAction(BLOCK)
ui.bg.Active = false
local lift = TweenService:Create(ui.bg, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Position = UDim2.fromScale(0, -1.05) })
lift:Play()
lift.Completed:Wait()
bob:Disconnect()
gui:Destroy()

-- the screen shown while teleporting to the other place
pcall(function()
	local tgui = build(nil, false)
	TeleportService:SetTeleportGui(tgui)
end)

