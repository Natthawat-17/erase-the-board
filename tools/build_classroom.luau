-- World 1 = one giant classroom (run in the GAME place, Edit mode; safe to run again).
-- Builds Workspace.Classroom: floor, walls with windows, ceiling + lights, and giant school props made from
-- Creator Store models stored in ServerStorage.ETBAssets.ClassProps (DeskA/B/C, LabTable, Shelf, Clock, Pencil,
-- Apple, BookOpen, BookClosed). The board (Map.Board) and the hub (Compactor, Shop, Crew) stay where they are.
-- Zone 2 / Zone 3 / fence / outdoor decor are removed: World 1 has exactly one board.
local CH = game:GetService("ChangeHistoryService")
local rec = CH:TryBeginRecording("ETB build classroom")
local props = game.ServerStorage.ETBAssets:WaitForChild("ClassProps")

local old = workspace:FindFirstChild("Classroom")
if old then
	old:Destroy()
end
local map = workspace:FindFirstChild("Map")
local removed = {}
if map then
	for _, n in { "Zone2", "Zone3", "Fence", "Decor", "FrontLeft", "FrontRight", "LeftWall", "RightWall", "BackLeft", "BackRight" } do
		local m = map:FindFirstChild(n)
		if m then
			m:Destroy()
			table.insert(removed, n)
		end
	end
end

local room = Instance.new("Folder")
room.Name = "Classroom"
room.Parent = workspace
local colliders = Instance.new("Folder")
colliders.Name = "Colliders"
colliders.Parent = room

local X0, X1 = -200, 200 -- inner side walls
local ZF, ZB = -45, 225 -- inner front (board) wall, inner back wall
local H = 130
local T = 4 -- wall thickness
local CREAM = Color3.fromRGB(240, 234, 216)
local TEAL = Color3.fromRGB(15, 181, 179)
local ORANGE = Color3.fromRGB(255, 138, 0)
local WOOD = Color3.fromRGB(190, 146, 98)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, tr: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = tr or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function invisible(name: string, size: Vector3, cf: CFrame): Part
	local p = part(colliders, name, size, cf, Color3.new(1, 1, 1), nil, 1)
	p.CanQuery = false
	return p
end

-- floor (top just above the baseplate so the two never z-fight) -----------------------------
local floor = part(room, "Floor", Vector3.new(X1 - X0 + 2 * T, 0.6, ZB - ZF + 2 * T), CFrame.new(0, -0.28, (ZB + ZF) / 2), WOOD, Enum.Material.WoodPlanks)
-- floorboards: thin darker lines every 8 studs
for z = ZF + 8, ZB - 1, 8 do
	part(room, "Seam", Vector3.new(X1 - X0, 0.05, 0.25), CFrame.new(0, 0.03, z), Color3.fromRGB(160, 118, 76))
end

-- walls ---------------------------------------------------------------------------------------
-- side walls get 4 windows each; everything is opaque Parts (the camera only stops at visible parts)
local WIN_W, WIN_B, WIN_T = 40, 34, 104 -- window width, bottom y, top y
local WIN_Z = { 20, 80, 140, 200 }
local function sideWall(sx: number)
	local x = sx * (X1 + T / 2)
	local zs = { ZF - T }
	for _, wz in WIN_Z do
		table.insert(zs, wz - WIN_W / 2)
		table.insert(zs, wz + WIN_W / 2)
	end
	table.insert(zs, ZB + T)
	-- piers (full height) between windows
	for i = 1, #zs - 1, 2 do
		local a, b = zs[i], zs[i + 1]
		part(room, "Pier", Vector3.new(T, H, b - a), CFrame.new(x, H / 2, (a + b) / 2), CREAM)
	end
	-- below and above each window
	for _, wz in WIN_Z do
		part(room, "Below", Vector3.new(T, WIN_B, WIN_W), CFrame.new(x, WIN_B / 2, wz), CREAM)
		part(room, "Above", Vector3.new(T, H - WIN_T, WIN_W), CFrame.new(x, (H + WIN_T) / 2, wz), CREAM)
		-- glass (blocks the camera) and frame + sill
		part(room, "Glass", Vector3.new(0.4, WIN_T - WIN_B, WIN_W), CFrame.new(x, (WIN_T + WIN_B) / 2, wz), Color3.fromRGB(190, 235, 255), Enum.Material.Glass, 0.8)
		part(room, "Sill", Vector3.new(T + 5, 2.5, WIN_W + 6), CFrame.new(x - sx * 2.5, WIN_B - 1, wz), Color3.new(1, 1, 1))
		part(room, "Mullion", Vector3.new(1.2, WIN_T - WIN_B, 1.6), CFrame.new(x - sx * 0.6, (WIN_T + WIN_B) / 2, wz), Color3.new(1, 1, 1))
		part(room, "Mullion", Vector3.new(1.2, 1.6, WIN_W), CFrame.new(x - sx * 0.6, (WIN_T + WIN_B) / 2, wz), Color3.new(1, 1, 1))
	end
end
sideWall(-1)
sideWall(1)
for _, wallZ in { ZF - T / 2, ZB + T / 2 } do
	local sz = wallZ < 0 and 1 or -1 -- inward direction along z
	part(room, "EndWall", Vector3.new(X1 - X0 + 2 * T, H, T), CFrame.new(0, H / 2, wallZ), CREAM)
end
-- ceiling with light panels
part(room, "Ceiling", Vector3.new(X1 - X0 + 2 * T, T, ZB - ZF + 2 * T), CFrame.new(0, H + T / 2, (ZB + ZF) / 2), Color3.fromRGB(246, 244, 238))
for _, x in { -120, 0, 120 } do
	for _, z in { 10, 90, 170 } do
		local lamp = part(room, "Lamp", Vector3.new(44, 1, 16), CFrame.new(x, H - 0.4, z), Color3.new(1, 1, 1), Enum.Material.Neon)
		local _ = lamp -- look only: no light (tools/lighting.luau lights the room)
	end
end

-- invisible-solid boundary is the walls themselves; the floor is the Floor part
local function cloneProp(name: string, parent: Instance): Model
	local m = (props:FindFirstChild(name) :: Model):Clone()
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	m.Parent = parent
	return m
end

-- recolour a school-pack prop to the game's teal / orange / white palette (brown wood -> orange, blue/dark metal -> teal,
-- grey -> white); look-only, textures are dropped so the colours show
local function retheme(m: Instance)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local h, s, v = d.Color:ToHSV()
			local c
			if v < 0.18 then
				c = Color3.fromRGB(12, 96, 104)
			elseif s > 0.25 and (h < 0.14 or h > 0.95) then
				c = Color3.fromRGB(255, 150, 45) -- brown / wood
			elseif s > 0.2 and h > 0.45 and h < 0.75 then
				c = TEAL -- blue / navy
			else
				c = Color3.fromRGB(226, 232, 236) -- grey metal / white
			end
			d.Color = c
			d.Material = Enum.Material.SmoothPlastic
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
			for _, ch in d:GetChildren() do
				if ch:IsA("SurfaceAppearance") or ch:IsA("Texture") or ch:IsA("Decal") then
					ch:Destroy()
				end
			end
		end
	end
end
local decor = Instance.new("Folder")
decor.Name = "Props"
decor.Parent = room

-- puts a prop on the floor at (x, z), turned by rotY, scaled; returns the model and its footprint size
local function onFloor(name: string, x: number, z: number, rotY: number, scale: number): (Model, Vector3)
	local m = cloneProp(name, decor)
	m:ScaleTo(scale)
	local cf, sz = m:GetBoundingBox()
	m:PivotTo(CFrame.new(x, sz.Y / 2, z) * CFrame.Angles(0, rotY, 0) * cf:Inverse() * m:GetPivot())
	return m, sz
end


-- the board: one big writing surface hung on the front wall (BoardServer etc. only need the part named "Surface")
do
	local board = map and map:FindFirstChild("Board")
	local surface = board and board:FindFirstChild("Surface", true)
	if surface then
		for _, ch in board:GetChildren() do
			if ch ~= surface then
				ch:Destroy()
			end
		end
		local BW, BH, BY = 384, 116, 58.6 -- writing surface width, height, centre height
		local zs = ZF + 1.9 -- surface centre z (front face at ZF + 2.2)
		surface.Size = Vector3.new(BW, BH, 0.6)
		surface.CFrame = CFrame.lookAt(Vector3.new(0, BY, zs), Vector3.new(0, BY, zs + 1))
		local function f(name: string, size: Vector3, pos: Vector3, color: Color3)
			part(board, name, size, CFrame.new(pos), color)
		end
		-- frame: teal border, orange trim, chalk tray, two mounting posts to the ceiling are not needed (wall hung)
		f("FrameBack", Vector3.new(BW + 8, BH + 4, 1), Vector3.new(0, BY + 2, ZF + 0.6), TEAL)
		f("FrameTop", Vector3.new(BW + 10, 4, 3), Vector3.new(0, BY + BH / 2 + 2, zs + 0.6), TEAL)
		f("FrameLeft", Vector3.new(4, BH + 4, 3), Vector3.new(-BW / 2 - 2, BY + 2, zs + 0.6), TEAL)
		f("FrameRight", Vector3.new(4, BH + 4, 3), Vector3.new(BW / 2 + 2, BY + 2, zs + 0.6), TEAL)
		f("TrimTop", Vector3.new(BW + 10, 1.2, 3.6), Vector3.new(0, BY + BH / 2 + 4.6, zs + 0.8), ORANGE)
	end
end

-- giant student desks in rows facing the board
local DESKS = { "DeskA", "DeskB", "DeskA", "DeskB" }
local DESK_ROT = -math.pi / 2 -- the model seats the student facing -X; this turns that to the board (-Z)
local i = 0
for r, z in { 100, 150, 200 } do
	for c, x in { -140, -50, 50, 140 } do
		i += 1
		local m, sz = onFloor(DESKS[(i - 1) % 4 + 1], x, z, DESK_ROT, 8)
		retheme(m)
		local bb, bsz = m:GetBoundingBox()
		invisible("DeskBlock", Vector3.new(bsz.X, 26, bsz.Z), CFrame.new(bb.Position.X, 13, bb.Position.Z) * (bb - bb.Position))
	end
end

-- big props around the room
do
	-- clock on the back wall (the user moved it there), face turned into the room (-Z). The model's thin axis is X:
	-- white face + red hands on one side, brown backing on the other, so find which way the face looks and turn it.
	local m = cloneProp("Clock", decor)
	m:ScaleTo(10)
	m:PivotTo(CFrame.new(31.5, 110.5, ZB - 1.5) * CFrame.Angles(0, math.pi / 2, 0)) -- thin axis (X) turned to point along Z
	local function centre(match: (BasePart) -> boolean): Vector3
		local sum, n = Vector3.zero, 0
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and match(p) then
				sum += p.Position
				n += 1
			end
		end
		return sum / math.max(n, 1)
	end
	local function near(p: BasePart, r: number, g: number, b: number): boolean
		return math.abs(p.Color.R * 255 - r) < 3 and math.abs(p.Color.G * 255 - g) < 3 and math.abs(p.Color.B * 255 - b) < 3
	end
	local bbCf, bbSz = m:GetBoundingBox()
	local thin = if bbSz.X <= bbSz.Y and bbSz.X <= bbSz.Z then bbCf.RightVector elseif bbSz.Y <= bbSz.Z then bbCf.UpVector else bbCf.LookVector
	local along = (centre(function(p) return near(p, 117, 0, 0) end) - centre(function(p) return near(p, 108, 88, 75) end)):Dot(thin) -- hands vs backing
	local faceDir = thin * (if along >= 0 then 1 else -1)
	if faceDir.Z > 0 then
		m:PivotTo(m:GetPivot() * CFrame.Angles(0, math.pi, 0))
	end
end
-- (no bookshelves: the room is desks + small decor only)
do
	local m, sz = onFloor("LabTable", X1 - 16, 40, math.pi / 2, 4)
	retheme(m)
	local bb, bsz = m:GetBoundingBox()
	invisible("TableBlock", bsz, bb)
end
-- pencils and books on the floor (look-only, low enough to step over)
for k, d in { { -110, 70, 0.4 }, { 100, 75, -0.6 }, { -20, 80, 1.2 } } do
	onFloor("Pencil", d[1], d[2], d[3], 60)
end
onFloor("Apple", 60, 70, 0.3, 24)
onFloor("BookClosed", -60, 60, 0.5, 18)

if rec then
	CH:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
end
return "removed " .. table.concat(removed, ", ") .. "; built Workspace.Classroom"
