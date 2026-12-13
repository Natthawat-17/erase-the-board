-- SPECIAL ERASER SKILLS (made by Claude, 2026-12-01). Only while the player wears the Eraser cosmetic (Eq_Eraser) and holds
-- a cleaning tool. Power = the player's real tool; the skin adds:
--   Comet Eraser: every 10th accepted swipe throws a ring that wipes a circle 2x the brush size where you erase.
--   Sakura Brush: every 3 s while erasing, 3 sakura petals drift out and wipe small spots near where you erase.
-- The extra ink goes into the bucket like normal erasing (bucket space is respected) through BoardServer.DroneApi "stamp".
-- Swipes are counted from Remotes.Erase (the same event BoardServer handles), at most 10 per second.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local api = script.Parent:WaitForChild("BoardServer"):WaitForChild("DroneApi") :: BindableFunction

local COMET_EVERY = 10
local COMET_SCALE = 2
local SAKURA_EVERY = 3
local SAKURA_PETALS = 3
local SAKURA_SCALE = 0.7
local SAKURA_SPREAD = 3 -- x brush radius around the last erase point

type Last = { zoneId: number, px: number, py: number, t: number }
local count: { [Player]: number } = {}
local lastCount: { [Player]: number } = {}
local last: { [Player]: Last } = {}

local function skin(player: Player): string?
	local item = C.CosmeticById[player:GetAttribute("Eq_Eraser") or ""]
	return if item and item.slot == "Eraser" then item.id else nil
end

local function zoneById(id: number)
	for _, z in C.Zones do
		if z.id == id then
			return z
		end
	end
	return nil
end

-- wipe a circle at board pixel (px, py) for the player; ink goes to their bucket. Returns world position or nil.
local function wipe(player: Player, zoneId: number, px: number, py: number, r: number): Vector3?
	local zone = zoneById(zoneId)
	local board = zone and C.getBoard(zoneId)
	if not zone or not board then
		return nil
	end
	px = math.clamp(px, 0, zone.width - 1)
	py = math.clamp(py, 0, zone.height - 1)
	local space = Data.stat(player, "Capacity") - (player:GetAttribute("Dust") or 0)
	if space <= 0 then
		return nil
	end
	local tool = C.toolStats(player:GetAttribute("ToolEquipped"))
	local n = api:Invoke("stamp", zoneId, { px, py, px, py, r, space, tool.strength }, player)
	if typeof(n) == "number" and n > 0 then
		player:SetAttribute("Dust", (player:GetAttribute("Dust") or 0) + n)
		player:SetAttribute("InkCents", (player:GetAttribute("InkCents") or 0) + n * zone.value * C.classMul(player, "InkValue"))
		Data.quest(player, "dust", n)
	end
	return C.toWorld(zone, board, px, py)
end

local function brush(player: Player, zoneId: number): number
	local zone = zoneById(zoneId)
	return C.brushRadius(Data.stat(player, "BrushSize"), player:GetAttribute("ToolEquipped"), C.classMul(player, "Radius"), zone)
end

-- a flat neon ring that grows and fades on the board (Comet)
local function ringFx(pos: Vector3, board: BasePart, studs: number)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 190, 60)
	p.Transparency = 0.2
	p.Size = Vector3.new(0.2, 1, 1)
	p.CFrame = CFrame.lookAt(pos - board.CFrame.LookVector * 0.3, pos - board.CFrame.LookVector) * CFrame.Angles(0, math.rad(90), 0)
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, studs * 2, studs * 2), Transparency = 1,
	}):Play()
	Debris:AddItem(p, 0.6)
end

-- a pink petal that drifts from the player to the spot (Sakura)
local function petalFx(from: Vector3, to: Vector3)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 150, 195)
	p.Size = Vector3.new(0.6, 0.12, 0.45)
	p.CFrame = CFrame.new(from) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(0.55, Enum.EasingStyle.Sine), {
		CFrame = CFrame.new(to) * CFrame.Angles(math.random() * 6, math.random() * 6, 0), Transparency = 0.6,
	}):Play()
	Debris:AddItem(p, 0.7)
end

RS:WaitForChild("Remotes"):WaitForChild("Erase").OnServerEvent:Connect(function(player, zoneId, a, b)
	local id = skin(player)
	if not id or typeof(zoneId) ~= "number" or typeof(b) ~= "Vector2" then
		return
	end
	if not C.heldTool(player.Character) then
		return
	end
	local zone = zoneById(zoneId)
	if not zone then
		return
	end
	local now = os.clock()
	if now - (lastCount[player] or 0) < 0.1 then
		return
	end
	lastCount[player] = now
	local px, py = math.clamp(b.X, 0, 1) * zone.width, math.clamp(b.Y, 0, 1) * zone.height
	last[player] = { zoneId = zoneId, px = px, py = py, t = now }
	if id == "CometEraser" then
		count[player] = (count[player] or 0) + 1
		if count[player] >= COMET_EVERY then
			count[player] = 0
			local r = brush(player, zoneId) * COMET_SCALE
			local pos = wipe(player, zoneId, px, py, r)
			local board = C.getBoard(zoneId)
			if pos and board then
				ringFx(pos, board, r / C.PixelsPerStud)
			end
		end
	end
end)

-- Sakura petals
task.spawn(function()
	while true do
		task.wait(SAKURA_EVERY)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local l = last[player]
			if skin(player) == "SakuraBrush" and l and now - l.t < 1.5 and C.heldTool(player.Character) then
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local r = brush(player, l.zoneId)
				for _ = 1, SAKURA_PETALS do
					local ang = math.random() * math.pi * 2
					local dist = (0.4 + math.random() * 0.6) * r * SAKURA_SPREAD
					local pos = wipe(player, l.zoneId, l.px + math.cos(ang) * dist, l.py + math.sin(ang) * dist, r * SAKURA_SCALE)
					if pos and root then
						petalFx(root.Position + Vector3.new(0, 2, 0), pos)
					end
				end
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	count[p], lastCount[p], last[p] = nil, nil, nil
end)
