-- MAGIC ERASER: ERASE BEAM (made by Claude). A tool with tool.beam (Config: MagicEraser) can fire a beam every
-- C.BeamCooldown seconds: MagicEraserClient sends Remotes.MagicBeam(zoneId, uv) for the point it aims at on a board;
-- the server wipes a straight line C.BeamLength studs long across the board's width through that point (C.BeamRadius
-- thick, the tool's strength) into the player's ink bucket, exactly like hand erasing (BoardServer.DroneApi "stamp").
-- Everyone sees it: Remotes.MagicFX(player, fromWorld, aWorld, bWorld) -> MagicEraserClient draws the beam.
-- Player attribute BeamReady = server time when the beam can be used again (the client shows the cooldown).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local api = script.Parent:WaitForChild("BoardServer"):WaitForChild("DroneApi") :: BindableFunction
local remotes = RS:WaitForChild("Remotes")
local beamRemote = Instance.new("RemoteEvent")
beamRemote.Name = "MagicBeam"
beamRemote.Parent = remotes
local fxRemote = Instance.new("RemoteEvent")
fxRemote.Name = "MagicFX"
fxRemote.Parent = remotes

local function validUV(v: any): boolean
	return typeof(v) == "Vector2" and v.X == v.X and v.Y == v.Y and v.X >= 0 and v.X <= 1 and v.Y >= 0 and v.Y <= 1
end

beamRemote.OnServerEvent:Connect(function(player, zoneId, uv)
	local zone = typeof(zoneId) == "number" and C.Zones[zoneId]
	if not zone or not validUV(uv) then
		return
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local held = C.heldTool(character)
	local toolId = player:GetAttribute("ToolEquipped")
	local tool = C.toolStats(toolId)
	if not head or not humanoid or humanoid.Health <= 0 or not held or not tool.beam then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now < (player:GetAttribute("BeamReady") or 0) - 0.25 then
		return -- still cooling down
	end
	if zone.unlock and Data.level(player, zone.unlock) < 1 then
		return
	end
	local board = C.getBoard(zone.id)
	if not board or board.CFrame:PointToObjectSpace(head.Position).Z >= -board.Size.Z / 2 then
		return -- must be in front of the board
	end
	local px, py = uv.X * zone.width, uv.Y * zone.height
	local aim = C.toWorld(zone, board, px, py)
	local reach = Data.stat(player, "Reach") + tool.reach + 6 -- the beam reaches a bit further than the brush
	if (aim - head.Position).Magnitude > reach then
		return
	end
	player:SetAttribute("BeamReady", now + C.BeamCooldown)

	-- the line: across the board's width through the aimed point, clipped to the board
	local half = C.BeamLength * C.PixelsPerStud / 2
	local ax, bx = math.max(0, px - half), math.min(zone.width, px + half)
	local r = C.BeamRadius * C.PixelsPerStud
	local hand = character:FindFirstChild("RightHand") :: BasePart?
	fxRemote:FireAllClients(player, (hand or head).Position, C.toWorld(zone, board, ax, py), C.toWorld(zone, board, bx, py))

	local capacity = Data.stat(player, "Capacity")
	local dust = player:GetAttribute("Dust") or 0
	local space = capacity - dust
	if space <= 0 then
		Data.notify(player, "Bucket full! Sell it at the SELL pad", "warn")
		return
	end
	Data.scrub(player)
	local n, cents = api:Invoke("stamp", zone.id, { ax, py, bx, py, r, space, tool.strength }, player)
	if n and n > 0 then
		player:SetAttribute("Dust", dust + n)
		player:SetAttribute("InkCents", (player:GetAttribute("InkCents") or 0) + cents * C.classMul(player, "InkValue"))
		Data.quest(player, "dust", n)
		if dust + n >= capacity then
			Data.quest(player, "fill")
			Data.notify(player, "Bucket full! Sell it at the SELL pad", "warn")
		end
	end
end)

Players.PlayerAdded:Connect(function(p)
	p:SetAttribute("BeamReady", 0)
end)
