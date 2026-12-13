-- Sets up each player's stats, applies the Sneakers (WalkSpeed) upgrade,
-- and dresses the character with models from ServerStorage.ETBAssets:
--   InkBucket on the right hip (the ink inside rises as Dust fills up to Capacity)
--   Jetpack on the back once the Jetpack upgrade is bought (flames switch on while flying;
--   the flying itself is done by StarterPlayerScripts.JetpackClient)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Data = require(script.Parent.Core.Data)
local C = require(RS.Shared.Config)

local BUCKET_SCALE = 0.55
local JETPACK_SCALE = 0.7

local function applySpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = Data.stat(player, "WalkSpeed")
	end
end

local function getTorso(character: Model): BasePart?
	local torso = character:WaitForChild("UpperTorso", 5) or character:FindFirstChild("Torso")
	return if torso and torso:IsA("BasePart") then torso else nil
end

-- the body the gear hangs on: the avatar torso, or the (bigger) class outfit torso (Outfit sets the OutfitTorso attribute)
local function gearSize(character: Model, torso: BasePart): (number, number, number) -- half width, height, half depth (back)
	local side, height, back = torso.Size.X / 2, torso.Size.Y, torso.Size.Z / 2
	local o, at = character:GetAttribute("OutfitTorso"), character:GetAttribute("OutfitTorsoPos")
	if typeof(o) == "Vector3" and typeof(at) == "Vector3" then
		side = math.max(side, math.abs(at.X) + o.X / 2)
		back = math.max(back, at.Z + o.Z / 2)
	end
	return side, height, back
end

-- clone an asset, put its pivot at torso * offset, weld every part except `skip`
local function mount(character: Model, torso: BasePart, assetName: string, scale: number, offset: CFrame, skip: string?): Model?
	local assets = ServerStorage:FindFirstChild("ETBAssets")
	local source = assets and assets:FindFirstChild(assetName)
	if not source then
		return nil
	end
	local model = source:Clone() :: Model
	model.Name = assetName
	model:ScaleTo(scale)
	model:PivotTo(torso.CFrame * offset)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			if p.Name ~= skip then
				local w = Instance.new("WeldConstraint")
				w.Part0 = torso
				w.Part1 = p
				w.Parent = p
			end
		end
	end
	model.Parent = character
	return model
end

local function attachBucket(player: Player, character: Model, torso: BasePart)
	-- strap side (model +Z) turned toward the body
	local side, height = gearSize(character, torso)
	local offset = CFrame.new(side + 0.35, -height / 2 - 0.75, 0.35) * CFrame.Angles(0, -math.pi / 2, 0)
	local bucket = mount(character, torso, "InkBucket", BUCKET_SCALE, offset, "Bucket_InkFill")
	local fill = bucket and bucket:FindFirstChild("Bucket_InkFill", true) :: BasePart?
	if not fill then
		return
	end
	local full = fill.Size
	local weld = Instance.new("Weld")
	weld.Part0 = torso
	weld.Part1 = fill
	local baseC0 = torso.CFrame:ToObjectSpace(fill.CFrame)
	weld.C0 = baseC0
	weld.Parent = fill
	local function update()
		local frac = math.clamp((player:GetAttribute("Dust") or 0) / math.max(1, Data.stat(player, "Capacity")), 0, 1)
		local h = math.max(0.02, full.Y * frac)
		fill.Size = Vector3.new(full.X, h, full.Z)
		fill.Transparency = if frac <= 0 then 1 else 0
		weld.C0 = baseC0 * CFrame.new(0, -(full.Y - h) / 2, 0)
	end
	local c1 = player:GetAttributeChangedSignal("Dust"):Connect(update)
	local c2 = player:GetAttributeChangedSignal("Capacity"):Connect(update)
	local function stop()
		c1:Disconnect()
		c2:Disconnect()
	end
	character.Destroying:Connect(stop)
	bucket.Destroying:Connect(stop)
	update()
end

local function attachJetpack(player: Player, character: Model)
	if (player:GetAttribute("Jetpack") or 0) < 1 or character:FindFirstChild("Jetpack") then
		return
	end
	local torso = getTorso(character)
	if not torso then
		return
	end
	-- pivot = bottom centre; harness side (model +Z) faces the torso
	local _, height, back = gearSize(character, torso)
	local nozzles: { Vector3 } = {}
	local body: BasePart?
	local skin = C.CosmeticById[player:GetAttribute("Eq_Jetpack") or ""]
	local skinSrc = skin and skin.model and RS:FindFirstChild("Cosmetics") and RS.Cosmetics:FindFirstChild(skin.model)
	local pack: Model?
	if skinSrc and skinSrc:IsA("Model") then
		-- a jetpack skin from the lobby GARAGE (★ Claude): sized to the body, flames from the item's nozzle points
		-- (Config: nozzles = fractions of the model's width / height from its bottom centre)
		local m = skinSrc:Clone()
		m.Name = "Jetpack"
		local _, size = m:GetBoundingBox()
		m:ScaleTo(height * (skin.height or 1.35) / size.Y)
		local cf, s2 = m:GetBoundingBox()
		local want = torso.CFrame * CFrame.new(0, -height / 2 - 0.25 + s2.Y / 2, back + s2.Z / 2 + 0.05) * CFrame.Angles(0, math.pi, 0)
		m:PivotTo(want * cf:ToObjectSpace(m:GetPivot()))
		-- wings (Paper Crane): Model "Wing<L|R>" + its invisible hinge part "Hinge<L|R>"; the wing is welded to the hinge
		-- and the hinge turns on a Motor6D "WingFlap" (CosmeticClient flaps it). Everything else is welded to the torso.
		local function onWing(p: Instance): Instance?
			local a = p.Parent
			while a and a ~= m do
				if a.Name == "WingL" or a.Name == "WingR" then
					return a
				end
				a = a.Parent
			end
			return nil
		end
		local best, bs = nil, 0
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = false
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.Massless = true
				local isHinge = p.Name == "HingeL" or p.Name == "HingeR"
				local wing = onWing(p)
				if not isHinge and not wing then
					local w = Instance.new("WeldConstraint")
					w.Part0 = torso
					w.Part1 = p
					w.Parent = p
					if p.Size.Magnitude > bs then
						best, bs = p, p.Size.Magnitude
					end
				end
			end
		end
		for _, side in { "L", "R" } do
			local wing = m:FindFirstChild("Wing" .. side)
			local hinge = m:FindFirstChild("Hinge" .. side) :: BasePart?
			if wing and hinge and best then
				for _, p in wing:GetDescendants() do
					if p:IsA("BasePart") then
						local w = Instance.new("WeldConstraint")
						w.Part0 = hinge
						w.Part1 = p
						w.Parent = p
					end
				end
				local motor = Instance.new("Motor6D")
				motor.Name = "WingFlap"
				motor.Part0 = best
				motor.Part1 = hinge
				motor.C0 = best.CFrame:ToObjectSpace(hinge.CFrame)
				motor.Parent = hinge
			end
		end
		m.Parent = character
		pack, body = m, best
		local bottom = want * CFrame.new(0, -s2.Y / 2, 0)
		for _, n in skin.nozzles or { Vector2.new(-0.3, 0), Vector2.new(0.3, 0) } do
			table.insert(nozzles, (bottom * CFrame.new(n.X * s2.X, n.Y * s2.Y, 0)).Position)
		end
	else
		pack = mount(character, torso, "Jetpack", JETPACK_SCALE, CFrame.new(0, -height / 2 - 0.25, back + 0.38) * CFrame.Angles(0, math.pi, 0))
		if not pack then
			return -- model not imported yet: flying still works, just nothing on the back
		end
		local glow = pack:FindFirstChild("Jetpack_Glow") :: BasePart?
		if glow then
			glow.Material = Enum.Material.Neon
		end
		body = pack:FindFirstChild("Jetpack") :: BasePart?
		if body then
			for _, side in { -1, 1 } do
				table.insert(nozzles, (body.CFrame * CFrame.new(side * body.Size.X * (1.05 / 3.1), -body.Size.Y / 2, 0)).Position)
			end
		end
	end
	if not body then
		return
	end
	for _, pos in nozzles do
		local att = Instance.new("Attachment")
		att.Name = "Nozzle"
		att.Position = body.CFrame:PointToObjectSpace(pos)
		att.Parent = body
		local fire = Instance.new("ParticleEmitter")
		fire.Name = "Flame"
		fire.Enabled = false
		fire.Texture = "rbxasset://textures/particles/fire_main.dds"
		fire.EmissionDirection = Enum.NormalId.Bottom
		fire.Rate = 75
		fire.Lifetime = NumberRange.new(0.18, 0.32)
		fire.Speed = NumberRange.new(10, 14)
		fire.SpreadAngle = Vector2.new(9, 9)
		fire.LightEmission = 0.85 -- crisp luminous cyan plasma jet (never murky)
		fire.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.45, 0.48),
			NumberSequenceKeypoint.new(1, 0.08),
		})
		fire.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.08),
			NumberSequenceKeypoint.new(0.65, 0.42),
			NumberSequenceKeypoint.new(1, 1),
		})
		fire.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 255, 255)),
			ColorSequenceKeypoint.new(0.32, Color3.fromRGB(64, 238, 255)),
			ColorSequenceKeypoint.new(0.75, Color3.fromRGB(26, 168, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(130, 245, 255)),
		})
		fire.Parent = att

		local spark = Instance.new("ParticleEmitter")
		spark.Name = "JetSpark"
		spark.Enabled = false
		spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		spark.EmissionDirection = Enum.NormalId.Bottom
		spark.Rate = 18
		spark.Lifetime = NumberRange.new(0.22, 0.42)
		spark.Speed = NumberRange.new(11, 16)
		spark.SpreadAngle = Vector2.new(16, 16)
		spark.LightEmission = 1
		spark.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(1, 0),
		})
		spark.Color = ColorSequence.new(Color3.fromRGB(220, 255, 255), Color3.fromRGB(60, 225, 255))
		spark.Parent = att

		if skin and skin.shavings then
			-- pencil shavings tumbling out with the flame (wood, yellow paint, graphite)
			local sh = Instance.new("ParticleEmitter")
			sh.Name = "Shavings"
			sh.Enabled = false
			sh.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			sh.EmissionDirection = Enum.NormalId.Bottom
			sh.Rate = 18
			sh.Lifetime = NumberRange.new(0.5, 0.9)
			sh.Speed = NumberRange.new(5, 9)
			sh.SpreadAngle = Vector2.new(35, 35)
			sh.Acceleration = Vector3.new(0, -25, 0)
			sh.Rotation = NumberRange.new(0, 360)
			sh.RotSpeed = NumberRange.new(-300, 300)
			sh.Size = NumberSequence.new(0.28)
			sh.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(226, 185, 127)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(242, 194, 48)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 70, 80)),
			})
			sh.Parent = att
		end
		local light = Instance.new("PointLight")
		light.Name = "FlameLight"
		light.Enabled = false
		light.Color = Color3.fromRGB(64, 226, 255)
		light.Range = 7
		light.Brightness = 0.75
		light.Parent = att
	end
end

-- JetpackClient tells us when the engine turns on/off so everyone sees the flames
RS.Remotes.Jet.OnServerEvent:Connect(function(player, on)
	local pack = player.Character and player.Character:FindFirstChild("Jetpack")
	if not pack or (player:GetAttribute("Jetpack") or 0) < 1 then
		return
	end
	for _, d in pack:GetDescendants() do
		if d:IsA("ParticleEmitter") or d:IsA("PointLight") then
			d.Enabled = on == true
		end
	end
end)

local function setup(player: Player)
	Data.init(player)
	task.spawn(Data.load, player)
	local function onCharacter(character: Model)
		character:WaitForChild("Humanoid")
		applySpeed(player)
		local torso = getTorso(character)
		if torso then
			attachBucket(player, character, torso)
		end
		attachJetpack(player, character)
		-- the class outfit changes the body size: hang the gear again on the new body
		character:GetAttributeChangedSignal("OutfitTorso"):Connect(function()
			for _, n in { "InkBucket", "Jetpack" } do
				local old = character:FindFirstChild(n)
				if old then
					old:Destroy()
				end
			end
			local t = getTorso(character)
			if t then
				attachBucket(player, character, t)
			end
			attachJetpack(player, character)
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	player:GetAttributeChangedSignal("WalkSpeed"):Connect(function()
		applySpeed(player)
	end)
	player:GetAttributeChangedSignal("Eq_Jetpack"):Connect(function()
		local old = player.Character and player.Character:FindFirstChild("Jetpack")
		if old then
			old:Destroy()
			attachJetpack(player, player.Character)
		end
	end)
	player:GetAttributeChangedSignal("Jetpack"):Connect(function()
		if player.Character then
			attachJetpack(player, player.Character)
		end
	end)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

Players.PlayerAdded:Connect(setup)
for _, p in Players:GetPlayers() do
	setup(p)
end

-- Saving: on leave, every AUTOSAVE seconds, and when the server shuts down
local AUTOSAVE = 120
Players.PlayerRemoving:Connect(function(player)
	Data.save(player, true)
end)
task.spawn(function()
	while true do
		task.wait(AUTOSAVE)
		for _, p in Players:GetPlayers() do
			task.spawn(Data.save, p)
			task.wait(1) -- spread the requests out
		end
	end
end)
game:BindToClose(function()
	local left = 0
	for _, p in Players:GetPlayers() do
		left += 1
		task.spawn(function()
			Data.save(p, true)
			left -= 1
		end)
	end
	local t = os.clock()
	while left > 0 and os.clock() - t < 25 do
		task.wait(0.2)
	end
end)
