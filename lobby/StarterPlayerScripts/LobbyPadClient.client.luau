-- LOBBY client: the WORLDS panel on a PLAY pad + the light ring on every busy pad (★ made by Claude, 2026-11-26).
-- WORLDS panel (a copy of the UI kit's Upgrades window): shows while you stand in a pad's queue (Remotes.Party "wait" / "close"). One card per world (colour +
-- name for now, no pictures yet): SELECTED / SELECT / LOCKED with how to unlock it. Only the pad's LEADER can pick a
-- world, switch FRIENDS ONLY or press START (Remotes.PadControl); the others see the leader's choice.
-- Light column: every pad with someone on it (pad attribute Count > 0) gets a round warp column of light (curved beams,
-- glowing base ring, fading upward), sparks shooting up inside and chalk dust drifting off the rim, in the colour of
-- the pad's world, so everyone in the server can see the pad is taken.
-- The pad state comes from the pad model's attributes (LobbyServer publish): Count, Size, Leader, World, FriendsOnly.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local party = remotes:WaitForChild("Party") :: RemoteEvent
local control = remotes:WaitForChild("PadControl") :: RemoteEvent
local player = Players.LocalPlayer
local pads = workspace:WaitForChild("Lobby"):WaitForChild("Pads")

local WHITE = Color3.new(1, 1, 1)
local PAD_RADIUS = 7

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(class)
	for k, v in props do
		(o :: any)[k] = v
	end
	o.Parent = parent
	return o
end
-- WORLDS panel, built from the game's UI kit: a copy of the Upgrades window (GameUI.Main.Upgrades: header, close
-- button, stud-texture buttons, RowTemplate cards). Cards use the world's colour until there are pictures.
local kitGui = player:WaitForChild("PlayerGui"):WaitForChild("GameUI")
local kit = kitGui:WaitForChild("Main"):WaitForChild("Upgrades")
local gui = new("ScreenGui", { Name = "PadWorldsUI", ResetOnSpawn = false, DisplayOrder = 15, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player.PlayerGui) -- same layering as the kit's GameUI
local panel = kit:Clone()
panel.Name = "Worlds"
for _, d in panel:GetDescendants() do
	if d:IsA("LuaSourceContainer") then
		d:Destroy()
	end
end
panel.AnchorPoint = Vector2.new(1, 0.5)
panel.Position = UDim2.new(1, -24, 0.49, 0)
panel.Size = UDim2.fromScale(0.34, 0.75)
panel.Visible = true
local ASPECT = 0.95
local k = (panel:FindFirstChildOfClass("UIAspectRatioConstraint") :: UIAspectRatioConstraint)
local oldAspect = k.AspectRatio
k.AspectRatio = ASPECT
panel.Parent = gui
-- keep the header as tall as in the kit window (the window is taller now)
local header = panel:WaitForChild("Header") :: Frame
local hy = header.Size.Y.Scale * ASPECT / oldAspect
header.Size = UDim2.new(header.Size.X.Scale, 0, hy, 0)
local body = panel:WaitForChild("Main") :: Frame
body.Size = UDim2.new(body.Size.X.Scale, 0, 1 - hy - 0.01, 0)
local tabs = body:WaitForChild("Tabs") :: Frame
local list = body:WaitForChild("List") :: ScrollingFrame
tabs.Size = UDim2.new(tabs.Size.X.Scale, 0, 0.084, 0)
tabs.Position = UDim2.new(tabs.Position.X.Scale, 0, 0.016, 0)
-- party-size selector bar with crisp person-silhouette icons (1..4 players) right under Friends/Start
local sizeBar = new("Frame", {
	Name = "SizeBar",
	BackgroundTransparency = 1,
	Position = UDim2.new(tabs.Position.X.Scale, 0, 0.108, 0),
	Size = UDim2.new(tabs.Size.X.Scale, 0, 0.102, 0),
}, body)
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0.02, 0),
}, sizeBar)
list.Position = UDim2.new(0.025, 0, 0.222, 0)
list.Size = UDim2.new(0.955, 0, 0.76, 0)
list.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
list.AutomaticCanvasSize = Enum.AutomaticSize.None
local listLayout = list:FindFirstChildOfClass("UIListLayout")
local listPad = list:FindFirstChildOfClass("UIPadding")
if listPad then
	listPad.PaddingTop = UDim.new(0, 8)
	listPad.PaddingBottom = UDim.new(0, 14)
	listPad.PaddingLeft = UDim.new(0, 2)
	listPad.PaddingRight = UDim.new(0, 10)
end
local function updateListCanvas()
	if listLayout then
		local top = if listPad then listPad.PaddingTop.Offset else 0
		local bot = if listPad then listPad.PaddingBottom.Offset else 0
		list.CanvasSize = UDim2.fromOffset(0, math.ceil(listLayout.AbsoluteContentSize.Y) + top + bot + 10)
	end
end
if listLayout then
	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateListCanvas)
end
list:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateListCanvas)
for _, b in tabs:GetChildren() do
	if b:IsA("GuiButton") then
		b:Destroy()
	end
end
local rowTemplate = panel:WaitForChild("RowTemplate") :: Frame
local proto = panel:WaitForChild("ButtonProto") :: TextButton

local function setText(label: Instance?, s: string)
	if label and label:IsA("TextLabel") then
		label.Text = s
		local inner = label:FindFirstChild("InnerText")
		if inner and inner:IsA("TextLabel") then
			inner.Text = s
		end
	end
end
-- kit button: label + gradient colours (same as ShopClient)
local function buttonText(button: Instance, s: string, colors: ColorSequence)
	local container = button:FindFirstChild("Container")
	if container then
		setText(container:FindFirstChild("Text"), s)
		local grad = container:FindFirstChildOfClass("UIGradient")
		if grad then
			grad.Color = colors
		end
	end
end
local G_GREEN = ColorSequence.new(Color3.fromRGB(0, 234, 0), Color3.fromRGB(0, 160, 40))
local G_GREY = ColorSequence.new(Color3.fromRGB(150, 150, 150), Color3.fromRGB(90, 90, 90))
local G_GOLD = ColorSequence.new(Color3.fromRGB(255, 220, 60), Color3.fromRGB(255, 150, 0))
local G_RED = ColorSequence.new(Color3.fromRGB(255, 90, 90), Color3.fromRGB(200, 20, 30))
local G_BLUE = ColorSequence.new(Color3.fromRGB(90, 190, 255), Color3.fromRGB(30, 110, 230))

-- header: "Worlds" with the HUD's teleport icon
local hc = header:FindFirstChild("Container")
if hc then
	setText(hc:FindFirstChild("Text"), "Worlds")
	local icon = hc:FindFirstChild("Icon") :: ImageLabel?
	local hud = kitGui:FindFirstChild("HUD")
	local hudLeft = hud and hud:FindFirstChild("Left")
	local tp = hudLeft and hudLeft:FindFirstChild("Teleport")
	local tpIcon = tp and tp:FindFirstChild("Icon") :: ImageLabel?
	if icon and tpIcon then
		icon.Image = tpIcon.Image
	end
end
local closeB = panel:FindFirstChild("Close", true) :: GuiButton?

-- top row: FRIENDS ONLY + START (kit buttons)
local function kitButton(name: string, width: number): TextButton
	local b = proto:Clone()
	b.Name = name
	b.Visible = true
	b.Size = UDim2.fromScale(width, 0.95)
	b.Parent = tabs
	return b
end
local friendsB = kitButton("Friends", 0.62)
local startB = kitButton("Start", 0.34)
local layout = tabs:FindFirstChildOfClass("UIListLayout")
if layout then
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0.03, 0)
end

-- party-size selector buttons with crisp person-silhouette icons (1..4 people + big number)
local function buildPersonIcons(container: Instance, count: number)
	-- Hide default stretched text label so our custom person icons + crisp number sit cleanly!
	local txt = container:FindFirstChild("Text")
	if txt and txt:IsA("GuiObject") then
		txt.Visible = false
	end
	local iconRow = new("Frame", {
		Name = "PersonIcons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromScale(0.92, 0.56),
		ZIndex = 6,
	}, container)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(if count >= 4 then 0.02 else 0.04, 0),
	}, iconRow)
	local slotW = if count == 1 then 0.30 elseif count == 2 then 0.28 elseif count == 3 then 0.26 else 0.22
	for i = 1, count do
		local person = new("Frame", {
			Name = "P" .. i,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(slotW, 0.94),
			ZIndex = 7,
		}, iconRow)
		new("UIAspectRatioConstraint", { AspectRatio = 0.72 }, person)
		-- Circular head
		local head = new("Frame", {
			Name = "Head",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.04),
			Size = UDim2.fromScale(0.56, 0.40),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			ZIndex = 8,
		}, person)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, head)
		new("UIStroke", { Color = Color3.fromRGB(20, 28, 38), Thickness = 1.6 }, head)
		-- Rounded shoulders/torso
		local torso = new("Frame", {
			Name = "Torso",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.96),
			Size = UDim2.fromScale(0.92, 0.48),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			ZIndex = 8,
		}, person)
		new("UICorner", { CornerRadius = UDim.new(0.45, 0) }, torso)
		new("UIStroke", { Color = Color3.fromRGB(20, 28, 38), Thickness = 1.6 }, torso)
	end
	-- Clean bold count label right under the person icons ("1", "2", "3", "4")
	local num = new("TextLabel", {
		Name = "CountNum",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.97),
		Size = UDim2.fromScale(0.9, 0.34),
		FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json"),
		Text = tostring(count),
		TextColor3 = WHITE,
		TextScaled = true,
		ZIndex = 8,
	}, container)
	new("UIStroke", { Color = Color3.fromRGB(20, 28, 38), Thickness = 2 }, num)
end

local myPad: Model? = nil
local hidden = false -- closed with X: stays closed until you step on a pad again

local sizeButtons: { TextButton } = {}
for n = 1, 4 do
	local sb = proto:Clone()
	sb.Name = "Size" .. n
	sb.Visible = true
	sb.Size = UDim2.fromScale(0.23, 0.94)
	sb.Parent = sizeBar
	local cont = sb:FindFirstChild("Container")
	if cont then
		buildPersonIcons(cont, n)
	end
	sb.Activated:Connect(function()
		if myPad and (myPad:GetAttribute("Leader") or 0) == player.UserId then
			control:FireServer("Size", n)
		end
	end)
	sizeButtons[n] = sb
end

-- one card per world (RowTemplate): world colour, "World N", the world's name, how to unlock it, SELECT button
type Card = { row: Frame, buy: TextButton }
local cards: { Card } = {}
for w = 1, #C.WorldPlaceIds do
	local col = C.WorldColors[w] or Color3.fromRGB(80, 160, 255)
	local row = rowTemplate:Clone()
	row.Name = "World" .. w
	row.LayoutOrder = w
	row.Visible = true
	local ar = row:FindFirstChildOfClass("UIAspectRatioConstraint")
	if ar then
		ar.AspectRatio = 2.6
	end
	local g = row:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = ColorSequence.new(col:Lerp(Color3.new(1, 1, 1), 0.2), col:Lerp(Color3.new(), 0.4))
	end
	local icon = row:FindFirstChild("Icon")
	if icon then
		icon:Destroy()
	end
	-- the world's picture fills the card (under the texts), darkened on the left so the names stay readable
	local img = C.WorldImages and C.WorldImages[w]
	if img then
		local pic = Instance.new("ImageLabel")
		pic.Name = "Picture"
		pic.BackgroundTransparency = 1
		pic.Size = UDim2.fromScale(1, 1)
		pic.Image = img
		pic.ScaleType = Enum.ScaleType.Crop
		pic.ZIndex = 0
		local rc = row:FindFirstChildOfClass("UICorner")
		if rc then
			rc:Clone().Parent = pic
		end
		local shade = Instance.new("Frame")
		shade.Name = "Shade"
		shade.Size = UDim2.fromScale(1, 1)
		shade.BackgroundColor3 = Color3.new()
		shade.BorderSizePixel = 0
		local sg = Instance.new("UIGradient")
		sg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.55, 0.75), NumberSequenceKeypoint.new(1, 1) })
		sg.Parent = shade
		if rc then
			rc:Clone().Parent = shade
		end
		shade.Parent = pic
		pic.Parent = row
	end
	local title = row:FindFirstChild("Title") :: TextLabel
	local desc = row:FindFirstChild("Desc") :: TextLabel
	local info = row:FindFirstChild("Info") :: TextLabel
	title.Position, title.Size = UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.6, 0.36)
	desc.Position, desc.Size = UDim2.fromScale(0.05, 0.42), UDim2.fromScale(0.5, 0.16)
	info.Position, info.Size = UDim2.fromScale(0.05, 0.68), UDim2.fromScale(0.5, 0.24)
	for _, l in { title, desc, info } do
		l.TextXAlignment = Enum.TextXAlignment.Left
	end
	setText(title, "World " .. w)
	setText(desc, C.WorldNames[w] or "")
	local buy = row:FindFirstChild("Buy") :: TextButton
	buy.Size = UDim2.fromScale(0.36, 0.3)
	buy.AnchorPoint = Vector2.new(1, 1)
	buy.Position = UDim2.fromScale(0.96, 0.92)
	buy.Activated:Connect(function()
		control:FireServer("World", w)
	end)
	row.Parent = list
	cards[w] = { row = row, buy = buy }
end
rowTemplate:Destroy()
proto.Visible = false
task.defer(updateListCanvas)

local hintL = Instance.new("TextLabel")
hintL.BackgroundTransparency = 1
hintL.AnchorPoint = Vector2.new(0.5, 0)
hintL.Position = UDim2.fromScale(0.5, 1.015)
hintL.Size = UDim2.fromScale(0.95, 0.05)
hintL.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
hintL.TextScaled = true
hintL.TextColor3 = Color3.new(1, 1, 1)
local hs = Instance.new("UIStroke")
hs.Thickness = 2
hs.Parent = hintL
hintL.Parent = panel

local function findMyPad(): Model?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local best, bd = nil, 12
	for _, m in pads:GetChildren() do
		local c = m:FindFirstChild("PadCenter") :: BasePart?
		if c and (m:GetAttribute("Count") or 0) > 0 then
			local d = (Vector3.new(c.Position.X, 0, c.Position.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
			if d < bd then
				best, bd = m, d
			end
		end
	end
	return best
end

local function refresh()
	local pad = myPad
	if not pad then
		return
	end
	local leaderId = pad:GetAttribute("Leader") or 0
	local isLeader = leaderId == player.UserId
	local world = pad:GetAttribute("World") or 1
	local leader = Players:GetPlayerByUserId(leaderId)
	for w, c in cards do
		local open = C.worldOpen(player, w)
		local picked = w == world
		setText(c.row:FindFirstChild("Info"), if not open then (C.WorldLockText[w] or "LOCKED") else "")
		local stroke = c.row:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if picked then Color3.fromRGB(255, 220, 60) else Color3.new()
			stroke.Thickness = if picked then 5 else 3
		end
		if picked then
			buttonText(c.buy, "SELECTED", G_GOLD)
		elseif not open then
			buttonText(c.buy, "LOCKED", G_RED)
		elseif isLeader then
			buttonText(c.buy, "SELECT", G_BLUE)
		else
			buttonText(c.buy, "OPEN", G_GREY)
		end
		c.buy.Active = isLeader and open and not picked
	end
	local fo = pad:GetAttribute("FriendsOnly") == true
	local curSize = pad:GetAttribute("Size") or 4
	local curCount = pad:GetAttribute("Count") or 1
	for n, sb in sizeButtons do
		local pickedSize = (n == curSize)
		local canPick = isLeader and (n >= curCount)
		local gradColor = if pickedSize then G_GOLD elseif canPick then G_BLUE else G_GREY
		local cont = sb:FindFirstChild("Container")
		if cont then
			local grad = cont:FindFirstChildOfClass("UIGradient")
			if grad then
				grad.Color = gradColor
			end
			local iconTint = if pickedSize then WHITE elseif canPick then Color3.fromRGB(235, 248, 255) else Color3.fromRGB(190, 195, 200)
			local row = cont:FindFirstChild("PersonIcons")
			if row then
				for _, d in row:GetDescendants() do
					if d:IsA("Frame") and (d.Name == "Head" or d.Name == "Torso") then
						d.BackgroundColor3 = iconTint
					end
				end
			end
			local num = cont:FindFirstChild("CountNum")
			if num and num:IsA("TextLabel") then
				num.TextColor3 = iconTint
			end
		end
		sb.Active = canPick and not pickedSize
	end
	buttonText(friendsB, if fo then "FRIENDS ONLY: ON" else "FRIENDS ONLY: OFF", if fo then G_GREEN else G_GREY)
	buttonText(startB, "START", if isLeader then G_GOLD else G_GREY)
	friendsB.Active, startB.Active = isLeader, isLeader
	hintL.Text = if isLeader then "Pick party size (1-4), World, or press START"
		else (if leader then leader.DisplayName else "The leader") .. " picks size & world"
end
friendsB.Activated:Connect(function()
	if myPad and (myPad:GetAttribute("Leader") or 0) == player.UserId then
		control:FireServer("Friends", myPad:GetAttribute("FriendsOnly") ~= true)
	end
end)
startB.Activated:Connect(function()
	if myPad and (myPad:GetAttribute("Leader") or 0) == player.UserId then
		control:FireServer("Start")
	end
end)
if closeB then
	closeB.Activated:Connect(function()
		hidden = true
		gui.Enabled = false
	end)
end

local watched: { RBXScriptConnection } = {}
local function setPad(pad: Model?)
	if pad == myPad then
		return
	end
	for _, c in watched do
		c:Disconnect()
	end
	table.clear(watched)
	myPad = pad
	if pad then
		for _, a in { "Leader", "World", "FriendsOnly", "Count", "Size" } do
			table.insert(watched, pad:GetAttributeChangedSignal(a):Connect(refresh))
		end
		refresh()
	end
end

party.OnClientEvent:Connect(function(kind: string)
	if kind == "wait" then
		if not myPad then
			setPad(findMyPad())
		end
		if myPad and not hidden and not gui.Enabled then
			gui.Enabled = true
			local sc = panel:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
			sc.Parent = panel
			sc.Scale = 0.85
			local tw = TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 })
			tw.Completed:Connect(updateListCanvas)
			tw:Play()
			task.defer(updateListCanvas)
		end
	elseif kind == "close" then
		setPad(nil)
		hidden = false
		gui.Enabled = false
	end
end)
for _, a in { "World2Unlocked", "World3Unlocked" } do
	player:GetAttributeChangedSignal(a):Connect(refresh)
end

-- busy-pad light ring (every pad, every client) ------------------------------------------------------------------------
local fxFolder = new("Folder", { Name = "PadFX" }, workspace)
-- the column: ReplicatedStorage.WarpTube (★ Claude: a seamless 64-sided open tube, models/Lobby/warp_tube.py) drawn
-- through a SpecialMesh so it can be tinted (VertexColor) per world. Its texture fades from solid at the floor to clear
-- at the top. A second, short tube in Neon is the glowing ring at the base.
local tubeTemplate = RS:WaitForChild("WarpTube", 10) :: MeshPart?
local COLUMN_H = 11

local function tube(parent: Instance, pos: Vector3, radius: number, height: number, neon: boolean, name: string): Part?
	if not tubeTemplate then
		return nil
	end
	local part = new("Part", {
		Name = name, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Size = Vector3.new(0.2, 0.2, 0.2), Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		Transparency = if neon then 0.25 else 0.05, CFrame = CFrame.new(pos + Vector3.new(0, height / 2, 0)),
	}, parent)
	new("SpecialMesh", {
		MeshType = Enum.MeshType.FileMesh, MeshId = tubeTemplate.MeshId,
		TextureId = if neon then "" else tubeTemplate.TextureID,
		Scale = Vector3.new(radius, height, radius),
	}, part)
	return part
end

local function buildFx(pad: Model, centre: BasePart): Model
	local m = new("Model", { Name = pad.Name }, fxFolder)
	local base = centre.Position + Vector3.new(0, 0.15, 0)
	-- (a textured mesh only shows its texture's see-through parts when the part itself is a little transparent: 0.05)
	tube(m, base, PAD_RADIUS, COLUMN_H, false, "Column")
	tube(m, base, PAD_RADIUS - 0.2, COLUMN_H * 0.8, false, "ColumnInner") -- a second wall inside: a denser glow
	tube(m, base, PAD_RADIUS - 0.05, 0.5, true, "BaseRing")
	-- warp sparks: thin streaks shooting up inside the column
	local disc = new("Part", {
		Name = "Sparks", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1,
		Size = Vector3.new(PAD_RADIUS * 1.8, 0.2, PAD_RADIUS * 1.8), CFrame = CFrame.new(centre.Position + Vector3.new(0, 0.3, 0)),
	}, m)
	new("ParticleEmitter", {
		Name = "Warp", Shape = Enum.ParticleEmitterShape.Box, EmissionDirection = Enum.NormalId.Top,
		Rate = 30, Lifetime = NumberRange.new(0.8, 1.3), Speed = NumberRange.new(7, 13), SpreadAngle = Vector2.new(2, 2),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) }),
		Squash = NumberSequence.new(-2.5), -- stretched into streaks
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
		LightEmission = 1, LightInfluence = 0, Texture = "rbxasset://textures/particles/sparkles_main.dds",
	}, disc)
	-- chalk dust: little squares drifting up from the rim
	local dustPart = new("Part", {
		Name = "Dust", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1,
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, PAD_RADIUS * 2, PAD_RADIUS * 2),
		CFrame = CFrame.new(centre.Position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
	}, m)
	new("ParticleEmitter", {
		Name = "Chalk", Shape = Enum.ParticleEmitterShape.Cylinder, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward, EmissionDirection = Enum.NormalId.Right,
		Rate = 22, Lifetime = NumberRange.new(1.6, 2.6), Speed = NumberRange.new(1.5, 3),
		Acceleration = Vector3.new(0, 1.2, 0), SpreadAngle = Vector2.new(10, 10),
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-60, 60),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		LightEmission = 0.5, Texture = "rbxasset://textures/particles/sparkles_main.dds",
	}, dustPart)
	return m
end

local fx: { [Model]: Model } = {}
local function updateFx(pad: Model)
	local centre = pad:FindFirstChild("PadCenter") :: BasePart?
	if not centre then
		return
	end
	local busy = (pad:GetAttribute("Count") or 0) > 0
	local f = fx[pad]
	if busy and not f then
		f = buildFx(pad, centre)
		fx[pad] = f
	end
	if not f then
		return
	end
	if not busy then
		-- pad empty again: the column goes (rebuilt when someone steps on)
		f:Destroy()
		fx[pad] = nil
		return
	end
	local col = Color3.fromRGB(40, 212, 224) -- crisp ERASE HQ turquoise-teal warp beam VFX matching ceiling & leaderboard
	for _, d in f:GetDescendants() do
		if d:IsA("SpecialMesh") then
			local ring = d.Parent ~= nil and d.Parent.Name == "BaseRing"
			local c = if ring then col:Lerp(WHITE, 0.3) else col
			d.VertexColor = Vector3.new(c.R, c.G, c.B) * (if ring then 1 else 1.6)
			if d.Parent and d.Parent:IsA("BasePart") then
				(d.Parent :: BasePart).Color = c
			end
		elseif d:IsA("ParticleEmitter") then
			d.Enabled = busy
			d.Color = ColorSequence.new(WHITE, col)
		end
	end
end
local function watchPad(pad: Instance)
	if not pad:IsA("Model") then
		return
	end
	pad:GetAttributeChangedSignal("Count"):Connect(function()
		updateFx(pad)
	end)
	pad:GetAttributeChangedSignal("World"):Connect(function()
		updateFx(pad)
	end)
	updateFx(pad)
end
for _, p in pads:GetChildren() do
	watchPad(p)
end
pads.ChildAdded:Connect(watchPad)

-- the curtain breathes a little so it reads as alive
local t = 0
RunService.Heartbeat:Connect(function(dt)
	t += dt
	local k = 0.5 + 0.5 * math.sin(t * 2.2)
	for _, f in fx do
		for _, d in f:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "BaseRing" then
				d.Transparency = 0.15 + 0.25 * k
			end
		end
	end
end)
