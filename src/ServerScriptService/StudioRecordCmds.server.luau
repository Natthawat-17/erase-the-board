-- Studio only: chat commands to call bosses / clean the board fast while recording promo clips.
-- Does nothing in a live server.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then return end

local TCS = game:GetService("TextChatService")
local SSS = game:GetService("ServerScriptService")
local RS = game:GetService("ReplicatedStorage")

local function spawnHook(scriptName: string)
	local s = SSS:FindFirstChild(scriptName, true)
	return s and s:WaitForChild("Spawn", 10)
end

local function add(alias: string, fn: (Player) -> ())
	if TCS:FindFirstChild("Rec_" .. alias) then return end
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "Rec_" .. alias
	cmd.PrimaryAlias = "/" .. alias
	cmd.Triggered:Connect(function(src: TextSource)
		local p = game:GetService("Players"):GetPlayerByUserId(src.UserId)
		task.spawn(fn, p)
	end)
	cmd.Parent = TCS
end

local BOSSES = {
	{ "rex", "BossServer", "DoodleRex" },
	{ "ink", "BossServer", "Inktopus" },
	{ "librarian", "LibrarianServer" },
	{ "knight", "InkboundServer" },
	{ "oni", "ShogunServer" },
	{ "raijin", "RaijinServer" },
}

task.defer(function()
	for _, b in BOSSES do
		if SSS:FindFirstChild(b[2], true) then
			add(b[1], function()
				local h = spawnHook(b[2])
				if h then print("[Rec]", b[1], h:Invoke(b[3])) end
			end)
		end
	end

	local bs = SSS:FindFirstChild("BoardServer")
	local bc = bs and bs:WaitForChild("BoardCommand", 10)
	if bc then
		local function zoneId()
			local id = 1
			for k in RS:GetAttributes() do
				local n = k:match("^Clean(%d+)$")
				if n then id = tonumber(n) end
			end
			return id
		end
		add("clean", function(p) print("[Rec] clean", bc:Invoke("clean", zoneId(), p)) end)
		add("almost", function(p) print("[Rec] almost", bc:Invoke("almost", zoneId(), p)) end)
	end
end)
