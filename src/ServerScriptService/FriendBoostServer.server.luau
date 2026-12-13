-- Friends Boost (Claude, 2026-12-05): +10% sell cash for every Roblox friend in the same server.
-- Player attribute "FriendsHere" = how many friends are here. Data.sellMultiplier pays it, HUDClient shows it.
-- Friendships are asked once per pair of players (again after 5 s if Roblox did not answer).
local Players = game:GetService("Players")

local links: { [Player]: { [Player]: boolean } } = {}

local function publish(p: Player)
	local n = 0
	for _ in links[p] or {} do
		n += 1
	end
	p:SetAttribute("FriendsHere", n)
end

local function check(a: Player, b: Player)
	for _ = 1, 4 do
		if a.Parent ~= Players or b.Parent ~= Players then
			return
		end
		local ok, yes = pcall(a.IsFriendsWith, a, b.UserId)
		if ok then
			if yes and links[a] and links[b] then
				links[a][b], links[b][a] = true, true
				publish(a)
				publish(b)
			end
			return
		end
		task.wait(5)
	end
end

local function added(p: Player)
	if links[p] then
		return
	end
	links[p] = {}
	publish(p)
	for other in links do
		if other ~= p then
			task.spawn(check, p, other)
		end
	end
end

Players.PlayerAdded:Connect(added)
for _, p in Players:GetPlayers() do
	task.spawn(added, p)
end
Players.PlayerRemoving:Connect(function(p)
	links[p] = nil
	for other, set in links do
		if set[p] then
			set[p] = nil
			publish(other)
		end
	end
end)
