-- Class skill button (bottom right) + Q key. Shows the class name, the skill, and its cooldown.
-- Black Hole Erase needs a target: it is sent the board point under the mouse (or the screen centre on touch).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local C = require(RS.Shared.Config)

local player = Players.LocalPlayer
local remotes = RS:WaitForChild("Remotes")
local skillRemote = remotes:WaitForChild("ClassSkill") :: RemoteEvent
local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")

local gui = Instance.new("ScreenGui")
gui.Name = "ClassSkill"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local button = Instance.new("TextButton")
button.Name = "SkillButton"
button.AnchorPoint = Vector2.new(1, 1)
button.Position = UDim2.new(1, -24, 1, -120)
button.Size = UDim2.fromOffset(112, 112)
button.AutoButtonColor = false
button.Text = ""
button.BackgroundColor3 = Color3.fromRGB(24, 38, 48)
button.Parent = gui
Instance.new("UICorner", button).CornerRadius = UDim.new(0, 18)
local stroke = Instance.new("UIStroke")
stroke.Thickness = 4
stroke.Parent = button

local function label(name: string, size: UDim2, pos: UDim2, text: string, color: Color3, z: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Text = text
	l.TextScaled = true
	l.FontFace = FONT
	l.TextColor3 = color
	l.ZIndex = z
	l.Parent = button
	return l
end
local cls = label("Class", UDim2.new(1, -10, 0.2, 0), UDim2.fromScale(0.05, 0.04), "", Color3.new(1, 1, 1), 3)
local skillName = label("Skill", UDim2.new(1, -10, 0.32, 0), UDim2.fromScale(0.05, 0.3), "", Color3.new(1, 1, 1), 3)
local keyLabel = label("Key", UDim2.new(1, -10, 0.2, 0), UDim2.fromScale(0.05, 0.76), "[Q]", Color3.fromRGB(190, 235, 235), 3)
local cover = Instance.new("Frame") -- dark cooldown fill that shrinks upward
cover.Name = "Cooldown"
cover.AnchorPoint = Vector2.new(0, 1)
cover.Position = UDim2.fromScale(0, 1)
cover.Size = UDim2.fromScale(1, 0)
cover.BackgroundColor3 = Color3.new(0, 0, 0)
cover.BackgroundTransparency = 0.45
cover.BorderSizePixel = 0
cover.ZIndex = 2
cover.Parent = button
Instance.new("UICorner", cover).CornerRadius = UDim.new(0, 18)
local timeLabel = label("Time", UDim2.fromScale(0.8, 0.4), UDim2.fromScale(0.1, 0.3), "", Color3.new(1, 1, 1), 4)

-- Responsive sizing/placement so SkillButton sits cleanly ABOVE the Mobile JumpButton
local function updateSkillLayout()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local compact = (UIS.TouchEnabled and not UIS.MouseEnabled) or vp.Y < 540 or vp.X < 900
	if compact then
		button.Size = UDim2.fromOffset(66, 66)
		button.Position = UDim2.new(1, -18, 1, -158)
		keyLabel.Text = "TAP"
	else
		button.Size = UDim2.fromOffset(112, 112)
		button.Position = UDim2.new(1, -24, 1, -120)
		keyLabel.Text = "[Q]"
	end
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateSkillLayout)
		updateSkillLayout()
	end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateSkillLayout)
end
updateSkillLayout()

local function aimPoint(): Vector2?
	local zone = C.Zones[1]
	local board = C.getBoard(1)
	local camera = workspace.CurrentCamera
	if not board or not camera then
		return nil
	end
	local pos = if UIS.TouchEnabled and not UIS.MouseEnabled then camera.ViewportSize / 2 else UIS:GetMouseLocation()
	local ray = camera:ViewportPointToRay(pos.X, pos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { board }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if not hit then
		return nil
	end
	local px = C.toPixel(zone, board, hit.Position)
	return Vector2.new(math.clamp(px.X / zone.width, 0, 1), math.clamp(px.Y / zone.height, 0, 1))
end

local function use()
	if C.classOf(player).id == "" then
		return
	end
	local skill = C.classOf(player).skill
	if workspace:GetServerTimeNow() < (player:GetAttribute("SkillReady") or 0) then
		return
	end
	if skill.blackHoleStuds then
		local uv = aimPoint()
		if not uv then
			remotes.LocalNotify:Fire("Aim at the board, then press Q", "warn")
			return
		end
		skillRemote:FireServer(uv)
	else
		skillRemote:FireServer()
	end
end

button.Activated:Connect(use)
UIS.InputBegan:Connect(function(io, processed)
	if not processed and io.KeyCode == Enum.KeyCode.Q then
		use()
	end
end)

local accum = 0
RunService.Heartbeat:Connect(function(dt)
	accum += dt
	if accum < 0.1 then
		return
	end
	accum = 0
	local c = C.classOf(player)
	button.Visible = c.id ~= ""
	if c.id == "" then
		return
	end
	local skill = c.skill
	local col = C.Rarities[c.rarity]
	stroke.Color = col
	cls.Text = c.name
	cls.TextColor3 = col
	skillName.Text = skill.name
	local now = workspace:GetServerTimeNow()
	local ready = (player:GetAttribute("SkillReady") or 0) - now
	local active = (player:GetAttribute("SkillEnds") or 0) - now
	if active > 0 then
		cover.Size = UDim2.fromScale(1, 0)
		timeLabel.Text = string.format("%.0fs", active)
		timeLabel.TextColor3 = Color3.fromRGB(120, 255, 160)
		button.BackgroundColor3 = Color3.fromRGB(20, 80, 60)
	elseif ready > 0 then
		cover.Size = UDim2.fromScale(1, math.clamp(ready / skill.cooldown, 0, 1))
		timeLabel.Text = string.format("%.0f", ready)
		timeLabel.TextColor3 = Color3.new(1, 1, 1)
		button.BackgroundColor3 = Color3.fromRGB(24, 38, 48)
	else
		cover.Size = UDim2.fromScale(1, 0)
		timeLabel.Text = ""
		button.BackgroundColor3 = Color3.fromRGB(24, 38, 48)
	end
end)
