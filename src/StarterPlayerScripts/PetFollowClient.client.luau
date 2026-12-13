-- CLIENT (Lobby + World 1/2/3): Renders every player's equipped Pet floating smoothly over their right shoulder!
-- Reads Player:GetAttribute("Eq_Pet") (synced via Config.applyPets) and clones ReplicatedStorage.PetModels[pet.model].

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local petModels = RS:WaitForChild("PetModels", 15)
if not petModels then
	return
end

local folder = workspace:FindFirstChild("PetFollowers") :: Folder?
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "PetFollowers"
	folder.Parent = workspace
end

type Follower = {
	player: Player,
	petId: string,
	model: Model,
	pos: Vector3?,
	yaw: number,
	phase: number,
}

local active: { [Player]: Follower } = {}

local function clearFollower(p: Player)
	local f = active[p]
	if f then
		if f.model then
			f.model:Destroy()
		end
		active[p] = nil
	end
end

local function attachSparkles(model: Model, color: Color3)
	local host: BasePart? = nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			if not host and d.Name:lower():find("body") then
				host = d
			end
		end
	end
	if not host then
		host = model:FindFirstChildWhichIsA("BasePart", true)
	end
	if not host then
		return
	end

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "PetSparkle"
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.5, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(0.55, 0.95)
	pe.Rate = 6
	pe.Speed = NumberRange.new(0.6, 1.4)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 0.8
	pe.Parent = host

	local light = Instance.new("PointLight")
	light.Name = "PetGlow"
	light.Color = color
	light.Brightness = 0.65
	light.Range = 7
	light.Parent = host
end

local function syncPlayer(p: Player)
	local petId = p:GetAttribute("Eq_Pet")
	if typeof(petId) ~= "string" or petId == "" then
		clearFollower(p)
		return
	end
	local pet = C.PetById[petId]
	if not pet then
		clearFollower(p)
		return
	end
	local cur = active[p]
	if cur and cur.petId == petId and cur.model and cur.model.Parent then
		return
	end
	clearFollower(p)

	local src = petModels:FindFirstChild(pet.model)
	if not src or not src:IsA("Model") then
		return
	end
	local clone = src:Clone()
	clone.Name = "Pet_" .. p.UserId .. "_" .. pet.id
	local rc = C.Rarities[pet.rarity] or Color3.fromRGB(140, 235, 255)
	attachSparkles(clone, rc)
	clone.Parent = folder

	active[p] = {
		player = p,
		petId = pet.id,
		model = clone,
		pos = nil,
		yaw = 0,
		phase = (p.UserId % 97) * 0.21,
	}
end

local function watchPlayer(p: Player)
	p:GetAttributeChangedSignal("Eq_Pet"):Connect(function()
		syncPlayer(p)
	end)
	p.CharacterAdded:Connect(function()
		local f = active[p]
		if f then
			f.pos = nil
		end
	end)
	syncPlayer(p)
end

Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(clearFollower)
for _, p in Players:GetPlayers() do
	watchPlayer(p)
end

RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	local alpha = 1 - math.exp(-math.min(dt, 0.1) * 7.5)
	local yawAlpha = 1 - math.exp(-math.min(dt, 0.1) * 9.0)

	for p, f in active do
		local char = p.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp or not f.model or not f.model.Parent then
			continue
		end

		local bob = math.sin(now * 3.1 + f.phase) * 0.34
		local targetPos = (hrp.CFrame * CFrame.new(2.7, 1.9 + bob, 2.1)).Position

		local curPos = f.pos
		if not curPos or (targetPos - curPos).Magnitude > 35 then
			curPos = targetPos
		else
			curPos = curPos:Lerp(targetPos, alpha)
		end
		f.pos = curPos

		-- Smooth horizontal yaw facing the player's look direction
		local look = hrp.CFrame.LookVector
		local targetYaw = math.atan2(-look.X, -look.Z)
		local diff = (targetYaw - f.yaw + math.pi) % (2 * math.pi) - math.pi
		f.yaw += diff * yawAlpha

		local swayRoll = math.sin(now * 2.2 + f.phase) * 0.09
		local pitchTilt = math.cos(now * 3.1 + f.phase) * 0.06
		f.model:PivotTo(CFrame.new(curPos) * CFrame.Angles(0, f.yaw, 0) * CFrame.Angles(pitchTilt, 0, swayRoll))
	end
end)
