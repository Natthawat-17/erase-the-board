-- Classes in the GAME place: reads the class record the player rolled in the LOBBY (DataStore C.ClassStore, key u_<UserId>),
-- pays for the lobby's class spins with gems, and runs the class SKILL. Passives are plain multipliers read through
-- Config.classMul (Data.stat, BoardServer, CartServer ...).
-- Class GEMS: class spins in the lobby are paid in gems. The lobby cannot write the main save, so it adds the price to the
-- record's gemSpent; settleGems() takes the difference off here (see Config: SpinCost).
-- Every skill used is sent to all clients (Remotes.ClassFX) so ClassFXClient can play its VFX.
-- A skill is started with the ClassSkill remote (client: ClassClient, key Q / button):
--   timed skills set player attributes SkillEnds (server time) -> Config.classMul applies skill.mul until then
--   Black Hole Erase is instant: the client sends the board point it aims at (a Vector2 in 0..1) and the server erases
--   a big circle there. Every skill then waits SkillReady (cooldown) before it can be used again.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RS = game:GetService("ReplicatedStorage")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)
local Outfit = require(script.Parent.Core.Outfit)

local remotes = RS:WaitForChild("Remotes")
local skillRemote = remotes:FindFirstChild("ClassSkill") or Instance.new("RemoteEvent")
skillRemote.Name = "ClassSkill"
skillRemote.Parent = remotes
local fxRemote = remotes:FindFirstChild("ClassFX") or Instance.new("RemoteEvent") -- skill VFX for everyone (ClassFXClient)
fxRemote.Name = "ClassFX"
fxRemote.Parent = remotes
local api = script.Parent:WaitForChild("BoardServer"):WaitForChild("DroneApi") :: BindableFunction

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(C.ClassStore)
	end)
	if ok then
		store = result
	end
end

local records: { [Player]: any } = {}

local function key(player: Player): string
	return "u_" .. player.UserId
end

local function loadRecord(player: Player)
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
end

local settleGems: (Player) -> () -- defined below

local function setup(player: Player)
	player:SetAttribute("SkillEnds", 0)
	player:SetAttribute("SkillReady", 0)
	task.spawn(function()
		loadRecord(player)
		settleGems(player)
	end)
	Outfit.watch(player) -- the player wears their class
	-- a new class starts with a fresh skill
	player:GetAttributeChangedSignal("Class"):Connect(function()
		player:SetAttribute("SkillEnds", 0)
		player:SetAttribute("SkillReady", 0)
	end)
end
Players.PlayerAdded:Connect(setup)
for _, p in Players:GetPlayers() do
	setup(p)
end
Players.PlayerRemoving:Connect(function(p)
	records[p] = nil
end)

-- class gems: the lobby only adds spin prices to the record's gemSpent; take what is still owed off the real gems here
-- (once the main save AND the class record are loaded). GemPaid goes into the main save together with the new Gems.
function settleGems(player: Player)
	for _ = 1, 60 do
		if not player.Parent then
			return
		end
		local st = Data.status(player)
		if st == "failed" then
			return -- nothing is saved this visit, so nothing is taken either
		end
		if st == "ready" and records[player] then
			break
		end
		task.wait(0.5)
	end
	local rec = records[player]
	if not rec or Data.status(player) ~= "ready" then
		return
	end
	local owed = rec.gemSpent - (player:GetAttribute("GemPaid") or 0)
	if owed == 0 then
		return
	end
	player:SetAttribute("Gems", math.max(0, (player:GetAttribute("Gems") or 0) - owed))
	player:SetAttribute("GemPaid", rec.gemSpent)
	Data.save(player)
end

-- returns true and the board point (a CFrame facing out of the board) when the hole was made
local function blackHole(player: Player, skill: any, aim: any): (boolean, CFrame?)
	if typeof(aim) ~= "Vector2" or aim.X ~= aim.X or aim.Y ~= aim.Y or aim.X < 0 or aim.X > 1 or aim.Y < 0 or aim.Y > 1 then
		Data.notify(player, "Aim at the board first!", "warn")
		return false
	end
	local zone = C.Zones[1]
	local board = C.getBoard(1)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not board or not root then
		return false
	end
	local px, py = aim.X * zone.width, aim.Y * zone.height
	if (C.toWorld(zone, board, px, py) - root.Position).Magnitude > 140 then
		Data.notify(player, "Too far from that spot", "warn")
		return false
	end
	local capacity = Data.stat(player, "Capacity")
	local dust = player:GetAttribute("Dust") or 0
	local space = math.max(0, capacity - dust)
	local at = C.toWorld(zone, board, px, py)
	-- the WHOLE circle is erased (no limit: a limit stopped it part way, the board is erased row by row from the top);
	-- the bucket only takes what still fits, the rest of that ink is simply gone
	local n, cents = api:Invoke("stamp", zone.id, { px, py, px, py, skill.blackHoleStuds * C.PixelsPerStud, math.huge, C.InkLayers }, player)
	if not n or n <= 0 then
		Data.notify(player, "Nothing to erase there", "warn")
		return false
	end
	local kept = math.min(n, space)
	player:SetAttribute("Dust", dust + kept)
	player:SetAttribute("InkCents", (player:GetAttribute("InkCents") or 0) + cents * (kept / n) * C.classMul(player, "InkValue"))
	Data.quest(player, "dust", kept)
	if kept < n then
		Data.notify(player, "Bucket full: some ink was lost. Sell at the SELL pad", "warn")
	end
	if dust + kept >= capacity then
		Data.quest(player, "fill")
		Data.notify(player, "Bucket full! Sell it at the SELL pad", "warn")
	end
	return true, CFrame.lookAt(at, at + board.CFrame.LookVector)
end

skillRemote.OnServerEvent:Connect(function(player: Player, aim: any)
	local cls = C.classOf(player)
	local skill = cls.skill
	if cls.id == "" then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now < (player:GetAttribute("SkillReady") or 0) then
		return
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local fxAt: CFrame
	if skill.blackHoleStuds then
		local ok, at = blackHole(player, skill, aim)
		if not ok or not at then
			return
		end
		fxAt = at
	else
		player:SetAttribute("SkillEnds", now + skill.duration)
		fxAt = (player.Character :: Model):GetPivot()
	end
	fxRemote:FireAllClients(player, skill.id, fxAt, skill.duration)
	player:SetAttribute("SkillReady", now + skill.cooldown)
	Data.notify(player, skill.name .. "!", "quest")
end)
