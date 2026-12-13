--!nocheck
-- World 3 "Sumi-Ink Citadel" map builder (made by Claude). Run in the World3 place, Edit:
--   ETB_PLACE=World3 python mcp.py tools/build_citadel.luau Edit
-- Rebuilds Workspace.Map from:
--   ServerStorage.W3Assets: Claude's stud-voxel models CitadelWall + HangingScroll (assets 127073582870695 / 103894635940307)
--   ServerStorage.W3Inbox/<assetId>: the user's Creator Store picks (see WORLD3_ASSETS.md)
-- Layout (studs): courtyard x -400..400, z -300..260; castle wall along the back (z = -300) facing +Z with the hanging
-- scroll board in the middle; a tower at each back corner; houses + sakura down both sides; red torii at the entrance
-- (z = +230); spawn in front of it.

local SS = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")
local A = SS:WaitForChild("W3Assets")
local I = SS:WaitForChild("W3Inbox")
local C = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local old = workspace:FindFirstChild("Map")
if old then old:Destroy() end
local map = Instance.new("Model")
map.Name = "Map"
local report = {}

local function part(name, size, cf, color, mat, parent)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.CFrame = cf; p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true; p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or map
	return p
end

-- clone a store/inbox asset as one Model
local function inbox(id: number): Model
	local f = I:FindFirstChild(tostring(id))
	assert(f, "missing W3Inbox/" .. id)
	local m = Instance.new("Model")
	m.Name = tostring(f:GetAttribute("AssetName") or id)
	for _, c in f:GetChildren() do
		if c:IsA("Model") or c:IsA("BasePart") or c:IsA("Folder") then c:Clone().Parent = m end
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	return m
end

-- put a model with its bounding-box bottom centre at pos, turned yaw (radians), scaled
local function put(m: Model, pos: Vector3, yaw: number, scale: number?, parent: Instance?)
	if scale and scale ~= 1 then m:ScaleTo(m:GetScale() * scale) end
	local cf, sz = m:GetBoundingBox()
	m.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, sz.Y / 2, 0))
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0))
	m.Parent = parent or map
	return m
end

-- ground ---------------------------------------------------------------------------------------------------
local base = workspace:FindFirstChild("Baseplate")
if base then
	base.Color = Color3.fromRGB(92, 140, 70); base.Material = Enum.Material.Grass
	for _, t in base:GetChildren() do if t:IsA("Texture") or t:IsA("Decal") then t:Destroy() end end
end
local ground = Instance.new("Model"); ground.Name = "Ground"; ground.Parent = map
part("Courtyard", Vector3.new(800, 2, 560), CFrame.new(0, 1, -20), Color3.fromRGB(226, 224, 218), Enum.Material.Slate, ground)
part("Path", Vector3.new(90, 0.4, 470), CFrame.new(0, 2.2, 25), Color3.fromRGB(240, 238, 232), Enum.Material.Slate, ground)
part("StagePad", Vector3.new(520, 0.4, 60), CFrame.new(0, 2.2, -250), Color3.fromRGB(240, 238, 232), Enum.Material.Slate, ground)
-- ink splats on the floor (flat black discs, like spilled sumi ink)
local rng = Random.new(3)
for i = 1, 14 do
	local x = rng:NextNumber(-330, 330); local z = rng:NextNumber(-200, 200)
	if math.abs(x) < 50 then x += 90 * math.sign(x + 0.01) end
	local d = rng:NextNumber(8, 22)
	local s = part("InkSplat", Vector3.new(0.2, d, d * rng:NextNumber(0.6, 1)), CFrame.new(x, 2.15, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(90)), Color3.fromRGB(20, 20, 24), Enum.Material.SmoothPlastic, ground)
	s.Shape = Enum.PartType.Cylinder; s.CanCollide = false
end

-- castle wall + scroll (Claude's models) ---------------------------------------------------------------------
local WALL_S = 1.25                         -- module = 100 x 381 studs
local WALL_Z = -300
local wall = Instance.new("Model"); wall.Name = "CitadelWall"; wall.Parent = map
for i = -3, 2 do
	local m = A.CitadelWall:Clone()
	m:ScaleTo(WALL_S)
	m:PivotTo(CFrame.new((i + 0.5) * 100, 2, WALL_Z) * CFrame.Angles(0, math.pi, 0))  -- model front -Z -> turn to face the courtyard
	m.Name = "Wall" .. (i + 4)
	m.Parent = wall
end
-- the hanging scroll in front of the middle of the wall
local scroll = A.HangingScroll:Clone()
scroll.Name = "HangingScroll"
scroll:PivotTo(CFrame.new(0, 22, WALL_Z + 36) * CFrame.Angles(0, math.pi, 0))
scroll.Parent = map
-- the erasable board: Workspace.Map.ScrollBoard.Surface (408 x 230 studs = 1020 x 575 px), front = +Z
local BW, BH = 408, 230
local PAPER_Y0 = 22 + 32.5                  -- scroll model: paper window starts 13 units (32.5 studs) above its base
local board = Instance.new("Model"); board.Name = "ScrollBoard"; board.Parent = map
local c = Vector3.new(0, PAPER_Y0 + BH / 2, WALL_Z + 36 - 0.5)
local s = part("Surface", Vector3.new(BW, BH, 0.2), CFrame.lookAt(c, c + Vector3.zAxis, Vector3.yAxis), Color3.fromRGB(246, 243, 234), Enum.Material.SmoothPlastic, board)
part("Backing", Vector3.new(BW + 4, BH + 4, 1), CFrame.new(c - Vector3.new(0, 0, 1)), Color3.fromRGB(230, 226, 214), Enum.Material.SmoothPlastic, board)
table.insert(report, string.format("ScrollBoard %dx%d studs, faces %s, centre %s", BW, BH, tostring(s.CFrame.LookVector), tostring(c)))

-- corner towers (store mesh "Japanese tower", 69 x 172) -------------------------------------------------------
for _, sx in { -1, 1 } do
	local t = inbox(12127172596)
	t.Name = "Tower" .. (sx < 0 and "Left" or "Right")
	put(t, Vector3.new(sx * 355, 2, WALL_Z + 10), 0, 2.45)
end

-- houses down both sides, facing the courtyard ----------------------------------------------------------------
local HOUSES = {
	{ 6090416342, 2.6 }, { 16798025187, 2.0 }, { 6090416342, 2.6 },
}
local zs = { -170, -10, 150 }
for _, sx in { -1, 1 } do
	for k, z in zs do
		local h = inbox(HOUSES[k][1])
		h.Name = "House" .. (sx < 0 and "L" or "R") .. k
		put(h, Vector3.new(sx * 335, 2, z), sx < 0 and math.pi / 2 or -math.pi / 2, HOUSES[k][2])
	end
end

-- sakura trees --------------------------------------------------------------------------------------------
local TREES = { { -250, -215 }, { 250, -215 }, { -235, 75 }, { 235, 75 }, { -200, 215 }, { 200, 215 }, { -235, -90 }, { 235, -90 } }
for i, p in TREES do
	local t = inbox(16014247305)
	t.Name = "Sakura" .. i
	put(t, Vector3.new(p[1], 2, p[2]), rng:NextNumber(0, 6.28), 1.3)
end

-- torii at the entrance + lanterns along the path ---------------------------------------------------------------
local torii = inbox(15688656339)
torii.Name = "Torii"
put(torii, Vector3.new(0, 2, 235), 0, 2.6)
for z = -180, 180, 60 do
	for _, sx in { -1, 1 } do
		local l = inbox(12521854808)
		l.Name = "Lantern"
		put(l, Vector3.new(sx * 58, 2.4, z), 0, 2.2)
	end
end

-- giant sumi INK STICKS (Claude's stud-voxel model W3Assets.InkStick, 110528836474859), standing and lying round the
-- courtyard; climbable: each gets one invisible box collider (the mesh itself does not collide)
local sticks = Instance.new("Model"); sticks.Name = "InkSticks"; sticks.Parent = map
local STICKS = { -- x, z, yaw (deg), lying?, lean (deg)
	{ -130, -150, 20, false, 0 }, { 135, -160, 65, true, 0 }, { 160, -40, -25, false, 0 }, { -160, -10, 35, true, 0 },
	{ -110, 60, 10, false, 14 }, { 115, 80, -50, true, 0 }, { -230, -8, 0, false, 0 }, { 232, -8, 90, true, 0 },
}
for i, st in STICKS do
	local m = A.InkStick:Clone()
	m:ScaleTo(1.2)
	local _, sz = m:GetBoundingBox()
	local rot = CFrame.Angles(0, math.rad(st[3]), 0)
	local cf
	if st[4] then -- lying on its back, front panel facing up
		cf = CFrame.new(st[1], 2 + sz.Z / 2, st[2]) * rot * CFrame.Angles(math.rad(90), 0, 0) * CFrame.new(0, -sz.Y / 2, 0)
	else
		cf = CFrame.new(st[1], 2, st[2]) * rot * CFrame.Angles(0, 0, math.rad(st[5]))
	end
	m:PivotTo(cf)
	m.Name = "InkStick" .. i
	local bcf, bsz = m:GetBoundingBox()
	local col = part("Collider", bsz, bcf, Color3.new(), nil, m)
	col.Transparency = 1
	m.Parent = sticks
	-- a puddle of spilled ink at the foot
	local d = math.max(bsz.X, bsz.Z) * 1.4
	local puddle = part("InkPuddle", Vector3.new(0.2, d, d * 0.8), CFrame.new(st[1], 2.15, st[2]) * rot * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(18, 18, 24), Enum.Material.SmoothPlastic, m)
	puddle.Shape = Enum.PartType.Cylinder
	puddle.CanCollide = false
end

-- hub by the entrance: SELL machine + upgrade shop on the right, drone bay + world portals on the left, all facing the
-- path. Templates = ServerStorage.W3Kit (copied from World2 by tools/copy_kit.py); their fronts face -Z there.
local KIT = SS:FindFirstChild("W3Kit")
local function kitPut(name: string, pos: Vector3, yaw: number, parent: Instance, newName: string?)
	local src = KIT and KIT:FindFirstChild(name)
	if not src then
		table.insert(report, "MISSING W3Kit." .. name)
		return nil
	end
	local m = src:Clone()
	local cf, sz = m:GetBoundingBox()
	local bottom = cf.Position - Vector3.new(0, sz.Y / 2, 0)
	local piv = m:GetPivot()
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.new(piv.Position - bottom) * piv.Rotation)
	m.Name = newName or name
	m.Parent = parent
	return m
end
local FACE_LEFT, FACE_RIGHT = math.pi / 2, -math.pi / 2 -- front (-Z) -> -X / +X
kitPut("Compactor", Vector3.new(100, 2, 140), FACE_LEFT, map)
kitPut("Shop", Vector3.new(160, 2, 140), FACE_LEFT, map)
kitPut("Crew", Vector3.new(-105, 2, 140), FACE_RIGHT, map)
local portals = Instance.new("Folder"); portals.Name = "Portals"; portals.Parent = workspace
for _, old in workspace:GetChildren() do
	if old.Name == "WorldPortal" then old:Destroy() end
end
for k, target in { 1, 2 } do
	local p = kitPut("WorldPortal", Vector3.new(-150 - (k - 1) * 40, 2, 140), FACE_RIGHT, workspace, "WorldPortal")
	if p then
		p:SetAttribute("Target", target)
		for _, d in p:GetDescendants() do
			if d:IsA("TextLabel") and d.Text:match("^WORLD %d") then d.Text = "WORLD " .. target .. ": " .. C.WorldNames[target] end
			if d:IsA("ProximityPrompt") then d.ObjectText = "WORLD " .. target .. ": " .. C.WorldNames[target] end
		end
		game:GetService("CollectionService"):AddTag(p, "WorldPortal")
	end
end
portals:Destroy()

-- invisible boundary (keeps players in the courtyard) ------------------------------------------------------------
local walls = Instance.new("Folder"); walls.Name = "Bounds"; walls.Parent = map
for _, b in {
	{ Vector3.new(24, 500, 640), Vector3.new(-412, 250, -20) }, -- thick: boss knock-backs must not push players through
	{ Vector3.new(24, 500, 640), Vector3.new(412, 250, -20) },
	{ Vector3.new(848, 500, 24), Vector3.new(0, 250, 272) },
} do
	local w = part("Bound", b[1], CFrame.new(b[2]), Color3.new(), nil, walls)
	w.Transparency = 1
end

-- sky + light ------------------------------------------------------------------------------------------------
for _, k in Lighting:GetChildren() do if k:IsA("Sky") then k:Destroy() end end
local sky = I:FindFirstChild("126559251795381"):FindFirstChildOfClass("Sky")
if sky then sky:Clone().Parent = Lighting end
Lighting.ClockTime = 14.5
Lighting.Brightness = 2.2

-- spawn ------------------------------------------------------------------------------------------------------
local spawn = workspace:FindFirstChildOfClass("SpawnLocation") or Instance.new("SpawnLocation")
spawn.Anchored = true; spawn.Size = Vector3.new(14, 1, 14); spawn.CFrame = CFrame.new(0, 2.5, 200)
spawn.Transparency = 1; spawn.CanCollide = false
for _, d in spawn:GetChildren() do if d:IsA("Decal") then d:Destroy() end end
spawn.Parent = workspace

map.Parent = workspace
local n = 0
for _, d in map:GetDescendants() do if d:IsA("BasePart") then n += 1 end end
table.insert(report, "Map parts: " .. n)
for _, ch in map:GetChildren() do
	if ch:IsA("Model") then
		local cf, sz = ch:GetBoundingBox()
		table.insert(report, string.format("%s at (%.0f,%.0f,%.0f) size (%.0f,%.0f,%.0f)", ch.Name, cf.X, cf.Y, cf.Z, sz.X, sz.Y, sz.Z))
	end
end
return table.concat(report, "\n")
