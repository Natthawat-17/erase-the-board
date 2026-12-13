-- Zone gates (Workspace.Map.Zone2.Gate, Map.Zone3.Gate, built by tools/build_world.luau).
-- Locked: the doors are shut, an invisible "Barrier" blocks the doorway and the prompt sells the zone.
-- Unlocked (player owns the zone's upgrade, see Config.Zones[].unlock): for THIS player only
-- the doors slide open and the barrier stops colliding. Other players still see their own state.
-- The server never trusts this: BoardServer refuses erasing in a zone the player has not bought.

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer

local DOOR_SLIDE = 8 -- studs each door moves sideways when opening

local function setText(gui: Instance?, name: string, text: string)
	local label = gui and gui:FindFirstChild(name, true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function setupGate(zone: C.Zone)
	local map = workspace:WaitForChild("Map")
	local area = map:WaitForChild(zone.model, 30)
	local gate = area and area:WaitForChild("Gate", 30)
	if not gate or not zone.unlock then
		return
	end
	local u = C.UpgradeById[zone.unlock]
	local barrier = gate:WaitForChild("Barrier") :: BasePart
	local prompt = barrier:FindFirstChild("GatePrompt", true) :: ProximityPrompt?
	local sign = gate:FindFirstChild("SignBoard")
	local lock = gate:FindFirstChild("ZoneGate_Lock", true) :: BasePart?

	-- remember where each door part starts and which way it slides
	local pivot = gate:GetPivot()
	local doors: { { part: BasePart, closed: CFrame, open: CFrame } } = {}
	for _, d in gate:GetDescendants() do
		if d:IsA("BasePart") and d.Name:match("^ZoneGate_Door") then
			local side = if pivot:PointToObjectSpace(d.Position).X >= 0 then 1 else -1
			table.insert(doors, { part = d, closed = d.CFrame, open = d.CFrame + pivot.RightVector * side * DOOR_SLIDE })
		end
	end

	local wasOpen: boolean? = nil
	local function update()
		local open = (player:GetAttribute(zone.unlock) or 0) >= 1
		local needs = u.requires and (player:GetAttribute(u.requires) or 0) < 1
		barrier.CanCollide = not open
		if prompt then
			prompt.Enabled = not open
			prompt.ActionText = if needs then "Locked" else "Unlock " .. C.money(C.cost(u, 0))
			prompt.ObjectText = zone.name
		end
		setText(sign, "Title", zone.name)
		setText(sign, "Info", if open then "OPEN" elseif needs then "UNLOCK " .. C.UpgradeById[u.requires].name:upper() .. " FIRST" else C.money(C.cost(u, 0)))
		if lock then
			lock.Transparency = if open then 1 else 0
		end
		if open ~= wasOpen then
			local info = TweenInfo.new(if wasOpen == nil then 0 else 1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			for _, d in doors do
				TweenService:Create(d.part, info, { CFrame = if open then d.open else d.closed }):Play()
			end
			if open and wasOpen == false then
				remotes.LocalNotify:Fire(zone.name .. " unlocked! Ink there is worth x" .. zone.value, "quest")
			end
			wasOpen = open
		end
	end

	if prompt then
		prompt.Triggered:Connect(function()
			local ok, msg = remotes.Buy:InvokeServer(zone.unlock)
			if not ok then
				remotes.LocalNotify:Fire(msg, "warn")
			end
		end)
	end
	player:GetAttributeChangedSignal(zone.unlock):Connect(update)
	if u.requires then
		player:GetAttributeChangedSignal(u.requires):Connect(update)
	end
	player:GetAttributeChangedSignal("Cents"):Connect(update)
	update()
end

for _, zone in C.Zones do
	if zone.unlock then
		task.spawn(setupGate, zone)
	end
end
