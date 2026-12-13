-- Hold mouse / finger on the board while a cleaning tool (Eraser, Sponge, ...) is equipped to erase.
-- Shows a brush ring: white = in reach, red = too far.

local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local erase = RS:WaitForChild("Remotes"):WaitForChild("Erase")
local player = Players.LocalPlayer

-- every zone's writing surface (zones 2/3 may stream in a bit later)
local boards: { [BasePart]: C.Zone } = {}
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local function refreshBoards()
	local list = {}
	for _, zone in C.Zones do
		local b = C.getBoard(zone.id)
		if b then
			boards[b] = zone
			table.insert(list, b)
		end
	end
	params.FilterDescendantsInstances = list
	return #list
end
repeat
	task.wait(0.2)
until refreshBoards() > 0
task.spawn(function()
	while #params.FilterDescendantsInstances < #C.Zones do
		task.wait(2)
		refreshBoards()
	end
end)
local lockedWarned: { [number]: number } = {}

local function stat(id: string): number
	local u = C.UpgradeById[id]
	local level = if u.team then RS:GetAttribute("Team_" .. id) else player:GetAttribute(id)
	return C.classStat(player, id, u.value(level or 0))
end

-- brush ring preview
local ring = Instance.new("Part")
ring.Name = "BrushRing"
ring.Shape = Enum.PartType.Cylinder
ring.Anchored = true
ring.CanCollide = false
ring.CanQuery = false
ring.CanTouch = false
ring.CastShadow = false
ring.Material = Enum.Material.Neon
ring.Transparency = 0.6
ring.Parent = workspace

local held: InputObject? = nil
local last: Vector2? = nil
local lastZone = 0
local elapsed = 0

local function equipped(): boolean
	local character = player.Character
	return C.heldTool(character) ~= nil
end

UIS.InputBegan:Connect(function(io, processed)
	if processed or held then
		return
	end
	if io.UserInputType == Enum.UserInputType.MouseButton1 then
		held = io
		elapsed = math.huge
	end
end)

-- TOUCH (2026-11-29): a finger that starts on a board erases and is SUNK, so Roblox's touch camera does not turn
-- with it (dragging to erase used to swing the camera around). A finger that starts anywhere else passes through
-- and turns the camera as usual; the joystick and buttons are GUI and never reach this.
local CAS = game:GetService("ContextActionService")
local function onBoard(pos: Vector3): boolean
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	local ray = camera:ViewportPointToRay(pos.X, pos.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	local board = hit and hit.Instance :: BasePart
	return hit ~= nil and boards[board] ~= nil and hit.Normal:Dot(board.CFrame.LookVector) >= 0.9
end
CAS:BindActionAtPriority("ETBTouchErase", function(_, state: Enum.UserInputState, io: InputObject)
	if state == Enum.UserInputState.Begin then
		if not held and equipped() and onBoard(io.Position) then
			held = io
			elapsed = math.huge
			return Enum.ContextActionResult.Sink
		end
	elseif held and io == held then
		if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			held = nil
			last = nil
		end
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.ContextActionPriority.High.Value, Enum.UserInputType.Touch)

UIS.InputEnded:Connect(function(io)
	if held and (io == held or (io.UserInputType == Enum.UserInputType.MouseButton1 and held.UserInputType == io.UserInputType)) then
		held = nil
		last = nil
	end
end)

-- local-only player attribute "TouchErasing": a finger is held on a board. JetpackClient then hovers in place
-- (no slow fall), so phone/tablet players can fly up, let go of jump and erase with one finger (2026-11-29)
local touchErasing = false
local function setTouchErasing(on: boolean)
	if on ~= touchErasing then
		touchErasing = on
		player:SetAttribute("TouchErasing", on)
	end
end

RunService.RenderStepped:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not equipped() or not camera then
		setTouchErasing(false)
		ring.Transparency = 1
		last = nil
		return
	end
	local pos = if held and held.UserInputType == Enum.UserInputType.Touch then held.Position else UIS:GetMouseLocation()
	local ray = camera:ViewportPointToRay(pos.X, pos.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	local board = hit and hit.Instance :: BasePart
	local zone = board and boards[board]
	if not hit or not zone or hit.Normal:Dot(board.CFrame.LookVector) < 0.9 then
		setTouchErasing(false)
		ring.Transparency = 1
		last = nil
		return
	end

	local head = player.Character and player.Character:FindFirstChild("Head")
	local toolId = player:GetAttribute("ToolEquipped")
	local inReach = head ~= nil and (hit.Position - head.Position).Magnitude <= stat("Reach") + C.toolStats(toolId).reach
	local radiusStuds = C.brushRadius(stat("BrushSize"), toolId, C.classMul(player, "Radius"), zone) / C.PixelsPerStud
	local full = (player:GetAttribute("Dust") or 0) >= stat("Capacity")
	local locked = zone.unlock ~= nil and (player:GetAttribute(zone.unlock) or 0) < 1
	ring.Size = Vector3.new(0.05, radiusStuds * 2, radiusStuds * 2)
	ring.CFrame = CFrame.lookAt(hit.Position, hit.Position + board.CFrame.LookVector) * CFrame.Angles(0, math.rad(90), 0)
	ring.Color = if inReach and not full and not locked then Color3.new(1, 1, 1) else Color3.fromRGB(255, 70, 70)
	ring.Transparency = 0.55

	setTouchErasing(held ~= nil and held.UserInputType == Enum.UserInputType.Touch)
	if not held then
		return
	end
	elapsed += dt
	local interval = 1 / stat("StrokeSpeed")
	if elapsed < interval then
		return
	end
	elapsed = 0
	if locked then
		if os.clock() - (lockedWarned[zone.id] or 0) > 4 then
			lockedWarned[zone.id] = os.clock()
			RS.Remotes.LocalNotify:Fire("Unlock " .. zone.name .. " at its gate first!", "warn")
		end
		last = nil
		return
	end
	if not inReach or full then
		last = nil
		return
	end
	local px = C.toPixel(zone, board, hit.Position)
	local uv = Vector2.new(math.clamp(px.X / zone.width, 0, 1), math.clamp(px.Y / zone.height, 0, 1))
	if last and (lastZone ~= zone.id or (C.toWorld(zone, board, last.X * zone.width, last.Y * zone.height) - hit.Position).Magnitude > C.MaxSegmentStuds) then
		last = nil
	end
	erase:FireServer(zone.id, last or uv, uv)
	last = uv
	lastZone = zone.id
end)
