-- SETTINGS window (★ made by Claude, 2026-11-26), lobby and every world. See Config: C.SettingsList, SettingsServer.
-- Gear button top-left (right of Roblox's own buttons) opens a copy of the UI kit's Settings window
-- (GameUI.Main.Settings: slider rows = its "Music Volume" template, ON/OFF rows = its toggle template).
-- Each change goes to the server (Remotes.SetSetting) which saves it; the values live in player attributes Set_<id>,
-- and this script applies them on this screen:
--   Music / SFX     : SoundGroups "Music" and "SFX" (every Sounds.IDS sound is put in one: names starting "Music" = music)
--   Camera Shake    : read by BossClient / ClassFXClient (C.setting(player, "Shake"))
--   Effects         : particle emitters stop emitting (their Rate goes to 0 locally, back when switched on)
--   Low Graphics    : no shadows, no bloom / sun rays / depth of field, no grass decoration

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(RS.Shared:WaitForChild("Sounds"))
local remote = RS:WaitForChild("Remotes"):WaitForChild("SetSetting") :: RemoteEvent
local player = Players.LocalPlayer

local function value(id: string): any
	return C.setting(player, id)
end

-- APPLY ---------------------------------------------------------------------------------------------------------------
-- sound groups
local function group(name: string): SoundGroup
	local g = SoundService:FindFirstChild(name)
	if not g or not g:IsA("SoundGroup") then
		g = Instance.new("SoundGroup")
		g.Name = name
		g.Parent = SoundService
	end
	return g :: SoundGroup
end
local musicGroup, sfxGroup = group("Music"), group("SFX")
local function sortSound(s: Instance)
	if s:IsA("Sound") and Sounds.IDS[s.Name] and not s.SoundGroup then
		s.SoundGroup = if s.Name:sub(1, 5) == "Music" then musicGroup else sfxGroup
	end
end
for _, root in { SoundService, workspace } do
	for _, d in root:GetDescendants() do
		sortSound(d)
	end
	root.DescendantAdded:Connect(sortSound)
end
local function applyVolume()
	musicGroup.Volume = (value("Music") or 100) / 100
	sfxGroup.Volume = (value("SFX") or 100) / 100
end

-- effects: particle emitters keep their own Rate in attribute BaseRate while switched off
local function setEmitter(e: Instance, on: boolean)
	if not e:IsA("ParticleEmitter") then
		return
	end
	if on then
		local r = e:GetAttribute("BaseRate")
		if r then
			e.Rate = r
			e:SetAttribute("BaseRate", nil)
		end
	elseif e:GetAttribute("BaseRate") == nil then
		e:SetAttribute("BaseRate", e.Rate)
		e.Rate = 0
	end
end
local function applyEffects()
	local on = value("Effects") ~= false
	for _, d in workspace:GetDescendants() do
		setEmitter(d, on)
	end
end
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("ParticleEmitter") and value("Effects") == false then
		task.defer(setEmitter, d, false)
	end
end)

-- low graphics: remember what the place had so switching back restores it
local lightingDefault = { shadows = Lighting.GlobalShadows, decoration = workspace.Terrain.Decoration }
local function applyGraphics()
	local low = value("LowGfx") == true
	Lighting.GlobalShadows = if low then false else lightingDefault.shadows
	pcall(function()
		workspace.Terrain.Decoration = if low then false else lightingDefault.decoration
	end)
	for _, e in Lighting:GetChildren() do
		if e:IsA("BloomEffect") or e:IsA("SunRaysEffect") or e:IsA("DepthOfFieldEffect") then
			if low then
				if e:GetAttribute("WasEnabled") == nil then
					e:SetAttribute("WasEnabled", e.Enabled)
				end
				e.Enabled = false
			elseif e:GetAttribute("WasEnabled") ~= nil then
				e.Enabled = e:GetAttribute("WasEnabled")
				e:SetAttribute("WasEnabled", nil)
			end
		end
	end
end

local APPLY = { Music = applyVolume, SFX = applyVolume, Effects = applyEffects, LowGfx = applyGraphics }
for id, fn in APPLY do
	player:GetAttributeChangedSignal("Set_" .. id):Connect(fn)
end
applyVolume()
applyEffects()
applyGraphics()

-- WINDOW (copy of the UI kit's Settings window) -------------------------------------------------------------------------
local kitGui = player:WaitForChild("PlayerGui"):WaitForChild("GameUI")
local kit = kitGui:WaitForChild("Main"):WaitForChild("Settings")
local gui = Instance.new("ScreenGui")
gui.Name = "SettingsUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 30
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- same layering as the kit's GameUI
gui.Enabled = false
gui.Parent = player.PlayerGui
local panel = kit:Clone()
panel.Visible = true
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Size = UDim2.fromScale(0.42, 0.62)
local ar = panel:FindFirstChildOfClass("UIAspectRatioConstraint")
if ar then
	ar.AspectRatio = 1.15
end
panel.Parent = gui
local scrolling = panel:WaitForChild("Main"):WaitForChild("Scrolling") :: ScrollingFrame
local grid = scrolling:FindFirstChildOfClass("UIGridLayout")
if grid then
	grid.CellSize = UDim2.new(0.975, 0, 0, 0) -- height set in resize()
	grid.SortOrder = Enum.SortOrder.LayoutOrder
end
local scrollPad = scrolling:FindFirstChildOfClass("UIPadding")
if scrollPad then
	scrollPad.PaddingTop = UDim.new(0, 8)
	scrollPad.PaddingBottom = UDim.new(0, 14)
end
scrolling.AutomaticCanvasSize = Enum.AutomaticSize.None
scrolling.CanvasSize = UDim2.new()

local toggleTemplate, sliderTemplate
for _, t in scrolling:GetChildren() do
	if t.Name == "Template" then
		if t:FindFirstChild("BarFrame") then
			sliderTemplate = sliderTemplate or t
		elseif t:FindFirstChild("Button") then
			toggleTemplate = toggleTemplate or t
		end
	end
end
local ON_GRAD, OFF_GRAD
for _, t in scrolling:GetChildren() do
	local b = t:FindFirstChild("Button")
	local g = b and b:FindFirstChild("Container") and b.Container:FindFirstChildOfClass("UIGradient")
	local txt = b and b:FindFirstChild("Container") and b.Container:FindFirstChild("Text")
	if g and txt then
		if txt.Text == "On" then
			ON_GRAD = g.Color
		elseif txt.Text == "Off" then
			OFF_GRAD = g.Color
		end
	end
end
ON_GRAD = ON_GRAD or ColorSequence.new(Color3.fromRGB(255, 255, 0), Color3.fromRGB(21, 255, 0))
OFF_GRAD = OFF_GRAD or ColorSequence.new(Color3.fromRGB(255, 0, 140), Color3.fromRGB(255, 0, 4))
toggleTemplate.Parent = nil
sliderTemplate.Parent = nil
for _, t in scrolling:GetChildren() do
	if t.Name == "Template" then
		t:Destroy()
	end
end

local function setText(label: Instance?, s: string)
	if label and label:IsA("TextLabel") then
		label.Text = s
		local inner = label:FindFirstChild("InnerText")
		if inner and inner:IsA("TextLabel") then
			inner.Text = s
		end
	end
end

local refreshers: { () -> () } = {}
for order, st in C.SettingsList do
	if st.kind == "toggle" then
		local row = toggleTemplate:Clone()
		row.Name = st.id
		row.LayoutOrder = order
		setText(row:FindFirstChild("Text"), st.name)
		local b = row:FindFirstChild("Button") :: TextButton
		local cont = b:FindFirstChild("Container")
		local g = cont and cont:FindFirstChildOfClass("UIGradient")
		local function refresh()
			local on = value(st.id) == true
			setText(cont and cont:FindFirstChild("Text"), if on then "On" else "Off")
			if g then
				g.Color = if on then ON_GRAD else OFF_GRAD
			end
		end
		b.Activated:Connect(function()
			remote:FireServer(st.id, not (value(st.id) == true))
		end)
		player:GetAttributeChangedSignal("Set_" .. st.id):Connect(refresh)
		table.insert(refreshers, refresh)
		row.Parent = scrolling
	else
		local row = sliderTemplate:Clone()
		row.Name = st.id
		row.LayoutOrder = order
		setText(row:FindFirstChild("Text"), st.name)
		local frame = row:FindFirstChild("BarFrame") :: Frame
		local bar = frame:FindFirstChild("Bar") :: Frame
		local knob = bar:FindFirstChild("Button") :: TextButton
		-- the knob rides on the frame (not inside the fill) so it sits exactly at the value
		knob.Parent = frame
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Size = UDim2.new(0.2, 0, 1.3, 0)
		knob.ZIndex = bar.ZIndex + 2
		-- the knob's centre runs from 10% to 90% of the bar so it never pokes out of the row
		local function at(v: number): number
			return 0.1 + 0.8 * v / 100
		end
		local shown = value(st.id) or 100
		local function draw(v: number)
			bar.Size = UDim2.new(at(v), 0, bar.Size.Y.Scale, 0)
			knob.Position = UDim2.new(at(v), 0, 0.5, 0)
			setText(knob:FindFirstChild("Text"), tostring(math.floor(v + 0.5)))
		end
		local dragging = false
		local function fromX(x: number): number
			local a = frame.AbsolutePosition.X
			local w = math.max(frame.AbsoluteSize.X, 1)
			return math.clamp(((x - a) / w - 0.1) / 0.8 * 100, 0, 100)
		end
		local function begin(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				shown = fromX(input.Position.X)
				draw(shown)
			end
		end
		frame.InputBegan:Connect(begin)
		knob.InputBegan:Connect(begin)
		UIS.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				shown = fromX(input.Position.X)
				draw(shown)
				-- hear it while dragging (the server value follows on release)
				if st.id == "Music" then
					musicGroup.Volume = shown / 100
				elseif st.id == "SFX" then
					sfxGroup.Volume = shown / 100
				end
			end
		end)
		UIS.InputEnded:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				remote:FireServer(st.id, math.floor(shown + 0.5))
				if st.id == "SFX" then
					Sounds.play("Click")
				end
			end
		end)
		local function refresh()
			if not dragging then
				shown = value(st.id) or 100
				draw(shown)
			end
		end
		player:GetAttributeChangedSignal("Set_" .. st.id):Connect(refresh)
		table.insert(refreshers, refresh)
		row.Parent = scrolling
	end
end
local function refreshAll()
	for _, f in refreshers do
		f()
	end
end
-- every row the same height: about a fifth of the visible list
local function updateCanvas()
	if grid then
		local top = if scrollPad then scrollPad.PaddingTop.Offset else 0
		local bot = if scrollPad then scrollPad.PaddingBottom.Offset else 0
		scrolling.CanvasSize = UDim2.fromOffset(0, math.ceil(grid.AbsoluteContentSize.Y) + top + bot + 10)
	end
end
local function resize()
	if grid then
		grid.CellSize = UDim2.new(0.975, 0, 0, math.floor(scrolling.AbsoluteSize.Y * 0.2))
		grid.CellPadding = UDim2.new(0, 0, 0, math.floor(scrolling.AbsoluteSize.Y * 0.03))
		updateCanvas()
	end
end
if grid then
	grid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateCanvas)
end
scrolling:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
refreshAll()

local closeB = panel:FindFirstChild("Close", true) :: GuiButton?
local function setOpen(open: boolean)
	gui.Enabled = open
	if open then
		refreshAll()
		task.defer(resize)
		local sc = panel:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		sc.Parent = panel
		sc.Scale = 0.85
		local tw = TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 })
		tw.Completed:Connect(resize)
		tw:Play()
	end
end
if closeB then
	closeB.Activated:Connect(function()
		setOpen(false)
	end)
end

-- GEAR button, right of Roblox's own top-left buttons ------------------------------------------------------------------
local top = Instance.new("ScreenGui")
top.Name = "SettingsButton"
top.ResetOnSpawn = false
top.IgnoreGuiInset = true
top.DisplayOrder = 25
top.Parent = player.PlayerGui
local gear = Instance.new("ImageButton")
gear.Name = "Gear"
gear.Size = UDim2.fromOffset(44, 44)
gear.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
gear.BackgroundTransparency = 0.25
gear.AutoButtonColor = true
gear.Parent = top
local gc = Instance.new("UICorner")
gc.CornerRadius = UDim.new(1, 0)
gc.Parent = gear
local icon = Instance.new("ImageLabel")
icon.BackgroundTransparency = 1
icon.AnchorPoint = Vector2.new(0.5, 0.5)
icon.Position = UDim2.fromScale(0.5, 0.5)
icon.Size = UDim2.fromScale(0.78, 0.78)
local kitIcon = kit:FindFirstChild("Icon", true) :: ImageLabel?
icon.Image = if kitIcon then kitIcon.Image else "rbxassetid://117715293437347"
icon.ScaleType = Enum.ScaleType.Fit
icon.Parent = gear
local function place()
	local inset = GuiService.TopbarInset
	local h = math.max(inset.Height, 44)
	gear.Position = UDim2.fromOffset(inset.Min.X + 8, inset.Min.Y + (h - 44) / 2)
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
place()
gear.Activated:Connect(function()
	setOpen(not gui.Enabled)
end)
