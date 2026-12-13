--!nocheck
--[[ Forest Guardian - R6 rig builder (run once in Roblox Studio's Command Bar)

1. Import models/ForestGuardian/roblox/ForestGuardian_Parts.fbx with File > Import 3D
   (Rig General > Rig Type: No Rig, Scale Unit: Stud, keep "Import Only As Model" on).
2. Select the imported Model in the Explorer.
3. Paste this whole file into View > Command Bar and press Enter.

It flattens the parts, builds the standard R6 joints (RootJoint, Neck, shoulders, hips) plus a
"Crown" Motor6D for the crown sway, adds an R6 Humanoid + Animator, sets the hip height, saves
the Idle and Walk KeyframeSequences to ServerStorage.RBX_ANIMSAVES.ForestGuardian (ready to
publish from the Animation Editor) and adds an Animations folder + GuardianAnimate script.
Optional: paste uploaded image ids into TEXTURE_IDS to (re)build the SurfaceAppearances.
]]

local TEXTURE_IDS = {
	Body = { Color = "", Normal = "", Roughness = "" },   -- FG_Body_ColorMap / NormalMap / RoughnessMap
	Crown = { Color = "", Normal = "", Roughness = "" },  -- FG_Crown_*
	Leaves = { Color = "", Normal = "", Roughness = "" }, -- FG_Leaves_*
}

--[[DATA]]

local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")

local model = Selection:Get()[1]
assert(model and model:IsA("Model"), "Select the imported Forest Guardian Model first")
model.Name = "ForestGuardian"

local function find(name)
	local p = model:FindFirstChild(name, true)
	assert(p and p:IsA("BasePart"), "Missing part: " .. name)
	return p
end

local hrp = find("HumanoidRootPart")
local torso, head, crown, leaves = find("Torso"), find("Head"), find("Crown"), find("CrownLeaves")
local larm, rarm, lleg, rleg = find("Left Arm"), find("Right Arm"), find("Left Leg"), find("Right Leg")
local all = { hrp, torso, head, crown, leaves, larm, rarm, lleg, rleg }

for _, p in all do
	p.Parent = model
	for _, j in p:GetChildren() do
		if j:IsA("JointInstance") or j:IsA("WeldConstraint") then
			j:Destroy()
		end
	end
end
for _, c in model:GetChildren() do -- empty containers left by the importer
	if (c:IsA("Model") or c:IsA("Folder")) and #c:GetDescendants() == 0 then
		c:Destroy()
	end
end

-- Joint frames. The HumanoidRootPart box is centred on PIVOTS.HumanoidRootPart, so every joint
-- is placed relative to it (this survives the importer moving the model).
local base = hrp.CFrame
local function pivotCF(name, rot)
	return base * CFrame.new(PIVOTS[name] - PIVOTS.HumanoidRootPart) * rot
end
local ORI = {
	Torso = CFrame.Angles(-math.pi / 2, 0, math.pi),
	Head = CFrame.Angles(-math.pi / 2, 0, math.pi),
	["Right Arm"] = CFrame.Angles(0, math.pi / 2, 0),
	["Left Arm"] = CFrame.Angles(0, -math.pi / 2, 0),
	["Right Leg"] = CFrame.Angles(0, math.pi / 2, 0),
	["Left Leg"] = CFrame.Angles(0, -math.pi / 2, 0),
	Crown = CFrame.new(),
}
local function motor(jointName, p0, p1)
	local cf = pivotCF(p1.Name, ORI[p1.Name])
	local m = Instance.new("Motor6D")
	m.Name = jointName
	m.Part0 = p0
	m.Part1 = p1
	m.C0 = p0.CFrame:ToObjectSpace(cf)
	m.C1 = p1.CFrame:ToObjectSpace(cf)
	m.Parent = p0
	return m
end
motor("RootJoint", hrp, torso)
motor("Neck", torso, head)
motor("Right Shoulder", torso, rarm)
motor("Left Shoulder", torso, larm)
motor("Right Hip", torso, rleg)
motor("Left Hip", torso, lleg)
motor("Crown", head, crown)
local weld = Instance.new("Weld")
weld.Name = "LeavesWeld"
weld.Part0 = crown
weld.Part1 = leaves
weld.C0 = crown.CFrame:ToObjectSpace(leaves.CFrame)
weld.Parent = crown

for _, p in all do
	p.Anchored = false
	p.CanCollide = false
	if p:IsA("MeshPart") then
		pcall(function()
			p.CollisionFidelity = Enum.CollisionFidelity.Box
		end)
	end
end
hrp.Transparency = 1
torso.CanCollide = true
head.CanCollide = true
for _, p in { crown, leaves } do
	p.Massless = true
	p.CanQuery = false
	p.CanTouch = false
end

-- Optional SurfaceAppearances from uploaded ids
local SETS = { Body = { torso, head, larm, rarm, lleg, rleg }, Crown = { crown }, Leaves = { leaves } }
for setName, parts in SETS do
	local ids = TEXTURE_IDS[setName]
	if ids.Color ~= "" then
		for _, p in parts do
			local old = p:FindFirstChildOfClass("SurfaceAppearance")
			if old then
				old:Destroy()
			end
			local sa = Instance.new("SurfaceAppearance")
			sa.ColorMap = ids.Color
			sa.NormalMap = ids.Normal
			sa.RoughnessMap = ids.Roughness
			sa.Parent = p
		end
	end
end

-- Humanoid (R6): RootPart centre = ground + LeftLeg.Size.Y + RootPart.Size.Y / 2 + HipHeight
local hum = model:FindFirstChildOfClass("Humanoid") or Instance.new("Humanoid")
hum.RigType = Enum.HumanoidRigType.R6
hum.WalkSpeed = 4 -- the 24-frame walk covers ~3 studs per cycle; GuardianAnimate scales playback
hum.Parent = model
if not hum:FindFirstChildOfClass("Animator") then
	Instance.new("Animator").Parent = hum
end
model.PrimaryPart = hrp
local groundY = math.min(lleg.Position.Y - lleg.Size.Y / 2, rleg.Position.Y - rleg.Size.Y / 2)
hum.HipHeight = (hrp.Position.Y - groundY) - (lleg.Size.Y + hrp.Size.Y / 2)

-- KeyframeSequences (baked from the brief's formulas, one key per frame at 24 fps)
local TREE = {
	HumanoidRootPart = { "Torso" },
	Torso = { "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" },
	Head = { "Crown" },
}
local function cf(v)
	return CFrame.new(v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12])
end
local function buildKFS(name, kind, priority)
	local kfs = Instance.new("KeyframeSequence")
	kfs.Name = name
	kfs.Loop = true
	kfs.Priority = priority
	for _, fr in ANIM_DATA[kind] do
		local kf = Instance.new("Keyframe")
		kf.Time = fr[1]
		local function pose(pname, parent)
			local p = Instance.new("Pose")
			p.Name = pname
			local v = fr[2][pname]
			p.CFrame = if v then cf(v) else CFrame.new()
			p.EasingStyle = Enum.PoseEasingStyle.Linear
			p.Weight = 1
			p.Parent = parent
			for _, c in TREE[pname] or {} do
				pose(c, p)
			end
		end
		pose("HumanoidRootPart", kf)
		kf.Parent = kfs
	end
	return kfs
end
local saves = ServerStorage:FindFirstChild("RBX_ANIMSAVES") or Instance.new("Model")
saves.Name = "RBX_ANIMSAVES"
saves.Parent = ServerStorage
local slot = saves:FindFirstChild(model.Name)
if slot then
	slot:Destroy()
end
slot = Instance.new("ObjectValue")
slot.Name = model.Name
slot.Value = model
slot.Parent = saves
buildKFS("ForestGuardian_Idle", "Idle", Enum.AnimationPriority.Idle).Parent = slot
buildKFS("ForestGuardian_Walk", "Walk", Enum.AnimationPriority.Movement).Parent = slot

-- Animation objects (paste the published ids) + a small player script
local animFolder = model:FindFirstChild("Animations") or Instance.new("Folder")
animFolder.Name = "Animations"
animFolder.Parent = model
for _, n in { "Idle", "Walk" } do
	local a = animFolder:FindFirstChild(n) or Instance.new("Animation")
	a.Name = n
	a.Parent = animFolder
end
local old = model:FindFirstChild("GuardianAnimate")
if old then
	old:Destroy()
end
local s = Instance.new("Script")
s.Name = "GuardianAnimate"
s.Source = [==[
-- Plays the Forest Guardian Idle / Walk. Paste the published animation ids into
-- Animations.Idle.AnimationId and Animations.Walk.AnimationId (rbxassetid://...).
local model = script.Parent
local hum = model:WaitForChild("Humanoid")
local animator = hum:WaitForChild("Animator")
local folder = model:WaitForChild("Animations")

local function load(name)
	local a = folder:FindFirstChild(name)
	if not a or a.AnimationId == "" then
		warn("ForestGuardian: Animations." .. name .. ".AnimationId is empty - publish the KeyframeSequence first")
		return nil
	end
	local t = animator:LoadAnimation(a)
	t.Looped = true
	return t
end

local idle, walk = load("Idle"), load("Walk")
if idle then
	idle:Play(0.2)
end
hum.Running:Connect(function(speed)
	if not walk then
		return
	end
	if speed > 0.3 then
		if not walk.IsPlaying then
			walk:Play(0.25)
		end
		walk:AdjustSpeed(math.clamp(speed / 3, 0.5, 2)) -- ~3 studs per walk cycle: no foot sliding
	elseif walk.IsPlaying then
		walk:Stop(0.3)
	end
end)
]==]
s.Parent = model

Selection:Set({ model })
print(("ForestGuardian rig ready: HipHeight %.3f, %d parts. KeyframeSequences in ServerStorage.RBX_ANIMSAVES.%s")
	:format(hum.HipHeight, #all, model.Name))
