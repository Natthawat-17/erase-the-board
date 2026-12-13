-- World1CutsceneCast (client): brings the real 40-stud colorful animated Doodle Rex (driven by Shared.RexRig)
-- and 21 synced World 1 SFX cues (SoundService.CutsceneW1 + Shared.Sounds) into World1Intro.
-- Parented inside CutsceneLocal so End / Skip / Death clean everything up automatically with zero leftovers.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Sounds = require(RS:WaitForChild("Shared"):WaitForChild("Sounds"))
local RexRig = require(RS:WaitForChild("Shared"):WaitForChild("RexRig"))
local player = Players.LocalPlayer

local REX_SCALE = 6.5 -- ~40 studs tall in the giant classroom!

-- { t, source ("w1" | "shared"), name, volume?, pitch? }
local SFX_CUES = {
	{ 0.05, "w1", "Whoosh", 0.85, 1.1 },
	{ 0.15, "w1", "Chalk", 0.65, 1.0 },
	{ 0.45, "w1", "Music", 0.45, 1.0 },
	{ 1.05, "shared", "Rumble", 0.75, 1.0 },
	{ 2.25, "w1", "Flicker", 0.9, 1.0 },
	{ 2.30, "shared", "Thunder", 0.9, 0.95 },
	{ 2.60, "w1", "Growl", 0.75, 0.9 },
	{ 3.35, "w1", "Whoosh", 0.85, 0.88 },
	{ 4.10, "w1", "Growl", 0.85, 0.95 },
	{ 4.90, "w1", "Boom", 1.0, 0.88 },
	{ 5.85, "shared", "Rumble", 0.85, 0.85 },
	{ 6.30, "w1", "Growl", 0.95, 0.85 },
	{ 6.60, "shared", "Zap", 0.8, 0.9 },
	{ 7.20, "w1", "Boom", 1.0, 0.8 },
	{ 7.22, "shared", "Thunder", 1.0, 0.92 },
	{ 7.75, "w1", "Boom", 0.75, 1.05 },
	{ 8.85, "w1", "Whoosh", 0.95, 0.82 },
	{ 9.70, "w1", "Sting", 0.65, 1.0 },
	{ 10.70, "w1", "Boom", 0.85, 1.0 },
	{ 11.90, "shared", "Zap", 0.9, 1.25 },
	{ 11.95, "shared", "Upgrade", 0.95, 1.1 },
	{ 13.20, "w1", "Sting", 0.85, 1.05 },
	{ 13.35, "shared", "Fanfare", 0.78, 1.0 },
}

local function smoothstep(a: number, b: number, x: number): number
	local u = math.clamp((x - a) / math.max(1e-4, b - a), 0, 1)
	return u * u * (3 - 2 * u)
end

-- Doodle Rex anchor-local (pos, yawRad, animName, animLocalTime)
-- Note: RexRig head faces -Z in model space, so yaw = math.pi faces +Z (straight at the player!).
local function rexState(t: number): (boolean, Vector3, number, string, number)
	if t < 2.25 then
		-- Hidden below the floor until Living Ink erupts off the Whiteboard
		return false, Vector3.new(0, -120, -58), math.pi, "Idle", 0
	elseif t < 4.85 then
		-- Bursts UP out of the classroom floor & roars! (RexRig.Anims.Intro len=3.4)
		return true, Vector3.new(0, 0, -56), math.pi, "Intro", (t - 2.25) * 1.15
	elseif t < 6.20 then
		-- Lunges forward toward the player and snaps jaws! (MarkerBite)
		local u = smoothstep(4.85, 5.75, t)
		return true, Vector3.new(0, 0, -56 + 18 * u), math.pi, "MarkerBite", (t - 4.85) * 1.4
	elseif t < 8.55 then
		-- Massive PhaseChange roar synced so jaw bursts wide right at T = 7.20s (anim t = 0.7s -> start at 6.50, or 6.20*0.7)
		return true, Vector3.new(0, 0, -38), math.pi, "PhaseChange", math.max(0, (t - 6.50))
	elseif t < 10.60 then
		-- Coils back and whips a full 360 TailSwipe!
		return true, Vector3.new(0, 0, -38), math.pi, "TailSwipe", (t - 8.55) * 1.1
	elseif t < 12.60 then
		-- Summon stomp & charges back in front of the Giant Whiteboard!
		local u = smoothstep(10.60, 12.20, t)
		return true, Vector3.new(0, 0, -38 - 34 * u), math.pi, "Summon", (t - 10.60) * 1.25
	else
		-- Looms and roars defiantly in front of the Giant Whiteboard!
		return true, Vector3.new(0, 0, -72), math.pi, "Roar", (t - 12.60) * 0.9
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
	if player:GetAttribute("CutsceneName") ~= "World1Intro" then
		return
	end
	stopActive()

	local anchorAttr = player:GetAttribute("CutsceneAnchor")
	local anchor = if typeof(anchorAttr) == "CFrame" then anchorAttr else CFrame.new(0, 0.06, 55.0)

	local rex: Model? = nil
	local rexParts: { [string]: BasePart } = {}
	local tpl = RS:FindFirstChild("CutsceneRex")
	if tpl and tpl:IsA("Model") then
		local clone = tpl:Clone()
		clone.Name = "CutsceneRexLocal"
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
				if d.Name:sub(1, 4) == "Hit_" or d.Name == "RootPart" then
					d.Transparency = 1
				else
					d.Size *= REX_SCALE
				end
			elseif d:IsA("SpecialMesh") then
				d.Scale *= REX_SCALE
			end
		end
		-- Subtle glowing crimson boss rim highlight while keeping Doodle Rex's full voxel colors!
		local hl = Instance.new("Highlight")
		hl.FillColor = Color3.fromRGB(255, 65, 55)
		hl.FillTransparency = 0.88
		hl.OutlineColor = Color3.fromRGB(255, 80, 65)
		hl.OutlineTransparency = 0.15
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = clone

		for _, j in RexRig.Joints do
			local part = clone:FindFirstChild(j.name)
			if part and part:IsA("BasePart") then
				rexParts[j.name] = part
			end
		end
		local rp = clone:FindFirstChild("RootPart")
		if rp and rp:IsA("BasePart") then
			rexParts.Root = rp
		end
		clone.Parent = folder -- CutsceneKit destroys CutsceneLocal on end / skip / death
		rex = clone
	end

	local w1Sfx = SoundService:FindFirstChild("CutsceneW1")
	local fired: { [number]: boolean } = {}
	local activeSounds: { Sound } = {}

	local function playW1(name: string, vol: number?, pitch: number?): Sound?
		if not w1Sfx then
			return nil
		end
		local base = w1Sfx:FindFirstChild(name)
		if not (base and base:IsA("Sound")) then
			return nil
		end
		local s = base:Clone()
		if vol then
			s.Volume = vol
		end
		s.PlaybackSpeed = pitch or 1
		s.Parent = SoundService
		s:Play()
		table.insert(activeSounds, s)
		s.Ended:Connect(function()
			s:Destroy()
		end)
		return s
	end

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

	local lastAnim = ""
	local prevPose: any = nil
	local curPose: any = nil
	local blendStart = 0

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
				if t - cue[1] <= 0.45 then
					local s: Sound?
					if cue[2] == "w1" then
						s = playW1(cue[3], cue[4], cue[5])
					else
						s = Sounds.play(cue[3], { volume = cue[4], pitch = cue[5] })
					end
					if s then
						table.insert(activeSounds, s)
					end
				end
			end
		end

		if rex and rex.Parent then
			local visible, pos, yaw, animName, animT = rexState(t)
			local rootCF = anchor * CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
			if not visible then
				rootCF = anchor * CFrame.new(0, -240, -58)
			end
			if animName ~= lastAnim then
				prevPose = curPose
				lastAnim = animName
				blendStart = os.clock()
				rex:SetAttribute("Anim", animName)
			end
			local pose = RexRig.pose(animName, animT)
			local k = math.clamp((os.clock() - blendStart) / 0.18, 0, 1)
			if prevPose and k < 1 then
				pose = RexRig.blend(prevPose, pose, k)
			end
			curPose = pose
			local cfs = RexRig.solve(pose, rootCF, REX_SCALE)
			for name, part in rexParts do
				local cf = cfs[name]
				if cf and part.Parent then
					part.CFrame = cf
				end
			end
		end
	end)
end

for _, c in workspace:GetChildren() do
	task.spawn(attach, c)
end
workspace.ChildAdded:Connect(attach)
