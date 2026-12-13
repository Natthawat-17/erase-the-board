-- LOBBY place (start place). Sends players to a world: World 1 (C.GamePlaceId) or World 2 (C.World2PlaceId), the
-- party leader's WORLD choice (WorldPick attribute, set by the WORLD button; World 2 needs World2Unlocked).
--
-- Workspace.Lobby.Pads.<PadN>: PLAY pads (built by tools/build_lobby.luau). Each pad has a fixed
--   party size (attribute Size: Pad1 = SOLO ... Pad4 = SQUAD).
--   1. Step on a pad -> you are in its queue (first on = leader). No menus.
--   2. It starts when the pad is full, or when the countdown ends with whoever is on it
--      (SOLO: C.PartySoloHold seconds, others: C.PartyCountdown). Stepping off leaves the queue.
--   3. The party is teleported together to a NEW private (reserved) server of the GAME place.
-- Workspace.Lobby.BoardText: the play board's bar, shows how many players are waiting.
-- WORLDS + FRIENDS (★ Claude, 2026-11-26): the pad's LEADER picks the world in the WORLDS panel (LobbyPadClient) and can
-- make the pad FRIENDS ONLY (only the leader's Roblox friends can join) or START at once. Remotes.PadControl
-- (client -> server): ("World", n) ("Friends", on) ("Start"). Each pad model mirrors its state in attributes for the panel
-- and the busy-pad light ring: Count, Size, Leader (UserId, 0 = empty), World, FriendsOnly.
-- (The Class station is handled by LobbyClass.)
--
-- The lobby only READS the save (Core.Data.load, for the cash/gem HUD). It never saves, so it
-- cannot overwrite progress made in the game place.
-- Remotes.Party (RemoteEvent), server -> client only: ("wait", n, size, seconds, leader) ("close") ("status", text)
-- Teleports do not work in Studio: you get a message instead.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local remote = Instance.new("RemoteEvent")
remote.Name = "Party"
remote.Parent = RS:WaitForChild("Remotes")

-- WORLD choice: Remotes.PickWorld(world) from the WORLD button (LobbyClient) sets the player attribute WorldPick.
-- A pad sends its party to its LEADER's pick (World 2 only if the leader unlocked it: beat Doodle Rex once).
local pickRemote = Instance.new("RemoteEvent")
pickRemote.Name = "PickWorld"
pickRemote.Parent = RS:WaitForChild("Remotes")
pickRemote.OnServerEvent:Connect(function(player, world)
	if typeof(world) == "number" and C.WorldPlaceIds[world] and C.worldOpen(player, world) then
		player:SetAttribute("WorldPick", world)
	end
end)

local lobby = workspace:WaitForChild("Lobby")
local padFolder = lobby:WaitForChild("Pads")

local PAD_RADIUS = 7

type Pad = {
	model: Model,
	base: BasePart,
	state: string, -- "idle" | "waiting" | "launching"
	leader: Player?,
	size: number,
	members: { Player },
	deadline: number,
	world: number,
	friendsOnly: boolean,
}
local pads: { [string]: Pad } = {}
local partyOf: { [Player]: Pad } = {}

Players.PlayerAdded:Connect(function(player)
	Data.init(player)
	Data.load(player) -- read only: never Data.save here
end)
for _, p in Players:GetPlayers() do
	task.spawn(function()
		Data.init(p)
		Data.load(p)
	end)
end

-- sign on the pad ---------------------------------------------------------------------------
local function setSign(pad: Pad, title: string, info: string, color: Color3)
	local gui = pad.model:FindFirstChild("SignGui", true)
	if not gui then
		return
	end
	local t = gui:FindFirstChild("Title", true)
	local i = gui:FindFirstChild("Info", true)
	if t and t:IsA("TextLabel") then
		t.Text = title
		t.TextColor3 = color
	end
	if i and i:IsA("TextLabel") then
		i.Text = info
	end
end

local WHITE = Color3.new(1, 1, 1)
local YELLOW = Color3.fromRGB(255, 215, 60)
local GREEN = Color3.fromRGB(90, 255, 120)
local SIZE_NAME = { "SOLO", "DUO", "TRIO", "SQUAD" }

local function publish(pad: Pad)
	local m = pad.model
	m:SetAttribute("Count", #pad.members)
	m:SetAttribute("Size", pad.size)
	m:SetAttribute("Leader", if pad.leader then pad.leader.UserId else 0)
	m:SetAttribute("World", pad.world)
	m:SetAttribute("FriendsOnly", pad.friendsOnly)
end

-- friends of the leader (FRIENDS ONLY pads): asked once per pair. wait = false: ask in the background and answer nil
-- (= not known yet) meanwhile, so the 4x-a-second pad loop never stalls
local friendCache: { [string]: boolean | string } = {}
local function isFriend(p: Player, leader: Player, wait: boolean?): boolean?
	if p == leader then
		return true
	end
	local k = leader.UserId .. ":" .. p.UserId
	local function ask()
		friendCache[k] = "asking"
		local ok, yes = pcall(function()
			return p:IsFriendsWith(leader.UserId)
		end)
		friendCache[k] = ok and yes == true
	end
	local v = friendCache[k]
	if v == nil then
		if wait then
			ask()
			return friendCache[k] == true
		end
		task.spawn(ask)
		return nil
	end
	if v == "asking" then
		return nil
	end
	return v == true
end
local lastRefused: { [Player]: number } = {}

local function reset(pad: Pad)
	for _, m in pad.members do
		partyOf[m] = nil
		remote:FireClient(m, "close")
	end
	if pad.leader then
		partyOf[pad.leader] = nil
		remote:FireClient(pad.leader, "close")
	end
	pad.state, pad.leader, pad.members, pad.deadline = "idle", nil, {}, 0
	pad.size, pad.world, pad.friendsOnly = 4, 1, false
	publish(pad)
	setSign(pad, "WARP GATE", "Step on • Choose 1-4 Players", WHITE)
end

local function onPad(pad: Pad, player: Player): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local p = pad.base.CFrame:PointToObjectSpace(root.Position)
	return Vector2.new(p.X, p.Z).Magnitude <= PAD_RADIUS and p.Y > -2 and p.Y < 8
end

-- teleport ------------------------------------------------------------------------------------
local function studioWarning(players: { Player })
	for _, p in players do
		Data.notify(p, "Teleports only work in the published game (not in Studio)", "warn")
	end
end

local function launch(pad: Pad)
	pad.state = "launching"
	local members = table.clone(pad.members)
	local leader = pad.leader
	local world = if leader and C.worldOpen(leader, pad.world) then pad.world else 1
	local placeId = C.WorldPlaceIds[world]
	setSign(pad, "LAUNCHING", "WORLD " .. world .. ": " .. C.WorldNames[world], GREEN)
	for _, m in members do
		remote:FireClient(m, "status", "Taking you to your board...")
	end
	local ok, err = pcall(function()
		local code = TeleportService:ReserveServer(placeId)
		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = code
		local ids = {}
		for _, m in members do
			table.insert(ids, m.UserId)
		end
		options:SetTeleportData({ party = ids, leader = pad.leader and pad.leader.UserId, size = pad.size })
		TeleportService:TeleportAsync(placeId, members, options)
	end)
	if not ok then
		warn("ERASE THE BOARD: party teleport failed:", err)
		if RunService:IsStudio() then
			studioWarning(members)
		else
			for _, m in members do
				Data.notify(m, "Teleport failed, try again", "warn")
			end
		end
	end
	task.delay(if ok then 8 else 1, function()
		if pad.state == "launching" then
			reset(pad)
		end
	end)
end

TeleportService.TeleportInitFailed:Connect(function(player, result, message)
	warn("ERASE THE BOARD: teleport init failed", player.Name, result, message)
	Data.notify(player, "Teleport failed (" .. tostring(result) .. "), try again", "warn")
	local pad = partyOf[player]
	if pad and pad.state == "launching" then
		reset(pad)
	end
end)

-- pads ------------------------------------------------------------------------------------------
for _, m in padFolder:GetChildren() do
	local base = m:IsA("Model") and m:FindFirstChild("PadCenter") -- unrotated centre of the round pad
	if base and base:IsA("BasePart") then
		local size = math.clamp(tonumber(m:GetAttribute("Size")) or 1, 1, 4)
		local pad: Pad = { model = m, base = base, state = "idle", leader = nil, size = size, members = {}, deadline = 0, world = 1, friendsOnly = false }
		pads[m.Name] = pad
		reset(pad)
	end
end

local function padTick(pad: Pad)
	local now = os.clock()
	if pad.state == "launching" then
		return
	end
	-- drop players who stepped off or left, then let newcomers on while there is room
	for i = #pad.members, 1, -1 do
		local m = pad.members[i]
		if not m.Parent or not onPad(pad, m) then
			table.remove(pad.members, i)
			partyOf[m] = nil
			remote:FireClient(m, "close")
		end
	end
	for _, p in Players:GetPlayers() do
		if #pad.members >= pad.size then
			break
		end
		if not partyOf[p] and onPad(pad, p) then
			local leader = pad.members[1]
			local friend = if pad.friendsOnly and leader then isFriend(p, leader) else true
			if friend == nil then
				continue -- still asking Roblox: decide next tick
			end
			if not friend and leader then
				if os.clock() - (lastRefused[p] or 0) > 4 then
					lastRefused[p] = os.clock()
					Data.notify(p, "This pad is FRIENDS ONLY (" .. leader.DisplayName .. "'s friends)", "warn")
				end
				continue
			end
			table.insert(pad.members, p)
			partyOf[p] = pad
		end
	end
	if #pad.members == 0 then
		if pad.state ~= "idle" then
			reset(pad)
		end
		return
	end
	if pad.state == "idle" then
		pad.state = "waiting"
		local firstLeader = pad.members[1]
		local savedSize = firstLeader and tonumber(firstLeader:GetAttribute("SizePick"))
		pad.size = math.clamp(if savedSize then math.floor(savedSize) else 4, #pad.members, 4)
		pad.deadline = now + (if pad.size == 1 then C.PartySoloHold else C.PartyCountdown)
	end
	local leader = pad.members[1]
	if pad.leader ~= leader then
		-- new leader: start from their last pick (WorldPick) if they have that world, else World 1
		local pick = leader:GetAttribute("WorldPick") or 1
		pad.world = if C.worldOpen(leader, pick) then pick else 1
		if pad.leader then
			pad.friendsOnly = false
		end
	end
	pad.leader = leader
	publish(pad)
	local left = math.max(0, math.ceil(pad.deadline - now))
	setSign(pad, string.format("%d/%d • %s", #pad.members, pad.size, SIZE_NAME[pad.size]), "WORLD " .. pad.world .. " • Starts in " .. left .. "s", GREEN)
	for _, m in pad.members do
		remote:FireClient(m, "wait", #pad.members, pad.size, left, leader.DisplayName)
	end
	if left <= 0 or (pad.size > 1 and #pad.members >= pad.size) then
		launch(pad)
	end
end

-- the play board's bar: how many players are standing in a queue right now
local boardText = lobby:FindFirstChild("BoardText")
local boardLabel = boardText and boardText:FindFirstChild("Title", true)
local function boardTick()
	if not boardLabel or not boardLabel:IsA("TextLabel") then
		return
	end
	local n = 0
	for _, pad in pads do
		n += #pad.members
	end
	boardLabel.Text = if n == 0 then "STEP ON A PAD" elseif n == 1 then "1 PLAYER WAITING" else n .. " PLAYERS WAITING"
end

task.spawn(function()
	while true do
		for _, pad in pads do
			padTick(pad)
		end
		boardTick()
		task.wait(0.25)
	end
end)

-- the leader's WORLDS panel
local control = Instance.new("RemoteEvent")
control.Name = "PadControl"
control.Parent = RS:WaitForChild("Remotes")
control.OnServerEvent:Connect(function(player, action, value)
	local pad = partyOf[player]
	if not pad or pad.leader ~= player or pad.state == "launching" then
		return
	end
	if action == "World" and typeof(value) == "number" and C.WorldPlaceIds[value] and C.worldOpen(player, value) then
		pad.world = value
		player:SetAttribute("WorldPick", value) -- remembered for the next pad
	elseif action == "Size" and typeof(value) == "number" then
		local n = math.clamp(math.floor(value), 1, 4)
		if n < #pad.members then
			Data.notify(player, "Already " .. #pad.members .. " players standing on this pad", "warn")
			return
		end
		pad.size = n
		player:SetAttribute("SizePick", n)
		local now = os.clock()
		if n == 1 and pad.deadline - now > C.PartySoloHold then
			pad.deadline = now + C.PartySoloHold
		elseif n > 1 and pad.deadline - now < 6 then
			pad.deadline = now + C.PartyCountdown
		end
	elseif action == "Friends" and typeof(value) == "boolean" then
		pad.friendsOnly = value
		if value then
			-- non-friends already on the pad have to leave
			for i = #pad.members, 2, -1 do
				local m = pad.members[i]
				if not isFriend(m, player, true) then
					table.remove(pad.members, i)
					partyOf[m] = nil
					remote:FireClient(m, "close")
					Data.notify(m, "The leader made this pad FRIENDS ONLY", "warn")
				end
			end
		end
	elseif action == "Start" and #pad.members > 0 then
		launch(pad)
		return
	end
	publish(pad)
end)

Players.PlayerRemoving:Connect(function(p)
	lastRefused[p] = nil
	local pad = partyOf[p]
	partyOf[p] = nil
	if pad then
		local i = table.find(pad.members, p)
		if i then
			table.remove(pad.members, i)
		end
	end
end)
