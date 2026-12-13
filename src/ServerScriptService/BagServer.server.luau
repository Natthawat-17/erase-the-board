-- BAG (made by Claude, 2026-12-01): one inventory for everything you own, in the Lobby AND every world.
-- Remotes.Bag (RemoteEvent), client -> server:
--   ("Equip", cosmeticId)   wear a cosmetic you own (eraser, jetpack, drone, hat, effect, trail) in its slot
--   ("Unequip", slot)       take that slot off
--   ("Pet", petId)          follow pet ("" = none)
--   ("Use", potionId)       drink a potion: +C.PotionSeconds on its timer (stacks up to C.PotionMaxSeconds)
-- Everything lives in the class record (DataStore C.ClassStore, key u_<UserId>, see Config.classRecord), changed with one
-- atomic UpdateAsync: in the Lobby through LobbyClass.Mutate (same path as the shop), in a world directly here.
-- Nothing here spends gems (buying is the Lobby's job), so the gemSpent economy is untouched.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local SSS = game:GetService("ServerScriptService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Data = require(SSS:WaitForChild("Core"):WaitForChild("Data"))

local remotes = RS:WaitForChild("Remotes")
local remote = remotes:FindFirstChild("Bag") or Instance.new("RemoteEvent")
remote.Name = "Bag"
remote.Parent = remotes

-- the atomic record change: Lobby = LobbyClass.Mutate, world = UpdateAsync here
local lobbyClass = SSS:FindFirstChild("LobbyClass")
local lobbyMutate = lobbyClass and lobbyClass:WaitForChild("Mutate", 10) :: BindableFunction?
local store: DataStore? = nil
if not lobbyMutate then
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(C.ClassStore)
	end)
	if ok then
		store = res
	end
end

local function mutate(player: Player, fn: (any) -> any): (boolean, any)
	if lobbyMutate then
		return lobbyMutate:Invoke(player, fn)
	end
	if not store then
		return false, nil
	end
	local result
	local ok, saved = pcall(function()
		return (store :: DataStore):UpdateAsync("u_" .. player.UserId, function(old)
			local r = C.classRecord(old)
			result = fn(r)
			if result == nil then
				return nil
			end
			return r
		end)
	end)
	if not ok then
		warn("ERASE THE BOARD: BAG could not save for", player.Name, saved)
		return false, nil
	end
	if result == nil then
		return false, nil
	end
	if player.Parent and saved then
		C.applyClassRecord(player, C.classRecord(saved))
	end
	return true, result
end

local last: { [Player]: number } = {}
remote.OnServerEvent:Connect(function(player: Player, action: any, arg: any)
	if typeof(action) ~= "string" or typeof(arg) ~= "string" or #arg > 40 then
		return
	end
	local now = os.clock()
	if now - (last[player] or 0) < 0.3 then
		return
	end
	last[player] = now

	if action == "Equip" then
		local item = C.CosmeticById[arg]
		if not item then
			return
		end
		mutate(player, function(r)
			if not r.cos.owned[item.id] or r.cos.eq[item.slot] == item.id then
				return nil
			end
			r.cos.eq[item.slot] = item.id
			return true
		end)
	elseif action == "Unequip" then
		if not table.find(C.CosSlots, arg) then
			return
		end
		mutate(player, function(r)
			if r.cos.eq[arg] == "" then
				return nil
			end
			r.cos.eq[arg] = ""
			return true
		end)
	elseif action == "Pet" then
		if arg ~= "" and (not C.PetById[arg] or C.isRidePet(arg)) then
			return -- ride pets are Cleaner Cart skins ("Ride")
		end
		mutate(player, function(r)
			if arg ~= "" and (r.pets.owned[arg] or 0) <= 0 then
				return nil
			end
			if r.pets.eq == arg then
				return nil
			end
			r.pets.eq = arg
			return true
		end)
	elseif action == "Ride" or action == "RideBest" then
		-- 2026-12-02: Cleaner Cart skin = an owned Dino (ride) pet, "" = plain cart
		if action == "Ride" and arg ~= "" and not C.isRidePet(arg) then
			return
		end
		local picked = ""
		mutate(player, function(r)
			local id = arg
			if action == "RideBest" then
				local top = -1
				for pid, n in r.pets.owned do
					local p = C.PetById[pid]
					if n > 0 and p and C.isRidePet(pid) and (p.power or 0) > top then
						id, top = pid, p.power or 0
					end
				end
			end
			if id ~= "" and (r.pets.owned[id] or 0) <= 0 then
				return nil
			end
			if (r.pets.ride or "") == id then
				return nil
			end
			r.pets.ride = id
			picked = id
			return true
		end)
		if picked ~= "" then
			Data.notify(player, "Riding " .. C.PetById[picked].name .. "! Use your Cleaner Cart in a world.", "quest")
		end
	elseif action == "Use" then
		local pot = C.PotionById[arg]
		if not pot then
			return
		end
		local why = "You have no " .. pot.name
		local ok = mutate(player, function(r)
			r.potions = r.potions or C.potionRecord(nil)
			if (r.potions.owned[pot.id] or 0) < 1 then
				return nil
			end
			local t = os.time()
			local from = math.max(t, r.potions.active[pot.id] or 0)
			if from - t >= C.PotionMaxSeconds - 60 then
				why = pot.name .. " is already maxed (" .. math.floor(C.PotionMaxSeconds / 60) .. " min)"
				return nil
			end
			r.potions.owned[pot.id] -= 1
			if r.potions.owned[pot.id] <= 0 then
				r.potions.owned[pot.id] = nil
			end
			r.potions.active[pot.id] = math.min(from + C.PotionSeconds, t + C.PotionMaxSeconds)
			return true
		end)
		if ok then
			Data.notify(player, pot.name .. ": " .. pot.effect .. " for " .. math.floor(C.PotionSeconds / 60) .. " min!", "quest")
		else
			Data.notify(player, why, "warn")
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	last[p] = nil
end)

