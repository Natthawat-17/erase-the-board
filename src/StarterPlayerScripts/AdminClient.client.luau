-- Admin panel for testing (only shows up for admins; see ServerScriptService.AdminServer).
-- Open/close: the small "ADMIN" button at the bottom right, or F2.
-- The same panel runs in the lobby (LobbyAdmin) and the game (AdminServer); each server sends its own buttons.
-- To add a button: add a line to SECTIONS and a matching action in that server script.
-- TARGET (left list): who the buttons act on: Me, any player in this server, or EVERYONE.
-- AMOUNT box: buttons whose arg is "INPUT" use the number typed there (e.g. Give $ / Set gems).
-- TEXT box: buttons whose arg is "TEXT" send what is typed there (a username for Unban / Add mod); buttons with a
-- table arg (Kick / Ban) send that table with .text = the TEXT box (the reason). Moderation + STAFF: Core.Staff.
-- The server checks the admin and every value; it gets (action, arg, targetUserId: 0 = me, -1 = everyone).
-- LOOK (2026-11-30): restyled like the UIverse Nametag Kit's Roles window (stud tile, purple streaked header, shadow
-- title, red X, slate stud body, dark boxes, stud buttons). Same behaviour as before.

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local remotes = RS:WaitForChild("Remotes")
local admin = remotes:WaitForChild("Admin") :: RemoteFunction
local player = Players.LocalPlayer

local okCheck, allowed, sections = pcall(admin.InvokeServer, admin, "check")
if not okCheck or not allowed or typeof(sections) ~= "table" then
	return
end

-- the buttons come from the server ("check" returns them): { { title, { { label, action, arg, colour } } } }
local SECTIONS = sections

local TILE = "rbxassetid://6927295847"
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local YELLOW = Color3.fromRGB(255, 236, 110)

---------------------------------------------------------------- helpers
local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(class)
	for k, v in props do
		(o :: any)[k] = v
	end
	o.Parent = parent
	return o
end
local function stroke(p: Instance, t: number, col: Color3?, mode: Enum.ApplyStrokeMode?): UIStroke
	return new("UIStroke", { Thickness = t, Color = col or BLACK, LineJoinMode = Enum.LineJoinMode.Miter, ApplyStrokeMode = mode or Enum.ApplyStrokeMode.Border }, p)
end
local function label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local t = new("TextLabel", { BackgroundTransparency = 1, Text = text, TextScaled = true, FontFace = FONT, TextColor3 = WHITE, ZIndex = 6 }, parent)
	for k, v in props or {} do
		(t :: any)[k] = v
	end
	stroke(t, 2, BLACK, Enum.ApplyStrokeMode.Contextual)
	return t
end
local function tween(o: Instance, t: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	tw:Play()
	return tw
end
local function studPanel(parent: Instance, props: { [string]: any }, top: Color3, bottom: Color3, studAlpha: number?, tile: number?): ImageLabel
	local f = new("ImageLabel", {
		Image = TILE, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(tile or 36, tile or 36), ImageTransparency = studAlpha or 0.6,
		BackgroundColor3 = WHITE, BorderSizePixel = 0,
	}, parent)
	for k, v in props do
		(f :: any)[k] = v
	end
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(top, bottom) }, f)
	return f
end
local function streaks(parent: Instance, z: number)
	local cg = new("CanvasGroup", { Name = "Shine", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z }, parent)
	local fade = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.46), NumberSequenceKeypoint.new(1, 1) })
	for i, s in { { 0.50, 0.5, 70 }, { 0.62, 0.5, 26 }, { 0.71, 0.5, 26 } } do
		local f = new("Frame", { Name = "Streak" .. i, BackgroundColor3 = WHITE, BorderSizePixel = 0, Rotation = -51, Size = UDim2.fromOffset(265, s[3]), Position = UDim2.fromScale(s[1], s[2]), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = z }, cg)
		new("UIGradient", { Transparency = fade }, f)
	end
	return cg
end
local function shadowTitle(parent: Instance, text: string, props: { [string]: any })
	local shadow = label(parent, text, props)
	shadow.TextColor3 = BLACK
	shadow.Position = shadow.Position + UDim2.fromOffset(0, 5)
	shadow:FindFirstChildOfClass("UIStroke").Thickness = 5
	local t = label(parent, text, props)
	t.ZIndex = shadow.ZIndex + 1
	t:FindFirstChildOfClass("UIStroke").Thickness = 5
	return t
end
local function hover(root: GuiObject, hit: GuiButton, big: number)
	local scale = new("UIScale", { Name = "HoverScale" }, root)
	local over = false
	hit.MouseEnter:Connect(function() over = true tween(scale, 0.15, { Scale = big }) end)
	hit.MouseLeave:Connect(function() over = false tween(scale, 0.15, { Scale = 1 }) end)
	hit.MouseButton1Down:Connect(function() tween(scale, 0.08, { Scale = 0.94 }) end)
	hit.MouseButton1Up:Connect(function() tween(scale, 0.12, { Scale = if over then big else 1 }) end)
end
-- stud button (the Roles window's role buttons): colour face, lighter top, thick black outline, white heavy text
local function studButton(parent: Instance, color: Color3, text: string, props: { [string]: any }?): (ImageLabel, TextButton)
	local root = studPanel(parent, { ZIndex = 6, ClipsDescendants = true }, color:Lerp(WHITE, 0.4), color, 0.7, 60)
	for k, v in props or {} do
		(root :: any)[k] = v
	end
	stroke(root, 3)
	local l = label(root, text, { Size = UDim2.new(1, -10, 0.62, 0), Position = UDim2.new(0, 5, 0.19, 0), ZIndex = 8 })
	l:FindFirstChildOfClass("UIStroke").Thickness = 2.2
	new("UITextSizeConstraint", { MaxTextSize = 20 }, l)
	local hit = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 20 }, root)
	hover(root, hit, 1.05)
	return root, hit
end
local function darkBox(parent: Instance, props: { [string]: any }): ImageLabel
	local f = studPanel(parent, { ZIndex = 4 }, Color3.fromRGB(44, 45, 56), Color3.fromRGB(36, 37, 47), 0.8, 60)
	for k, v in props do
		(f :: any)[k] = v
	end
	stroke(f, 4)
	return f
end
local function inputBox(parent: Instance, placeholder: string, x: number, y: number, w: number): TextBox
	local b = new("TextBox", {
		Size = UDim2.fromOffset(w, 42), Position = UDim2.fromOffset(x, y), BackgroundColor3 = Color3.fromRGB(32, 33, 42), BorderSizePixel = 0,
		PlaceholderText = placeholder, Text = "", TextColor3 = WHITE, PlaceholderColor3 = Color3.fromRGB(140, 142, 160),
		FontFace = FONT, TextSize = 17, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
	}, parent)
	stroke(b, 4)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12) }, b)
	return b
end
local function sectionTitle(parent: Instance, text: string, x: number, y: number, w: number?): TextLabel
	return label(parent, text, { Size = UDim2.fromOffset(w or 300, 20), Position = UDim2.fromOffset(x, y), TextXAlignment = Enum.TextXAlignment.Left })
end

local gui = new("ScreenGui", { Name = "AdminPanel", ResetOnSpawn = false, DisplayOrder = 50, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })

---------------------------------------------------------------- ADMIN toggle button (small purple stud tile)
local purple, purpleL = Color3.fromRGB(140, 60, 235), Color3.fromRGB(215, 170, 255)
local toggle = studPanel(gui, { Name = "Toggle", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(84, 32), ZIndex = 2, ClipsDescendants = true }, purpleL, purple, 0.6, 24)
stroke(toggle, 3)
local toggleText = label(toggle, "ADMIN", { Size = UDim2.new(1, -10, 0.66, 0), Position = UDim2.new(0, 5, 0.17, 0), ZIndex = 4 })
toggleText:FindFirstChildOfClass("UIStroke").Thickness = 2
local toggleHit = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 5 }, toggle)
hover(toggle, toggleHit, 1.06)
-- touch screens: bottom-right is Roblox's jump button, so put ADMIN in the top-right corner, up in the top-bar row
-- (this ScreenGui sits under the top bar, so lift it by the inset; the inset is still 0 when this script starts,
-- so re-place it when Roblox's top bar settles). The Quest sits lower on the right.
if UIS.TouchEnabled and not UIS.MouseEnabled then
	toggle.AnchorPoint = Vector2.new(1, 0)
	local GS = game:GetService("GuiService")
	local function place()
		toggle.Position = UDim2.new(1, -8, 0, 8 - GS:GetGuiInset().Y)
	end
	place()
	GS:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	task.delay(2, place)
	toggle.Size = UDim2.fromOffset(84, 36)
end

---------------------------------------------------------------- window
-- PHONE (short or narrow screen, picked once at start): its own wide, short layout so the text stays readable
local vp0 = workspace.CurrentCamera.ViewportSize
local PHONE = vp0.Y < 540 or vp0.X < 900
local L = if PHONE then {
	W = 920, H = 430, HEAD = 66, TITLE = 52, HEADING = false,
	TY = 74, LIST = 150, AMT = 254, TXT = 302, STAT = 350, STATH = 66, AY = 74, AH = 318, LW = 300, BTN = 42,
} else {
	W = 820, H = 640, HEAD = 94, TITLE = 74, HEADING = true,
	TY = 146, LIST = 196, AMT = 418, TXT = 490, STAT = 542, STATH = 88, AY = 146, AH = 462, LW = 300, BTN = 44,
}
local W, H = L.W, L.H
local win = new("Frame", { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Visible = false, ZIndex = 2 }, gui)
local fit = new("UIScale", { Name = "Fit" }, win)
local function doFit()
	local vp = workspace.CurrentCamera.ViewportSize
	local inset = game:GetService("GuiService"):GetGuiInset().Y
	-- a bit tighter on short (phone) screens so the window uses the height under the top bar
	local hFrac = if vp.Y < 540 then 0.97 else 0.9
	fit.Scale = math.min(1.25, vp.X * 0.96 / W, (vp.Y - inset) * hFrac / H)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(doFit)
doFit()

local body = studPanel(win, { Name = "Body", Size = UDim2.new(1, 0, 1, -L.HEAD), Position = UDim2.fromOffset(0, L.HEAD), ZIndex = 2 }, Color3.fromRGB(61, 62, 76), Color3.fromRGB(50, 51, 64), 0, 60)
body:FindFirstChildOfClass("UIGradient").Rotation = 0
stroke(body, 4)
local header = new("ImageLabel", {
	Name = "Header", Image = TILE, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(60, 60), ImageTransparency = 0.61,
	BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, L.HEAD), ZIndex = 3, ClipsDescendants = true,
}, win)
new("UIGradient", { Rotation = 0, Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(190, 120, 255)), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(140, 60, 235)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(215, 165, 255)), ColorSequenceKeypoint.new(0.75, Color3.fromRGB(150, 70, 240)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 40, 210)),
}) }, header)
stroke(header, 4)
streaks(header, 4)
shadowTitle(header, "Admin", { Size = UDim2.fromOffset(300, L.TITLE), Position = UDim2.fromOffset(18, (L.HEAD - L.TITLE) / 2 - 2), ZIndex = 6, TextXAlignment = Enum.TextXAlignment.Left })
label(header, "F2", { Size = UDim2.fromOffset(60, 26), Position = UDim2.fromOffset(if PHONE then 190 else 250, L.HEAD / 2 - 13), ZIndex = 7, TextColor3 = Color3.fromRGB(255, 240, 200), TextXAlignment = Enum.TextXAlignment.Left })

-- square red X (same as the Roles window)
local closeRoot = new("Frame", { Name = "CloseButton", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = if PHONE then UDim2.fromOffset(54, 52) else UDim2.fromOffset(71, 69), Position = UDim2.new(1, if PHONE then -40 else -52, 0, L.HEAD / 2), ZIndex = 30 }, win)
stroke(closeRoot, 4)
local closeFace = new("ImageLabel", { Image = TILE, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(34, 34), ImageTransparency = 0.6,
	BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 30 }, closeRoot)
new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 90, 80), Color3.fromRGB(215, 0, 4)) }, closeFace)
local closeInner = stroke(closeFace, 3, WHITE)
local closeInnerGrad = new("UIGradient", { Rotation = -90, Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 26, 30)), ColorSequenceKeypoint.new(0.5, WHITE), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 26, 30)),
}) }, closeInner)
label(closeRoot, "X", { Size = UDim2.fromScale(0.7, 0.7), Position = UDim2.fromScale(0.15, 0.15), ZIndex = 32 }):FindFirstChildOfClass("UIStroke").Thickness = 3.1
local closeHit = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 40 }, closeRoot)
hover(closeRoot, closeHit, 1.08)
RunService.RenderStepped:Connect(function(dt)
	if win.Visible then
		closeInnerGrad.Rotation = (closeInnerGrad.Rotation + dt * 120) % 360
	end
end)

if L.HEADING then
	label(win, "Pick a target, then click a button!", { Size = UDim2.fromOffset(W - 40, 30), Position = UDim2.fromOffset(20, 104), ZIndex = 6 }):FindFirstChildOfClass("UIStroke").Thickness = 3
end

---------------------------------------------------------------- left: TARGET list + AMOUNT / TEXT + status
local LX, LW = 24, L.LW
sectionTitle(win, "TARGET", LX, L.TY, 90)
local targetLabel = label(win, "", { Size = UDim2.fromOffset(LW - 96, 16), Position = UDim2.fromOffset(LX + 96, L.TY + 3), FontFace = BOLD, TextColor3 = YELLOW, TextXAlignment = Enum.TextXAlignment.Left })
local listBg = darkBox(win, { Size = UDim2.fromOffset(LW, L.LIST), Position = UDim2.fromOffset(LX, L.TY + 24) })
local list = new("ScrollingFrame", {
	Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1,
	ScrollBarThickness = 6, ScrollBarImageColor3 = YELLOW, AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(), BorderSizePixel = 0, ZIndex = 5,
}, listBg)
new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 10) }, list)

if not PHONE then
	sectionTitle(win, "AMOUNT", LX, L.AMT - 22)
	sectionTitle(win, "TEXT", LX, L.TXT - 22)
end
local amountBox = inputBox(win, if PHONE then "AMOUNT (Give / Set)" else "for Give / Set buttons", LX, L.AMT, LW)
local textBox = inputBox(win, if PHONE then "TEXT (username / reason)" else "username / ban reason", LX, L.TXT, LW)
local statusBg = darkBox(win, { Size = UDim2.fromOffset(LW, L.STATH), Position = UDim2.fromOffset(LX, L.STAT) })
local statusScroll = new("ScrollingFrame", {
	Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1,
	ScrollBarThickness = 6, ScrollBarImageColor3 = YELLOW, AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(), BorderSizePixel = 0, ZIndex = 5,
}, statusBg)
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 10) }, statusScroll)
-- staff list / admin log are many lines, so the status box scrolls
local status = new("TextLabel", {
	BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, FontFace = BOLD, TextSize = 15,
	TextColor3 = YELLOW, Text = "Ready.", ZIndex = 6,
}, statusScroll)
stroke(status, 1.5, BLACK, Enum.ApplyStrokeMode.Contextual)

-- targets ---------------------------------------------------------------------------
local selectedId = 0
local function targetList(): { { name: string, sub: string, id: number } }
	local out = { { name = "Me", sub = "@" .. player.Name, id = 0 } }
	for _, p in Players:GetPlayers() do
		if p ~= player then
			table.insert(out, { name = p.DisplayName, sub = "@" .. p.Name, id = p.UserId })
		end
	end
	table.insert(out, { name = "EVERYONE", sub = "every player in this server", id = -1 })
	return out
end
local function currentTarget(): { name: string, sub: string, id: number }
	for _, t in targetList() do
		if t.id == selectedId then
			return t
		end
	end
	selectedId = 0
	return targetList()[1]
end
local rowRefs: { [number]: { row: Frame, stroke: UIStroke } } = {}
local function paintRows()
	local t = currentTarget()
	targetLabel.Text = if t.id == -1 then "EVERYONE (careful!)" elseif t.id == 0 then "You" else (t.name .. " " .. t.sub)
	targetLabel.TextColor3 = if t.id == -1 then Color3.fromRGB(255, 120, 120) else YELLOW
	for id, r in rowRefs do
		local on = id == selectedId
		r.stroke.Color = if on then YELLOW else BLACK
		r.row.BackgroundColor3 = if on then Color3.fromRGB(78, 66, 30) else Color3.fromRGB(58, 59, 72)
	end
end
local function rebuildTargets()
	for _, c in list:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(rowRefs)
	for i, t in targetList() do
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Color3.fromRGB(58, 59, 72), BorderSizePixel = 0, LayoutOrder = i, ZIndex = 6 }, list)
		local st = stroke(row, 3)
		local thumb = new("ImageLabel", { Size = UDim2.fromOffset(36, 36), Position = UDim2.fromOffset(5, 5), BackgroundColor3 = Color3.fromRGB(32, 33, 42), BorderSizePixel = 0, ZIndex = 7 }, row)
		stroke(thumb, 2)
		if t.id == -1 then
			label(thumb, "ALL", { Size = UDim2.fromScale(0.8, 0.5), Position = UDim2.fromScale(0.1, 0.25), ZIndex = 8, TextColor3 = Color3.fromRGB(255, 120, 120) })
		else
			local uid = if t.id == 0 then player.UserId else t.id
			task.spawn(function()
				local ok, img = pcall(Players.GetUserThumbnailAsync, Players, uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
				if ok then
					thumb.Image = img
				end
			end)
		end
		label(row, t.name, { Size = UDim2.new(1, -58, 0, 20), Position = UDim2.fromOffset(50, 5), ZIndex = 7, TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = if t.id == -1 then Color3.fromRGB(255, 140, 140) else WHITE })
		label(row, t.sub, { Size = UDim2.new(1, -58, 0, 12), Position = UDim2.fromOffset(50, 28), ZIndex = 7, FontFace = BOLD, TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Color3.fromRGB(200, 200, 215) })
		local hit = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 9 }, row)
		hit.Activated:Connect(function()
			selectedId = t.id
			paintRows()
		end)
		rowRefs[t.id] = { row = row, stroke = st }
	end
	paintRows()
end
Players.PlayerAdded:Connect(rebuildTargets)
Players.PlayerRemoving:Connect(function()
	task.defer(rebuildTargets)
end)
rebuildTargets()

---------------------------------------------------------------- right: ACTIONS (all sections, scrolls)
local RX = LX + LW + 24
local RW = W - RX - 24
sectionTitle(win, "ACTIONS", RX, L.AY)
local actBg = darkBox(win, { Size = UDim2.fromOffset(RW, L.AH + 2), Position = UDim2.fromOffset(RX, L.AY + 22) })
local acts = new("ScrollingFrame", {
	Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1,
	ScrollBarThickness = 6, ScrollBarImageColor3 = YELLOW, AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(), BorderSizePixel = 0, ZIndex = 5,
}, actBg)
new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, acts)
new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 14) }, acts)

local order = 0
local function nextOrder(): number
	order += 1
	return order
end
local BTN_H = L.BTN
for _, section in SECTIONS do
	local title = label(acts, section[1], { Size = UDim2.new(1, 0, 0, 20), LayoutOrder = nextOrder(), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = YELLOW })
	title:FindFirstChildOfClass("UIStroke").Thickness = 2.5

	local count = #section[2]
	local maxRow = if PHONE then 4 else 3
	local perRow = if count <= maxRow then count elseif count == 4 then 2 else maxRow
	local rowsN = math.ceil(count / perRow)
	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, BTN_H * rowsN + 8 * (rowsN - 1) + 4), LayoutOrder = nextOrder() }, acts)
	new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(8, 8),
		CellSize = UDim2.new(1 / perRow, -math.ceil(8 * (perRow - 1) / perRow) - 1, 0, BTN_H), -- -1 so rounding never wraps
		SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, row)
	new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) }, row)
	for i, b in section[2] do
		local root, hit = studButton(row, b[4] or Color3.fromRGB(110, 110, 120), b[1], { Name = b[1], LayoutOrder = i })
		hit.Activated:Connect(function()
			local arg = b[3]
			if arg == "TEXT" then
				arg = textBox.Text
			elseif typeof(arg) == "table" then
				arg = table.clone(arg)
				arg.text = textBox.Text
			end
			if arg == "INPUT" then
				arg = tonumber((amountBox.Text:gsub("[,%$%s]", "")))
				if not arg then
					status.Text = "Type an amount in the AMOUNT box first"
					status.TextColor3 = Color3.fromRGB(255, 120, 120)
					return
				end
			end
			local ok, ran, msg = pcall(admin.InvokeServer, admin, b[2], arg, currentTarget().id)
			status.Text = if ok then tostring(msg or ran) else "Error"
			status.TextColor3 = if ok and ran ~= false then Color3.fromRGB(120, 255, 140) else Color3.fromRGB(255, 120, 120)
			statusScroll.CanvasPosition = Vector2.zero
		end)
		root.Parent = row
	end
end

---------------------------------------------------------------- open / close
local pop = new("UIScale", { Name = "Pop" }, win)
local function setOpen(open: boolean)
	if open == win.Visible then
		return
	end
	if open then
		doFit()
		win.Visible = true
		pop.Scale = 0.85
		tween(pop, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
	else
		win.Visible = false
	end
end
toggleHit.Activated:Connect(function()
	setOpen(not win.Visible)
end)
closeHit.Activated:Connect(function()
	setOpen(false)
end)
UIS.InputBegan:Connect(function(io, processed)
	if not processed and io.KeyCode == Enum.KeyCode.F2 then
		setOpen(not win.Visible)
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")

-- hide the ADMIN button while a full-screen window is open (on phones it sat on the lobby Shop's Garage tab);
-- F2 still works
local WINDOWS = { "CosmeticUI", "ClassUI", "PetGachaUI", "SettingsUI" }
task.spawn(function()
	local pg = player:WaitForChild("PlayerGui")
	while gui.Parent do
		local covered = false
		for _, n in WINDOWS do
			local g = pg:FindFirstChild(n)
			if g and g:IsA("ScreenGui") and g.Enabled then
				covered = true
				break
			end
		end
		toggle.Visible = not covered or win.Visible
		task.wait(0.25)
	end
end)
