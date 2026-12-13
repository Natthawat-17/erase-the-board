-- FILM MODE (Claude, 2026-12-06): admins only, PC keys, for recording the experience's video clips.
--   F8  cycles  NORMAL -> CLEAN (hides ADMIN, roles, settings, boosts, left buttons, quest, Roblox menus)
--               -> CINEMA (every UI, overhead names and the mouse cursor hidden) -> NORMAL
--   F7  slow orbit camera round your character (press again to stop)
--   Shift+P  Roblox's own free camera (built in for the game's developers; WASD/QE to fly, right mouse to look)
-- Anything another script shows or hides while film mode is on is remembered and restored correctly afterwards.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- admins only (same check as the ADMIN panel)
local okAdmin = false
do
	local remote = RS:WaitForChild("Remotes"):WaitForChild("Admin", 30)
	if remote then
		local ok, allowed = pcall(function()
			return (remote :: RemoteFunction):InvokeServer("check")
		end)
		okAdmin = ok and allowed == true
	end
end
if not okAdmin then
	return
end

-- hint toast (its own ScreenGui, never hidden by film mode)
local hintGui = Instance.new("ScreenGui")
hintGui.Name = "FilmModeHint"
hintGui.ResetOnSpawn = false
hintGui.IgnoreGuiInset = true
hintGui.DisplayOrder = 100
hintGui.Parent = playerGui
local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 0)
hint.Position = UDim2.new(0.5, 0, 0, 70)
hint.Size = UDim2.fromOffset(460, 40)
hint.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
hint.BackgroundTransparency = 1
hint.TextTransparency = 1
hint.TextColor3 = Color3.new(1, 1, 1)
hint.Font = Enum.Font.GothamBold
hint.TextSize = 20
hint.Text = ""
hint.Parent = hintGui
Instance.new("UICorner").Parent = hint
local hintTween: Tween? = nil
local function toast(text: string)
	if hintTween then
		hintTween:Cancel()
	end
	hint.Text = text
	hint.BackgroundTransparency = 0.35
	hint.TextTransparency = 0
	hintTween = TweenService:Create(hint, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.4), {
		BackgroundTransparency = 1,
		TextTransparency = 1,
	})
	hintTween:Play()
end

-- tracked hiding ------------------------------------------------------------------------------------------------------
type Rec = { prop: string, wanted: boolean, conn: RBXScriptConnection }
local hidden: { [Instance]: Rec } = {}
local function hide(inst: Instance?, prop: string)
	if not inst or hidden[inst] then
		return
	end
	local rec = { prop = prop, wanted = (inst :: any)[prop] } :: any
	hidden[inst] = rec
	;(inst :: any)[prop] = false
	rec.conn = inst:GetPropertyChangedSignal(prop):Connect(function()
		if (inst :: any)[prop] then
			rec.wanted = true -- someone showed it while we hide it: remember, keep it hidden
			task.defer(function()
				if hidden[inst] == rec then
					(inst :: any)[prop] = false
				end
			end)
		end
	end)
end
local function restoreAll()
	for inst, rec in hidden do
		rec.conn:Disconnect()
		if inst.Parent then
			(inst :: any)[rec.prop] = rec.wanted
		end
	end
	table.clear(hidden)
end

local function setCore(on: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, on)
	end)
	pcall(function()
		StarterGui:SetCore("TopbarEnabled", on)
	end)
end

-- CLEAN: the clutter only (gameplay HUD stays: money, gems, board %, boss bar, skill, jet fuel)
local function hideClutter()
	for _, name in { "AdminPanel", "RolesPanel", "SettingsButton", "ServerBoostHUD", "RobuxStoreHUD" } do
		local g = playerGui:FindFirstChild(name)
		if g and g:IsA("ScreenGui") then
			hide(g, "Enabled")
		end
	end
	local hud = playerGui:FindFirstChild("GameUI") and playerGui.GameUI:FindFirstChild("HUD")
	if hud then
		hide(hud:FindFirstChild("Left"), "Visible")
		hide(hud:FindFirstChild("Quest"), "Visible")
	end
end

-- CINEMA: every ScreenGui, every overhead name tag (OverheadTags folder in PlayerGui and any BillboardGui on a
-- player's character) and Roblox's own humanoid names, also ones that appear later
local cinemaConns: { RBXScriptConnection } = {}
local names: { [Humanoid]: Enum.HumanoidDisplayDistanceType } = {}
local function hideName(hum: Humanoid)
	if names[hum] == nil then
		names[hum] = hum.DisplayDistanceType
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end
local function cinemaItem(d: Instance)
	if d == hintGui or d:IsDescendantOf(hintGui) then
		return
	end
	local fc = playerGui:FindFirstChild("Freecam")
	if fc and (d == fc or d:IsDescendantOf(fc)) then
		return -- Roblox's free camera keeps its own menu
	end
	if d:IsA("ScreenGui") and d.Parent == playerGui then
		hide(d, "Enabled")
	elseif d:IsA("BillboardGui") then
		hide(d, "Enabled")
	elseif d:IsA("Humanoid") then
		hideName(d)
	end
end
local function watchCharacter(ch: Model)
	for _, d in ch:GetDescendants() do
		if d:IsA("BillboardGui") or d:IsA("Humanoid") then
			cinemaItem(d)
		end
	end
	table.insert(cinemaConns, ch.DescendantAdded:Connect(function(d)
		if d:IsA("BillboardGui") or d:IsA("Humanoid") then
			cinemaItem(d)
		end
	end))
end
local function watchPlayer(p: Player)
	if p.Character then
		watchCharacter(p.Character)
	end
	table.insert(cinemaConns, p.CharacterAdded:Connect(watchCharacter))
end
local function hideEverything()
	for _, d in playerGui:GetDescendants() do
		cinemaItem(d)
	end
	table.insert(cinemaConns, playerGui.DescendantAdded:Connect(cinemaItem))
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	table.insert(cinemaConns, Players.PlayerAdded:Connect(watchPlayer))
	UIS.MouseIconEnabled = false
end
local function endCinema()
	for _, c in cinemaConns do
		c:Disconnect()
	end
	table.clear(cinemaConns)
	for hum, v in names do
		if hum.Parent then
			hum.DisplayDistanceType = v
		end
	end
	table.clear(names)
end

local level = 0
local NAMES = { [0] = "FILM MODE OFF", "FILM MODE: CLEAN  (F8 = next)", "FILM MODE: CINEMA  (F8 = back to normal)" }
local function apply(n: number, quiet: boolean?)
	level = n
	endCinema()
	restoreAll()
	UIS.MouseIconEnabled = true
	if n == 0 then
		setCore(true)
	elseif n == 1 then
		setCore(false)
		hideClutter()
	else
		setCore(false)
		hideEverything()
	end
	if not quiet then
		toast(NAMES[n])
	end
end

-- Shift+P (Roblox's free camera) hides the whole HUD like CINEMA (boss bar, jet fuel, ...) and puts it back after
-- (user, 2026-12-06). While it flies, the FreecamScript keeps its effects (FreecamBlur, FreecamBloom ...) in the camera.
local freecamOn, levelBefore = false, 0
task.spawn(function()
	while true do
		task.wait(0.25)
		local cam = workspace.CurrentCamera
		local on = cam ~= nil and (cam:FindFirstChild("FreecamBlur") ~= nil or cam:FindFirstChild("FreecamBloom") ~= nil)
		if on ~= freecamOn then
			freecamOn = on
			if on then
				levelBefore = level
				apply(2, true)
			else
				apply(levelBefore, true)
			end
		end
	end
end)

-- ORBIT camera ---------------------------------------------------------------------------------------------------------
local orbitConn: RBXScriptConnection? = nil
local function stopOrbit()
	if orbitConn then
		orbitConn:Disconnect()
		orbitConn = nil
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
end
local function startOrbit()
	local cam = workspace.CurrentCamera
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local look = cam.CFrame.LookVector
	local angle = math.atan2(-look.Z, -look.X) -- start behind where the camera already looks
	cam.CameraType = Enum.CameraType.Scriptable
	orbitConn = RunService.RenderStepped:Connect(function(dt)
		local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not r then
			stopOrbit()
			return
		end
		angle += dt * 0.22
		local focus = r.Position + Vector3.new(0, 2, 0)
		local eye = focus + Vector3.new(math.cos(angle) * 18, 5, math.sin(angle) * 18)
		cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(eye, focus), math.min(1, dt * 6))
	end)
end

-- F-keys arrive as "game processed" (something in Roblox binds F7), so only skip them while typing in a text box
UIS.InputBegan:Connect(function(input)
	if UIS:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.F8 then
		apply((level + 1) % 3)
	elseif input.KeyCode == Enum.KeyCode.F7 then
		if orbitConn then
			stopOrbit()
			toast("ORBIT CAMERA OFF")
		else
			startOrbit()
			toast("ORBIT CAMERA ON  (F7 = stop)")
		end
	end
end)
