-- Connects the stud UI pack (StarterGui.GameUI) to the game:
--   HUD.CleanBar  -> board cleaned % bar
--   HUD.Stats     -> Cash and Dust bag
--   HUD.Quest     -> current tutorial quest
--   HUD.Left      -> straight-aligned vertical stack of Lobby / Rebirth / Upgrades buttons
--   Main.SystemMessage -> pop-up messages
-- Includes responsive PC & Mobile layout so nothing collides on phones or tablets.

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer

local gui = player:WaitForChild("PlayerGui"):WaitForChild("GameUI")
local hud = gui:WaitForChild("HUD")
local cleanBar = hud:WaitForChild("CleanBar")
local stats = hud:WaitForChild("Stats")
local quest = hud:WaitForChild("Quest")
local left = hud:WaitForChild("Left")
local messages = gui:WaitForChild("Main"):WaitForChild("SystemMessage")
local template = messages:WaitForChild("Template")

local function setText(label: Instance?, text: string, color: Color3?)
	if not label or not label:IsA("TextLabel") then
		return
	end
	label.Text = text
	local inner = label:FindFirstChild("InnerText")
	if inner and inner:IsA("TextLabel") then
		inner.Text = text
		if color then
			inner.TextColor3 = color
		end
	elseif color then
		label.TextColor3 = color
	end
end

local function stat(id: string): number
	local u = C.UpgradeById[id]
	local level = if u.team then RS:GetAttribute("Team_" .. id) else player:GetAttribute(id)
	return C.classStat(player, id, u.value(level or 0))
end

-- Responsive HUD Alignment (Straight Left Column + Collision-Free Mobile Layout) -------
local leftLayout = left:FindFirstChildOfClass("UIListLayout")
local statsScale = stats:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
statsScale.Parent = stats
local questScale = quest:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
questScale.Parent = quest

local function applyResponsiveHUD()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local isCompact = (UIS.TouchEnabled and not UIS.MouseEnabled) or vp.Y < 540 or vp.X < 900

	-- 1. Left Side Buttons: always straight, clean vertical column!
	if leftLayout then
		leftLayout.FillDirection = Enum.FillDirection.Vertical
		leftLayout.Wraps = false
		leftLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
		if isCompact then
			leftLayout.VerticalAlignment = Enum.VerticalAlignment.Top
			leftLayout.Padding = UDim.new(0, 6)
		else
			leftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			leftLayout.Padding = UDim.new(0, 10)
		end
	end

	local btnSz = if isCompact then math.clamp(math.floor(vp.Y * 0.12), 42, 50) else math.clamp(math.floor(vp.Y * 0.095), 62, 76)
	for _, ch in left:GetChildren() do
		if ch:IsA("GuiObject") then
			ch.Size = UDim2.fromOffset(btnSz, btnSz)
			if ch.Name == "Upgrades" then
				ch.LayoutOrder = 1
			elseif ch.Name == "Rebirth" then
				ch.LayoutOrder = 2
			elseif ch.Name == "Teleport" then
				ch.LayoutOrder = 3
			end
		end
	end

	if isCompact then
		-- Left column centred on the left edge like on PC (user 2026-11-29: top-left sat too high, under Roblox's
		-- top bar); kept a bit above the middle so it ends above the joystick area
		left.AnchorPoint = Vector2.new(0, 0.5)
		left.Position = UDim2.new(0, 8, 0.45, 0)
		left.Size = UDim2.fromOffset(btnSz + 4, (btnSz + 6) * 3 + 6)
		if leftLayout then
			leftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		end

		-- Stats (Gems / Cash / Dust): bottom-left, the same place as on PC (user's call 2026-11-29: try the PC layout
		-- on phones/tablets too)
		stats.AnchorPoint = Vector2.new(0.5, 0.5)
		stats.Position = UDim2.fromScale(0.094, 0.94)
		stats.Size = UDim2.fromScale(0.167, 0.111)
		statsScale.Scale = 1

		-- Quest on the right side like on PC (above the ADMIN / DROP buttons), not up in the top bar
		quest.AnchorPoint = Vector2.new(1, 0.5)
		quest.Position = UDim2.new(1, -8, 0.3, 0)
		quest.Size = UDim2.fromOffset(220, 44)
		questScale.Scale = 0.74

		-- Top CleanBar: right of the settings gear (top-left, right of Roblox's buttons), so the gear never covers
		-- the BOARD % text on phones (2026-11-29 mobile fix)
		local gearRight = GuiService.TopbarInset.Min.X + 8 + 44 + 8
		local rightLimit = vp.X - 8
		local w = math.min(math.floor(vp.X * 0.42), math.floor(rightLimit - gearRight))
		local cx = math.clamp(vp.X / 2, gearRight + w / 2, rightLimit - w / 2)
		cleanBar.AnchorPoint = Vector2.new(0.5, 0)
		cleanBar.Position = UDim2.fromOffset(math.floor(cx), 6)
		cleanBar.Size = UDim2.fromOffset(math.max(w, 150), 28)
	else
		-- Desktop: straight left vertical column centered vertically on left edge
		left.AnchorPoint = Vector2.new(0, 0.5)
		left.Position = UDim2.new(0, 14, 0.48, 0)
		left.Size = UDim2.fromOffset(btnSz + 6, (btnSz + 10) * 3 + 12)

		cleanBar.AnchorPoint = Vector2.new(0.5, 0)
		cleanBar.Position = UDim2.fromScale(0.5, 0.02)
		cleanBar.Size = UDim2.fromScale(0.42, 0.063)

		stats.AnchorPoint = Vector2.new(0.5, 0.5)
		stats.Position = UDim2.fromScale(0.094, 0.94)
		stats.Size = UDim2.fromScale(0.167, 0.111)
		statsScale.Scale = 1

		quest.AnchorPoint = Vector2.new(1, 0.5)
		quest.Position = UDim2.fromScale(0.985, 0.4)
		quest.Size = UDim2.fromScale(0.24, 0.075)
		questScale.Scale = 1
	end

	-- Kit windows (Upgrades, Rebirth, Teleport, ...) are sized for PC; on a phone they came out ~1/2 the screen
	-- height with tiny text. Grow them (their aspect constraint keeps the shape) and restore on PC.
	for _, w in gui.Main:GetChildren() do
		if w:IsA("Frame") and w:FindFirstChildOfClass("UIAspectRatioConstraint") then
			local base = w:GetAttribute("BaseSize")
			if typeof(base) ~= "UDim2" then
				base = w.Size
				w:SetAttribute("BaseSize", base)
				w:SetAttribute("BasePos", w.Position)
			end
			if isCompact then
				-- fill the space under Roblox's top bar (GameUI ignores the inset, so offset by it ourselves)
				local top = GuiService:GetGuiInset().Y
				local avail = vp.Y - top - 8
				w.Size = UDim2.fromScale(math.min(0.94, base.X.Scale * 1.6), math.min(avail / vp.Y, base.Y.Scale * 1.6))
				w.Position = UDim2.new(0.5, 0, 0, math.floor(top + 4 + avail / 2))
			else
				w.Size = base
				local bp = w:GetAttribute("BasePos")
				if typeof(bp) == "UDim2" then
					w.Position = bp
				end
			end
		end
	end
end

-- Stats rows: the kit's Amount label is as wide as the whole row, so next to its icon it ran past the right edge
-- (on phones the stats sit top-right, so "$883,270.65" was cut off). Make it fill only what is left of the row.
for _, row in stats:GetChildren() do
	local icon = row:FindFirstChild("Icon")
	local layout = row:FindFirstChildOfClass("UIListLayout")
	for _, lbl in row:GetChildren() do
		if lbl:IsA("TextLabel") and icon and icon:IsA("GuiObject") then
			local pad = if layout then layout.Padding.Scale else 0
			lbl.Size = UDim2.new(1 - icon.Size.X.Scale - pad - 0.01, 0, lbl.Size.Y.Scale, 0)
		end
	end
end

-- while a kit window is open, draw GameUI above the jetpack fuel bar / class skill / magic eraser buttons
-- (they used to sit on top of the Upgrades list) but below the tutorial (its arrows point at the BUY buttons)
local function windowOpen(): boolean
	for _, w in gui.Main:GetChildren() do
		if w:IsA("Frame") and w.Visible and w:GetAttribute("BaseSize") ~= nil then
			return true
		end
	end
	return false
end
local baseOrder = gui.DisplayOrder
local function layerWindows()
	gui.DisplayOrder = if windowOpen() then math.max(baseOrder, 19) else baseOrder
end
for _, w in gui.Main:GetChildren() do
	if w:IsA("GuiObject") then
		w:GetPropertyChangedSignal("Visible"):Connect(layerWindows)
	end
end
layerWindows()
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(applyResponsiveHUD)

workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsiveHUD)
		applyResponsiveHUD()
	end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsiveHUD)
end
applyResponsiveHUD()

-- Clean % bar ------------------------------------------------------------------
-- shows the zone whose board is closest to the player (RS attribute "Clean<zone id>")
local bar = cleanBar:WaitForChild("Bar")
local currentZone = 1
local function updateClean()
	local zone = C.Zones[currentZone]
	local pct = math.clamp(RS:GetAttribute("Clean" .. zone.id) or 0, 0, 100)
	setText(cleanBar:FindFirstChild("Percent"), string.format("BOARD %.1f%%", pct))
	setText(cleanBar:FindFirstChild("Zone"), if pct >= 100 then "CLEAN!" else zone.name)
	local frac = pct / 100
	if bar:IsA("GuiObject") then
		bar.Visible = frac > 0.0005
	end
	TweenService:Create(bar, TweenInfo.new(0.25), { Size = UDim2.fromScale(frac, 1) }):Play()
end
RS.AttributeChanged:Connect(function(name)
	if name == "Clean" .. currentZone then
		updateClean()
	end
end)
task.spawn(function()
	while true do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local best, bestDist = currentZone, math.huge
			for _, zone in C.Zones do
				local board = C.getBoard(zone.id)
				if board then
					local d = (board.Position - root.Position).Magnitude
					if d < bestDist then
						best, bestDist = zone.id, d
					end
				end
			end
			if best ~= currentZone then
				currentZone = best
				updateClean()
			end
		end
		task.wait(0.5)
	end
end)
updateClean()

-- Cash + Dust ----------------------------------------------------------------------
local cashLabel = stats:WaitForChild("Cash"):WaitForChild("Amount")
local dustLabel = stats:WaitForChild("Dust"):WaitForChild("Amount")
local WHITE, RED, GREEN = Color3.new(1, 1, 1), Color3.fromRGB(255, 80, 80), Color3.fromRGB(120, 255, 90)

local dustIcon = stats.Dust:FindFirstChild("Icon") :: ImageLabel?
local cashIcon = stats.Cash:FindFirstChild("Icon") :: ImageLabel?
if cashIcon then
	cashIcon.Image = C.Icons.Coin
end

local function updateStats()
	setText(cashLabel, C.money(player:GetAttribute("Cents") or 0), GREEN)
	local dust, cap = player:GetAttribute("Dust") or 0, stat("Capacity")
	if dust >= cap then
		setText(dustLabel, "FULL " .. C.comma(dust) .. "/" .. C.comma(cap), RED)
	else
		setText(dustLabel, C.comma(dust) .. "/" .. C.comma(cap), WHITE)
	end
	if dustIcon then
		dustIcon.Image = if dust >= cap then C.Icons.InkBucketFull else C.Icons.InkBucket
	end
end
for _, a in { "Cents", "Dust", "Capacity" } do
	player:GetAttributeChangedSignal(a):Connect(updateStats)
end
updateStats()

-- Gems (the pack's hidden Rebirth row, shown above Cash once you have gems) --------
local gemsRow = stats:FindFirstChild("Rebirth") :: Frame?
if gemsRow then
	gemsRow.Name = "Gems"
	gemsRow.LayoutOrder = 0 -- top of the bottom-aligned list
	local icon = gemsRow:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = C.Icons.Gem
	end
	-- replace the kit's pink/red Rebirth gradient + maroon outline with bright diamond cyan
	local amt = gemsRow:FindFirstChild("Amount")
	if amt and amt:IsA("TextLabel") then
		local gemOutline = Color3.fromRGB(10, 42, 78)
		amt.TextColor3 = gemOutline
		for _, d in amt:GetDescendants() do
			if d:IsA("UIStroke") then
				d.Color = gemOutline
			elseif d:IsA("UIGradient") then
				d.Color = ColorSequence.new(Color3.fromRGB(190, 252, 255), Color3.fromRGB(45, 200, 255))
			end
		end
	end
	local function updateGems()
		local gems = player:GetAttribute("Gems") or 0
		gemsRow.Visible = gems > 0
		setText(gemsRow:FindFirstChild("Amount"), C.comma(gems), WHITE)
	end
	player:GetAttributeChangedSignal("Gems"):Connect(updateGems)
	updateGems()
end

-- Cash Boost timer (the pack's hidden Friends row, on top of the stats) ------------
local boostRow = stats:FindFirstChild("Friends") :: Frame?
if boostRow then
	boostRow.Name = "Boost"
	boostRow.LayoutOrder = -1
	boostRow.Visible = false
	local icon = boostRow:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = C.Icons.CoinBonus
	end
	task.spawn(function()
		while true do
			local leftSec = (player:GetAttribute("BoostUntil") or 0) - os.time()
			boostRow.Visible = leftSec > 0
			if leftSec > 0 then
				setText(boostRow:FindFirstChild("Boost"), string.format("x%d CASH %d:%02d", C.BoostMultiplier, leftSec // 60, leftSec % 60), Color3.fromRGB(255, 220, 80))
			end
			task.wait(1)
		end
	end)
end

-- Quest panel ------------------------------------------------------------------
local function updateQuest()
	local index = player:GetAttribute("QuestIndex") or 1
	local q = C.Quests[index]
	if not q then
		setText(quest:FindFirstChild("Title"), "QUESTS DONE")
		setText(quest:FindFirstChild("Text"), "Clean the whole board!")
		return
	end
	local progress = player:GetAttribute("QuestProgress") or 0
	local suffix = ""
	if q.goal > 1 then
		suffix = if q.kind == "earn"
			then string.format(" (%s/%s)", C.money(progress), C.money(q.goal))
			else string.format(" (%s/%s)", C.comma(progress), C.comma(q.goal))
	end
	setText(quest:FindFirstChild("Title"), string.format("QUEST %d/%d", index, #C.Quests))
	setText(quest:FindFirstChild("Text"), q.text .. suffix)
end
player:GetAttributeChangedSignal("QuestIndex"):Connect(updateQuest)
player:GetAttributeChangedSignal("QuestProgress"):Connect(updateQuest)
updateQuest()

-- Messages ---------------------------------------------------------------------
local KIND = {
	info = { "INFO:", Color3.fromRGB(120, 200, 255) },
	warn = { "!!", Color3.fromRGB(255, 90, 90) },
	quest = { "YAY!", Color3.fromRGB(255, 220, 80) },
}
template.Visible = false
messages.Visible = true
local lastText, lastTime = "", 0

local function popCash(text: string)
	local holder = stats:FindFirstChild("Cash")
	if not holder then
		return
	end
	local screen = holder:FindFirstAncestorOfClass("ScreenGui")
	if not screen then
		return
	end
	local h = holder.AbsoluteSize.Y
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local x0 = math.min(cashLabel.AbsolutePosition.X + cashLabel.TextBounds.X + h * 0.9, vp.X - 110)
	local y0 = holder.AbsolutePosition.Y + h * 0.85
	local float = Instance.new("TextLabel")
	float.BackgroundTransparency = 1
	float.AnchorPoint = Vector2.new(0, 1)
	float.Position = UDim2.fromOffset(x0, y0)
	float.Size = UDim2.fromOffset(math.max(holder.AbsoluteSize.X * 0.6, 80), math.max(h * 0.7, 18))
	float.TextXAlignment = Enum.TextXAlignment.Left
	float.ZIndex = 10
	float.Text = text
	float.TextScaled = true
	float.TextColor3 = GREEN
	float.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = float
	local coin = Instance.new("ImageLabel")
	coin.BackgroundTransparency = 1
	coin.Image = C.Icons.CoinBonus
	coin.AnchorPoint = Vector2.new(1, 0.5)
	coin.Position = UDim2.fromScale(0, 0.5)
	coin.Size = UDim2.fromScale(1, 1)
	coin.SizeConstraint = Enum.SizeConstraint.RelativeYY
	coin.Parent = float
	coin.ZIndex = 10
	float.Parent = screen
	local tween = TweenService:Create(float, TweenInfo.new(1), { Position = UDim2.fromOffset(x0, y0 - h * 0.6), TextTransparency = 1 })
	TweenService:Create(stroke, TweenInfo.new(1), { Transparency = 1 }):Play()
	TweenService:Create(coin, TweenInfo.new(1), { ImageTransparency = 1 }):Play()
	tween:Play()
	tween.Completed:Connect(function()
		float:Destroy()
	end)
end

local function show(text: string, kind: string)
	if kind == "cash" then
		popCash(text)
		return
	end
	local now = os.clock()
	if text == lastText and now - lastTime < 2 then
		return -- no spam
	end
	lastText, lastTime = text, now
	local style = KIND[kind] or KIND.info
	local item = template:Clone()
	item.Name = "Message"
	item.Visible = true
	setText(item:FindFirstChild("Sender"), style[1], style[2])
	setText(item:FindFirstChild("Message"), text)
	item.Parent = messages
	local items = {}
	for _, c in messages:GetChildren() do
		if c.Name == "Message" then
			table.insert(items, c)
		end
	end
	if #items > 4 then
		items[1]:Destroy()
	end
	task.delay(3.5, function()
		item:Destroy()
	end)
end

remotes:WaitForChild("Notify").OnClientEvent:Connect(show)
remotes:WaitForChild("LocalNotify").Event:Connect(show)
