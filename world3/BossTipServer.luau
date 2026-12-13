-- BOSS TIP server (Claude, 2026-12-06): the client's one-time "pour ink into the weapon" tip (BossTipClient) fires
-- Remotes.BossTipDone once; this marks the player so Data saves it (save field bossTip) and it never shows again.
local RS = game:GetService("ReplicatedStorage")
local remotes = RS:WaitForChild("Remotes")
local ev = remotes:FindFirstChild("BossTipDone") :: RemoteEvent?
if not ev then
	local e = Instance.new("RemoteEvent")
	e.Name = "BossTipDone"
	e.Parent = remotes
	ev = e
end
;(ev :: RemoteEvent).OnServerEvent:Connect(function(player: Player)
	player:SetAttribute("BossTipDone", true)
end)
