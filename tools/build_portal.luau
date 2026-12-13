-- WORLD PORTAL (made by Claude from parts, no assets). Run in Edit in World 1 or World 2; safe to run again.
--   World 1 (the classroom): a purple portal to WORLD 2 against the back wall, facing the board.
--   World 2 (the library)  : a teal portal back to WORLD 1 by the entrance, right of the aisle.
-- Workspace.WorldPortal: tagged "WorldPortal", attribute Target = world number. TravelServer handles the prompt
-- (World 2 needs World2Unlocked); PortalClient shows the lock / sign text for the local player.
local CollectionService = game:GetService("CollectionService")
-- require a fresh copy: Studio keeps old module results cached between Edit runs
local C = require(game.ReplicatedStorage.Shared.Config:Clone())

local WORLD = C.World
local target = if WORLD == 2 then 1 else 2
local spot = if WORLD == 2 then CFrame.new(80, 0, 186) else CFrame.new(0, 0, 216) -- floor point, front = -Z
local colour = if target == 2 then Color3.fromRGB(160, 70, 240) else Color3.fromRGB(70, 220, 210)
local glow = if target == 2 then Color3.fromRGB(215, 150, 255) else Color3.fromRGB(170, 255, 245)
local FRAME = if WORLD == 2 then Color3.fromRGB(70, 44, 30) else Color3.fromRGB(60, 52, 96)
local GOLD = Color3.fromRGB(240, 180, 60)
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

local old = workspace:FindFirstChild("WorldPortal")
if old then
	old:Destroy()
end
local m = Instance.new("Model")
m.Name = "WorldPortal"
m:SetAttribute("Target", target)

local function part(name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = spot * cf
	p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = m
	return p
end
local function deco(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

local W, H = 16, 22 -- opening
-- base step + pillars + pointed arch
part("Step", Vector3.new(W + 10, 1.2, 10), CFrame.new(0, 0.6, 0), FRAME, Enum.Material.Slate)
deco(part("StepTrim", Vector3.new(W + 10.4, 0.4, 10.4), CFrame.new(0, 1.15, 0), GOLD, Enum.Material.Metal))
for _, s in { -1, 1 } do
	part("Pillar", Vector3.new(3, H + 1, 3), CFrame.new(s * (W / 2 + 1.5), 1.2 + (H + 1) / 2, 0), FRAME, Enum.Material.Slate)
	deco(part("PillarCap", Vector3.new(3.8, 1.2, 3.8), CFrame.new(s * (W / 2 + 1.5), 1.2 + H + 1.4, 0), GOLD, Enum.Material.Metal))
	-- arch beam leaning in to the tip
	local len = math.sqrt((W / 2 + 1.5) ^ 2 + 7 ^ 2)
	local ang = math.atan2(W / 2 + 1.5, 7)
	deco(part("Arch", Vector3.new(2.6, len + 1, 2.6), CFrame.new(s * (W / 2 + 1.5) / 2, 1.2 + H + 2 + 3.5, 0) * CFrame.Angles(0, 0, s * ang), FRAME, Enum.Material.Slate))
	-- crystal on top of each pillar
	local gem = part("Crystal", Vector3.new(1.6, 2.8, 1.6), CFrame.new(s * (W / 2 + 1.5), 1.2 + H + 3.4, 0) * CFrame.Angles(0, math.rad(45), 0), glow, Enum.Material.Neon)
	deco(gem)
end
deco(part("ArchTip", Vector3.new(2, 2, 2), CFrame.new(0, 1.2 + H + 9.5, 0) * CFrame.Angles(0, 0, math.rad(45)), GOLD, Enum.Material.Metal))

-- the swirl: a flat glowing disc + an inner ring, slightly transparent
local disc = part("Swirl", Vector3.new(0.4, H - 1, W - 1), CFrame.new(0, 1.2 + H / 2, 0) * CFrame.Angles(0, math.rad(90), 0), colour, Enum.Material.Neon, Enum.PartType.Cylinder)
disc.Transparency = 0.25
deco(disc)
local inner = part("SwirlCore", Vector3.new(0.5, H * 0.55, W * 0.55), CFrame.new(0, 1.2 + H / 2, 0) * CFrame.Angles(0, math.rad(90), 0), glow, Enum.Material.Neon, Enum.PartType.Cylinder)
inner.Transparency = 0.1
deco(inner)
local sparkles = Instance.new("ParticleEmitter")
sparkles.Name = "Sparkles"
sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
sparkles.Color = ColorSequence.new(glow, colour)
sparkles.LightEmission = 1
sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
sparkles.Lifetime = NumberRange.new(1.2, 2)
sparkles.Rate = 18
sparkles.Speed = NumberRange.new(1, 3)
sparkles.SpreadAngle = Vector2.new(180, 180)
sparkles.Parent = disc
local light = Instance.new("PointLight")
light.Color = colour
light.Range = 30
light.Brightness = 2.5
light.Parent = inner

-- prompt (TravelServer listens)
local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Enter"
prompt.ObjectText = "WORLD " .. target .. ": " .. C.WorldNames[target]
prompt.HoldDuration = 0.6
prompt.MaxActivationDistance = 14
prompt.RequiresLineOfSight = false
prompt.Parent = disc

-- sign above the arch (PortalClient sets Info per player: locked / open)
local sign = part("Sign", Vector3.new(W + 6, 4.6, 0.6), CFrame.new(0, 1.2 + H + 13.5, 0), FRAME, Enum.Material.Wood)
local gui = Instance.new("SurfaceGui")
gui.Name = "SignGui"
gui.Face = Enum.NormalId.Front
gui.PixelsPerStud = 40
gui.LightInfluence = 0
gui.Parent = sign
local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.Size = UDim2.fromScale(1, 0.6)
title.TextScaled = true
title.FontFace = FONT
title.TextColor3 = glow
title.Text = "WORLD " .. target .. ": " .. C.WorldNames[target]
title.Parent = gui
local info = Instance.new("TextLabel")
info.Name = "Info"
info.BackgroundTransparency = 1
info.Position = UDim2.fromScale(0, 0.6)
info.Size = UDim2.fromScale(1, 0.4)
info.TextScaled = true
info.FontFace = FONT
info.TextColor3 = Color3.new(1, 1, 1)
info.Text = if target == 2 then "Beat DOODLE REX to open" else "Back to the classroom"
info.Parent = gui
-- the sign hangs from the arch tip
deco(part("SignChainL", Vector3.new(0.3, 2.2, 0.3), CFrame.new(-4, 1.2 + H + 10.6, 0), GOLD, Enum.Material.Metal))
deco(part("SignChainR", Vector3.new(0.3, 2.2, 0.3), CFrame.new(4, 1.2 + H + 10.6, 0), GOLD, Enum.Material.Metal))

m.PrimaryPart = disc
CollectionService:AddTag(m, "WorldPortal")
m.Parent = workspace

-- report anything the portal overlaps
local cf, size = m:GetBoundingBox()
local params = OverlapParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { m }
local hits = {}
for _, h in workspace:GetPartBoundsInBox(cf, size * Vector3.new(1, 1, 1) - Vector3.new(0, 1.5, 0) + Vector3.new(0, 0, 0), params) do
	if h.CanCollide and h.Transparency < 1 and not h:IsA("Terrain") then
		hits[h:GetFullName()] = true
	end
end
local list = {}
for k in hits do
	table.insert(list, k)
end
return "portal to world " .. target .. " at " .. tostring(spot.Position) .. "; overlaps: " .. (if #list > 0 then table.concat(list, ", ") else "none")
