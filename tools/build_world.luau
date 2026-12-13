-- Edit-mode builder for ERASE THE BOARD (run through Studio MCP; safe to run again).
-- Rebuilds Workspace.Map from the imported Blender models in ServerStorage.ETBAssets,
-- plus Remotes, the Eraser tool and decorations.
--
-- Imported models keep their Blender layout: pivot = Blender origin (bottom centre),
-- Blender (x, y, z) = model-local (-x, z, y), so the Blender front (-Y) is model -Z.
-- B(cf, x, y, z) converts a Blender point of a placed model to a world position.
-- Mesh collisions are approximate hulls, so big meshes get CanCollide = false and
-- simple invisible "Collider" parts instead.
local CH = game:GetService("ChangeHistoryService")
local rec = CH:TryBeginRecording("ETB build world")
local RS = game.ReplicatedStorage
local ASSETS = game.ServerStorage:WaitForChild("ETBAssets")
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

local function part(props)
	local p = Instance.new(props.Class or "Part")
	props.Class = nil
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "Parent" then
			p[k] = v
		end
	end
	p.Parent = props.Parent
	return p
end

local function B(cf: CFrame, x: number, y: number, z: number): Vector3
	return cf:PointToWorldSpace(Vector3.new(-x, z, y))
end

-- invisible collider, size given in WORLD axes
local function collider(parent, name, size: Vector3, pos: Vector3)
	return part({ Name = name or "Collider", Parent = parent, Size = size, Position = pos, Transparency = 1, CanQuery = false })
end

local function place(name: string, cf: CFrame, parent: Instance, collide: boolean?): Model
	local m = ASSETS:FindFirstChild(name):Clone()
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = collide ~= false
		end
	end
	m:PivotTo(cf)
	m.Parent = parent
	return m
end

local function billboard(parent, name, title, sub, offset, color)
	local bb = Instance.new("BillboardGui")
	bb.Name = name
	bb.Size = UDim2.fromScale(16, 6)
	bb.StudsOffset = offset
	bb.MaxDistance = 250
	bb.Parent = parent
	local head = Instance.new("TextLabel")
	head.Name = "TitleLabel" head.Size = UDim2.fromScale(1, if sub then 0.5 else 1) head.BackgroundTransparency = 1
	head.Text = title head.TextScaled = true head.TextColor3 = color head.FontFace = FONT
	local hs = Instance.new("UIStroke") hs.Thickness = 3 hs.Parent = head
	head.Parent = bb
	if sub then
		local info = Instance.new("TextLabel")
		info.Name = "InfoLabel" info.Position = UDim2.fromScale(0, 0.5) info.Size = UDim2.fromScale(1, 0.5) info.BackgroundTransparency = 1
		info.Text = sub info.TextScaled = true info.TextColor3 = Color3.new(1, 1, 1)
		info.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
		local is = Instance.new("UIStroke") is.Thickness = 2 is.Parent = info
		info.Parent = bb
	end
	return bb
end

local function prompt(parent, name, action, object, key)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = name
	pp.ActionText = action
	pp.ObjectText = object
	pp.KeyboardKeyCode = key
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 9
	pp.RequiresLineOfSight = false
	pp.Parent = parent
	return pp
end

-- models imported after the first build are still sitting in Workspace: move them into ETBAssets
for _, m in workspace:GetChildren() do
	if m:IsA("Model") and m.Name ~= "Map" and not game.Players:GetPlayerFromCharacter(m) then
		local dup = ASSETS:FindFirstChild(m.Name)
		if dup then dup:Destroy() end
		for _, p in m:GetDescendants() do if p:IsA("BasePart") then p.Anchored = true end end
		m.Parent = ASSETS
	end
end

local FACE_PLAYERS = CFrame.Angles(0, math.pi, 0) -- turns a model's front from -Z to +Z

local old = workspace:FindFirstChild("Map")
if old then old:Destroy() end
local map = Instance.new("Folder")
map.Name = "Map"
map.Parent = workspace

-- Ground -----------------------------------------------------------------------
local base = workspace:FindFirstChild("Baseplate")
if base then
	base.Color = Color3.fromRGB(110, 175, 85)
	base.Material = Enum.Material.Grass
	local tex = base:FindFirstChildOfClass("Texture")
	if tex then tex:Destroy() end
end
local spawn = workspace:FindFirstChild("SpawnLocation")
if spawn then
	spawn.CFrame = CFrame.lookAt(Vector3.new(0, 0.5, 10), Vector3.new(0, 0.5, -30))
	spawn.Color = Color3.fromRGB(255, 200, 60)
	spawn.Material = Enum.Material.SmoothPlastic
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then decal:Destroy() end
end

-- Whiteboard (front of the writing surface at z = BOARD_Z, facing +Z) -------------
local BOARD_Z = -30
local boardModel = Instance.new("Model")
boardModel.Name = "Board"
boardModel.Parent = map
local wbCF = CFrame.new(0, 0, BOARD_Z - 0.6) * FACE_PLAYERS
local wb = place("Whiteboard", wbCF, boardModel, false)
wb:FindFirstChild("Whiteboard_Surface"):Destroy()
local center = B(wbCF, 0, -0.3, 26)
part({
	Name = "Surface", Parent = boardModel,
	Size = Vector3.new(96, 40, 0.6),
	CFrame = CFrame.lookAt(center, center + Vector3.new(0, 0, 1)),
	Color = Color3.fromRGB(250, 251, 253), Material = Enum.Material.SmoothPlastic,
})
for _, x in { -50, 50 } do
	collider(boardModel, "PostCollider", Vector3.new(4, 50, 4), B(wbCF, x, 0, 25))
	collider(boardModel, "FootCollider", Vector3.new(7, 2.4, 14), B(wbCF, x, 0, 1.2))
end
collider(boardModel, "BackCollider", Vector3.new(98, 42, 1), B(wbCF, 0, 0.5, 26))
collider(boardModel, "BeamCollider", Vector3.new(110, 4, 4.4), B(wbCF, 0, 0, 48))
collider(boardModel, "LedgeCollider", Vector3.new(70, 0.8, 3.2), B(wbCF, 0, -3.2, 6.4))
collider(boardModel, "BottomCollider", Vector3.new(104, 3, 3.6), B(wbCF, 0, 0, 4.5))

-- Ink Recycler + SELL pad (CompactorServer uses Pad / BeltStart / BeltEnd / BinDrop) ----
local comp = Instance.new("Model")
comp.Name = "Compactor"
comp.Parent = map
local XM, ZM = -100, -14
local mcf = CFrame.new(XM, 0, ZM) * FACE_PLAYERS
local machine = place("InkMachine", mcf, comp)
local beltPart = function(name, x, z)
	return part({ Name = name, Parent = comp, Size = Vector3.new(1, 1, 1), Position = B(mcf, x, 0, z), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
end
beltPart("BeltStart", 9, 4.1)
beltPart("BeltEnd", 23, 4.1)
beltPart("BinDrop", 27, 1.8)
billboard(machine.Machine_Body, "Sign", "INK RECYCLER", "WAITING: 0 ink", Vector3.new(0, 11, 0), Color3.fromRGB(80, 230, 220))

local ZPAD = ZM + 10.5
local padCF = CFrame.new(XM, 0, ZPAD) * FACE_PLAYERS
local sellPad = place("SellPad", padCF, comp, false)
for _, p in sellPad:GetDescendants() do
	if p:IsA("BasePart") and p.Name == "SellPad_Glow" then p.Material = Enum.Material.Neon end
end
part({ Name = "Pad", Parent = comp, Size = Vector3.new(8, 0.95, 8), Position = Vector3.new(XM, 0.475, ZPAD), Transparency = 1 })
collider(comp, "PanelCollider", Vector3.new(5.9, 2.5, 0.9), B(padCF, 0, 3.6, 2.05))

-- Shop kiosk (2 levels). Walk up to the counter and press E to open the Upgrades panel. ---
local shop = Instance.new("Model")
shop.Name = "Shop"
shop.Parent = map
local scf = CFrame.new(85, 0, -10) * FACE_PLAYERS
local kiosk = place("ShopKiosk", scf, shop, false)
collider(shop, "FloorCollider", Vector3.new(29, 0.6, 17), B(scf, 0, 0, 0.3))
collider(shop, "DeckCollider", Vector3.new(29.4, 0.8, 17.4), B(scf, 0, 0, 10.4))
collider(shop, "BackWall", Vector3.new(26.8, 9.6, 0.6), B(scf, 0, 7.6, 5.4))
collider(shop, "SideWall", Vector3.new(0.6, 9.6, 14.8), B(scf, -13.6, 0, 5.4))
collider(shop, "SideWall", Vector3.new(0.6, 9.6, 14.8), B(scf, 13.6, 0, 5.4))
collider(shop, "WarehouseCollider", Vector3.new(20, 9, 3), B(scf, 0, 9.2, 4.5))
local counter = collider(shop, "Counter", Vector3.new(23.6, 4.9, 3), B(scf, -1.5, -6.6, 2.45))
for i = 1, 9 do
	local h = 1.08 * i
	collider(shop, "Step", Vector3.new(4.3, h, 1.34), B(scf, 16.55, -8 + 1.3333 * (i - 0.5), h / 2))
end
collider(shop, "Landing", Vector3.new(4.9, 0.8, 4.7), B(scf, 16.55, 6.25, 10.4))
local ca = Instance.new("Attachment")
ca.Name = "PromptAnchor"
ca.Position = Vector3.new(0, 3, 0)
ca.Parent = counter
prompt(ca, "ShopPrompt", "Open Shop", "Upgrades", Enum.KeyCode.E).MaxActivationDistance = 12
billboard(kiosk.Shop_Kiosk, "Sign", "UPGRADE SHOP", nil, Vector3.new(0, 15, 0), Color3.fromRGB(255, 210, 60)).Size = UDim2.fromScale(18, 3)

-- Zones 2 and 3 (behind a fence at the back of the hub, one gate each) ------------------
-- Map.Zone2 / Map.Zone3 each hold: Board (Surface + colliders), Gate (+ Barrier, SignBoard,
-- GatePrompt), a SELL Pad. GateClient opens the gate per player; BoardServer checks the unlock.
local FENCE_Z = 60
local WALL = Color3.fromRGB(236, 238, 242)
local CAP = Color3.fromRGB(40, 170, 160)
local function wall(parent, a: Vector3, b: Vector3, h: number)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	local cf = CFrame.lookAt(mid, b) * CFrame.Angles(0, math.pi / 2, 0)
	part({ Name = "Fence", Parent = parent, Size = Vector3.new(len, h, 1.2), CFrame = cf + Vector3.new(0, h / 2, 0), Color = WALL, Material = Enum.Material.SmoothPlastic })
	part({ Name = "FenceCap", Parent = parent, Size = Vector3.new(len + 0.4, 0.6, 1.8), CFrame = cf + Vector3.new(0, h + 0.3, 0), Color = CAP, Material = Enum.Material.SmoothPlastic })
end

-- board model (front = model -Z, faces the gate); W x H = writing surface in studs
local function zoneBoard(parent, asset: string, W: number, H: number, cf: CFrame, title: string)
	local m = Instance.new("Model")
	m.Name = "Board"
	m.Parent = parent
	local wbm = place(asset, cf, m, false)
	wbm:FindFirstChild(asset .. "_Surface"):Destroy()
	local mid = 6 + H / 2
	local center = B(cf, 0, -0.3, mid)
	local front = B(cf, 0, -1.3, mid) - center
	part({
		Name = "Surface", Parent = m, Size = Vector3.new(W, H, 0.6),
		CFrame = CFrame.lookAt(center, center + front),
		Color = Color3.fromRGB(250, 251, 253), Material = Enum.Material.SmoothPlastic,
	})
	for _, x in { -(W / 2 + 2), W / 2 + 2 } do
		collider(m, "PostCollider", Vector3.new(4, H + 10, 4), B(cf, x, 0, (H + 10) / 2))
		collider(m, "FootCollider", Vector3.new(7, 2.4, 14), B(cf, x, 0, 1.2))
	end
	collider(m, "BackCollider", Vector3.new(W + 2, H + 2, 1), B(cf, 0, 0.5, mid))
	collider(m, "BeamCollider", Vector3.new(W + 14, 4, 4.4), B(cf, 0, 0, H + 8))
	collider(m, "LedgeCollider", Vector3.new(W * 0.73, 0.8, 3.2), B(cf, 0, -3.2, 6.4))
	collider(m, "BottomCollider", Vector3.new(W + 8, 3, 3.6), B(cf, 0, 0, 4.5))
	local frame = wbm:FindFirstChild(asset .. "_Frame")
	billboard(frame, "Sign", title, nil, Vector3.new(0, H / 2 + 14, 0), Color3.fromRGB(255, 210, 60)).Size = UDim2.fromScale(30, 5)
	return m
end

local function zoneGate(parent, x: number, label: string)
	local gcf = CFrame.new(x, 0, FENCE_Z) -- front (model -Z) faces the hub
	local g = place("ZoneGate", gcf, parent, false)
	g.Name = "Gate"
	for _, d in g:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "ZoneGate_SignText" then d.Transparency = 1 end -- replaced by SignBoard text
			if d.Name == "ZoneGate_Glow" then d.Material = Enum.Material.Neon end
			if d.Name:match("_Glass$") then d.Transparency = 0.35 end
		end
	end
	for _, sx in { -10.5, 10.5 } do
		collider(g, "PostCollider", Vector3.new(4.4, 16.4, 4.4), B(gcf, sx, 0, 8.2))
	end
	collider(g, "HeaderCollider", Vector3.new(25.6, 3.2, 3.6), B(gcf, 0, 0, 17.2))
	local barrier = part({ Name = "Barrier", Parent = g, Size = Vector3.new(17.4, 15.6, 1.2), Position = B(gcf, 0, 0, 7.8), Transparency = 1, CanQuery = false })
	local att = Instance.new("Attachment")
	att.Name = "PromptAnchor"
	att.Position = Vector3.new(0, -4, -1)
	att.Parent = barrier
	local pp = prompt(att, "GatePrompt", "Unlock", label, Enum.KeyCode.E)
	pp.MaxActivationDistance = 14
	pp.HoldDuration = 0.4
	-- sign text over the hexagon plate (GateClient fills in price / OPEN)
	local sp = B(gcf, 0, -2.5, 20.2)
	local signPart = part({ Name = "SignBoard", Parent = g, Size = Vector3.new(10.4, 3.0, 0.1), CFrame = CFrame.lookAt(sp, sp + Vector3.new(0, 0, -1)), Transparency = 1, CanCollide = false, CanQuery = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.Parent = signPart
	for i, info in { { "Title", label, 0, 0.58, Color3.new(1, 1, 1) }, { "Info", "", 0.58, 0.42, Color3.fromRGB(255, 220, 60) } } do
		local t = Instance.new("TextLabel")
		t.Name = info[1]
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(0, info[3])
		t.Size = UDim2.fromScale(1, info[4])
		t.Text = info[2]
		t.TextScaled = true
		t.FontFace = FONT
		t.TextColor3 = info[5]
		local st = Instance.new("UIStroke") st.Thickness = 3 st.Parent = t
		t.Parent = sg
	end
	return g
end

local function zonePad(parent, x: number, z: number)
	local pcf = CFrame.new(x, 0, z) * FACE_PLAYERS
	local m = place("SellPad", pcf, parent, false)
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "SellPad_Glow" then p.Material = Enum.Material.Neon end
	end
	part({ Name = "Pad", Parent = parent, Size = Vector3.new(8, 0.95, 8), Position = Vector3.new(x, 0.475, z), Transparency = 1 })
	collider(parent, "PanelCollider", Vector3.new(5.9, 2.5, 0.9), B(pcf, 0, 3.6, 2.05))
	billboard(m:FindFirstChildWhichIsA("BasePart"), "Sign", "SELL", nil, Vector3.new(0, 7, 0), Color3.fromRGB(120, 255, 90)).Size = UDim2.fromScale(8, 3)
end

local fence = Instance.new("Folder")
fence.Name = "Fence"
fence.Parent = map
local FX, BACK_Z = 210, 185
wall(fence, Vector3.new(-FX, 0, FENCE_Z), Vector3.new(-97.6, 0, FENCE_Z), 5)
wall(fence, Vector3.new(-72.4, 0, FENCE_Z), Vector3.new(82.4, 0, FENCE_Z), 5)
wall(fence, Vector3.new(107.6, 0, FENCE_Z), Vector3.new(FX, 0, FENCE_Z), 5)
wall(fence, Vector3.new(-FX, 0, FENCE_Z), Vector3.new(-FX, 0, BACK_Z), 5)
wall(fence, Vector3.new(FX, 0, FENCE_Z), Vector3.new(FX, 0, BACK_Z), 5)
wall(fence, Vector3.new(-FX, 0, BACK_Z), Vector3.new(FX, 0, BACK_Z), 5)
wall(fence, Vector3.new(5, 0, FENCE_Z), Vector3.new(5, 0, BACK_Z), 5) -- between zone 2 and zone 3

local zone2 = Instance.new("Model")
zone2.Name = "Zone2"
zone2.Parent = map
zoneBoard(zone2, "Whiteboard2", 128, 52, CFrame.new(-95, 0, 150), "ZONE 2  •  INK x3")
zoneGate(zone2, -85, "ZONE 2")
zonePad(zone2, -50, 78)

local zone3 = Instance.new("Model")
zone3.Name = "Zone3"
zone3.Parent = map
zoneBoard(zone3, "Whiteboard3", 160, 64, CFrame.new(100, 0, 162), "ZONE 3  •  INK x10")
zoneGate(zone3, 95, "ZONE 3")
zonePad(zone3, 60, 78)

-- Crew area: drone garage + charging pad (DroneServer docks drones on Map.Crew.Dock) ------------
-- Both face +X (toward the hub). The garage is hollow: its walls/roof get invisible colliders.
local crewArea = Instance.new("Model")
crewArea.Name = "Crew"
crewArea.Parent = map
local FACE_EAST = CFrame.Angles(0, -math.pi / 2, 0) -- model front (-Z) -> +X
-- collider from Blender size/position of a placed model (rotates with it)
local function localCollider(parent, name, cf: CFrame, size: Vector3, pos: Vector3)
	return part({
		Name = name, Parent = parent, Size = Vector3.new(size.X, size.Z, size.Y),
		CFrame = CFrame.new(B(cf, pos.X, pos.Y, pos.Z)) * cf.Rotation, Transparency = 1, CanQuery = false,
	})
end
local gcf = CFrame.new(-162, 0, 30) * FACE_EAST
local garage = place("CrewGarage", gcf, crewArea, false)
for _, d in garage:GetDescendants() do
	if d:IsA("BasePart") then
		if d.Name == "Garage_Glow" then d.Material = Enum.Material.Neon end
		if d.Name == "Garage_Glass" then d.Transparency = 0.3 end
	end
end
local GW, GD, GH = 24, 18, 9
localCollider(crewArea, "FloorCollider", gcf, Vector3.new(GW, GD, 0.4), Vector3.new(0, 0, 0.2))
localCollider(crewArea, "WallCollider", gcf, Vector3.new(GW, 1, GH), Vector3.new(0, GD / 2 - 0.5, GH / 2))
for _, sx in { -1, 1 } do
	localCollider(crewArea, "WallCollider", gcf, Vector3.new(1, GD, GH), Vector3.new(sx * (GW / 2 - 0.5), 0, GH / 2))
	localCollider(crewArea, "WallCollider", gcf, Vector3.new(5, 1, GH), Vector3.new(sx * 9.5, -GD / 2 + 0.5, GH / 2))
end
localCollider(crewArea, "HeaderCollider", gcf, Vector3.new(14, 1, 1.6), Vector3.new(0, -8.5, GH - 0.8))
localCollider(crewArea, "RoofCollider", gcf, Vector3.new(26, 20, 1.4), Vector3.new(0, 0, GH + 0.7))
billboard(garage:FindFirstChild("Garage"), "Sign", "DRONE BAY", nil, Vector3.new(0, 11, 0), Color3.fromRGB(120, 230, 255)).Size = UDim2.fromScale(16, 3)

local pcf = CFrame.new(-140, 0, 30) * FACE_EAST
local pad = place("ChargePad", pcf, crewArea, false)
for _, d in pad:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "ChargePad_Glow" then d.Material = Enum.Material.Neon end
end
localCollider(crewArea, "PadCollider", pcf, Vector3.new(10, 8, 1.2), Vector3.new(0, 0, 0.6))
localCollider(crewArea, "ScreenCollider", pcf, Vector3.new(6.4, 2.4, 5.2), Vector3.new(0, 2.7, 2.6))
-- docking point: centre of the two sockets, on the pad surface (its X axis runs across the sockets)
local dockPos = B(pcf, 0, -0.9, 1.45)
part({ Name = "Dock", Parent = crewArea, Size = Vector3.new(1, 0.2, 1), CFrame = CFrame.new(dockPos) * pcf.Rotation * CFrame.Angles(0, math.pi, 0), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })

-- Conveyor carriage with a few ink blocks (decoration) -------------------------------
local deco = Instance.new("Folder")
deco.Name = "Decor"
deco.Parent = map
local ccf = CFrame.new(45, 0, 14) * CFrame.Angles(0, math.pi / 2, 0)
place("ConveyorCarriage", ccf, deco)
for _, x in { -6, 0, 6 } do
	place("InkBlock", CFrame.new(B(ccf, x, 0, 5.8)) * CFrame.Angles(0, math.rad(x * 7), 0), deco)
end

-- Decorations from "Studded High Quality Asset Pack" --------------------------
local ok, pack = pcall(function() return game:GetObjects("rbxasset://etb/studded.rbxm")[1] end)
local placed = {}
if ok and pack then
	local byName = {}
	for _, m in pack:GetChildren() do
		byName[m.Name] = byName[m.Name] or {}
		table.insert(byName[m.Name], m)
	end
	local function decor(name, idx, x, z, rot, scale)
		local list = byName[name]
		local src = list and list[((idx - 1) % #list) + 1]
		if not src then return end
		local m = src:Clone()
		if not m:IsA("Model") then
			local wrap = Instance.new("Model") m.Parent = wrap m = wrap
		end
		if scale and scale ~= 1 then m:ScaleTo(m:GetScale() * scale) end
		local cf, size = m:GetBoundingBox()
		local offset = m:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2)
		m:PivotTo(CFrame.new(x, offset, z) * CFrame.Angles(0, math.rad(rot or 0), 0))
		for _, d in m:GetDescendants() do if d:IsA("BasePart") then d.Anchored = true end end
		m.Parent = deco
		table.insert(placed, name)
	end
	for i, p in { { -135, -10 }, { 125, 15 }, { -118, 46 }, { 120, 40 }, { -40, 38 }, { 60, 40 } } do
		decor("PineTree", i, p[1], p[2], i * 40, 1.6)
	end
	for i, x in { -40, -15, 15, 40, 75, 100 } do
		decor("Bush", i, x, BOARD_Z - 12, i * 60, 1.4)
	end
	for i, p in { { -125, -8 }, { -128, 0 }, { -62, 6 } } do
		decor("Crate", i, p[1], p[2], i * 25, 1.2)
	end
	for i, p in { { -170, -60 }, { -40, -110 }, { 60, -115 }, { 175, -55 }, { 235, 20 }, { -250, -40 } } do
		decor("Hill", i, p[1], p[2], i * 50, 3)
	end
	for i, p in { { 70, 25 }, { -40, 30 }, { 15, 45 } } do
		decor("Rock", i, p[1], p[2], i * 70, 1.2)
	end
end

-- Remotes ----------------------------------------------------------------------
local oldR = RS:FindFirstChild("Remotes") if oldR then oldR:Destroy() end
local remotes = Instance.new("Folder") remotes.Name = "Remotes" remotes.Parent = RS
for _, n in { "Erase", "BoardDelta", "Notify", "Jet" } do local r = Instance.new("RemoteEvent") r.Name = n r.Parent = remotes end
for _, n in { "BoardSnapshot", "Buy" } do local r = Instance.new("RemoteFunction") r.Name = n r.Parent = remotes end
local ln = Instance.new("BindableEvent") ln.Name = "LocalNotify" ln.Parent = remotes

-- Cleaning tools: ToolServer builds the Tool from ReplicatedStorage.ToolModels -----------
-- (shared so the shop can show 3D previews; the StarterPack Eraser of phase 1 is gone)
local oldT = game.StarterPack:FindFirstChild("Eraser") if oldT then oldT:Destroy() end
local oldTM = RS:FindFirstChild("ToolModels") if oldTM then oldTM:Destroy() end
local toolModels = Instance.new("Folder") toolModels.Name = "ToolModels"
for _, id in { "Eraser", "Sponge", "Squeegee", "GiantEraser", "InkVacuum", "EraserDrone", "CleanerCart" } do
	local m = ASSETS[id]:Clone()
	m:PivotTo(CFrame.new())
	for _, p in m:GetDescendants() do if p:IsA("BasePart") then p.Anchored = true p.CanCollide = false end end
	m.Parent = toolModels
end
toolModels.Parent = RS

if rec then CH:FinishRecording(rec, Enum.FinishRecordingOperation.Commit) end
return "built. decor: " .. #placed