--!strict
-- World entry cutscene: plays once per player per world (first entry only).
-- Seen flags live in their own DataStore (ETBIntro_v1, key = userId, value = { W1 = true, ... }).
-- The player gets attribute "Intro" = "pending" | "seen"; CutsceneClient plays when it is "pending" and fires IntroDone.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
local DataStoreService = game:GetService("DataStoreService")

local WORLD_KEY = ({ [83431339801456] = "W1" })[game.PlaceId] or "W1"

local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore("ETBIntro_v1")
end)

-- Rex silhouette for the World 1 cutscene: the client cannot see ServerStorage, so expose a copy
if WORLD_KEY == "W1" and not RS:FindFirstChild("CutsceneRex") then
	local assets = SS:FindFirstChild("ETBAssets")
	local tpl = assets and assets:FindFirstChild("DoodleRex")
	if tpl then
		local m = tpl:Clone()
		m.Name = "CutsceneRex"
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			elseif d:IsA("Script") or d:IsA("LocalScript") then
				d:Destroy()
			end
		end
		m.Parent = RS
	end
end

local done = RS:FindFirstChild("IntroDone") :: RemoteEvent?
if not done then
	local e = Instance.new("RemoteEvent")
	e.Name = "IntroDone"
	e.Parent = RS
	done = e
end

local tutDone = RS:FindFirstChild("TutorialDone") :: RemoteEvent?
if not tutDone then
	local e = Instance.new("RemoteEvent")
	e.Name = "TutorialDone"
	e.Parent = RS
	tutDone = e
end
;(tutDone :: RemoteEvent).OnServerEvent:Connect(function(p: Player)
	p:SetAttribute("TutorialDone", true)
end)

local function load(p: Player)
	local seen = false
	if store then
		local ok, data = pcall(function()
			return (store :: DataStore):GetAsync(tostring(p.UserId))
		end)
		if ok and type(data) == "table" and data[WORLD_KEY] then
			seen = true
		elseif not ok then
			seen = true -- DataStore down: don't risk replaying every time
		end
	else
		seen = true
	end
	if p.Parent then
		p:SetAttribute("Intro", if seen then "seen" else "pending")
	end
end

Players.PlayerAdded:Connect(load)
for _, p in Players:GetPlayers() do
	task.spawn(load, p)
end

;(done :: RemoteEvent).OnServerEvent:Connect(function(p: Player)
	if p:GetAttribute("Intro") ~= "pending" then
		return
	end
	p:SetAttribute("Intro", "seen")
	if store then
		pcall(function()
			(store :: DataStore):UpdateAsync(tostring(p.UserId), function(old)
				local t = if type(old) == "table" then old else {}
				t[WORLD_KEY] = true
				return t
			end)
		end)
	end
end)
