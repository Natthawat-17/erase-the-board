-- World2IntroOnJoin (server): plays World2Intro once on a player's first entry to World 2
-- (CutsceneKit remembers seen state via Replay = "saved"; Admin Panel "Replay cutscene" forgets & replays anytime).
-- Based on IntroOnJoin by fwjelaa (FWJ STUDIOS).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- Expose a clean static copy of GhostLibrarian for the client cutscene companion (mirrors World 1's CutsceneRex)
if not ReplicatedStorage:FindFirstChild("CutsceneGhostLibrarian") then
	local assets = ServerStorage:FindFirstChild("LibraryAssets")
	local tpl = assets and assets:FindFirstChild("GhostLibrarian")
	if tpl then
		local m = tpl:Clone()
		m.Name = "CutsceneGhostLibrarian"
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			elseif d:IsA("BaseScript") then
				d:Destroy()
			end
		end
		m.Parent = ReplicatedStorage
	end
end

local SCENE = "World2Intro"
local KIT_WAIT = 60
local ROOT_WAIT = 15
local DELAY = 1.5

local tried = {}
local api = nil
local noKit = false
local said = false

local function warnOnce(msg)
	if not said then
		said = true
		warn("World2IntroOnJoin: " .. tostring(msg) .. " (later problems are not logged)")
	end
end

local function findApi()
	if api or noKit then
		return api
	end
	local kit = ReplicatedStorage:WaitForChild("CutsceneKit", KIT_WAIT)
	local found = kit and kit:WaitForChild("Api", KIT_WAIT)
	if found and found:IsA("BindableFunction") then
		api = found
	else
		noKit = true
	end
	return api
end

local function installed()
	local folder = ReplicatedStorage:FindFirstChild("Cutscenes")
	local module = folder and folder:FindFirstChild(SCENE)
	return module ~= nil and module:IsA("ModuleScript")
end

local function playIntro(player, char)
	local kitApi = findApi()
	if not kitApi or not installed() then
		return
	end
	if not char:WaitForChild("HumanoidRootPart", ROOT_WAIT) then
		return
	end
	local deadline = os.clock() + 15
	while player.Parent == Players and not player:GetAttribute("DataLoaded") and os.clock() < deadline do
		task.wait(0.2)
	end
	task.wait(DELAY)
	if player.Parent ~= Players or player.Character ~= char or char.Parent == nil then
		return
	end
	local called, ok, why = pcall(kitApi.Invoke, kitApi, "Play", player, SCENE)
	if not called then
		warnOnce("CutsceneKit's Play errored: " .. tostring(ok))
	elseif ok ~= true and why ~= "seen" then
		warnOnce(("%s did not start for %s: %s"):format(SCENE, player.Name, tostring(why)))
	end
end

local function onCharacter(player, char)
	if tried[player] then
		return
	end
	tried[player] = true
	task.spawn(function()
		local ok, err = pcall(playIntro, player, char)
		if not ok then
			warnOnce(err)
		end
	end)
end

local function watch(player)
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(watch)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(watch, player)
end
Players.PlayerRemoving:Connect(function(player)
	tried[player] = nil
end)
