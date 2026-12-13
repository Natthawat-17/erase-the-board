-- Builds the LOBBY in the start place (ERASETHEBOARD) and removes the game from it.
-- Run in the ERASETHEBOARD Studio window (Edit), then `python tools/sync.py lobby`.
-- Safe to run again: Workspace.Lobby is rebuilt from scratch.
-- The room, props, play board and pads are imported models (sculpted from the user's sheets);
-- the Quick Play pad and its sign are still simple parts.
--
-- Layout (studs): octagon room 120 x 100, entrance on +Z. Players spawn on the spawn pad in the middle
--   of the platform (y = 2); the low entry floor by the doors holds the logo sign. PLAY board on the back wall, 4 fixed-size pads (SOLO..SQUAD) beside it (z = -33),
--   QUICK PLAY pad by the right wall (x = +46).

local CH = game:GetService("ChangeHistoryService")
local rec = CH:TryBeginRecording("ETB build lobby")

local SSS = game:GetService("ServerScriptService")
local SPS = game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local removed = {}

-- 1. strip the game ------------------------------------------------------------------------------
local KEEP_SSS = { Core = true, LobbyServer = true, LobbyClass = true, LobbyAdmin = true, LobbyLeaderboard = true }
for _, c in SSS:GetChildren() do
	if not KEEP_SSS[c.Name] then
		table.insert(removed, c:GetFullName())
		c:Destroy()
	end
end
for _, c in SPS:GetChildren() do
	if c.Name ~= "LobbyClient" and c.Name ~= "LobbyClassClient" and c.Name ~= "AdminClient" and c.Name ~= "SoundClient" and c.Name ~= "OutfitMotionClient" then
		table.insert(removed, c:GetFullName())
		c:Destroy()
	end
end
for _, n in { "ToolModels" } do
	local c = RS:FindFirstChild(n)
	if c then
		table.insert(removed, c:GetFullName())
		c:Destroy()
	end
end
local shared = RS:FindFirstChild("Shared")
local raster = shared and shared:FindFirstChild("Raster")
if raster then
	table.insert(removed, raster:GetFullName())
	raster:Destroy()
end
for _, n in { "Map", "Drones", "Baseplate", "SpawnLocation", "Lobby" } do
	local c = workspace:FindFirstChild(n)
	if c then
		if n ~= "Lobby" then
			table.insert(removed, c:GetFullName())
		end
		c:Destroy()
	end
end
workspace.Terrain:Clear()
for _, c in game:GetService("StarterPack"):GetChildren() do
	c:Destroy()
end

-- 2. build the room from the imported lobby models -------------------------------------------------
-- Imported FBX (sculpted from the user's sheets 1 + 4) live in ServerStorage.ETBAssets:
--   LobbyShell (octagon 120 x 100, entrance on +Z, raised platform y = 2), LobbyRailing, LobbyPlanter,
--   LobbyBanner, LobbyRingLight, LobbyPlaySet (sheet 2). The FBX import turns Blender's front (-Y) to -Z,
--   so things that must face the room are placed with rotY = pi. Their meshes are look-only; invisible parts below do the collision.
local SS = game:GetService("ServerStorage")
local assets = SS:FindFirstChild("ETBAssets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "ETBAssets"
	assets.Parent = SS
end
for _, n in { "LobbyShell", "LobbyRailing", "LobbyPlanter", "LobbyBanner", "LobbyRingLight", "LobbyPlaySet", "LobbySignSet", "LobbyFixtureSet", "LobbyDecorSet", "ClassSet" } do
	local fresh = workspace:FindFirstChild(n) -- a new import lands in Workspace: it replaces the stored one
	if fresh then
		local old = assets:FindFirstChild(n)
		if old then
			old:Destroy()
		end
		fresh.Parent = assets
	end
	assert(assets:FindFirstChild(n), "import " .. n .. ".fbx first")
end

local lobby = Instance.new("Folder")
lobby.Name = "Lobby"
lobby.Parent = workspace

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local PALETTE = "rbxassetid://109686173807514"
local TEAL = Color3.fromRGB(22, 166, 160)
local ORANGE = Color3.fromRGB(255, 140, 40)
local CYAN = Color3.fromRGB(110, 220, 255)
local DARK = Color3.fromRGB(18, 60, 66)
local P = 2 -- platform height

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function blocker(parent: Instance, name: string, size: Vector3, cf: CFrame): Part
	local p = part(parent, name, size, cf, Color3.new(1, 1, 1))
	p.Transparency = 1
	p.CastShadow = false
	return p
end

-- clone an imported model, turn it by rotY, then move it so the chosen point of its bounding box
-- (align: -1/0/1 per axis = min/centre/max) lands on pos
local function place(name: string, parent: Instance, rotY: number, pos: Vector3, align: Vector3, collide: boolean): Model
	local m = assets:FindFirstChild(name):Clone() :: Model
	for _, d in m:GetDescendants() do
		if d:IsA("MeshPart") then
			d.Anchored = true
			d.TextureID = PALETTE
			d.Material = Enum.Material.SmoothPlastic
			d.CanCollide = collide
			d.CanQuery = collide
			d.CanTouch = false
		end
	end
	m.Parent = parent
	local piv = m:GetPivot()
	m:PivotTo(CFrame.new(piv.Position) * CFrame.Angles(0, rotY, 0) * piv.Rotation)
	local cf, size = m:GetBoundingBox()
	local anchor = cf.Position + Vector3.new(align.X * size.X / 2, align.Y * size.Y / 2, align.Z * size.Z / 2)
	m:PivotTo(m:GetPivot() + (pos - anchor))
	return m
end

local function glow(p: Instance?, color: Color3)
	if p and p:IsA("MeshPart") then
		p.TextureID = ""
		p.Color = color
		p.Material = Enum.Material.Neon
	end
end

-- sign: a teal panel whose Front face looks along `facing`, with Title + Info text
local function sign(parent: Instance, name: string, size: Vector3, pos: Vector3, facing: Vector3, title: string, info: string, titleColor: Color3?): Part
	local p = part(parent, name, size, CFrame.lookAt(pos, pos + facing), DARK)
	p.CanCollide = false
	local back = part(p, "Frame", size + Vector3.new(0.8, 0.8, -0.2), p.CFrame * CFrame.new(0, 0, 0.15), ORANGE)
	back.CanCollide = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 16 -- low enough that big titles stay under the 100 px text size cap
	gui.LightInfluence = 0
	gui.Parent = p
	local function text(n: string, t: string, y: number, h: number, color: Color3)
		local l = Instance.new("TextLabel")
		l.Name = n
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.05, y)
		l.Size = UDim2.fromScale(0.9, h)
		l.Text = t
		l.TextScaled = true
		l.FontFace = FONT
		l.TextColor3 = color
		local s = Instance.new("UIStroke")
		s.Thickness = 3
		s.Parent = l
		l.Parent = gui
	end
	text("Title", title, 0.08, 0.5, titleColor or Color3.new(1, 1, 1))
	text("Info", info, 0.6, 0.32, Color3.fromRGB(210, 240, 240))
	return p
end

local room = Instance.new("Model")
room.Name = "Room"
room.Parent = lobby

local shell = place("LobbyShell", room, math.pi, Vector3.new(0, -1, 0), Vector3.new(0, -1, 0), false)
glow(shell:FindFirstChild("Lobby_Glass"), CYAN)
-- the camera passes through non-collidable meshes, so it slipped into the gap between the sloped ceiling
-- and the flat Roof blocker; the ceiling mesh itself now blocks it (precise hulls follow the slope)
do
	local ce = shell:FindFirstChild("Lobby_Ceiling") :: MeshPart
	ce.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
	ce.CanCollide = true
	ce.CanQuery = true
end

-- collision: floor, platform, stair ramp, eight walls
local col = Instance.new("Folder")
col.Name = "Collision"
col.Parent = room
-- opaque (hidden just under the mesh surfaces) so the camera can't dip below the floor or into the platform
local floorB = blocker(col, "Floor", Vector3.new(124, 1, 104), CFrame.new(0, -0.53, 0))
floorB.Transparency = 0
local platB = blocker(col, "Platform", Vector3.new(119.6, P - 0.03, 83.6), CFrame.new(0, (P - 0.03) / 2, -8))
platB.Transparency = 0
local ramp = Instance.new("WedgePart")
ramp.Name = "StairRamp"
ramp.Anchored = true
ramp.Transparency = 1
ramp.CastShadow = false
ramp.Size = Vector3.new(30, P, 4.4)
ramp.CFrame = CFrame.new(0, P / 2, 36.2) * CFrame.Angles(0, math.pi, 0) -- high side against the platform
ramp.Parent = col
for _, sx in { -1, 1 } do
	blocker(col, "StairCheek", Vector3.new(1.6, P + 1.4, 6), CFrame.new(sx * 15.8, (P + 1.4) / 2, 36.9))
end
local HX, HZ, CH_ = 60, 50, 22
local oct = {
	Vector3.new(-HX + CH_, 0, HZ), Vector3.new(HX - CH_, 0, HZ), Vector3.new(HX, 0, HZ - CH_), Vector3.new(HX, 0, -HZ + CH_),
	Vector3.new(HX - CH_, 0, -HZ), Vector3.new(-HX + CH_, 0, -HZ), Vector3.new(-HX, 0, -HZ + CH_), Vector3.new(-HX, 0, HZ - CH_),
}
for i = 1, 8 do
	local a, b = oct[i], oct[i % 8 + 1]
	local mid = (a + b) / 2
	local out = Vector3.new(mid.X, 0, mid.Z).Unit
	local dir = (b - a).Unit
	local n = dir:Cross(Vector3.yAxis)
	if n:Dot(out) < 0 then
		n = -n
	end
	-- opaque on purpose: Roblox's camera only stops at parts it can see, so an invisible wall lets
	-- the camera swing outside the room. It sits 0.15 behind the mesh wall's inner face, out of sight.
	local c = mid + n * 1.1 + Vector3.new(0, 17, 0)
	local w = blocker(col, "Wall", Vector3.new((b - a).Magnitude + 3, 36, 1.9), CFrame.lookAt(c, c + n))
	w.Transparency = 0
end
local roof = blocker(col, "Roof", Vector3.new(128, 1, 108), CFrame.new(0, 35.2, 0))
roof.Transparency = 0

-- the imported steps have faces at exactly the same height as the platform edge, which flickers:
-- thin teal strips laid just above them hide it
for _, e in { { 34.05, P, 108, 0.56 }, { 35.42, P, 30, 0.2 }, { 36.82, P - 0.5, 30, 0.2 }, { 38.22, P - 1, 30, 0.2 } } do
	local strip = part(room, "StepEdge", Vector3.new(e[3], 0.05, e[4]), CFrame.new(0, e[2] + 0.02, e[1]), TEAL)
	strip.CanCollide = false
	strip.CanQuery = false
	strip.CastShadow = false
end

-- props (sheet 4)
local props = Instance.new("Folder")
props.Name = "Props"
props.Parent = room
for _, sx in { -1, 1 } do
	for _, x in { 21.5, 30.5, 39.5, 48.5 } do
		place("LobbyRailing", props, 0, Vector3.new(sx * x, P, 33.3), Vector3.new(0, -1, 0), true)
	end
	-- left wall: the shop and garage kiosks stand at z 4..24 and -25..-2, so planters go in the gaps
	for _, z in (if sx < 0 then { 0.9, 26.5 } else { -9.25, 9.25, 26 }) do
		place("LobbyPlanter", props, 0, Vector3.new(sx * 55.5, P, z), Vector3.new(0, -1, 0), true)
	end
	place("LobbyBanner", props, math.pi, Vector3.new(sx * 22, 18, -50), Vector3.new(0, 1, -1), false)
end
local ring = place("LobbyRingLight", props, 0, Vector3.new(0, 33, -6), Vector3.new(0, 1, 0), false)
local ringGlow = ring:FindFirstChild("LobbyRingLight_Glow")
glow(ringGlow, Color3.fromRGB(255, 250, 235))

-- lights: the ring, plus soft fill lights under the sloped ceiling
local function light(pos: Vector3, range: number, brightness: number)
	local p = blocker(room, "FillLight", Vector3.new(1, 1, 1), CFrame.new(pos))
	p.CanCollide = false
	p.CanQuery = false
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = Color3.fromRGB(255, 248, 235)
	l.Shadows = false
	l.Parent = p
end
-- (the room's lights are made by tools/lighting.luau, run it after this script)
local _ = light

-- indoor room: less sky light, or the white walls wash out
game.Lighting.EnvironmentDiffuseScale = 0.45
game.Lighting.EnvironmentSpecularScale = 0.3

-- spawn: on the spawn pad in the middle of the floor circle, facing the play board
local SPAWN = Vector3.new(0, P, -6)
local spawn = Instance.new("SpawnLocation")
spawn.Name = "SpawnLocation"
spawn.Anchored = true
spawn.Size = Vector3.new(8, 0.2, 8)
spawn.CFrame = CFrame.new(SPAWN + Vector3.new(0, 1.05, 0))
spawn.Transparency = 1
spawn.CanCollide = false
spawn.Duration = 0
spawn.Parent = lobby
local decal = spawn:FindFirstChildOfClass("Decal")
if decal then
	decal:Destroy()
end

-- 3. PLAY set (sheet 2): board, four fixed-size pads, spawn pad, queue signs ---------------------------
-- LobbyPlaySet is one imported model holding every prop; `group` clones the named meshes into a new
-- model and puts the first mesh's centre at `pos`, turned by rotY (the import faces -Z, so pi = +Z).
local playSet = assets:FindFirstChild("LobbyPlaySet") :: Model
local function group(name: string, meshes: { string }, parent: Instance, rotY: number, pos: Vector3, scale: number?, set: Model?): Model
	local m = Instance.new("Model")
	m.Name = name
	for i, n in meshes do
		local mesh = ((set or playSet):FindFirstChild(n) :: MeshPart):Clone()
		mesh.PivotOffset = CFrame.new() -- the import leaves each mesh's pivot at the FBX origin, turned
		mesh.Anchored = true
		mesh.CanCollide = false
		mesh.CanQuery = false
		mesh.CanTouch = false
		mesh.Material = Enum.Material.SmoothPlastic
		mesh.TextureID = PALETTE
		if n:match("_Glow$") then
			glow(mesh, CYAN)
		end
		mesh.Parent = m
		if i == 1 then
			m.PrimaryPart = mesh
		end
	end
	m.Parent = parent
	if scale then
		m:ScaleTo(scale)
	end
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rotY, 0))
	return m
end

-- live text: an invisible panel whose Front face looks along +Z, with a Title (+ optional Info) label
local function liveText(parent: Instance, name: string, size: Vector2, pos: Vector3, title: string, info: string?, titleColor: Color3?): Part
	local p = blocker(parent, name, Vector3.new(size.X, size.Y, 0.05), CFrame.lookAt(pos, pos + Vector3.zAxis))
	p.CanCollide = false
	p.CanQuery = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = p
	local function text(n: string, t: string, y: number, h: number, color: Color3)
		local l = Instance.new("TextLabel")
		l.Name = n
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.03, y)
		l.Size = UDim2.fromScale(0.94, h)
		l.Text = t
		l.TextScaled = true
		l.FontFace = FONT
		l.TextColor3 = color
		l.Parent = gui
	end
	if info then
		text("Title", title, 0.04, 0.56, titleColor or Color3.new(1, 1, 1))
		text("Info", info, 0.62, 0.34, Color3.fromRGB(190, 235, 235))
	else
		text("Title", title, 0.08, 0.84, titleColor or Color3.new(1, 1, 1))
	end
	return p
end

-- play board in front of the big arch; the white bar under QUEUE shows who is waiting (LobbyServer)
-- the board now stands on the entry floor in front of the doors, facing into the room (-Z);
-- the plain ERASE THE BOARD logo sign took its old place against the back wall (below)
local BOARD_Z = 45.5
local boardH = (playSet:FindFirstChild("Play_Board") :: MeshPart).Size.Y
local boardY = boardH / 2 + 0.2
group("PlayBoard", { "Play_Board", "Play_Board_Glow" }, lobby, 0, Vector3.new(0, boardY, BOARD_Z))
blocker(room, "BoardBlock", Vector3.new(27, boardH, 3.6), CFrame.new(0, boardY, BOARD_Z))
local bt = liveText(lobby, "BoardText", Vector2.new(11, 1.25), Vector3.new(0, boardY - 4.2, BOARD_Z - 1.24), "STEP ON A PAD", nil, DARK)
bt.CFrame = CFrame.lookAt(bt.Position, bt.Position - Vector3.zAxis)

-- pads: Pad1 = SOLO ... Pad4 = SQUAD (the party size is the pad's number; LobbyServer reads the name)
local pads = Instance.new("Folder")
pads.Name = "Pads"
pads.Parent = lobby
local PAD_Z = -33
local SIZE_NAME = { "SOLO", "DUO", "TRIO", "SQUAD" }
for i, x in { -42, -22, 22, 42 } do
	local pos = Vector3.new(x, P + 0.8, PAD_Z)
	local m = group("Pad" .. i, { "Play_Pad" .. i .. "_Glow", "Play_Pad" .. i }, pads, math.pi, pos)
	m:SetAttribute("Size", i)
	-- LobbyServer measures from this unrotated centre (pad radius 7)
	local center = blocker(m, "PadCenter", Vector3.new(1, 1, 1), CFrame.new(pos))
	center.CanCollide = false
	center.CanQuery = false
	local step = blocker(m, "Step", Vector3.new(0.9, 15.6, 15.6), CFrame.new(x, P + 0.45, PAD_Z) * CFrame.Angles(0, 0, math.pi / 2))
	step.Shape = Enum.PartType.Cylinder
	-- queue sign above the name post
	local signPos = Vector3.new(x, P + 11.6, PAD_Z - 7.7)
	group("QueueSign", { "Play_QueueSign" }, m, math.pi, signPos)
	local qt = liveText(m, "QueueText", Vector2.new(8.2, 2.0), signPos + Vector3.new(0, 0.04, 0.52), "0/" .. i, SIZE_NAME[i])
	local qGui = qt:FindFirstChild("SignGui")
	if qGui then
		local t = qGui:FindFirstChild("Title") :: TextLabel?
		local inf = qGui:FindFirstChild("Info") :: TextLabel?
		if t then
			t.Position = UDim2.fromScale(0.05, 0.04)
			t.Size = UDim2.fromScale(0.90, 0.52)
		end
		if inf then
			inf.Position = UDim2.fromScale(0.05, 0.58)
			inf.Size = UDim2.fromScale(0.90, 0.30)
		end
	end
end

-- spawn pad under the spawn point
group("SpawnPad", { "Play_Spawn_Glow", "Play_Spawn" }, lobby, 0, SPAWN + Vector3.new(0, 0.8, 0))
local spawnStep = blocker(room, "SpawnStep", Vector3.new(0.95, 13, 13), CFrame.new(SPAWN + Vector3.new(0, 0.475, 0)) * CFrame.Angles(0, 0, math.pi / 2))
spawnStep.Shape = Enum.PartType.Cylinder

-- signs (sheet 5): logo by the entrance doors, two hanging mascots, orange floor arrows, PLAY signs
local signSet = assets:FindFirstChild("LobbySignSet") :: Model
local signs = Instance.new("Folder")
signs.Name = "Signs"
signs.Parent = room
for _, sx in { -1, 1 } do
	group("Mascot", { "Sign_Mascot" }, signs, math.pi, Vector3.new(sx * 24, 33 - 5.51, -22), nil, signSet)
end
for _, z in { -30.5, -35.5, -40.5 } do
	group("Arrow", { "Sign_Arrow" }, signs, math.pi, Vector3.new(0, P + 0.09, z), nil, signSet)
end

-- 3b. fixtures (sheet 3): shop kiosk and garage along the left wall, leaderboard panel on the right wall.
-- Look-only for now (no shop/garage system is wired to them); invisible-but-solid blockers keep players out.
-- The meshes face -Z at rotY 0: rotY = -pi/2 faces +X (left wall), +pi/2 faces -X (right wall).
local fixSet = assets:FindFirstChild("LobbyFixtureSet") :: Model
local fixtures = Instance.new("Folder")
fixtures.Name = "Fixtures"
fixtures.Parent = room
local AMBER = Color3.fromRGB(255, 190, 60)
local function fixture(name: string, meshes: { string }, rotY: number, pos: Vector3): Model
	local m = group(name, meshes, fixtures, rotY, pos, nil, fixSet)
	for _, d in m:GetChildren() do
		if d.Name:match("_Glow$") then
			glow(d :: BasePart, AMBER)
		end
	end
	return m
end
local function onFloor(set: Model, mesh: string): number -- y of the mesh centre so that its bottom rests on the platform
	return P + (set:FindFirstChild(mesh) :: MeshPart).Size.Y / 2
end
local WALL_X = 60
do
	local shopD = (fixSet:FindFirstChild("Fix_Shop") :: MeshPart).Size.Z
	local shopW = (fixSet:FindFirstChild("Fix_Shop") :: MeshPart).Size.X
	local shopH = (fixSet:FindFirstChild("Fix_Shop") :: MeshPart).Size.Y
	local x = -WALL_X + shopD / 2 + 0.6
	fixture("Shop", { "Fix_Shop", "Fix_Shop_Glow" }, -math.pi / 2, Vector3.new(x, onFloor(fixSet, "Fix_Shop"), 14))
	blocker(room, "ShopBlock", Vector3.new(shopD - 1, shopH, shopW - 1), CFrame.new(x, P + shopH / 2, 14))

	local gd = (fixSet:FindFirstChild("Fix_Garage") :: MeshPart).Size.Z
	local gw = (fixSet:FindFirstChild("Fix_Garage") :: MeshPart).Size.X
	local gh = (fixSet:FindFirstChild("Fix_Garage") :: MeshPart).Size.Y
	local gx = -WALL_X + gd / 2 + 0.6
	fixture("Garage", { "Fix_Garage", "Fix_Garage_Glow" }, -math.pi / 2, Vector3.new(gx, onFloor(fixSet, "Fix_Garage"), -14))
	blocker(room, "GarageBlock", Vector3.new(gd - 1, gh, gw - 1), CFrame.new(gx, P + gh / 2, -14))

	-- leaderboard panel: against the back wall (where the play board used to stand), screen filled by live text
	local lb = fixSet:FindFirstChild("Fix_Leaderboard") :: MeshPart
	local LS = 1.5 -- fills the back wall
	local LZ = -50 + lb.Size.Z * LS / 2 + 0.05
	local ly = P + 0.8 + lb.Size.Y * LS / 2
	local lm = fixture("Leaderboard", { "Fix_Leaderboard", "Fix_Leaderboard_Glow" }, math.pi, Vector3.new(0, ly, LZ))
	lm:ScaleTo(LS)
	lm:PivotTo(CFrame.new(0, ly, LZ) * CFrame.Angles(0, math.pi, 0))
	liveText(lobby, "LeaderboardText", Vector2.new(15 * LS, 5.4 * LS), Vector3.new(0, ly - 2.46 * LS, LZ + lb.Size.Z * LS / 2 + 0.25), "TOP ERASERS", "Coming soon")
end

-- 3c. decor (sheet 4 leftovers): benches and wall panels on the right wall, panel lights under the flat ceiling
local decorSet = assets:FindFirstChild("LobbyDecorSet") :: Model
local decor = Instance.new("Folder")
decor.Name = "Decor"
decor.Parent = room
do
	local BS = 0.9 -- benches scaled to fit between the planters
	local bench = decorSet:FindFirstChild("Decor_Bench") :: MeshPart
	local panel = decorSet:FindFirstChild("Decor_WallPanel") :: MeshPart
	for _, z in { -17.5, 17.5 } do
		local bx = 60 - bench.Size.Z * BS / 2 - 0.1
		local m = group("Bench", { "Decor_Bench" }, decor, math.pi / 2, Vector3.new(bx, P + bench.Size.Y * BS / 2, z), BS, decorSet)
		blocker(room, "BenchBlock", Vector3.new(bench.Size.Z * BS, bench.Size.Y * BS, bench.Size.X * BS), CFrame.new(bx, P + bench.Size.Y * BS / 2, z))
		group("WallPanel", { "Decor_WallPanel" }, decor, math.pi / 2, Vector3.new(60 - panel.Size.Z / 2 - 0.05, P + 10, z), nil, decorSet)
	end
	for _, xz in { { -22, 12 }, { 22, 12 }, { -22, 20 }, { 22, 20 }, { 0, 20 } } do
		local m = group("PanelLight", { "Decor_PanelLight", "Decor_PanelLight_Glow" }, decor, 0, Vector3.new(xz[1], 33 - 2.25, xz[2]), nil, decorSet)
		for _, d in m:GetChildren() do
			if d.Name:match("_Glow$") then
				glow(d :: BasePart, Color3.fromRGB(200, 255, 255))
			end
		end
	end
end

-- 4. CLASS STATION (replaces Quick Play) -----------------------------------------------------------------
-- A round pad with a "Choose Class" prompt; the six class statues (ClassSet.fbx, made from the user's Cleaner.blend)
-- stand on pedestals in an arc behind it. LobbyClass (server) + LobbyClassClient (picker window) do the rest.
-- Models for the picker window are copied to ReplicatedStorage.ClassModels (feet at y 0, front = -Z).
local classSet = assets:FindFirstChild("ClassSet") :: Model
local CLASS_PAL = "rbxassetid://115088728318740" -- palette made by tools/export_classes.py
local function classMesh(name: string): MeshPart?
	local src = classSet:FindFirstChild(name) :: MeshPart?
	if not src then
		return nil
	end
	local mesh = src:Clone()
	mesh.PivotOffset = CFrame.new()
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	mesh.Material = if name:match("_Glow$") then Enum.Material.Neon else Enum.Material.SmoothPlastic
	mesh.TextureID = CLASS_PAL
	return mesh
end
local function classModel(c: any): Model
	local m = Instance.new("Model")
	m.Name = c.id
	local main = classMesh(c.model) :: MeshPart
	main.Parent = m
	m.PrimaryPart = main
	local glowMesh = classMesh(c.model .. "_Glow")
	if glowMesh then
		glowMesh.Parent = m
	end
	return m
end

local old = RS:FindFirstChild("ClassModels")
if old then
	old:Destroy()
end
local classModels = Instance.new("Folder")
classModels.Name = "ClassModels"
for _, c in C.Classes do
	local m = classModel(c)
	local h = (m.PrimaryPart :: MeshPart).Size.Y
	m:PivotTo(CFrame.new(0, h / 2, 0))
	m.Parent = classModels
end
classModels.Parent = RS

local CS_X, CS_Z = 36, 0 -- centre of the station
local classPadPos = Vector3.new(CS_X, P, CS_Z)
local classPad = part(lobby, "ClassPad", Vector3.new(0.6, 12, 12), CFrame.new(classPadPos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2), TEAL)
classPad.Shape = Enum.PartType.Cylinder
classPad.CanCollide = false
local classRing = part(lobby, "ClassPadRing", Vector3.new(0.7, 12.8, 12.8), CFrame.new(classPadPos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), ORANGE)
classRing.Shape = Enum.PartType.Cylinder
classRing.CanCollide = false
local classGlow = part(lobby, "ClassPadGlow", Vector3.new(0.75, 8, 8), CFrame.new(classPadPos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0, math.pi / 2), CYAN)
classGlow.Shape = Enum.PartType.Cylinder
classGlow.Material = Enum.Material.Neon
classGlow.CanCollide = false
local promptPart = part(lobby, "ClassPrompt", Vector3.new(1, 1, 1), CFrame.new(classPadPos + Vector3.new(0, 1.5, 0)), TEAL)
promptPart.Transparency = 1
promptPart.CanCollide = false
promptPart.CanQuery = false
local pp = Instance.new("ProximityPrompt")
pp.Name = "ChooseClass"
pp.ActionText = "Choose Class"
pp.ObjectText = "Class Station"
pp.KeyboardKeyCode = Enum.KeyCode.E
pp.HoldDuration = 0
pp.MaxActivationDistance = 14
pp.RequiresLineOfSight = false
pp.Parent = promptPart

local statues = Instance.new("Folder")
statues.Name = "ClassStatues"
statues.Parent = room
local SC = 1.5 -- statue scale
for i, c in C.Classes do
	local ang = math.rad(-70 + 140 * (i - 1) / (#C.Classes - 1))
	local pos = Vector3.new(CS_X + 14 * math.cos(ang), P, CS_Z + 14 * math.sin(ang))
	local face = Vector3.new(CS_X - pos.X, 0, CS_Z - pos.Z).Unit
	-- pedestal (solid) with an orange band
	local ped = blocker(statues, "Pedestal_" .. c.id, Vector3.new(1.8, 6.4, 6.4), CFrame.new(pos + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, 0, math.pi / 2))
	ped.Shape = Enum.PartType.Cylinder
	ped.Transparency = 0
	ped.Color = Color3.fromRGB(226, 232, 236)
	ped.Material = Enum.Material.SmoothPlastic
	local band = part(statues, "Band_" .. c.id, Vector3.new(0.4, 6.8, 6.8), CFrame.new(pos + Vector3.new(0, 1.3, 0)) * CFrame.Angles(0, 0, math.pi / 2), ORANGE)
	band.Shape = Enum.PartType.Cylinder
	band.CanCollide = false
	-- statue: feet on the pedestal top (P + 1.8)
	local m = classModel(c)
	m.Name = "Statue_" .. c.id
	m.Parent = statues
	m:ScaleTo(SC)
	local mainSize = (m.PrimaryPart :: MeshPart).Size
	m:PivotTo(CFrame.lookAt(Vector3.new(pos.X, P + 1.8 + mainSize.Y / 2, pos.Z), Vector3.new(CS_X, P + 1.8 + mainSize.Y / 2, CS_Z)))
	-- name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	tag.Size = UDim2.fromOffset(190, 52)
	tag.StudsOffset = Vector3.new(0, 1.2 + mainSize.Y / 2, 0)
	tag.MaxDistance = 32 -- fixed pixel size: from further away the six tags overlap, so they hide
	tag.Adornee = m.PrimaryPart
	tag.Parent = m.PrimaryPart
	local t1 = Instance.new("TextLabel")
	t1.BackgroundTransparency = 1
	t1.Size = UDim2.fromScale(1, 0.58)
	t1.Text = c.name
	t1.TextScaled = true
	t1.FontFace = FONT
	t1.TextColor3 = Color3.new(1, 1, 1)
	t1.Parent = tag
	Instance.new("UIStroke", t1).Thickness = 2
	local t2 = Instance.new("TextLabel")
	t2.BackgroundTransparency = 1
	t2.Position = UDim2.fromScale(0, 0.58)
	t2.Size = UDim2.fromScale(1, 0.4)
	t2.Text = string.upper(c.rarity)
	t2.TextScaled = true
	t2.FontFace = FONT
	t2.TextColor3 = C.Rarities[c.rarity]
	t2.Parent = tag
	Instance.new("UIStroke", t2).Thickness = 1.5
end
sign(lobby, "ClassSign", Vector3.new(12, 4, 0.4), Vector3.new(59.5, 16.2, 0), Vector3.new(-1, 0, 0), "CLASS STATION", "Press E at the pad to pick your class", Color3.fromRGB(255, 205, 50))

if rec then
	CH:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
end
return "removed: " .. table.concat(removed, ", ") .. "\nbuilt Workspace.Lobby"
