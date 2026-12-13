-- Player state lives in attributes so clients can read it for the HUD:
--   Cents, Dust, QuestIndex, QuestProgress, ToolEquipped (tool id), and one attribute per upgrade id (level).
-- Team upgrades live on ReplicatedStorage as "Team_<id>" (crew-wide, per server, not saved).
-- Saving: see the "Saving" section at the bottom (DataStore "ETBPlayer_v1", key "u_<UserId>").
-- PER-WORLD PROGRESS (save v2, 2026-12-01, Claude): every world keeps its OWN cash, bucket, quests, equipped tool and
-- cash upgrades (tools, drones, brush, bucket, speed...) in worlds.w1 / w2 / w3. Shared by all worlds: gems, gem
-- upgrades (gems = true), Rebirths, stickers, lifetime erased, Cash Boost, world unlocks, tutorial, and everything
-- outside this save (Robux passes, classes, cosmetics, pets). A world you have never played starts from zero.
-- Old (v1) saves: their progress is copied into every world already unlocked (nobody loses anything), and those worlds
-- count as visited (no reset scene). WorldIntro2 / WorldIntro3 = the "your stuff stays behind" scene was seen.

local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)

local Data = {}

local notifyRemote: RemoteEvent = RS.Remotes.Notify

function Data.notify(player: Player, text: string, kind: string?)
	notifyRemote:FireClient(player, text, kind or "info")
end

function Data.notifyAll(text: string, kind: string?)
	notifyRemote:FireAllClients(text, kind or "info")
end

function Data.level(player: Player, id: string): number
	local u = C.UpgradeById[id]
	if u and u.team then
		return RS:GetAttribute("Team_" .. id) or 0
	end
	return player:GetAttribute(id) or 0
end

function Data.stat(player: Player, id: string): number
	return C.classStat(player, id, C.UpgradeById[id].value(Data.level(player, id)))
end

-- cash multiplier when ink is sold: Sell Value x Gem Polish x Rebirths x Cash Boost (while active)
function Data.boostActive(player: Player): boolean
	return (player:GetAttribute("BoostUntil") or 0) > os.time()
end

function Data.sellMultiplier(player: Player): number
	local m = Data.stat(player, "SellValue") * Data.stat(player, "GemPolish") * C.rebirthMultiplier(player:GetAttribute("Rebirths") or 0) * C.classMul(player, "SellMul")
	if Data.boostActive(player) then
		m *= C.BoostMultiplier
	end
	return m
end

function Data.init(player: Player)
	player:SetAttribute("Cents", 0)
	player:SetAttribute("Dust", 0)
	player:SetAttribute("InkCents", 0) -- what the ink in the bucket is worth (before Sell Value)
	player:SetAttribute("Stickers", 0) -- gold stickers collected (StickerServer)
	player:SetAttribute("Gems", 0) -- from BOARD CLEAN results (BoardServer) and the Scribbler
	player:SetAttribute("GemPaid", 0) -- class gems already taken off (see Config: class record gemSpent)
	player:SetAttribute("TotalErased", 0) -- lifetime ink erased (BoardServer.credit) -> the lobby's TOP ERASERS board
	player:SetAttribute("BoostUntil", 0) -- Cash Boost end time (os.time)
	player:SetAttribute("Rebirths", 0)
	player:SetAttribute("Class", "") -- ClassServer / LobbyClass load the saved class record
	player:SetAttribute("QuestIndex", 1)
	player:SetAttribute("QuestProgress", 0)
	for _, u in C.Upgrades do
		if not u.team then
			player:SetAttribute(u.id, 0)
		end
	end
	player:SetAttribute("Eraser", 1) -- starter tool is free
	player:SetAttribute("ToolEquipped", "Eraser")
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local cash = Instance.new("StringValue")
	cash.Name = "Cash"
	cash.Value = C.money(0)
	cash.Parent = stats
	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Parent = stats
	player:GetAttributeChangedSignal("Rebirths"):Connect(function()
		rebirths.Value = player:GetAttribute("Rebirths") or 0
	end)
	stats.Parent = player
end

-- Quests ---------------------------------------------------------------------

local function questCheck(player: Player)
	local index = player:GetAttribute("QuestIndex") or 1
	local q = C.Quests[index]
	if not q then
		return
	end
	-- absolute quests read live values
	if q.kind == "clean" then
		player:SetAttribute("QuestProgress", math.floor(RS:GetAttribute("CleanPercent") or 0))
	elseif q.kind == "fill" then
		local full = (player:GetAttribute("Dust") or 0) >= Data.stat(player, "Capacity")
		player:SetAttribute("QuestProgress", if full then 1 else 0)
	end
	if (player:GetAttribute("QuestProgress") or 0) >= q.goal then
		player:SetAttribute("QuestIndex", index + 1)
		player:SetAttribute("QuestProgress", 0)
		Data.notify(player, "Quest complete! +" .. C.money(q.reward), "quest")
		Data.addCents(player, q.reward, true)
		questCheck(player) -- next quest may already be done
	end
end

function Data.quest(player: Player, kind: string, amount: number?)
	local q = C.Quests[player:GetAttribute("QuestIndex") or 1]
	if not q then
		return
	end
	if q.kind == kind and amount then
		player:SetAttribute("QuestProgress", (player:GetAttribute("QuestProgress") or 0) + amount)
	end
	questCheck(player)
end

-- Money ----------------------------------------------------------------------

-- the player is rubbing something: ScrubAnimClient swings their arm (attribute ScrubT = server time, at most 5 updates/s)
function Data.scrub(player: Player)
	local now = workspace:GetServerTimeNow()
	if now - (player:GetAttribute("ScrubT") or 0) > 0.2 then
		player:SetAttribute("ScrubT", now)
	end
end

function Data.addCents(player: Player, cents: number, fromQuest: boolean?)
	local total = (player:GetAttribute("Cents") or 0) + cents
	player:SetAttribute("Cents", total)
	local stats = player:FindFirstChild("leaderstats")
	local cash = stats and stats:FindFirstChild("Cash")
	if cash then
		cash.Value = C.money(total)
	end
	if cents > 0 and not fromQuest then
		Data.quest(player, "earn", cents)
	end
end

-- Saving -------------------------------------------------------------------------
-- What is saved: Cents, Gems, Stickers, Dust + InkCents (the bucket), quest index/progress,
-- the equipped tool, every personal upgrade level, and whether the tutorial is finished.
-- Load happens right after Data.init (defaults first, then the save is applied on top).
-- If loading fails (DataStore down, or Studio without API access) nothing is saved for that
-- player this session, so a bad load can never wipe a good save.
-- In Studio: Game Settings > Security > "Enable Studio Access to API Services" must be ON.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local STORE_NAME = "ETBPlayer_v1"
local VERSION = 2

local store: DataStore? = nil
-- the global TOP ERASERS ranking (C.TopStore; key u_<UserId> = lifetime ink erased); written after each good save
local topStore: OrderedDataStore? = nil
pcall(function()
	topStore = DataStoreService:GetOrderedDataStore(C.TopStore)
end)
local lastPosted: { [Player]: number } = {}
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("ERASE THE BOARD: DataStore unavailable, progress will not be saved:", result)
	end
end

-- per player: "loading" | "ready" | "failed"
local status: { [Player]: string } = {}
local lastSaved: { [Player]: string } = {}

local function key(player: Player): string
	return "u_" .. player.UserId
end

local function jetpackQuest(): number
	for i, q in C.Quests do
		if q.kind == "buy:Jetpack" then
			return i
		end
	end
	return #C.Quests
end

local function snapshot(player: Player): { [string]: any }
	local upgrades, gemUpgrades = {}, {}
	for _, u in C.Upgrades do
		if not u.team then
			local l = player:GetAttribute(u.id) or 0
			if l > 0 then
				if u.gems then
					gemUpgrades[u.id] = l
				else
					upgrades[u.id] = l
				end
			end
		end
	end
	return {
		v = VERSION,
		gems = player:GetAttribute("Gems") or 0,
		gemPaid = player:GetAttribute("GemPaid") or 0,
		erased = player:GetAttribute("TotalErased") or 0,
		stickers = player:GetAttribute("Stickers") or 0,
		tutorialDone = player:GetAttribute("TutorialDone") == true,
		rebirths = player:GetAttribute("Rebirths") or 0,
		boostUntil = player:GetAttribute("BoostUntil") or 0, -- os.time(); the boost keeps ticking while offline
		world2 = player:GetAttribute("World2Unlocked") == true, -- beat Doodle Rex once (BossServer)
		world3 = player:GetAttribute("World3Unlocked") == true, -- beat the Ghost Librarian once (LibrarianServer)
		gemUpgrades = gemUpgrades,
		worldIntro = { w2 = player:GetAttribute("WorldIntro2") == true, w3 = player:GetAttribute("WorldIntro3") == true },
		-- THIS world's own progress (merged into worlds.w<n> by Data.save)
		world = {
			cents = player:GetAttribute("Cents") or 0,
			dust = player:GetAttribute("Dust") or 0,
			inkCents = player:GetAttribute("InkCents") or 0,
			questIndex = player:GetAttribute("QuestIndex") or 1,
			questProgress = player:GetAttribute("QuestProgress") or 0,
			tool = player:GetAttribute("ToolEquipped") or "Eraser",
			upgrades = upgrades,
		},
	}
end

local WORLD_KEY = "w" .. (C.World or 1)

-- a v1 save's world progress (it was shared by every world)
local function legacyWorld(old: { [string]: any }): { [string]: any }
	local ups = {}
	if typeof(old.upgrades) == "table" then
		for id, l in old.upgrades do
			local u = C.UpgradeById[id]
			if u and not u.gems then
				ups[id] = l
			end
		end
	end
	return {
		cents = old.cents, dust = old.dust, inkCents = old.inkCents, questIndex = old.questIndex,
		questProgress = old.questProgress, tool = old.tool, upgrades = ups,
	}
end

-- what goes into the DataStore: the stored record (other worlds kept) + this snapshot
local function merge(old: any, snap: { [string]: any }): { [string]: any }
	local d: { [string]: any } = {}
	for k, v in snap do
		if k ~= "world" then
			d[k] = v
		end
	end
	local worlds: { [string]: any }
	local intro = { w2 = snap.worldIntro.w2, w3 = snap.worldIntro.w3 }
	if typeof(old) == "table" and typeof(old.worlds) == "table" then
		worlds = old.worlds
		if typeof(old.worldIntro) == "table" then
			intro.w2 = intro.w2 or old.worldIntro.w2 == true
			intro.w3 = intro.w3 or old.worldIntro.w3 == true
		end
	else
		-- first save after the v2 update: copy the old shared progress into every world already unlocked
		worlds = {}
		if typeof(old) == "table" then
			local lw = legacyWorld(old)
			worlds.w1 = lw
			if old.world2 == true then
				worlds.w2 = table.clone(lw)
				intro.w2 = true
			end
			if old.world3 == true then
				worlds.w3 = table.clone(lw)
				intro.w3 = true
			end
		end
	end
	worlds[WORLD_KEY] = snap.world
	d.worlds = worlds
	d.worldIntro = intro
	return d
end

local function num(v: any, default: number, min: number?, max: number?): number
	if typeof(v) ~= "number" or v ~= v then
		return default
	end
	return math.clamp(math.floor(v), min or 0, max or math.huge)
end

local function apply(player: Player, d: { [string]: any })
	-- this world's own progress (v2), or the old shared progress (v1 save: same in every world)
	local w: { [string]: any }
	if typeof(d.worlds) == "table" then
		w = if typeof(d.worlds[WORLD_KEY]) == "table" then d.worlds[WORLD_KEY] else {} -- never played here: from zero
	else
		w = legacyWorld(d)
	end
	local gemUps = if typeof(d.gemUpgrades) == "table" then d.gemUpgrades elseif typeof(d.upgrades) == "table" then d.upgrades else {}
	local saved = if typeof(w.upgrades) == "table" then w.upgrades else {}
	-- upgrades first (Capacity etc. are read by the HUD when the bucket changes)
	for _, u in C.Upgrades do
		if not u.team then
			player:SetAttribute(u.id, num((if u.gems then gemUps else saved)[u.id], 0, 0, u.max))
		end
	end
	local intro = if typeof(d.worldIntro) == "table" then d.worldIntro else {}
	player:SetAttribute("WorldIntro2", intro.w2 == true or (d.worlds == nil and d.world2 == true))
	player:SetAttribute("WorldIntro3", intro.w3 == true or (d.worlds == nil and d.world3 == true))
	if (player:GetAttribute("Eraser") or 0) < 1 then
		player:SetAttribute("Eraser", 1)
	end
	local tool = if typeof(w.tool) == "string" then C.UpgradeById[w.tool] else nil
	player:SetAttribute("ToolEquipped", if tool and tool.tool and (player:GetAttribute(tool.id) or 0) >= 1 then tool.id else "Eraser")
	Data.addCents(player, num(w.cents, 0) - (player:GetAttribute("Cents") or 0), true)
	player:SetAttribute("Gems", num(d.gems, 0))
	player:SetAttribute("GemPaid", num(d.gemPaid, 0, -math.huge))
	player:SetAttribute("TotalErased", num(d.erased, 0))
	player:SetAttribute("Stickers", num(d.stickers, 0))
	player:SetAttribute("Dust", num(w.dust, 0))
	player:SetAttribute("InkCents", num(w.inkCents, 0))
	local qi = num(w.questIndex, 1, 1, #C.Quests + 1)
	player:SetAttribute("QuestIndex", qi)
	player:SetAttribute("QuestProgress", num(w.questProgress, 0))
	player:SetAttribute("BoostUntil", num(d.boostUntil, 0))
	player:SetAttribute("Rebirths", num(d.rebirths, 0))
	player:SetAttribute("World2Unlocked", d.world2 == true)
	player:SetAttribute("World3Unlocked", d.world3 == true)
	-- returning players who already passed the Jetpack quest skip the tutorial
	if d.tutorialDone == true or qi > jetpackQuest() then
		player:SetAttribute("TutorialDone", true)
	end
end

function Data.load(player: Player)
	if not store then
		status[player] = "failed"
		return
	end
	status[player] = "loading"
	local ok, result
	for attempt = 1, 3 do
		ok, result = pcall(function()
			return store:GetAsync(key(player))
		end)
		if ok or not player.Parent then
			break
		end
		task.wait(attempt * 2)
	end
	if not player.Parent then
		status[player] = nil
		return
	end
	if not ok then
		status[player] = "failed"
		warn("ERASE THE BOARD: could not load", player.Name, result)
		Data.notify(player, "Could not load your save. Progress this visit will NOT be saved", "warn")
		return
	end
	if typeof(result) == "table" then
		apply(player, result)
		lastSaved[player] = HttpService:JSONEncode(snapshot(player))
	end
	status[player] = "ready"
	player:SetAttribute("DataLoaded", true)
end

Data.WorldKey = WORLD_KEY

-- "loading" | "ready" | "failed" | "locked" | nil (not loaded yet / gone)
function Data.status(player: Player): string?
	return status[player]
end

-- stop saving this player for the rest of the visit (AdminSave rewrote their save in the DataStore)
function Data.lock(player: Player)
	status[player] = "locked"
end

-- final = player is leaving (forget them afterwards)
function Data.save(player: Player, final: boolean?): boolean
	local st = status[player]
	if st ~= "ready" or not store then
		if final then
			status[player] = nil
			lastSaved[player] = nil
		end
		return false
	end
	local data = snapshot(player)
	local encoded = HttpService:JSONEncode(data)
	local ok, err = true, nil
	if encoded ~= lastSaved[player] then
		for attempt = 1, 3 do
			ok, err = pcall(function()
				store:UpdateAsync(key(player), function(old)
					return merge(old, data) -- keeps the other worlds' progress
				end)
			end)
			if ok then
				lastSaved[player] = encoded
				break
			end
			task.wait(attempt)
		end
		if not ok then
			warn("ERASE THE BOARD: could not save", player.Name, err)
		end
	end
	-- the ranking: only when the save is good and the number changed
	local erased = math.floor(data.erased or 0)
	if ok and topStore and erased > 0 and erased ~= lastPosted[player] then
		local posted = pcall(function()
			(topStore :: OrderedDataStore):SetAsync(key(player), erased)
		end)
		if posted then
			lastPosted[player] = erased
		end
	end
	if final then
		status[player] = nil
		lastSaved[player] = nil
		lastPosted[player] = nil
	end
	return ok
end


return Data

