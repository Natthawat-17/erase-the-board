-- LOBBY: Pet Gacha Capsule Machine (Workspace.Lobby.Room.VoxelShowcases.PetGachaShowcase).
-- Supports 4 Classic Studded Eggs (Spirit, Wild, Ocean, Dino), x1 / x3 / x10 Multi-Hatch, Guaranteed Epic+ Pity every 10 eggs,
-- Equip / Unequip / EquipBest, using LobbyClass.Mutate (atomic UpdateAsync on C.ClassStore).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local remote = Instance.new("RemoteEvent")
remote.Name = "PetGacha"
remote.Parent = RS:WaitForChild("Remotes")

local mutateFn = script.Parent:WaitForChild("LobbyClass"):WaitForChild("Mutate") :: BindableFunction
local function mutate(player: Player, fn: (any) -> any): (boolean, any)
	return mutateFn:Invoke(player, fn)
end

local function freeGems(player: Player, r: any): number?
	local saved = player:GetAttribute("SavedGems")
	if typeof(saved) ~= "number" then
		return nil
	end
	return saved - (r.gemSpent - (player:GetAttribute("GemPaid") or 0))
end

local function priceFor(egg: any, count: number): number?
	if count == 1 then
		return egg.price
	elseif count == 3 then
		return egg.price3 or (egg.price * 3)
	elseif count == 10 then
		return egg.price10 or (egg.price * 10)
	end
	return nil
end

local rng = Random.new()
local last: { [Player]: number } = {}

-- Hatch `count` eggs for a player. paid = true: bought with Robux (MarketplaceServer -> GrantEggs), no gems taken;
-- `from` = the player who gifted them. Returns true when the pets were saved.
local function hatchEggs(player: Player, egg: any, count: number, cost: number, paid: boolean, from: Player?): boolean
	local why = "Not enough gems! Need " .. C.comma(cost) .. " Gems"
	local shortBy: number? = nil -- free gems when they could not pay (client offers a gem pack)
	local ok, res = mutate(player, function(r)
		if not paid then
			local free = freeGems(player, r)
			if not free then
				why = "Gems not loaded yet, try again"
				return nil
			end
			if free < cost then
				shortBy = free
				return nil
			end
		end
		local results = {}
		local totalRefund = 0
		local pity = r.pets.pity or 0
		for _ = 1, count do
			pity += 1
			local hitPity = pity >= C.PetPityTarget
			local id = C.rollPetForEgg(egg.id, rng, hitPity, C.luckMultiplier(player))
			local pInfo = C.PetById[id]
			if hitPity or (pInfo and (pInfo.rarity == "Epic" or pInfo.rarity == "Legendary")) then
				pity = 0
			end
			local isNew = (r.pets.owned[id] or 0) == 0
			local refund = if isNew then 0 else (egg.refund or C.PetDuplicateRefund)
			totalRefund += refund
			r.pets.owned[id] = (r.pets.owned[id] or 0) + 1
			if r.pets.eq == "" then
				r.pets.eq = id
			end
			table.insert(results, { id = id, isNew = isNew, refund = refund, pityHit = hitPity })
		end
		r.pets.pity = pity
		if paid then
			r.gemSpent -= totalRefund -- duplicate refunds still pay out as gems
		else
			r.gemSpent += math.max(0, cost - totalRefund)
		end
		return { eggId = egg.id, results = results, totalRefund = totalRefund }
	end)
	if ok and typeof(res) == "table" then
		remote:FireClient(player, "hatched", res.eggId, res.results, res.totalRefund)
		if from then
			Data.notify(player, "🎁 " .. from.DisplayName .. " gifted you " .. count .. " " .. egg.name .. "!", "quest")
			Data.notify(from, "🎁 Gift sent to " .. player.DisplayName .. "!", "quest")
		end
		return true
	end
	if not paid then
		Data.notify(player, why, "warn")
		if shortBy then
			remote:FireClient(player, "needGems", cost, shortBy)
		end
	end
	return false
end

-- Robux eggs (2026-11-30): C.Robux.SpiritEgg is sold for Robux only (1/3/10/50 + gift products)
local function isRobuxEgg(eggId: string): boolean
	return C.Robux ~= nil and C.Robux.SpiritEgg ~= nil and C.Robux.SpiritEgg.egg == eggId
end
local grantEggs = Instance.new("BindableFunction")
grantEggs.Name = "GrantEggs"
-- MarketplaceServer's ProcessReceipt: GrantEggs:Invoke(target, eggId, count, giftFrom?) -> true when saved
grantEggs.OnInvoke = function(player: Player, eggId: string, count: number, from: Player?): boolean
	local egg = C.PetEggById[eggId]
	if not egg or typeof(count) ~= "number" or count < 1 or count > 100 then
		return false
	end
	return hatchEggs(player, egg, math.floor(count), 0, true, from)
end
grantEggs.Parent = script

remote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	if typeof(action) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (last[player] or 0) < 0.35 then
		return
	end
	last[player] = now

	if action == "Hatch" then
		local eggId = if typeof(arg1) == "string" and C.PetEggById[arg1] then arg1 else "Spirit"
		local count = if typeof(arg2) == "number" then math.floor(arg2) else 1
		local egg = C.PetEggById[eggId]
		local cost = priceFor(egg, count)
		if not egg or not cost then
			return
		end
		if isRobuxEgg(eggId) then
			Data.notify(player, egg.name .. " is bought with Robux", "info")
			return
		end
		hatchEggs(player, egg, count, cost, false, nil)
	elseif action == "Equip" then
		if typeof(arg1) ~= "string" then
			return
		end
		local pet = C.PetById[arg1]
		if not pet then
			return
		end
		local ok = mutate(player, function(r)
			if (r.pets.owned[pet.id] or 0) <= 0 or r.pets.eq == pet.id then
				return nil
			end
			r.pets.eq = pet.id
			return true
		end)
		if ok then
			Data.notify(player, "Equipped " .. pet.name .. " (" .. pet.bonusText .. ")", "info")
		end
	elseif action == "EquipBest" then
		local bestPet: any = nil
		local ok = mutate(player, function(r)
			local top, topPower = nil, -1
			for id, cnt in r.pets.owned do
				local p = C.PetById[id]
				if cnt > 0 and p and (p.power or 0) > topPower then
					top, topPower = p, (p.power or 0)
				end
			end
			if not top or r.pets.eq == top.id then
				return nil
			end
			r.pets.eq = top.id
			bestPet = top
			return true
		end)
		if ok and bestPet then
			Data.notify(player, "Equipped best pet: " .. bestPet.name .. "!", "info")
		end
	elseif action == "Unequip" then
		mutate(player, function(r)
			if r.pets.eq == "" then
				return nil
			end
			r.pets.eq = ""
			return true
		end)
	end
end)

Players.PlayerRemoving:Connect(function(p)
	last[p] = nil
end)

task.spawn(function()
	local lobby = workspace:WaitForChild("Lobby", 15)
	local room = lobby and lobby:WaitForChild("Room", 15)
	local showcases = room and room:WaitForChild("VoxelShowcases", 15)
	local showcase = showcases and showcases:WaitForChild("PetGachaShowcase", 15)
	if not showcase or not showcase:IsA("Model") then
		warn("ERASE THE BOARD: PetGachaShowcase not found for PetGachaPrompt")
		return
	end

	local anchor = showcase:FindFirstChild("PetGachaPromptAnchor") :: BasePart?
	if not anchor then
		local cf, _ = showcase:GetBoundingBox()
		local p = Instance.new("Part")
		p.Name = "PetGachaPromptAnchor"
		p.Size = Vector3.new(2, 2, 2)
		p.CFrame = CFrame.new(cf.Position.X, 5.5, cf.Position.Z)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Parent = showcase
		anchor = p
	end

	local prompt = (anchor :: BasePart):FindFirstChild("PetGachaPrompt") :: ProximityPrompt?
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PetGachaPrompt"
		prompt.Parent = anchor
	end
	local pp = prompt :: ProximityPrompt
	pp.ActionText = "Open Pet Shop"
	pp.ObjectText = "PET EGGS"
	pp.HoldDuration = 0
	pp.MaxActivationDistance = 16
	pp.RequiresLineOfSight = false
	pp.Triggered:Connect(function(player)
		remote:FireClient(player, "open")
	end)
end)
