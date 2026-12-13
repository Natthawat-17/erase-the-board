-- COSMETICS on the character (★ made by Claude), LOBBY and every WORLD. See Config: C.Cosmetics.
-- The item models are ReplicatedStorage.Cosmetics.<item.model> (stud-voxel, made by Claude). An item without a model
-- yet is simply not shown.
--   HAT (attribute Eq_Hat): model "CosHat" welded to the Head, scaled to the head's width and sat on top of it. With a
--   class outfit on it sits on the outfit's head piece instead (Outfit keeps CosHat visible: it is gear, not avatar).
-- Re-done when the hat changes, on respawn and when the class outfit is put on or taken off.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)

local folder = RS:WaitForChild("Cosmetics", 30)
local token: { [Player]: number } = {}

local HAT_WIDTH = 1.05 -- x the head's width
local HAT_SINK = 0.18 -- x the hat's height pushed down over the head

-- the visible head: the class outfit's head piece when one is worn, else the avatar's Head
local function headBox(character: Model, head: BasePart): (Vector3, number)
	local outfit = character:FindFirstChild("ClassOutfit")
	if outfit then
		for _, p in outfit:GetChildren() do
			if p:IsA("BasePart") and p.Name:match("_Head$") then
				return p.Position + Vector3.new(0, p.Size.Y / 2, 0), math.max(p.Size.X, p.Size.Z) * 0.8
			end
		end
	end
	return head.Position + Vector3.new(0, head.Size.Y / 2, 0), head.Size.X
end

local function wearHat(player: Player)
	token[player] = (token[player] or 0) + 1
	local mine = token[player]
	task.wait(0.3) -- let Outfit finish (it is deferred too)
	if token[player] ~= mine then
		return
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not character or not head then
		return
	end
	local old = character:FindFirstChild("CosHat")
	if old then
		old:Destroy()
	end
	local item = C.CosmeticById[player:GetAttribute("Eq_Hat") or ""]
	local src = item and item.model and folder and folder:FindFirstChild(item.model)
	if not src or not src:IsA("Model") then
		return
	end
	local hat = src:Clone()
	hat.Name = "CosHat"
	-- an optional invisible "Fit" box marks the part that sits on the head (Group Cap: the crown, not the brim)
	local function box(): (CFrame, Vector3)
		local fit = hat:FindFirstChild("Fit")
		if fit and fit:IsA("BasePart") then
			return fit.CFrame, fit.Size
		end
		return hat:GetBoundingBox()
	end
	local _, size = box()
	local top, width = headBox(character, head)
	hat:ScaleTo(hat:GetScale() * width * HAT_WIDTH / math.max(size.X, size.Z))
	local cf, s2 = box()
	-- the hat faces the way the head faces, its bottom just under the head top
	local want = CFrame.new(top + Vector3.new(0, s2.Y / 2 - s2.Y * HAT_SINK, 0)) * head.CFrame.Rotation
	hat:PivotTo(want * cf:ToObjectSpace(hat:GetPivot()))
	for _, p in hat:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = head
			w.Part1 = p
			w.Parent = p
		end
	end
	hat.Parent = character
end

local function watch(player: Player)
	local function go()
		task.spawn(wearHat, player)
	end
	player:GetAttributeChangedSignal("Eq_Hat"):Connect(go)
	local function onCharacter(character: Model)
		go()
		character.ChildAdded:Connect(function(c)
			if c.Name == "ClassOutfit" then
				go()
			end
		end)
		character.ChildRemoved:Connect(function(c)
			if c.Name == "ClassOutfit" then
				go()
			end
		end)
	end
	player.CharacterAppearanceLoaded:Connect(go)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end
-- EFFECTS (2026-12-01, no model): Eq_Effect -> particles on the character.
--   ChalkDust  (Rainbow Chalk Dust): rainbow chalk puffs from the feet while moving.
--   GoldSparkle: gold glitter stars floating round the body all the time.
local function wearEffect(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local old = root:FindFirstChild("CosEffect")
	if old then
		old:Destroy()
	end
	local id = player:GetAttribute("Eq_Effect") or ""
	if id ~= "ChalkDust" and id ~= "GoldSparkle" then
		return
	end
	local a = Instance.new("Attachment")
	a.Name = "CosEffect"
	local e = Instance.new("ParticleEmitter")
	e.Name = "Fx"
	if id == "ChalkDust" then
		a.Position = Vector3.new(0, -2.8, 0)
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 70)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 230, 120)), ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 170, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 110, 255)),
		})
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.4) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.6, 1)
		e.Rate = 18
		e.Speed = NumberRange.new(1, 3)
		e.SpreadAngle = Vector2.new(60, 60)
		e.Acceleration = Vector3.new(0, 1.5, 0)
		e.Enabled = false -- on while moving (loop below)
		a:SetAttribute("MovingOnly", true)
	else
		a.Position = Vector3.new(0, 0.5, 0)
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 225, 90), Color3.fromRGB(255, 170, 30))
		e.LightEmission = 1
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(1, 0) })
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Rate = 10
		e.Speed = NumberRange.new(0.5, 1.5)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-90, 90)
	end
	e.Parent = a
	a.Parent = root
end
task.spawn(function()
	while true do
		task.wait(0.2)
		for _, p in Players:GetPlayers() do
			local character = p.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local a = root and root:FindFirstChild("CosEffect")
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			if a and hum and a:GetAttribute("MovingOnly") then
				local fx = a:FindFirstChild("Fx") :: ParticleEmitter?
				if fx then
					fx.Enabled = hum.MoveDirection.Magnitude > 0.1
				end
			end
		end
	end
end)
local function watchEffect(player: Player)
	player:GetAttributeChangedSignal("Eq_Effect"):Connect(function()
		wearEffect(player)
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		wearEffect(player)
	end)
	if player.Character then
		task.spawn(wearEffect, player)
	end
end
Players.PlayerAdded:Connect(watchEffect)
for _, p in Players:GetPlayers() do
	watchEffect(p)
end

Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do
	watch(p)
end
Players.PlayerRemoving:Connect(function(p)
	token[p] = nil
end)
