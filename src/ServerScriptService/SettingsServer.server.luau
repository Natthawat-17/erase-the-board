-- SETTINGS on the server (★ made by Claude, 2026-11-26), lobby and every world. See Config: C.SettingsList.
-- Loads the player's settings from their own DataStore key (C.SettingsStore, u_<UserId>) into attributes Set_<id>,
-- takes changes from SettingsClient (Remotes.SetSetting(id, value), checked against the list) and saves them when they
-- leave (and a few seconds after the last change). It never touches the main save.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local C = require(RS.Shared.Config)

local remotes = RS:WaitForChild("Remotes")
local remote = remotes:FindFirstChild("SetSetting") or Instance.new("RemoteEvent")
remote.Name = "SetSetting"
remote.Parent = remotes

local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore(C.SettingsStore)
end)

local loaded: { [Player]: boolean } = {}
local dirty: { [Player]: boolean } = {}

local function key(p: Player): string
	return "u_" .. p.UserId
end

local function clean(st: any, v: any): any
	if st.kind == "slider" then
		if typeof(v) ~= "number" or v ~= v then
			return nil
		end
		return math.clamp(math.floor(v + 0.5), 0, 100)
	end
	if typeof(v) ~= "boolean" then
		return nil
	end
	return v
end

local function load(p: Player)
	for _, st in C.SettingsList do
		p:SetAttribute("Set_" .. st.id, st.default)
	end
	local data
	if store then
		local ok, res = pcall(function()
			return (store :: DataStore):GetAsync(key(p))
		end)
		if ok then
			data = res
		end
	end
	if typeof(data) == "table" and p.Parent then
		for _, st in C.SettingsList do
			local v = clean(st, data[st.id])
			if v ~= nil then
				p:SetAttribute("Set_" .. st.id, v)
			end
		end
	end
	loaded[p] = true
end

local function save(p: Player)
	if not store or not loaded[p] or not dirty[p] then
		return
	end
	dirty[p] = nil
	local data = {}
	for _, st in C.SettingsList do
		data[st.id] = p:GetAttribute("Set_" .. st.id)
	end
	pcall(function()
		(store :: DataStore):SetAsync(key(p), data)
	end)
end

remote.OnServerEvent:Connect(function(p: Player, id: any, value: any)
	local st = typeof(id) == "string" and C.SettingById[id]
	if not st or not loaded[p] then
		return
	end
	local v = clean(st, value)
	if v == nil then
		return
	end
	p:SetAttribute("Set_" .. st.id, v)
	if not dirty[p] then
		dirty[p] = true
		task.delay(8, function()
			if p.Parent then
				save(p)
			end
		end)
	end
end)

Players.PlayerAdded:Connect(load)
for _, p in Players:GetPlayers() do
	task.spawn(load, p)
end
Players.PlayerRemoving:Connect(function(p)
	save(p)
	loaded[p] = nil
	dirty[p] = nil
end)
game:BindToClose(function()
	for _, p in Players:GetPlayers() do
		save(p)
	end
end)
