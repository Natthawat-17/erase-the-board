-- Upgrades panel (StarterGui.GameUI.Main.Upgrades).
-- Open with the "Upgrades" button on the left, the TAB key, or the shop kiosk counter (E).
-- Rows are cloned from Upgrades.RowTemplate; tabs live in Upgrades.Main.Tabs.
-- Tool rows (Eraser, Sponge, ...) show a 3D preview of the model and BUY / EQUIP / EQUIPPED.
-- Gems tab: items priced in gems (u.gems) and the Cash Boost (u.consumable, buy again to add time).

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local C = require(RS:WaitForChild("Shared"):WaitForChild("Config"))
local remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer

local gui = player:WaitForChild("PlayerGui"):WaitForChild("GameUI")
local panel = gui:WaitForChild("Main"):WaitForChild("Upgrades")
local body = panel:WaitForChild("Main")
local list = body:WaitForChild("List")
local tabs = body:WaitForChild("Tabs")
local rowTemplate = panel:WaitForChild("RowTemplate")
local openButton = gui:WaitForChild("HUD"):WaitForChild("Left"):WaitForChild("Upgrades")
local closeButton = panel:FindFirstChild("Close", true)

rowTemplate.Visible = false
panel.Visible = false

local scale = panel:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
scale.Parent = panel

local ACTIVE = ColorSequence.new(Color3.fromRGB(0, 234, 0), Color3.fromRGB(255, 106, 0))
local INACTIVE = ColorSequence.new(Color3.fromRGB(140, 140, 150), Color3.fromRGB(70, 70, 80))
local GREEN = ColorSequence.new(Color3.fromRGB(0, 234, 0), Color3.fromRGB(0, 160, 40))
local GREY = ColorSequence.new(Color3.fromRGB(150, 150, 150), Color3.fromRGB(90, 90, 90))
local GOLD = ColorSequence.new(Color3.fromRGB(255, 220, 60), Color3.fromRGB(255, 150, 0))
local PURPLE = ColorSequence.new(Color3.fromRGB(215, 120, 255), Color3.fromRGB(130, 40, 220))
local ROBUX = utf8.char(0xE002) -- Roblox's Robux symbol

local function setText(label: Instance?, text: string)
	if label and label:IsA("TextLabel") then
		label.Text = text
		local inner = label:FindFirstChild("InnerText")
		if inner and inner:IsA("TextLabel") then
			inner.Text = text
		end
	end
end

local function buttonText(button: Instance, text: string, colors: ColorSequence)
	local container = button:FindFirstChild("Container")
	if container then
		setText(container:FindFirstChild("Text"), text)
		local grad = container:FindFirstChildOfClass("UIGradient")
		if grad then
			grad.Color = colors
		end
	end
end

local function level(u): number
	return (if u.team then RS:GetAttribute("Team_" .. u.id) else player:GetAttribute(u.id)) or 0
end

local currentTab = "Tool"
local rows: { [string]: Frame } = {}

-- price label + can the player afford it (gem items show "10 GEMS")
local function price(u, cost: number): (string, boolean)
	if u.gems then
		return cost .. " GEMS", (player:GetAttribute("Gems") or 0) >= cost
	end
	return C.money(cost), (player:GetAttribute("Cents") or 0) >= cost
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function refresh()
	local cents = player:GetAttribute("Cents") or 0
	for id, row in rows do
		local u = C.UpgradeById[id]
		local l = level(u)
		local buy = row:FindFirstChild("Buy")
		if u.consumable then
			local left = (player:GetAttribute("BoostUntil") or 0) - os.time()
			setText(row:FindFirstChild("Info"), if left > 0 then "ACTIVE  •  " .. clock(left) .. " left" else "Not active")
			local text, can = price(u, C.cost(u, 0))
			if buy then buttonText(buy, text, if can then GREEN else GREY) end
		elseif u.tool then
			local info = row:FindFirstChild("Info")
			if l >= 1 then
				setText(info, "Owned")
				if buy then
					if player:GetAttribute("ToolEquipped") == id then
						buttonText(buy, "EQUIPPED", GOLD)
					else
						buttonText(buy, "EQUIP", GREEN)
					end
				end
			else
				local cost = C.cost(u, 0)
				local need = u.requires and level(C.UpgradeById[u.requires]) < 1
				local elsewhere = u.world ~= nil and u.world ~= C.World
				need = need or elsewhere
				setText(info, if elsewhere then "Only sold in World " .. u.world .. ": " .. C.WorldNames[u.world]
					elseif need then "Buy the " .. C.UpgradeById[u.requires].name .. " first" else "Not owned")
				if buy then buttonText(buy, C.money(cost), if cents >= cost and not need then GREEN else GREY) end
			end
		elseif l >= u.max then
			setText(row:FindFirstChild("Info"), string.format("Lv %d/%d  •  %s", l, u.max, u.format(u.value(l))))
			if buy then buttonText(buy, "MAX", GOLD) end
			local rb = row:FindFirstChild("Robux")
			if rb then rb.Visible = false end
		else
			setText(row:FindFirstChild("Info"), string.format("Lv %d/%d  •  %s → %s", l, u.max, u.format(u.value(l)), u.format(u.value(l + 1))))
			local text, can = price(u, C.cost(u, l))
			if buy then buttonText(buy, text, if can then GREEN else GREY) end
		end
	end
end

local function showTab(name: string)
	currentTab = name
	panel:SetAttribute("Tab", name) -- read by TutorialClient
	for _, b in tabs:GetChildren() do
		if b:IsA("GuiButton") then
			buttonText(b, b.Name:upper(), if b.Name == name then ACTIVE else INACTIVE)
		end
	end
	for _, row in list:GetChildren() do
		if row:IsA("GuiObject") then
			row.Visible = row:GetAttribute("Tab") == name
		end
	end
	list.CanvasPosition = Vector2.zero
end

-- 3D picture of a tool model (ReplicatedStorage.ToolModels) inside the row's icon square
local function toolPreview(icon: ImageLabel, id: string)
	local folder = RS:WaitForChild("ToolModels", 5)
	local source = folder and folder:WaitForChild(id, 2)
	if not source then
		return
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "ToolView"
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromScale(1, 1)
	vp.Ambient = Color3.fromRGB(200, 200, 200)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-1, -1, -1)
	local model = source:Clone()
	model.Parent = vp
	local cf, size = model:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local dist = size.Magnitude / 2 / math.tan(math.rad(15)) * 1.05
	-- look at the model's front (-Z) from a little above and to the side
	local dir = (cf:VectorToWorldSpace(Vector3.new(0.55, 0.45, -1))).Unit
	cam.CFrame = CFrame.lookAt(cf.Position + dir * dist, cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = icon
end

-- build rows
for order, u in C.Upgrades do
	if u.tab == "Zones" then
		continue -- zones are bought at their gates (GateClient)
	end
	local row = rowTemplate:Clone()
	row.Name = u.id
	row.LayoutOrder = order
	row:SetAttribute("Tab", u.tab)
	setText(row:FindFirstChild("Title"), u.name)
	setText(row:FindFirstChild("Desc"), u.desc)
	local icon = row:FindFirstChild("Icon") :: ImageLabel?
	if icon then
		icon.Image = if u.icon then C.Icons[u.icon] else ""
		if u.tool or u.preview then
			toolPreview(icon, u.preview or u.id)
		end
	end
	row.Parent = list
	rows[u.id] = row
	local buy = row:FindFirstChild("Buy") :: GuiButton
	buy.Activated:Connect(function()
		local ok, msg = remotes.Buy:InvokeServer(u.id)
		remotes.LocalNotify:Fire(msg, if ok then "quest" else "warn")
	end)
	-- gem items also sell for Robux (2026-12-01): a purple button left of the gem price, +1 level per purchase
	local rit = u.gems and C.robuxItem and C.robuxItem("upgrade", u.id)
	if rit then
		buy.Size = UDim2.new(0.16, 0, buy.Size.Y.Scale, buy.Size.Y.Offset)
		local rb = buy:Clone()
		rb.Name = "Robux"
		rb.Size = UDim2.new(0.13, 0, buy.Size.Y.Scale, buy.Size.Y.Offset)
		rb.Position = UDim2.new(buy.Position.X.Scale - 0.165, 0, buy.Position.Y.Scale, buy.Position.Y.Offset)
		rb.Parent = row
		buttonText(rb, ROBUX .. " " .. C.comma(rit.price), PURPLE)
		rb.Activated:Connect(function()
			local sr = remotes:FindFirstChild("RobuxStore") :: RemoteEvent?
			if sr then
				sr:FireServer("BuyItem", rit.productId)
			end
		end)
	end
end


for _, b in tabs:GetChildren() do
	if b:IsA("GuiButton") then
		b.Activated:Connect(function()
			showTab(b.Name)
		end)
	end
end

-- open / close
local function setOpen(open: boolean)
	if open == panel.Visible then
		return
	end
	if open then
		refresh()
		showTab(currentTab)
		panel.Visible = true
		scale.Scale = 0.8
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	else
		panel.Visible = false
	end
end

openButton.Activated:Connect(function()
	setOpen(not panel.Visible)
end)
if closeButton and closeButton:IsA("GuiButton") then
	closeButton.Activated:Connect(function()
		setOpen(false)
	end)
end
-- walking up to the shop kiosk counter (Map.Shop ... ShopPrompt) also opens it
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
	if prompt.Name == "ShopPrompt" then
		setOpen(true)
	end
end)
UIS.InputBegan:Connect(function(io, processed)
	if not processed and io.KeyCode == Enum.KeyCode.Tab then
		setOpen(not panel.Visible)
	end
end)

player.AttributeChanged:Connect(function()
	if panel.Visible then
		refresh()
	end
end)
RS.AttributeChanged:Connect(function(name)
	if panel.Visible and name:sub(1, 5) == "Team_" then
		refresh()
	end
end)
-- the Cash Boost row counts down while the panel is open
task.spawn(function()
	while true do
		task.wait(1)
		if panel.Visible and (player:GetAttribute("BoostUntil") or 0) > os.time() - 1 then
			refresh()
		end
	end
end)

showTab(currentTab)
refresh()
