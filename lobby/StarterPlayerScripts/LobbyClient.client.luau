-- LOBBY client: hides the game-only HUD, shows cash + gems, pop-up messages
-- and the queue banner while you stand on a PLAY pad. See LobbyServer.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local party = remotes:WaitForChild("Party") :: RemoteEvent
local player = Players.LocalPlayer

local gui = player:WaitForChild("PlayerGui"):WaitForChild("GameUI")
local hud = gui:WaitForChild("HUD")

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local DARK = Color3.fromRGB(28, 30, 44)
local YELLOW = Color3.fromRGB(255, 205, 50)
local WHITE = Color3.new(1, 1, 1)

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

-- HUD: only cash + gems --------------------------------------------------------------------
for _, name in { "CleanBar", "Quest", "Left", "Daily", "TopV1", "TopV2", "Right" } do
	local g = hud:FindFirstChild(name)
	if g and g:IsA("GuiObject") then
		g.Visible = false
	end
end
local stats = hud:WaitForChild("Stats")
local cash = stats:FindFirstChild("Cash")
local dust = stats:FindFirstChild("Dust")
if dust then
	dust.Visible = false
end
local gemsRow = stats:FindFirstChild("Rebirth")
if gemsRow then
	gemsRow.LayoutOrder = 0
	gemsRow.Visible = true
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
end
if cash then
	local icon = cash:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = C.Icons.Coin
	end
end
local function updateStats()
	if cash then
		setText(cash:FindFirstChild("Amount"), C.money(player:GetAttribute("Cents") or 0), Color3.fromRGB(120, 255, 90))
	end
	if gemsRow then
		setText(gemsRow:FindFirstChild("Amount"), C.comma(player:GetAttribute("Gems") or 0), WHITE)
	end
end
player:GetAttributeChangedSignal("Cents"):Connect(updateStats)
player:GetAttributeChangedSignal("Gems"):Connect(updateStats)
updateStats()

-- Cash/Gems: bottom-left on every device, the same place as on PC (user's call 2026-11-29, also on phones/tablets)
local statsScale = stats:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
statsScale.Parent = stats
local function applyLobbyResponsive()
	stats.AnchorPoint = Vector2.new(0.5, 0.5)
	stats.Position = UDim2.fromScale(0.094, 0.94)
	stats.Size = UDim2.fromScale(0.167, 0.111)
	statsScale.Scale = 1
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyLobbyResponsive)
		applyLobbyResponsive()
	end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(applyLobbyResponsive)
end
applyLobbyResponsive()

-- Stats rows: the kit's Amount label is as wide as the whole row, so next to its icon it ran past the right edge
-- (on phones the stats sit top-right, so the cash was cut off). Make it fill only what is left of the row.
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

-- our own screen for lobby pop-ups -----------------------------------------------------------
local screen = Instance.new("ScreenGui")
screen.Name = "LobbyUI"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = false
screen.Parent = player:WaitForChild("PlayerGui")

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Text = text
	l.TextScaled = true
	l.FontFace = FONT
	l.TextColor3 = color or WHITE
	l.Parent = parent
	return l
end

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function stroke(parent: Instance, t: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = t
	s.Color = color or Color3.new(0, 0, 0)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

-- message banner (top centre)
local banner = Instance.new("Frame")
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.new(0.5, 0, 0, 12)
banner.Size = UDim2.fromScale(0.42, 0.065)
banner.BackgroundColor3 = DARK
banner.Visible = false
corner(banner, 12)
stroke(banner, 3)
local bannerText = label(banner, "", UDim2.fromScale(0.94, 0.7), UDim2.fromScale(0.03, 0.15), YELLOW)
banner.Parent = screen
local bannerToken = 0
local function showBanner(text: string, seconds: number?)
	bannerToken += 1
	local token = bannerToken
	bannerText.Text = text
	banner.Visible = true
	if seconds then
		task.delay(seconds, function()
			if bannerToken == token then
				banner.Visible = false
			end
		end)
	end
end

remotes:WaitForChild("Notify").OnClientEvent:Connect(function(text: string, kind: string)
	if kind ~= "cash" then
		showBanner(text, 4)
	end
end)

local NAMES = { "SOLO", "DUO", "TRIO", "SQUAD" }
party.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any)
	if kind == "close" then
		banner.Visible = false
	elseif kind == "wait" then
		if b == 1 then
			showBanner(string.format("SOLO  •  starts in %ds  •  step off the pad to cancel", c))
		else
			showBanner(string.format("%s %d/%d  •  starts in %ds  •  step off the pad to leave", NAMES[b] or "PARTY", a, b, c))
		end
	elseif kind == "status" then
		showBanner(a, 8)
	end
end)

-- WORLD choice: now made on the PLAY pad itself (WORLDS panel, LobbyPadClient); the old left WORLD button is gone
-- (the HUD's "Left" group stays hidden, see the HUD block above).
