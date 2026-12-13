-- BOSS TIP (Claude, 2026-12-06): a one-time tutorial the first time a player meets a boss.
-- Teaches: erase ink into your bucket -> carry it to the boss weapon (catapult / fan / vacuum / bell ...) -> pour it in.
-- Shown once per player ever (saved flag BossTipDone in Data, set through Remotes.BossTipDone; BossTipServer).
-- Same look as World 1's TutorialClient guide card (dark studded card, coloured step pill, chevron trail on the floor).
-- Works in every world: the weapon is found through its floating sign (W1 CannonSign, W2/W3 WeaponSign).

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = RS:WaitForChild("Remotes")
local started = os.clock()

local function tipDone(): boolean
	return player:GetAttribute("BossTipDone") == true
end

local STUDS_IMG = "rbxassetid://113575816791250"
local FONT_HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FONT_BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local STROKE_DARK = Color3.fromRGB(22, 24, 30)
local PINK = Color3.fromRGB(255, 120, 200)
local GRAD_CYAN = ColorSequence.new(Color3.fromRGB(0, 238, 255), Color3.fromRGB(0, 125, 255))
local GRAD_GREEN = ColorSequence.new(Color3.fromRGB(235, 255, 20), Color3.fromRGB(25, 225, 30))
local GRAD_PINK = ColorSequence.new(Color3.fromRGB(255, 150, 220), Color3.fromRGB(175, 60, 235))
local GRAD_RED = ColorSequence.new(Color3.fromRGB(255, 70, 145), Color3.fromRGB(225, 25, 45))

local function isTouchOnly(): boolean
	return UIS.TouchEnabled and not UIS.MouseEnabled
end
local function compact(): boolean
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	return isTouchOnly() or vp.Y < 540 or vp.X < 900
end

local function addStuds(parent: GuiObject, transparency: number, cornerPx: number, zIndex: number)
	local img = Instance.new("ImageLabel")
	img.Name = "Studs"
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.Image = STUDS_IMG
	img.ScaleType = Enum.ScaleType.Tile
	img.TileSize = UDim2.fromOffset(22, 22)
	img.ImageTransparency = transparency
	img.ZIndex = zIndex
	img.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, cornerPx)
	c.Parent = img
end
local function addDoubleStroke(parent: GuiObject, outerThick: number, innerThick: number, cornerPx: number)
	local outer = Instance.new("UIStroke")
	outer.Color = STROKE_DARK
	outer.Thickness = outerThick
	outer.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outer.Parent = parent
	local inner = Instance.new("Frame")
	inner.Name = "InnerBorder"
	inner.BackgroundTransparency = 1
	inner.Size = UDim2.new(1, -4, 1, -4)
	inner.Position = UDim2.fromOffset(2, 2)
	inner.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, math.max(cornerPx - 2, 2))
	c.Parent = inner
	local is = Instance.new("UIStroke")
	is.Color = Color3.new(1, 1, 1)
	is.Transparency = 0.25
	is.Thickness = innerThick
	is.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	is.Parent = inner
end
local function outline(l: TextLabel, t: number)
	local s = Instance.new("UIStroke")
	s.Color = STROKE_DARK
	s.Thickness = t
	s.Parent = l
end
local function label(parent: Instance, font: Font, maxSize: number, z: number): (TextLabel, UITextSizeConstraint)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = font
	l.TextScaled = true
	l.TextColor3 = Color3.new(1, 1, 1)
	l.ZIndex = z
	l.Parent = parent
	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = maxSize
	tc.MinTextSize = 8
	tc.Parent = l
	return l, tc
end

-- card ---------------------------------------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "BossTip"
gui.ResetOnSpawn = false
gui.DisplayOrder = 21
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local card = Instance.new("Frame")
card.Name = "GuideCard"
card.AnchorPoint = Vector2.new(0.5, 0)
card.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
card.BackgroundTransparency = 0.22
card.Visible = false
card.Parent = gui
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = card
	addDoubleStroke(card, 3.5, 1.5, 10)
	addStuds(card, 0.72, 10, 1)
end

local pill = Instance.new("Frame")
pill.Name = "StepPill"
pill.BackgroundColor3 = Color3.new(1, 1, 1)
pill.ZIndex = 2
pill.Parent = card
local pillGrad = Instance.new("UIGradient")
pillGrad.Rotation = 90
pillGrad.Color = GRAD_PINK
pillGrad.Parent = pill
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 7)
	c.Parent = pill
	addDoubleStroke(pill, 2.5, 1, 7)
	addStuds(pill, 0.55, 7, 2)
end
local pillText = label(pill, FONT_HEAVY, 13, 3)
pillText.Size = UDim2.fromScale(1, 1)
outline(pillText, 2)

local progText = label(card, FONT_BOLD, 13, 3)
progText.TextXAlignment = Enum.TextXAlignment.Left
progText.TextColor3 = Color3.fromRGB(235, 245, 255)
outline(progText, 1.8)

local okBtn = Instance.new("TextButton")
okBtn.Name = "GotIt"
okBtn.AnchorPoint = Vector2.new(1, 0)
okBtn.BackgroundColor3 = Color3.new(1, 1, 1)
okBtn.Text = ""
okBtn.ZIndex = 2
okBtn.Parent = card
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 7)
	c.Parent = okBtn
	local g = Instance.new("UIGradient")
	g.Color = GRAD_RED
	g.Rotation = 90
	g.Parent = okBtn
	addDoubleStroke(okBtn, 2.5, 1, 7)
	addStuds(okBtn, 0.58, 7, 2)
	local l = label(okBtn, FONT_HEAVY, 12, 3)
	l.Size = UDim2.fromScale(1, 1)
	l.Text = "SKIP"
	outline(l, 1.8)
end

local banner, bannerMax = label(card, FONT_HEAVY, 18, 3)
banner.TextXAlignment = Enum.TextXAlignment.Left
outline(banner, 2.2)

local function layout(top: number)
	if compact() then
		local cam = workspace.CurrentCamera
		local vx = cam and cam.ViewportSize.X or 800
		card.Size = UDim2.fromOffset(math.clamp(math.floor(vx * 0.5), 280, 380), 52)
		pill.Position, pill.Size = UDim2.fromOffset(6, 5), UDim2.fromOffset(96, 18)
		okBtn.Position, okBtn.Size = UDim2.new(1, -5, 0, 3), UDim2.fromOffset(60, 24)
		progText.Position, progText.Size = UDim2.fromOffset(108, 5), UDim2.new(1, -178, 0, 18)
		banner.Position, banner.Size = UDim2.fromOffset(8, 29), UDim2.new(1, -16, 0, 18)
		bannerMax.MaxTextSize = 13
	else
		card.Size = UDim2.fromOffset(510, 70)
		pill.Position, pill.Size = UDim2.fromOffset(10, 9), UDim2.fromOffset(142, 24)
		okBtn.Position, okBtn.Size = UDim2.new(1, -10, 0, 9), UDim2.fromOffset(64, 24)
		progText.Position, progText.Size = UDim2.fromOffset(162, 9), UDim2.new(1, -238, 0, 24)
		banner.Position, banner.Size = UDim2.fromOffset(12, 38), UDim2.new(1, -24, 0, 24)
		bannerMax.MaxTextSize = 18
	end
	card.Position = UDim2.new(0.5, 0, 0, top)
end

-- just under the boss bar (BossHud), which itself sits under the BOARD % bar
local function cardTop(): number
	local inset = GuiService:GetGuiInset().Y
	local bottom = 0
	local hud = playerGui:FindFirstChild("BossHud")
	if hud and hud:IsA("ScreenGui") and hud.Enabled then
		for _, f in hud:GetChildren() do
			if f:IsA("Frame") and f.Visible and f.AbsoluteSize.X > 100 then -- the bar panel only (not the DIZZY! text)
				local b = f.AbsolutePosition.Y + f.AbsoluteSize.Y + (if hud.IgnoreGuiInset then 0 else inset)
				bottom = math.max(bottom, b)
			end
		end
	end
	if bottom == 0 then
		bottom = inset + (if compact() then 34 else 70)
	end
	return math.floor(bottom + (if compact() then 4 else 10))
end

-- floor chevrons to the weapon (its own sign already says POUR INK HERE) (same as the World 1 tutorial trail) ---------------------------------------
local folder = Instance.new("Folder")
folder.Name = "BossTipArrows"
folder.Parent = workspace
local MAX, STEP, SPEED = 36, 5.4, 15
local WING_L = CFrame.new(-0.74, 0, 0.68) * CFrame.Angles(0, math.rad(-44), 0)
local WING_R = CFrame.new(0.74, 0, 0.68) * CFrame.Angles(0, math.rad(44), 0)
local wings: { { Part } } = {}
local function wing(): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = PINK
	p.Size = Vector3.new(0.62, 0.14, 2.25)
	p.Transparency = 1
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = folder
	return p
end
for i = 1, MAX do
	wings[i] = { wing(), wing() }
end
local function hideTrail()
	for _, w in wings do
		w[1].Transparency, w[2].Transparency = 1, 1
	end
end
local function trail(from: Vector3, to: Vector3)
	local diff = (to - from) * Vector3.new(1, 0, 1)
	local dist = diff.Magnitude
	if dist < 2 then
		hideTrail()
		return
	end
	local dir = diff / dist
	local y = from.Y - 2.6
	local now = os.clock()
	local d = (now * SPEED) % STEP + 2.2
	local maxD = math.min(dist - 1.2, (MAX - 1) * STEP)
	local used = 0
	while d <= maxD and used < MAX do
		used += 1
		local pos = Vector3.new(from.X + dir.X * d, y, from.Z + dir.Z * d)
		local cf = CFrame.lookAt(pos, pos + dir)
		local a = math.clamp((d - 1.8) / 3.2, 0, 1) * math.clamp((dist - d) / 3.2, 0, 1) * (0.85 + 0.15 * math.sin(now * 8 - d * 0.45))
		local w = wings[used]
		w[1].CFrame, w[2].CFrame = cf * WING_L, cf * WING_R
		w[1].Transparency, w[2].Transparency = 1 - a * 0.92, 1 - a * 0.92
		d += STEP
	end
	for i = used + 1, MAX do
		wings[i][1].Transparency, wings[i][2].Transparency = 1, 1
	end
end

-- the weapon in use: its floating sign's part, and the Pour prompt in that weapon if there is one
local function weaponSpot(): BasePart?
	for _, root in { playerGui, workspace } do
		for _, d in root:GetDescendants() do
			if d:IsA("BillboardGui") and (d.Name == "CannonSign" or d.Name == "WeaponSign") and d.Enabled then
				local part = (d.Adornee or d.Parent) :: Instance?
				if part and part:IsA("BasePart") then
					local model = part:FindFirstAncestorWhichIsA("Model")
					local prompt = model and model:FindFirstChildWhichIsA("ProximityPrompt", true)
					local at = prompt and prompt.Parent
					if at and at:IsA("BasePart") then
						return at
					end
					return part
				end
			end
		end
	end
	return nil
end

-- state ----------------------------------------------------------------------------------------------------------------
local shownAt: number? = nil
local doneAt: number? = nil
local sent = false
local prevDust = 0
local function finish(celebrate: boolean)
	if not sent then
		sent = true
		local r = remotes:FindFirstChild("BossTipDone") :: RemoteEvent?
		if r then
			r:FireServer()
		end
	end
	doneAt = if celebrate then os.clock() else os.clock() - 10
end
okBtn.Activated:Connect(function()
	finish(false)
end)

local function otherTutorialUp(): boolean
	local t = playerGui:FindFirstChild("Tutorial")
	local c = t and t:FindFirstChild("GuideCard") :: GuiObject?
	return c ~= nil and c.Visible
end

RunService.RenderStepped:Connect(function()
	local active = RS:GetAttribute("BossActive") == true
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dust = player:GetAttribute("Dust") or 0
	local spot = if active then weaponSpot() else nil

	-- celebration after the first pour, then gone for good
	if doneAt then
		local t = os.clock() - doneAt
		hideTrail()
		if t < 4 and active then
			layout(cardTop())
			card.Visible = true
			pillGrad.Color = GRAD_GREEN
			pillText.Text = "COMPLETE!"
			okBtn.Visible = false
			progText.Text = "Every player's ink adds up!"
			banner.Text = "Nice! Fill it to 100% to blast the boss!"
		else
			card.Visible = false
		end
		return
	end

	local show = active and not tipDone() and spot ~= nil and root ~= nil and os.clock() - started > 4 and not otherTutorialUp()
	if not show then
		card.Visible = false
		hideTrail()
		if shownAt and not active then
			finish(false) -- the boss is gone: taught once is enough, don't repeat on the next boss
		end
		prevDust = dust
		return
	end
	shownAt = shownAt or os.clock()
	local weapon = tostring(RS:GetAttribute("WeaponName") or "WEAPON")
	local pct = math.floor(math.clamp(tonumber(RS:GetAttribute("CannonCharge")) or 0, 0, 1) * 100)
	local dist = ((root.Position - spot.Position) * Vector3.new(1, 0, 1)).Magnitude

	-- poured: the bucket emptied right at the weapon
	if prevDust > 0 and dust == 0 and dist < 30 then
		finish(true)
		return
	end
	prevDust = dust

	layout(cardTop())
	card.Visible = true
	okBtn.Visible = true
	progText.Text = weapon .. "  " .. pct .. "%"
	if dust <= 0 then
		pillGrad.Color = GRAD_CYAN
		pillText.Text = "BOSS TIP  1/2"
		banner.Text = "Erase the board to fill your bucket with ink!"
		hideTrail()
	else
		pillGrad.Color = GRAD_PINK
		pillText.Text = "BOSS TIP  2/2"
		if dist > 18 then
			banner.Text = "Carry your ink to the " .. weapon .. "!"
		else
			banner.Text = if isTouchOnly() then "Tap POUR INK to fill the " .. weapon .. "!" else "Hold E to pour your ink into the " .. weapon .. "!"
		end
		if dist > 18 then
			trail(root.Position, spot.Position)
		else
			hideTrail()
		end
	end
end)
