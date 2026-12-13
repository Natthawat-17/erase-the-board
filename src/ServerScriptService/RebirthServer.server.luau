-- Rebirth (Rebirth button on the left HUD -> GameUI.Main.Rebirth panel, see RebirthClient).
-- Needs C.rebirthCost(Rebirths) cash. Resets: cash, ink bucket, tools (back to the Eraser), zone
-- gates and every cash upgrade. Keeps: gems + gem upgrades, gold stickers, quests, Cash Boost.
-- Gives: Rebirths +1 (permanent sell cash x C.rebirthMultiplier) and C.rebirthGems gems.
-- The character respawns so nobody is left behind a re-locked zone gate.
-- Remote: Remotes.Rebirth (RemoteFunction, made here) -> ok, message

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local remote = Instance.new("RemoteFunction")
remote.Name = "Rebirth"
remote.Parent = RS:WaitForChild("Remotes")

local busy: { [Player]: boolean } = {}

local function rebirth(player: Player): (boolean, string)
	if player:GetAttribute("DataLoaded") ~= true and not game:GetService("RunService"):IsStudio() then
		return false, "Your save is still loading"
	end
	local count = player:GetAttribute("Rebirths") or 0
	local cost = C.rebirthCost(count)
	local cents = player:GetAttribute("Cents") or 0
	if cents < cost then
		return false, "Need " .. C.money(cost - cents) .. " more to rebirth"
	end
	-- reset cash progress
	for _, u in C.Upgrades do
		if not u.team and not u.gems then
			player:SetAttribute(u.id, 0)
		end
	end
	player:SetAttribute("Eraser", 1)
	player:SetAttribute("ToolEquipped", "Eraser")
	player:SetAttribute("Dust", 0)
	player:SetAttribute("InkCents", 0)
	Data.addCents(player, -cents, true)
	-- reward
	local gems = C.rebirthGems(count)
	player:SetAttribute("Rebirths", count + 1)
	player:SetAttribute("Gems", (player:GetAttribute("Gems") or 0) + gems)
	Data.notifyAll(player.DisplayName .. " REBIRTHED! (Rebirth " .. (count + 1) .. ")", "quest")
	task.spawn(Data.save, player) -- lock it in right away
	task.delay(0.3, function()
		if player.Parent then
			player:LoadCharacter()
		end
	end)
	return true, string.format("Rebirth %d! Cash x%s forever, +%d gems", count + 1, tostring(C.rebirthMultiplier(count + 1)), gems)
end

remote.OnServerInvoke = function(player: Player)
	if busy[player] then
		return false, "Busy"
	end
	busy[player] = true
	local ok, msg = rebirth(player)
	busy[player] = nil
	return ok, msg
end

Players.PlayerRemoving:Connect(function(p)
	busy[p] = nil
end)
