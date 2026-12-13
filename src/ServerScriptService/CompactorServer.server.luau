-- Ink Recycler (Map.Compactor): players stand on a SELL pad to empty their ink bucket.
-- SELL pads: Map.Compactor.Pad plus a "Pad" inside each zone (Map.Zone2, Map.Zone3); all feed this machine.
-- Each ink keeps its zone's value (player attribute InkCents), so a block pays what its ink was worth.
-- The machine turns queued ink into ink blocks that ride the belt into the SELL bin.
-- When a block reaches the end, EVERY player in the server gets paid
-- (times their own Sell Value).

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local machine = workspace:WaitForChild("Map"):WaitForChild("Compactor")
local pad: BasePart = machine:WaitForChild("Pad")
local beltStart: BasePart = machine:WaitForChild("BeltStart")
local beltEnd: BasePart = machine:WaitForChild("BeltEnd")
local infoLabel: TextLabel? = machine:FindFirstChild("InfoLabel", true)

local capsules = Instance.new("Folder")
capsules.Name = "Capsules"
capsules.Parent = machine

local queue = 0 -- ink waiting
local queueCents = 0 -- what the waiting ink is worth
local batch = 0 -- ink compacted into the next block
local batchCents = 0
local carry: { [Player]: number } = {} -- fractional cents per player

local function teamRate(): number
	return C.UpgradeById.CompactorSpeed.value(RS:GetAttribute("Team_CompactorSpeed") or 0)
end

local function updateInfo()
	RS:SetAttribute("CompactorQueue", math.floor(queue))
	if infoLabel then
		infoLabel.Text = string.format("WAITING: %s ink\nSPEED: %s ink/s", C.comma(queue), C.comma(teamRate()))
	end
end

local pads: { BasePart } = { pad }
for _, zone in C.Zones do
	local area = workspace.Map:FindFirstChild(zone.model)
	local zonePad = area and area:FindFirstChild("Pad")
	if zone.id ~= 1 and zonePad and zonePad:IsA("BasePart") then
		table.insert(pads, zonePad)
	end
end

-- Near-board SELL pads (2026-12-08, Claude): any part tagged "SellPad" (Map.NearSell) also sells
for _, p in game:GetService("CollectionService"):GetTagged("SellPad") do
	if p:IsA("BasePart") then
		table.insert(pads, p)
	end
end

local function onPad(root: BasePart): boolean
	for _, sellPad in pads do
		local p = sellPad.CFrame:PointToObjectSpace(root.Position)
		if math.abs(p.X) <= sellPad.Size.X / 2 + 1 and math.abs(p.Z) <= sellPad.Size.Z / 2 + 1 and p.Y > -2 and p.Y < 8 then
			return true
		end
	end
	return false
end

local function payout(cents: number)
	local base = cents
	for _, player in Players:GetPlayers() do
		local amount = base * Data.sellMultiplier(player) + (carry[player] or 0)
		local whole = math.floor(amount)
		carry[player] = amount - whole
		if whole > 0 then
			Data.addCents(player, whole)
			RS.Remotes.Notify:FireClient(player, "+" .. C.money(whole), "cash")
		end
	end
end

local blockAsset = game:GetService("ServerStorage"):FindFirstChild("ETBAssets")
blockAsset = blockAsset and blockAsset:FindFirstChild("InkBlock")
local blockMesh: BasePart? = blockAsset and blockAsset:FindFirstChildWhichIsA("BasePart", true)
local binDrop: BasePart? = machine:FindFirstChild("BinDrop") :: BasePart?

local function spawnCapsule(dust: number, cents: number)
	local block: BasePart
	if blockMesh then
		block = blockMesh:Clone()
	else
		block = Instance.new("Part")
		block.Size = Vector3.new(2.4, 2.4, 2.4)
		block.Color = Color3.fromRGB(30, 36, 90)
	end
	block.Name = "InkBlock"
	block.Anchored = true
	block.CanCollide = false
	block.CanQuery = false
	block.CanTouch = false
	block.CFrame = beltStart.CFrame + Vector3.new(0, beltStart.Size.Y / 2 + block.Size.Y / 2, 0)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 30)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 80
	gui.AlwaysOnTop = true -- the price was cut off where the machine stood in front of it
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = C.money(math.floor(cents))
	label.TextScaled = true
	label.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	label.TextColor3 = Color3.fromRGB(120, 255, 90)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	label.Parent = gui
	gui.Parent = block
	block.Parent = capsules

	local target = beltEnd.CFrame + Vector3.new(0, beltEnd.Size.Y / 2 + block.Size.Y / 2, 0)
	local time = (target.Position - block.Position).Magnitude / C.BeltSpeed
	local tween = TweenService:Create(block, TweenInfo.new(time, Enum.EasingStyle.Linear), { CFrame = target })
	tween.Completed:Connect(function()
		payout(cents)
		gui:Destroy()
		if binDrop then -- tumble into the SELL bin
			local fall = TweenService:Create(block, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = binDrop.CFrame * CFrame.Angles(math.rad(math.random(-40, 40)), math.rad(math.random(0, 90)), 0),
			})
			fall.Completed:Connect(function()
				block:Destroy()
			end)
			fall:Play()
		else
			block:Destroy()
		end
	end)
	tween:Play()
end

-- deposit + processing loop
local checkTimer, capsuleTimer, infoTimer = 0, 0, 0
game:GetService("RunService").Heartbeat:Connect(function(dt)
	checkTimer += dt
	if checkTimer >= 0.2 then
		checkTimer = 0
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local dust = player:GetAttribute("Dust") or 0
			if root and dust > 0 and onPad(root) then
				local cents = player:GetAttribute("InkCents") or dust
				player:SetAttribute("Dust", 0)
				player:SetAttribute("InkCents", 0)
				queue += dust
				queueCents += cents
				Data.notify(player, "Sold " .. C.comma(dust) .. " ink!", "info")
				Data.quest(player, "deposit", 1)
			end
		end
	end

	if queue > 0 then
		local step = math.min(queue, teamRate() * dt)
		local stepCents = queueCents * step / queue
		queue -= step
		queueCents -= stepCents
		batch += step
		batchCents += stepCents
	end

	capsuleTimer += dt
	if capsuleTimer >= C.CapsuleInterval then
		capsuleTimer = 0
		local whole = math.floor(batch)
		if whole > 0 then
			local cents = batchCents * whole / batch
			batch -= whole
			batchCents -= cents
			spawnCapsule(whole, cents)
		end
	end

	infoTimer += dt
	if infoTimer >= 0.3 then
		infoTimer = 0
		updateInfo()
	end
end)

Players.PlayerRemoving:Connect(function(p)
	carry[p] = nil
end)

-- DroneServer drops drone ink here: Invoke(ink, cents)
local deposit = Instance.new("BindableFunction")
deposit.Name = "Deposit"
deposit.OnInvoke = function(ink: number, cents: number)
	if ink > 0 then
		queue += ink
		queueCents += cents
	end
	return true
end
deposit.Parent = script
updateInfo()
