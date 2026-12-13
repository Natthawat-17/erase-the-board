-- GAME place: the UI pack's hidden "Teleport" button on the left HUD becomes a "Lobby" button (see TravelServer).
-- Pressing it opens a confirm window built from the game's UI kit (clone of GameUI.Main.Upgrades), redesigned by
-- Claude 2026-12-06: original kit Teleport icon, blue kit button, STAY / GO TO LOBBY.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local ICON = "rbxassetid://111679478226040" -- the kit's own Teleport icon (user kept it, 2026-12-06)
local gameUI = playerGui:WaitForChild("GameUI")
local left = gameUI:WaitForChild("HUD"):WaitForChild("Left")
local button = left:WaitForChild("Teleport") :: GuiButton

local function seq(a: Color3, b: Color3)
	return ColorSequence.new(a, b)
end

local function setText(label: Instance?, text: string)
	if label and label:IsA("TextLabel") then
		label.Text = text
		local inner = label:FindFirstChild("InnerText")
		if inner and inner:IsA("TextLabel") then
			inner.Text = text
		end
	end
end

-- HUD button: kit icon, blue "home" colours, caption Lobby
do
	local icon = button:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = ICON
	end
	local g = button:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = seq(Color3.fromRGB(92, 214, 255), Color3.fromRGB(28, 96, 230))
	end
	local inner = button:FindFirstChild("InnerStroke")
	if inner and inner:IsA("UIStroke") then
		inner.Color = Color3.fromRGB(150, 232, 255)
	end
	setText(button:FindFirstChild("Text"), "Lobby")
	button.Visible = true
	button.Active = true
end

-- confirm window from the kit --------------------------------------------------------------------------------------------
local kit = gameUI:WaitForChild("Main"):WaitForChild("Upgrades")
local gui = Instance.new("ScreenGui")
gui.Name = "LobbyConfirmUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50
gui.Enabled = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local backdrop = Instance.new("TextButton")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
backdrop.BackgroundTransparency = 0.45
backdrop.BorderSizePixel = 0
backdrop.Text = ""
backdrop.AutoButtonColor = false
backdrop.ZIndex = 0
backdrop.Parent = gui

local win = kit:Clone()
win.Name = "Dialog"
win.Visible = true
win.AnchorPoint = Vector2.new(0.5, 0.5)
win.Position = UDim2.fromScale(0.5, 0.5)
for _, n in { "RowTemplate" } do
	local x = win:FindFirstChild(n)
	if x then
		x:Destroy()
	end
end
local proto = win:FindFirstChild("ButtonProto") :: GuiButton
proto.Parent = nil
local main = win:WaitForChild("Main")
for _, n in { "Tabs", "List" } do
	local x = main:FindFirstChild(n)
	if x then
		x:Destroy()
	end
end
local ar = win:FindFirstChildOfClass("UIAspectRatioConstraint")
if ar then
	ar.AspectRatio = 1.75
end
local scale = Instance.new("UIScale")
scale.Parent = win
win.Parent = gui

-- header: kit icon + title
local hdr = win.Header.Container
local hIcon = hdr:FindFirstChild("Icon")
if hIcon and hIcon:IsA("ImageLabel") then
	hIcon.Image = ICON
end
setText(hdr:FindFirstChild("Text"), "Lobby")
local closeBtn = hdr:FindFirstChild("Close") :: GuiButton?

-- body text: kit row labels as templates
-- blue studded kit card behind the text (user pick 2026-12-06): a clone of the kit's ButtonProto, not clickable,
-- with the kit's own two-layer text (dark shadow + white face)
local panel = proto:Clone()
panel.Name = "Card"
panel.Visible = true
panel.Active = false
panel.AutoButtonColor = false
panel.Selectable = false
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.fromScale(0.5, 0.06)
panel.Size = UDim2.fromScale(0.94, 0.44)
local box = panel:FindFirstChild("Container") :: Frame
do
	local g = box:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = ColorSequence.new(Color3.fromRGB(86, 186, 255), Color3.fromRGB(30, 92, 224))
	end
	local s = box:FindFirstChild("InnerStroke")
	if s and s:IsA("UIStroke") then
		s.Color = Color3.fromRGB(160, 226, 255)
	end
end
local textKit = box:FindFirstChild("Text") :: TextLabel
textKit.Parent = nil
panel.Parent = main

local function label(text: string, pos: UDim2, size: UDim2, face: Color3?): TextLabel
	local l = textKit:Clone()
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = pos
	l.Size = size
	setText(l, text)
	if face then
		local inner = l:FindFirstChild("InnerText") :: TextLabel?
		if inner then
			inner.TextColor3 = face
			local g = inner:FindFirstChildOfClass("UIGradient")
			if g then
				g.Enabled = false
			end
		end
	end
	l.Parent = box
	return l
end
label("Are you sure?", UDim2.fromScale(0.5, 0.4), UDim2.fromScale(0.86, 0.46))
label("Your Cash, Gems & Progress are saved!", UDim2.fromScale(0.5, 0.78), UDim2.fromScale(0.84, 0.2), Color3.fromRGB(255, 226, 70))

-- keep the card's studs the same size as on the buttons below (the kit tiles studs by scale, sized for button shapes)
local cardStuds = box:FindFirstChild("Texture") and box.Texture:FindFirstChild("Studs") :: ImageLabel?
local function fitStuds(btn: GuiObject)
	if cardStuds then
		local a = btn.AbsoluteSize
		if a.Y > 0 then
			cardStuds.TileSize = UDim2.fromOffset(a.X * 0.27, a.Y)
		end
	end
end

-- buttons: kit ButtonProto recoloured through its Container gradient
local function kitButton(name: string, text: string, x: number, top: Color3, bot: Color3, innerCol: Color3): GuiButton
	local b = proto:Clone()
	b.Name = name
	b.Visible = true
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.fromScale(x, 0.9)
	b.Size = UDim2.fromScale(0.4, 0.34)
	local c = b:FindFirstChild("Container")
	if c then
		local g = c:FindFirstChildOfClass("UIGradient")
		if g then
			g.Color = seq(top, bot)
		end
		local s = c:FindFirstChild("InnerStroke")
		if s and s:IsA("UIStroke") then
			s.Color = innerCol
		end
		setText(c:FindFirstChild("Text"), text)
	end
	b.Parent = main
	return b
end
local stayBtn = kitButton("StayBtn", "STAY", 0.27, Color3.fromRGB(255, 120, 120), Color3.fromRGB(220, 40, 70), Color3.fromRGB(255, 180, 180))
local goBtn = kitButton("GoBtn", "GO TO LOBBY", 0.73, Color3.fromRGB(120, 245, 120), Color3.fromRGB(30, 180, 70), Color3.fromRGB(190, 255, 190))
goBtn:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	fitStuds(goBtn)
end)
fitStuds(goBtn)

-- size: phone = wide, PC = medium, tablet = PC scaled up (see mobile-layout rules)
local cam = workspace.CurrentCamera
local function layout()
	local vp = cam.ViewportSize
	local phone = vp.Y < 540 or vp.X < 900
	win.Size = UDim2.fromScale(if phone then 0.6 else 0.4, 1)
	if ar then
		ar.AspectRatio = 1.75
	end
end
cam:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
layout()

local function openConfirm()
	gui.Enabled = true
	scale.Scale = 0.8
	TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end
local function closeConfirm()
	gui.Enabled = false
end

button.Activated:Connect(function()
	if gui.Enabled then
		closeConfirm()
	else
		openConfirm()
	end
end)
stayBtn.Activated:Connect(closeConfirm)
backdrop.Activated:Connect(closeConfirm)
if closeBtn then
	closeBtn.Activated:Connect(closeConfirm)
end
goBtn.Activated:Connect(function()
	closeConfirm()
	remotes:WaitForChild("ToLobby"):FireServer()
end)
