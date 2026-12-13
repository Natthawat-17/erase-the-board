-- Rebirth panel (the UI pack's GameUI.Main.Rebirth, opened by the Rebirth button on the left).
-- Row 1: gems now -> after.  Row 2: sell cash multiplier now -> after.
-- Bar: cash / rebirth cost. The REBIRTH button needs two clicks ("SURE?") so nobody rebirths by accident.
-- The pack's "Skip" (Robux) button is hidden.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer

local gui = player:WaitForChild("PlayerGui"):WaitForChild("GameUI")
local panel = gui:WaitForChild("Main"):WaitForChild("Rebirth")
local openButton = gui:WaitForChild("HUD"):WaitForChild("Left"):WaitForChild("Rebirth") :: GuiButton
local body = panel:WaitForChild("Main")
local container = body:WaitForChild("Container")
local buttons = body:WaitForChild("Buttons")
local rebirthButton = buttons:WaitForChild("Rebirth") :: GuiButton
local closeButton = panel:WaitForChild("Header"):WaitForChild("Container"):FindFirstChild("Close") :: GuiButton?

local GREEN = ColorSequence.new(Color3.fromRGB(0, 234, 0), Color3.fromRGB(0, 160, 40))
local GREY = ColorSequence.new(Color3.fromRGB(150, 150, 150), Color3.fromRGB(90, 90, 90))
local RED = ColorSequence.new(Color3.fromRGB(255, 90, 60), Color3.fromRGB(200, 30, 30))

local function setText(label: Instance?, text: string)
	if label and label:IsA("TextLabel") then
		label.Text = text
		local inner = label:FindFirstChild("InnerText")
		if inner and inner:IsA("TextLabel") then
			inner.Text = text
		end
	end
end

local function buttonLook(button: Instance, text: string, colors: ColorSequence)
	local c = button:FindFirstChild("Container")
	if c then
		setText(c:FindFirstChild("Text"), text)
		local grad = c:FindFirstChildOfClass("UIGradient")
		if grad then
			grad.Color = colors
		end
	end
end

-- rows: the two "Template" frames, in the pack's order (1st = "100 -> 115", 2nd = "x1 -> x1.5")
local rows = {}
for _, c in container:GetChildren() do
	if c.Name == "Template" then
		table.insert(rows, c)
	end
end
local gemRow, cashRow = rows[1], rows[2]
local function setIcons(row: Instance?, image: string)
	if not row then
		return
	end
	for _, side in { "From", "To" } do
		local f = row:FindFirstChild(side)
		local icon = f and f:FindFirstChild("Icon")
		if icon and icon:IsA("ImageLabel") then
			icon.Image = image
		end
	end
end
setIcons(gemRow, C.Icons.Gem)
setIcons(cashRow, C.Icons.CoinBonus)

local skip = buttons:FindFirstChild("Skip")
if skip and skip:IsA("GuiObject") then
	skip.Visible = false
end
local currency = container:WaitForChild("Currency")
setText(currency:FindFirstChild("Text"), "RESETS CASH, TOOLS, ZONES & UPGRADES")
local barFrame = currency:WaitForChild("BarFrame")
local bar = barFrame:WaitForChild("Bar")

local confirmUntil = 0

local function refresh()
	local count = player:GetAttribute("Rebirths") or 0
	local cents = player:GetAttribute("Cents") or 0
	local gems = player:GetAttribute("Gems") or 0
	local cost = C.rebirthCost(count)
	local function rowValues(row: Instance?, from: string, to: string)
		if row then
			setText(row:FindFirstChild("From") and row.From:FindFirstChild("Value"), from)
			setText(row:FindFirstChild("To") and row.To:FindFirstChild("Value"), to)
		end
	end
	rowValues(gemRow, C.comma(gems), C.comma(gems + C.rebirthGems(count)))
	rowValues(cashRow, "x" .. C.rebirthMultiplier(count), "x" .. C.rebirthMultiplier(count + 1))
	setText(panel.Header.Container:FindFirstChild("Text"), if count > 0 then "Rebirth " .. count else "Rebirth")
	local pct = math.clamp(cents / cost, 0, 1)
	bar.Size = UDim2.fromScale(math.max(pct, 0.02), 1)
	setText(barFrame:FindFirstChild("Value"), C.money(math.min(cents, cost)) .. " / " .. C.money(cost))
	if os.clock() < confirmUntil then
		buttonLook(rebirthButton, "SURE?", RED)
	else
		buttonLook(rebirthButton, "REBIRTH", if cents >= cost then GREEN else GREY)
	end
end

local scale = panel:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
scale.Parent = panel
local function setOpen(open: boolean)
	if open == panel.Visible then
		return
	end
	if open then
		confirmUntil = 0
		refresh()
		panel.Visible = true
		scale.Scale = 0.8
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	else
		panel.Visible = false
	end
end

openButton.Visible = true
openButton.Active = true
openButton.Activated:Connect(function()
	setOpen(not panel.Visible)
end)
if closeButton then
	closeButton.Active = true
	closeButton.Activated:Connect(function()
		setOpen(false)
	end)
end

rebirthButton.Active = true
rebirthButton.Activated:Connect(function()
	local cost = C.rebirthCost(player:GetAttribute("Rebirths") or 0)
	if (player:GetAttribute("Cents") or 0) < cost then
		remotes.LocalNotify:Fire("Need " .. C.money(cost - (player:GetAttribute("Cents") or 0)) .. " more to rebirth", "warn")
		return
	end
	if os.clock() >= confirmUntil then
		confirmUntil = os.clock() + 3
		refresh()
		task.delay(3.1, refresh)
		return
	end
	confirmUntil = 0
	local ok, msg = remotes:WaitForChild("Rebirth"):InvokeServer()
	remotes.LocalNotify:Fire(msg, if ok then "quest" else "warn")
	if ok then
		setOpen(false)
	else
		refresh()
	end
end)

for _, a in { "Cents", "Gems", "Rebirths" } do
	player:GetAttributeChangedSignal(a):Connect(function()
		if panel.Visible then
			refresh()
		end
	end)
end
panel.Visible = false
