-- Cleaner Cart (Vehicles tab, upgrade "CleanerCart").
-- Owners get a "Cleaner Cart" hotbar item. Equip it = ride (the cart model is welded under the
-- character, walk speed goes up, CartClient plays a sitting pose). Unequip = get off.
-- While riding, driving the cart's felt bar up to a board erases a wide band along the bottom of
-- that board into the rider's ink bucket (same bucket, quests and zone value as hand erasing).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local RIDE_SPEED = 34 -- walk speed while riding
local SEAT_RAISE = 2.4 -- extra hip height so the character sits on the seat
local SEAT_BACK = 1.3 -- seat is this far behind the cart's centre
local BAR_FORWARD = 6.6 -- felt bar distance in front of the cart's centre
local TOUCH_DIST = 4 -- how close (studs) the bar must be to the board face
local BAND_PX = 60 -- erase band height from the bottom of the board (pixels; 6 px = 1 stud)
local BAR_RADIUS_PX = 24 -- half the bar width (pixels)
local INK_PER_SECOND = 400
local STRENGTH = 2 -- layers per pass
local TICK = 0.25

local api = script.Parent:WaitForChild("BoardServer"):WaitForChild("DroneApi") :: BindableFunction
local source = ServerStorage:WaitForChild("ETBAssets"):WaitForChild("CleanerCart") :: Model

type Ride = { model: Model, humanoid: Humanoid, root: BasePart, oldHip: number }
local rides: { [Player]: Ride } = {}
local fullWarned: { [Player]: boolean } = {}

local function dismount(player: Player)
	local ride = rides[player]
	if not ride then
		return
	end
	rides[player] = nil
	ride.model:Destroy()
	if ride.humanoid.Parent then
		ride.humanoid.HipHeight = ride.oldHip
		ride.humanoid.WalkSpeed = Data.stat(player, "WalkSpeed")
	end
end

local function mount(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or rides[player] then
		return
	end
	local model = source:Clone()
	model.Name = "RidingCart" -- CartClient looks for this to play the sitting pose
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			if p.Name == "Cart_Glow" then
				p.Material = Enum.Material.Neon
			end
		end
	end
	local oldHip = humanoid.HipHeight
	humanoid.HipHeight = oldHip + SEAT_RAISE
	-- cart sits on the ground under the root, seat under the hips (cart front = -Z = character forward).
	-- Fixed Weld offsets (not WeldConstraints) so the cart stays put while the hip height changes.
	local rel = CFrame.new(0, -(humanoid.HipHeight + root.Size.Y / 2), -SEAT_BACK)
	local pivot = model:GetPivot()
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local w = Instance.new("Weld")
			w.Part0 = root
			w.Part1 = p
			w.C0 = rel * pivot:ToObjectSpace(p.CFrame)
			w.Parent = p
		end
	end
	model:PivotTo(root.CFrame * rel)
	model.Parent = character
	humanoid.WalkSpeed = RIDE_SPEED
	rides[player] = { model = model, humanoid = humanoid, root = root, oldHip = oldHip }
end

local function makeKey(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack or Data.level(player, "CleanerCart") < 1 then
		return
	end
	for _, c in { backpack, player.Character } do
		if c and c:FindFirstChild("Cleaner Cart") then
			return
		end
	end
	local tool = Instance.new("Tool")
	tool.Name = "Cleaner Cart"
	tool.ToolTip = "Ride the cart. Drive into a board to wipe its bottom"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool:SetAttribute("ETBCart", true)
	tool.Equipped:Connect(function()
		mount(player)
	end)
	tool.Unequipped:Connect(function()
		dismount(player)
	end)
	tool.Parent = backpack
end

-- erase loop -------------------------------------------------------------------------
local function eraseTick(player: Player, ride: Ride)
	-- (the model's pivot does not follow welded parts, so measure from the root)
	local groundDrop = ride.humanoid.HipHeight + ride.root.Size.Y / 2
	local barPos = ride.root.CFrame:PointToWorldSpace(Vector3.new(0, 1 - groundDrop, -(SEAT_BACK + BAR_FORWARD)))
	local forward = ride.root.CFrame.LookVector
	for _, zone in C.Zones do
		local board = C.getBoard(zone.id)
		if not board then
			continue
		end
		local p = board.CFrame:PointToObjectSpace(barPos)
		local gap = -(p.Z + board.Size.Z / 2) -- bar distance in front of the board face (negative = pushed into it)
		local rootGap = -(board.CFrame:PointToObjectSpace(ride.root.Position).Z + board.Size.Z / 2)
		local facing = forward:Dot(-board.CFrame.LookVector)
		-- the marker ledge stops the rider ~4.6 studs out, and the bar does not collide, so it
		-- usually pokes into the board: any bar position up to TOUCH_DIST in front counts
		if rootGap <= 0 or rootGap > 15 or gap > TOUCH_DIST or math.abs(p.X) > board.Size.X / 2 + 2 or facing < 0.6 then
			continue
		end
		if zone.unlock and Data.level(player, zone.unlock) < 1 then
			return
		end
		local capacity = Data.stat(player, "Capacity")
		local dust = player:GetAttribute("Dust") or 0
		local space = capacity - dust
		if space <= 0 then
			if not fullWarned[player] then
				fullWarned[player] = true
				Data.notify(player, "Bucket full! Sell it at the SELL pad", "warn")
			end
			return
		end
		fullWarned[player] = false
		local px = math.clamp((0.5 - p.X / board.Size.X) * zone.width, 0, zone.width)
		local bottom = zone.height - 4
		local limit = math.min(space, math.floor(INK_PER_SECOND * C.classMul(player, "CartRate") * TICK))
		local n, cents = api:Invoke("stamp", zone.id, { px, bottom, px, bottom - BAND_PX, BAR_RADIUS_PX * C.EraseScale * C.classMul(player, "CartWidth"), limit, STRENGTH }, player)
		if n and n > 0 then
			player:SetAttribute("Dust", dust + n)
			player:SetAttribute("InkCents", (player:GetAttribute("InkCents") or 0) + cents * C.classMul(player, "InkValue"))
			Data.quest(player, "dust", n)
			if dust + n >= capacity then
				Data.quest(player, "fill")
				fullWarned[player] = true
				Data.notify(player, "Bucket full! Sell it at the SELL pad", "warn")
			end
		end
		return
	end
end

task.spawn(function()
	while true do
		task.wait(TICK)
		for player, ride in rides do
			if not ride.model.Parent or ride.humanoid.Health <= 0 then
				rides[player] = nil
			else
				eraseTick(player, ride)
			end
		end
	end
end)

local function setup(player: Player)
	player.CharacterAdded:Connect(function(character)
		rides[player] = nil
		character:WaitForChild("Humanoid")
		player:WaitForChild("Backpack")
		task.wait(0.2)
		makeKey(player)
	end)
	player:GetAttributeChangedSignal("CleanerCart"):Connect(function()
		if Data.level(player, "CleanerCart") < 1 then
			-- lost the cart (rebirth): get off and take the hotbar item away
			dismount(player)
			for _, c in { player:FindFirstChildOfClass("Backpack"), player.Character } do
				local key = c and c:FindFirstChild("Cleaner Cart")
				if key then
					key:Destroy()
				end
			end
			return
		end
		makeKey(player)
	end)
	if player.Character then
		task.spawn(makeKey, player)
	end
end

Players.PlayerAdded:Connect(setup)
for _, p in Players:GetPlayers() do
	setup(p)
end
Players.PlayerRemoving:Connect(function(p)
	rides[p] = nil
	fullWarned[p] = nil
end)
