-- Eraser drones (Vehicles tab: "Drones" = how many, "DronePower" = ink/s, "DroneBattery" = work seconds).
-- Each drone loops:
--   dock (Map.Crew.ChargePad) -> fly up to CRUISE_Y -> fly to an inked spot on the board of the
--   zone its owner is nearest (only zones the owner unlocked) -> hover and erase into its tank ->
--   battery low -> fly back -> tank goes to the Ink Recycler (pays the whole crew) -> recharge -> again.
-- Drones are anchored models moved on the server; ink is erased through BoardServer.DroneApi.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local FLY_SPEED = 30 -- studs per second
local CRUISE_Y = 34 -- flight height between the dock and the boards (clears fences, gates, shop)
local ERASE_TICK = 0.3 -- seconds between erase stamps
local BRUSH_PX = 10 -- erase radius in board pixels
local CHARGE_TIME = 4 -- seconds on the pad (unload + recharge)
local SPOT_SEARCH = 40 -- px: look for the next inked spot this close to the last one first
local PROP_SPIN = 25 -- radians per second

local api = script.Parent:WaitForChild("BoardServer"):WaitForChild("DroneApi") :: BindableFunction
local deposit = script.Parent:WaitForChild("CompactorServer"):WaitForChild("Deposit") :: BindableFunction
local source = ServerStorage:WaitForChild("ETBAssets"):WaitForChild("EraserDrone") :: Model
local crew = workspace:WaitForChild("Map"):WaitForChild("Crew")
local dock = crew:WaitForChild("Dock") :: BasePart

local folder = Instance.new("Folder")
folder.Name = "Drones"
folder.Parent = workspace

type Drone = {
	owner: Player,
	index: number,
	model: Model,
	props: { { part: BasePart, offset: CFrame } },
	pos: Vector3,
	yaw: number,
	face: CFrame?, -- fixed facing while working (toward the board)
	workCF: CFrame?, -- where the current work spot is
	path: { Vector3 },
	state: string, -- "charging" | "toWork" | "work" | "toDock" | "idle"
	timer: number,
	battery: number,
	tank: number,
	tankCents: number,
	zoneId: number,
	px: number,
	py: number,
}

local drones: { [Player]: { Drone } } = {}

-- where each drone waits on the pad: two sockets, extra drones stack above
local function dockPos(d: Drone): Vector3
	local slot = (d.index - 1) % 2
	local layer = (d.index - 1) // 2
	local owners = 0
	for p in drones do
		owners += 1
		if p == d.owner then
			break
		end
	end
	local side = if slot == 0 then -2.1 else 2.1
	return dock.CFrame:PointToWorldSpace(Vector3.new(side, 0.1 + layer * 4.5 + (owners - 1) * 9, 0))
end

local function ownerZone(owner: Player): number
	local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best, bestDist = 1, math.huge
	for _, zone in C.Zones do
		local board = C.getBoard(zone.id)
		local open = zone.unlock == nil or Data.level(owner, zone.unlock) >= 1
		if board and open then
			local d = if root then (board.Position - root.Position).Magnitude else zone.id
			if d < bestDist then
				best, bestDist = zone.id, d
			end
		end
	end
	return best
end

local function flyTo(d: Drone, dest: Vector3, direct: boolean?)
	d.face = nil
	if direct then
		d.path = { dest }
	else
		d.path = {
			Vector3.new(d.pos.X, math.max(d.pos.Y, CRUISE_Y), d.pos.Z),
			Vector3.new(dest.X, math.max(dest.Y, CRUISE_Y), dest.Z),
			dest,
		}
	end
end

-- drone pivot (bottom centre) so its eraser pad (2.4 in front, 0.6 up) touches the board spot
local function workCFrame(zoneId: number, world: Vector3): CFrame
	local board = C.getBoard(zoneId) :: BasePart
	local look = board.CFrame.LookVector
	local pos = world + look * 2.7 - Vector3.new(0, 0.6, 0)
	return CFrame.lookAt(pos, pos - Vector3.new(look.X, 0, look.Z))
end

local function goWork(d: Drone, near: boolean?)
	d.zoneId = ownerZone(d.owner)
	local px, py, world
	if near then
		px, py, world = api:Invoke("find", d.zoneId, d.px, d.py, SPOT_SEARCH)
	else
		px, py, world = api:Invoke("find", d.zoneId)
	end
	if not px then
		d.state = "idle" -- board clean or resetting: wait on the pad
		d.timer = 2
		flyTo(d, dockPos(d))
		return
	end
	d.px, d.py = px, py
	local cf = workCFrame(d.zoneId, world)
	flyTo(d, cf.Position, near)
	d.face = if near then cf else nil
	d.state = "toWork"
	d.workCF = cf
end

local function goDock(d: Drone)
	d.state = "toDock"
	flyTo(d, dockPos(d))
end

-- DRONE SKINS (2026-12-01): an equipped Drone cosmetic (Eq_Drone: Chalk Bot, Ink Koi) replaces the drone look, sized to
-- the normal drone (same job, same speed). No propellers to spin on a skin.
local _, SRC_SIZE = source:GetBoundingBox()
local function droneModel(owner: Player): Model
	local item = C.CosmeticById[owner:GetAttribute("Eq_Drone") or ""]
	local cos = RS:FindFirstChild("Cosmetics")
	local skin = item and item.slot == "Drone" and item.model and cos and cos:FindFirstChild(item.model)
	if not skin or not skin:IsA("Model") then
		return source:Clone()
	end
	local m = skin:Clone()
	local _, size = m:GetBoundingBox()
	m:ScaleTo(m:GetScale() * math.max(SRC_SIZE.X, SRC_SIZE.Y, SRC_SIZE.Z) * 1.1 / math.max(size.X, size.Y, size.Z))
	return m
end

local function spawnDrone(owner: Player, index: number): Drone
	local model = droneModel(owner)
	model.Name = owner.Name .. "_Drone" .. index
	local props = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			if p.Name == "Drone_Glow" then
				p.Material = Enum.Material.Neon
			end
		end
	end
	local pivot = model:GetPivot()
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name:match("^Drone_Prop") then
			table.insert(props, { part = p, offset = pivot:ToObjectSpace(p.CFrame) })
		end
	end
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(140, 22)
	tag.StudsOffset = Vector3.new(0, 5, 0)
	tag.MaxDistance = 70
	local text = Instance.new("TextLabel")
	text.Name = "Owner"
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.TextScaled = true
	text.Text = owner.DisplayName .. "'s drone"
	text.TextColor3 = Color3.fromRGB(120, 230, 255)
	text.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	local st = Instance.new("UIStroke") st.Thickness = 2 st.Parent = text
	text.Parent = tag
	tag.Parent = model:FindFirstChild("Drone") or model
	if not tag.Parent:IsA("BasePart") then
		tag.Adornee = model:FindFirstChildWhichIsA("BasePart", true) -- skins have no "Drone" part
	end
	local d: Drone = {
		owner = owner, index = index, model = model, props = props, pos = Vector3.zero, yaw = 0,
		path = {}, state = "charging", timer = 1, battery = 0, tank = 0, tankCents = 0, zoneId = 1, px = 0, py = 0,
	}
	d.pos = dockPos(d)
	model:PivotTo(CFrame.new(d.pos))
	model.Parent = folder
	return d
end

local function syncCount(owner: Player)
	local list = drones[owner]
	if not list then
		return
	end
	local want = Data.level(owner, "Drones") + (if owner:GetAttribute("GP_PlusDrone") == true then 1 else 0)
	while #list < want do
		table.insert(list, spawnDrone(owner, #list + 1))
	end
	while #list > want do
		local d = table.remove(list) :: Drone
		d.model:Destroy()
	end
end

local function arrive(d: Drone)
	if d.state == "toWork" then
		d.state = "work"
		d.face = d.workCF
		d.timer = 0
	elseif d.state == "toDock" then
		if d.tank > 0 then
			deposit:Invoke(d.tank, d.tankCents)
		end
		d.tank, d.tankCents = 0, 0
		d.state = "charging"
		d.timer = CHARGE_TIME
	end
end

local function step(d: Drone, dt: number)
	-- movement along the path
	if #d.path > 0 then
		local target = d.path[1]
		local delta = target - d.pos
		local move = FLY_SPEED * dt
		if delta.Magnitude <= move then
			d.pos = target
			table.remove(d.path, 1)
			if #d.path == 0 then
				arrive(d)
			end
		else
			d.pos += delta.Unit * move
			local flat = Vector3.new(delta.X, 0, delta.Z)
			if flat.Magnitude > 0.5 then
				d.yaw = math.atan2(-flat.X, -flat.Z)
			end
		end
	end

	if d.state ~= "charging" and d.state ~= "idle" then
		d.battery -= dt
	end

	if d.state == "charging" or d.state == "idle" then
		if #d.path == 0 then
			d.timer -= dt
			if d.state == "charging" then
				d.battery = Data.stat(d.owner, "DroneBattery") * math.clamp(1 - d.timer / CHARGE_TIME, 0, 1)
			end
			if d.timer <= 0 then
				d.battery = Data.stat(d.owner, "DroneBattery")
				goWork(d)
			end
		end
	elseif d.state == "work" then
		-- enough battery to fly home? (distance / speed + a little)
		if d.battery <= (d.pos - dock.Position).Magnitude / FLY_SPEED + 2 then
			goDock(d)
			return
		end
		d.timer -= dt
		if d.timer <= 0 then
			d.timer = ERASE_TICK
			local limit = math.max(1, math.floor(Data.stat(d.owner, "DronePower") * ERASE_TICK))
			local n, cents = api:Invoke("erase", d.zoneId, d.px, d.py, math.max(1, BRUSH_PX * C.EraseScale), limit, d.owner)
			if n == nil then
				goDock(d) -- board resetting
			elseif n > 0 then
				d.tank += n
				d.tankCents += cents
			else
				goWork(d, true) -- spot is clean: hop to a nearby one
			end
		end
	elseif d.state == "toWork" or d.state == "toDock" then
		if d.state == "toWork" and d.battery <= 0 then
			goDock(d)
		end
	end
end

local clock = 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	for _, list in drones do
		for _, d in list do
			step(d, dt)
			local bob = if #d.path == 0 then math.sin(clock * 3 + d.index) * 0.15 else 0
			local cf = if d.face and #d.path == 0
				then d.face + Vector3.new(0, bob, 0)
				else CFrame.new(d.pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, d.yaw, 0)
			d.model:PivotTo(cf)
			local spin = CFrame.Angles(0, clock * PROP_SPIN, 0)
			for _, p in d.props do
				p.part.CFrame = cf * p.offset * spin
			end
		end
	end
end)

local function setup(player: Player)
	drones[player] = {}
	player:GetAttributeChangedSignal("Drones"):Connect(function()
		syncCount(player)
	end)
	player:GetAttributeChangedSignal("GP_PlusDrone"):Connect(function()
		syncCount(player)
	end)
	player:GetAttributeChangedSignal("Eq_Drone"):Connect(function()
		-- new skin: rebuild the drones (they start again from the pad)
		local list = drones[player]
		if not list then
			return
		end
		for _, d in list do
			d.model:Destroy()
		end
		table.clear(list)
		syncCount(player)
	end)
	syncCount(player)
end

Players.PlayerAdded:Connect(setup)
for _, p in Players:GetPlayers() do
	setup(p)
end
Players.PlayerRemoving:Connect(function(p)
	for _, d in drones[p] or {} do
		d.model:Destroy()
	end
	drones[p] = nil
end)
