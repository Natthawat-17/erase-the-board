--!strict
-- Admin save tools (testing as a new player / with everything unlocked), used by AdminServer (worlds) and LobbyAdmin.
-- They act ONLY on the admin's own save, straight on the DataStores, then send the admin back into this place so the
-- new save loads fresh:
--   main save   ETBPlayer_v1  u_<id>   (money, upgrades, quests, gems, rebirths, worlds)
--   class save  ETBClass_v1   u_<id>   (classes, slots, cosmetics, gemSpent)
--   cutscenes   ETBIntro_v1   <id>     (which world cutscenes were seen)
-- Before the first RESET / UNLOCK ALL the real save is copied to ETBAdminBackup_v1 u_<id>. A backup is never
-- overwritten (so testing twice can't replace the real save with a test one); RESTORE puts it back and deletes it.
-- Settings (ETBSettings_v1) and the TOP ERASERS ranking are left alone.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local TeleportService = game:GetService("TeleportService")
local C = require(RS.Shared.Config)

local AdminSave = {}

local MAIN, CLASS, INTRO, BACKUP = "ETBPlayer_v1", C.ClassStore or "ETBClass_v1", "ETBIntro_v1", "ETBAdminBackup_v1"

local function ds(name: string): DataStore
	return DataStoreService:GetDataStore(name)
end
local function uKey(p: Player): string
	return "u_" .. p.UserId
end

-- lock = a function that stops this place from saving the player again (Data.lock in the worlds); nil in places
-- that never write the main save
local function leave(p: Player, lock: ((Player) -> ())?, msg: string)
	if lock then
		lock(p)
	end
	task.delay(1.5, function()
		if not p.Parent then
			return
		end
		local ok = pcall(function()
			local opts = Instance.new("TeleportOptions")
			opts:SetTeleportData({ adminRejoin = true })
			TeleportService:TeleportAsync(game.PlaceId, { p }, opts)
		end)
		if not ok then
			-- Studio cannot teleport: end the session instead (press Play again to come back fresh)
			p:Kick(msg .. "  Press Play / rejoin to load it.")
		end
	end)
end

local function readAll(p: Player): { [string]: any }
	local main = ds(MAIN):GetAsync(uKey(p))
	local class = ds(CLASS):GetAsync(uKey(p))
	local intro = ds(INTRO):GetAsync(tostring(p.UserId))
	return { main = main, class = class, intro = intro }
end

-- copy the real save once; returns (ok, message)
local function backupOnce(p: Player, flush: ((Player) -> ())?): (boolean, string)
	local store = ds(BACKUP)
	local existing = store:GetAsync(uKey(p))
	if existing ~= nil then
		return true, "backup kept from " .. os.date("!%Y-%m-%d %H:%M UTC", existing.t or 0)
	end
	if flush then
		flush(p) -- write what is in memory first so the backup is up to date
	end
	local all = readAll(p)
	all.t = os.time()
	store:SetAsync(uKey(p), all)
	-- read it back: never wipe anything unless the copy is really there
	local check = store:GetAsync(uKey(p))
	-- (key order changes in the store, so compare the stamp + a few real numbers, not JSON text)
	local function same(a: any, b: any, k: string): boolean
		return (typeof(a) == "table" and a[k]) == (typeof(b) == "table" and b[k])
	end
	if typeof(check) ~= "table" or check.t ~= all.t or (all.main ~= nil) ~= (check.main ~= nil)
		or not same(all.main, check.main, "cents") or not same(all.main, check.main, "gems")
		or not same(all.main, check.main, "erased") or not same(all.class, check.class, "gemSpent") then
		return false, "backup could not be verified"
	end
	return true, "backup saved"
end

function AdminSave.hasBackup(p: Player): boolean
	local ok, v = pcall(function()
		return ds(BACKUP):GetAsync(uKey(p))
	end)
	return ok and v ~= nil
end

local function kitIntro(): (BindableFunction?, string?)
	local kit = RS:FindFirstChild("CutsceneKit")
	local api = kit and kit:FindFirstChild("Api")
	local scenes = RS:FindFirstChild("Cutscenes")
	if not (api and api:IsA("BindableFunction") and scenes) then
		return nil, nil
	end
	local byWorld = "World" .. tostring(C.World or "") .. "Intro"
	if scenes:FindFirstChild(byWorld) then
		return api, byWorld
	end
	for _, child in scenes:GetChildren() do
		if child:IsA("ModuleScript") and string.find(child.Name, "Intro", 1, true) then
			return api, child.Name
		end
	end
	return nil, nil
end

-- wipe everything to a brand-new player
function AdminSave.reset(p: Player, flush: ((Player) -> ())?, lock: ((Player) -> ())?): string
	local ok, msg = backupOnce(p, flush)
	if not ok then
		return "RESET cancelled: " .. msg
	end
	ds(MAIN):RemoveAsync(uKey(p))
	ds(CLASS):RemoveAsync(uKey(p))
	ds(INTRO):RemoveAsync(tostring(p.UserId))
	local api, scene = kitIntro()
	if api and scene then
		pcall(function()
			api:Invoke("Forget", p, scene)
		end)
	end
	leave(p, lock, "Reset to a new player (" .. msg .. ").")
	return "Reset to a new player (" .. msg .. "). Rejoining..."
end

-- every upgrade + tool, every world, every class + cosmetic, lots of money + gems
function AdminSave.unlockAll(p: Player, flush: ((Player) -> ())?, lock: ((Player) -> ())?): string
	local ok, msg = backupOnce(p, flush)
	if not ok then
		return "UNLOCK ALL cancelled: " .. msg
	end
	local gemSpent = 0
	ds(CLASS):UpdateAsync(uKey(p), function(old)
		local r = if typeof(old) == "table" then old else {}
		r.v = r.v or 3
		r.gemSpent = if typeof(r.gemSpent) == "number" then r.gemSpent else 0
		gemSpent = r.gemSpent
		r.slots = {}
		for i, c in C.Classes do
			r.slots[i] = c.id
		end
		r.slotsOpen = #C.Classes
		if typeof(r.active) ~= "number" or r.active < 1 then
			r.active = 1
		end
		if r.outfit == nil then
			r.outfit = true
		end
		if C.Cosmetics then -- places with an older Config keep the cosmetics as they are
			r.cos = if typeof(r.cos) == "table" then r.cos else { owned = {}, eq = {} }
			r.cos.owned = r.cos.owned or {}
			r.cos.eq = r.cos.eq or {}
			for _, c in C.Cosmetics do
				r.cos.owned[c.id] = true
			end
		end
		return r
	end)
	ds(MAIN):UpdateAsync(uKey(p), function(old)
		local d = if typeof(old) == "table" then old else { v = 1 }
		d.upgrades = if typeof(d.upgrades) == "table" then d.upgrades else {}
		local best, bestPrice = nil, -1
		for _, u in C.Upgrades do
			if not u.team then
				d.upgrades[u.id] = u.max or 1
				-- equip the strongest tool that works in every world (Magic Eraser is World 2+ only)
				if u.tool and not u.world and (u.baseCost or 0) >= bestPrice then
					best, bestPrice = u.id, u.baseCost or 0
				end
			end
		end
		d.tool = best or d.tool
		d.cents = math.max(d.cents or 0, 100000000000) -- $1,000,000,000
		d.gems = math.max(d.gems or 0, 100000)
		d.gemPaid = gemSpent -- nothing owed: free gems = gems
		d.world2, d.world3 = true, true
		d.tutorialDone = true
		d.questIndex = #C.Quests + 1
		d.questProgress = 0
		-- save v2 (per-world progress, Core.Data): every world gets the same unlocked progress
		local ups, gemUps = {}, {}
		for id, l in d.upgrades do
			local u = C.UpgradeById[id]
			if u and u.gems then
				gemUps[id] = l
			else
				ups[id] = l
			end
		end
		d.gemUpgrades = gemUps
		d.worlds = if typeof(d.worlds) == "table" then d.worlds else {}
		for _, wk in { "w1", "w2", "w3" } do
			d.worlds[wk] = { cents = d.cents, dust = 0, inkCents = 0, questIndex = d.questIndex, questProgress = 0, tool = d.tool, upgrades = table.clone(ups) }
		end
		d.worldIntro = { w2 = true, w3 = true }
		return d
	end)
	leave(p, lock, "Everything unlocked (" .. msg .. ").")
	return "Everything unlocked (" .. msg .. "). Rejoining..."
end

-- put the backed-up real save back and delete the backup
function AdminSave.restore(p: Player, lock: ((Player) -> ())?): string
	local store = ds(BACKUP)
	local b = store:GetAsync(uKey(p))
	if typeof(b) ~= "table" then
		return "No backup to restore (your save was never reset here)"
	end
	local function put(name: string, key: string, v: any)
		if v == nil then
			ds(name):RemoveAsync(key)
		else
			ds(name):SetAsync(key, v)
		end
	end
	put(MAIN, uKey(p), b.main)
	put(CLASS, uKey(p), b.class)
	put(INTRO, tostring(p.UserId), b.intro)
	store:RemoveAsync(uKey(p))
	leave(p, lock, "Real save restored.")
	return "Real save restored from " .. os.date("!%Y-%m-%d %H:%M UTC", b.t or 0) .. ". Rejoining..."
end

-- play this world's entry cutscene again (doesn't touch the save until it ends)
function AdminSave.replayCutscene(p: Player): string
	local api, scene = kitIntro()
	if api and scene then
		pcall(function()
			api:Invoke("Forget", p, scene)
		end)
		local ok, why = api:Invoke("Play", p, scene)
		if ok then
			return "Playing " .. scene
		end
		return "Could not play " .. scene .. ": " .. tostring(why)
	end
	if not RS:FindFirstChild("IntroDone") then
		return "No cutscene in this place yet"
	end
	p:SetAttribute("Intro", "replay")
	task.defer(function()
		p:SetAttribute("Intro", "pending")
	end)
	return "Playing the cutscene"
end

return AdminSave
