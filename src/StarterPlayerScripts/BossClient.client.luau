-- DOODLE REX on the client (made by Claude): poses the boss model every frame (Shared/RexRig maths, in sync with the server
-- timeline), sends eraser hits on the glowing weak points / minions, shows the boss bar + warnings, camera shake, the
-- knock-back when the boss hits you, floating damage numbers.
--   Hold your eraser on a GLOWING weak point (or a minion) to hit it. The server checks everything.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local RexRig = require(RS.Shared:WaitForChild("RexRig"))
local InktopusRig = require(RS.Shared:WaitForChild("InktopusRig"))
local RIGS: { [string]: any } = {
	DoodleRex = RexRig,
	Inktopus = InktopusRig,
}
local remotes = RS:WaitForChild("Remotes")
local hitRemote = remotes:WaitForChild("BossHit") :: RemoteEvent
local fx = remotes:WaitForChild("BossFX") :: RemoteEvent
local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne

-- rig -----------------------------------------------------------------------------------------------------------------
local model: Model? = nil
local activeRig: any = RexRig
local parts: { [string]: BasePart } = {}
local hitParts: { [string]: BasePart } = {}
local lastAnim = ""
local prevPose: any = nil
local curPose: any = nil
local blendStart = 0
local smoothRoot: CFrame? = nil

local function attach(m: Instance)
	local rig = RIGS[m.Name]
	if not rig or not m:IsA("Model") then
		return
	end
	local root = m:WaitForChild("RootPart", 10)
	if not root then
		return
	end
	local newParts: { [string]: BasePart } = {}
	local newHitParts: { [string]: BasePart } = {}
	for _, j in rig.Joints do
		local p = m:WaitForChild(j.name, 10)
		if p and p:IsA("BasePart") then
			newParts[j.name] = p
		end
	end
	for _, w in rig.WeakPoints do
		local hp = m:WaitForChild("Hit_" .. w, 10)
		if hp and hp:IsA("BasePart") then
			newHitParts[w] = hp
		end
	end
	parts, hitParts = newParts, newHitParts
	activeRig = rig
	lastAnim, prevPose, curPose, smoothRoot = "", nil, nil, nil
	model = m
end
for _, c in workspace:GetChildren() do
	task.spawn(attach, c)
end
workspace.ChildAdded:Connect(function(c)
	task.spawn(attach, c)
end)
workspace.ChildRemoved:Connect(function(c)
	if c == model then
		model = nil
	end
end)

RunService.RenderStepped:Connect(function(dt)
	local m = model
	if not m or not m.Parent then
		return
	end
	local rootPart = m.PrimaryPart
	if not rootPart then
		return
	end
	local anim = m:GetAttribute("Anim") or "Idle"
	local t0 = m:GetAttribute("AnimT0") or workspace:GetServerTimeNow()
	local speed = m:GetAttribute("AnimSpeed") or 1
	local scale = m:GetAttribute("S") or 1
	if anim ~= lastAnim then
		prevPose = curPose
		lastAnim = anim
		blendStart = os.clock()
	end
	local rig = activeRig
	local pose = rig.pose(anim, (workspace:GetServerTimeNow() - t0) * speed)
	local k = math.clamp((os.clock() - blendStart) / 0.2, 0, 1)
	if prevPose and k < 1 then
		pose = rig.blend(prevPose, pose, k)
	end
	curPose = pose
	smoothRoot = if smoothRoot then smoothRoot:Lerp(rootPart.CFrame, 1 - math.exp(-dt * 14)) else rootPart.CFrame
	local cfs = rig.solve(pose, smoothRoot, scale)
	for name, part in parts do
		local cf = cfs[name]
		if cf and part.Parent then
			part.CFrame = cf
		end
	end
	for name, part in hitParts do
		local cf = cfs[name]
		if cf and part.Parent then
			part.CFrame = cf
		end
	end
end)

-- eraser hits -----------------------------------------------------------------------------------------------------------
local held: InputObject? = nil
UIS.InputBegan:Connect(function(io, processed)
	if processed or held then
		return
	end
	if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
		held = io
	end
end)
UIS.InputEnded:Connect(function(io)
	if held and (io == held or (io.UserInputType == Enum.UserInputType.MouseButton1 and held.UserInputType == io.UserInputType)) then
		held = nil
	end
end)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local sendClock = 0
RunService.Heartbeat:Connect(function(dt)
	sendClock += dt
	if not held or sendClock < 0.12 or not RS:GetAttribute("BossActive") then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera or not C.heldTool(player.Character) then
		return
	end
	local tagged = CollectionService:GetTagged("RexHit")
	if #tagged == 0 then
		return
	end
	params.FilterDescendantsInstances = tagged
	local pos = if held.UserInputType == Enum.UserInputType.Touch then held.Position else UIS:GetMouseLocation()
	local ray = camera:ViewportPointToRay(pos.X, pos.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
	if hit then
		sendClock = 0
		hitRemote:FireServer(hit.Instance)
	end
end)

-- HUD -----------------------------------------------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "BossHud"
gui.ResetOnSpawn = false
gui.DisplayOrder = 12
gui.IgnoreGuiInset = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function label(parent: Instance, text: string, pos: UDim2, size: UDim2, color: Color3, maxSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.Text = text
	l.TextColor3 = color
	l.TextScaled = true
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = maxSize
	c.Parent = l
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Color = Color3.fromRGB(20, 25, 35)
	s.Parent = l
	l.Parent = parent
	return l
end

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.fromScale(0.5, 0.015)
panel.Size = UDim2.fromScale(0.44, 0.1)
panel.BackgroundTransparency = 1
panel.Parent = gui
local ratio = Instance.new("UIAspectRatioConstraint")
ratio.AspectRatio = 6.2
ratio.Parent = panel
local nameL = label(panel, "DOODLE REX", UDim2.fromScale(0.02, 0), UDim2.fromScale(0.5, 0.42), Color3.fromRGB(255, 235, 110), 40)
nameL.TextXAlignment = Enum.TextXAlignment.Left
local phaseL = label(panel, "PHASE 1", UDim2.fromScale(0.62, 0.04), UDim2.fromScale(0.36, 0.34), Color3.fromRGB(255, 160, 60), 30)
phaseL.TextXAlignment = Enum.TextXAlignment.Right
local back = Instance.new("Frame")
back.Position = UDim2.fromScale(0, 0.48)
back.Size = UDim2.fromScale(1, 0.34)
back.BackgroundColor3 = Color3.fromRGB(28, 22, 40)
back.BorderSizePixel = 0
back.Parent = panel
local bc = Instance.new("UICorner")
bc.CornerRadius = UDim.new(0.5, 0)
bc.Parent = back
local bs = Instance.new("UIStroke")
bs.Thickness = 3
bs.Color = Color3.fromRGB(20, 25, 35)
bs.Parent = back
local bar = Instance.new("Frame")
bar.Size = UDim2.fromScale(1, 1)
bar.BackgroundColor3 = Color3.fromRGB(235, 70, 90)
bar.BorderSizePixel = 0
bar.Parent = back
local barCorner = bc:Clone()
barCorner.Parent = bar
local barGrad = Instance.new("UIGradient")
barGrad.Color = ColorSequence.new(Color3.fromRGB(255, 110, 120), Color3.fromRGB(190, 40, 80))
barGrad.Rotation = 90
barGrad.Parent = bar
for _, at in { 0.3, 0.7 } do
	local n = Instance.new("Frame")
	n.AnchorPoint = Vector2.new(0.5, 0)
	n.Position = UDim2.fromScale(at, 0)
	n.Size = UDim2.new(0, 3, 1, 0)
	n.BackgroundColor3 = Color3.new(1, 1, 1)
	n.BackgroundTransparency = 0.3
	n.BorderSizePixel = 0
	n.ZIndex = 3
	n.Parent = back
end
local weakL = label(panel, "", UDim2.fromScale(0.1, 0.84), UDim2.fromScale(0.8, 0.2), Color3.fromRGB(255, 225, 70), 24)
local warnL = label(gui, "", UDim2.fromScale(0.2, 0.2), UDim2.fromScale(0.6, 0.09), Color3.fromRGB(255, 120, 70), 54)
warnL.AnchorPoint = Vector2.new(0, 0)

local shownHp = 1
RunService.RenderStepped:Connect(function(dt)
	local active = RS:GetAttribute("BossActive") == true
	gui.Enabled = active
	if not active then
		shownHp = 1
		return
	end
	local hp, max = RS:GetAttribute("BossHp") or 1, math.max(1, RS:GetAttribute("BossMax") or 1)
	shownHp += (hp / max - shownHp) * math.min(1, dt * 8)
	bar.Size = UDim2.fromScale(math.clamp(shownHp, 0, 1), 1)
	local bName = RS:GetAttribute("BossName") or "DOODLE REX"
	nameL.Text = bName
	if bName == "INKTOPUS" then
		bar.BackgroundColor3 = Color3.new(1, 1, 1)
		barGrad.Color = ColorSequence.new(Color3.fromRGB(185, 85, 255), Color3.fromRGB(60, 210, 255))
		nameL.TextColor3 = Color3.fromRGB(115, 245, 255)
	else
		bar.BackgroundColor3 = Color3.fromRGB(235, 70, 90)
		barGrad.Color = ColorSequence.new(Color3.fromRGB(255, 110, 120), Color3.fromRGB(190, 40, 80))
		nameL.TextColor3 = Color3.fromRGB(255, 235, 110)
	end
	phaseL.Text = "PHASE " .. (RS:GetAttribute("BossPhase") or 1) .. "/3" .. (if RS:GetAttribute("BossInvuln") then "  (PROTECTED)" else "")
	local weak = RS:GetAttribute("BossExposed") or ""
	weakL.Text = if weak ~= "" then "WEAK POINT OPEN: " .. weak .. "  -  hold your eraser on the glow!" else ""
	local until_ = RS:GetAttribute("BossWarnUntil") or 0
	local text = RS:GetAttribute("BossWarn") or ""
	if text ~= "" and workspace:GetServerTimeNow() < until_ then
		warnL.Text = text
		warnL.TextTransparency = 0
		warnL.Visible = true
		warnL.Rotation = math.sin(os.clock() * 12) * 1.5
	else
		warnL.Visible = false
	end
end)

-- effects from the server ---------------------------------------------------------------------------------------------------
local shakeUntil, shakeMag = 0, 0
RunService.RenderStepped:Connect(function()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if os.clock() < shakeUntil and C.setting(player, "Shake") ~= false then -- Settings: Camera Shake
		local m = shakeMag * math.clamp((shakeUntil - os.clock()) / 0.6, 0.15, 1)
		hum.CameraOffset = Vector3.new((math.random() - 0.5) * m, (math.random() - 0.5) * m, 0)
	elseif hum.CameraOffset.Magnitude > 0 and shakeMag > 0 then
		hum.CameraOffset = Vector3.zero
		shakeMag = 0
	end
end)

local splat = Instance.new("ScreenGui")
splat.Name = "BossSplat"
splat.ResetOnSpawn = false
splat.DisplayOrder = 30
splat.IgnoreGuiInset = true
splat.Parent = player:WaitForChild("PlayerGui")
local function inkSplat()
	for _ = 1, 7 do
		local f = Instance.new("Frame")
		local s = math.random(90, 260)
		f.Size = UDim2.fromOffset(s, s)
		f.Position = UDim2.fromScale(math.random() * 0.9, math.random() * 0.8)
		f.BackgroundColor3 = if math.random() < 0.5 then Color3.fromRGB(110, 50, 190) else Color3.fromRGB(30, 20, 60)
		f.BackgroundTransparency = 0.15
		f.BorderSizePixel = 0
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		f.Parent = splat
		TweenService:Create(f, TweenInfo.new(1.4 + math.random() * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
		Debris:AddItem(f, 2.2)
	end
end

local slowUntil = 0
fx.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any)
	if kind == "shake" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local dist = if root and typeof(c) == "Vector3" then (root.Position - c).Magnitude else 0
		local mag = (a :: number) * math.clamp(1.2 - dist / 220, 0.25, 1)
		shakeMag = math.max(shakeMag, mag)
		shakeUntil = math.max(shakeUntil, os.clock() + (b :: number))
	elseif kind == "hit" then
		local ch = player.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			local dir, force, stun = a :: Vector3, b :: number, c :: number
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
			root.AssemblyLinearVelocity = dir * force + Vector3.new(0, force * 0.5, 0)
			shakeMag = math.max(shakeMag, 1.2)
			shakeUntil = math.max(shakeUntil, os.clock() + 0.5)
			inkSplat()
			local old = hum.WalkSpeed
			if slowUntil < os.clock() then
				slowUntil = os.clock() + stun
				hum.WalkSpeed = old * 0.45
				task.delay(stun, function()
					if hum.Parent then
						hum.WalkSpeed = old
					end
					slowUntil = 0
				end)
			end
		end
	elseif kind == "dmg" then
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.one
		p.Position = (a :: Vector3) + Vector3.new(math.random() * 3 - 1.5, 1, math.random() * 3 - 1.5)
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(90, 40)
		bb.AlwaysOnTop = true
		bb.Adornee = p
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Text = "-" .. tostring(b)
		l.Font = FONT
		l.TextScaled = true
		l.TextColor3 = Color3.fromRGB(255, 235, 90)
		local st = Instance.new("UIStroke")
		st.Thickness = 2
		st.Parent = l
		l.Parent = bb
		bb.Parent = p
		p.Parent = workspace
		TweenService:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = p.Position + Vector3.new(0, 5, 0) }):Play()
		TweenService:Create(l, TweenInfo.new(0.7), { TextTransparency = 1 }):Play()
		TweenService:Create(st, TweenInfo.new(0.7), { Transparency = 1 }):Play()
		Debris:AddItem(p, 0.8)
	end
end)
