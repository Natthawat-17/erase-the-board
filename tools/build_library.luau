-- WORLD2 (Edit): Haunted Library shell, built from parts by Claude (no assets).
-- Hall 600 (X) x 400 (Z) x 250 high, floor top at y = 0. Entrance / spawn at +Z, the giant-book stage at -Z.
-- Everything lives in Workspace.Library and is rebuilt on every run. Creator Store props and the giant book come later.
local W, D, H = 600, 400, 250
local WALL = 6

local C = {
	floor = Color3.fromRGB(122, 74, 44),
	floorDark = Color3.fromRGB(92, 54, 32),
	wall = Color3.fromRGB(38, 34, 78),
	wallDark = Color3.fromRGB(26, 22, 56),
	trim = Color3.fromRGB(70, 52, 120),
	wood = Color3.fromRGB(110, 64, 36),
	glass = Color3.fromRGB(60, 90, 170),
	moon = Color3.fromRGB(230, 240, 255),
	purple = Color3.fromRGB(150, 70, 230),
	banner = Color3.fromRGB(120, 40, 150),
	gold = Color3.fromRGB(240, 180, 60),
	stage = Color3.fromRGB(64, 56, 110),
}

local old = workspace:FindFirstChild("Library")
if old then
	old:Destroy()
end
for _, n in { "Baseplate" } do
	local p = workspace:FindFirstChild(n)
	if p then
		p:Destroy()
	end
end

local root = Instance.new("Folder")
root.Name = "Library"
root.Parent = workspace

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function deco(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

-- room ----------------------------------------------------------------------------------------------------------------
local room = folder("Room")
part(room, "Floor", Vector3.new(W, 4, D), CFrame.new(0, -2, 0), C.floor, Enum.Material.WoodPlanks)
part(room, "Ceiling", Vector3.new(W, 4, D), CFrame.new(0, H + 2, 0), C.wallDark, Enum.Material.Slate)
part(room, "WallBack", Vector3.new(W, H, WALL), CFrame.new(0, H / 2, -D / 2 - WALL / 2), C.wall, Enum.Material.Slate)
part(room, "WallFront", Vector3.new(W, H, WALL), CFrame.new(0, H / 2, D / 2 + WALL / 2), C.wall, Enum.Material.Slate)
part(room, "WallLeft", Vector3.new(WALL, H, D), CFrame.new(-W / 2 - WALL / 2, H / 2, 0), C.wall, Enum.Material.Slate)
part(room, "WallRight", Vector3.new(WALL, H, D), CFrame.new(W / 2 + WALL / 2, H / 2, 0), C.wall, Enum.Material.Slate)

-- skirting + mid trims on the long walls
for _, side in { -1, 1 } do
	local x = side * (W / 2 - 1)
	part(room, "Skirt", Vector3.new(2, 6, D), CFrame.new(x, 3, 0), C.wallDark, Enum.Material.Wood)
	deco(part(room, "Trim", Vector3.new(1.5, 3, D), CFrame.new(x, 120, 0), C.trim, Enum.Material.SmoothPlastic))
end
part(room, "SkirtBack", Vector3.new(W, 6, 2), CFrame.new(0, 3, -D / 2 + 1), C.wallDark, Enum.Material.Wood)
part(room, "SkirtFront", Vector3.new(W, 6, 2), CFrame.new(0, 3, D / 2 - 1), C.wallDark, Enum.Material.Wood)

-- pillars along the long walls, with ceiling ribs between them
local pillars = folder("Pillars")
for i = 0, 6 do
	local z = -D / 2 + 30 + i * ((D - 60) / 6)
	for _, side in { -1, 1 } do
		local x = side * (W / 2 - 6)
		part(pillars, "Pillar", Vector3.new(12, H, 12), CFrame.new(x, H / 2, z), C.wallDark, Enum.Material.Slate)
		part(pillars, "Base", Vector3.new(16, 8, 16), CFrame.new(x, 4, z), C.trim, Enum.Material.Slate)
		deco(part(pillars, "Cap", Vector3.new(16, 6, 16), CFrame.new(x, H - 3, z), C.trim, Enum.Material.Slate))
		-- warm wall sconces (candle glow) on the room side of every pillar, low and high
		for _, y in { 22, 90 } do
			local face = CFrame.new(x - side * 7, y, z)
			deco(part(pillars, "Sconce", Vector3.new(2, 2, 4), face, C.gold, Enum.Material.Metal))
			local flame = part(pillars, "Flame", Vector3.new(1.4, 2.6, 1.4), face * CFrame.new(-side * 0.6, 2.2, 0), Color3.fromRGB(255, 170, 70), Enum.Material.Neon)
			deco(flame)
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 160, 80)
			l.Range = if y < 50 then 40 else 50
			l.Brightness = 2
			l.Shadows = false
			l.Parent = flame
		end
	end
	deco(part(pillars, "Rib", Vector3.new(W, 6, 6), CFrame.new(0, H - 3, z), C.trim, Enum.Material.Slate))
end

-- gothic windows on the back wall (behind the book) and on the long walls --------------------------------------------
local windows = folder("Windows")
local function window(cf: CFrame, w: number, h: number)
	-- cf = centre of the window opening on the wall face, looking into the room
	local m = Instance.new("Model")
	m.Name = "GothicWindow"
	m.Parent = windows
	local glass = part(m, "Glass", Vector3.new(w, h, 0.6), cf, C.glass, Enum.Material.Neon)
	glass.Transparency = 0.25
	deco(glass)
	-- pointed arch: two rotated wedge-ish blocks meeting at the top
	local archH = w * 0.55
	for _, s in { -1, 1 } do
		local a = part(m, "Arch", Vector3.new(w * 0.62, 0.6, archH * 1.0), cf * CFrame.new(s * w * 0.2, h / 2 + archH * 0.32, 0) * CFrame.Angles(math.rad(90), 0, math.rad(-s * 32)), C.glass, Enum.Material.Neon)
		a.Transparency = 0.25
		deco(a)
	end
	-- frame
	local f = 2
	deco(part(m, "FrameL", Vector3.new(f, h + archH * 0.4, 1.4), cf * CFrame.new(-w / 2 - f / 2, archH * 0.2, 0.3), C.wood, Enum.Material.Wood))
	deco(part(m, "FrameR", Vector3.new(f, h + archH * 0.4, 1.4), cf * CFrame.new(w / 2 + f / 2, archH * 0.2, 0.3), C.wood, Enum.Material.Wood))
	deco(part(m, "Sill", Vector3.new(w + f * 3, f, 3), cf * CFrame.new(0, -h / 2 - f / 2, 1), C.wood, Enum.Material.Wood))
	-- mullions (the window bars)
	deco(part(m, "BarV", Vector3.new(0.8, h, 1.2), cf * CFrame.new(0, 0, 0.3), C.wallDark, Enum.Material.Metal))
	for k = 1, 3 do
		deco(part(m, "BarH", Vector3.new(w, 0.8, 1.2), cf * CFrame.new(0, -h / 2 + k * h / 4, 0.3), C.wallDark, Enum.Material.Metal))
	end
	return m
end

-- (no windows on the back wall: World 2's grand board covers it)
for i = 0, 3 do
	local z = -D / 2 + 30 + (i + 0.5) * ((D - 60) / 6) * 1.5
	for _, side in { -1, 1 } do
		local x = side * (W / 2 - 0.4)
		window(CFrame.new(x, 150, z) * CFrame.Angles(0, side * math.rad(90), 0), 22, 80)
	end
end

-- banners hanging between the pillars ------------------------------------------------------------------------------
local banners = folder("Banners")
for i = 0, 5 do
	local z = -D / 2 + 30 + (i + 0.5) * ((D - 60) / 6)
	for _, side in { -1, 1 } do
		local x = side * (W / 2 - 2)
		local cf = CFrame.new(x, 205, z) * CFrame.Angles(0, side * math.rad(90), 0)
		deco(part(banners, "Rod", Vector3.new(16, 1, 1), cf * CFrame.new(0, 14, -1.5), C.gold, Enum.Material.Metal))
		deco(part(banners, "Banner", Vector3.new(13, 28, 0.4), cf * CFrame.new(0, 0, -1.2), C.banner, Enum.Material.Fabric))
		for _, s in { -1, 1 } do
			local tip = part(banners, "Tip", Vector3.new(6.5, 6.5, 0.4), cf * CFrame.new(s * 3.25, -14, -1.2) * CFrame.Angles(0, 0, math.rad(45)), C.banner, Enum.Material.Fabric)
			deco(tip)
		end
		deco(part(banners, "Stripe", Vector3.new(13.2, 1.5, 0.5), cf * CFrame.new(0, 9, -1.2), C.gold, Enum.Material.SmoothPlastic))
	end
end

-- centre aisle: raised walkway with railings, stairs up to the book stage ----------------------------------------------
local aisle = folder("Aisle")
local AW = 60 -- walkway width
local aisleZ0, aisleZ1 = D / 2 - 40, -D / 2 + 10 + 135 + 21 -- from the entrance to the stage stairs (stage depth + steps)
local aisleLen = aisleZ0 - aisleZ1
part(aisle, "Walkway", Vector3.new(AW, 2, aisleLen), CFrame.new(0, 1, (aisleZ0 + aisleZ1) / 2), C.floorDark, Enum.Material.WoodPlanks)
for _, side in { -1, 1 } do
	local x = side * (AW / 2)
	part(aisle, "Edge", Vector3.new(2, 2.4, aisleLen), CFrame.new(x, 1.2, (aisleZ0 + aisleZ1) / 2), C.wood, Enum.Material.Wood)
	deco(part(aisle, "Rail", Vector3.new(1.2, 1.2, aisleLen), CFrame.new(x, 6, (aisleZ0 + aisleZ1) / 2), C.wood, Enum.Material.Wood))
	local n = math.floor(aisleLen / 16)
	for k = 0, n do
		local z = aisleZ0 - k * (aisleLen / n)
		local post = part(aisle, "Post", Vector3.new(2.2, 7, 2.2), CFrame.new(x, 4.5, z), C.wood, Enum.Material.Wood)
		post.CanCollide = k % 3 == 0
		if k % 3 == 0 then
			-- lantern posts with a crystal on top (teal glow like the concept art)
			part(aisle, "LampPost", Vector3.new(3, 10, 3), CFrame.new(x, 5, z), C.wallDark, Enum.Material.Slate)
			local gem = part(aisle, "Crystal", Vector3.new(2.4, 4, 2.4), CFrame.new(x, 12.5, z) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(80, 240, 220), Enum.Material.Neon)
			deco(gem)
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(80, 240, 220)
			l.Range = 18
			l.Brightness = 1.2
			l.Parent = gem
		end
	end
end

-- stage for the giant book (the book itself is a separate model, later)
local stage = folder("Stage")
local SW, SD, SH = 220, 135, 14
local stageZ = -D / 2 + 10 + SD / 2
part(stage, "Platform", Vector3.new(SW, SH, SD), CFrame.new(0, SH / 2, stageZ), C.stage, Enum.Material.Slate)
deco(part(stage, "PlatformTrim", Vector3.new(SW + 1, 1.5, SD + 1), CFrame.new(0, SH - 0.5, stageZ), C.trim, Enum.Material.SmoothPlastic))
local steps = 7
for k = 1, steps do
	local h = SH * k / steps
	local depth = 3
	local z = stageZ + SD / 2 + (steps - k + 0.5) * depth
	part(stage, "Step", Vector3.new(AW, h, depth), CFrame.new(0, h / 2, z), C.stage, Enum.Material.Slate)
end
-- plinths with crystals along the stage front
for _, x in { -90, -60, 60, 90 } do
	part(stage, "Plinth", Vector3.new(8, 10, 8), CFrame.new(x, SH + 5, stageZ + SD / 2 - 6), C.wallDark, Enum.Material.Slate)
	local gem = part(stage, "Crystal", Vector3.new(4, 7, 4), CFrame.new(x, SH + 14, stageZ + SD / 2 - 6) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(80, 240, 220), Enum.Material.Neon)
	deco(gem)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(80, 240, 220)
	l.Range = 30
	l.Brightness = 1.5
	l.Parent = gem
end
-- giant book template (sculpted by Claude: tools/build_library_models.py -> Open Cloud asset 119507415315936, kept in
-- ServerStorage.LibraryAssets.GiantBook). Only the floating decoration books use it now. The importer drops FBX
-- colours, so they are set here by piece name.
local BOOK_COLORS = {
	Book_Cover = Color3.fromRGB(78, 28, 112),
	Book_Spine = Color3.fromRGB(62, 20, 92),
	Book_Pages = Color3.fromRGB(226, 208, 176), -- page stacks (edges)
	Book_Page = Color3.fromRGB(248, 240, 222),
	Book_Corner = C.gold,
	Book_Ribbon = Color3.fromRGB(200, 40, 100),
}
local template = game:GetService("ServerStorage"):FindFirstChild("LibraryAssets")
template = template and template:FindFirstChild("GiantBook")
local function makeBook(width: number): Model
	local book = template:Clone()
	-- inserted assets arrive with a random yaw; the pages are aligned with the pivot, so drop the pivot's rotation
	book:PivotTo(CFrame.new(book:GetPivot().Position))
	for _, p in book:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			local key = p.Name:gsub("%.%d+$", ""):gsub("[LR]$", "")
			p.Color = BOOK_COLORS[key] or p.Color
			p.Material = if key == "Book_Corner" then Enum.Material.Metal elseif key == "Book_Cover" or key == "Book_Spine" then Enum.Material.Fabric else Enum.Material.SmoothPlastic
		end
	end
	local _, size = book:GetBoundingBox()
	book:ScaleTo(book:GetScale() * (width / math.max(size.X, size.Z)))
	return book
end

-- THE board of World 2 (user's choice): one grand board on the back wall, bigger than World 1's (384 x 116).
-- 408 x 190 studs = 1020 x 475 px (EditableImage max 1024 wide). Frame, backing and lights: parts by Claude.
local BW, BH = 408, 190
local BOARD_Y0 = SH + 4 -- bottom edge, just above the stage top
local BOARD_Z = -D / 2 + 2 -- front face of the backing slab
local boardCF = CFrame.new(0, BOARD_Y0 + BH / 2, BOARD_Z) -- centre of the board face (offsets: +Z = out into the hall)
local grand = Instance.new("Model")
grand.Name = "GrandBoardFrame"
grand.Parent = stage
part(grand, "Backing", Vector3.new(BW, BH, 2), boardCF * CFrame.new(0, 0, -1), Color3.fromRGB(30, 24, 52), Enum.Material.Slate)
local FW, FD = 6, 5 -- frame width / depth
local frameWood = Color3.fromRGB(70, 38, 24)
for _, sy in { -1, 1 } do
	part(grand, "FrameH", Vector3.new(BW + FW * 2, FW, FD), boardCF * CFrame.new(0, sy * (BH + FW) / 2, -2 + FD / 2), frameWood, Enum.Material.Wood)
	deco(part(grand, "TrimH", Vector3.new(BW + 2, 1.2, FD + 0.3), boardCF * CFrame.new(0, sy * (BH / 2 + 0.6), -2 + FD / 2), C.gold, Enum.Material.Metal))
end
for _, sx in { -1, 1 } do
	part(grand, "FrameV", Vector3.new(FW, BH, FD), boardCF * CFrame.new(sx * (BW + FW) / 2, 0, -2 + FD / 2), frameWood, Enum.Material.Wood)
	deco(part(grand, "TrimV", Vector3.new(1.2, BH, FD + 0.3), boardCF * CFrame.new(sx * (BW / 2 + 0.6), 0, -2 + FD / 2), C.gold, Enum.Material.Metal))
	for _, sy in { -1, 1 } do
		deco(part(grand, "CornerCap", Vector3.new(FW + 3, FW + 3, FD + 1), boardCF * CFrame.new(sx * (BW + FW) / 2, sy * (BH + FW) / 2, -2 + FD / 2) * CFrame.Angles(0, 0, math.rad(45)), C.gold, Enum.Material.Metal))
	end
end
-- crest on top: a gold arch with a purple gem
deco(part(grand, "Crest", Vector3.new(60, 10, FD), boardCF * CFrame.new(0, BH / 2 + FW + 5, -2 + FD / 2), frameWood, Enum.Material.Wood))
deco(part(grand, "CrestTrim", Vector3.new(62, 1.5, FD + 0.3), boardCF * CFrame.new(0, BH / 2 + FW + 10, -2 + FD / 2), C.gold, Enum.Material.Metal))
local gem = part(grand, "CrestGem", Vector3.new(9, 9, 3), boardCF * CFrame.new(0, BH / 2 + FW + 5, -2 + FD + 1) * CFrame.Angles(0, 0, math.rad(45)), C.purple, Enum.Material.Neon)
deco(gem)
-- the stage reaches the wall so players can stand right under the board
part(stage, "PlatformBack", Vector3.new(SW, SH, 10), CFrame.new(0, SH / 2, -D / 2 + 5), C.stage, Enum.Material.Slate)
-- soft purple light on the board
for _, x in { -130, 0, 130 } do
	local glow = part(stage, "BoardGlow", Vector3.new(1, 1, 1), boardCF * CFrame.new(x, 0, 40), C.purple, Enum.Material.SmoothPlastic)
	glow.Transparency = 1
	deco(glow)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(190, 150, 255)
	l.Range = 90
	l.Brightness = 1.4
	l.Parent = glow
end

-- bookshelf towers -----------------------------------------------------------------------------------------------------
-- Core + balconies + winding stairs: parts by Claude. Bookcases: Creator Store 15077805709 (template
-- ServerStorage.LibraryAssets.Bookcase), scaled x6 and recoloured to the library palette.
local towers = folder("Towers")
local BOOK_PALETTE = {
	Color3.fromRGB(110, 40, 160), Color3.fromRGB(40, 50, 120), Color3.fromRGB(30, 140, 140), Color3.fromRGB(170, 40, 110),
	Color3.fromRGB(220, 150, 40), Color3.fromRGB(130, 30, 50), Color3.fromRGB(70, 90, 190),
}
local SHELF_WOOD = Color3.fromRGB(96, 54, 34)
local caseTemplate = game:GetService("ServerStorage").LibraryAssets:FindFirstChild("Bookcase")
local CASE_SCALE = 6
local TOWER_H = 180
local CORE = 72 -- core width
local rng = Random.new(7)

local function placeCase(parent: Instance, boxCF: CFrame)
	local m = caseTemplate:Clone()
	m:ScaleTo(CASE_SCALE)
	local cf = m:GetBoundingBox()
	local rel = cf:ToObjectSpace(m:GetPivot())
	m:PivotTo(boxCF * rel)
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CastShadow = false
			if p.Parent and p.Parent.Name == "Book" then
				if p:IsA("UnionOperation") then
					p.UsePartColor = true
					p.Color = BOOK_PALETTE[rng:NextInteger(1, #BOOK_PALETTE)]
				else
					p.Color = Color3.fromRGB(240, 228, 200)
				end
				p.CanCollide = false
				p.CanQuery = false
			else
				if p:IsA("UnionOperation") then
					p.UsePartColor = true
				end
				p.Color = SHELF_WOOD
				p.Material = Enum.Material.Wood
			end
		end
	end
	m.Parent = parent
end

local function tower(name: string, center: Vector3, hiddenSide: Vector3)
	local t = Instance.new("Model")
	t.Name = name
	t.Parent = towers
	local half = CORE / 2
	part(t, "Core", Vector3.new(CORE, TOWER_H, CORE), CFrame.new(center + Vector3.new(0, TOWER_H / 2, 0)), C.wood, Enum.Material.Wood)
	deco(part(t, "Crown", Vector3.new(CORE + 8, 6, CORE + 8), CFrame.new(center + Vector3.new(0, TOWER_H + 3, 0)), C.trim, Enum.Material.Slate))
	-- bookcases on every face that is not against the wall
	local caseW, caseH = 6 * CASE_SCALE, 9 * CASE_SCALE
	local caseD = 2.2 * CASE_SCALE
	for _, face in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		if face:Dot(hiddenSide) > 0.5 then
			continue
		end
		local look = CFrame.lookAt(Vector3.zero, face) -- -Z of this frame points out of the face
		for row = 0, math.floor(TOWER_H / caseH) - 1 do
			for col = 0, 1 do
				local x = (col - 0.5) * caseW
				local y = 2 + row * caseH + caseH / 2
				-- bookcase local +Z (kick board side) faces out of the tower
				local boxCF = CFrame.new(center) * look * CFrame.new(x, y, -(half + caseD / 2)) * CFrame.Angles(0, math.pi, 0)
				placeCase(t, boxCF)
			end
		end
	end
	-- balconies (walkable rings) at 60 / 120 / 180 with a low rail and a gold trim
	local bandIn = half + caseD -- outside the bookcases
	local BW = 12
	for _, h in { 60, 120, TOWER_H } do
		for _, face in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local look = CFrame.lookAt(Vector3.zero, face)
			local len = 2 * (bandIn + BW)
			local cf = CFrame.new(center) * look * CFrame.new(0, h - 1, -(bandIn + BW / 2))
			part(t, "Balcony", Vector3.new(len, 2, BW), cf, C.floorDark, Enum.Material.WoodPlanks)
			deco(part(t, "BalconyTrim", Vector3.new(len, 1, 1), cf * CFrame.new(0, -1.2, -BW / 2), C.gold, Enum.Material.Metal))
			if face:Dot(-hiddenSide) > 0.5 then
				-- the stairs arrive in the middle of this face: leave a 20-stud opening in the rail
				local seg = (len - 20) / 2
				for _, s in { -1, 1 } do
					part(t, "Rail", Vector3.new(seg, 4, 1), cf * CFrame.new(s * (10 + seg / 2), 3, -BW / 2 + 0.5), C.wood, Enum.Material.Wood)
				end
			else
				part(t, "Rail", Vector3.new(len, 4, 1), cf * CFrame.new(0, 3, -BW / 2 + 0.5), C.wood, Enum.Material.Wood)
			end
		end
		-- crystal lamps on the balcony corners
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local c = center + Vector3.new(sx * (bandIn + BW - 1), h + 4, sz * (bandIn + BW - 1))
				local gem = part(t, "Crystal", Vector3.new(2.4, 4, 2.4), CFrame.new(c) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(80, 240, 220), Enum.Material.Neon)
				deco(gem)
				local l = Instance.new("PointLight")
				l.Color = Color3.fromRGB(80, 240, 220)
				l.Range = 24
				l.Brightness = 1.2
				l.Parent = gem
			end
		end
	end
	-- winding stairs outside the balconies: one turn per 60 studs, from the floor to the top balcony
	local R = bandIn + BW + 6 -- stair centre line (half size of the square path)
	local SWD = 12
	local per = 8 * R -- perimeter of the square path
	local stepsPerTurn = 48
	local rise = 60 / stepsPerTurn
	local stepLen = per / stepsPerTurn
	-- start the climb on the face away from the wall so it begins near the aisle
	local startFace = -hiddenSide
	local function pointAt(s: number): (Vector3, Vector3)
		-- walk the square counter-clockwise starting at the middle of startFace
		s = s % per
		local corners = {}
		local out = startFace
		local side = Vector3.yAxis:Cross(out) -- tangent direction
		local p = out * R
		local dirs = { side, -out, -side, out }
		-- first half side, then 3 full sides, then half side
		local legs = { R, 2 * R, 2 * R, 2 * R, R }
		local pos = p
		for i, leg in legs do
			local dir = dirs[((i - 1) % 4) + 1]
			if s <= leg then
				return pos + dir * s, dir
			end
			s -= leg
			pos += dir * leg
		end
		return pos, dirs[1]
	end
	local n = math.floor(TOWER_H / 60 * stepsPerTurn)
	for k = 0, n - 1 do
		local p, dir = pointAt((k + 0.5) * stepLen)
		local y = (k + 1) * rise
		local cf = CFrame.lookAt(center + p + Vector3.new(0, y - 0.6, 0), center + p + dir + Vector3.new(0, y - 0.6, 0))
		part(t, "Step", Vector3.new(SWD, 1.2, stepLen + 0.6), cf, C.wood, Enum.Material.WoodPlanks)
		-- under-structure so the stairs look solid from below
		if k % 2 == 0 then
			deco(part(t, "StepBeam", Vector3.new(1.5, 2.5, stepLen + 0.6), cf * CFrame.new(SWD / 2 - 0.75, -1.8, 0), C.wallDark, Enum.Material.Wood))
		end
		-- outer rail post every 3 steps
		if k % 3 == 0 then
			local post = part(t, "StairPost", Vector3.new(1, 5, 1), cf * CFrame.new(SWD / 2 - 0.5, 3, 0), C.wood, Enum.Material.Wood)
			post.CanCollide = true
		end
	end
	return t
end

if caseTemplate then
	-- only the two front towers (user's choice): back towers would hide the grand board's edges
	local TX = 190
	tower("TowerLeftFront", Vector3.new(-TX, 0, 95), -Vector3.xAxis)
	tower("TowerRightFront", Vector3.new(TX, 0, 95), Vector3.xAxis)
end

-- floating books: smaller copies of the giant book, one beside each tower, tilted toward the aisle --------------------
-- (boards to erase with the jetpack later; attribute Board = FloatN). Glow ring + light by Claude.
local floating = folder("FloatingBooks")
if template then
	local spots = {
		{ name = "Float1", pos = Vector3.new(-200, 110, -30) },
		{ name = "Float2", pos = Vector3.new(-78, 135, 95) },
		{ name = "Float3", pos = Vector3.new(200, 140, -30) },
		{ name = "Float4", pos = Vector3.new(78, 100, 95) },
	}
	for _, s in spots do
		local book = makeBook(50)
		book.Name = s.name
		book:SetAttribute("Board", s.name)
		local side = if s.pos.X < 0 then -1 else 1
		-- pages up, then tip toward the aisle (x = 0) and a little toward the entrance (+Z)
		local target = CFrame.new(s.pos) * CFrame.Angles(0, 0, side * math.rad(38)) * CFrame.Angles(math.rad(12), 0, 0)
		local cf = book:GetBoundingBox()
		book:PivotTo(target * cf:ToObjectSpace(book:GetPivot()))
		for _, p in book:GetDescendants() do
			if p:IsA("BasePart") then
				p.CastShadow = false
			end
		end
		book:SetAttribute("Home", (book:GetBoundingBox())) -- rest pose for LibraryMotion
		book.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		book.Parent = floating
		-- soft purple glow under the book + light
		local glow = part(floating, s.name .. "_Glow", Vector3.new(44, 0.4, 36), target * CFrame.new(0, -3, 0), C.purple, Enum.Material.Neon)
		glow.Transparency = 0.7
		deco(glow)
		local l = Instance.new("PointLight")
		l.Color = C.purple
		l.Range = 40
		l.Brightness = 1.6
		l.Parent = glow
		-- a few loose pages drifting around it
		for k = 1, 3 do
			local a = k * 2.1
			local pg = part(floating, "LoosePage", Vector3.new(5, 0.2, 7), target * CFrame.new(math.cos(a) * 30, math.sin(a * 1.7) * 6, math.sin(a) * 24) * CFrame.Angles(a, a * 0.5, a * 0.3), Color3.fromRGB(248, 240, 222), Enum.Material.SmoothPlastic)
			deco(pg)
		end
	end
end

-- the erasable board: Workspace.Map.GrandBoard.Surface (see Config.WorldZones[2]) -------------------------------------
local map = workspace:FindFirstChild("Map") or Instance.new("Folder")
map.Name = "Map"
map.Parent = workspace
for _, old in map:GetChildren() do
	if old.Name:match("^GiantBookBoard") or old.Name:match("^FloatBoard") or old.Name == "GrandBoard" then
		old:Destroy()
	end
end
local boardReport = {}
-- ONE board (user's choice): Map.GrandBoard on the back wall. Front (look) = +Z toward the hall, local +Y = world up:
-- the same frame as World 1's whiteboard.
do
	local m = Instance.new("Model")
	m.Name = "GrandBoard"
	local s = Instance.new("Part")
	s.Name = "Surface"
	s.Anchored = true
	s.CanCollide = false
	s.CanTouch = false
	s.CanQuery = true
	s.CastShadow = false
	s.Transparency = 1
	s.Size = Vector3.new(BW, BH, 0.2)
	local c = (boardCF * CFrame.new(0, 0, 0.15)).Position
	s.CFrame = CFrame.lookAt(c, c + Vector3.zAxis, Vector3.yAxis)
	s.Parent = m
	m.Parent = map
	table.insert(boardReport, string.format("GrandBoard %dx%d studs = %dx%d px, faces %s", BW, BH, math.floor(BW * 2.5 + 0.5), math.floor(BH * 2.5 + 0.5), tostring(s.CFrame.LookVector)))
end

-- HUB by the entrance: World 1's Map.Compactor (Ink Recycler / SELL pad), Map.Shop (upgrade kiosk) and Map.Crew (drone
-- garage + charge pad + dock), copied into ServerStorage.LibraryAssets and placed here. The scripts need them as
-- Map.<name> (CompactorServer: Pad / BeltStart / BeltEnd, DroneServer: Crew.Dock / ChargePad, ShopClient: Shop).
-- Fronts keep World 1's facing (-Z = toward the board / the book). The entrance strip (z 170..200) is clear of the towers.
local hubReport = {}
local function hub(name: string, centre: Vector3, yaw: number)
	local tpl = game:GetService("ServerStorage").LibraryAssets:FindFirstChild(name)
	local old = map:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	if not tpl then
		table.insert(hubReport, name .. ": template missing")
		return
	end
	local m = tpl:Clone()
	local cf, sz = m:GetBoundingBox()
	local up = Vector3.new(0, sz.Y / 2 - centre.Y, 0)
	local target = CFrame.new(centre + up) * CFrame.Angles(0, math.rad(yaw), 0)
	m:PivotTo(target * CFrame.new(cf.Position):ToObjectSpace(m:GetPivot()))
	m.Parent = map
	-- anything solid in the way?
	local bcf, bsz = m:GetBoundingBox()
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { m, room }
	local hits = {}
	for _, h in workspace:GetPartBoundsInBox(bcf, bsz - Vector3.new(1, 1.5, 1), params) do
		if h.CanCollide and not hits[h.Parent and h.Parent.Name or h.Name] then
			hits[h.Parent and h.Parent.Name or h.Name] = true
		end
	end
	local list = {}
	for k in hits do
		table.insert(list, k)
	end
	table.insert(hubReport, name .. string.format(" at %.0f,%.0f", bcf.X, bcf.Z) .. (if #list > 0 then " overlaps " .. table.concat(list, ",") else " clear"))
end
hub("Compactor", Vector3.new(-80, 0, D / 2 - 12), 0) -- left of the aisle, back to the front wall
hub("Shop", Vector3.new(140, 0, D / 2 - 13), 0) -- right side, past the portal
hub("Crew", Vector3.new(-140, 0, D / 2 - 15), 90) -- left corner, turned so it fits in front of the wall

-- floating candles: Creator Store 1110671555 (one candle, template ServerStorage.LibraryAssets.Candle), scaled x7,
-- scattered (seeded) through the air away from the towers and the floating books -------------------------------------
local candles = folder("Candles")
local candleTemplate = game:GetService("ServerStorage").LibraryAssets:FindFirstChild("Candle")
if candleTemplate then
	local crng = Random.new(21)
	local towerBoxes = {}
	for _, t in towers:GetChildren() do
		local cf, s = t:GetBoundingBox()
		table.insert(towerBoxes, { cf.Position, s / 2 + Vector3.new(10, 10, 10) })
	end
	local bookSpots = {}
	for _, b in floating:GetChildren() do
		if b:IsA("Model") then
			table.insert(bookSpots, (b:GetBoundingBox()).Position)
		end
	end
	local placed, tries = 0, 0
	while placed < 70 and tries < 2000 do
		tries += 1
		local p = Vector3.new(crng:NextNumber(-270, 270), crng:NextNumber(45, 215), crng:NextNumber(-185, 185))
		local ok = true
		for _, b in towerBoxes do
			local d = p - b[1]
			if math.abs(d.X) < b[2].X and math.abs(d.Z) < b[2].Z then
				ok = false
				break
			end
		end
		for _, q in bookSpots do
			if (p - q).Magnitude < 38 then
				ok = false
			end
		end
		if ok then
			placed += 1
			local c = candleTemplate:Clone()
			c:ScaleTo(7)
			-- the store candle is a thin taper: make it 3x chunkier around its own axis (primitive meshes follow Size)
			local axis = c:GetBoundingBox()
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					local l = axis:PointToObjectSpace(d.Position)
					local rot = d.CFrame - d.Position
					d.Size = Vector3.new(d.Size.X * 3, d.Size.Y, d.Size.Z * 3)
					d.CFrame = CFrame.new(axis:PointToWorldSpace(Vector3.new(l.X * 3, l.Y, l.Z * 3))) * rot
				end
			end
			local cf = c:GetBoundingBox()
			c:PivotTo(CFrame.new(p) * CFrame.Angles(0, crng:NextNumber(0, 6.28), 0) * cf:ToObjectSpace(c:GetPivot()))
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
					deco(d)
					if d.Name == "Part" then
						d.Color = Color3.fromRGB(246, 232, 200) -- cream wax
					end
				elseif d:IsA("PointLight") then
					d.Range = 18
					d.Brightness = 1.4
					d.Shadows = false
					-- only every second candle lights the room (keeps the light count down)
					d.Enabled = placed % 2 == 0
				end
			end
			c:SetAttribute("Bob", crng:NextNumber(0, 6.28)) -- phase for LibraryMotion
			c:SetAttribute("Home", (c:GetBoundingBox())) -- rest pose for LibraryMotion
			c.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
			c.Parent = candles
		end
	end
end

-- chain lanterns from the ceiling: built from parts by Claude (store lanterns had hidden scripts) --------------------
local lanterns = folder("Lanterns")
local function lantern(x: number, z: number, drop: number)
	local m = Instance.new("Model")
	m.Name = "ChainLantern"
	m.Parent = lanterns
	local top = H
	local bottom = H - drop
	-- chain: alternating flat links
	local linkLen = 3
	local n = math.floor((drop - 2) / (linkLen - 0.6))
	for k = 0, n - 1 do
		local y = top - 1 - k * (linkLen - 0.6) - linkLen / 2
		local cf = CFrame.new(x, y, z) * CFrame.Angles(0, if k % 2 == 0 then 0 else math.rad(90), 0)
		for _, s in { -1, 1 } do
			deco(part(m, "Link", Vector3.new(0.35, linkLen, 0.35), cf * CFrame.new(s * 0.55, 0, 0), C.wallDark, Enum.Material.Metal))
		end
		deco(part(m, "LinkEnd", Vector3.new(1.45, 0.35, 0.35), cf * CFrame.new(0, linkLen / 2 - 0.2, 0), C.wallDark, Enum.Material.Metal))
	end
	deco(part(m, "CeilingPlate", Vector3.new(5, 1, 5), CFrame.new(x, top - 0.5, z), C.wood, Enum.Material.Wood))
	-- lantern body (about 8 wide, 12 tall)
	local base = CFrame.new(x, bottom - 6, z)
	deco(part(m, "Hook", Vector3.new(2.5, 1.2, 2.5), base * CFrame.new(0, 7, 0), C.wallDark, Enum.Material.Metal))
	-- roof: two crossed wedges' worth of a pyramid made from 4 tilted plates
	for i = 0, 3 do
		local a = i * math.pi / 2
		deco(part(m, "Roof", Vector3.new(9, 0.6, 5.2), base * CFrame.Angles(0, a, 0) * CFrame.new(0, 5, -2.2) * CFrame.Angles(math.rad(35), 0, 0), C.wallDark, Enum.Material.Metal))
	end
	deco(part(m, "RoofRim", Vector3.new(9, 0.8, 9), base * CFrame.new(0, 3.6, 0), C.wallDark, Enum.Material.Metal))
	-- glowing core and glass
	local core = part(m, "Core", Vector3.new(5.6, 6.4, 5.6), base, Color3.fromRGB(255, 170, 60), Enum.Material.Neon)
	deco(core)
	local glass = part(m, "Glass", Vector3.new(6.6, 7, 6.6), base, Color3.fromRGB(255, 210, 140), Enum.Material.Glass)
	glass.Transparency = 0.55
	deco(glass)
	-- corner bars
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			deco(part(m, "Bar", Vector3.new(0.7, 7.4, 0.7), base * CFrame.new(sx * 3.4, 0, sz * 3.4), C.wallDark, Enum.Material.Metal))
		end
	end
	deco(part(m, "Bottom", Vector3.new(7.6, 0.8, 7.6), base * CFrame.new(0, -3.8, 0), C.wallDark, Enum.Material.Metal))
	deco(part(m, "Tip", Vector3.new(2, 2.4, 2), base * CFrame.new(0, -5.2, 0) * CFrame.Angles(0, math.rad(45), 0), C.wallDark, Enum.Material.Metal))
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 165, 80)
	l.Range = 60
	l.Brightness = 2.2
	l.Shadows = true
	l.Parent = core
end
for _, z in { 150, 70, -10 } do
	for _, x in { -45, 45 } do
		lantern(x, z, if z == 70 then 70 else 55)
	end
end
lantern(-75, -130, 85)
lantern(75, -130, 85)

-- spawn ----------------------------------------------------------------------------------------------------------------
local spawn = workspace:FindFirstChildOfClass("SpawnLocation") or Instance.new("SpawnLocation")
spawn.Anchored = true
spawn.Size = Vector3.new(14, 1, 14)
spawn.CFrame = CFrame.new(0, 2.5, D / 2 - 26) * CFrame.Angles(0, 0, 0)
spawn.Color = C.trim
spawn.Material = Enum.Material.Slate
spawn.TopSurface = Enum.SurfaceType.Smooth
local dec = spawn:FindFirstChildOfClass("Decal")
if dec then
	dec:Destroy()
end
spawn.Parent = workspace

-- lighting: night, cool blue ambient, warm candle bloom ------------------------------------------------------------
local L = game:GetService("Lighting")
L.ClockTime = 0
L.Brightness = 2
L.Ambient = Color3.fromRGB(120, 104, 170)
L.OutdoorAmbient = Color3.fromRGB(130, 120, 190)
L.EnvironmentDiffuseScale = 0.4
L.EnvironmentSpecularScale = 0.3
L.FogEnd = 100000
for _, c in L:GetChildren() do
	if c:IsA("DepthOfFieldEffect") or c:IsA("SunRaysEffect") then
		c:Destroy()
	end
end
local atm = L:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere", L)
atm.Density = 0.22
atm.Offset = 0
atm.Color = Color3.fromRGB(90, 80, 170)
atm.Decay = Color3.fromRGB(40, 30, 90)
atm.Glare = 0
atm.Haze = 1.2
local bloom = L:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect", L)
bloom.Intensity = 0.8
bloom.Size = 30
bloom.Threshold = 1.4
local cc = L:FindFirstChild("LibraryGrade") or Instance.new("ColorCorrectionEffect")
cc.Name = "LibraryGrade"
cc.TintColor = Color3.fromRGB(232, 222, 255)
cc.Saturation = 0.15
cc.Contrast = 0.08
cc.Parent = L

local n = 0
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") then
		n += 1
	end
end
local NL = string.char(10)
return "Library shell built: " .. n .. " parts" .. NL .. table.concat(boardReport, NL) .. NL .. table.concat(hubReport, NL)
