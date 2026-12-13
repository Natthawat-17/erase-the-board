-- World 1 interactive new-player tutorial (waits for the story cutscene to finish).
-- Styled directly with GameUI's Stud UI Pack visual language (double strokes, tiled studs texture,
-- vibrant kit gradients, and bold outlined GothamSSm typography) so it matches CleanBar / Upgrades / Settings.
-- Follows the first 5 core quests + Jetpack flight + Fast-Drop (Shift on PC / DROP button on Mobile):
--   * a responsive Stud-UI Tutorial Guide Card under the Board % bar (compact on Mobile so nothing collides!)
--   * pulsing yellow highlight + bouncing arrow on the exact UI button to press (Upgrades, Tab, Buy)
--   * bouncing arrow over Hotbar slot 1 when the Eraser needs to be equipped
--   * sparkling 3D path beam + floating waypoint marker (BOARD / SELL HERE / UPGRADES)

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UIS = game:GetService("UserInputService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local player = Players.LocalPlayer

if C.World ~= 1 then
	return
end

local function isTouchOnly(): boolean
	return UIS.TouchEnabled and not UIS.MouseEnabled
end

local function stepText(key: string): string
	local touch = isTouchOnly()
	if key == "takeTool" then
		return if touch then "Tap your Eraser at the bottom to equip it!" else "Press 1 (or click your Eraser below) to equip it!"
	elseif key == "walkBoard" then
		return "Follow the golden trail to the giant Whiteboard!"
	elseif key == "erase" then
		return if touch then "Touch & drag on the board to erase ink!" else "Hold Left Click on the board to erase ink!"
	elseif key == "eraseFill" then
		return "Keep erasing to fill your starter Ink Bucket!"
	elseif key == "eraseJet" then
		return if touch then "Erase ink! HOLD Jump to fly • HOLD DROP to descend" else "Erase ink! HOLD Space to fly • HOLD Shift to drop fast"
	elseif key == "sell" then
		return "Bucket full! Follow the trail onto the glowing SELL pad!"
	elseif key == "sellQuest" then
		return "Walk onto the glowing SELL pad to recycle ink for cash!"
	elseif key == "openShop" then
		return if touch then "Tap UPGRADES on the left!" else "Click UPGRADES on the left (or press E at the Shop)!"
	elseif key == "openTab" then
		return if touch then "Tap the %s tab!" else "Click the %s tab!"
	elseif key == "buy" then
		return if touch then "Tap the green price button to buy %s!" else "Click the green price button to buy %s!"
	elseif key == "needCash" then
		return "Earn %s for %s — erase ink & sell at the SELL pad!"
	elseif key == "fly" then
		return if touch then "Tap JUMP, then HOLD JUMP in midair to fly up!" else "Jump, then HOLD SPACE in midair to fly up!"
	elseif key == "drop" then
		return if touch then "Awesome! Hold the red DROP button to descend fast!" else "Awesome! Hold SHIFT in midair to drop down fast!"
	elseif key == "done" then
		return "Tutorial Complete! Follow your QUESTS - Doodle Rex comes at 10%!"
	end
	return ""
end

local LAST_QUEST = #C.Quests
for i, q in C.Quests do
	if q.kind == "buy:Jetpack" then
		LAST_QUEST = i
		break
	end
end
local TOTAL_STEPS = LAST_QUEST + 2 -- +1 Fly Up, +1 Fast-Drop (Shift / DROP)

-- Stud UI Pack tokens (matched to StarterGui.GameUI.HUD.CleanBar & Settings)
local STUDS_IMG = "rbxassetid://113575816791250"
local FONT_HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FONT_BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local STROKE_DARK = Color3.fromRGB(22, 24, 30)
local YELLOW = Color3.fromRGB(255, 220, 60)

local GRAD_CYAN = ColorSequence.new(Color3.fromRGB(0, 238, 255), Color3.fromRGB(0, 125, 255))
local GRAD_GREEN = ColorSequence.new(Color3.fromRGB(235, 255, 20), Color3.fromRGB(25, 225, 30))
local GRAD_GOLD = ColorSequence.new(Color3.fromRGB(255, 235, 40), Color3.fromRGB(255, 130, 10))
local GRAD_RED = ColorSequence.new(Color3.fromRGB(255, 70, 145), Color3.fromRGB(225, 25, 45))

local playerGui = player:WaitForChild("PlayerGui")
local gameUI = playerGui:WaitForChild("GameUI")
local panel = gameUI:WaitForChild("Main"):WaitForChild("Upgrades")
local tabs = panel:WaitForChild("Main"):WaitForChild("Tabs")
local list = panel.Main:WaitForChild("List")
local openButton = gameUI:WaitForChild("HUD"):WaitForChild("Left"):WaitForChild("Upgrades")
local tutDoneRemote = RS:FindFirstChild("TutorialDone") :: RemoteEvent?

-- Helpers for Stud UI Pack look
local function addStuds(parent: GuiObject, transparency: number, cornerPx: number?, zIndex: number?)
	local img = Instance.new("ImageLabel")
	img.Name = "Studs"
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.Image = STUDS_IMG
	img.ScaleType = Enum.ScaleType.Tile
	img.TileSize = UDim2.fromOffset(22, 22)
	img.ImageTransparency = transparency
	img.ZIndex = zIndex or 1
	img.Parent = parent
	if cornerPx and cornerPx > 0 then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, cornerPx)
		c.Parent = img
	end
end

local function addDoubleStroke(parent: GuiObject, outerThick: number, innerThick: number)
	local outer = Instance.new("UIStroke")
	outer.Name = "OuterStroke"
	outer.Color = STROKE_DARK
	outer.Thickness = outerThick
	outer.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outer.Parent = parent

	local inner = Instance.new("Frame")
	inner.Name = "InnerBorder"
	inner.BackgroundTransparency = 1
	inner.Size = UDim2.new(1, -4, 1, -4)
	inner.Position = UDim2.fromOffset(2, 2)
	inner.ZIndex = 1
	inner.Parent = parent
	local ic = parent:FindFirstChildOfClass("UICorner")
	if ic then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, math.max(ic.CornerRadius.Offset - 2, 2))
		c.Parent = inner
	end
	local is = Instance.new("UIStroke")
	is.Name = "InnerStroke"
	is.Color = Color3.new(1, 1, 1)
	is.Transparency = 0.25
	is.Thickness = innerThick
	is.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	is.Parent = inner
end

local function addTextOutline(lbl: TextLabel, thick: number)
	local st = Instance.new("UIStroke")
	st.Color = STROKE_DARK
	st.Thickness = thick
	st.Parent = lbl
end

-- Screen UI --------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "Tutorial"
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.IgnoreGuiInset = true

-- Stud-UI Tutorial Guide Card (responsive for PC & Mobile!)
local card = Instance.new("Frame")
card.Name = "GuideCard"
card.AnchorPoint = Vector2.new(0.5, 0)
card.Position = UDim2.new(0.5, 0, 0, 82)
card.Size = UDim2.fromOffset(510, 80)
card.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
card.BackgroundTransparency = 0.22
card.Visible = false
card.Parent = gui
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = card
	addDoubleStroke(card, 3.5, 1.5)
	addStuds(card, 0.72, 10, 1)
end

-- Step Pill Badge
local stepPill = Instance.new("Frame")
stepPill.Name = "StepPill"
stepPill.Position = UDim2.fromOffset(10, 9)
stepPill.Size = UDim2.fromOffset(142, 24)
stepPill.BackgroundColor3 = Color3.new(1, 1, 1)
stepPill.ZIndex = 2
stepPill.Parent = card
local pillGrad = Instance.new("UIGradient")
pillGrad.Color = GRAD_CYAN
pillGrad.Rotation = 90
pillGrad.Parent = stepPill
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 7)
	c.Parent = stepPill
	addDoubleStroke(stepPill, 2.5, 1)
	addStuds(stepPill, 0.55, 7, 2)
end

local stepPillText = Instance.new("TextLabel")
stepPillText.Name = "Label"
stepPillText.BackgroundTransparency = 1
stepPillText.Size = UDim2.fromScale(1, 1)
stepPillText.FontFace = FONT_HEAVY
stepPillText.TextScaled = true
stepPillText.TextColor3 = Color3.new(1, 1, 1)
stepPillText.Text = "TUTORIAL  1/" .. TOTAL_STEPS
stepPillText.ZIndex = 3
stepPillText.Parent = stepPill
do
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 13
	tc.MinTextSize = 8
	tc.Parent = stepPillText
	addTextOutline(stepPillText, 2)
end

-- Live Progress Counter (right of Step Pill)
local progText = Instance.new("TextLabel")
progText.Name = "ProgText"
progText.BackgroundTransparency = 1
progText.Position = UDim2.fromOffset(162, 9)
progText.Size = UDim2.new(1, -238, 0, 24)
progText.FontFace = FONT_BOLD
progText.TextScaled = true
progText.TextXAlignment = Enum.TextXAlignment.Left
progText.TextColor3 = Color3.fromRGB(235, 245, 255)
progText.Text = ""
progText.ZIndex = 3
progText.Parent = card
do
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 13
	tc.MinTextSize = 8
	tc.Parent = progText
	addTextOutline(progText, 1.8)
end

-- Kit-styled Skip Button (top-right)
local skipBtn = Instance.new("TextButton")
skipBtn.Name = "SkipTutorial"
skipBtn.AnchorPoint = Vector2.new(1, 0)
skipBtn.Position = UDim2.new(1, -10, 0, 9)
skipBtn.Size = UDim2.fromOffset(64, 24)
skipBtn.BackgroundColor3 = Color3.new(1, 1, 1)
skipBtn.Text = ""
skipBtn.AutoButtonColor = true
skipBtn.ZIndex = 2
skipBtn.Parent = card
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 7)
	c.Parent = skipBtn
	local g = Instance.new("UIGradient")
	g.Color = GRAD_RED
	g.Rotation = 90
	g.Parent = skipBtn
	addDoubleStroke(skipBtn, 2.5, 1)
	addStuds(skipBtn, 0.58, 7, 2)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.FontFace = FONT_HEAVY
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Text = "SKIP"
	lbl.ZIndex = 3
	lbl.Parent = skipBtn
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 12
	tc.MinTextSize = 8
	tc.Parent = lbl
	addTextOutline(lbl, 1.8)
end

-- Main Bold Outlined Instruction
local banner = Instance.new("TextLabel")
banner.Name = "Instruction"
banner.BackgroundTransparency = 1
banner.Position = UDim2.fromOffset(12, 36)
banner.Size = UDim2.new(1, -24, 0, 24)
banner.FontFace = FONT_HEAVY
banner.TextScaled = true
banner.TextXAlignment = Enum.TextXAlignment.Left
banner.TextColor3 = Color3.new(1, 1, 1)
banner.Text = ""
banner.ZIndex = 3
banner.Parent = card
local bannerMaxConstraint = Instance.new("UITextSizeConstraint")
bannerMaxConstraint.MaxTextSize = 18
bannerMaxConstraint.MinTextSize = 9
bannerMaxConstraint.Parent = banner
addTextOutline(banner, 2.2)

-- Mini CleanBar-style Stud Progress Bar along bottom
local barTrack = Instance.new("Frame")
barTrack.Name = "BarTrack"
barTrack.Position = UDim2.new(0, 12, 1, -15)
barTrack.Size = UDim2.new(1, -24, 0, 9)
barTrack.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
barTrack.BackgroundTransparency = 0.25
barTrack.ClipsDescendants = true
barTrack.ZIndex = 2
barTrack.Parent = card
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 5)
	c.Parent = barTrack
	local s = Instance.new("UIStroke")
	s.Color = STROKE_DARK
	s.Thickness = 2
	s.Parent = barTrack
end

local barFill = Instance.new("Frame")
barFill.Name = "BarFill"
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.new(1, 1, 1)
barFill.BorderSizePixel = 0
barFill.ZIndex = 3
barFill.Parent = barTrack
local barGrad = Instance.new("UIGradient")
barGrad.Color = GRAD_CYAN
barGrad.Rotation = 90
barGrad.Parent = barFill
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 5)
	c.Parent = barFill
	addStuds(barFill, 0.5, 5, 4)
end

-- Responsive Card Layout (never collides with CleanBar, Left Buttons, Stats, or Quest on Mobile!)
local function layoutCard()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local compact = isTouchOnly() or vp.Y < 540 or vp.X < 900
	local inset = GuiService:GetGuiInset()
	if compact then
		local cw = math.clamp(math.floor(vp.X * 0.46), 270, 360)
		local ch = 60
		card.Position = UDim2.new(0.5, 0, 0, math.floor(inset.Y) + 38)
		card.Size = UDim2.fromOffset(cw, ch)
		stepPill.Position = UDim2.fromOffset(6, 5)
		stepPill.Size = UDim2.fromOffset(96, 18)
		-- SKIP was 48x18: too small to hit with a thumb
		skipBtn.Position = UDim2.new(1, -5, 0, 3)
		skipBtn.Size = UDim2.fromOffset(60, 24)
		progText.Position = UDim2.fromOffset(108, 5)
		progText.Size = UDim2.new(1, -178, 0, 18)
		banner.Position = UDim2.fromOffset(8, 29)
		banner.Size = UDim2.new(1, -16, 0, 18)
		bannerMaxConstraint.MaxTextSize = 13
		barTrack.Position = UDim2.new(0, 8, 1, -10)
		barTrack.Size = UDim2.new(1, -16, 0, 6)
	else
		card.Position = UDim2.new(0.5, 0, 0, 82)
		card.Size = UDim2.fromOffset(510, 80)
		stepPill.Position = UDim2.fromOffset(10, 9)
		stepPill.Size = UDim2.fromOffset(142, 24)
		skipBtn.Position = UDim2.new(1, -10, 0, 9)
		skipBtn.Size = UDim2.fromOffset(64, 24)
		progText.Position = UDim2.fromOffset(162, 9)
		progText.Size = UDim2.new(1, -238, 0, 24)
		banner.Position = UDim2.fromOffset(12, 36)
		banner.Size = UDim2.new(1, -24, 0, 24)
		bannerMaxConstraint.MaxTextSize = 18
		barTrack.Position = UDim2.new(0, 12, 1, -15)
		barTrack.Size = UDim2.new(1, -24, 0, 9)
	end
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(layoutCard)
		layoutCard()
	end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutCard)
end
layoutCard()

-- Pulsing highlight box + arrows for UI buttons & Hotbar
local box = Instance.new("Frame")
box.Name = "Highlight"
box.BackgroundTransparency = 1
box.Visible = false
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = box
	local s = Instance.new("UIStroke")
	s.Name = "Glow"
	s.Thickness = 4
	s.Color = YELLOW
	s.Parent = box
end
box.Parent = gui

local function arrowLabel(name: string): TextLabel
	local a = Instance.new("TextLabel")
	a.Name = name
	a.AnchorPoint = Vector2.new(0.5, 1)
	a.Size = UDim2.fromOffset(36, 36)
	a.BackgroundTransparency = 1
	a.Text = "▼"
	a.TextSize = 34
	a.TextColor3 = YELLOW
	a.Visible = false
	local s = Instance.new("UIStroke")
	s.Thickness = 2.5
	s.Parent = a
	a.Parent = gui
	return a
end
local boxArrow = arrowLabel("BoxArrow")
local hotbarArrow = arrowLabel("HotbarArrow")

gui.Parent = playerGui

-- World 3D animated chevron arrow trail (>>> >>> >>>) & floating marker --------------
local target = Instance.new("Part")
target.Name = "TutorialTarget"
target.Anchored = true
target.CanCollide = false
target.CanQuery = false
target.CanTouch = false
target.Transparency = 1
target.Size = Vector3.one
target.Parent = workspace
local targetAtt = Instance.new("Attachment")
targetAtt.Parent = target

local beam = Instance.new("Beam")
beam.Attachment1 = targetAtt
beam.Width0 = 1.6
beam.Width1 = 1.6
beam.FaceCamera = false
beam.LightEmission = 0.8
beam.Color = ColorSequence.new(YELLOW)
beam.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.12, 0.82),
	NumberSequenceKeypoint.new(0.88, 0.82),
	NumberSequenceKeypoint.new(1, 1),
})
beam.Enabled = false
beam.Parent = target

local MAX_CHEVRONS = 42
local CHEVRON_STEP = 5.4
local CHEVRON_SPEED = 15
local arrowFolder = Instance.new("Folder")
arrowFolder.Name = "TutorialArrows"
arrowFolder.Parent = workspace

type Chevron = { left: Part, right: Part, active: boolean }
local chevrons: { Chevron } = {}
local WING_L_CF = CFrame.new(-0.74, 0, 0.68) * CFrame.Angles(0, math.rad(-44), 0)
local WING_R_CF = CFrame.new(0.74, 0, 0.68) * CFrame.Angles(0, math.rad(44), 0)

local function makeWing(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = YELLOW
	p.Size = Vector3.new(0.62, 0.14, 2.25)
	p.Transparency = 1
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = arrowFolder
	return p
end

for i = 1, MAX_CHEVRONS do
	chevrons[i] = {
		left = makeWing("ChevL" .. i),
		right = makeWing("ChevR" .. i),
		active = false,
	}
end

local function hideChevrons()
	for _, ch in chevrons do
		if ch.active then
			ch.active = false
			ch.left.Transparency = 1
			ch.right.Transparency = 1
		end
	end
end

local function updateChevrons(fromPos: Vector3, toPos: Vector3, color: Color3)
	local flatFrom = Vector3.new(fromPos.X, 0, fromPos.Z)
	local flatTo = Vector3.new(toPos.X, 0, toPos.Z)
	local diff = flatTo - flatFrom
	local dist = diff.Magnitude
	if dist < 2 then
		hideChevrons()
		return
	end
	local dir = diff / dist
	local floorY = math.max(toPos.Y - 0.5, 0) + 0.55
	local now = os.clock()
	local scroll = (now * CHEVRON_SPEED) % CHEVRON_STEP
	local maxDist = math.min(dist - 1.2, (MAX_CHEVRONS - 1) * CHEVRON_STEP)
	local used = 0

	local d = scroll + 2.2
	while d <= maxDist and used < MAX_CHEVRONS do
		used += 1
		local ch = chevrons[used]
		ch.active = true
		local pos = Vector3.new(flatFrom.X + dir.X * d, floorY, flatFrom.Z + dir.Z * d)
		local cf = CFrame.lookAt(pos, pos + dir)
		ch.left.CFrame = cf * WING_L_CF
		ch.right.CFrame = cf * WING_R_CF
		ch.left.Color = color
		ch.right.Color = color

		local fadeIn = math.clamp((d - 1.8) / 3.2, 0, 1)
		local fadeOut = math.clamp((dist - d) / 3.2, 0, 1)
		local wave = 0.85 + 0.15 * math.sin(now * 8 - d * 0.45)
		local alpha = fadeIn * fadeOut * wave
		local transp = 1 - alpha * 0.92
		ch.left.Transparency = transp
		ch.right.Transparency = transp

		d += CHEVRON_STEP
	end

	for i = used + 1, MAX_CHEVRONS do
		local ch = chevrons[i]
		if ch.active then
			ch.active = false
			ch.left.Transparency = 1
			ch.right.Transparency = 1
		end
	end
end

local marker = Instance.new("BillboardGui")
marker.Name = "Marker"
marker.Size = UDim2.fromOffset(240, 92)
marker.StudsOffset = Vector3.new(0, 5.5, 0)
marker.AlwaysOnTop = true
marker.Enabled = false
local markerText = Instance.new("TextLabel")
markerText.BackgroundTransparency = 1
markerText.Size = UDim2.fromScale(1, 0.48)
markerText.FontFace = FONT_HEAVY
markerText.TextScaled = true
markerText.TextColor3 = YELLOW
addTextOutline(markerText, 3)
markerText.Parent = marker
local markerArrow = markerText:Clone()
markerArrow.Text = "▼"
markerArrow.Position = UDim2.fromScale(0, 0.46)
markerArrow.Size = UDim2.fromScale(1, 0.54)
markerArrow.Parent = marker
marker.Parent = target

local rootAtt: Attachment? = nil
local function onCharacter(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root then
		local a = Instance.new("Attachment")
		a.Name = "TutorialFrom"
		a.Position = Vector3.new(0, -2, 0)
		a.Parent = root
		rootAtt = a
		beam.Attachment0 = a
	end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

local function places()
	local map = workspace:FindFirstChild("Map")
	local board = C.getBoard()
	local pad = map and ((map:FindFirstChild("NearSell") and map.NearSell:FindFirstChild("PadCenter")) or (map:FindFirstChild("Compactor") and map.Compactor:FindFirstChild("Pad")))
	local counter = map and map:FindFirstChild("Shop") and map.Shop:FindFirstChild("Counter", true)
	return {
		board = board and { (board.CFrame * CFrame.new(0, -board.Size.Y / 2, -9)).Position * Vector3.new(1, 0, 1) + Vector3.new(0, 1, 0), "BOARD", 24 },
		sell = pad and { pad.Position + Vector3.new(0, 0.5, 0), "SELL HERE", 3.8 },
		shop = counter and { counter.Position, "UPGRADES", 9 },
	}
end

-- Step logic -------------------------------------------------------------------------
type Step = {
	stepNum: number?,
	text: string?,
	progLabel: string?,
	progFrac: number?,
	grad: ColorSequence?,
	ui: GuiObject?,
	hotbar: boolean?,
	place: string?,
	isDone: boolean?,
}

local skippedLocally = false
local markedServerDone = false
local function notifyServerDone()
	if markedServerDone then
		return
	end
	markedServerDone = true
	local r = tutDoneRemote or RS:FindFirstChild("TutorialDone") :: RemoteEvent?
	if r then
		r:FireServer()
	end
end

skipBtn.Activated:Connect(function()
	skippedLocally = true
	notifyServerDone()
end)

local function level(id: string): number
	local u = C.UpgradeById[id]
	return (if u.team then RS:GetAttribute("Team_" .. id) else player:GetAttribute(id)) or 0
end
local function stat(id: string): number
	return C.classStat(player, id, C.UpgradeById[id].value(level(id)))
end
local function flatDistance(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

local function eraseStep(stepNum: number, where: { [string]: any }, note: string?, progLabel: string?, progFrac: number?): Step
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dust = player:GetAttribute("Dust") or 0
	local cap = stat("Capacity")
	if dust >= cap then
		return { stepNum = stepNum, text = stepText("sell"), progLabel = string.format("Bucket %s / %s", C.comma(dust), C.comma(cap)), progFrac = 1, grad = GRAD_GREEN, place = "sell" }
	end
	if not C.heldTool(character) then
		return { stepNum = stepNum, text = note or stepText("takeTool"), progLabel = progLabel, progFrac = progFrac, grad = GRAD_GOLD, hotbar = true }
	end
	local b = where.board
	if b and root and flatDistance(root.Position, b[1]) > b[3] then
		return { stepNum = stepNum, text = note or stepText("walkBoard"), progLabel = progLabel, progFrac = progFrac, grad = GRAD_CYAN, place = "board" }
	end
	return {
		stepNum = stepNum,
		text = note or (if level("Jetpack") >= 1 then stepText("eraseJet") else stepText("erase")),
		progLabel = progLabel,
		progFrac = progFrac,
		grad = GRAD_CYAN,
	}
end

local function buyStep(stepNum: number, id: string, where: { [string]: any }): Step
	local u = C.UpgradeById[id]
	local cost = C.cost(u, level(id))
	local cents = player:GetAttribute("Cents") or 0
	if cents < cost then
		return eraseStep(
			stepNum,
			where,
			string.format(stepText("needCash"), C.money(cost), u.name),
			string.format("Cash %s / %s", C.money(cents), C.money(cost)),
			math.clamp(cents / math.max(cost, 1), 0, 1)
		)
	end
	local cashLabel = string.format("Cash %s / %s — Ready!", C.money(cents), C.money(cost))
	if not panel.Visible then
		return { stepNum = stepNum, text = stepText("openShop"), progLabel = cashLabel, progFrac = 1, grad = GRAD_GREEN, ui = openButton }
	end
	if panel:GetAttribute("Tab") ~= u.tab then
		return { stepNum = stepNum, text = string.format(stepText("openTab"), u.tab:upper()), progLabel = cashLabel, progFrac = 1, grad = GRAD_GREEN, ui = tabs:FindFirstChild(u.tab) }
	end
	local row = list:FindFirstChild(id)
	return { stepNum = stepNum, text = string.format(stepText("buy"), u.name), progLabel = cashLabel, progFrac = 1, grad = GRAD_GREEN, ui = row and row:FindFirstChild("Buy") }
end

local flown = false
local flownAt: number? = nil
local dropped = false
local doneAt: number? = nil
local function finishStep(): Step?
	local root = rootAtt and rootAtt.Parent :: BasePart?
	if level("Jetpack") >= 1 then
		-- Step 6: Lift off with Jetpack
		if not flown then
			local jet = root and root:FindFirstChild("JetForce") :: LinearVelocity?
			if jet and jet.Enabled and jet.LineVelocity > 0 then
				flown = true
				flownAt = os.clock()
			else
				return {
					stepNum = LAST_QUEST + 1,
					text = stepText("fly"),
					progLabel = if isTouchOnly() then "Hold JUMP button to lift off!" else "Hold SPACE to lift off!",
					progFrac = 0.78,
					grad = GRAD_CYAN,
				}
			end
		end

		-- Step 7: Teach Fast-Drop (Left Shift on PC / red DROP button on Mobile!)
		if not dropped then
			if player:GetAttribute("JetDropped") == true
				or UIS:IsKeyDown(Enum.KeyCode.LeftShift)
				or UIS:IsKeyDown(Enum.KeyCode.RightShift)
				or (flownAt and os.clock() - flownAt > 8) then
				dropped = true
			else
				local jetFuel = playerGui:FindFirstChild("JetFuel")
				local dropUI = if isTouchOnly() and jetFuel then jetFuel:FindFirstChild("MobileDropButton") :: GuiObject? else nil
				return {
					stepNum = TOTAL_STEPS,
					text = stepText("drop"),
					progLabel = if isTouchOnly() then "Hold DROP button to descend fast!" else "Press Left SHIFT to drop fast!",
					progFrac = 0.92,
					grad = GRAD_GOLD,
					ui = dropUI,
				}
			end
		end
	end

	if not doneAt then
		doneAt = os.clock()
		notifyServerDone()
	end
	if os.clock() - (doneAt :: number) < 5 then
		return { stepNum = TOTAL_STEPS, text = stepText("done"), progLabel = "All tutorial steps finished!", progFrac = 1, grad = GRAD_GREEN, isDone = true }
	end
	return nil
end

local function isIntroActive(): boolean
	if workspace:FindFirstChild("CutsceneLocal") then
		return true
	end
	if playerGui:FindFirstChild("LoadingScreen") or playerGui:FindFirstChild("Cutscene") then
		return true
	end
	if player:GetAttribute("Intro") == "pending" then
		return true
	end
	return false
end

local function currentStep(): Step?
	if skippedLocally or (player:GetAttribute("TutorialDone") and not doneAt) then
		return nil
	end
	if isIntroActive() then
		return nil
	end
	local where = places()
	local qi = player:GetAttribute("QuestIndex") or 1
	local q = C.Quests[qi]
	if not q or qi > LAST_QUEST then
		return finishStep()
	end

	local id = q.kind:match("^buy:(.+)")
	if id and C.UpgradeById[id] then
		return buyStep(qi, id, where)
	end

	local dust = player:GetAttribute("Dust") or 0
	local cap = stat("Capacity")
	if q.kind == "deposit" then
		if dust > 0 then
			return {
				stepNum = qi,
				text = if dust >= cap then stepText("sell") else stepText("sellQuest"),
				progLabel = string.format("Carrying %s ink — step on SELL", C.comma(dust)),
				progFrac = math.clamp(dust / math.max(cap, 1), 0.25, 1),
				grad = GRAD_GREEN,
				place = "sell",
			}
		end
		return eraseStep(qi, where, "Erase some ink first, then sell it at the SELL pad!", "0 ink in bucket", 0)
	elseif q.kind == "fill" then
		return eraseStep(
			qi,
			where,
			stepText("eraseFill"),
			string.format("Bucket %s / %s", C.comma(dust), C.comma(cap)),
			math.clamp(dust / math.max(cap, 1), 0, 1)
		)
	else
		local prog = player:GetAttribute("QuestProgress") or 0
		return eraseStep(
			qi,
			where,
			nil,
			string.format("%s: %s / %s", q.text, C.comma(prog), C.comma(q.goal)),
			math.clamp(prog / math.max(q.goal, 1), 0, 1)
		)
	end
end

-- Drawing ----------------------------------------------------------------------------
local step: Step? = nil
local lastRow: GuiObject? = nil

local function scrollTo(ui: GuiObject)
	if ui == lastRow or not ui:IsDescendantOf(list) then
		return
	end
	lastRow = ui
	local row = ui.Parent :: GuiObject
	local top = row.AbsolutePosition.Y - list.AbsolutePosition.Y
	if top < 0 or top + row.AbsoluteSize.Y > list.AbsoluteSize.Y then
		list.CanvasPosition = Vector2.new(0, math.max(0, list.CanvasPosition.Y + top - 8))
	end
end

task.spawn(function()
	while true do
		step = currentStep()
		task.wait(0.15)
	end
end)

RunService.RenderStepped:Connect(function()
	local s = step
	local bounce = math.sin(os.clock() * 6) * 6
	local glow = box:FindFirstChild("Glow") :: UIStroke
	glow.Transparency = 0.2 + 0.3 * (0.5 + 0.5 * math.sin(os.clock() * 6))

	local show = s ~= nil and s.text ~= nil
	-- phones: the Upgrades window fills the screen, so the card would sit on top of the list; hide it while the
	-- window is open (the arrow + highlight on the button to press still show)
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	if panel.Visible and (isTouchOnly() or vp.Y < 540 or vp.X < 900) then
		show = false
	end
	card.Visible = show
	if show and s then
		local grad = s.grad or GRAD_CYAN
		pillGrad.Color = grad
		barGrad.Color = grad
		stepPillText.Text = if s.isDone then "COMPLETE!" else string.format("TUTORIAL  %d/%d", s.stepNum or 1, TOTAL_STEPS)
		skipBtn.Visible = not s.isDone
		banner.Text = s.text :: string
		progText.Text = s.progLabel or ""
		barFill.Size = UDim2.fromScale(math.clamp(s.progFrac or 0, 0.03, 1), 1)
	end

	local ui = s and s.ui
	if ui and ui.Visible and ui:IsDescendantOf(playerGui) and ui.AbsoluteSize.X > 0 then
		scrollTo(ui)
		local pad = 6
		local inset = GuiService:GetGuiInset()
		local pos = ui.AbsolutePosition + inset
		box.Position = UDim2.fromOffset(pos.X - pad, pos.Y - pad)
		box.Size = UDim2.fromOffset(ui.AbsoluteSize.X + pad * 2, ui.AbsoluteSize.Y + pad * 2)
		box.Visible = true
		boxArrow.Position = UDim2.fromOffset(pos.X + ui.AbsoluteSize.X / 2, pos.Y - pad - 2 + bounce)
		boxArrow.Visible = true
	else
		box.Visible = false
		boxArrow.Visible = false
		lastRow = nil
	end

	hotbarArrow.Visible = s ~= nil and s.hotbar == true
	hotbarArrow.Position = UDim2.new(0.5, 0, 1, -80 + bounce)

	local where = s and s.place and places()[s.place]
	local root = rootAtt and rootAtt.Parent :: BasePart?
	if where and root and flatDistance(root.Position, where[1]) > where[3] then
		local arrowColor = if s and s.place == "sell" then Color3.fromRGB(80, 255, 115) else YELLOW
		target.Position = where[1]
		markerText.Text = where[2]
		markerText.TextColor3 = arrowColor
		markerArrow.TextColor3 = arrowColor
		marker.StudsOffset = Vector3.new(0, 5.5 + bounce / 12, 0)
		beam.Color = ColorSequence.new(arrowColor)
		beam.Enabled = true
		marker.Enabled = true
		updateChevrons(root.Position, where[1], arrowColor)
	else
		beam.Enabled = false
		marker.Enabled = false
		hideChevrons()
	end
end)
