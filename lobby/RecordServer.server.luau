-- RECORD BREAKS (Claude, 2026-12-07, user: "a cool alert when someone breaks a record: which record, rank"):
-- the SAME script in all 4 places (ServerScriptService.RecordServer). A Top-10 record is announced to EVERY server
-- of every place (MessagingService topic "ETBRecord"); each server shows the big NEW RECORD banner to all its players
-- (Remotes.RecordBreak -> StarterPlayerScripts.RecordBannerClient).
--   FASTEST CLEAN: FastestServer fires ServerStorage.AnnounceRecord when a team sets a new best time that is in the
--                  Top 10 of its world + party size (SOLO / DUO / TRIO / SQUAD).
--   TOP ERASERS:   (world places) every 5 s each player's TotalErased is compared with a cached global Top 10
--                  (C.TopStore, read every 2 minutes); climbing to a better Top-10 place is announced
--                  (at most once a minute per player).
-- The same record heard twice (own server + MessagingService echo, or two servers) is shown once (10 min memory).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local MessagingService = game:GetService("MessagingService")
local DataStoreService = game:GetService("DataStoreService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))

local PLACES = {
	[96357313632381] = 0, -- Lobby
	[83431339801456] = 1,
	[134119660861939] = 2,
	[102402639160278] = 3,
}
local WORLD = PLACES[game.PlaceId] or (C.World or 0)
local TOPIC = "ETBRecord"

local remote = RS:WaitForChild("Remotes"):FindFirstChild("RecordBreak") or Instance.new("RemoteEvent")
remote.Name = "RecordBreak"
remote.Parent = RS.Remotes

local seen: { [string]: number } = {}
local function show(msg: any)
	if type(msg) ~= "table" or type(msg.id) ~= "string" then
		return
	end
	local now = os.clock()
	if seen[msg.id] and now - seen[msg.id] < 600 then
		return
	end
	seen[msg.id] = now
	remote:FireAllClients(msg)
end

task.spawn(function()
	for attempt = 1, 5 do
		local ok = pcall(function()
			MessagingService:SubscribeAsync(TOPIC, function(m)
				show(m.Data)
			end)
		end)
		if ok then
			return
		end
		task.wait(attempt * 5)
	end
end)

-- msg: { kind = "fastest" | "erased", userId, name, rank, ... } (kept small: MessagingService max 1 KB)
local function announce(msg: any)
	msg.world = msg.world or WORLD
	msg.id = table.concat({ msg.kind, tostring(msg.userId), tostring(msg.rank), tostring(msg.value or msg.tenths), tostring(msg.party or 0), tostring(msg.world) }, ":")
	show(msg) -- this server at once
	task.spawn(function()
		pcall(MessagingService.PublishAsync, MessagingService, TOPIC, msg) -- every other server
	end)
end

local bindable = SS:FindFirstChild("AnnounceRecord") or Instance.new("BindableEvent")
bindable.Name = "AnnounceRecord"
bindable.Parent = SS
bindable.Event:Connect(announce)

-- TOP ERASERS (world places only: the lobby never changes TotalErased) ---------------------------------------------
if WORLD < 1 then
	return
end

local topStore: OrderedDataStore? = nil
pcall(function()
	topStore = DataStoreService:GetOrderedDataStore(C.TopStore)
end)
local top: { { userId: number, value: number } }? = nil
local function refreshTop()
	if not topStore then
		return
	end
	local ok, pages = pcall((topStore :: OrderedDataStore).GetSortedAsync, topStore, false, 10)
	if not ok then
		return
	end
	local list = {}
	for _, item in pages:GetCurrentPage() do
		local id = tonumber(string.match(item.key, "%d+"))
		if id then
			table.insert(list, { userId = id, value = item.value })
		end
	end
	top = list
end
-- place this value would take among the cached Top 10 (11 = not in it)
local function rankOf(userId: number, value: number): number
	local r = 1
	for _, e in top or {} do
		if e.userId ~= userId and e.value > value then
			r += 1
		end
	end
	return r
end

local best: { [Player]: number } = {}
local lastSaid: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(p)
	best[p] = nil
	lastSaid[p] = nil
end)

task.spawn(function()
	while true do
		refreshTop()
		task.wait(120)
	end
end)

while true do
	task.wait(5)
	if top then
		for _, p in Players:GetPlayers() do
			if p:GetAttribute("DataLoaded") then
				local v = math.floor(p:GetAttribute("TotalErased") or 0)
				local r = rankOf(p.UserId, v)
				if not best[p] then
					best[p] = r -- where they stand when we first look: only climbing from here is news
				elseif v > 0 and r <= 10 and r < best[p] and os.clock() - (lastSaid[p] or -1e9) >= 60 then
					best[p] = r
					lastSaid[p] = os.clock()
					announce({ kind = "erased", userId = p.UserId, name = p.DisplayName, rank = r, value = v })
				end
			end
		end
	end
end
