-- GAME places (World 1 and World 2): back to the lobby (start place, C.LobbyPlaceId), and the world portals.
-- The "Lobby" button on the left HUD (TravelClient) fires Remotes.ToLobby. We save first and then
-- teleport, so the lobby already sees the latest cash and gems.
-- Teleports do not work in Studio: the player gets a message instead.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local remote = Instance.new("RemoteEvent")
remote.Name = "ToLobby"
remote.Parent = RS:WaitForChild("Remotes")

local busy: { [Player]: boolean } = {}

remote.OnServerEvent:Connect(function(player)
	if busy[player] then
		return
	end
	busy[player] = true
	if RunService:IsStudio() then
		Data.notify(player, "Teleports only work in the published game (not in Studio)", "warn")
		task.wait(2)
		busy[player] = nil
		return
	end
	Data.notify(player, "Going to the lobby...", "info")
	Data.save(player)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(C.LobbyPlaceId, { player })
	end)
	if not ok then
		warn("ERASE THE BOARD: lobby teleport failed:", err)
		Data.notify(player, "Teleport failed, try again", "warn")
	end
	task.wait(5)
	busy[player] = nil
end)

-- WORLD PORTALS (made by Claude): models tagged "WorldPortal" (attribute Target = world number, see C.WorldPlaceIds)
-- with a ProximityPrompt inside. World 2 needs World2Unlocked (beat Inktopus once). Built by tools/build_portal.luau.
local CollectionService = game:GetService("CollectionService")
local function toWorld(player: Player, target: number)
	if busy[player] then
		return
	end
	if not C.worldOpen(player, target) then
		Data.notify(player, if target == 3 then "Locked! Beat the GHOST LIBRARIAN in World 2 to open World 3"
			else "Locked! Beat INKTOPUS in World 1 to open World 2", "warn")
		return
	end
	busy[player] = true
	if RunService:IsStudio() then
		Data.notify(player, "Teleports only work in the published game (not in Studio)", "warn")
		task.wait(2)
		busy[player] = nil
		return
	end
	Data.notify(player, "Going to " .. C.WorldNames[target] .. "...", "info")
	Data.save(player)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(C.WorldPlaceIds[target], { player })
	end)
	if not ok then
		warn("ERASE THE BOARD: world teleport failed:", err)
		Data.notify(player, "Teleport failed, try again", "warn")
	end
	task.wait(5)
	busy[player] = nil
end
local function hookPortal(portal: Instance)
	local target = tonumber(portal:GetAttribute("Target"))
	local prompt = portal:FindFirstChildWhichIsA("ProximityPrompt", true)
	if target and prompt and C.WorldPlaceIds[target] then
		prompt.Triggered:Connect(function(player)
			toWorld(player, target)
		end)
	end
end
for _, p in CollectionService:GetTagged("WorldPortal") do
	hookPortal(p)
end
CollectionService:GetInstanceAddedSignal("WorldPortal"):Connect(hookPortal)

Players.PlayerRemoving:Connect(function(p)
	busy[p] = nil
end)


