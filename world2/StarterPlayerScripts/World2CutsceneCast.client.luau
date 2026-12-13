-- World2CutsceneCast (client): brings the real 45-stud Ghost Librarian and licensed SFX into World2Intro,
-- synced frame-for-frame to CutsceneLocal:GetAttribute("T"). Parented inside CutsceneLocal so End / Skip / Death
-- always clean everything up automatically with zero leftovers.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rig = require(RS:WaitForChild("Shared"):WaitForChild("LibrarianRig"))
local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local player = Players.LocalPlayer

-- { t, soundName, volume?, pitch? }
local SFX_CUES = {
	{ 0.05, "Whoosh", 0.9, 1.1 },
	{ 1.05, "Rumble", 0.75, 0.95 },
	{ 2.25, "Zap", 0.9, 1.0 },
	{ 2.30, "Thunder", 0.9, 0.95 },
	{ 3.30, "Whoosh", 0.85, 0.85 },
	{ 4.05, "Whoosh", 1.1, 1.25 },
	{ 4.65, "OniRoar", 0.6, 1.55 },
	{ 4.90, "ShogunBoom", 0.85, 1.15 },
	{ 5.85, "Zap", 0.8, 0.8 },
	{ 5.90, "Rumble", 0.85, 0.9 },
	{ 7.20, "ShogunBoom", 1.0, 0.9 },
	{ 7.22, "Thunder", 1.0, 1.0 },
	{ 7.75, "Earthquake", 0.75, 1.1 },
	{ 9.65, "Whoosh", 1.0, 1.15 },
	{ 10.45, "InkSplash", 0.9, 1.0 },
	{ 11.90, "Zap", 0.9, 1.35 },
	{ 11.95, "Upgrade", 0.9, 1.15 },
	{ 13.20, "Fanfare", 0.7, 1.0 },
}

local function smoothstep(a: number, b: number, x: number): number
	local u = math.clamp((x - a) / math.max(1e-4, b - a), 0, 1)
	return u * u * (3 - 2 * u)
end

local function easeOutCubic(a: number, b: number, x: number): number
	local u = math.clamp((x - a) / math.max(1e-4, b - a), 0, 1)
	return 1 - (1 - u) ^ 3
end

-- Ghost Librarian anchor-local position, yaw (rad), bank (rad), and LibrarianRig mood at timeline time t
local function librarianState(t: number): (Vector3, number, number, string)
	if t < 2.2 then
		local u = smoothstep(0.0, 2.2, t)
		return Vector3.new(0, 32 + 10 * u, -220 + 70 * u), math.pi, 0, "idle"
	elseif t < 4.0 then
		local u = smoothstep(2.2, 4.0, t)
		return Vector3.new(math.sin(u * math.pi) * 6, 42 + 8 * u, -150 + 25 * u), math.pi, math.sin(u * math.pi) * 0.08, "cast"
	elseif t < 4.9 then
		local u = easeOutCubic(4.0, 4.9, t)
		return Vector3.new(math.sin(u * math.pi) * -10, 50 - 29 * u, -125 + 89 * u), math.pi, -0.18 * (1 - u), "dash"
	elseif t < 5.8 then
		local u = smoothstep(4.9, 5.8, t)
		return Vector3.new(0, 21 - 1 * u, -36 + 2 * u), math.pi, 0, "idle"
	elseif t < 7.2 then
		local u = smoothstep(5.8, 7.2, t)
		return Vector3.new(0, 20 + 1 * u, -34 + 5 * u), math.pi, 0, "cast"
	elseif t < 9.6 then
		local u = easeOutCubic(7.2, 7.6, t)
		local v = smoothstep(7.8, 9.6, t)
		return Vector3.new(0, 21 + 2 * u + 3 * v, -29 + 5 * u - 8 * v), math.pi, 0, "cast"
	elseif t < 10.6 then
		local u = smoothstep(9.6, 10.6, t)
		return Vector3.new(math.sin(u * math.pi) * 14, 26 + 22 * u, -32 - 108 * u), math.pi + 0.25 * math.sin(u * math.pi), 0.22 * math.sin(u * math.pi), "dash"
	else
		local mood = if t >= 13.0 then "cast" else "idle"
		return Vector3.new(0, 48, -140), math.pi, 0, mood
	end
end

local activeConn: RBXScriptConnection? = nil

local function stopActive()
	if activeConn then
		activeConn:Disconnect()
		activeConn = nil
	end
end

local function attach(folder: Instance)
	if folder.Name ~= "CutsceneLocal" then
		return
	end
	if player:GetAttribute("CutsceneName") ~= "World2Intro" then
		return
	end
	stopActive()

	local anchorAttr = player:GetAttribute("CutsceneAnchor")
	local anchor = if typeof(anchorAttr) == "CFrame" then anchorAttr else CFrame.new(0, 0.64, 174)

	local parts: { [string]: BasePart } = {}
	local tpl = RS:FindFirstChild("CutsceneGhostLibrarian")
	if tpl and tpl:IsA("Model") then
		local ghost = tpl:Clone()
		ghost.Name = "CutsceneGhostLibrarianLocal"
		for _, n in { "Ghost_Body", "Ghost_Wisp", "Ghost_Glow", "Ghost_Book", "Ghost_BookGlow", "Ghost_BookOpen" } do
			local p = ghost:FindFirstChild(n)
			if p and p:IsA("BasePart") then
				parts[n] = p
			end
		end
		ghost.Parent = folder -- CutsceneKit destroys CutsceneLocal on end / skip / death
	end

	local fired: { [number]: boolean } = {}
	local activeSounds: { Sound } = {}

	local function cleanupSounds()
		for _, s in activeSounds do
			if s and s.Parent then
				s:Stop()
				s:Destroy()
			end
		end
		table.clear(activeSounds)
	end

	folder.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			stopActive()
			cleanupSounds()
		end
	end)

	activeConn = RunService.RenderStepped:Connect(function()
		if not folder.Parent then
			stopActive()
			cleanupSounds()
			return
		end
		local t = folder:GetAttribute("T")
		if type(t) ~= "number" then
			return
		end

		-- Fire SFX cues on timeline T
		for i, cue in SFX_CUES do
			if not fired[i] and t >= cue[1] then
				fired[i] = true
				-- Skip cues far in the past (e.g., late start seek)
				if t - cue[1] <= 0.4 then
					local s = Sounds.play(cue[2], { volume = cue[3], pitch = cue[4] })
					if s then
						table.insert(activeSounds, s)
					end
				end
			end
		end

		-- Pose Ghost Librarian synced to timeline T
		if next(parts) ~= nil then
			local pos, yaw, bank, mood = librarianState(t)
			local root = anchor * CFrame.new(pos) * CFrame.Angles(0, yaw, bank)
			local cfs = Rig.place(root, t * 1.4, mood)
			for name, cf in cfs do
				local p = parts[name]
				if p then
					p.CFrame = cf
				end
			end
		end
	end)
end

for _, c in workspace:GetChildren() do
	task.spawn(attach, c)
end
workspace.ChildAdded:Connect(attach)
