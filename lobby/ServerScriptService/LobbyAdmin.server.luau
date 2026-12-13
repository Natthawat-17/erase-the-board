-- LOBBY admin panel commands (testing). The panel is the shared StarterPlayerScripts.AdminClient (ADMIN button bottom right / F2).
-- Who may use it: Core.Staff ranks (owner, everyone in Studio, moderators added in game). Every request is checked here;
-- moderation (kick / ban / unban / go to / bring) and STAFF (owner) come from Core.Staff, every command is logged.
-- Class changes go through LobbyClass's Mutate (the same atomic save as the class window), so they are REAL saves
-- of the class record: "Reset class" really wipes your classes. GEMS buttons give a gem CREDIT in the class record
-- (gemSpent goes down): it shows here at once and becomes real gems in the main save when you next join the game.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local C = require(RS.Shared.Config)
local Staff = require(script.Parent.Core.Staff)
local AdminSave = require(script.Parent.Core.AdminSave)

local GREEN = Color3.fromRGB(40, 190, 90)
local BLUE = Color3.fromRGB(50, 130, 230)
local ORANGE = Color3.fromRGB(240, 140, 30)
local RED = Color3.fromRGB(220, 60, 60)

local classButtons = {}
for _, c in C.Classes do
	table.insert(classButtons, { c.name, "giveClass", c.id, C.Rarities[c.rarity]:Lerp(Color3.new(), 0.15) })
end
local SECTIONS = {
	{ "GEMS (credit, real in the game)", {
		{ "+15", "gems", 15, GREEN },
		{ "+150", "gems", 150, GREEN },
		{ "+1500", "gems", 1500, GREEN },
		{ "Give (amount)", "gems", "INPUT", GREEN },
		{ "0", "zeroGems", nil, RED },
	} },
	{ "GIVE CLASS (into the active slot)", classButtons },
	{ "SLOTS", {
		{ "Open all", "openSlots", nil, BLUE },
		{ "Reset class", "resetClass", nil, RED },
	} },
	{ "OUTFIT", {
		{ "On / off", "outfit", nil, ORANGE },
	} },	-- your own save only (backed up before the first reset / unlock; RESTORE puts the real save back)
	{ "TEST SAVE (you only)", {
		{ "RESET (new player)", "saveReset", nil, RED },
		{ "UNLOCK ALL", "saveUnlockAll", nil, GREEN },
		{ "RESTORE real save", "saveRestore", nil, ORANGE },
	} },
}
local SELF_ONLY = { saveReset = true, saveUnlockAll = true, saveRestore = true }

local remote = Instance.new("RemoteFunction")
remote.Name = "Admin"
remote.Parent = RS:WaitForChild("Remotes")

local mutate = script.Parent:WaitForChild("LobbyClass"):WaitForChild("Mutate") :: BindableFunction

local function isAdmin(player: Player): boolean
	return Staff.rank(player) ~= nil
end

local function change(player: Player, fn: (any) -> any, msg: string): string
	local ok = mutate:Invoke(player, fn)
	return if ok then msg else "Could not save (try again)"
end

local actions: { [string]: (Player, any) -> string } = {
	gems = function(player, n)
		if typeof(n) ~= "number" or n ~= n or n < 1 or n > 1e9 then
			return "Amount must be 1 - 1,000,000,000"
		end
		n = math.floor(n)
		return change(player, function(r)
			r.gemSpent -= n
			return true
		end, "+" .. n .. " gems")
	end,
	zeroGems = function(player)
		local saved = player:GetAttribute("SavedGems")
		if typeof(saved) ~= "number" then
			return "Gems not loaded"
		end
		return change(player, function(r)
			r.gemSpent = saved + (player:GetAttribute("GemPaid") or 0) -- free = saved - (spent - paid) = 0
			return true
		end, "Gems set to 0")
	end,
	giveClass = function(player, id)
		if not C.ClassById[id] then
			return "Unknown class"
		end
		return change(player, function(r)
			local slot = table.find(r.slots, id) or table.find(r.slots, "") or 1
			r.slots[slot] = id
			r.active = slot
			return true
		end, C.ClassById[id].name .. " is your class")
	end,
	openSlots = function(player)
		return change(player, function(r)
			r.slotsOpen = C.MaxSlots
			return true
		end, "All slots open")
	end,
	resetClass = function(player)
		return change(player, function(r)
			local fresh = C.classRecord(nil)
			fresh.gemSpent = r.gemSpent -- keep what was paid (a reset must not refund gems)
			fresh.cos = r.cos -- and keep the cosmetics bought with those gems
			for k, v in fresh do
				r[k] = v
			end
			return true
		end, "Class record reset (new player)")
	end,
	-- the lobby never writes the main save, so nothing to flush or lock
	saveReset = function(player)
		return AdminSave.reset(player)
	end,
	saveUnlockAll = function(player)
		return AdminSave.unlockAll(player)
	end,
	saveRestore = function(player)
		return AdminSave.restore(player)
	end,
	outfit = function(player)
		return change(player, function(r)
			r.outfit = not r.outfit
			return true
		end, "Outfit toggled")
	end,
}

-- (action, arg, targetUserId): 0 / nil = the admin, -1 = everyone here, else that player
remote.OnServerInvoke = function(player: Player, action: any, arg: any, target: any)
	if not isAdmin(player) then
		return false, "Not an admin"
	end
	if action == "check" then
		return true, Staff.sections(player, SECTIONS)
	end
	if typeof(action) == "string" then
		local handled, msg = Staff.handle(player, action, arg, target)
		if handled ~= nil then
			return true, msg
		end
	end
	local fn = typeof(action) == "string" and actions[action]
	if not fn then
		return false, "Unknown command"
	end
	local targets: { Player }
	if SELF_ONLY[action] then
		targets = { player }
	elseif target == -1 then
		targets = Players:GetPlayers()
	elseif typeof(target) == "number" and target > 0 then
		local p = Players:GetPlayerByUserId(target)
		if not p then
			return false, "That player left"
		end
		targets = { p }
	else
		targets = { player }
	end
	local last = ""
	for _, t in targets do
		local ok, msg = pcall(fn, t, arg)
		last = if ok then tostring(msg) else "Error: " .. tostring(msg)
	end
	local who = if #targets == 1 then (if targets[1] == player then "" else targets[1].DisplayName .. ": ") else #targets .. " players: "
	Staff.log(player, action, if #targets == 1 then targets[1].Name else "EVERYONE (" .. #targets .. ")", if arg ~= nil then tostring(arg) else nil)
	return true, who .. last
end
