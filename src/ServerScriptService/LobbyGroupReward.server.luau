-- GROUP REWARD (made by Claude, 2026-12-01), LOBBY only. The GROUP REWARD chest by the spawn (workspace.Lobby.GroupChest).
-- Members of the game's Roblox group (Config C.Group.Id) get, once per account: C.Group.Gems gems + the Group Cap hat
-- (worn at once when no hat is worn). "Claimed" = the class record owns the Group Cap, so the gems and the hat are given in
-- ONE atomic LobbyClass Mutate and can never be given twice. C.Group.Id = 0 (no group yet): the chest says "coming soon".
-- Not a member: the client shows the join card (GroupService:PromptJoinAsync) and asks again after joining.
-- Remotes.GroupReward (RemoteEvent): server -> client ("join") ("claimed"); client -> server ("Claim")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local GroupService = game:GetService("GroupService")
local C = require(RS.Shared.Config)
local Data = require(script.Parent.Core.Data)

local remote = Instance.new("RemoteEvent")
remote.Name = "GroupReward"
remote.Parent = RS:WaitForChild("Remotes")

local mutateFn = script.Parent:WaitForChild("LobbyClass"):WaitForChild("Mutate") :: BindableFunction
local G = C.Group or { Id = 0, Gems = 100, Hat = "GroupCap" }

-- true / false, or nil when Roblox could not be asked
local function inGroup(player: Player): boolean?
	local id = G.Id
	local ok, res = pcall(function()
		return player:IsInGroupAsync(id)
	end)
	if not ok then
		ok, res = pcall(function()
			return player:IsInGroup(id)
		end)
	end
	if ok and res then
		return true
	end
	-- fresh check: the first answer above can be cached for the session (player joined the group just now)
	local ok2, groups = pcall(function()
		return GroupService:GetGroupsAsync(player.UserId)
	end)
	if ok2 and typeof(groups) == "table" then
		for _, g in groups do
			if g.Id == id then
				return true
			end
		end
		return false
	end
	return if ok then res == true else nil
end

local busy: { [Player]: boolean } = {}
local function claim(player: Player)
	if busy[player] then
		return
	end
	if not G.Id or G.Id <= 0 then
		Data.notify(player, "The CLEAN THE BOARD group is coming soon!", "info")
		return
	end
	if C.ownsCos(player, G.Hat) then
		Data.notify(player, "You already claimed the group reward. Thanks for joining!", "info")
		return
	end
	busy[player] = true
	local member = inGroup(player)
	if member == nil then
		busy[player] = nil
		Data.notify(player, "Could not check the group right now, try again", "warn")
		return
	end
	if not member then
		busy[player] = nil
		remote:FireClient(player, "join")
		return
	end
	local had = false
	local ok = mutateFn:Invoke(player, function(r)
		if r.cos.owned[G.Hat] then
			had = true
			return nil
		end
		r.cos.owned[G.Hat] = true
		if r.cos.eq.Hat == "" then
			r.cos.eq.Hat = G.Hat -- nothing on the head yet: put the cap on
		end
		r.gemSpent = (r.gemSpent or 0) - G.Gems -- same as a gem pack in the lobby (MarketplaceServer grantGems)
		return true
	end)
	busy[player] = nil
	if ok then
		remote:FireClient(player, "claimed")
		Data.notify(player, "Group reward: +" .. G.Gems .. " Gems and the Group Cap!", "quest")
	elseif had then
		Data.notify(player, "You already claimed the group reward. Thanks for joining!", "info")
	else
		Data.notify(player, "Could not save, try again", "warn")
	end
end

remote.OnServerEvent:Connect(function(player: Player, action: any)
	if action == "Claim" then
		claim(player)
	end
end)

-- the chest: a prompt + a sign + a little gold glitter
local chest = workspace:WaitForChild("Lobby"):WaitForChild("GroupChest", 30)
if chest then
	local body = chest:WaitForChild("Hit")
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Claim"
	prompt.ActionText = "Claim"
	prompt.ObjectText = "Group Reward"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(claim)

	local glit = Instance.new("ParticleEmitter")
	glit.Name = "Glitter"
	glit.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	glit.Color = ColorSequence.new(Color3.fromRGB(255, 225, 90), Color3.fromRGB(200, 140, 255))
	glit.LightEmission = 1
	glit.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	glit.Lifetime = NumberRange.new(0.8, 1.4)
	glit.Rate = 6
	glit.Speed = NumberRange.new(0.5, 1.5)
	glit.SpreadAngle = Vector2.new(180, 180)
	glit.Parent = body
end

Players.PlayerRemoving:Connect(function(p)
	busy[p] = nil
end)
