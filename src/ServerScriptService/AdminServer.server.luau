-- Admin panel commands (testing). The panel itself is StarterPlayerScripts.AdminClient.
-- Who may use it: Core.Staff ranks: the owner (and everyone in Studio) + moderators the owner added in game
-- (F2 -> STAFF). Moderation (kick / ban / unban / go to / bring) and the staff list + log also live in Core.Staff.
-- Every command is written to the admin log.
-- Every request is checked here on the server, so hiding the button is not the only protection.
-- Requests are (action, arg, targetUserId): 0 / nil = the admin, -1 = everyone in the server, else that player.
-- Typed amounts (arg from the panel's AMOUNT box) are checked and clamped here.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)
local Staff = require(script.Parent.Core.Staff)
local AdminSave = require(script.Parent.Core.AdminSave)
local MONEY_STEPS = { [100000] = true, [10000000] = true, [100000000] = true } -- cents: $1K, $100K, $1M

-- the panel's buttons (sent to AdminClient): { title, { { label, action, arg, colour } } }
local GREEN = Color3.fromRGB(40, 190, 90)
local BLUE = Color3.fromRGB(50, 130, 230)
local ORANGE = Color3.fromRGB(240, 140, 30)
local RED = Color3.fromRGB(220, 60, 60)
local SECTIONS = {
	{ "MONEY", {
		{ "+$1K", "money", 100000, GREEN },
		{ "+$100K", "money", 10000000, GREEN },
		{ "+$1M", "money", 100000000, GREEN },
		{ "Give $ (amount)", "giveMoney", "INPUT", GREEN },
		{ "Set $ (amount)", "setMoney", "INPUT", ORANGE },
		{ "$0", "zeroMoney", nil, RED },
	} },
	{ "GEMS", {
		{ "+10", "giveGems", 10, BLUE },
		{ "+100", "giveGems", 100, BLUE },
		{ "Give (amount)", "giveGems", "INPUT", BLUE },
		{ "Set (amount)", "setGems", "INPUT", ORANGE },
	} },
	{ "PLAYER", {
		{ "Bring to me", "bring", nil, BLUE },
		{ "Go to them", "goto", nil, BLUE },
		{ "Respawn", "respawn", nil, ORANGE },
	} },
	{ "INK BUCKET", {
		{ "Empty", "emptyBucket", nil, BLUE },
		{ "Fill", "fillBucket", nil, BLUE },
	} },
	{ "UPGRADES", {
		{ "All tools", "unlockTools", nil, ORANGE },
		{ "Max all", "maxAll", nil, ORANGE },
		{ "Reset player", "resetMe", nil, RED },
	} },
	{ "BOARD", {
		{ "95% clean", "board", "almost", BLUE },
		{ "100% clean", "board", "clean", BLUE },
		{ "New board", "board", "reset", RED },
		{ "Scribbler", "scribbler", nil, ORANGE },
		{ if C.World == 2 then "Ghost Librarian" elseif C.World == 3 then "Oni Shogun" else "Doodle Rex", "rex", nil, ORANGE }, -- this world's boss
		if C.World == 1 then { "Inktopus", "inktopus", nil, Color3.fromRGB(160, 75, 240) } else nil,
	} },
	{ "WORLD", {
		{ "Unlock World 2", "world2", true, GREEN }, -- same as beating Doodle Rex once (saved)
		{ "Lock World 2", "world2", false, RED },
		{ "Unlock World 3", "world3", true, GREEN }, -- same as beating the Ghost Librarian once (saved)
		{ "Lock World 3", "world3", false, RED },
	} },
	{ "QUEST", {
		{ "Skip quest", "skipQuest", nil, ORANGE },
	} },
	-- your own save only (backed up before the first reset / unlock; RESTORE puts the real save back)
	{ "TEST SAVE (you only)", {
		{ "Replay cutscene", "replayCutscene", nil, BLUE },
		{ "RESET (new player)", "saveReset", nil, RED },
		{ "UNLOCK ALL", "saveUnlockAll", nil, GREEN },
		{ "RESTORE real save", "saveRestore", nil, ORANGE },
	} },
}
local SELF_ONLY = { replayCutscene = true, saveReset = true, saveUnlockAll = true, saveRestore = true }

local remote = Instance.new("RemoteFunction")
remote.Name = "Admin"
remote.Parent = RS:WaitForChild("Remotes")

local boardCommand = script.Parent:WaitForChild("BoardServer"):WaitForChild("BoardCommand") :: BindableFunction
-- Scribbler: World 1 only. Boss: BossServer (World 1, Doodle Rex) or LibrarianServer (World 2, Ghost Librarian).
-- nil when the script is not in this place
local function hook(scriptName: string): BindableFunction?
	local s = script.Parent:WaitForChild(scriptName, 3)
	return s and s:WaitForChild("Spawn", 5) :: BindableFunction?
end
local scribblerSpawn = hook("ScribblerServer")
local bossSpawn = if C.World == 2 then hook("LibrarianServer") elseif C.World == 3 then hook("ShogunServer") else hook("BossServer")

-- the zone whose board is closest to the player
local function nearestZone(player: Player): number
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best, bestDist = 1, math.huge
	for _, zone in C.Zones do
		local board = C.getBoard(zone.id)
		if board and root then
			local d = (board.Position - root.Position).Magnitude
			if d < bestDist then
				best, bestDist = zone.id, d
			end
		end
	end
	return best
end

local function isAdmin(player: Player): boolean
	return Staff.rank(player) ~= nil
end

local function setCents(player: Player, cents: number)
	Data.addCents(player, cents - (player:GetAttribute("Cents") or 0), true)
end

local function setUpgrades(player: Player, toMax: boolean)
	for _, u in C.Upgrades do
		local l = if toMax then u.max else 0
		if u.team then
			RS:SetAttribute("Team_" .. u.id, l)
		else
			player:SetAttribute(u.id, l)
		end
	end
	player:SetAttribute("Eraser", 1)
	player:SetAttribute("ToolEquipped", if toMax then "InkVacuum" else "Eraser")
end

local MAX_DOLLARS = 1e12
local MAX_GEMS = 1e9
-- a typed amount: a finite number in 0..max (nil when it is not)
local function amount(v: any, max: number): number?
	if typeof(v) ~= "number" or v ~= v or v < 0 or v > max then
		return nil
	end
	return v
end
local function rootOf(p: Player): BasePart?
	return p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- every action gets (target, arg, admin)
local actions: { [string]: (Player, any, Player) -> string } = {
	giveMoney = function(player, v)
		local d = amount(v, MAX_DOLLARS)
		if not d then
			return "Amount must be 0 - 1,000,000,000,000"
		end
		Data.addCents(player, math.floor(d * 100), true)
		return "+" .. C.money(math.floor(d * 100))
	end,
	setMoney = function(player, v)
		local d = amount(v, MAX_DOLLARS)
		if not d then
			return "Amount must be 0 - 1,000,000,000,000"
		end
		setCents(player, math.floor(d * 100))
		return "Money set to " .. C.money(math.floor(d * 100))
	end,
	giveGems = function(player, v)
		local n = amount(v, MAX_GEMS)
		if not n then
			return "Amount must be 0 - 1,000,000,000"
		end
		player:SetAttribute("Gems", (player:GetAttribute("Gems") or 0) + math.floor(n))
		return "+" .. math.floor(n) .. " gems"
	end,
	setGems = function(player, v)
		local n = amount(v, MAX_GEMS)
		if not n then
			return "Amount must be 0 - 1,000,000,000"
		end
		player:SetAttribute("Gems", math.floor(n))
		return "Gems set to " .. math.floor(n)
	end,
	bring = function(player, _, admin)
		local a, t = rootOf(admin), rootOf(player)
		if player == admin then
			return "Pick another player"
		end
		if not a or not t then
			return "No character"
		end
		player.Character:PivotTo(a.CFrame * CFrame.new(0, 0, -5))
		return "Brought here"
	end,
	["goto"] = function(player, _, admin)
		local a, t = rootOf(admin), rootOf(player)
		if player == admin then
			return "Pick another player"
		end
		if not a or not t then
			return "No character"
		end
		admin.Character:PivotTo(t.CFrame * CFrame.new(0, 0, 5))
		return "Moved to them"
	end,
	respawn = function(player)
		player:LoadCharacter()
		return "Respawned"
	end,
	money = function(player, cents)
		if not MONEY_STEPS[cents] then
			return "Bad amount"
		end
		Data.addCents(player, cents, true)
		return "+" .. C.money(cents)
	end,
	zeroMoney = function(player)
		setCents(player, 0)
		return "Money set to $0"
	end,
	emptyBucket = function(player)
		player:SetAttribute("Dust", 0)
		player:SetAttribute("InkCents", 0)
		return "Bucket emptied"
	end,
	fillBucket = function(player)
		player:SetAttribute("Dust", Data.stat(player, "Capacity"))
		player:SetAttribute("InkCents", Data.stat(player, "Capacity"))
		Data.quest(player, "fill")
		return "Bucket filled"
	end,
	unlockTools = function(player)
		for _, u in C.Upgrades do
			if u.tool then
				player:SetAttribute(u.id, 1)
			end
		end
		player:SetAttribute("ToolEquipped", "InkVacuum")
		return "All tools unlocked"
	end,
	maxAll = function(player)
		setUpgrades(player, true)
		return "Every upgrade maxed"
	end,
	resetMe = function(player)
		setUpgrades(player, false)
		setCents(player, 0)
		player:SetAttribute("Dust", 0)
		player:SetAttribute("InkCents", 0)
		player:SetAttribute("QuestIndex", 1)
		player:SetAttribute("QuestProgress", 0)
		player:LoadCharacter() -- drops the jetpack model
		return "You were reset to a new player"
	end,
	skipQuest = function(player)
		local index = player:GetAttribute("QuestIndex") or 1
		if not C.Quests[index] then
			return "No quests left"
		end
		player:SetAttribute("QuestIndex", index + 1)
		player:SetAttribute("QuestProgress", 0)
		return "Quest skipped"
	end,
	scribbler = function(player)
		if not scribblerSpawn then
			return "No Scribbler in this world"
		end
		local ok, msg = scribblerSpawn:Invoke(nearestZone(player))
		return msg
	end,
	world2 = function(player, open)
		player:SetAttribute("World2Unlocked", open == true)
		return if open == true then "World 2 unlocked (portal + lobby WORLD button)" else "World 2 locked again"
	end,
	world3 = function(player, open)
		player:SetAttribute("World3Unlocked", open == true)
		return if open == true then "World 3 unlocked (portal + lobby WORLD button)" else "World 3 locked again"
	end,
	rex = function(player)
		if not bossSpawn then
			return "No boss in this world yet"
		end
		local ok, msg = bossSpawn:Invoke(if C.World == 1 then "DoodleRex" else nil)
		return msg
	end,
	inktopus = function(player)
		if not bossSpawn or C.World ~= 1 then
			return "Inktopus is only in World 1"
		end
		local ok, msg = bossSpawn:Invoke("Inktopus")
		return msg
	end,
	replayCutscene = function(player)
		return AdminSave.replayCutscene(player)
	end,
	saveReset = function(player)
		return AdminSave.reset(player, function(p) Data.save(p) end, Data.lock)
	end,
	saveUnlockAll = function(player)
		return AdminSave.unlockAll(player, function(p) Data.save(p) end, Data.lock)
	end,
	saveRestore = function(player)
		return AdminSave.restore(player, Data.lock)
	end,
	board = function(player, cmd)
		if cmd ~= "reset" and cmd ~= "clean" and cmd ~= "almost" then
			return "Bad board command"
		end
		local best = nearestZone(player)
		local name = C.Zones[best].name
		return if boardCommand:Invoke(cmd, best, player) then name .. ": " .. cmd else name .. " is already resetting"
	end,
}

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
	-- who it acts on
	local targets: { Player }
	if action == "board" or action == "scribbler" or action == "rex" or action == "inktopus" or SELF_ONLY[action] then
		targets = { player } -- the board is shared: run once, near the admin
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
		local ok, msg = pcall(fn, t, arg, player)
		last = if ok then tostring(msg) else "Error: " .. tostring(msg)
		if ok and t ~= player then
			Data.notify(t, "Admin: " .. tostring(msg), "info")
		end
	end
	local who = if #targets == 1 then (if targets[1] == player then "" else targets[1].DisplayName .. ": ") else #targets .. " players: "
	Staff.log(player, action, if #targets == 1 then targets[1].Name else "EVERYONE (" .. #targets .. ")", if arg ~= nil then tostring(arg) else nil)
	return true, who .. last
end
