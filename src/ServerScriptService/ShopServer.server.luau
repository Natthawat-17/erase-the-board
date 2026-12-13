-- Handles upgrade purchases from the Upgrades panel.
-- Cleaning tools (upgrades with a `tool` field) are bought once; after that the same button equips them.

local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local busy: { [Player]: boolean } = {}

RS.Remotes.Buy.OnServerInvoke = function(player: Player, id: any)
	if typeof(id) ~= "string" or busy[player] then
		return false, "Busy"
	end
	local u = C.UpgradeById[id]
	if not u then
		return false, "Unknown upgrade"
	end
	busy[player] = true
	local level = Data.level(player, id)
	local ok, msg = false, ""
	local wallet = if u.gems then "Gems" else "Cents"
	if u.consumable then
		-- Cash Boost: adds time, can be bought again
		local cost = C.cost(u, 0)
		local have = player:GetAttribute(wallet) or 0
		local now = os.time()
		local untilTime = math.max(now, player:GetAttribute("BoostUntil") or 0)
		if untilTime - now + C.BoostSeconds > C.BoostMaxSeconds then
			msg = "Boost is already full (1 hour max)"
		elseif have < cost then
			msg = "Need " .. (cost - have) .. " more gems"
		else
			player:SetAttribute(wallet, have - cost)
			player:SetAttribute("BoostUntil", untilTime + C.BoostSeconds)
			local left = untilTime + C.BoostSeconds - now
			ok, msg = true, string.format("x2 cash for %d:%02d!", left // 60, left % 60)
		end
	elseif u.tool and level >= 1 then
		-- already owned: the button equips it
		player:SetAttribute("ToolEquipped", id)
		ok, msg = true, u.name .. " equipped!"
	elseif level >= u.max then
		msg = "Already maxed"
	elseif u.requires and Data.level(player, u.requires) < 1 then
		msg = "Buy the " .. C.UpgradeById[u.requires].name .. " first"
	elseif u.world and u.world ~= C.World then
		msg = "Only sold in World " .. u.world
	else
		local cost = C.cost(u, level)
		local cents = player:GetAttribute(wallet) or 0
		if cents < cost then
			msg = if u.gems then "Need " .. (cost - cents) .. " more gems" else "Need " .. C.money(cost - cents) .. " more"
		else
			if u.gems then
				player:SetAttribute("Gems", cents - cost)
			else
				Data.addCents(player, -cost)
			end
			if u.team then
				RS:SetAttribute("Team_" .. id, level + 1)
				Data.notifyAll(player.DisplayName .. " upgraded " .. u.name .. " for the crew!", "quest")
			else
				player:SetAttribute(id, level + 1)
				if u.tool then
					player:SetAttribute("ToolEquipped", id) -- new tools are equipped straight away
				end
			end
			ok, msg = true, u.name .. (if u.tool then " bought!" elseif u.tab == "Zones" then " unlocked!" elseif id == "CleanerCart" then " bought! Equip it from your hotbar" else " upgraded!")
			Data.quest(player, "buy:" .. id, 1)
		end
	end
	busy[player] = nil
	return ok, msg
end

game:GetService("Players").PlayerRemoving:Connect(function(p)
	busy[p] = nil
end)

-- Robux purchase (2026-12-01): MarketplaceServer's ProcessReceipt -> GrantUpgrade:Invoke(player, id) for a GEM upgrade:
-- +1 level (Cash Boost: +10 min). Already maxed: the gems of its last level are given instead. Returns true when given.
local grant = Instance.new("BindableFunction")
grant.Name = "GrantUpgrade"
grant.OnInvoke = function(player: Player, id: string): boolean
	local u = C.UpgradeById[id]
	if not u or not u.gems or player:GetAttribute("DataLoaded") ~= true then
		return false -- unknown, or the save is not loaded yet (Roblox retries the receipt)
	end
	if u.consumable then
		local now = os.time()
		local untilTime = math.max(now, player:GetAttribute("BoostUntil") or 0)
		player:SetAttribute("BoostUntil", math.min(untilTime + C.BoostSeconds, now + C.BoostMaxSeconds))
		Data.notify(player, "x2 cash boost +10 min!", "quest")
		return true
	end
	local level = Data.level(player, id)
	if level >= u.max then
		local refund = C.cost(u, u.max - 1)
		player:SetAttribute("Gems", (player:GetAttribute("Gems") or 0) + refund)
		Data.notify(player, u.name .. " is already maxed: +" .. refund .. " Gems instead", "quest")
		return true
	end
	player:SetAttribute(id, level + 1)
	Data.notify(player, u.name .. " upgraded to level " .. (level + 1) .. "!", "quest")
	Data.quest(player, "buy:" .. id, 1)
	return true
end
grant.Parent = script
