-- Edit-mode: adapt the "stud ui pack" (StarterGui.GameUI) for ERASE THE BOARD.
-- Unused parts of the pack are only hidden (Visible=false), not deleted, so they
-- can be used in later phases (Store, Rebirth, Daily, ...).
local CH = game:GetService("ChangeHistoryService")
local rec = CH:TryBeginRecording("ETB build UI")
local gui = game.StarterGui:FindFirstChild("GameUI")
assert(gui, "GameUI missing")
gui.ResetOnSpawn = false
local hud, main = gui.HUD, gui.Main
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

local function setText(label, text)
	label.Text = text
	local inner = label:FindFirstChild("InnerText")
	if inner then inner.Text = text end
end
local function label(parent, name, text, pos, size, align)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Text = text
	l.TextScaled = true
	l.FontFace = FONT
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	local s = Instance.new("UIStroke") s.Thickness = 2.5 s.Parent = l
	l.Parent = parent
	return l
end

-- HUD: hide what phase 1 does not use
for _, n in { "TopV1", "TopV2", "Right", "BottomRight", "Particles", "Daily" } do
	local f = hud:FindFirstChild(n) if f then f.Visible = false end
end
for _, b in hud.Left:GetChildren() do
	if b:IsA("GuiObject") then b.Visible = b.Name == "Upgrades" end
end

-- Top bar -> board cleaned %
local top = hud:FindFirstChild("TopV3") or hud:FindFirstChild("CleanBar")
top.Name = "CleanBar"
for _, n in { "Products", "OldProducts" } do local f = top:FindFirstChild(n) if f then f.Visible = false end end
local lvl = top:FindFirstChild("Level") or top:FindFirstChild("Percent") lvl.Name = "Percent" setText(lvl, "BOARD 0.0%")
local mx = top:FindFirstChild("Max") or top:FindFirstChild("Zone") mx.Name = "Zone" setText(mx, "ZONE 1")
top.Bar.Size = UDim2.fromScale(0.03, 1)

-- Bottom-left counters -> Cash + Dust
local stats = hud:FindFirstChild("BottomLeft") or hud:FindFirstChild("Stats")
stats.Name = "Stats"
local energy = stats:FindFirstChild("Energy") or stats:FindFirstChild("Cash") energy.Name = "Cash" energy.LayoutOrder = 2
setText(energy.Amount, "$0.00")
local trophies = stats:FindFirstChild("Trophies") or stats:FindFirstChild("Dust") trophies.Name = "Dust" trophies.LayoutOrder = 1
setText(trophies.Amount, "0/300")
for _, n in { "Rebirth", "Friends" } do local f = stats:FindFirstChild(n) if f then f.Visible = false end end
-- uploaded icons (same ids as Config.Icons)
energy.Icon.Image = "rbxassetid://110008806248584" -- coin_single
trophies.Icon.Image = "rbxassetid://131506398590863" -- ink_bucket
local upIcon = hud.Left.Upgrades:FindFirstChild("Icon") if upIcon then upIcon.Image = "rbxassetid://128406805032039" end -- upgrade arrow

-- Main frames: hide all; Upgrades is opened by ShopClient
for _, f in main:GetChildren() do if f:IsA("GuiObject") then f.Visible = false end end

-- System message template: name its two labels
local tmpl = main.SystemMessage.Template
local texts = {}
for _, c in tmpl:GetChildren() do if c.Name == "Text" or c.Name == "Sender" or c.Name == "Message" then table.insert(texts, c) end end
table.sort(texts, function(a, b) return a.Position.X.Scale < b.Position.X.Scale end)
if texts[1] then texts[1].Name = "Sender" setText(texts[1], "INFO:") end
if texts[2] then texts[2].Name = "Message" setText(texts[2], "Message text") end
tmpl.Visible = false

-- Quest card (copy of the message template) on the right side
local oldQ = hud:FindFirstChild("Quest") if oldQ then oldQ:Destroy() end
local quest = tmpl:Clone()
quest.Name = "Quest"
quest.Visible = true
quest.AnchorPoint = Vector2.new(1, 0.5)
quest.Position = UDim2.fromScale(0.985, 0.4)
quest.Size = UDim2.fromScale(0.24, 0.075)
quest.Sender.Name = "Title"
quest.Message.Name = "Text"
setText(quest.Title, "QUEST 1/6")
setText(quest.Text, "Erase 150 ink")
quest.Parent = hud

-- Upgrades panel: tabs + scrolling list + row template
local up = main.Upgrades
local header = up.Header.Container
setText(header.Text, "Upgrades")
local inner = up.Main
local skip = inner:FindFirstChild("Buttons") and inner.Buttons:FindFirstChild("Skip")
local buttonProto = skip and skip:Clone() or up:FindFirstChild("ButtonProto")
if skip then
	local price = buttonProto.Container:FindFirstChild("Price") if price then price:Destroy() end
	for _, d in buttonProto:GetDescendants() do if d:IsA("LuaSourceContainer") then d:Destroy() end end
end
for _, n in { "Character", "Buttons", "Tabs", "List" } do local f = inner:FindFirstChild(n) if f then f:Destroy() end end
local oldRow = up:FindFirstChild("RowTemplate") if oldRow then oldRow:Destroy() end
local oldProto = up:FindFirstChild("ButtonProto") if oldProto and oldProto ~= buttonProto then oldProto:Destroy() end

local tabs = Instance.new("Frame")
tabs.Name = "Tabs"
tabs.BackgroundTransparency = 1
tabs.Position = UDim2.fromScale(0.03, 0.04)
tabs.Size = UDim2.fromScale(0.94, 0.15)
tabs.Parent = inner
local tl = Instance.new("UIListLayout")
tl.FillDirection = Enum.FillDirection.Horizontal
tl.HorizontalAlignment = Enum.HorizontalAlignment.Center
tl.VerticalAlignment = Enum.VerticalAlignment.Center
tl.Padding = UDim.new(0.015, 0)
tl.SortOrder = Enum.SortOrder.LayoutOrder
tl.Parent = tabs
for i, name in { "General", "Tool", "Bag", "Vehicles", "Gems" } do
	local b = buttonProto:Clone()
	b.Name = name
	b.LayoutOrder = i
	b.AnchorPoint = Vector2.zero
	b.Size = UDim2.fromScale(0.186, 0.95)
	b.Visible = true -- the proto is hidden after the first run
	setText(b.Container.Text, name:upper())
	b.Parent = tabs
end

local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.Position = UDim2.fromScale(0.03, 0.22)
list.Size = UDim2.fromScale(0.94, 0.74)
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.ScrollBarThickness = 8
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.Parent = inner
local ll = Instance.new("UIListLayout")
ll.Padding = UDim.new(0, 8)
ll.SortOrder = Enum.SortOrder.LayoutOrder
ll.HorizontalAlignment = Enum.HorizontalAlignment.Center
ll.Parent = list
local pad = Instance.new("UIPadding") pad.PaddingTop = UDim.new(0, 6) pad.PaddingBottom = UDim.new(0, 6) pad.Parent = list

local row = Instance.new("Frame")
row.Name = "RowTemplate"
row.Visible = false
row.Size = UDim2.new(0.96, 0, 0, 1000) -- height comes from the aspect ratio below
row.BackgroundColor3 = Color3.new(1, 1, 1)
local ar = Instance.new("UIAspectRatioConstraint") ar.AspectRatio = 5.2 ar.DominantAxis = Enum.DominantAxis.Width ar.Parent = row
local rc = Instance.new("UICorner") rc.CornerRadius = UDim.new(0.18, 0) rc.Parent = row
local rs = Instance.new("UIStroke") rs.Thickness = 3 rs.Parent = row
local rg = Instance.new("UIGradient") rg.Rotation = 90
rg.Color = ColorSequence.new(Color3.fromRGB(70, 170, 255), Color3.fromRGB(40, 90, 220)) rg.Parent = row
local rowIcon = Instance.new("ImageLabel")
rowIcon.Name = "Icon"
rowIcon.BackgroundTransparency = 1
rowIcon.AnchorPoint = Vector2.new(0, 0.5)
rowIcon.Position = UDim2.fromScale(0.025, 0.5)
rowIcon.Size = UDim2.fromScale(0.85, 0.85)
rowIcon.SizeConstraint = Enum.SizeConstraint.RelativeYY
rowIcon.ScaleType = Enum.ScaleType.Fit
rowIcon.Parent = row
label(row, "Title", "Upgrade", UDim2.fromScale(0.2, 0.08), UDim2.fromScale(0.45, 0.38))
local d = label(row, "Desc", "What it does", UDim2.fromScale(0.2, 0.48), UDim2.fromScale(0.45, 0.22)) d.TextColor3 = Color3.fromRGB(220, 235, 255)
label(row, "Info", "Lv 0/10  •  8 → 11", UDim2.fromScale(0.2, 0.72), UDim2.fromScale(0.45, 0.22)).TextColor3 = Color3.fromRGB(255, 230, 120)
local buy = buttonProto:Clone()
buy.Name = "Buy"
buy.AnchorPoint = Vector2.new(1, 0.5)
buy.Position = UDim2.fromScale(0.97, 0.5)
buy.Size = UDim2.fromScale(0.32, 0.7)
buy.Visible = true
setText(buy.Container.Text, "$0.00")
buy.Parent = row
row.Parent = up

buttonProto.Name = "ButtonProto"
buttonProto.Visible = false
buttonProto.Parent = up

-- The pack ships every button with Active = false, and then a mouse click never fires
-- GuiButton.Activated (only MouseButton1Click). Our scripts listen to Activated.
for _, d in gui:GetDescendants() do
	if d:IsA("GuiButton") then d.Active = true end
end

if rec then CH:FinishRecording(rec, Enum.FinishRecordingOperation.Commit) end
return "ui ok"
