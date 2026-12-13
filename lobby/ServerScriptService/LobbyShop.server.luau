-- LOBBY: the gem SHOP and the GARAGE (★ made by Claude). See Config: C.Cosmetics.
--   SHOP   (prompt on Workspace.Lobby.Room.ShopBlock / the Shop fixture): buy cosmetics with GEMS.
--   GARAGE (prompt on the Garage fixture): put on what you own, one per slot (eraser, jetpack, drone, hat, effect).
-- Everything is stored in the class record's cos field and changed through LobbyClass's atomic Mutate (one UpdateAsync on
-- the class record), so it uses the same gem rule as class spins: the price goes onto gemSpent and the game place takes the
-- gems off (ClassServer settleGems). Free gems = SavedGems - (gemSpent - GemPaid).
-- Remotes.Cosmetic (RemoteEvent): server -> client ("open", "SHOP" | "GARAGE") ("bought", id);
--   client -> server ("Buy", id) ("Equip", id) ("Unequip", slot)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local remote = Instance.new("RemoteEvent")
remote.Name = "Cosmetic"
remote.Parent = RS:WaitForChild("Remotes")

local mutateFn = script.Parent:WaitForChild("LobbyClass"):WaitForChild("Mutate") :: BindableFunction
local function mutate(player: Player, fn: (any) -> any): (boolean, any)
	return mutateFn:Invoke(player, fn)
end

local function freeGems(player: Player, r: any): number?
	local saved = player:GetAttribute("SavedGems")
	if typeof(saved) ~= "number" then
		return nil -- main save not loaded (yet)
	end
	return saved - (r.gemSpent - (player:GetAttribute("GemPaid") or 0))
end

-- Robux purchase (2026-12-01): MarketplaceServer's ProcessReceipt -> GrantCosmetic:Invoke(player, id) -> true when saved.
-- Already owned (bought with gems meanwhile): the gem price is given back as gems.
local grantCos = Instance.new("BindableFunction")
grantCos.Name = "GrantCosmetic"
grantCos.OnInvoke = function(player: Player, id: string): boolean
	local item = C.CosmeticById[id]
	if not item then
		return false
	end
	local had = false
	local ok = mutate(player, function(r)
		if r.cos.owned[item.id] then
			had = true
			r.gemSpent -= item.price
			return true
		end
		r.cos.owned[item.id] = true
		if r.cos.eq[item.slot] == "" then
			r.cos.eq[item.slot] = item.id
		end
		return true
	end)
	if ok then
		if had then
			Data.notify(player, "You already own " .. item.name .. ": +" .. item.price .. " Gems instead", "quest")
		else
			remote:FireClient(player, "bought", item.id)
			Data.notify(player, "Bought " .. item.name .. "! Change what you wear in the GARAGE", "quest")
		end
	end
	return ok == true
end
grantCos.Parent = script

local last: { [Player]: number } = {}
remote.OnServerEvent:Connect(function(player: Player, action: any, arg: any)
	if typeof(action) ~= "string" or typeof(arg) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (last[player] or 0) < 0.3 then
		return
	end
	last[player] = now

	if action == "Buy" then
		local item = C.CosmeticById[arg]
		if not item then
			return
		end
		local why = "Not enough gems"
		local ok = mutate(player, function(r)
			if r.cos.owned[item.id] then
				why = "You already own " .. item.name
				return nil
			end
			local free = freeGems(player, r)
			if not free then
				why = "Gems not loaded yet, try again"
				return nil
			end
			if free < item.price then
				return nil
			end
			r.gemSpent += item.price
			r.cos.owned[item.id] = true
			if r.cos.eq[item.slot] == "" then
				r.cos.eq[item.slot] = item.id -- nothing worn in that slot yet: put it on
			end
			return true
		end)
		if ok then
			remote:FireClient(player, "bought", item.id)
			Data.notify(player, "Bought " .. item.name .. "! Change what you wear in the GARAGE", "info")
		else
			Data.notify(player, why, "warn")
		end
	elseif action == "Equip" then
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
	end
end)
Players.PlayerRemoving:Connect(function(p)
	last[p] = nil
end)

-- prompts on the two fixtures (made here, so rebuilding the lobby room cannot lose them)
local function biggestPart(m: Instance): BasePart?
	local best, size = nil, 0
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Size.Magnitude > size then
			best, size = d, d.Size.Magnitude
		end
	end
	return best
end
local function addPrompt(part: BasePart?, actionText: string, objectText: string, mode: string)
	if not part then
		warn("ERASE THE BOARD: no part for the " .. mode .. " prompt")
		return
	end
	local p = part:FindFirstChild("CosPrompt") :: ProximityPrompt?
	if not p then
		p = Instance.new("ProximityPrompt")
		p.Name = "CosPrompt"
		p.Parent = part
	end
	local prompt = p :: ProximityPrompt
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player)
		remote:FireClient(player, "open", mode)
	end)
end
local room = workspace:WaitForChild("Lobby"):WaitForChild("Room")
local fixtures = room:WaitForChild("Fixtures")
local shopPart = room:FindFirstChild("ShopBlock") :: BasePart?
addPrompt(shopPart or biggestPart(fixtures:WaitForChild("Shop")), "Open shop", "GEM SHOP", "SHOP")
addPrompt(biggestPart(fixtures:WaitForChild("Garage")), "Open garage", "GARAGE", "GARAGE")
