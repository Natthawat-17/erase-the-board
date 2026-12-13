-- Jetpack flight (needs the "Jetpack" upgrade).
--   PC:     Jump, then HOLD Space in the air  -> fly up at Thrust speed, burning 1 fuel per second
--           Release Space while flying        -> hover: sink slowly, burning a little fuel
--           Hold Left Shift (or gamepad B)    -> cut the engine and drop fast
--   Mobile: Tap & HOLD Jump button in the air -> fly up reliably (hooks TouchGui.JumpButton directly + Humanoid.Jump!)
--           Hold the on-screen DROP button    -> cut the engine and drop fast
--   Stand on the ground                       -> tank refills by itself
-- Fuel = seconds of full thrust (Fuel Tank upgrade). Numbers are in Shared.Config (Jet*).
-- The fuel bar and mobile DROP button live in PlayerGui.JetFuel.

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local jetRemote = remotes:WaitForChild("Jet")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function stat(id: string): number
	return C.UpgradeById[id].value(player:GetAttribute(id) or 0)
end

local function isTouchOnly(): boolean
	return UIS.TouchEnabled and not UIS.MouseEnabled
end

-- Fuel bar + Mobile Drop Button ---------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "JetFuel"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 10
gui.Enabled = false

local frame = Instance.new("Frame")
frame.Name = "FuelFrame"
frame.AnchorPoint = Vector2.new(0.5, 1)
frame.Position = UDim2.fromScale(0.5, 0.86)
frame.Size = UDim2.fromScale(0.2, 0.026)
frame.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
frame.BackgroundTransparency = 0.25
local fc = Instance.new("UICorner")
fc.CornerRadius = UDim.new(0.5, 0)
fc.Parent = frame
local fs = Instance.new("UIStroke")
fs.Thickness = 2.5
fs.Color = Color3.new(0, 0, 0)
fs.Parent = frame

local bar = Instance.new("Frame")
bar.Name = "Bar"
bar.Size = UDim2.fromScale(1, 1)
bar.BackgroundColor3 = Color3.fromRGB(40, 220, 200)
bar.BorderSizePixel = 0
local bc = Instance.new("UICorner")
bc.CornerRadius = UDim.new(0.5, 0)
bc.Parent = bar
bar.Parent = frame

local text = Instance.new("TextLabel")
text.Name = "Label"
text.BackgroundTransparency = 1
text.AnchorPoint = Vector2.new(0.5, 1)
text.Position = UDim2.fromScale(0.5, -0.15)
text.Size = UDim2.fromScale(1, 1.1)
text.Text = "JETPACK FUEL"
text.TextScaled = true
text.TextColor3 = Color3.new(1, 1, 1)
text.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local ts = Instance.new("UIStroke")
ts.Thickness = 2
ts.Parent = text
text.Parent = frame
frame.Parent = gui

-- Mobile Fast-Drop Button (shown cleanly to the left of Roblox's Touch JumpButton)
local dropBtn = Instance.new("TextButton")
dropBtn.Name = "MobileDropButton"
dropBtn.AnchorPoint = Vector2.new(1, 1)
dropBtn.Position = UDim2.new(1, -138, 1, -24)
dropBtn.Size = UDim2.fromOffset(60, 60)
dropBtn.BackgroundColor3 = Color3.fromRGB(235, 84, 62)
dropBtn.BackgroundTransparency = 0.12
dropBtn.AutoButtonColor = false
dropBtn.Text = ""
dropBtn.Visible = false
dropBtn.Parent = gui
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = dropBtn
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(20, 26, 36)
	st.Thickness = 3
	st.Parent = dropBtn
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.fromRGB(255, 128, 72), Color3.fromRGB(214, 52, 52))
	g.Rotation = 90
	g.Parent = dropBtn
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(0.88, 0.88)
	lbl.Position = UDim2.fromScale(0.06, 0.06)
	lbl.Text = "⬇\nDROP"
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	local ls = Instance.new("UIStroke")
	ls.Color = Color3.fromRGB(20, 26, 36)
	ls.Thickness = 2
	ls.Parent = lbl
	lbl.Parent = dropBtn
end

gui.Parent = playerGui

-- Responsive positioning (keeps JetFuel above Hotbar on short phone screens, places DROP beside JumpButton)
local function updateLayout()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local compact = isTouchOnly() or vp.Y < 540 or vp.X < 900
	if compact then
		frame.Position = UDim2.new(0.5, 0, 1, -78)
		frame.Size = UDim2.fromOffset(math.clamp(math.floor(vp.X * 0.22), 130, 185), 14)
	else
		frame.Position = UDim2.fromScale(0.5, 0.86)
		frame.Size = UDim2.fromScale(0.2, 0.026)
	end

	-- Position MobileDropButton cleanly left of Roblox's actual Touch JumpButton when present
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local tcf = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local jb = tcf and tcf:FindFirstChild("JumpButton") :: GuiObject?
	if jb and jb.AbsoluteSize.X > 10 then
		local sz = math.clamp(math.floor(jb.AbsoluteSize.X * 0.72), 50, 66)
		local rightDist = math.max(110, math.floor(vp.X - jb.AbsolutePosition.X + 12))
		local bottomDist = math.max(16, math.floor(vp.Y - (jb.AbsolutePosition.Y + jb.AbsoluteSize.Y) + (jb.AbsoluteSize.Y - sz) * 0.5))
		dropBtn.Size = UDim2.fromOffset(sz, sz)
		dropBtn.Position = UDim2.new(1, -rightDist, 1, -bottomDist)
	else
		dropBtn.Size = UDim2.fromOffset(56, 56)
		dropBtn.Position = UDim2.new(1, -132, 1, -26)
	end
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
		updateLayout()
	end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
end
updateLayout()

-- Input (PC + Gamepad + Rock-solid Mobile Touch JumpButton Hold) ------------------
local lastJumpRequest = 0
local touchJumpHeld = false
local touchJumpInput: InputObject? = nil
local touchDropHeld = false
local touchDropInput: InputObject? = nil
local hookedJumpBtn: GuiObject? = nil

UIS.JumpRequest:Connect(function()
	lastJumpRequest = os.clock()
end)

local function hookTouchJumpButton()
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local tcf = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local jb = tcf and tcf:FindFirstChild("JumpButton")
	if not jb or not jb:IsA("GuiObject") or jb == hookedJumpBtn then
		return
	end
	hookedJumpBtn = jb
	jb.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			touchJumpHeld = true
			touchJumpInput = input
			lastJumpRequest = os.clock()
		end
	end)
	jb.InputEnded:Connect(function(input)
		if input == touchJumpInput or input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			touchJumpHeld = false
			touchJumpInput = nil
		end
	end)
	jb:GetPropertyChangedSignal("AbsolutePosition"):Connect(updateLayout)
	jb:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateLayout)
	updateLayout()
end

playerGui.DescendantAdded:Connect(function(d)
	if d.Name == "JumpButton" then
		task.defer(hookTouchJumpButton)
	end
end)
task.defer(hookTouchJumpButton)

dropBtn.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		touchDropHeld = true
		touchDropInput = input
		dropBtn.BackgroundTransparency = 0
	end
end)
dropBtn.InputEnded:Connect(function(input)
	if input == touchDropInput or input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		touchDropHeld = false
		touchDropInput = nil
		dropBtn.BackgroundTransparency = 0.12
	end
end)
UIS.InputEnded:Connect(function(input)
	if touchJumpInput and input == touchJumpInput then
		touchJumpHeld = false
		touchJumpInput = nil
	end
	if touchDropInput and input == touchDropInput then
		touchDropHeld = false
		touchDropInput = nil
		dropBtn.BackgroundTransparency = 0.12
	end
end)

local function jumpHeld(humanoid: Humanoid?): boolean
	if UIS:GetFocusedTextBox() then
		return false
	end
	if player:GetAttribute("JetHold") then -- test hook: lets a script hold the jump button
		return true
	end
	if touchJumpHeld then
		return true
	end
	if hookedJumpBtn and hookedJumpBtn.GuiState == Enum.GuiState.Press then
		return true
	end
	if UIS.TouchEnabled and humanoid and humanoid.Jump then
		return true
	end
	return os.clock() - lastJumpRequest < 0.12
		or UIS:IsKeyDown(Enum.KeyCode.Space)
		or UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
end

local function dropHeld(): boolean
	return touchDropHeld
		or UIS:IsKeyDown(Enum.KeyCode.LeftShift)
		or UIS:IsKeyDown(Enum.KeyCode.RightShift)
		or UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonB)
end

-- Flight --------------------------------------------------------------------------
local fuel = stat("FuelTank")
local flying = false -- engine has been used during this airtime
local engineOn = false -- what the server was last told
local airTime = 0
local force: LinearVelocity? = nil

local function getForce(root: BasePart): LinearVelocity
	if force and force.Parent == root then
		return force
	end
	local att = root:FindFirstChild("RootAttachment") :: Attachment?
	if not att then
		att = Instance.new("Attachment")
		att.Name = "RootAttachment"
		att.Parent = root
	end
	local lv = Instance.new("LinearVelocity")
	lv.Name = "JetForce"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	lv.LineDirection = Vector3.yAxis
	lv.MaxForce = 100000
	lv.Enabled = false
	lv.Parent = root
	force = lv
	return lv
end

local function setEngine(on: boolean)
	if on ~= engineOn then
		engineOn = on
		jetRemote:FireServer(on)
	end
end

RunService.Heartbeat:Connect(function(dt)
	local owned = (player:GetAttribute("Jetpack") or 0) >= 1
	local inCutscene = workspace:FindFirstChild("CutsceneLocal") ~= nil
	gui.Enabled = owned and not inCutscene
	dropBtn.Visible = owned and not inCutscene and UIS.TouchEnabled
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not owned or inCutscene or not humanoid or not root or humanoid.Health <= 0 then
		if force then
			force.Enabled = false
		end
		setEngine(false)
		return
	end
	local maxFuel = stat("FuelTank")
	local lv = getForce(root)
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air

	if grounded then
		airTime = 0
		flying = false
		lv.Enabled = false
		setEngine(false)
		fuel = math.min(maxFuel, fuel + maxFuel * C.JetRefill * dt)
	else
		airTime += dt
		local dropping = dropHeld()
		if dropping and flying then
			if not player:GetAttribute("JetDropped") then
				player:SetAttribute("JetDropped", true)
			end
		end
		if dropping or fuel <= 0 then
			flying = false
			lv.Enabled = false
			setEngine(false)
		elseif jumpHeld(humanoid) and airTime > 0.14 then -- thrust
			flying = true
			fuel = math.max(0, fuel - dt * C.classMul(player, "JetDrain"))
			lv.LineVelocity = stat("Thrust")
			lv.Enabled = true
			setEngine(true)
		elseif flying then -- hover
			fuel = math.max(0, fuel - C.JetHoverDrain * C.classMul(player, "JetDrain") * dt)
			-- phones/tablets: while a finger erases the board, hold the height (no slow fall) so one finger is enough
			lv.LineVelocity = if player:GetAttribute("TouchErasing") then 0 else -C.JetHoverFall
			lv.Enabled = true
			setEngine(true)
		else
			lv.Enabled = false
			setEngine(false)
		end
	end

	local frac = math.clamp(fuel / maxFuel, 0, 1)
	-- only show the bar while it matters (flying or refilling): a full tank on the ground just covered the middle
	-- of the screen on phones and sat on top of the Upgrades window
	frame.Visible = not grounded or frac < 0.999
	bar.Size = UDim2.fromScale(frac, 1)
	bar.BackgroundColor3 = if frac < 0.25 then Color3.fromRGB(255, 80, 70) else Color3.fromRGB(40, 220, 200)
end)

player:GetAttributeChangedSignal("Jetpack"):Connect(function()
	if (player:GetAttribute("Jetpack") or 0) >= 1 then
		fuel = stat("FuelTank")
		if isTouchOnly() then
			remotes.LocalNotify:Fire("Jetpack ready! HOLD Jump to fly, HOLD DROP to descend fast", "quest")
		else
			remotes.LocalNotify:Fire("Jetpack ready! HOLD Space to fly, HOLD Shift to drop fast", "quest")
		end
	end
end)
