-- STAFF (made by Claude): who may use the admin panel, moderation commands and the admin log. Shared by AdminServer
-- (World 1 / World 2) and LobbyAdmin (lobby).
--
-- Ranks:
--   "owner" : the game's owner (group game: the group owner, rank 255), and everyone while playing in Studio.
--             Everything, plus the STAFF section (add / remove moderators, staff list, admin log).
--   "mod"   : trusted players the owner added in game (F2 -> STAFF -> Add mod, name in the TEXT box). Every panel button
--             (give money / gems / items, bosses, events) plus MODERATION: kick, ban, unban, go to, bring.
--             A mod cannot kick / ban the owner or another mod.
-- The list lives in DataStore "ETBStaff_v1" (key "staff"), so it works in every place and survives updates; changes
-- reach running servers at once through MessagingService ("ETBStaff").
-- Bans use Roblox's own ban system (Players:BanAsync, the whole experience, alt accounts too) so they also show in the
-- Creator Dashboard. Every admin command is written to DataStore "ETBAdminLog_v1" (key "log", newest 150), which the
-- owner reads with STAFF -> Admin log.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")

local Staff = {}

local okStore, store = pcall(function()
	return DataStoreService:GetDataStore("ETBStaff_v1")
end)
local okLog, logStore = pcall(function()
	return DataStoreService:GetDataStore("ETBAdminLog_v1")
end)
local mods: { [string]: { name: string, by: string, at: number } } = {}

local function refresh()
	if not okStore then
		return
	end
	local ok, data = pcall(store.GetAsync, store, "staff")
	if ok and typeof(data) == "table" then
		mods = data
	elseif ok then
		mods = {}
	end
end
task.spawn(refresh)
task.spawn(function()
	pcall(function()
		MessagingService:SubscribeAsync("ETBStaff", function()
			refresh()
		end)
	end)
	while true do -- safety net if a message is missed
		task.wait(300)
		refresh()
	end
end)

local function isOwner(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
	return ok and rank >= 255
end

function Staff.rank(player: Player): string?
	if isOwner(player) then
		return "owner"
	end
	if mods[tostring(player.UserId)] then
		return "mod"
	end
	return nil
end

-- admin log --------------------------------------------------------------------------------------------------------------
local pending: { any } = {}
function Staff.log(admin: Player, action: string, target: string?, detail: string?)
	table.insert(pending, {
		t = os.time(), by = admin.Name, byId = admin.UserId, a = action, to = target or "", d = detail or "",
	})
end
task.spawn(function()
	while true do
		task.wait(10)
		if #pending > 0 and okLog then
			local batch = pending
			pending = {}
			local ok = pcall(logStore.UpdateAsync, logStore, "log", function(old)
				local list = if typeof(old) == "table" then old else {}
				for _, e in batch do
					table.insert(list, e)
				end
				while #list > 150 do
					table.remove(list, 1)
				end
				return list
			end)
			if not ok then
				for _, e in batch do
					table.insert(pending, e)
				end
			end
		end
	end
end)
game:BindToClose(function()
	if #pending > 0 and okLog then
		local batch = pending
		pending = {}
		pcall(logStore.UpdateAsync, logStore, "log", function(old)
			local list = if typeof(old) == "table" then old else {}
			for _, e in batch do
				table.insert(list, e)
			end
			while #list > 150 do
				table.remove(list, 1)
			end
			return list
		end)
	end
end)

-- panel sections (AdminClient: arg "TEXT" = the TEXT box, a table arg gets .text = the TEXT box) ------------------------
local RED = Color3.fromRGB(220, 60, 60)
local DARKRED = Color3.fromRGB(150, 30, 40)
local BLUE = Color3.fromRGB(50, 130, 230)
local PURPLE = Color3.fromRGB(140, 80, 200)
local GREY = Color3.fromRGB(80, 90, 110)
Staff.MOD_SECTION = { "MODERATION (target above, reason in the TEXT box)", {
	{ "Go to", "goto", nil, BLUE },
	{ "Bring", "bring", nil, BLUE },
	{ "Kick", "kick", { kind = "kick" }, RED },
	{ "Ban 1 day", "ban", { days = 1 }, RED },
	{ "Ban 7 days", "ban", { days = 7 }, RED },
	{ "Ban forever", "ban", { days = -1 }, DARKRED },
	{ "Unban (name in TEXT)", "unban", "TEXT", GREY },
} }
Staff.OWNER_SECTION = { "STAFF (owner only, name in the TEXT box)", {
	{ "Add mod", "addMod", "TEXT", PURPLE },
	{ "Remove mod", "removeMod", "TEXT", GREY },
	{ "Staff list", "staffList", nil, PURPLE },
	{ "Admin log", "adminLog", nil, PURPLE },
} }

-- the sections this player sees, in front of the place's own sections
function Staff.sections(player: Player, own: { any }): { any }
	local list = {}
	for _, s in own do
		table.insert(list, s)
	end
	table.insert(list, Staff.MOD_SECTION)
	if Staff.rank(player) == "owner" then
		table.insert(list, Staff.OWNER_SECTION)
	end
	return list
end

local function userIdFromName(name: any): (number?, string?)
	if typeof(name) ~= "string" then
		return nil, nil
	end
	name = name:gsub("^%s*@?", ""):gsub("%s*$", "")
	if #name < 3 or #name > 20 or name:find("[^%w_]") then
		return nil, nil
	end
	local ok, id = pcall(Players.GetUserIdFromNameAsync, Players, name)
	if ok and typeof(id) == "number" then
		return id, name
	end
	return nil, nil
end

local function reasonOf(arg: any): string
	local t = if typeof(arg) == "table" and typeof(arg.text) == "string" then arg.text else ""
	t = t:sub(1, 200):gsub("^%s+", ""):gsub("%s+$", "")
	return if t == "" then "Breaking the rules" else t
end

-- can `admin` moderate `target`? (nobody can moderate the owner; mods cannot moderate other mods)
local function protected(admin: Player, target: Player): string?
	if target == admin then
		return "You cannot do that to yourself"
	end
	local r = Staff.rank(target)
	if r == "owner" and not RunService:IsStudio() then
		return "You cannot do that to the owner"
	end
	if r == "mod" and Staff.rank(admin) ~= "owner" then
		return "Only the owner can do that to a moderator"
	end
	return nil
end

local function rootOf(p: Player): BasePart?
	return p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Moderation + staff commands. Returns nil when `action` is not one of them (the place's own actions handle it).
-- target: the panel's target (0 = me, -1 = everyone, else a UserId in this server).
function Staff.handle(admin: Player, action: string, arg: any, target: any): (boolean?, string?)
	local rank = Staff.rank(admin)
	local function online(): (Player?, string?)
		if typeof(target) ~= "number" or target <= 0 then
			return nil, "Pick a player as TARGET first (not Me / EVERYONE)"
		end
		local p = Players:GetPlayerByUserId(target)
		if not p then
			return nil, "That player left"
		end
		local why = protected(admin, p)
		if why then
			return nil, why
		end
		return p, nil
	end

	if action == "goto" or action == "bring" then
		local p, err = online()
		if not p then
			return false, err
		end
		local a, b = rootOf(admin), rootOf(p)
		if not a or not b then
			return false, "No character to move"
		end
		if action == "goto" then
			admin.Character:PivotTo(b.CFrame * CFrame.new(0, 0, 4))
		else
			p.Character:PivotTo(a.CFrame * CFrame.new(0, 0, -4))
		end
		Staff.log(admin, action, p.Name)
		return true, (if action == "goto" then "Went to " else "Brought ") .. p.DisplayName
	elseif action == "kick" then
		local p, err = online()
		if not p then
			return false, err
		end
		local reason = reasonOf(arg)
		Staff.log(admin, "kick", p.Name, reason)
		p:Kick("Kicked by staff: " .. reason)
		return true, "Kicked " .. p.Name
	elseif action == "ban" then
		local p, err = online()
		if not p then
			return false, err
		end
		local days = if typeof(arg) == "table" and typeof(arg.days) == "number" then arg.days else 1
		if days ~= -1 and (days < 1 or days > 365) then
			return false, "Bad ban length"
		end
		local reason = reasonOf(arg)
		local ok, e = pcall(Players.BanAsync, Players, {
			UserIds = { p.UserId },
			ApplyToUniverse = true,
			Duration = if days == -1 then -1 else math.floor(days * 86400),
			DisplayReason = reason,
			PrivateReason = "Banned by @" .. admin.Name .. " (" .. admin.UserId .. ")",
			ExcludeAltAccounts = false,
		})
		if not ok then
			return false, "Ban failed: " .. tostring(e)
		end
		Staff.log(admin, "ban", p.Name, (if days == -1 then "forever" else days .. "d") .. ": " .. reason)
		return true, "Banned " .. p.Name .. (if days == -1 then " forever" else " for " .. days .. " day(s)")
	elseif action == "unban" then
		local id, name = userIdFromName(if typeof(arg) == "table" then arg.text else arg)
		if not id then
			return false, "Type the player's username in the TEXT box"
		end
		local ok, e = pcall(Players.UnbanAsync, Players, { UserIds = { id }, ApplyToUniverse = true })
		if not ok then
			return false, "Unban failed: " .. tostring(e)
		end
		Staff.log(admin, "unban", name)
		return true, "Unbanned " .. tostring(name)
	end

	-- owner only from here
	if action == "addMod" or action == "removeMod" or action == "staffList" or action == "adminLog" then
		if rank ~= "owner" then
			return false, "Owner only"
		end
	else
		return nil, nil -- not a staff command
	end
	if action == "staffList" then
		refresh()
		local lines = {}
		for id, m in mods do
			table.insert(lines, "@" .. m.name .. " (" .. id .. ") added by @" .. m.by .. " " .. os.date("!%Y-%m-%d", m.at))
		end
		table.sort(lines)
		return true, if #lines == 0 then "No moderators yet" else "MODERATORS:\n" .. table.concat(lines, "\n")
	elseif action == "adminLog" then
		if not okLog then
			return false, "Log unavailable"
		end
		local ok, list = pcall(logStore.GetAsync, logStore, "log")
		list = if ok and typeof(list) == "table" then list else {}
		for _, e in pending do
			table.insert(list, e)
		end
		local lines = {}
		for i = #list, math.max(1, #list - 24), -1 do
			local e = list[i]
			table.insert(lines, string.format("%s  @%s  %s %s %s", os.date("!%m-%d %H:%M", e.t), e.by, e.a, e.to, e.d))
		end
		return true, if #lines == 0 then "Log is empty" else "LAST " .. #lines .. " (UTC, newest first):\n" .. table.concat(lines, "\n")
	end
	-- add / remove a moderator by username
	local id, name = userIdFromName(if typeof(arg) == "table" then arg.text else arg)
	if not id or not name then
		return false, "Type a valid username in the TEXT box"
	end
	if not okStore then
		return false, "Staff list unavailable"
	end
	local adding = action == "addMod"
	local ok, e = pcall(store.UpdateAsync, store, "staff", function(old)
		local t = if typeof(old) == "table" then old else {}
		if adding then
			t[tostring(id)] = { name = name, by = admin.Name, at = os.time() }
		else
			t[tostring(id)] = nil
		end
		return t
	end)
	if not ok then
		return false, "Could not save: " .. tostring(e)
	end
	refresh()
	pcall(MessagingService.PublishAsync, MessagingService, "ETBStaff", "changed")
	Staff.log(admin, action, name)
	return true, (if adding then "Added moderator @" else "Removed moderator @") .. name .. (if adding then " (they get the panel after rejoining)" else "")
end

return Staff
