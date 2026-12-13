-- FASTEST CLEANERS wall board (every world, Claude 2026-12-05; look from the user's picture: orange studded frame on a
-- wall, coloured header with icon + title + subtitle, 10 rounded rows: gold / silver / bronze then blue, headshot,
-- name, time on the right, "Updates every 2 minutes"). Draws on Workspace.FastestBoard.Screen (Front face).
-- Data: ReplicatedStorage.FastestCleaners (JSON from FastestServer), value = tenths of a second.
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local data = game.ReplicatedStorage:WaitForChild("FastestCleaners")

local board
repeat
	board = workspace:FindFirstChild("FastestBoard")
	if not board then task.wait(0.5) end
until board
local screen = board:WaitForChild("Screen")

local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local HEAVY = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Bold)
local PX = 50 -- pixels per stud
local W, H = math.floor(screen.Size.X * PX), math.floor(screen.Size.Y * PX)
local ROWS = 10
local ROW_PAL = {
	{ hex("FFE36B"), hex("FFB81A") }, -- 1 gold
	{ hex("F4F7FB"), hex("C4CEDB") }, -- 2 silver
	{ hex("FFC07A"), hex("F07F2A") }, -- 3 bronze
}
local ROW_BLUE = { hex("5C8DFF"), hex("2F5FD8") }

local function new(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) return o end
local function stroke(o, t, col) return new("UIStroke", { Thickness = t, Color = col or BLACK, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o) end
local function grad(o, a, b, rot) new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90 }, o) end
local function label(parent, props, st)
	local l = new("TextLabel", { BackgroundTransparency = 1, FontFace = HEAVY, TextColor3 = WHITE, TextScaled = true }, parent)
	for k, v in props do l[k] = v end
	new("UIStroke", { Thickness = st or 3, Color = BLACK, LineJoinMode = Enum.LineJoinMode.Round }, l)
	return l
end

local gui = new("SurfaceGui", {
	Name = "FastestBoard", Adornee = screen, Face = Enum.NormalId.Front,
	SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = PX,
	LightInfluence = 0, Brightness = 1.15, MaxDistance = 260, ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, nil)

local bg = corner(new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = hex("151A33") }, gui), 26)
-- header
local HEAD = math.floor(H * 0.17)
local head = corner(new("Frame", { Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 0, HEAD), BackgroundColor3 = WHITE }, bg), 20)
grad(head, hex("FFE14A"), hex("FF9A1A"))
stroke(head, 5)
label(head, { Text = "⏱", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(HEAD - 24, HEAD - 24) }, 4)
label(head, { Text = "FASTEST CLEANERS", Position = UDim2.new(0, HEAD, 0.1, 0), Size = UDim2.new(1, -HEAD - 16, 0.5, 0), TextXAlignment = Enum.TextXAlignment.Left }, 5)
label(head, { Text = "Fastest full-board clean", Position = UDim2.new(0, HEAD + 2, 0.6, 0), Size = UDim2.new(1, -HEAD - 16, 0.28, 0), TextXAlignment = Enum.TextXAlignment.Left }, 3)

-- rows
local top = HEAD + 30
local foot = 56
local gap = 10
local rowH = math.floor((H - top - foot - gap * (ROWS - 1)) / ROWS)
local rows = {}
for i = 1, ROWS do
	local pal = ROW_PAL[i] or ROW_BLUE
	local r = corner(new("Frame", { Name = "Row" .. i, Position = UDim2.fromOffset(18, top + (i - 1) * (rowH + gap)), Size = UDim2.new(1, -36, 0, rowH), BackgroundColor3 = WHITE }, bg), 16)
	grad(r, pal[1], pal[2])
	stroke(r, 4)
	local dark = i <= 3
	local rank = label(r, { Text = tostring(i), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(50, rowH - 16) }, 3)
	local av = corner(new("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 66, 0.5, 0), Size = UDim2.fromOffset(rowH - 12, rowH - 12), BackgroundColor3 = hex("2A2F4A"), Image = "" }, r), 100)
	stroke(av, 3)
	local name = label(r, { Text = "---", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 66 + rowH, 0.5, 0), Size = UDim2.new(0.56, -(66 + rowH), 0, math.floor(rowH * 0.6)), TextXAlignment = Enum.TextXAlignment.Left }, 3)
	local val = label(r, { Text = "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0.36, 0, 0, math.floor(rowH * 0.62)), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = hex("7CFF4F") }, 3)
	if dark then rank.TextColor3 = WHITE end
	rows[i] = { av = av, name = name, val = val }
end
label(bg, { Text = "Updates every 2 minutes", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(0.7, 0, 0, 30) }, 2)

local function format(tenths) -- 1234 -> "2:03.4"
	tenths = math.floor(tenths)
	local s = tenths / 10
	return string.format("%d:%04.1f", s // 60, s % 60)
end

local function draw()
	local ok, l = pcall(HttpService.JSONDecode, HttpService, data.Value)
	if not ok or type(l) ~= "table" then l = {} end
	for i, r in rows do
		local e = l[i]
		r.name.Text = if e then e.name else "---"
		r.val.Text = if e then format(e.value) else ""
		r.av.Image = if e then ("rbxthumb://type=AvatarHeadShot&id=" .. e.userId .. "&w=150&h=150") else ""
	end
end

gui.Parent = player:WaitForChild("PlayerGui")
data.Changed:Connect(draw)
draw()
