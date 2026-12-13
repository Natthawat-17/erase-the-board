-- Class outfits: the player WEARS their class (Class attribute, see Config.Classes).
-- The pieces (ServerStorage.ETBAssets.ClassOutfit, made by tools/export_class_outfits.py + tools/build_outfits.luau) are
-- Out_<ClassId>_<Part>[_Glow] meshes, Part = Head Torso ArmL ArmR LegL LegR, all in class-local coordinates (feet at the
-- origin, facing -Z) with attribute Offset = where the piece sits relative to that origin.
-- apply() hides the avatar's own body, face and accessories, scales the outfit to the avatar's height and welds each piece
-- to the matching R15 limb (so it swings with the animations). R6 avatars are left as they are.
-- Attribute WearOutfit = false (the OUTFIT button in the class window) keeps the player's own avatar.
-- apply() is safe to call again (new class, respawn): the old outfit is removed and the avatar shown first.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local C = require(RS.Shared.Config)

local Outfit = {}

local PALETTE = "rbxassetid://115088728318740" -- tools/export_classes.py (class_palette.png)
local MODEL_HEAD_TOP = 5.25 -- height of the model's head top (hats and hair stick out above it)
local TARGET = {
	Head = "Head", Torso = "UpperTorso", Cape = "UpperTorso", ArmL = "LeftUpperArm", ArmR = "RightUpperArm", LegL = "LeftUpperLeg", LegR = "RightUpperLeg",
}
local FOLDER = "ClassOutfit"
-- 2026-11-26 (user's call): players no longer wear their class. apply() only undresses (so an old outfit comes off);
-- the class statues in the lobby and the class window preview still show the outfits. Set false to bring it back.
local OUTFITS_OFF = true

local token: { [Player]: number } = {}
local warned = false

-- (Old builds swapped the "toolnone" clip for the idle pose; that froze the walk. toolPose(false) only restores characters
-- that still carry the swap. The tool arm is now handled on the client, see OutfitMotionClient.)
local IDLE_CLIP = "http://www.roblox.com/asset/?id=507766388"
local function toolPose(character: Model, wearing: boolean)
	local animate = character:FindFirstChild("Animate")
	local tn = animate and animate:FindFirstChild("toolnone")
	local clip = tn and tn:FindFirstChild("ToolNoneAnim") :: Animation?
	if not clip then
		return
	end
	if wearing then
		if clip:GetAttribute("OrigId") == nil then
			clip:SetAttribute("OrigId", clip.AnimationId)
		end
		clip.AnimationId = IDLE_CLIP
	else
		local orig = clip:GetAttribute("OrigId")
		if orig then
			clip.AnimationId = orig
			clip:SetAttribute("OrigId", nil)
		end
	end
end

-- show the avatar again and remove the outfit
local function undress(character: Model)
	toolPose(character, false)
	local old = character:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	for _, d in character:GetDescendants() do
		local t = d:GetAttribute("OutfitT")
		if t ~= nil then
			(d :: any).Transparency = t
			d:SetAttribute("OutfitT", nil)
		end
	end
end

-- the ink bucket, the jetpack (PlayerServer) and the held cleaning tool are gear, not avatar: they stay visible over the outfit
local function isGear(d: Instance, character: Model): boolean
	local p = d.Parent
	while p and p ~= character do
		if p.Name == "InkBucket" or p.Name == "Jetpack" or p.Name == FOLDER or p.Name == "CosHat" or p:IsA("Tool") then
			return true
		end
		p = p.Parent
	end
	return false
end

local function hideAvatar(character: Model)
	for _, d in character:GetDescendants() do
		if d.Name == "HumanoidRootPart" or isGear(d, character) then
			continue
		end
		if d:IsA("BasePart") or d:IsA("Decal") then
			if d:GetAttribute("OutfitT") == nil then
				d:SetAttribute("OutfitT", (d :: any).Transparency)
			end
			(d :: any).Transparency = 1
		end
	end
end

function Outfit.apply(player: Player)
	token[player] = (token[player] or 0) + 1
	local mine = token[player]
	local character = player.Character
	if not character then
		return
	end
	undress(character)
	character:SetAttribute("OutfitTorso", nil)
	character:SetAttribute("OutfitTorsoPos", nil)
	local id = player:GetAttribute("Class")
	if OUTFITS_OFF or not C.ClassById[id] or player:GetAttribute("WearOutfit") == false then
		return
	end
	local assets = ServerStorage:FindFirstChild("ETBAssets")
	local source = assets and assets:FindFirstChild("ClassOutfit")
	if not source then
		if not warned then
			warned = true
			warn("ERASE THE BOARD: ServerStorage.ETBAssets.ClassOutfit missing: class outfits are off")
		end
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not humanoid or not root or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local limbs = {}
	for part, name in TARGET do
		limbs[part] = character:WaitForChild(name, 5)
	end
	local lFoot, rFoot = character:WaitForChild("LeftFoot", 5), character:WaitForChild("RightFoot", 5)
	if token[player] ~= mine or not character.Parent or not limbs.Head or not lFoot or not rFoot then
		return
	end

	-- rest pose (animations ignored): walk the Motor6D chain from the root
	local motors: { [Instance]: Motor6D } = {}
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") and d.Part1 then
			motors[d.Part1] = d
		end
	end
	local cache: { [Instance]: CFrame } = {}
	local function rest(part: BasePart): CFrame
		if part == root then
			return root.CFrame
		end
		local c = cache[part]
		if c then
			return c
		end
		local m = motors[part]
		local result = if m and m.Part0 then rest(m.Part0) * m.C0 * m.C1:Inverse() else part.CFrame
		cache[part] = result
		return result
	end

	local head = limbs.Head :: BasePart
	local feetY = math.min(rest(lFoot :: BasePart).Position.Y - (lFoot :: BasePart).Size.Y / 2, rest(rFoot :: BasePart).Position.Y - (rFoot :: BasePart).Size.Y / 2)
	local headTop = rest(head).Position.Y + head.Size.Y / 2
	local s = math.clamp((headTop - feetY) / MODEL_HEAD_TOP, 0.5, 2)
	local rootCF = root.CFrame
	local origin = CFrame.new(rootCF.Position.X, feetY, rootCF.Position.Z) * rootCF.Rotation

	local folder = Instance.new("Model")
	folder.Name = FOLDER
	local prefix = "Out_" .. id .. "_"
	for _, piece in source:GetChildren() do
		if not piece:IsA("MeshPart") or piece.Name:sub(1, #prefix) ~= prefix then
			continue
		end
		local partName = piece.Name:sub(#prefix + 1):match("^(%a+)")
		local target = partName and limbs[partName] :: BasePart?
		local offset = piece:GetAttribute("Offset")
		if not target or typeof(offset) ~= "CFrame" then
			continue
		end
		local isGlow = piece.Name:sub(-5) == "_Glow"
		local clone = piece:Clone()
		clone.Size = piece.Size * s
		clone.Anchored = false
		clone.CanCollide = false
		clone.CanQuery = false
		clone.CanTouch = false
		clone.Massless = true
		clone.Material = if isGlow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		clone.TextureID = PALETTE
		local world = origin * CFrame.new(offset.Position * s)
		clone.CFrame = world
		local weld = Instance.new("Weld")
		weld.Part0 = target
		weld.Part1 = clone
		weld.C0 = rest(target):ToObjectSpace(world)
		weld.Parent = clone
		if partName == "Cape" then
			-- swings on the client (OutfitMotionClient): it turns the weld around the top edge, starting from this rest C0
			weld.Name = "SwayWeld"
			clone:SetAttribute("Sway", true)
			clone:SetAttribute("BaseC0", weld.C0)
		end
		clone.Parent = folder
	end
	-- every swinging piece turns around the top edge of the main cape (so the cape emblem stays on the cape)
	local cape = folder:FindFirstChild(prefix .. "Cape")
	local capeWeld = cape and cape:FindFirstChild("SwayWeld") :: Weld?
	if cape and capeWeld then
		local top = (capeWeld.C0 * CFrame.new(0, (cape :: BasePart).Size.Y / 2, 0)).Position
		for _, piece in folder:GetChildren() do
			if piece:GetAttribute("Sway") then
				piece:SetAttribute("SwayPivot", top)
			end
		end
	end
	if token[player] ~= mine or not character.Parent then
		folder:Destroy()
		return
	end
	hideAvatar(character)
	folder.Parent = character
	for _, piece in folder:GetChildren() do
		if piece.Name:match("_Torso$") then
			local ut = character:FindFirstChild("UpperTorso") :: BasePart?
			if ut then
				character:SetAttribute("OutfitTorsoPos", ut.CFrame:ToObjectSpace((piece :: MeshPart).CFrame).Position)
			end
			character:SetAttribute("OutfitTorso", (piece :: MeshPart).Size) -- PlayerServer hangs the bucket / jetpack on it (set last: it triggers the re-hang)
		end
	end
end

-- dress the player now and whenever their class or avatar changes
function Outfit.watch(player: Player)
	local function go()
		task.defer(Outfit.apply, player)
	end
	player.CharacterAppearanceLoaded:Connect(go)
	player:GetAttributeChangedSignal("Class"):Connect(go)
	player:GetAttributeChangedSignal("WearOutfit"):Connect(go)
	if player.Character then
		go()
	end
end

Players.PlayerRemoving:Connect(function(p)
	token[p] = nil
end)

return Outfit
