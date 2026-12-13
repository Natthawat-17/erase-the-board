-- World3CutsceneCast (client): brings the real 100-stud animated Oni Shogun (driven by ShogunClient via tag "ShogunRig")
-- and 18 licensed SFX cues into World3Intro, synced frame-for-frame to CutsceneLocal:GetAttribute("T").
-- Parented inside CutsceneLocal so End / Skip / Death clean everything up automatically with zero leftovers.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local player = Players.LocalPlayer

local SHOGUN_SCALE = 2.0 -- ~100 studs tall in the courtyard (huge samurai titan silhouette!)

-- { t, soundName, volume?, pitch? }
local SFX_CUES = {
	{ 0.05, "Gong", 0.75, 1.0 },
	{ 0.12, "Whoosh", 0.9, 1.1 },
	{ 1.05, "Rumble", 0.8, 0.95 },
	{ 2.25, "Thunder", 0.95, 0.9 },
	{ 2.50, "InkSplash", 0.85, 0.9 },
	{ 3.30, "Whoosh", 0.85, 0.85 },
	{ 4.10, "OniRoar", 0.95, 0.85 },
	{ 4.90, "ShogunBoom", 1.0, 0.85 },
	{ 4.95, "Earthquake", 0.85, 1.1 },
	{ 5.85, "ShogunStomp", 0.8, 0.9 },
	{ 6.20, "Zap", 0.85, 0.85 },
	{ 6.75, "ShogunSlash", 1.0, 0.95 },
	{ 7.20, "ShogunBoom", 1.0, 0.8 },
	{ 7.22, "Thunder", 1.0, 0.95 },
	{ 7.50, "InkSplash", 0.9, 0.85 },
	{ 7.75, "Earthquake", 0.8, 1.0 },
	{ 9.65, "ShogunStomp", 0.85, 1.1 },
	{ 10.10, "Whoosh", 0.95, 1.05 },
	{ 11.90, "Zap", 0.9, 1.3 },
	{ 11.95, "Upgrade", 0.95, 1.1 },
	{ 13.20, "Gong", 0.85, 1.1 },
	{ 13.35, "Fanfare", 0.75, 1.0 },
}

local function smoothstep(a: number, b: number, x: number): number
	local u = math.clamp((x - a) / math.max(1e-4, b - a), 0, 1)
	return u * u * (3 - 2 * u)
end

local function easeInQuad(a: number, b: number, x: number): number
	local u = math.clamp((x - a) / math.max(1e-4, b - a), 0, 1)
	return u * u
end

-- Oni Shogun anchor-local (pos, yawRad, clipName, clipSpeed) at timeline time t
-- Note: template faces -Z, so yaw = math.pi faces +Z (straight at the player!).
local function shogunState(t: number): (Vector3, number, string, number)
	if t < 4.0 then
		-- Perched far above the citadel roof/sky before his meteor drop
		return Vector3.new(0, 220, -140), math.pi, "Raise", 1.0
	elseif t < 4.9 then
		-- Meteor drop straight out of the sky onto the stone avenue!
		local u = easeInQuad(4.0, 4.9, t)
		return Vector3.new(0, 220 - 221 * u, -140 + 78 * u), math.pi, "Raise", 1.0
	elseif t < 5.8 then
		-- Landed towering right in front of the player at z = -62!
		return Vector3.new(0, -1, -62), math.pi, "Idle", 1.0
	elseif t < 6.48 then
		-- Raises giant katana overhead in slow-mo tension
		return Vector3.new(0, -1, -62), math.pi, "Raise", 0.85
	elseif t < 8.4 then
		-- Real animated katana Slash! (Clips.SLASH_HIT = 0.72s -> blade hits at exact T = 7.20s!)
		return Vector3.new(0, -1, -62), math.pi, "Slash", 1.0
	elseif t < 9.6 then
		-- Recovers towering over the slashed courtyard
		return Vector3.new(0, -1, -62), math.pi, "Idle", 1.0
	elseif t < 11.2 then
		-- Bounds/charges back toward the Sumi-Ink Scroll!
		local u = smoothstep(9.6, 11.2, t)
		local arcY = math.sin(u * math.pi) * 26
		return Vector3.new(0, -1 + arcY, -62 - 148 * u), 0, "Charge", 1.3
	elseif t < 13.0 then
		-- Turns back to face the player from the foot of the colossal scroll
		return Vector3.new(0, -1, -210), math.pi, "Idle", 1.0
	else
		-- Raises katana in final challenge before the scroll!
		return Vector3.new(0, -1, -210), math.pi, "Raise", 1.0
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
	if player:GetAttribute("CutsceneName") ~= "World3Intro" then
		return
	end
	stopActive()

	local anchorAttr = player:GetAttribute("CutsceneAnchor")
	local anchor = if typeof(anchorAttr) == "CFrame" then anchorAttr else CFrame.new(0, 3.0, 200)

	local shogun: Model? = nil
	local tpl = RS:FindFirstChild("CutsceneOniShogun")
	if tpl and tpl:IsA("Model") then
		local clone = tpl:Clone()
		clone.Name = "CutsceneOniShogunLocal"
		clone:ScaleTo(SHOGUN_SCALE)
		local startPos, startYaw, startClip, startSpd = shogunState(0)
		local startCF = anchor * CFrame.new(startPos) * CFrame.Angles(0, startYaw, 0)
		clone:PivotTo(startCF)
		clone:SetAttribute("Root", startCF)
		clone:SetAttribute("S", SHOGUN_SCALE)
		clone:SetAttribute("Clip", startClip)
		clone:SetAttribute("ClipT0", workspace:GetServerTimeNow())
		clone:SetAttribute("ClipSpeed", startSpd)
		clone.Parent = folder -- CutsceneKit destroys CutsceneLocal on end / skip / death
		CollectionService:AddTag(clone, "ShogunRig")
		shogun = clone
	end

	local lastClip: string? = nil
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

		for i, cue in SFX_CUES do
			if not fired[i] and t >= cue[1] then
				fired[i] = true
				if t - cue[1] <= 0.4 then
					local s = Sounds.play(cue[2], { volume = cue[3], pitch = cue[4] })
					if s then
						table.insert(activeSounds, s)
					end
				end
			end
		end

		if shogun and shogun.Parent then
			local pos, yaw, clipName, clipSpd = shogunState(t)
			local rootCF = anchor * CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
			shogun:SetAttribute("Root", rootCF)
			if clipName ~= lastClip then
				lastClip = clipName
				shogun:SetAttribute("Clip", clipName)
				shogun:SetAttribute("ClipT0", workspace:GetServerTimeNow())
				shogun:SetAttribute("ClipSpeed", clipSpd)
			end
		end
	end)
end

for _, c in workspace:GetChildren() do
	task.spawn(attach, c)
end
workspace.ChildAdded:Connect(attach)
