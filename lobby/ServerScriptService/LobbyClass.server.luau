-- LOBBY: Class station. Workspace.Lobby.ClassPrompt.ChooseClass (ProximityPrompt) opens the class window on the
-- player's screen. Classes are ROLLED: a spin costs C.SpinCost GEMS and fills a slot with a random class
-- (C.rollClass); more slots can be opened with gems; clicking a slot with a class makes it the active class.
-- Gems: the lobby only READS the main save. Spending adds to the class record's gemSpent; the game place takes the
-- gems off later (ClassServer settleGems). Free gems here = saved gems - (gemSpent - GemPaid), shown in the Gems attribute
-- (the lobby never saves, so changing that attribute is display only). The saved value is kept in attribute SavedGems.
-- Everything lives in the class record (DataStore C.ClassStore, key u_<UserId>, see Config.classRecord), which the GAME place
-- reads when you join. It is a separate key on purpose: the lobby never touches the main save, and
-- every change here is an UpdateAsync on just this record, so the game and the lobby cannot overwrite each other.
-- Remotes.ClassPick (RemoteEvent): server -> client ("open") ("spun", slot, classId, duplicate); client -> server (action, slot)
--   actions: "Spin" (fill the slot with a random class), "Activate" (use the slot's class), "Unequip" (no class), "Outfit" (wear the class outfit on/off), "Unlock" (open the next slot)

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)
local Outfit = require(script.Parent.Core.Outfit)

local remote = Instance.new("RemoteEvent")
remote.Name = "ClassPick"
remote.Parent = RS:WaitForChild("Remotes")

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(C.ClassStore)
	end)
	if ok then
		store = result
	else
		warn("ERASE THE BOARD: class store unavailable, classes will not be saved:", result)
	end
end

local rng = Random.new()
local savedGems: { [Player]: number } = {} -- gems in the main save when the lobby loaded it (nil = not loaded / failed)

local function freeGems(player: Player, r: any): number
	local s = savedGems[player]
	if not s then
		return 0
	end
	return s - (r.gemSpent - (player:GetAttribute("GemPaid") or 0))
end
local function showGems(player: Player, r: any)
	if savedGems[player] and player.Parent then
		player:SetAttribute("Gems", math.max(0, freeGems(player, r)))
	end
end
local records: { [Player]: any } = {} -- latest record per player (also the only copy when the store is down)

local function key(player: Player): string
	return "u_" .. player.UserId
end

local function load(player: Player)
	local rec = C.classRecord(nil)
	if store then
		local ok, saved = pcall(function()
			return (store :: DataStore):GetAsync(key(player))
		end)
		if ok then
			rec = C.classRecord(saved)
		end
	end
	if player.Parent then
		records[player] = rec
		C.applyClassRecord(player, rec)
	end
	-- wait for the main save (LobbyServer loads it read only) to know the player's gems
	for _ = 1, 60 do
		local st = Data.status(player)
		if not player.Parent or st == "ready" or st == "failed" then
			break
		end
		task.wait(0.5)
	end
	if player.Parent and Data.status(player) == "ready" then
		savedGems[player] = player:GetAttribute("Gems") or 0
		player:SetAttribute("SavedGems", savedGems[player])
		showGems(player, records[player])
	end
end
Players.PlayerAdded:Connect(function(p)
	task.spawn(load, p)
	Outfit.watch(p) -- the player wears their class in the lobby too
end)
for _, p in Players:GetPlayers() do
	task.spawn(load, p)
	Outfit.watch(p)
end

-- run fn(record) as one atomic change; fn returns a result (anything but nil) or nil to cancel without saving
local function mutate(player: Player, fn: (any) -> any): (boolean, any)
	local result
	if store then
		local ok, saved = pcall(function()
			return (store :: DataStore):UpdateAsync(key(player), function(old)
				local r = C.classRecord(old)
				result = fn(r)
				if result == nil then
					return nil
				end
				return r
			end)
		end)
		if not ok then
			warn("ERASE THE BOARD: could not save class record for", player.Name, saved)
			return false, nil
		end
		if result == nil then
			return false, nil
		end
		records[player] = C.classRecord(saved)
	else
		local r = records[player] or C.classRecord(nil)
		result = fn(r)
		if result == nil then
			return false, nil
		end
		records[player] = r
	end
	if player.Parent then
		C.applyClassRecord(player, records[player])
		showGems(player, records[player])
	end
	return true, result
end

-- one class spin. paid = true: bought with Robux (Class Spin product, MarketplaceServer -> RobuxSpin), no gems taken.
-- Returns true when the spin happened (or, for a paid spin by someone who owns every class, the refund was given).
local function doSpin(player: Player, paid: boolean): boolean
	local slot = 0
	local ownsAll = false
	local ok, id = mutate(player, function(r)
		if not paid and freeGems(player, r) < C.SpinCost then
			return nil
		end
		local owned: { [string]: boolean } = {}
		local free = 0
		for i = 1, C.MaxSlots do
			if r.slots[i] ~= "" then
				owned[r.slots[i]] = true
			elseif free == 0 then
				free = i
			end
		end
		if free == 0 then
			ownsAll = true
			if paid then
				r.gemSpent -= C.SpinCost * 2 -- owns every class already: the Robux spin becomes gems instead
				return "refund"
			end
			return nil -- owns every class (the client greys the button out)
		end
		-- every class is in the draw at its normal chance, also the ones you own (user's call, 2026-11-26):
		-- a class you already have is a DUPLICATE: the gems are spent and nothing changes
		local rolled = C.rollClass(rng, nil, C.luckMultiplier(player))
		if not paid then
			r.gemSpent += C.SpinCost
		end
		if owned[rolled] then
			slot = 0
			return rolled
		end
		r.slots[free] = rolled -- kept in MY CLASSES; equipping is the player's choice
		slot = free
		if r.active == 0 then
			r.active = free -- first class ever: wear it; after that the player chooses in MY CLASSES
		end
		return rolled
	end)
	if ok and id == "refund" then
		Data.notify(player, "You own every class! +" .. (C.SpinCost * 2) .. " Gems instead", "quest")
		return true
	elseif ok then
		remote:FireClient(player, "spun", slot, id, slot == 0) -- last value: true = a duplicate (nothing new)
		return true
	end
	if not paid then
		Data.notify(player, if savedGems[player] then "Not enough gems" else "Gems not loaded yet, try again", "warn")
	end
	return false
end

-- Robux spin (2026-11-30): MarketplaceServer's ProcessReceipt calls this after a Class Spin purchase
local robuxSpin = Instance.new("BindableFunction")
robuxSpin.Name = "RobuxSpin"
robuxSpin.OnInvoke = function(player: Player): boolean
	if not records[player] then
		return false -- record not loaded yet: Roblox retries the receipt later
	end
	return doSpin(player, true)
end
robuxSpin.Parent = script

local last: { [Player]: number } = {}
remote.OnServerEvent:Connect(function(player: Player, action: any, slot: any)
	if typeof(action) ~= "string" or typeof(slot) ~= "number" or slot ~= slot then
		return
	end
	slot = math.floor(slot)
	if slot < 1 or slot > C.MaxSlots or not records[player] then
		return
	end
	local now = os.clock()
	if now - (last[player] or 0) < 0.4 then
		return
	end
	last[player] = now

	if action == "Spin" then
		doSpin(player, false)
	elseif action == "Activate" then
		mutate(player, function(r)
			if slot > r.slotsOpen or r.slots[slot] == "" then
				return nil
			end
			r.active = slot
			return true
		end)
	elseif action == "Unequip" then
		mutate(player, function(r)
			if r.active < 1 then
				return nil
			end
			r.active = -1
			return true
		end)
	elseif action == "Outfit" then
		mutate(player, function(r)
			r.outfit = not r.outfit
			return true
		end)
	elseif action == "Unlock" then
		local ok = mutate(player, function(r)
			local cost = C.SlotCosts[slot]
			if slot ~= r.slotsOpen + 1 or not cost or freeGems(player, r) < cost then
				return nil
			end
			r.gemSpent += cost
			r.slotsOpen = slot
			return true
		end)
		if not ok then
			Data.notify(player, "Cannot open that slot yet", "warn")
		end
	end
end)
-- admin panel (LobbyAdmin) changes the record through the same atomic path: script.Mutate:Invoke(player, fn)
local mutateFn = Instance.new("BindableFunction")
mutateFn.Name = "Mutate"
mutateFn.OnInvoke = function(player: Player, fn: (any) -> any)
	return mutate(player, fn)
end
mutateFn.Parent = script

Players.PlayerRemoving:Connect(function(p)
	records[p] = nil
	last[p] = nil
	savedGems[p] = nil
end)

local prompt = workspace:WaitForChild("Lobby"):WaitForChild("ClassPrompt"):WaitForChild("ChooseClass") :: ProximityPrompt
prompt.Triggered:Connect(function(player: Player)
	remote:FireClient(player, "open")
end)

