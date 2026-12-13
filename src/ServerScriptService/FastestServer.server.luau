-- FASTEST CLEANERS (Claude, 2026-12-05, user): every world keeps an all-time list of the fastest full-board cleans.
-- BoardServer fires ServerStorage.RecordFastClean(player, tenths) when a board reaches 100% the normal way (not
-- after an admin board command); the round's top cleaner gets the time. Best (lowest) time per player is kept in
-- an OrderedDataStore per place, and the top list goes to ReplicatedStorage.FastestCleaners (JSON) for
-- FastestBoardClient (the lined-paper screen) and FastestPodiumServer (top 3 avatars).
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local DataStoreService = game:GetService("DataStoreService")
local C = require(game.ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TOP = 50
local REFRESH = 120 -- the board says "Updates every 2 minutes" (a new record shows at once)
-- follows the test-store switch (C.TopStore), one list per world (place)
local STORE_NAME = tostring(C.TopStore) .. "_Fastest_" .. tostring(game.PlaceId)

local okStore, store = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, STORE_NAME)
if not okStore then store = nil end

local data = game.ReplicatedStorage:FindFirstChild("FastestCleaners") or Instance.new("StringValue")
data.Name = "FastestCleaners"
data.Parent = game.ReplicatedStorage

local names = {}
local function nameOf(userId: number): string
	if names[userId] then return names[userId] end
	local p = Players:GetPlayerByUserId(userId)
	if p then names[userId] = p.Name return p.Name end
	local ok, n = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	names[userId] = if ok then n else "Player"
	return names[userId]
end

-- [userId] = best tenths seen by this server; always merged in, because the sorted list of an OrderedDataStore
-- can lag behind a fresh UpdateAsync (and the store may be down)
local pending = {}

local function refresh()
	local list = {}
	if store then
		local ok, pages = pcall(store.GetSortedAsync, store, true, TOP) -- ascending: fastest first
		if ok then
			for _, item in pages:GetCurrentPage() do
				table.insert(list, { userId = tonumber(item.key), value = item.value })
			end
		end
	end
	for userId, t in pending do
		local found = false
		for _, e in list do
			if e.userId == userId then
				found = true
				e.value = math.min(e.value, t)
			end
		end
		if not found then table.insert(list, { userId = userId, value = t }) end
	end
	table.sort(list, function(a, b) return a.value < b.value end)
	while #list > TOP do table.remove(list) end
	for _, e in list do e.name = nameOf(e.userId) end
	data.Value = HttpService:JSONEncode(list)
end

local function record(player: Player, tenths: number)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or type(tenths) ~= "number" or tenths < 10 then return end
	tenths = math.floor(tenths)
	local uid = player.UserId
	pending[uid] = math.min(pending[uid] or math.huge, tenths)
	task.spawn(refresh)
	if store then
		local ok = pcall(store.UpdateAsync, store, tostring(uid), function(old)
			if old and old <= tenths then return nil end -- keep the better time
			return tenths
		end)
		if not ok then warn("[Fastest] save failed for", uid) end
	end
	task.spawn(refresh)
end

local ev = game.ServerStorage:FindFirstChild("RecordFastClean") or Instance.new("BindableEvent")
ev.Name = "RecordFastClean"
ev.Parent = game.ServerStorage
ev.Event:Connect(record)

while true do
	refresh()
	task.wait(REFRESH)
end
