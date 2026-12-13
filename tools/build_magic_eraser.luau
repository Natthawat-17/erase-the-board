-- MAGIC ERASER tool model (designed + built from parts by Claude, no assets). Run in Edit in World 1 AND World 2:
-- makes ReplicatedStorage.ToolModels.MagicEraser (ToolServer turns it into the Tool, the shop shows it as the picture).
-- Layout (model space): a gold wand along +Y (the biggest part = the tool Handle), a pink eraser block on top with a
-- cream sleeve, glowing teal rune strips and a teal crystal tip. ToolServer GRIPS.MagicEraser holds the lower wand with
-- the top (eraser) pointing forward at the board.
local folder = game.ReplicatedStorage:FindFirstChild("ToolModels")
assert(folder, "ReplicatedStorage.ToolModels missing")
local old = folder:FindFirstChild("MagicEraser")
if old then
	old:Destroy()
end

local PINK = Color3.fromRGB(255, 140, 180)
local CREAM = Color3.fromRGB(255, 236, 206)
local GOLD = Color3.fromRGB(240, 185, 60)
local TEAL = Color3.fromRGB(70, 240, 225)

local m = Instance.new("Model")
m.Name = "MagicEraser"
local function part(name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = m
	return p
end

-- wand (Handle: the biggest part, its centre = model origin)
part("Wand", Vector3.new(0.42, 3.2, 0.42), CFrame.new(0, 0, 0), GOLD, Enum.Material.Metal)
part("Pommel", Vector3.new(0.7, 0.7, 0.7), CFrame.new(0, -1.75, 0), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
part("GripWrap", Vector3.new(0.5, 1.1, 0.5), CFrame.new(0, -0.9, 0), Color3.fromRGB(120, 60, 160), Enum.Material.Fabric)
part("Collar", Vector3.new(0.9, 0.3, 0.9), CFrame.new(0, 1.6, 0), GOLD, Enum.Material.Metal)
-- eraser head
part("Eraser", Vector3.new(1.35, 1.6, 1.0), CFrame.new(0, 2.55, 0), PINK, Enum.Material.SmoothPlastic)
part("Sleeve", Vector3.new(1.42, 0.65, 1.07), CFrame.new(0, 2.05, 0), CREAM, Enum.Material.SmoothPlastic)
for _, s in { -1, 1 } do
	-- glowing rune strips on both faces of the sleeve
	part("Rune", Vector3.new(0.9, 0.12, 0.05), CFrame.new(0, 2.1, s * 0.56), TEAL, Enum.Material.Neon)
	part("Rune", Vector3.new(0.12, 0.4, 0.05), CFrame.new(-0.25, 2.05, s * 0.56), TEAL, Enum.Material.Neon)
	part("Rune", Vector3.new(0.12, 0.4, 0.05), CFrame.new(0.3, 2.05, s * 0.56), TEAL, Enum.Material.Neon)
	-- gold prongs holding the crystal
	part("Prong", Vector3.new(0.12, 0.5, 0.12), CFrame.new(s * 0.32, 3.45, 0) * CFrame.Angles(0, 0, s * math.rad(-20)), GOLD, Enum.Material.Metal)
end
local crystal = part("Crystal", Vector3.new(0.55, 0.8, 0.55), CFrame.new(0, 3.65, 0) * CFrame.Angles(0, math.rad(45), 0), TEAL, Enum.Material.Neon)
local light = Instance.new("PointLight")
light.Color = TEAL
light.Range = 8
light.Brightness = 1.5
light.Parent = crystal
local sparkle = Instance.new("ParticleEmitter")
sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
sparkle.Color = ColorSequence.new(TEAL, Color3.fromRGB(255, 255, 255))
sparkle.LightEmission = 1
sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
sparkle.Lifetime = NumberRange.new(0.6, 1)
sparkle.Rate = 6
sparkle.Speed = NumberRange.new(0.5, 1.5)
sparkle.SpreadAngle = Vector2.new(180, 180)
sparkle.Parent = crystal

m.PrimaryPart = m.Wand
m.Parent = folder
local biggest, size = nil, 0
for _, p in m:GetChildren() do
	if p:IsA("BasePart") and p.Size.Magnitude > size then
		biggest, size = p.Name, p.Size.Magnitude
	end
end
return "MagicEraser built, " .. #m:GetChildren() .. " parts, handle = " .. biggest
