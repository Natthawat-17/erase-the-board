-- GROUP REWARD on the client (made by Claude, 2026-12-01), LOBBY only. See ServerScriptService.LobbyGroupReward.
--   * the sign over the GROUP REWARD chest: "💎 100 + GROUP CAP", or "CLAIMED ✓" once this player owns the Group Cap
--   * the card: "join" -> JOIN GROUP (Roblox's own join prompt, GroupService:PromptJoinAsync) then claims again;
--     "claimed" -> REWARD CLAIMED! with the cap and the gems.
-- Same studded look as the Pet Shop gem offer card. Phones: the card is scaled to fit the screen height.

if not workspace:FindFirstChild("Lobby") then
	return
end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GroupService = game:GetService("GroupService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local remote = RS:WaitForChild("Remotes"):WaitForChild("GroupReward") :: RemoteEvent
local player = Players.LocalPlayer
local G = C.Group or { Id = 0, Gems = 100, Hat = "GroupCap" }

local hex = Color3.fromHex
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local STUD = C.PetIcons.Stud
local RAYS = C.PetIcons.Rays
local GEM = C.PetIcons.Diamond
local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
local PAL = {
	green = { hex("A8FF00"), hex("2BE000"), hex("129E00") },
	purple = { hex("CC00FF"), hex("8A00F0"), hex("5E00B0") },
	grey = { hex("B8C0CC"), hex("788292"), hex("4C5460") },
}
local BACK = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function new(cls: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(cls)
	if o:IsA("GuiObject") then
		o.BorderSizePixel = 0
	end
	for k, v in props do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end
local function round(o: Instance, r: number)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end
local function ink(o: Instance, t: number?, col: Color3?)
	return new("UIStroke", { Thickness = t or 4, Color = col or BLACK, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function grad(o: GuiObject, a: Color3, b: Color3)
	o.BackgroundColor3 = WHITE
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(a, b) }, o)
end
local function rect(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number?, z: number?, col: Color3?): Frame
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = z or 2, BackgroundColor3 = col or WHITE }, parent)
	if r then
		round(f, r)
	end
	return f
end
local function studs(parent: GuiObject, tile: number, tr: number, r: number?, z: number?)
	local s = new("ImageLabel", {
		Name = "Studs", BackgroundTransparency = 1, Image = STUD, ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(tile, tile), ImageTransparency = tr, Size = UDim2.fromScale(1, 1), ZIndex = z or parent.ZIndex,
	}, parent)
	if r then
		round(s, r)
	end
end
local function text(parent: Instance, name: string, str: string, cx: number, cy: number, size: number, z: number?, col: Color3?): TextLabel
	local l = new("TextLabel", {
		Name = name, BackgroundTransparency = 1, FontFace = FONT, Text = str, TextSize = size, TextColor3 = col or WHITE,
		ZIndex = z or 5, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(0, math.ceil(size * 1.3)), AutomaticSize = Enum.AutomaticSize.X,
	}, parent)
	new("UIStroke", { Thickness = if size <= 16 then 2.5 else 3.5, Color = BLACK, LineJoinMode = Enum.LineJoinMode.Bevel }, l)
	return l
end
local function art(parent: Instance, name: string, id: string, cx: number, cy: number, size: number, z: number?, tr: number?): ImageLabel
	return new("ImageLabel", {
		Name = name, BackgroundTransparency = 1, Image = id, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(size, size), ZIndex = z or 5, ImageTransparency = tr or 0,
	}, parent)
end
local function makeButton(parent: Instance, name: string, x: number, y: number, w: number, h: number, pal: { Color3 }, z: number): TextButton
	local b = new("TextButton", {
		Name = name, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = pal[3], ZIndex = z,
	}, parent)
	round(b, 12)
	ink(b, 4)
	local face = new("Frame", { Name = "Face", Size = UDim2.new(1, 0, 1, -5), ZIndex = z }, b)
	round(face, 11)
	grad(face, pal[1], pal[2])
	studs(face, 48, 0.58, 11, z)
	local sc = new("UIScale", { Scale = 1 }, b)
	b.MouseEnter:Connect(function()
		TweenService:Create(sc, BACK, { Scale = 1.06 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(sc, QUICK, { Scale = 1 }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		TweenService:Create(sc, QUICK, { Scale = 0.92 }):Play()
	end)
	b.MouseButton1Up:Connect(function()
		TweenService:Create(sc, BACK, { Scale = 1 }):Play()
	end)
	return b
end
local function onClick(b: TextButton, fn: () -> ())
	b.Activated:Connect(function()
		Sounds.play("Click")
		fn()
	end)
end

-- the card --------------------------------------------------------------------------------------------------------
local CW, CH = 440, 320
local gui = new("ScreenGui", {
	Name = "GroupReward", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 60,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
}, player:WaitForChild("PlayerGui"))
local dim = new("TextButton", {
	Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, ZIndex = 1,
}, gui)
local root = new("Frame", {
	Name = "Root", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53),
	Size = UDim2.fromOffset(CW, CH), ZIndex = 2,
}, gui)
local fit = new("UIScale", { Name = "Fit", Scale = 1 }, root)
local pop = new("UIScale", { Name = "Pop", Scale = 1 }, root)
local sh = rect(root, "CardShadow", -2, 10, CW + 4, CH, 16, 2, BLACK)
sh.BackgroundTransparency = 0.55
local card = rect(root, "Card", 0, 0, CW, CH, 14, 3, WHITE)
ink(card, 4)
studs(card, 48, 0.8, 12, 3)
local ribbon = rect(root, "Ribbon", 50, -24, CW - 100, 50, 14, 5)
grad(ribbon, PAL.purple[1], PAL.purple[2])
ink(ribbon, 4)
studs(ribbon, 48, 0.62, 13, 5)
local title = text(ribbon, "Title", "GROUP REWARD", (CW - 100) / 2, 25, 26, 7)
local line = text(root, "Line", "", CW / 2, 50, 18, 7, hex("8A00F0"))

-- left: the cap (3D) on rays
local rays = art(root, "Rays", RAYS, 120, 150, 210, 4, 0.35)
rays.ImageColor3 = hex("C98CFF")
local vp = new("ViewportFrame", {
	Name = "Cap", BackgroundTransparency = 1, Position = UDim2.fromOffset(45, 80), Size = UDim2.fromOffset(150, 140), ZIndex = 6,
	Ambient = Color3.fromRGB(212, 218, 226), LightColor = Color3.fromRGB(255, 252, 246), LightDirection = Vector3.new(-0.35, -0.65, 0.85),
}, root)
local capModel: Model? = nil
task.spawn(function()
	local folder = RS:WaitForChild("Cosmetics", 20)
	local item = C.CosmeticById[G.Hat]
	local src = folder and item and folder:WaitForChild(item.model, 20)
	if not src then
		return
	end
	local m = src:Clone()
	m:PivotTo(CFrame.new())
	m.Parent = vp
	local cf, size = m:GetBoundingBox()
	local cam = new("Camera", { FieldOfView = 32 }, vp)
	vp.CurrentCamera = cam
	local d = (size.Magnitude / (2 * math.tan(math.rad(16)))) * 1.0
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0.45, 0.35, -1).Unit * d, cf.Position)
	capModel = m
end)

-- right: the two rewards
art(root, "Gem", GEM, 268, 112, 46, 7)
text(root, "Gems", "+" .. G.Gems, 338, 112, 34, 7, hex("2FD0FF"))
text(root, "Plus", "+", 310, 150, 22, 7, WHITE)
text(root, "Hat", "GROUP CAP", 310, 186, 26, 7, hex("FFE600"))
text(root, "HatSub", "members-only hat", 310, 212, 14, 7, hex("5A5A6A")):FindFirstChildOfClass("UIStroke"):Destroy()

local mainB = makeButton(root, "Main", 40, 240, 230, 62, PAL.green, 8)
local mainT = text(mainB, "Label", "JOIN GROUP", 115, 28, 26, 10)
local laterB = makeButton(root, "Later", 286, 246, 114, 52, PAL.grey, 8)
local laterT = text(laterB, "Label", "Later", 57, 23, 18, 10)

local mode = "join"
local function fitScreen()
	local cam = workspace.CurrentCamera
	local vpS = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local top = GuiService:GetGuiInset().Y
	fit.Scale = math.clamp(math.min((vpS.Y - top - 40) / (CH + 40), (vpS.X - 24) / CW), 0.45, 1.25)
end
local function close()
	gui.Enabled = false
end
local function open(m: string)
	mode = m
	if m == "join" then
		title.Text = "GROUP REWARD"
		line.Text = "Join the group to claim your reward!"
		mainT.Text = "JOIN GROUP"
		laterB.Visible = true
		mainB.Position = UDim2.fromOffset(40 + 115, 240 + 31)
	else
		title.Text = "REWARD CLAIMED!"
		line.Text = "Thanks for joining! The cap is in your GARAGE"
		mainT.Text = "AWESOME!"
		laterB.Visible = false
		mainB.Position = UDim2.fromOffset(CW / 2, 240 + 31)
	end
	fitScreen()
	gui.Enabled = true
	pop.Scale = 0.6
	TweenService:Create(pop, BACK, { Scale = 1 }):Play()
end

local joining = false
onClick(mainB, function()
	if mode ~= "join" then
		close()
		return
	end
	if joining then
		return
	end
	joining = true
	mainT.Text = "..."
	local ok, status = pcall(function()
		return GroupService:PromptJoinAsync(G.Id)
	end)
	joining = false
	mainT.Text = "JOIN GROUP"
	if ok and (status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember) then
		close()
		remote:FireServer("Claim")
	elseif ok and status == Enum.GroupMembershipStatus.JoinRequestPending then
		line.Text = "Join request sent! Claim when it is accepted"
	end
end)
onClick(laterB, close)
dim.Activated:Connect(close)

remote.OnClientEvent:Connect(function(m: string)
	if m == "join" or m == "claimed" then
		open(m)
	end
end)

RunService.RenderStepped:Connect(function(dt)
	if gui.Enabled then
		rays.Rotation = (rays.Rotation + dt * 25) % 360
		if capModel then
			capModel:PivotTo(CFrame.Angles(0, (os.clock() * 0.8) % (math.pi * 2), 0))
		end
	end
end)

-- the sign over the chest ----------------------------------------------------------------------------------------
task.spawn(function()
	local chest = workspace.Lobby:WaitForChild("GroupChest", 30)
	if not chest then
		return
	end
	local body = chest:WaitForChild("Hit", 30) -- the chest's parts may stream in after the model
	if not body then
		return
	end
	local bb = new("BillboardGui", {
		Name = "GroupSign", Adornee = body, Size = UDim2.fromOffset(260, 90), StudsOffsetWorldSpace = Vector3.new(0, 10.5, 0), -- above the floating cap (open chest)
		AlwaysOnTop = false, MaxDistance = 90, LightInfluence = 0, ResetOnSpawn = false,
	}, player.PlayerGui)
	local t1 = text(bb, "Top", "GROUP REWARD", 130, 26, 30, 2, hex("FFE600"))
	local t2 = text(bb, "Sub", "", 130, 66, 22, 2, WHITE)
	local function refresh()
		if C.ownsCos(player, G.Hat) then
			t1.TextColor3 = hex("8CFF00")
			t1.Text = "CLAIMED ✓"
			t2.Text = "thanks for joining!"
		else
			t1.TextColor3 = hex("FFE600")
			t1.Text = "GROUP REWARD"
			t2.Text = "💎 " .. G.Gems .. " + GROUP CAP"
		end
	end
	refresh()
	player.AttributeChanged:Connect(refresh)
	-- bob the sign a little
	while bb.Parent do
		bb.StudsOffsetWorldSpace = Vector3.new(0, 10.5 + math.sin(os.clock() * 2) * 0.25, 0)
		task.wait(1 / 30)
	end
end)

-- OPEN CHEST LOOT (2026-12-01, Claude): the Group Cap floats over the open chest, spinning and bobbing, with a
-- floating "+100" gem badge beside it (what the chest gives). Purely local animation.
task.spawn(function()
	local chest = workspace:WaitForChild("Lobby"):WaitForChild("GroupChest", 30)
	local cap = chest and chest:WaitForChild("FloatCap", 30) :: Model?
	if not cap then
		return
	end
	local home = cap:GetAttribute("Home") or cap:GetPivot()
	local anchor = Instance.new("Part")
	anchor.Name = "GemBadgeAnchor"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Parent = chest
	local bb = Instance.new("BillboardGui")
	bb.Name = "GemBadge"
	bb.Size = UDim2.fromScale(2.2, 1.1)
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Adornee = anchor
	bb.Parent = anchor
	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.Image = GEM
	icon.Size = UDim2.fromScale(0.5, 1)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = bb
	local txt = Instance.new("TextLabel")
	txt.BackgroundTransparency = 1
	txt.Position = UDim2.fromScale(0.48, 0)
	txt.Size = UDim2.fromScale(0.52, 1)
	txt.Text = "+" .. tostring(G.Gems or 100)
	txt.TextScaled = true
	txt.FontFace = FONT
	txt.TextColor3 = hex("7fe3ff")
	txt.TextXAlignment = Enum.TextXAlignment.Left
	local st = Instance.new("UIStroke"); st.Color = hex("0b2a4a"); st.Thickness = 2.5; st.Parent = txt
	txt.Parent = bb
	RunService.RenderStepped:Connect(function()
		if not cap.Parent then
			return
		end
		local t = os.clock()
		cap:PivotTo(home * CFrame.new(0, math.sin(t * 2) * 0.35, 0) * CFrame.Angles(0, t * 1.4, 0))
		anchor.CFrame = home * CFrame.new(math.cos(t * 1.4) * 2.4, 0.6 + math.sin(t * 2 + 1.5) * 0.35, math.sin(t * 1.4) * 2.4)
	end)
end)
