--!strict
-- ERASE THE BOARD: Unified Robux Monetization Server (runs identically in Lobby & Worlds 1, 2, 3).
-- Handles:
--   * 10 GamePasses (6 live Creator Hub IDs + 4 new passes ready for IDs)
--   * 10 Developer Products (Starter Pack, Trail Bundle, 4 Gem Packs, Server 2x Cash/Speed, Summon Boss, Mega Board Wipe)
--   * GamePass Gifting to any player in the server (persisted permanently in ETBRobux_v1)
--   * Golden [VIP] overhead tag + Rainbow / Gold Sparkle character trails
--   * Safe Studio Test Mode when passId/productId == 0 (NEVER grants free items in live servers)

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local MarketplaceService = game:GetService("MarketplaceService")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Data = require(SSS:WaitForChild("Core"):WaitForChild("Data"))

local remotes = RS:WaitForChild("Remotes")
local storeRemote = remotes:FindFirstChild("RobuxStore") :: RemoteEvent?
if not storeRemote then
	storeRemote = Instance.new("RemoteEvent")
	storeRemote.Name = "RobuxStore"
	storeRemote.Parent = remotes
end

local IS_LOBBY = SSS:FindFirstChild("LobbyServer") ~= nil
local IS_STUDIO = RunService:IsStudio()

local robuxStore: DataStore? = nil
pcall(function()
	robuxStore = DataStoreService:GetDataStore("ETBRobux_v1")
end)

local pendingGifts: { [number]: { targetUserId: number, passId: string } } = {}
local playerRecords: { [number]: any } = {}
local lastAction: { [Player]: number } = {}

local function defaultRecord()
	return {
		v = 1,
		giftedPasses = {} :: { [string]: boolean },
		oneTime = {} :: { [string]: boolean },
		trail = "Off",
		autoSellOff = false,
		receipts = {} :: { [string]: boolean },
	}
end

local function normalizeRecord(raw: any): any
	local r = defaultRecord()
	if typeof(raw) ~= "table" then
		return r
	end
	if typeof(raw.giftedPasses) == "table" then
		for k, v in raw.giftedPasses do
			if typeof(k) == "string" and v == true then r.giftedPasses[k] = true end
		end
	end
	if typeof(raw.oneTime) == "table" then
		for k, v in raw.oneTime do
			if typeof(k) == "string" and v == true then r.oneTime[k] = true end
		end
	end
	if raw.trail == "Gold" or raw.trail == "Rainbow" or raw.trail == "Off" then
		r.trail = raw.trail
	end
	r.autoSellOff = raw.autoSellOff == true
	if typeof(raw.receipts) == "table" then
		for k, v in raw.receipts do
			if typeof(k) == "string" and v == true then r.receipts[k] = true end
		end
	end
	return r
end

local function updateRobuxRecord(userId: number, mutator: (any) -> boolean): (boolean, any)
	local cached = playerRecords[userId] or defaultRecord()
	if not robuxStore then
		local ok = mutator(cached)
		playerRecords[userId] = cached
		return ok, cached
	end
	local finalRec = cached
	local ok, err = pcall(function()
		robuxStore:UpdateAsync("u_" .. userId, function(old)
			local r = normalizeRecord(old)
			if not mutator(r) then
				finalRec = r
				return nil
			end
			-- Keep receipt map compact
			local cnt = 0
			for _ in r.receipts do cnt += 1 end
			if cnt > 45 then
				local keep, n = {}, 0
				for k in r.receipts do
					n += 1
					if n > cnt - 35 then keep[k] = true end
				end
				r.receipts = keep
			end
			finalRec = r
			return r
		end)
	end)
	if not ok then
		warn("ERASE THE BOARD [MarketplaceServer]: UpdateAsync failed:", err)
		mutator(cached)
		playerRecords[userId] = cached
		return false, cached
	end
	playerRecords[userId] = finalRec
	return true, finalRec
end

-- Visual Perks: Golden [VIP] Tag & Sparkle/Rainbow Character Trail ---------------------------------------------------
local function applyCharacterCosmetics(player: Player, char: Model)
	local head = char:WaitForChild("Head", 5)
	local hrp = char:WaitForChild("HumanoidRootPart", 5)

	-- 1. Golden [VIP] Overhead Tag
	if head and head:IsA("BasePart") then
		local existing = head:FindFirstChild("ETB_VIPTag")
		-- VIP now shows inside the UIverse overhead tag (OverheadTags) when that kit is installed (2026-11-30)
		if player:GetAttribute("GP_VIP") == true and not RS:FindFirstChild("OverheadTags") then
			if not existing then
				local bb = Instance.new("BillboardGui")
				bb.Name = "ETB_VIPTag"
				bb.Size = UDim2.fromOffset(110, 30)
				bb.StudsOffset = Vector3.new(0, 2.7, 0)
				bb.MaxDistance = 90
				bb.AlwaysOnTop = false
				bb.Parent = head
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(1, 1)
				lbl.BackgroundTransparency = 1
				lbl.Text = "★ VIP ★"
				lbl.TextScaled = true
				lbl.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
				lbl.TextColor3 = Color3.fromRGB(255, 220, 60)
				local st = Instance.new("UIStroke")
				st.Thickness = 2.4
				st.Color = Color3.fromRGB(70, 38, 0)
				st.Parent = lbl
				lbl.Parent = bb
			end
		elseif existing then
			existing:Destroy()
		end
	end

	-- 2. Golden / Rainbow Character Trail
	if hrp and hrp:IsA("BasePart") then
		for _, n in ipairs({ "ETB_Trail", "ETB_TrailA0", "ETB_TrailA1", "ETB_TrailSpark" }) do
			local old = hrp:FindFirstChild(n)
			if old then old:Destroy() end
		end
		local active = player:GetAttribute("ActiveTrail")
		local canGold = player:GetAttribute("GP_VIP") == true or player:GetAttribute("Own_StarterPack") == true or player:GetAttribute("Own_TrailBundle") == true
		local canRainbow = player:GetAttribute("Own_TrailBundle") == true
		if (active == "Gold" and canGold) or (active == "Rainbow" and canRainbow) then
			local a0 = Instance.new("Attachment")
			a0.Name = "ETB_TrailA0"
			a0.Position = Vector3.new(0, 0.15, 0.4) -- width too wide fix (2026-12-01): 0.7 studs, waist height
			a0.Parent = hrp
			local a1 = Instance.new("Attachment")
			a1.Name = "ETB_TrailA1"
			a1.Position = Vector3.new(0, -0.55, 0.4)
			a1.Parent = hrp

			local tr = Instance.new("Trail")
			tr.Name = "ETB_Trail"
			tr.Attachment0 = a0
			tr.Attachment1 = a1
			tr.Lifetime = 0.55
			tr.MinLength = 0.1
			tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) })
			tr.LightEmission = 0.85
			tr.FaceCamera = true
			tr.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.12),
				NumberSequenceKeypoint.new(0.7, 0.45),
				NumberSequenceKeypoint.new(1, 1),
			})
			if active == "Rainbow" then
				tr.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 90)),
					ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 50)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(60, 245, 130)),
					ColorSequenceKeypoint.new(0.75, Color3.fromRGB(65, 195, 255)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(205, 85, 255)),
				})
			else
				tr.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 160)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 195, 45)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 130, 15)),
				})
			end
			tr.Parent = hrp

			local pe = Instance.new("ParticleEmitter")
			pe.Name = "ETB_TrailSpark"
			pe.Rate = 14
			pe.Lifetime = NumberRange.new(0.4, 0.8)
			pe.Speed = NumberRange.new(1.5, 4)
			pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
			pe.LightEmission = 1
			pe.Color = if active == "Rainbow"
				then ColorSequence.new(Color3.fromRGB(130, 240, 255), Color3.fromRGB(255, 110, 240))
				else ColorSequence.new(Color3.fromRGB(255, 235, 120), Color3.fromRGB(255, 165, 20))
			pe.Parent = hrp
		end
	end
end

local function refreshVisuals(player: Player)
	if player.Character then
		task.spawn(applyCharacterCosmetics, player, player.Character)
	end
end

-- Cross-place Gem / Cash Grant Helpers -------------------------------------------------------------------------------
local function grantGems(player: Player, amount: number)
	if amount <= 0 then return end
	if IS_LOBBY then
		-- Lobby does not overwrite main save; record negative gemSpent via LobbyClass.Mutate so gems spend right away AND transfer cleanly to Worlds!
		local lc = SSS:FindFirstChild("LobbyClass")
		local mut = lc and lc:FindFirstChild("Mutate") :: BindableFunction?
		if mut then
			mut:Invoke(player, function(r)
				r.gemSpent = (r.gemSpent or 0) - amount
				return true
			end)
		else
			player:SetAttribute("Gems", (player:GetAttribute("Gems") or 0) + amount)
		end
	else
		player:SetAttribute("Gems", (player:GetAttribute("Gems") or 0) + amount)
	end
end

local function grantCash(player: Player, cents: number)
	if cents <= 0 then return end
	if IS_LOBBY then
		player:SetAttribute("Cents", (player:GetAttribute("Cents") or 0) + cents)
	else
		Data.addCents(player, cents, true)
	end
end

-- Core Pass / Product / Gift Fulfillment -----------------------------------------------------------------------------
local function unlockPassFor(player: Player, passId: string, persistGift: boolean?)
	local gp = C.RobuxPassById[passId]
	if not gp then return end
	player:SetAttribute("GP_" .. passId, true)
	if passId == "VIP" and (player:GetAttribute("ActiveTrail") or "Off") == "Off" then
		player:SetAttribute("ActiveTrail", "Gold")
	end
	if persistGift then
		updateRobuxRecord(player.UserId, function(r)
			r.giftedPasses[passId] = true
			if passId == "VIP" and r.trail == "Off" then r.trail = "Gold" end
			return true
		end)
	end
	refreshVisuals(player)
	storeRemote:FireClient(player, "unlocked", "pass", passId, gp.name)
end

local function triggerWorldBoss(buyer: Player): (boolean, string)
	if IS_LOBBY then
		return false, "Enter World 1, 2, or 3 to summon a boss!"
	end
	local candidates = if C.World == 2
		then { "LibrarianServer", "InkboundServer" }
		elseif C.World == 3 then { "ShogunServer" }
		else { "BossServer" }
	for _, sName in ipairs(candidates) do
		local sc = SSS:FindFirstChild(sName)
		local sp = sc and sc:FindFirstChild("Spawn") :: BindableFunction?
		if sp then
			local ok, msg = sp:Invoke()
			if ok then
				Data.notifyAll("🔥 " .. buyer.DisplayName .. " SUMMONED THE BOSS!", "quest")
				return true, "Boss summoned!"
			end
			return false, tostring(msg or "Boss already active!")
		end
	end
	return false, "No boss available in this place"
end

local function triggerBoardNuke(buyer: Player): (boolean, string)
	if IS_LOBBY then
		return false, "Enter a World to use Mega Board Wipe!"
	end
	local bs = SSS:FindFirstChild("BoardServer")
	local nuke = bs and bs:FindFirstChild("Nuke") :: BindableFunction?
	if not nuke then
		return false, "Board nuke not ready"
	end
	local ok, erased = nuke:Invoke(buyer, 0.40)
	if ok then
		Data.notifyAll("💥 " .. buyer.DisplayName .. " triggered MEGA BOARD WIPE (" .. C.comma(erased or 0) .. " ink)!", "quest")
		return true, "Mega Board Wipe detonated!"
	end
	return false, "Board is resetting — try again in a moment!"
end

local function grantProduct(player: Player, prodId: string): boolean
	local pr = C.RobuxProdById[prodId]
	if not pr then return false end

	if prodId == "StarterPack" then
		updateRobuxRecord(player.UserId, function(r)
			r.oneTime.StarterPack = true
			if r.trail == "Off" then r.trail = "Gold" end
			return true
		end)
		player:SetAttribute("Own_StarterPack", true)
		if (player:GetAttribute("ActiveTrail") or "Off") == "Off" then
			player:SetAttribute("ActiveTrail", "Gold")
		end
		grantGems(player, 150)
		grantCash(player, 50000) -- $500.00
		local cur = math.max(os.time(), player:GetAttribute("BoostUntil") or 0)
		player:SetAttribute("BoostUntil", cur + 900)
		refreshVisuals(player)
		Data.notify(player, "🎉 Starter Pack claimed! +150 Gems, +$500, 15m 2× Cash & Gold Trail!", "quest")
		storeRemote:FireClient(player, "unlocked", "product", prodId, pr.name)
		return true

	elseif prodId == "TrailBundle" then
		updateRobuxRecord(player.UserId, function(r)
			r.oneTime.TrailBundle = true
			r.trail = "Rainbow"
			return true
		end)
		player:SetAttribute("Own_TrailBundle", true)
		player:SetAttribute("ActiveTrail", "Rainbow")
		refreshVisuals(player)
		Data.notify(player, "🌈 Rainbow & Gold Trails unlocked and equipped!", "quest")
		storeRemote:FireClient(player, "unlocked", "product", prodId, pr.name)
		return true

	elseif pr.gems then
		grantGems(player, pr.gems)
		Data.notify(player, "💎 +" .. C.comma(pr.gems) .. " Gems added to your balance!", "quest")
		storeRemote:FireClient(player, "unlocked", "product", prodId, pr.name)
		return true

	elseif prodId == "ServerCash2x" then
		local cur = math.max(os.time(), RS:GetAttribute("ServerCash2xUntil") or 0)
		RS:SetAttribute("ServerCash2xUntil", cur + (pr.duration or 900))
		RS:SetAttribute("ServerCash2xBy", player.DisplayName)
		Data.notifyAll("⚡ " .. player.DisplayName .. " activated SERVER 2× CASH for 15 minutes!", "quest")
		storeRemote:FireClient(player, "unlocked", "product", prodId, pr.name)
		return true

	elseif prodId == "ServerSpeed2x" then
		local cur = math.max(os.time(), RS:GetAttribute("ServerSpeed2xUntil") or 0)
		RS:SetAttribute("ServerSpeed2xUntil", cur + (pr.duration or 900))
		RS:SetAttribute("ServerSpeed2xBy", player.DisplayName)
		Data.notifyAll("⚡ " .. player.DisplayName .. " activated SERVER 2× ERASE SPEED for 15 minutes!", "quest")
		storeRemote:FireClient(player, "unlocked", "product", prodId, pr.name)
		return true

	elseif prodId == "SummonBoss" then
		local ok, msg = triggerWorldBoss(player)
		if not ok then
			-- Graceful fallback so player never loses value if boss was already spawned mid-purchase
			grantGems(player, 60)
			Data.notify(player, msg .. " (+60 Gems refunded!)", "warn")
		end
		storeRemote:FireClient(player, "unlocked", "product", prodId, pr.name)
		return true

	elseif prodId == "BoardNuke" then
		local ok, msg = triggerBoardNuke(player)
		if not ok then
			grantGems(player, 70)
			Data.notify(player, msg .. " (+70 Gems refunded!)", "warn")
		end
		storeRemote:FireClient(player, "unlocked", "product", prodId, pr.name)
		return true
	end
	return false
end

local function grantGift(sender: Player, targetUserId: number, passId: string): boolean
	local gp = C.RobuxPassById[passId]
	if not gp then return false end
	local target = Players:GetPlayerByUserId(targetUserId)
	if target then
		unlockPassFor(target, passId, true)
		Data.notifyAll("🎁 " .. sender.DisplayName .. " gifted " .. gp.name .. " to " .. target.DisplayName .. "!", "quest")
		Data.notify(target, "🎁 " .. sender.DisplayName .. " gifted you " .. gp.name .. "!", "quest")
	else
		updateRobuxRecord(targetUserId, function(r)
			r.giftedPasses[passId] = true
			return true
		end)
		Data.notify(sender, "🎁 Gifted " .. gp.name .. " (delivered to their account!)", "quest")
	end
	storeRemote:FireClient(sender, "gifted", passId, target and target.DisplayName or "Friend")
	return true
end

-- Build Reverse Lookup Tables by Roblox Asset ID ---------------------------------------------------------------------
local passIdToKey: { [number]: string } = {}
for _, gp in C.Robux.GamePasses do
	if gp.passId and gp.passId > 0 then passIdToKey[gp.passId] = gp.id end
end
local prodIdToKey: { [number]: string } = {}
for _, pr in C.Robux.Products do
	if pr.productId and pr.productId > 0 then prodIdToKey[pr.productId] = pr.id end
end
local giftProdToPass: { [number]: string } = {}
for passKey, giftProdId in C.Robux.GiftProducts do
	if typeof(giftProdId) == "number" and giftProdId > 0 then giftProdToPass[giftProdId] = passKey end
end

-- MarketplaceService Hooks -------------------------------------------------------------------------------------------
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
	if not wasPurchased then return end
	local key = passIdToKey[gamePassId]
	if key then
		unlockPassFor(player, key, false)
		local gp = C.RobuxPassById[key]
		Data.notify(player, "🎉 Unlocked " .. (gp and gp.name or key) .. " permanently!", "quest")
	end
end)

MarketplaceService.ProcessReceipt = function(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local pid = tostring(receiptInfo.PurchaseId)
	-- Check idempotency
	local cached = playerRecords[player.UserId]
	if cached and cached.receipts[pid] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local prodKey = prodIdToKey[receiptInfo.ProductId]
	local giftPassKey = giftProdToPass[receiptInfo.ProductId]
	if not prodKey and not giftPassKey then
		warn("ERASE THE BOARD [MarketplaceServer]: Unknown ProductId:", receiptInfo.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local granted = false
	if prodKey then
		granted = grantProduct(player, prodKey)
	elseif giftPassKey then
		local pend = pendingGifts[player.UserId]
		local targetId = if pend and pend.passId == giftPassKey then pend.targetUserId else player.UserId
		pendingGifts[player.UserId] = nil
		granted = grantGift(player, targetId, giftPassKey)
	end

	if not granted then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	updateRobuxRecord(player.UserId, function(r)
		r.receipts[pid] = true
		return true
	end)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Client Store Requests ----------------------------------------------------------------------------------------------
storeRemote.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	if typeof(action) ~= "string" then return end
	local now = os.clock()
	if now - (lastAction[player] or 0) < 0.25 then return end
	lastAction[player] = now

	if action == "BuyPass" and typeof(arg1) == "string" then
		local gp = C.RobuxPassById[arg1]
		if not gp then return end
		if player:GetAttribute("GP_" .. gp.id) == true then
			Data.notify(player, "You already own " .. gp.name .. "!", "info")
			return
		end
		if gp.passId and gp.passId > 0 then
			MarketplaceService:PromptGamePassPurchase(player, gp.passId)
		elseif IS_STUDIO then
			unlockPassFor(player, gp.id, true)
			Data.notify(player, "[Studio Test] Unlocked " .. gp.name .. "!", "quest")
		else
			Data.notify(player, gp.name .. " is coming soon!", "info")
		end

	elseif action == "BuyProduct" and typeof(arg1) == "string" then
		local pr = C.RobuxProdById[arg1]
		if not pr then return end
		if pr.once and player:GetAttribute("Own_" .. pr.id) == true then
			Data.notify(player, "You already claimed " .. pr.name .. "!", "info")
			return
		end
		if pr.worldOnly and IS_LOBBY then
			Data.notify(player, "Enter World 1, 2, or 3 to use " .. pr.name .. "!", "warn")
			return
		end
		if pr.productId and pr.productId > 0 then
			MarketplaceService:PromptProductPurchase(player, pr.productId)
		elseif IS_STUDIO then
			grantProduct(player, pr.id)
		else
			Data.notify(player, pr.name .. " is coming soon!", "info")
		end

	elseif action == "GiftPass" and typeof(arg1) == "string" and typeof(arg2) == "number" then
		local gp = C.RobuxPassById[arg1]
		local target = Players:GetPlayerByUserId(arg2)
		if not gp or not target then
			Data.notify(player, "Player not found in server!", "warn")
			return
		end
		if target:GetAttribute("GP_" .. gp.id) == true then
			Data.notify(player, target.DisplayName .. " already owns " .. gp.name .. "!", "info")
			return
		end
		local giftProdId = C.Robux.GiftProducts[gp.id] or 0
		pendingGifts[player.UserId] = { targetUserId = target.UserId, passId = gp.id }
		if giftProdId > 0 then
			MarketplaceService:PromptProductPurchase(player, giftProdId)
		elseif IS_STUDIO then
			pendingGifts[player.UserId] = nil
			grantGift(player, target.UserId, gp.id)
		else
			Data.notify(player, "Gifting " .. gp.name .. " is coming soon!", "info")
		end

	elseif action == "SetTrail" and typeof(arg1) == "string" then
		local canGold = player:GetAttribute("GP_VIP") == true or player:GetAttribute("Own_StarterPack") == true or player:GetAttribute("Own_TrailBundle") == true
		local canRainbow = player:GetAttribute("Own_TrailBundle") == true
		if arg1 == "Off" or (arg1 == "Gold" and canGold) or (arg1 == "Rainbow" and canRainbow) then
			player:SetAttribute("ActiveTrail", arg1)
			updateRobuxRecord(player.UserId, function(r)
				r.trail = arg1
				return true
			end)
			refreshVisuals(player)
			Data.notify(player, "Trail set to " .. arg1, "info")
		end

	elseif action == "ToggleAutoSell" then
		if player:GetAttribute("GP_AutoSell") ~= true then return end
		local newOff = not (player:GetAttribute("AutoSellOff") == true)
		player:SetAttribute("AutoSellOff", newOff)
		updateRobuxRecord(player.UserId, function(r)
			r.autoSellOff = newOff
			return true
		end)
		Data.notify(player, if newOff then "Auto Sell paused" else "Auto Sell enabled!", "info")
	end
end)

-- Player Join & Ownership Sync ---------------------------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	player:SetAttribute("ActiveTrail", "Off")
	player:SetAttribute("AutoSellOff", false)

	player.CharacterAdded:Connect(function(char)
		task.defer(applyCharacterCosmetics, player, char)
	end)

	-- Load gifted passes & one-time packs from ETBRobux_v1
	task.spawn(function()
		local rec = defaultRecord()
		if robuxStore then
			local ok, raw = pcall(function()
				return robuxStore:GetAsync("u_" .. player.UserId)
			end)
			if ok then rec = normalizeRecord(raw) end
		end
		if not player.Parent then return end
		playerRecords[player.UserId] = rec
		for passKey, owned in rec.giftedPasses do
			if owned then player:SetAttribute("GP_" .. passKey, true) end
		end
		for prodKey, claimed in rec.oneTime do
			if claimed then player:SetAttribute("Own_" .. prodKey, true) end
		end
		player:SetAttribute("ActiveTrail", rec.trail or "Off")
		player:SetAttribute("AutoSellOff", rec.autoSellOff == true)
		refreshVisuals(player)
	end)

	-- Check live GamePass ownership via MarketplaceService
	for _, gp in C.Robux.GamePasses do
		if gp.passId and gp.passId > 0 then
			task.spawn(function()
				local ok, owns = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, gp.passId)
				end)
				if ok and owns and player.Parent then
					player:SetAttribute("GP_" .. gp.id, true)
					if gp.id == "VIP" and (player:GetAttribute("ActiveTrail") or "Off") == "Off" then
						player:SetAttribute("ActiveTrail", "Gold")
					end
					refreshVisuals(player)
				end
			end)
		end
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayerAdded, p)
end
Players.PlayerRemoving:Connect(function(p)
	pendingGifts[p.UserId] = nil
	playerRecords[p.UserId] = nil
	lastAction[p] = nil
end)
