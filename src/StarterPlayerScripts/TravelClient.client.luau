-- GAME place: the UI pack's hidden "Teleport" button on the left HUD becomes a "Lobby" button
-- (see TravelServer). Opens a big, unmistakable center-screen confirmation dialog before returning to the Lobby.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local left = playerGui:WaitForChild("GameUI"):WaitForChild("HUD"):WaitForChild("Left")
local button = left:WaitForChild("Teleport") :: GuiButton
local caption = button:FindFirstChild("Text") :: TextLabel?

local function setCaption(text: string)
	if caption then
		caption.Text = text
		local inner = caption:FindFirstChild("InnerText")
		if inner and inner:IsA("TextLabel") then
			inner.Text = text
		end
	end
end

button.Visible = true
button.Active = true
setCaption("Lobby")

-- Build big center-screen Return-to-Lobby confirmation modal
local FONT_TITLE = Font.new("rbxasset://fonts/families/FredokaOne.json")
local FONT_BODY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local WHITE = Color3.new(1, 1, 1)
local DARK = Color3.fromRGB(20, 26, 40)

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(class)
	for k, v in props do
		(o :: any)[k] = v
	end
	o.Parent = parent
	return o
end

local confirmGui = new("ScreenGui", {
	Name = "LobbyConfirmUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 50,
	Enabled = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local backdrop = new("TextButton", {
	Name = "Backdrop",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.45,
	BorderSizePixel = 0,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 1,
}, confirmGui)

local card = new("Frame", {
	Name = "Dialog",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.42, 0.38),
	BackgroundColor3 = Color3.fromRGB(28, 38, 56),
	BorderSizePixel = 0,
	ZIndex = 2,
}, confirmGui)
new("UIAspectRatioConstraint", { AspectRatio = 1.65 }, card)
new("UISizeConstraint", { MinSize = Vector2.new(360, 220), MaxSize = Vector2.new(640, 390) }, card)
new("UICorner", { CornerRadius = UDim.new(0, 18) }, card)
new("UIStroke", { Color = Color3.fromRGB(250, 198, 54), Thickness = 4 }, card)
local cardScale = new("UIScale", { Scale = 1 }, card)

-- Gold/Teal header bar
local header = new("Frame", {
	Name = "Header",
	Size = UDim2.fromScale(1, 0.25),
	BackgroundColor3 = Color3.fromRGB(24, 148, 178),
	BorderSizePixel = 0,
	ZIndex = 3,
}, card)
new("UICorner", { CornerRadius = UDim.new(0, 16) }, header)
new("UIGradient", {
	Color = ColorSequence.new(Color3.fromRGB(48, 196, 224), Color3.fromRGB(22, 118, 168)),
	Rotation = 90,
}, header)

local headerTitle = new("TextLabel", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.84, 0.72),
	FontFace = FONT_TITLE,
	Text = "RETURN TO LOBBY?",
	TextColor3 = Color3.fromRGB(255, 228, 86),
	TextScaled = true,
	ZIndex = 4,
}, header)
new("UIStroke", { Color = DARK, Thickness = 3 }, headerTitle)

-- Big clear body message
local bodyText = new("TextLabel", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.30),
	Size = UDim2.fromScale(0.88, 0.22),
	FontFace = FONT_TITLE,
	Text = "Are you sure you want to leave\nand go back to the Lobby?",
	TextColor3 = WHITE,
	TextScaled = true,
	TextWrapped = true,
	ZIndex = 4,
}, card)
new("UIStroke", { Color = DARK, Thickness = 2 }, bodyText)

local saveNote = new("TextLabel", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.54),
	Size = UDim2.fromScale(0.84, 0.11),
	FontFace = FONT_BODY,
	Text = "Your Cash, Gems & Progress are safely saved!",
	TextColor3 = Color3.fromRGB(140, 238, 175),
	TextScaled = true,
	ZIndex = 4,
}, card)

-- Action buttons row: CANCEL / YES, RETURN
local function makeDialogBtn(name: string, label: string, posX: number, topCol: Color3, botCol: Color3): TextButton
	local b = new("TextButton", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(posX, 0.92),
		Size = UDim2.fromScale(0.41, 0.22),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 4,
	}, card)
	new("UICorner", { CornerRadius = UDim.new(0, 12) }, b)
	new("UIStroke", { Color = DARK, Thickness = 3 }, b)
	new("UIGradient", { Color = ColorSequence.new(topCol, botCol), Rotation = 90 }, b)
	local txt = new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.88, 0.72),
		FontFace = FONT_TITLE,
		Text = label,
		TextColor3 = WHITE,
		TextScaled = true,
		ZIndex = 5,
	}, b)
	new("UIStroke", { Color = DARK, Thickness = 2.5 }, txt)
	return b
end

local cancelBtn = makeDialogBtn("CancelBtn", "CANCEL", 0.27, Color3.fromRGB(130, 145, 165), Color3.fromRGB(80, 92, 112))
local confirmBtn = makeDialogBtn("ConfirmBtn", "YES, RETURN", 0.73, Color3.fromRGB(70, 224, 110), Color3.fromRGB(28, 158, 66))

local function openConfirm()
	confirmGui.Enabled = true
	cardScale.Scale = 0.82
	TweenService:Create(cardScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function closeConfirm()
	confirmGui.Enabled = false
	setCaption("Lobby")
end

button.Activated:Connect(function()
	if confirmGui.Enabled then
		closeConfirm()
	else
		openConfirm()
	end
end)

cancelBtn.Activated:Connect(closeConfirm)
backdrop.Activated:Connect(closeConfirm)
confirmBtn.Activated:Connect(function()
	closeConfirm()
	remotes:WaitForChild("ToLobby"):FireServer()
end)
