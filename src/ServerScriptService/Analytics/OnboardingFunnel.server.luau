-- ONBOARDING FUNNEL (Claude, 2026-12-07) -> Creator Hub > Analytics > Funnels (Onboarding).
-- The SAME script sits in all 4 places (ServerScriptService.Analytics.OnboardingFunnel); it knows its place by PlaceId.
-- Counts ONLY brand-new players: Core.Data sets the player attribute NewSave = true when the DataStore had no save for
-- them. Their UserId then goes into the small DataStore ETBFunnel_v1, so the other places keep counting them.
-- The player save itself is never touched. Every step is sent once per player per server (Roblox ignores repeats too).
--   1 Joined Game (first place they ever load)   2 Entered World 1   3 First Erase   4 First Money   5 First Upgrade
--   6 Board 25%   7 First Boss Appeared   8 First Boss Defeated   9 Board 100%   10 Entered World 2
-- Steps 3-9 are watched in World 1 only, from signals the game already has (player Dust / Cents / upgrade levels /
-- World2Unlocked, ReplicatedStorage CleanPercent / BossActive), so no gameplay script was changed for this.
-- + 2 detail funnels "W1 Quests" / "W1 Minutes" (see DETAIL FUNNELS below, 2026-12-09).
-- Studio: nothing is sent or stored; every player counts and each step prints "[Funnel]" in Output.
local AnalyticsService = game:GetService("AnalyticsService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PLACES = {
	[96357313632381] = "Lobby",
	[83431339801456] = "W1",
	[134119660861939] = "W2",
	[102402639160278] = "W3",
}
local PLACE = PLACES[game.PlaceId] or "?"
local STEPS = {
	"Joined Game", "Entered World 1", "First Erase", "First Money", "First Upgrade",
	"Board 25%", "First Boss Appeared", "First Boss Defeated", "Board 100%", "Entered World 2",
}
local STUDIO = RunService:IsStudio()

local store: DataStore? = nil
if not STUDIO then
	local ok, s = pcall(DataStoreService.GetDataStore, DataStoreService, "ETBFunnel_v1")
	if ok then
		store = s
	end
end

local counting: { [Player]: boolean } = {}
local sent: { [Player]: { [number]: boolean } } = {}

local function send(p: Player, step: number)
	if counting[p] ~= true then
		return
	end
	local s = sent[p]
	if not s or s[step] then
		return
	end
	s[step] = true
	if STUDIO then
		print(("[Funnel] %s  step %d  %s"):format(p.Name, step, STEPS[step]))
		return
	end
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, p, step, STEPS[step])
	if not ok then
		warn("OnboardingFunnel step " .. step .. ": " .. tostring(err))
	end
end

local function sendAll(step: number)
	for _, p in Players:GetPlayers() do
		send(p, step)
	end
end

-- World 1: the first time a number attribute goes UP after the save loaded
local function firstRise(p: Player, attr: string, step: number)
	local last = p:GetAttribute(attr)
	local conn: RBXScriptConnection
	conn = p:GetAttributeChangedSignal(attr):Connect(function()
		local v = p:GetAttribute(attr)
		if typeof(v) == "number" and (typeof(last) ~= "number" or v > last) then
			conn:Disconnect()
			send(p, step)
		end
		last = v
	end)
end

local function watchWorld1(p: Player)
	firstRise(p, "Dust", 3) -- erased ink lands in the bucket
	firstRise(p, "Cents", 4) -- sold / earned money
	local okC, C = pcall(function()
		return require(RS.Shared.Config)
	end)
	if okC and C and C.Upgrades then
		for _, u in C.Upgrades do
			if not u.team then
				firstRise(p, u.id, 5) -- any upgrade or tool level bought
			end
		end
	end
	local conn: RBXScriptConnection
	conn = p:GetAttributeChangedSignal("BossKills"):Connect(function()
		if (p:GetAttribute("BossKills") or 0) > 0 then -- BossServer: this player helped erase a boss (2026-12-08)
			conn:Disconnect()
			send(p, 8)
		end
	end)
end

-- DETAIL FUNNELS (Claude, 2026-12-09): new players in World 1 only, sent with LogFunnelStepEvent (session id = UserId,
-- so each player walks them once). Onboarding steps above keep their numbers (Roblox keeps history per step number).
--   "W1 Quests":  step k = quest k finished (C.Quests order: erase 150, fill bucket, sell, brush, bucket, jetpack, ...)
--   "W1 Minutes": step k = played MINUTES[k] minutes in this World 1 server
local MINUTES = { 1, 2, 3, 5, 8, 12, 20, 30 }
local detailSent: { [Player]: { [string]: { [number]: boolean } } } = {}

local function detail(p: Player, funnel: string, step: number, name: string)
	if counting[p] ~= true then
		return
	end
	local d = detailSent[p]
	if not d then
		return
	end
	local f = d[funnel]
	if not f then
		f = {}
		d[funnel] = f
	end
	if f[step] then
		return
	end
	f[step] = true
	if STUDIO then
		print(("[Funnel] %s  %s %d  %s"):format(p.Name, funnel, step, name))
		return
	end
	local ok, err = pcall(AnalyticsService.LogFunnelStepEvent, AnalyticsService, p, funnel, "u" .. p.UserId, step, name)
	if not ok then
		warn(("Funnel %s step %d: %s"):format(funnel, step, tostring(err)))
	end
end

local function watchDetail(p: Player)
	local okC, C = pcall(function()
		return require(RS.Shared.Config)
	end)
	local quests = okC and C and C.Quests or {}
	local function questDone()
		local qi = p:GetAttribute("QuestIndex")
		if typeof(qi) == "number" and qi > 1 then
			local k = math.min(qi - 1, #quests)
			if k >= 1 then
				local q = quests[k]
				detail(p, "W1 Quests", k, ("Quest %d %s"):format(k, q and q.kind or "?"))
			end
		end
	end
	questDone()
	p:GetAttributeChangedSignal("QuestIndex"):Connect(questDone)
	task.spawn(function()
		local t0 = os.clock()
		for i, m in MINUTES do
			while p.Parent and os.clock() - t0 < m * 60 do
				task.wait(5)
			end
			if not p.Parent then
				return
			end
			detail(p, "W1 Minutes", i, ("Played %d min"):format(m))
		end
	end)
end

local function decide(p: Player)
	local t0 = os.clock()
	while p.Parent and not p:GetAttribute("DataLoaded") and os.clock() - t0 < 90 do
		task.wait(0.5)
	end
	if not p.Parent or not p:GetAttribute("DataLoaded") then
		return -- save never loaded: don't count this visit
	end
	local isNew = p:GetAttribute("NewSave") == true
	local on = STUDIO or isNew
	if store then
		if isNew then
			pcall(store.SetAsync, store, "u_" .. p.UserId, os.time())
		else
			local ok, v = pcall(store.GetAsync, store, "u_" .. p.UserId)
			on = ok and v ~= nil
		end
	end
	if not p.Parent then
		return
	end
	counting[p] = on
	if not on then
		return
	end
	if isNew or STUDIO then
		send(p, 1)
	end
	if PLACE == "W1" then
		send(p, 2)
		watchWorld1(p)
		watchDetail(p)
	elseif PLACE == "W2" then
		send(p, 10)
	end
end

local function added(p: Player)
	sent[p] = {}
	detailSent[p] = {}
	task.spawn(decide, p)
end
Players.PlayerAdded:Connect(added)
for _, p in Players:GetPlayers() do
	added(p)
end
Players.PlayerRemoving:Connect(function(p)
	counting[p] = nil
	sent[p] = nil
	detailSent[p] = nil
end)

-- World 1, the whole server: board progress and the boss
if PLACE == "W1" then
	RS:GetAttributeChangedSignal("CleanPercent"):Connect(function()
		local pct = RS:GetAttribute("CleanPercent")
		if typeof(pct) == "number" then
			if pct >= 25 then
				sendAll(6)
			end
			if pct >= 100 then
				sendAll(9)
			end
		end
	end)
	RS:GetAttributeChangedSignal("BossActive"):Connect(function()
		if RS:GetAttribute("BossActive") == true then
			sendAll(7)
		end
	end)
end
